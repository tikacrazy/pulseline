#import "MemoryMetrics.h"
#import <mach/mach.h>
#import <mach/mach_host.h>
#import <sys/sysctl.h>

PulselineMemoryBreakdown PulselineComputeMemoryStats(uint64_t totalBytes,
                                                     uint64_t pageSize,
                                                     uint64_t internalPages,
                                                     uint64_t purgeablePages,
                                                     uint64_t wirePages,
                                                     uint64_t compressorPages,
                                                     uint64_t externalPages) {
    PulselineMemoryBreakdown b = {0};
    b.totalBytes = totalBytes;
    uint64_t appPages = (internalPages >= purgeablePages) ? (internalPages - purgeablePages) : 0;
    b.appBytes = appPages * pageSize;
    b.wiredBytes = wirePages * pageSize;
    b.compressedBytes = compressorPages * pageSize;
    b.cachedBytes = (externalPages + purgeablePages) * pageSize;
    b.usedBytes = b.appBytes + b.wiredBytes + b.compressedBytes;
    if (totalBytes > 0) {
        b.usedPercent = ((double)b.usedBytes / (double)totalBytes) * 100.0;
        if (b.usedPercent > 100.0) b.usedPercent = 100.0;
    }
    return b;
}

PulselineMemoryPressureLevel PulselineParseMemoryPressureLevel(int rawLevel) {
    if (rawLevel >= 4) return PulselineMemoryPressureCritical;
    if (rawLevel >= 2) return PulselineMemoryPressureWarning;
    return PulselineMemoryPressureNormal;
}

@implementation MemoryReading
@end

@implementation MemoryMetrics

- (nullable MemoryReading *)sample {
    uint64_t totalBytes = 0;
    size_t sz = sizeof(totalBytes);
    if (sysctlbyname("hw.memsize", &totalBytes, &sz, NULL, 0) != 0 || totalBytes == 0) {
        return nil;
    }

    vm_statistics64_data_t vmStats;
    mach_msg_type_number_t count = HOST_VM_INFO64_COUNT;
    kern_return_t kr = host_statistics64(mach_host_self(), HOST_VM_INFO64, (host_info64_t)&vmStats, &count);
    if (kr != KERN_SUCCESS) {
        return nil;
    }

    vm_size_t pageSize = 0;
    host_page_size(mach_host_self(), &pageSize);
    if (pageSize == 0) pageSize = 16384;

    PulselineMemoryBreakdown bd = PulselineComputeMemoryStats(totalBytes,
                                                              (uint64_t)pageSize,
                                                              vmStats.internal_page_count,
                                                              vmStats.purgeable_count,
                                                              vmStats.wire_count,
                                                              vmStats.compressor_page_count,
                                                              vmStats.external_page_count);

    MemoryReading *reading = [[MemoryReading alloc] init];
    reading.totalBytes = bd.totalBytes;
    reading.usedBytes = bd.usedBytes;
    reading.appBytes = bd.appBytes;
    reading.wiredBytes = bd.wiredBytes;
    reading.compressedBytes = bd.compressedBytes;
    reading.cachedBytes = bd.cachedBytes;
    reading.usedPercent = bd.usedPercent;

    struct xsw_usage swap;
    size_t swapSz = sizeof(swap);
    if (sysctlbyname("vm.swapusage", &swap, &swapSz, NULL, 0) == 0) {
        reading.swapUsedBytes = swap.xsu_used;
        reading.swapTotalBytes = swap.xsu_total;
    }

    int pressure = 1;
    size_t pSz = sizeof(pressure);
    if (sysctlbyname("kern.memorystatus_vm_pressure_level", &pressure, &pSz, NULL, 0) == 0) {
        reading.pressureLevel = PulselineParseMemoryPressureLevel(pressure);
    } else {
        reading.pressureLevel = PulselineMemoryPressureNormal;
    }

    return reading;
}

@end
