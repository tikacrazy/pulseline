#import <Foundation/Foundation.h>
#import "CPUMetrics.h"
#import "MemoryMetrics.h"
#import "NetworkMetrics.h"
#import "DiskMetrics.h"
#import "GPUMetrics.h"
#import "BatteryMetrics.h"
#import "ProcessMetrics.h"

NS_ASSUME_NONNULL_BEGIN

extern NSString * const PulselineMetricsDidUpdateNotification;

@interface MetricsSnapshot : NSObject
@property (nonatomic, strong, nullable) CPUReading *cpu;
@property (nonatomic, strong, nullable) MemoryReading *memory;
@property (nonatomic, strong, nullable) NetworkReading *network;
@property (nonatomic, strong, nullable) DiskReading *disk;
@property (nonatomic, strong, nullable) GPUReading *gpu;
@property (nonatomic, strong, nullable) BatteryReading *battery;
@property (nonatomic, strong, nullable) ProcessReading *processes;
@property (nonatomic, copy) NSArray<NSNumber *> *cpuHistory;
@property (nonatomic, copy) NSArray<NSNumber *> *ramHistory;
@property (nonatomic, copy) NSArray<NSNumber *> *gpuHistory;
@property (nonatomic, copy) NSArray<NSNumber *> *netDownHistory;
@property (nonatomic, copy) NSArray<NSNumber *> *netUpHistory;
@end

@interface MetricsMonitor : NSObject

@property (nonatomic, strong, readonly, nullable) MetricsSnapshot *latestSnapshot;
@property (nonatomic, assign) BOOL fullScanEnabled;

+ (instancetype)sharedMonitor;
- (void)start;
- (void)stop;
- (void)refreshNow;

@end

NS_ASSUME_NONNULL_END
