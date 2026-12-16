#import <Cocoa/Cocoa.h>
#include <sys/types.h>

NS_ASSUME_NONNULL_BEGIN

/// Pure helper: converts mach absolute time delta to nanoseconds using mach_timebase_info numer/denom.
double PulselineMachTicksToNanoseconds(uint64_t ticks, uint32_t numer, uint32_t denom);

/// Pure helper: extracts the outermost/main .app bundle path for helper processes inside an .app bundle.
NSString * _Nullable PulselineParentAppBundlePath(NSString * _Nullable execPath);

/// Pure helper: returns YES if a process/app must NOT have a Quit button.
BOOL PulselineIsQuitProtected(NSString * _Nullable bundleId,
                              NSString * _Nullable processName,
                              NSInteger activationPolicy,
                              uid_t procUid,
                              uid_t currentUid,
                              pid_t pid,
                              pid_t selfPid);

@interface AppProcessSummary : NSObject
@property (nonatomic, copy) NSString *groupKey;
@property (nonatomic, copy) NSString *displayName;
@property (nonatomic, copy, nullable) NSString *bundleId;
@property (nonatomic, copy, nullable) NSString *bundlePath;
@property (nonatomic, strong, nullable) NSImage *icon;
@property (nonatomic, assign) double cpuPercent;
@property (nonatomic, assign) uint64_t memoryBytes;
@property (nonatomic, assign) double energyImpact;
@property (nonatomic, assign) BOOL energyIsEstimated;
@property (nonatomic, assign) BOOL canQuit;
@property (nonatomic, assign) pid_t primaryPid;
@end

/// Pure helper: aggregates per-process samples by groupKey and returns top N sorted by CPU and by RAM.
void PulselineAggregateAndSortTopApps(NSArray<AppProcessSummary *> *items,
                                      NSUInteger limit,
                                      NSArray<AppProcessSummary *> * _Nonnull * _Nonnull outTopCPU,
                                      NSArray<AppProcessSummary *> * _Nonnull * _Nonnull outTopRAM,
                                      NSArray<AppProcessSummary *> * _Nullable * _Nullable outTopEnergy);

@interface ProcessReading : NSObject
@property (nonatomic, copy) NSArray<AppProcessSummary *> *topCPUApps;
@property (nonatomic, copy) NSArray<AppProcessSummary *> *topRAMApps;
@property (nonatomic, copy) NSArray<AppProcessSummary *> *topEnergyApps;
@end

@interface ProcessMetrics : NSObject
- (ProcessReading *)sample;
- (void)resetBaseline;
@end

NS_ASSUME_NONNULL_END
