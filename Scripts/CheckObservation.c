// Compile the production helper entry point with a virtual device and clock.
// No MultitouchSupport symbols are loaded and no contact data is collected.
#include <CoreFoundation/CoreFoundation.h>
#include <dlfcn.h>
#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <pthread.h>
#include <stdatomic.h>
#include <unistd.h>

static uint64_t secondsElapsed;
static unsigned starts, stops;
static bool concurrent;
static atomic_uint clockCalls;
static uint64_t simulatedTime(clockid_t clock) {
    if (concurrent) {
        // Stall the first callback after it takes a number, before its pipe write.
        unsigned call = atomic_fetch_add(&clockCalls,1);
        if (call == 0) usleep(50000);
        return (call + 1) * 1000000ULL;
    }
    return secondsElapsed*1000000000ULL;
}
static void advance(void);
static const char *fault;
static const char *deviceFault;
static const char *controlFault;
static unsigned runningChecks;
static bool injected;

static ssize_t fixtureRead(int fd,void *bytes,size_t len) {
    if (controlFault && !injected && fd == STDIN_FILENO && secondsElapsed==3) {
        injected = true;
        if (!strcmp(controlFault,"control-stop")) return 0;
        errno = !strcmp(controlFault,"control-eintr") ? EINTR : EIO;
        return -1;
    }
    return read(fd,bytes,len);
}

// Inject once at the pipe boundary. Success after EINTR must retry the same
// packet, whereas congestion and partial writes must terminate the helper.
static ssize_t fixtureWrite(int fd,const void *bytes,size_t len) {
    if (fault && !injected && fd == STDOUT_FILENO &&
        (((const char *)bytes)[0]=='R') == (!strncmp(fault,"ready-",6))) {
        injected = true;
        if (strstr(fault,"short")) {
            errno = EAGAIN; // stale errno cannot classify a partial write
            return len-1;
        }
        if (strstr(fault,"eintr")) errno = EINTR;
        else if (strstr(fault,"full")) errno = EAGAIN;
        else if (strstr(fault,"blocked")) errno = EWOULDBLOCK;
        else errno = EPIPE;
        return -1;
    }
    return write(fd,bytes,len);
}
// Each letter is one device: a built-in trackpad (B), Magic Trackpads (M, N),
// Magic Mouse (m), Touch Bar (t), and trackpads of unknown size (u) or
// identity (i). "BM-B@3" changes the connected set after three seconds.
static const char *setup = "B";
static bool named(void *device,char c) { return CFStringGetCharacterAtIndex(device,0) == c; }
static CFArrayRef devices(void) {
    const char *change = strchr(setup,'-'), *at = strchr(setup,'@');
    const char *from = setup, *end = change ? change : setup+strlen(setup);
    if (change && at && secondsElapsed >= (uint64_t)atoi(at+1)) { from = change+1; end = at; }
    CFMutableArrayRef list = CFArrayCreateMutable(NULL,0,&kCFTypeArrayCallBacks);
    for (;from < end;from++) {
        // Fixed strings keep one address per device, as the framework does.
        switch (*from) {
        case 'B': CFArrayAppendValue(list,CFSTR("B")); break;
        case 'M': CFArrayAppendValue(list,CFSTR("M")); break;
        case 'N': CFArrayAppendValue(list,CFSTR("N")); break;
        case 'm': CFArrayAppendValue(list,CFSTR("m")); break;
        case 't': CFArrayAppendValue(list,CFSTR("t")); break;
        case 'u': CFArrayAppendValue(list,CFSTR("u")); break;
        case 'i': CFArrayAppendValue(list,CFSTR("i")); break;
        }
    }
    return list;
}
static bool isBuiltIn(void *device) { return named(device,'B') || named(device,'t'); }
static int surface(void *device,int *width,int *height) {
    if (named(device,'u')) return 1;
    *width = 16000; *height = 11490;
    if (named(device,'B')) { *width = 12194; *height = 7408; }
    if (named(device,'m')) { *width = 5152; *height = 9056; }
    if (named(device,'t')) { *width = 30000; *height = 800; }
    return 0;
}
static int identity(void *device,uint64_t *id) {
    if (named(device,'i')) return 1;
    *id = CFStringGetCharacterAtIndex(device,0);
    return 0;
}
static bool isRunning(void *device) {
    ++runningChecks;
    if (deviceFault && !strcmp(deviceFault,"device-external-asleep")) return named(device,'B');
    if (!deviceFault || !strcmp(deviceFault,"device-idle")) return true;
    if (!strcmp(deviceFault,"device-start")) return false;
    if (!strcmp(deviceFault,"device-last")) return secondsElapsed < 615;
    return secondsElapsed < 3;
}
static int startDevice(void *device,int flags) { ++starts; return 0; }
static int stopDevice(void *device) {
    ++stops;
    // An unplugged pad cannot be stopped any more.
    if (strchr(setup,'@') && named(device,'M')) return 1;
    return deviceFault && !strcmp(deviceFault,"device-stop-error") ? 1 : 0;
}
typedef void (*Callback)(void *,const void *,int,double,int);
static void registration(void *device,Callback callback) {}
static void *resolve(const char *name) {
    if (!strcmp(name,"MTDeviceCreateList")) return devices;
    if (!strcmp(name,"MTDeviceIsBuiltIn")) return isBuiltIn;
    if (!strcmp(name,"MTDeviceIsRunning")) return isRunning;
    if (!strcmp(name,"MTDeviceGetSensorSurfaceDimensions")) return surface;
    if (!strcmp(name,"MTDeviceGetDeviceID")) return identity;
    if (!strcmp(name,"MTDeviceStart")) return startDevice;
    if (!strcmp(name,"MTDeviceStop")) return stopDevice;
    if (!strcmp(name,"MTRegisterContactFrameCallback") ||
        !strcmp(name,"MTUnregisterContactFrameCallback")) return registration;
    return NULL;
}

#define main helperMain
#define dlopen(path,flags) ((void *)1)
#define dlsym(handle,name) ((void)(handle),resolve(name))
#define clock_gettime_nsec_np simulatedTime
#define CFRunLoopRunInMode(mode,seconds,once) advance()
#define read fixtureRead
#define write fixtureWrite
#include "../TrackpadLab/Sources/ContactSource.c"
#undef write
#undef read
#undef main

static void *emitContact(void *unused) {
    EllipsePrefix finger = {.prefix = {.id=9, .phase=4, .x=0.5, .y=0.9}};
    contact(NULL,&finger,1,0,1);
    return NULL;
}

static void advance(void) {
    ++secondsElapsed;
    // A failed final frame must not look like normal 615-second rotation.
    if (fault && secondsElapsed == 615) emitContact(NULL);
}

// Two shared pads. "B4" is a touch on the first, "M0" an empty frame, "M7" a
// finger leaving, "B1" an approach and "M+" two fingers.
static int script(int count,char **steps) {
    streaming = speedTrial = true;
    padCount = 2;
    pads[0] = (void *)CFSTR("B"); pads[1] = (void *)CFSTR("M");
    atomic_store(&active,true);
    for (int i=0;i<count;i++) {
        void *pad = steps[i][0] == 'B' ? pads[0] : steps[i][0] == 'M' ? pads[1] : NULL;
        char kind = steps[i][1];
        char pair[2*contactStride] = {0};
        for (int k=0;k<2;k++) {
            EllipsePrefix other = {.prefix = {.id=9+k, .phase=4, .x=0.5, .y=0.9}};
            memcpy(pair+k*contactStride,&other,sizeof(other));
        }
        EllipsePrefix finger = {.prefix = {.id=9, .phase=kind-'0', .x=0.5, .y=0.9}};
        if (kind == '0') contact(pad,NULL,0,0,0);
        else if (kind == '+') contact(pad,pair,2,0,0);
        else contact(pad,&finger,1,0,0);
    }
    return !atomic_load(&active);
}

// One frame per argument: "1.25 7:4:0.5:0.1 8:4:0.97:0.5" is a time, then each
// contact's number, phase and position. "!" breaks the repeated frame header.
static int fingers(int count,char **steps) {
    streaming = speedTrial = true;
    padCount = 1;
    atomic_store(&active,true);
    for (int i=0;i<count;i++) {
        char data[maxContacts*contactStride] = {0}, *rest = NULL;
        bool broken = strchr(steps[i],'!') != NULL;
        double at = atof(strtok_r(steps[i]," ",&rest));
        int n = 0;
        for (char *s;(s = strtok_r(NULL," ",&rest));) {
            EllipsePrefix f = {.prefix = {.frame=i+1, .seconds=at}};
            if (sscanf(s,"%d:%d:%f:%f",&f.prefix.id,&f.prefix.phase,&f.prefix.x,&f.prefix.y) != 4) continue;
            if (broken && n) f.prefix.frame = 0;
            memcpy(data+contactStride*n++,&f,sizeof(f));
        }
        contact(NULL,n ? data:NULL,n,at,i+1);
    }
    return !atomic_load(&active);
}

int main(int argc,char **argv) {
    if (argc > 2 && !strcmp(argv[1],"--fingers")) return fingers(argc-2,argv+2);
    if (argc > 2 && !strcmp(argv[1],"--script")) return script(argc-2,argv+2);
    if (getenv("FIXTURE_DEVICES")) setup = getenv("FIXTURE_DEVICES");
    if (argc == 2 && !strcmp(argv[1],"--overlap")) {
        pthread_t thread;
        concurrent = streaming = speedTrial = true;
        atomic_store(&active,true);
        if (pthread_create(&thread,NULL,emitContact,NULL)) return 1;
        while (!atomic_load(&clockCalls)) usleep(100);
        contact(NULL,NULL,0,0,2);
        return pthread_join(thread,NULL);
    }
    if (argc == 3) {
        if (!strncmp(argv[2],"device-",7)) deviceFault = argv[2];
        else if (!strncmp(argv[2],"control-",8)) controlFault = argv[2];
        else fault = argv[2];
        --argc;
    }
    int status = helperMain(argc,argv);
    if ((fault || controlFault) && !injected) return 99;
    fprintf(stderr,"%llu %u %u\n",(unsigned long long)secondsElapsed,starts,stops);
    if (deviceFault || controlFault) fprintf(stderr,"%u\n",runningChecks);
    return status;
}
