#include "CSensors.h"
#include <IOKit/IOKitLib.h>
#include <CoreFoundation/CoreFoundation.h>
#include <string.h>
#include <stddef.h>

// ---------- SMC ----------

typedef struct { char major, minor, build, reserved; uint16_t release; } SMCVersion;
typedef struct { uint16_t version, length; uint32_t cpuPLimit, gpuPLimit, memPLimit; } SMCPLimit;
typedef struct { uint32_t dataSize; uint32_t dataType; char dataAttributes; } SMCKeyInfo;
typedef struct {
    uint32_t key;
    SMCVersion vers;
    SMCPLimit pLimit;
    SMCKeyInfo keyInfo;
    char result, status, data8;
    uint32_t data32;
    unsigned char bytes[32];
} SMCParam;

// El kernel espera exactamente esta disposición (80 bytes). Si cambiara, mejor no compilar.
_Static_assert(sizeof(SMCParam) == 80, "SMCParam debe medir 80 bytes");
_Static_assert(offsetof(SMCParam, bytes) == 48, "SMCParam.bytes debe empezar en el byte 48");

enum { kSMCUserClient = 2, kCmdReadKey = 5, kCmdKeyFromIndex = 8, kCmdKeyInfo = 9 };

static io_connect_t conn = 0;

static uint32_t fourcc(const char *s) {
    return ((uint32_t)(unsigned char)s[0] << 24) | ((uint32_t)(unsigned char)s[1] << 16) |
           ((uint32_t)(unsigned char)s[2] << 8) | (uint32_t)(unsigned char)s[3];
}
static void unfourcc(uint32_t v, char out[5]) {
    out[0] = (char)(v >> 24); out[1] = (char)(v >> 16); out[2] = (char)(v >> 8); out[3] = (char)v; out[4] = 0;
}

static int smc_call(SMCParam *in, SMCParam *out) {
    size_t outSize = sizeof(SMCParam);
    kern_return_t kr = IOConnectCallStructMethod(conn, kSMCUserClient, in, sizeof(SMCParam), out, &outSize);
    return (kr == KERN_SUCCESS && outSize == sizeof(SMCParam) && out->result == 0) ? 0 : -1;
}

int smc_open(void) {
    if (conn) return 0;
    io_service_t svc = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"));
    if (!svc) return -1;
    kern_return_t kr = IOServiceOpen(svc, mach_task_self(), 0, &conn);
    IOObjectRelease(svc);
    return kr == KERN_SUCCESS ? 0 : -1;
}

void smc_close(void) {
    if (conn) { IOServiceClose(conn); conn = 0; }
}

static int smc_raw(uint32_t key, SMCKeyInfo *info, unsigned char bytes[32]) {
    SMCParam in = {0}, out = {0};
    in.key = key;
    in.data8 = kCmdKeyInfo;
    if (smc_call(&in, &out)) return -1;
    *info = out.keyInfo;
    if (info->dataSize == 0 || info->dataSize > sizeof(out.bytes)) return -1;
    memset(&in, 0, sizeof in);
    in.key = key;
    in.keyInfo.dataSize = info->dataSize;
    in.data8 = kCmdReadKey;
    memset(&out, 0, sizeof out);
    if (smc_call(&in, &out)) return -1;
    memcpy(bytes, out.bytes, 32);
    return 0;
}

int smc_key_count(void) {
    SMCKeyInfo info; unsigned char b[32];
    if (smc_raw(fourcc("#KEY"), &info, b)) return 0;
    return (int)(((uint32_t)b[0] << 24) | ((uint32_t)b[1] << 16) | ((uint32_t)b[2] << 8) | b[3]);
}

int smc_key_at(int index, char out[5]) {
    SMCParam in = {0}, o = {0};
    in.data8 = kCmdKeyFromIndex;
    in.data32 = (uint32_t)index;
    if (smc_call(&in, &o)) return -1;
    unfourcc(o.key, out);
    return 0;
}

int smc_read(const char *key, double *value, char type[5]) {
    if (!conn || strlen(key) != 4) return -1;
    SMCKeyInfo info; unsigned char b[32];
    if (smc_raw(fourcc(key), &info, b)) return -1;
    unfourcc(info.dataType, type);
    uint32_t n = info.dataSize;
    if (!strcmp(type, "flt ") && n == 4) { float f; memcpy(&f, b, 4); *value = f; }
    else if (!strcmp(type, "sp78") && n == 2) { *value = (int16_t)((b[0] << 8) | b[1]) / 256.0; }
    else if (!strcmp(type, "fpe2") && n == 2) { *value = ((b[0] << 8) | b[1]) / 4.0; }
    else if (!strcmp(type, "ui8 ") && n == 1) { *value = b[0]; }
    else if (!strcmp(type, "ui16") && n == 2) { *value = (b[0] << 8) | b[1]; }
    else if (!strcmp(type, "ui32") && n == 4) { *value = ((uint32_t)b[0] << 24) | (b[1] << 16) | (b[2] << 8) | b[3]; }
    else return -2;
    return 0;
}

// ---------- HID ----------

typedef struct __IOHIDEvent *IOHIDEventRef;
typedef struct __IOHIDServiceClient *IOHIDServiceClientRef;
typedef struct __IOHIDEventSystemClient *IOHIDEventSystemClientRef;
extern IOHIDEventSystemClientRef IOHIDEventSystemClientCreate(CFAllocatorRef);
extern int IOHIDEventSystemClientSetMatching(IOHIDEventSystemClientRef, CFDictionaryRef);
extern CFArrayRef IOHIDEventSystemClientCopyServices(IOHIDEventSystemClientRef);
extern IOHIDEventRef IOHIDServiceClientCopyEvent(IOHIDServiceClientRef, int64_t, int32_t, int64_t);
extern CFTypeRef IOHIDServiceClientCopyProperty(IOHIDServiceClientRef, CFStringRef);
extern double IOHIDEventGetFloatValue(IOHIDEventRef, int32_t);

#define kHIDTemperatureEvent 15

int hid_temperatures(char *names, int nameLen, double *values, int max) {
    if (!names || !values || nameLen < 2 || max < 1) return 0;
    memset(names, 0, (size_t)max * nameLen);
    static IOHIDEventSystemClientRef client = NULL;
    if (!client) {
        client = IOHIDEventSystemClientCreate(kCFAllocatorDefault);
        if (!client) return 0;
        int page = 0xff00, usage = 5;
        CFNumberRef p = CFNumberCreate(NULL, kCFNumberIntType, &page);
        CFNumberRef u = CFNumberCreate(NULL, kCFNumberIntType, &usage);
        const void *k[] = { CFSTR("PrimaryUsagePage"), CFSTR("PrimaryUsage") };
        const void *v[] = { p, u };
        CFDictionaryRef match = CFDictionaryCreate(NULL, k, v, 2, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
        IOHIDEventSystemClientSetMatching(client, match);
        CFRelease(match); CFRelease(p); CFRelease(u);
    }
    CFArrayRef services = IOHIDEventSystemClientCopyServices(client);
    if (!services) return 0;
    int count = 0;
    for (CFIndex i = 0; i < CFArrayGetCount(services) && count < max; i++) {
        IOHIDServiceClientRef s = (IOHIDServiceClientRef)CFArrayGetValueAtIndex(services, i);
        CFTypeRef name = IOHIDServiceClientCopyProperty(s, CFSTR("Product"));
        IOHIDEventRef ev = IOHIDServiceClientCopyEvent(s, kHIDTemperatureEvent, 0, 0);
        if (name && ev && CFGetTypeID(name) == CFStringGetTypeID()) {
            char *dest = names + (size_t)count * nameLen;
            // Si el nombre no cabe o no se puede convertir, se descarta el sensor.
            if (CFStringGetCString((CFStringRef)name, dest, nameLen, kCFStringEncodingUTF8)) {
                dest[nameLen - 1] = 0;
                values[count] = IOHIDEventGetFloatValue(ev, kHIDTemperatureEvent << 16);
                count++;
            }
        }
        if (ev) CFRelease(ev);
        if (name) CFRelease(name);
    }
    CFRelease(services);
    return count;
}
