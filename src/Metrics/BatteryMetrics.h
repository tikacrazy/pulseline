#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface BatteryReading : NSObject
@property (nonatomic, assign) BOOL hasBattery;
@property (nonatomic, assign) double chargePercent;          // 0..100
@property (nonatomic, assign) BOOL isCharging;
@property (nonatomic, assign) BOOL isPluggedIn;
@property (nonatomic, assign) NSInteger timeRemainingMinutes; // -1 if unknown / calculating
@property (nonatomic, assign) NSInteger cycleCount;           // -1 if missing
@property (nonatomic, assign) double healthPercent;          // -1 if missing (maxCap / designCap * 100)
@property (nonatomic, assign) double powerWatts;             // positive charging, negative discharging, NAN if missing
@property (nonatomic, assign) NSInteger adapterWatts;         // -1 if not connected / missing
@end

/// Pure parser from IOPS power source dict, AppleSmartBattery IORegistry dict, and adapter dict.
/// Returns a BatteryReading with hasBattery = NO if powerSource is nil or not an internal battery.
BatteryReading *PulselineParseBatteryDictionaries(NSDictionary * _Nullable powerSource,
                                                  NSDictionary * _Nullable smartBattery,
                                                  NSDictionary * _Nullable adapterDetails);

@interface BatteryMetrics : NSObject
+ (BOOL)machineHasBattery;
- (BatteryReading *)sample;
@end

NS_ASSUME_NONNULL_END
