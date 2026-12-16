#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, PulselineMemoryPressureLevel) {
    PulselineMemoryPressureNormal = 1,
    PulselineMemoryPressureWarning = 2,
    PulselineMemoryPressureCritical = 4
};

typedef struct {
    uint64_t totalBytes;
    uint64_t usedBytes;
    uint64_t appBytes;
    uint64_t wiredBytes;
    uint64_t compressedBytes;
    uint64_t cachedBytes;
    double usedPercent;
} PulselineMemoryBreakdown;

/// Pure calculation matching Activity Monitor's "Memory Used" formula:
/// appBytes        = (internal_page_count - purgeable_count) * pageSize
/// wiredBytes      = wire_count * pageSize
/// compressedBytes = compressor_page_count * pageSize
/// usedBytes       = appBytes + wiredBytes + compressedBytes
/// cachedBytes     = (external_page_count + purgeable_count) * pageSize
PulselineMemoryBreakdown PulselineComputeMemoryStats(uint64_t totalBytes,
                                                     uint64_t pageSize,
                                                     uint64_t internalPages,
                                                     uint64_t purgeablePages,
                                                     uint64_t wirePages,
                                                     uint64_t compressorPages,
                                                     uint64_t externalPages);

PulselineMemoryPressureLevel PulselineParseMemoryPressureLevel(int rawLevel);

@interface MemoryReading : NSObject
@property (nonatomic, assign) uint64_t totalBytes;
@property (nonatomic, assign) uint64_t usedBytes;
@property (nonatomic, assign) uint64_t appBytes;
@property (nonatomic, assign) uint64_t wiredBytes;
@property (nonatomic, assign) uint64_t compressedBytes;
@property (nonatomic, assign) uint64_t cachedBytes;
@property (nonatomic, assign) uint64_t swapUsedBytes;
@property (nonatomic, assign) uint64_t swapTotalBytes;
@property (nonatomic, assign) double usedPercent;
@property (nonatomic, assign) PulselineMemoryPressureLevel pressureLevel;
@end

@interface MemoryMetrics : NSObject
- (nullable MemoryReading *)sample;
@end

NS_ASSUME_NONNULL_END
