// Compile the production helper entry point with a virtual device and clock.
// No MultitouchSupport symbols are loaded and no contact data is collected.
#include <CoreFoundation/CoreFoundation.h>
#include <dlfcn.h>
#include <stdio.h>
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
static void advance(void) { ++secondsElapsed; }
static CFArrayRef devices(void) {
    const void *fake = CFSTR("internal");
    return CFArrayCreate(NULL,&fake,1,&kCFTypeArrayCallBacks);
}
static bool yes(void *device) { return true; }
static int startDevice(void *device,int flags) { ++starts; return 0; }
static int stopDevice(void *device) { ++stops; return 0; }
typedef void (*Callback)(void *,const void *,int,double,int);
static void registration(void *device,Callback callback) {}
static void *resolve(const char *name) {
    if (!strcmp(name,"MTDeviceCreateList")) return devices;
    if (!strcmp(name,"MTDeviceIsBuiltIn") || !strcmp(name,"MTDeviceIsRunning")) return yes;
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
#include "../TrackpadLab/Sources/ContactSource.c"
#undef main

static void *emitContact(void *unused) {
    EllipsePrefix finger = {.prefix = {.id=9, .phase=4, .x=0.5, .y=0.9}};
    contact(NULL,&finger,1,0,1);
    return NULL;
}

int main(int argc,char **argv) {
    if (argc == 2 && !strcmp(argv[1],"--overlap")) {
        pthread_t thread;
        concurrent = streaming = speedTrial = true;
        atomic_store(&active,true);
        if (pthread_create(&thread,NULL,emitContact,NULL)) return 1;
        while (!atomic_load(&clockCalls)) usleep(100);
        contact(NULL,NULL,0,0,2);
        return pthread_join(thread,NULL);
    }
    int status = helperMain(argc,argv);
    fprintf(stderr,"%llu %u %u\n",(unsigned long long)secondsElapsed,starts,stops);
    return status;
}
