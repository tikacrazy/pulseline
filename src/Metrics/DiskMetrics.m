#import "DiskMetrics.h"
#import <IOKit/IOKitLib.h>
#include <time.h>

PulselineDiskThroughput PulselineComputeDiskThroughput(uint64_t prevRead,
                                                       uint64_t prevWrite,
                                                       uint64_t curRead,
                                                       uint64_t curWrite,
                                                       double elapsedSeconds) {
    PulselineDiskThroughput t = {0, 0, 0.0, 0.0};
    t.deltaReadBytes = (curRead >= prevRead) ? (curRead - prevRead) : 0;
    t.deltaWriteBytes = (curWrite >= prevWrite) ? (curWrite - prevWrite) : 0;
    if (elapsedSeconds > 0.001) {
        t.readBytesPerSec = (double)t.deltaReadBytes / elapsedSeconds;
        t.writeBytesPerSec = (double)t.deltaWriteBytes / elapsedSeconds;
    }
    return t;
}

@implementation DiskVolumeInfo
@end

@implementation DiskReading
@end

@implementation DiskMetrics {
    BOOL _hasBaseline;
    uint64_t _prevReadBytes;
    uint64_t _prevWriteBytes;
    uint64_t _prevTimeNs;
}

- (BOOL)readTotalIOBytesRead:(uint64_t *)outRead written:(uint64_t *)outWrite {
    CFMutableDictionaryRef match = IOServiceMatching("IOBlockStorageDriver");
    if (!match) return NO;

    io_iterator_t iter = IO_OBJECT_NULL;
    kern_return_t kr = IOServiceGetMatchingServices(kIOMainPortDefault, match, &iter);
    if (kr != KERN_SUCCESS) return NO;

    uint64_t totalRead = 0;
    uint64_t totalWrite = 0;
    io_registry_entry_t entry;
    while ((entry = IOIteratorNext(iter)) != IO_OBJECT_NULL) {
        CFDictionaryRef stats = IORegistryEntryCreateCFProperty(entry, CFSTR("Statistics"), kCFAllocatorDefault, 0);
        if (stats && CFGetTypeID(stats) == CFDictionaryGetTypeID()) {
            NSDictionary *dict = (__bridge NSDictionary *)stats;
            NSNumber *rb = dict[@"Bytes (Read)"];
            NSNumber *wb = dict[@"Bytes (Write)"];
            if ([rb isKindOfClass:[NSNumber class]]) totalRead += rb.unsignedLongLongValue;
            if ([wb isKindOfClass:[NSNumber class]]) totalWrite += wb.unsignedLongLongValue;
        }
        if (stats) CFRelease(stats);
        IOObjectRelease(entry);
    }
    IOObjectRelease(iter);

    *outRead = totalRead;
    *outWrite = totalWrite;
    return YES;
}

- (NSArray<DiskVolumeInfo *> *)readMountedVolumes {
    NSArray<NSURLResourceKey> *keys = @[
        NSURLVolumeNameKey,
        NSURLVolumeTotalCapacityKey,
        NSURLVolumeAvailableCapacityForImportantUsageKey,
        NSURLVolumeAvailableCapacityKey
    ];
    NSArray<NSURL *> *urls = [[NSFileManager defaultManager]
                              mountedVolumeURLsIncludingResourceValuesForKeys:keys
                              options:NSVolumeEnumerationSkipHiddenVolumes];
    NSMutableArray<DiskVolumeInfo *> *result = [NSMutableArray array];
    for (NSURL *url in urls) {
        NSString *path = url.path;
        if (!path) continue;
        if ([path hasPrefix:@"/System/Volumes"]) continue;

        NSDictionary *vals = [url resourceValuesForKeys:keys error:nil];
        NSNumber *totalNum = vals[NSURLVolumeTotalCapacityKey];
        NSNumber *freeNum = vals[NSURLVolumeAvailableCapacityForImportantUsageKey] ?: vals[NSURLVolumeAvailableCapacityKey];
        if (!totalNum || totalNum.unsignedLongLongValue == 0) continue;

        uint64_t total = totalNum.unsignedLongLongValue;
        uint64_t avail = freeNum.unsignedLongLongValue;
        if (avail > total) avail = total;
        uint64_t used = total - avail;

        DiskVolumeInfo *info = [[DiskVolumeInfo alloc] init];
        info.name = vals[NSURLVolumeNameKey] ?: path.lastPathComponent;
        info.mountPoint = path;
        info.totalBytes = total;
        info.freeBytes = avail;
        info.usedBytes = used;
        info.usedPercent = ((double)used / (double)total) * 100.0;
        [result addObject:info];
    }
    return result;
}

- (nullable DiskReading *)sample {
    uint64_t curRead = 0, curWrite = 0;
    BOOL ioOK = [self readTotalIOBytesRead:&curRead written:&curWrite];
    uint64_t nowNs = clock_gettime_nsec_np(CLOCK_UPTIME_RAW);

    DiskReading *reading = [[DiskReading alloc] init];
    if (ioOK && _hasBaseline) {
        double elapsed = (double)(nowNs - _prevTimeNs) / 1e9;
        PulselineDiskThroughput tp = PulselineComputeDiskThroughput(_prevReadBytes, _prevWriteBytes, curRead, curWrite, elapsed);
        reading.readBytesPerSec = tp.readBytesPerSec;
        reading.writeBytesPerSec = tp.writeBytesPerSec;
    }
    if (ioOK) {
        _hasBaseline = YES;
        _prevReadBytes = curRead;
        _prevWriteBytes = curWrite;
        _prevTimeNs = nowNs;
    }

    NSArray<DiskVolumeInfo *> *vols = [self readMountedVolumes];
    reading.volumes = vols;
    for (DiskVolumeInfo *v in vols) {
        if ([v.mountPoint isEqualToString:@"/"]) {
            reading.rootUsedPercent = v.usedPercent;
            reading.rootFreeBytes = v.freeBytes;
            reading.rootTotalBytes = v.totalBytes;
            break;
        }
    }
    return reading;
}

@end
