#import "GPUMetrics.h"
#import <IOKit/IOKitLib.h>

BOOL PulselineParseGPUPerformanceStats(NSDictionary *stats,
                                       double *outUtilPercent,
                                       uint64_t *outInUseBytes) {
    if (![stats isKindOfClass:[NSDictionary class]]) return NO;

    NSNumber *utilNum = stats[@"Device Utilization %"];
    if (![utilNum isKindOfClass:[NSNumber class]]) {
        utilNum = stats[@"Renderer Utilization %"];
    }
    if (![utilNum isKindOfClass:[NSNumber class]]) {
        return NO;
    }

    double u = utilNum.doubleValue;
    if (u < 0.0) u = 0.0;
    if (u > 100.0) u = 100.0;
    if (outUtilPercent) *outUtilPercent = u;

    if (outInUseBytes) {
        NSNumber *mem = stats[@"In use system memory"];
        if (![mem isKindOfClass:[NSNumber class]]) {
            mem = stats[@"Alloc system memory"];
        }
        *outInUseBytes = [mem isKindOfClass:[NSNumber class]] ? mem.unsignedLongLongValue : 0;
    }
    return YES;
}

@implementation GPUReading
@end

@implementation GPUMetrics

- (nullable GPUReading *)sample {
    CFMutableDictionaryRef match = IOServiceMatching("IOAccelerator");
    if (!match) return nil;

    io_iterator_t iter = IO_OBJECT_NULL;
    kern_return_t kr = IOServiceGetMatchingServices(kIOMainPortDefault, match, &iter);
    if (kr != KERN_SUCCESS) return nil;

    GPUReading *best = nil;
    io_registry_entry_t entry;
    while ((entry = IOIteratorNext(iter)) != IO_OBJECT_NULL) {
        CFDictionaryRef perfRef = IORegistryEntryCreateCFProperty(entry, CFSTR("PerformanceStatistics"), kCFAllocatorDefault, 0);
        if (perfRef && CFGetTypeID(perfRef) == CFDictionaryGetTypeID()) {
            NSDictionary *stats = (__bridge NSDictionary *)perfRef;
            double util = 0.0;
            uint64_t inUse = 0;
            if (PulselineParseGPUPerformanceStats(stats, &util, &inUse)) {
                GPUReading *r = [[GPUReading alloc] init];
                r.available = YES;
                r.utilizationPercent = util;
                r.inUseMemoryBytes = inUse;

                CFTypeRef modelRef = IORegistryEntryCreateCFProperty(entry, CFSTR("model"), kCFAllocatorDefault, 0);
                if (modelRef) {
                    if (CFGetTypeID(modelRef) == CFStringGetTypeID()) {
                        r.modelName = (__bridge NSString *)modelRef;
                    } else if (CFGetTypeID(modelRef) == CFDataGetTypeID()) {
                        NSData *d = (__bridge NSData *)modelRef;
                        NSString *s = [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding];
                        r.modelName = [s stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"\0 \n\r"]];
                    }
                    CFRelease(modelRef);
                }

                if (!best || r.utilizationPercent > best.utilizationPercent) {
                    best = r;
                }
            }
        }
        if (perfRef) CFRelease(perfRef);
        IOObjectRelease(entry);
    }
    IOObjectRelease(iter);
    return best;
}

@end
