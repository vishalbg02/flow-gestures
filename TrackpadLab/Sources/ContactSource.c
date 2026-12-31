// Built-in and Magic Trackpads. Undocumented ABI, isolated from the UI.
// Reference for the leading fields: Kyome22/OpenMultitouchSupport, OpenMTInternal.h.
#include <CoreFoundation/CoreFoundation.h>
#include <dlfcn.h>
#include <errno.h>
#include <fcntl.h>
#include <math.h>
#include <pthread.h>
#include <signal.h>
#include <stdatomic.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <time.h>
#include <unistd.h>

typedef void *Device;
typedef void (*Handler)(Device, const void *, int, double, int);
typedef struct {
    int frame;
    double seconds;
    int id, phase, finger, hand;
    float x, y;
} Prefix;
_Static_assert(offsetof(Prefix, x) == 32 && sizeof(Prefix) == 40, "Unsupported ABI");

static atomic_bool active;
static atomic_uint frames, singles, multi, invalid;
static atomic_int outputError;

// Packets fit in a single atomic pipe write. Never resume a partial frame or
// queue a stale contact. Only explicit backpressure permits a fresh helper.
static int writePacket(const char *bytes, size_t length) {
    ssize_t sent;
    do {
        sent = write(STDOUT_FILENO,bytes,length);
    } while (sent < 0 && errno == EINTR);
    if (sent < 0 && (errno == EAGAIN || errno == EWOULDBLOCK)) return 8;
    return sent == (ssize_t)length ? 0 : 7;
}

// Only the speed trial uses the additional contact ellipse fields from the
// documented reference layout. Never index past the first contact.
typedef struct {
    Prefix prefix;
    float vx, vy, total, pressure, angle, major, minor;
} EllipsePrefix;
_Static_assert(offsetof(EllipsePrefix, major)==60 && offsetof(EllipsePrefix, minor)==64, "Unexpected axis layout");
static bool streaming, speedTrial;

// Several trackpads share one stream, but a stroke belongs to the pad that
// began it. All others must be lifted. Never combine or hand over contacts.
enum { maxPads = 8 };
static Device pads[maxPads];
static int padCount;
static bool padDown[maxPads], contested;
static int owner = -1;

// Returns the contact count to report, or -1 to drop the frame. An idle
// second pad must stay silent: its empty frames would end the owner's stroke.
static int arbitrate(int pad, int count, int phase) {
    bool down = count > 1 || (count == 1 && (phase == 3 || phase == 4));
    padDown[pad] = down;
    int touching = 0;
    for (int i=0;i<padCount;i++) touching += padDown[i];
    if (touching > 1) contested = true;
    if (contested) {
        owner = -1;
        // Report extra contacts, which cancel the stroke, until every pad
        // is lifted. Only then does the reader see a release.
        if (touching) return 2;
        contested = false;
        return 0;
    }
    if (owner >= 0 && owner != pad) return -1;
    owner = down ? pad : -1;
    return count;
}

// Contacts are 96 bytes apart. Every contact in a frame repeats its number and
// time, so a layout that ever changes is noticed instead of misread.
enum { contactStride = 96, maxContacts = 32 };
typedef struct { int id; double since; float x, y; bool moved, resting; } Track;
static Track tracks[maxPads][maxContacts];
static int trackCount[maxPads], lastContact[maxPads];
static bool touching(int phase) { return phase == 3 || phase == 4; }

// A thumb left on the pad, or a finger only hovering, must not cancel a slide.
// Returns the count to report and points at the one contact that matters.
// A finger counts as resting if it has not moved since it landed, at least
// 0.4 s before the next one. Two fingers that move together never do.
static int settle(int pad, const char *data, int count, const char **chosen, bool *handover) {
    Prefix all[maxContacts];
    for (int i=0;i<count;i++) {
        memcpy(&all[i],data+i*contactStride,sizeof(Prefix));
        if (all[i].phase < 0 || all[i].phase > 7 || (i && (all[i].frame != all[0].frame || all[i].seconds != all[0].seconds))) {
            trackCount[pad]=0;
            return count;
        }
    }
    Track next[maxContacts];
    int down=0, fresh=0, resting=0, active=-1, actives=0;
    for (int i=0;i<count;i++) {
        if (!touching(all[i].phase)) continue;
        Track t={all[i].id,all[i].seconds,all[i].x,all[i].y,false,false};
        bool known=false;
        for (int k=0;k<trackCount[pad];k++) if (tracks[pad][k].id==t.id) { t=tracks[pad][k]; known=true; }
        // A pad is about 0.6 times as tall as it is wide. 0.012 is 1.5 mm.
        if (hypotf(all[i].x-t.x,(all[i].y-t.y)*0.6f) > 0.012f) t.moved=true;
        fresh+=!known;
        next[down++]=t;
    }
    if (down==2 && fresh==1) for (int k=0;k<2;k++) {
        Track *t=&next[k];
        if (t->since < all[0].seconds && !t->moved && !t->resting && all[0].seconds-t->since >= 0.4) {
            t->resting=true;
            *handover=lastContact[pad]==t->id;
        }
    }
    // It moves together with another finger, so it was not resting after all.
    for (int k=0;k<down;k++) if (next[k].resting && next[k].moved && down>1) next[k].resting=false;
    memcpy(tracks[pad],next,sizeof(Track)*(size_t)down);
    trackCount[pad]=down;
    for (int i=0;i<count;i++) for (int k=0;k<down;k++) if (touching(all[i].phase) && next[k].id==all[i].id) {
        if (next[k].resting) resting++;
        else { active=i; actives++; }
    }
    if (actives>1) return actives;
    if (actives==1) { *chosen=data+active*contactStride; lastContact[pad]=all[active].id; return 1; }
    // Prefer the lift of the finger that was sliding.
    int leaving=-1;
    for (int i=0;i<count;i++) if (!touching(all[i].phase)) {
        if (leaving<0 || all[i].id==lastContact[pad] || (all[i].phase>4 && all[leaving].phase<3)) leaving=i;
        if (all[i].id==lastContact[pad]) break;
    }
    if (leaving<0 || (resting && all[leaving].phase<3)) return 0;
    *chosen=data+leaving*contactStride;
    return 1;
}

static void emitFrame(int pad, const void *data, int count);
static void emitSettled(int pad, const void *data, int count) {
    const char *chosen=data;
    bool handover=false;
    if (count>0 && count<=maxContacts && data) count=settle(pad,data,count,&chosen,&handover);
    else trackCount[pad]=0;
    // The resting finger reported first, so end its contact before the slide.
    if (handover) emitFrame(pad,NULL,0);
    emitFrame(pad,count ? chosen:NULL,count);
}

static void emitFrame(int pad, const void *data, int count) {
    if (!atomic_load(&active)) return;
    if (count < 0 || count > 32 || (count && !data)) {
        atomic_fetch_add(&invalid,1);
        atomic_store(&active,false);
        return;
    }
    Prefix p = {0};
    // More than one moving contact cancels the stroke.
    if (count == 1) {
        memcpy(&p,data,sizeof(p));
        if (p.phase < 0 || p.phase > 7 ||
            ((p.phase == 3 || p.phase == 4) && (!isfinite(p.x) || !isfinite(p.y)
             || p.x < -0.05 || p.x > 1.05 || p.y < -0.05 || p.y > 1.05))) {
            atomic_fetch_add(&invalid,1);
            atomic_store(&active,false);
            return;
        }
        if (p.phase == 3 || p.phase == 4) atomic_fetch_add(&singles,1);
        else if (!(p.x >= 0 && p.x <= 1 && p.y >= 0 && p.y <= 1)) p.x=p.y=0;
    }
    // A single pad keeps its frames exactly as delivered.
    if (padCount > 1) {
        int shared = arbitrate(pad,count,p.phase);
        if (shared < 0) return;
        if (shared != 1) memset(&p,0,sizeof(p));
        count = shared;
    }
    if (count > 1) atomic_fetch_add(&multi,1);
    unsigned seq = atomic_fetch_add(&frames,1)+1;
    if (!streaming) return;
    double area=0;
    if (speedTrial && count==1 && (p.phase==3 || p.phase==4)) {
        EllipsePrefix ext;
        memcpy(&ext,data,offsetof(EllipsePrefix,minor)+sizeof(float));
        if (isfinite(ext.major) && isfinite(ext.minor) && ext.major>0 && ext.minor>0 &&
            ext.major<10000 && ext.minor<10000) area=(double)ext.major*ext.minor;
    }
    char buf[180];
    int len = snprintf(buf,sizeof(buf),speedTrial ? "F %u %.6f %d %d %d %.6f %.6f %.8g\n" : "F %u %.6f %d %d %d %.6f %.6f\n",
        seq, clock_gettime_nsec_np(CLOCK_UPTIME_RAW)/1e9, count,p.id,p.phase,p.x,p.y,area);
    int error = len <= 0 || (size_t)len >= sizeof(buf) ? 7 : writePacket(buf,(size_t)len);
    if (error) {
        atomic_store(&outputError,error);
        atomic_store(&active,false);
    }
}

// A sequence number alone cannot keep a concurrent lift from overtaking
// its contact. Serialize the entire packet, including timestamp and write.
// stdout is nonblocking, so a stalled reader never holds this lock.
static pthread_mutex_t outputLock = PTHREAD_MUTEX_INITIALIZER;
static void contact(Device device, const void *data, int count, double stamp, int index) {
    pthread_mutex_lock(&outputLock);
    int pad = 0;
    if (padCount > 1) {
        while (pad < padCount && pads[pad] != device) pad++;
    }
    if (pad < maxPads && (pad < padCount || padCount < 2)) emitSettled(pad,data,count);
    pthread_mutex_unlock(&outputLock);
}

// The list also holds Magic Mouse and, on some Macs, the Touch Bar. Compare the
// sensor itself, in hundredths of a millimetre, instead of a family list that
// each new model outdates. Trackpads are wider than tall: 105 x 76 mm on older
// notebooks, up to 160 x 115 mm. A mouse is 51 x 91 mm and a Touch Bar is a strip.
static bool trackpadSize(int width, int height) {
    return width >= 8000 && width <= 25000 && height >= 5000 && height <= 20000 &&
        width >= height && width <= height*5/2;
}
typedef struct {
    Device pads[maxPads];
    uint64_t ids[maxPads];
    int count, builtIn;
    CFIndex devices;
} Found;
typedef struct {
    CFArrayRef (*list)(void);
    bool (*isBuiltIn)(Device);
    // Optional. Without them only a built-in trackpad is accepted.
    int (*size)(Device,int *,int *);
    int (*id)(Device,uint64_t *);
} Finder;
// The caller releases the list, which owns the devices in the result.
static CFArrayRef findPads(const Finder *finder, Found *found) {
    *found = (Found){0};
    CFArrayRef list = finder->list();
    found->devices = list ? CFArrayGetCount(list) : 0;
    int internals = 0;
    for (CFIndex i=0;i<found->devices;i++) {
        Device d = (Device)CFArrayGetValueAtIndex(list,i);
        internals += d && finder->isBuiltIn(d);
    }
    for (CFIndex i=0;i<found->devices;i++) {
        Device d = (Device)CFArrayGetValueAtIndex(list,i);
        if (!d) continue;
        bool internal = finder->isBuiltIn(d);
        int width = 0, height = 0;
        bool measured = finder->size && !finder->size(d,&width,&height) && width > 0 && height > 0;
        uint64_t id = 0;
        bool named = finder->id && !finder->id(d,&id);
        // A lone built-in device is the trackpad, whatever size it reports.
        // An external pad needs an identity to notice when it goes away.
        bool sized = measured && trackpadSize(width,height);
        if (internal ? internals > 1 && measured && !sized : !sized || !named) continue;
        found->builtIn += internal;
        if (found->count < maxPads) {
            found->pads[found->count] = d;
            found->ids[found->count] = id;
        }
        found->count++;
    }
    return list;
}
static bool includes(const Found *found, uint64_t id) {
    for (int i=0;i<found->count && i<maxPads;i++) if (found->ids[i] == id) return true;
    return false;
}
static bool samePads(const Found *a, const Found *b) {
    if (a->count != b->count || a->builtIn != b->builtIn) return false;
    for (int i=0;i<a->count && i<maxPads;i++) if (!includes(b,a->ids[i])) return false;
    return true;
}

#define LOAD(name, result, ...) \
    result (*name)(__VA_ARGS__) = dlsym(lib,#name); \
    if (!name) {fprintf(stderr,"Missing symbol %s\n",#name);return 3;}

int main(int argc,char **argv) {
    if (argc!=2) return 2;
    unsigned seconds;
    if (!strcmp(argv[1],"--inventory")) seconds=0;
    else if (!strcmp(argv[1],"--probe")) seconds=1;
    else if (!strcmp(argv[1],"--stream")) seconds=123;
    else if (!strcmp(argv[1],"--guided")) seconds=315;
    else if (!strcmp(argv[1],"--everyday")) seconds=615;
    else if (!strcmp(argv[1],"--speed")) {seconds=615;speedTrial=true;}
    // The passive check stops at 1800 s. Allow five seconds for startup
    // and scheduling, with the control pipe still closing on Stop or quit.
    else if (!strcmp(argv[1],"--observe")) {seconds=1805;speedTrial=true;}
    else return 2;
    streaming=seconds>1;
    struct stat st;
    if (streaming && (fstat(1,&st) || !S_ISFIFO(st.st_mode) || fstat(0,&st) || !S_ISFIFO(st.st_mode))) return 2;
    void *lib=dlopen("/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport",
                     RTLD_LOCAL|RTLD_NOW);
    if (!lib) {fputs("Framework unavailable\n",stderr);return 3;}
    LOAD(MTDeviceCreateList, CFArrayRef, void)
    LOAD(MTDeviceIsBuiltIn, bool, Device)
    LOAD(MTDeviceStart, int, Device,int)
    LOAD(MTDeviceStop, int, Device)
    LOAD(MTDeviceIsRunning, bool, Device)
    LOAD(MTRegisterContactFrameCallback, void, Device,Handler)
    LOAD(MTUnregisterContactFrameCallback, void, Device,Handler)
    Finder finder={.list=MTDeviceCreateList,.isBuiltIn=MTDeviceIsBuiltIn};
    finder.size=dlsym(lib,"MTDeviceGetSensorSurfaceDimensions");
    finder.id=dlsym(lib,"MTDeviceGetDeviceID");
    Found found;
    CFArrayRef list=findPads(&finder,&found);
    // The third field appears only with an external trackpad connected.
    if (!streaming) {
        printf("devices=%ld builtIn=%d",found.devices,found.builtIn);
        if (found.count>found.builtIn) printf(" external=%d",found.count-found.builtIn);
        printf("\n");
    }
    // A capability check must never subscribe, start the device or read contacts.
    if (seconds==0) {
        if (list) CFRelease(list);
        return 0;
    }
    if (found.builtIn>1 || !found.count || found.count>maxPads) {
        fputs("Expected one internal trackpad or an external one\n",stderr);
        if (list) CFRelease(list);
        return 4;
    }
    signal(SIGPIPE,SIG_IGN);
    if (streaming) {
        if (fcntl(0,F_SETFL,O_NONBLOCK)<0 || fcntl(1,F_SETFL,O_NONBLOCK)<0) return 5;
    }
    // Publish every pad before the first callback can look itself up.
    padCount=found.count;
    memcpy(pads,found.pads,sizeof(pads));
    int status=0, started=0;
    bool live[maxPads]={false};
    for (int i=0;i<padCount;i++) {
        MTRegisterContactFrameCallback(pads[i],contact);
        int result=MTDeviceStart(pads[i],0);
        live[i]=MTDeviceIsRunning(pads[i]) && !result;
        started+=live[i];
        if (result) status=result;
    }
    // One pad that will not start, such as a covered or sleeping one, must not
    // disable the others. It cannot begin a stroke either.
    bool running=started>0;
    if (running) status=0;
    if (streaming && running && !status) {
        atomic_store(&outputError,writePacket("READY\n",6));
    }
    atomic_store(&active,running && status==0 && !atomic_load(&outputError));
    const uint64_t second=1000000000ULL;
    uint64_t start=clock_gettime_nsec_np(CLOCK_UPTIME_RAW);
    uint64_t deadline=start+seconds*second, nextCheck=start+second;
    int streamStatus=0;
    while (atomic_load(&active)) {
        uint64_t now=clock_gettime_nsec_np(CLOCK_UPTIME_RAW);
        if (streaming) {
            char c;
            if (read(STDIN_FILENO,&c,1)>=0) break;
            if (errno!=EAGAIN && errno!=EWOULDBLOCK && errno!=EINTR) {
                streamStatus=7;
                break;
            }
            // An idle pad produces no touches. Ask the device instead of
            // guessing from packet silence, including at the rotation boundary.
            if (now>=nextCheck || now>=deadline) {
                bool stopped=false;
                for (int i=0;i<padCount;i++) if (live[i] && !MTDeviceIsRunning(pads[i])) stopped=true;
                // A pad that came or went ends this stream. The app reconnects
                // with the new set and waits for a lift.
                Found latest;
                CFArrayRef next=findPads(&finder,&latest);
                if (next) CFRelease(next);
                if (stopped || !samePads(&found,&latest)) {
                    streamStatus=9;
                    break;
                }
                nextCheck=now+second;
            }
        }
        if (now>=deadline) break;
        CFRunLoopRunInMode(kCFRunLoopDefaultMode,0.025,false);
    }
    atomic_store(&active,false);
    for (int i=0;i<padCount;i++) MTUnregisterContactFrameCallback(pads[i],contact);
    // Let a callback already inside emitFrame publish any last write failure.
    pthread_mutex_lock(&outputLock);
    int outputStatus=atomic_load(&outputError);
    pthread_mutex_unlock(&outputLock);
    // A pad that was unplugged or never started has nothing left to stop.
    Found remaining=found;
    if (padCount>found.builtIn && streamStatus==9) {
        CFArrayRef next=findPads(&finder,&remaining);
        if (next) CFRelease(next);
    }
    int stop=0;
    for (int i=0;i<padCount;i++) {
        int result=MTDeviceStop(pads[i]);
        if (result && (padCount==1 || live[i]) && includes(&remaining,found.ids[i])) stop=result;
    }
    if (!streaming) printf("start=%d running=%d stop=%d frames=%u single=%u multi=%u invalid=%u\n",
        status,running,stop,atomic_load(&frames),atomic_load(&singles),atomic_load(&multi),atomic_load(&invalid));
    CFRelease(list);
    if (status || !running || stop || atomic_load(&invalid) || streamStatus==7) return 7;
    // Only report a stopped device after a clean handshake and teardown.
    // An overlapping write failure makes the stream unreliable.
    if (streamStatus && outputStatus) return 7;
    return streamStatus ? streamStatus : outputStatus;
}
