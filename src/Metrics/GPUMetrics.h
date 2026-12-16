#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Pure parser for IOKit IOAccelerator PerformanceStatistics dictionary.
BOOL PulselineParseGPUPerformanceStats(NSDictionary * _Nullable stats,
                                       double * _Nullable outUtilPercent,
                                       uint64_t * _Nullable outInUseBytes);

@interface GPUReading : NSObject
@property (nonatomic, assign) BOOL available;
@property (nonatomic, copy, nullable) NSString *modelName;
@property (nonatomic, assign) double utilizationPercent;
@property (nonatomic, assign) uint64_t inUseMemoryBytes;
@end

@interface GPUMetrics : NSObject
- (nullable GPUReading *)sample;
@end

NS_ASSUME_NONNULL_END
