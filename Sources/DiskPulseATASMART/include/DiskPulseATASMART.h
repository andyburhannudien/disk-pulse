#ifndef DISK_PULSE_ATA_SMART_H
#define DISK_PULSE_ATA_SMART_H

#include <stdint.h>
#include <stdbool.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct {
    uint8_t attribute_id;
    uint16_t flags;
    uint8_t current_value;
    uint8_t worst_value;
    uint64_t raw_value;
} DiskPulseATAAttribute;

typedef struct {
    bool found;
    bool smart_capable;
    bool threshold_exceeded;
    int attribute_count;
    DiskPulseATAAttribute attributes[30];
} DiskPulseATASMARTResult;

/// Reads ATA S.M.A.R.T. attributes for a BSD whole-disk name (e.g. "disk1") via IOKit ATASMARTLib.
DiskPulseATASMARTResult diskpulse_read_ata_smart(const char *bsd_name);

#ifdef __cplusplus
}
#endif

#endif

