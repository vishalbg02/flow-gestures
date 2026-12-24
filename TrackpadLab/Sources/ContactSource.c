// Built-in trackpad only. Undocumented ABI, isolated from the UI.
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
static void emitFrame(const void *data, int count) {
    if (!atomic_load(&active)) return;
    if (count < 0 || count > 32 || (count && !data)) {
        atomic_fetch_add(&invalid,1);
        atomic_store(&active,false);
        return;
    }
    Prefix p = {0};
    // Never walk the array using a guessed stride. Multi-contact cancels the trial.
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
    } else if (count > 1) atomic_fetch_add(&multi,1);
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
    emitFrame(data,count);
    pthread_mutex_unlock(&outputLock);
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
    CFArrayRef list=MTDeviceCreateList();
    Device pad=NULL;
    int builtIn=0;
    for (CFIndex i=0;list && i<CFArrayGetCount(list);i++) {
        Device d=(Device)CFArrayGetValueAtIndex(list,i);
        if (d && MTDeviceIsBuiltIn(d)) {pad=d;builtIn++;}
    }
    if (!streaming) printf("devices=%ld builtIn=%d\n",list?CFArrayGetCount(list):0,builtIn);
    // A capability check must never subscribe, start the device or read contacts.
    if (seconds==0) {
        if (list) CFRelease(list);
        return 0;
    }
    if (builtIn!=1) {fputs("Expected exactly one internal device\n",stderr);return 4;}
    signal(SIGPIPE,SIG_IGN);
    if (streaming) {
        if (fcntl(0,F_SETFL,O_NONBLOCK)<0 || fcntl(1,F_SETFL,O_NONBLOCK)<0) return 5;
    }
    MTRegisterContactFrameCallback(pad,contact);
    int status=MTDeviceStart(pad,0);
    bool running=MTDeviceIsRunning(pad);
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
                if (!MTDeviceIsRunning(pad)) {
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
    MTUnregisterContactFrameCallback(pad,contact);
    // Let a callback already inside emitFrame publish any last write failure.
    pthread_mutex_lock(&outputLock);
    int outputStatus=atomic_load(&outputError);
    pthread_mutex_unlock(&outputLock);
    int stop=MTDeviceStop(pad);
    if (!streaming) printf("start=%d running=%d stop=%d frames=%u single=%u multi=%u invalid=%u\n",
        status,running,stop,atomic_load(&frames),atomic_load(&singles),atomic_load(&multi),atomic_load(&invalid));
    CFRelease(list);
    if (status || !running || stop || atomic_load(&invalid) || streamStatus==7) return 7;
    // Only report a stopped device after a clean handshake and teardown.
    // An overlapping write failure makes the stream unreliable.
    if (streamStatus && outputStatus) return 7;
    return streamStatus ? streamStatus : outputStatus;
}
