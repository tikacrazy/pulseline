#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef struct {
    uint64_t deltaReadBytes;
    uint64_t deltaWriteBytes;
    double readBytesPerSec;
    double writeBytesPerSec;
} PulselineDiskThroughput;

PulselineDiskThroughput PulselineComputeDiskThroughput(uint64_t prevRead,
                                                       uint64_t prevWrite,
                                                       uint64_t curRead,
                                                       uint64_t curWrite,
                                                       double elapsedSeconds);

@interface DiskVolumeInfo : NSObject
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *mountPoint;
@property (nonatomic, assign) uint64_t totalBytes;
@property (nonatomic, assign) uint64_t freeBytes;
@property (nonatomic, assign) uint64_t usedBytes;
@property (nonatomic, assign) double usedPercent;
@end

@interface DiskReading : NSObject
@property (nonatomic, assign) double readBytesPerSec;
@property (nonatomic, assign) double writeBytesPerSec;
@property (nonatomic, copy) NSArray<DiskVolumeInfo *> *volumes;
@property (nonatomic, assign) double rootUsedPercent;
@property (nonatomic, assign) uint64_t rootFreeBytes;
@property (nonatomic, assign) uint64_t rootTotalBytes;
@end

@interface DiskMetrics : NSObject
- (nullable DiskReading *)sample;
@end

NS_ASSUME_NONNULL_END
