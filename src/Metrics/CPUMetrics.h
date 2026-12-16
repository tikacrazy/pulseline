#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef struct {
    double totalPercent;
    double userPercent;
    double systemPercent;
    double idlePercent;
} PulselineCPUUsage;

/// Pure calculation of CPU usage % from tick deltas. Avoids division by zero.
PulselineCPUUsage PulselineComputeCPUUsage(uint64_t userDelta,
                                           uint64_t systemDelta,
                                           uint64_t niceDelta,
                                           uint64_t idleDelta);

@interface CPUReading : NSObject
@property (nonatomic, assign) double totalPercent;
@property (nonatomic, assign) double userPercent;
@property (nonatomic, assign) double systemPercent;
@property (nonatomic, assign) double idlePercent;
@property (nonatomic, assign) BOOL hasPEBreakdown;
@property (nonatomic, assign) double pCorePercent;
@property (nonatomic, assign) double eCorePercent;
@property (nonatomic, assign) NSInteger pCoreCount;
@property (nonatomic, assign) NSInteger eCoreCount;
@property (nonatomic, assign) double load1m;
@property (nonatomic, assign) double load5m;
@property (nonatomic, assign) double load15m;
@property (nonatomic, assign) NSTimeInterval uptimeSeconds;
@end

@interface CPUMetrics : NSObject

- (nullable CPUReading *)sample;

@end

NS_ASSUME_NONNULL_END
