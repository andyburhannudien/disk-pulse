#include "DiskPulseATASMART.h"

#include <CoreFoundation/CoreFoundation.h>
#include <IOKit/IOKitLib.h>
#include <IOKit/IOCFPlugIn.h>
#include <IOKit/storage/IOMedia.h>
#include <IOKit/storage/ata/ATASMARTLib.h>
#include <string.h>
#include <unistd.h>

static bool service_owns_bsd_name(io_registry_entry_t service, const char *target_bsd) {
    io_iterator_t iter = 0;
    if (IORegistryEntryCreateIterator(service, kIOServicePlane, kIORegistryIterateRecursively, &iter) != KERN_SUCCESS) {
        return false;
    }

    bool matched = false;
    io_registry_entry_t child = 0;
    while ((child = IOIteratorNext(iter)) != 0) {
        if (IOObjectConformsTo(child, kIOMediaClass)) {
            CFTypeRef whole = IORegistryEntryCreateCFProperty(child, CFSTR(kIOMediaWholeKey), kCFAllocatorDefault, 0);
            bool is_whole = (whole && CFGetTypeID(whole) == CFBooleanGetTypeID() && CFBooleanGetValue((CFBooleanRef)whole));
            if (whole) CFRelease(whole);

            if (is_whole) {
                CFTypeRef bsd = IORegistryEntryCreateCFProperty(child, CFSTR("BSD Name"), kCFAllocatorDefault, 0);
                if (bsd && CFGetTypeID(bsd) == CFStringGetTypeID()) {
                    char buf[64] = {0};
                    if (CFStringGetCString((CFStringRef)bsd, buf, sizeof(buf), kCFStringEncodingUTF8)) {
                        if (strcmp(buf, target_bsd) == 0) {
                            matched = true;
                        }
                    }
                }
                if (bsd) CFRelease(bsd);
            }
        }
        IOObjectRelease(child);
        if (matched) break;
    }

    IOObjectRelease(iter);
    return matched;
}

DiskPulseATASMARTResult diskpulse_read_ata_smart(const char *bsd_name) {
    DiskPulseATASMARTResult result;
    memset(&result, 0, sizeof(result));

    if (!bsd_name || bsd_name[0] == '\0') {
        return result;
    }

    CFMutableDictionaryRef matching = IOServiceMatching("IOAHCIBlockStorageDevice");
    if (!matching) {
        return result;
    }

    io_iterator_t iter = 0;
    if (IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iter) != KERN_SUCCESS) {
        return result;
    }

    io_service_t service = 0;
    while ((service = IOIteratorNext(iter)) != 0) {
        if (service_owns_bsd_name(service, bsd_name)) {
            result.found = true;

            CFTypeRef capable = IORegistryEntryCreateCFProperty(service, CFSTR(kIOPropertySMARTCapableKey), kCFAllocatorDefault, 0);
            if (capable && CFGetTypeID(capable) == CFBooleanGetTypeID()) {
                result.smart_capable = CFBooleanGetValue((CFBooleanRef)capable);
            }
            if (capable) CFRelease(capable);

            if (result.smart_capable) {
                IOCFPlugInInterface **plugIn = NULL;
                SInt32 score = 0;
                kern_return_t kr = IOCreatePlugInInterfaceForService(
                    service,
                    kIOATASMARTUserClientTypeID,
                    kIOCFPlugInInterfaceID,
                    &plugIn,
                    &score
                );
                if (kr != kIOReturnSuccess && !plugIn) {
                    usleep(50000);
                    kr = IOCreatePlugInInterfaceForService(
                        service,
                        kIOATASMARTUserClientTypeID,
                        kIOCFPlugInInterfaceID,
                        &plugIn,
                        &score
                    );
                }

                if (kr == kIOReturnSuccess && plugIn) {
                    IOATASMARTInterface **smart = NULL;
                    HRESULT hr = (*plugIn)->QueryInterface(
                        plugIn,
                        CFUUIDGetUUIDBytes(kIOATASMARTInterfaceID),
                        (LPVOID *)&smart
                    );

                    if (hr == S_OK && smart) {
                        ATASMARTData data;
                        memset(&data, 0, sizeof(data));
                        IOReturn read_ret = (*smart)->SMARTReadData(smart, &data);
                        if (read_ret != kIOReturnSuccess) {
                            (*smart)->SMARTEnableDisableOperations(smart, true);
                            read_ret = (*smart)->SMARTReadData(smart, &data);
                        }

                        Boolean exceeded = false;
                        if ((*smart)->SMARTReturnStatus(smart, &exceeded) == kIOReturnSuccess) {
                            result.threshold_exceeded = (exceeded != 0);
                        }

                        if (read_ret == kIOReturnSuccess) {
                            int count = 0;
                            for (int i = 0; i < 30; i++) {
                                const uint8_t *entry = &data.vendorSpecific1[2 + i * 12];
                                uint8_t attr_id = entry[0];
                                if (attr_id == 0) continue;

                                uint16_t flags = (uint16_t)entry[1] | ((uint16_t)entry[2] << 8);
                                uint8_t current = entry[3];
                                uint8_t worst = entry[4];
                                uint64_t raw = 0;
                                for (int b = 0; b < 6; b++) {
                                    raw |= ((uint64_t)entry[5 + b]) << (8 * b);
                                }

                                result.attributes[count].attribute_id = attr_id;
                                result.attributes[count].flags = flags;
                                result.attributes[count].current_value = current;
                                result.attributes[count].worst_value = worst;
                                result.attributes[count].raw_value = raw;
                                count++;
                            }
                            result.attribute_count = count;
                        }

                        (*smart)->Release(smart);
                    }
                    IODestroyPlugInInterface(plugIn);
                }
            }

            IOObjectRelease(service);
            break;
        }
        IOObjectRelease(service);
    }

    IOObjectRelease(iter);
    return result;
}

