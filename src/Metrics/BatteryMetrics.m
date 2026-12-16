#import "BatteryMetrics.h"
#import <IOKit/ps/IOPowerSources.h>
#import <IOKit/ps/IOPSKeys.h>
#import <IOKit/IOKitLib.h>
#include <math.h>

BatteryReading *PulselineParseBatteryDictionaries(NSDictionary *powerSource,
                                                  NSDictionary *smartBattery,
                                                  NSDictionary *adapterDetails) {
    BatteryReading *r = [[BatteryReading alloc] init];
    r.hasBattery = NO;
    r.timeRemainingMinutes = -1;
    r.cycleCount = -1;
    r.healthPercent = -1.0;
    r.powerWatts = NAN;
    r.adapterWatts = -1;

    if (![powerSource isKindOfClass:[NSDictionary class]] && ![smartBattery isKindOfClass:[NSDictionary class]]) {
        return r;
    }

    if ([powerSource isKindOfClass:[NSDictionary class]]) {
        NSString *type = powerSource[@kIOPSTypeKey];
        if (type && ![type isEqualToString:@kIOPSInternalBatteryType]) {
            return r;
        }
        NSNumber *isPresent = powerSource[@kIOPSIsPresentKey];
        if ([isPresent isKindOfClass:[NSNumber class]] && !isPresent.boolValue) {
            return r;
        }
        r.hasBattery = YES;

        NSNumber *curCap = powerSource[@kIOPSCurrentCapacityKey];
        NSNumber *maxCap = powerSource[@kIOPSMaxCapacityKey];
        if ([curCap isKindOfClass:[NSNumber class]] && [maxCap isKindOfClass:[NSNumber class]] && maxCap.doubleValue > 0) {
            double pct = (curCap.doubleValue / maxCap.doubleValue) * 100.0;
            if (pct < 0.0) pct = 0.0;
            if (pct > 100.0) pct = 100.0;
            r.chargePercent = pct;
        }

        NSString *powerState = powerSource[@kIOPSPowerSourceStateKey];
        r.isPluggedIn = [powerState isEqualToString:@kIOPSACPowerValue];
        NSNumber *chargingNum = powerSource[@kIOPSIsChargingKey];
        r.isCharging = [chargingNum isKindOfClass:[NSNumber class]] ? chargingNum.boolValue : NO;

        NSNumber *timeNum = r.isCharging ? powerSource[@kIOPSTimeToFullChargeKey] : powerSource[@kIOPSTimeToEmptyKey];
        if ([timeNum isKindOfClass:[NSNumber class]] && timeNum.integerValue >= 0) {
            r.timeRemainingMinutes = timeNum.integerValue;
        }
    }

    if ([smartBattery isKindOfClass:[NSDictionary class]]) {
        if (!r.hasBattery) {
            NSNumber *installed = smartBattery[@"BatteryInstalled"];
            if ([installed isKindOfClass:[NSNumber class]] && installed.boolValue) {
                r.hasBattery = YES;
            }
        }
        if (!r.hasBattery) return r;

        NSNumber *cycles = smartBattery[@"CycleCount"];
        if ([cycles isKindOfClass:[NSNumber class]] && cycles.integerValue >= 0) {
            r.cycleCount = cycles.integerValue;
        }

        NSNumber *designCap = smartBattery[@"DesignCapacity"];
        NSNumber *rawMax = smartBattery[@"AppleRawMaxCapacity"] ?: smartBattery[@"NominalChargeCapacity"];
        if ([designCap isKindOfClass:[NSNumber class]] && [rawMax isKindOfClass:[NSNumber class]] && designCap.doubleValue > 0) {
            double h = (rawMax.doubleValue / designCap.doubleValue) * 100.0;
            if (h > 100.0) h = 100.0;
            if (h >= 0.0) r.healthPercent = h;
        }

        NSNumber *voltageMv = smartBattery[@"Voltage"];
        NSNumber *amperageMa = smartBattery[@"Amperage"];
        if ([voltageMv isKindOfClass:[NSNumber class]] && [amperageMa isKindOfClass:[NSNumber class]]) {
            // Voltage in mV, Amperage in mA (signed integer; negative when discharging)
            double v = voltageMv.doubleValue / 1000.0;
            double a = (double)amperageMa.integerValue / 1000.0;
            r.powerWatts = v * a;
        }
    }

    if ([adapterDetails isKindOfClass:[NSDictionary class]]) {
        NSNumber *watts = adapterDetails[@kIOPSPowerAdapterWattsKey];
        if ([watts isKindOfClass:[NSNumber class]] && watts.integerValue > 0) {
            r.adapterWatts = watts.integerValue;
        }
    }

    return r;
}

@implementation BatteryReading
@end

@implementation BatteryMetrics

+ (BOOL)machineHasBattery {
    static BOOL sHas = NO;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        BatteryReading *r = [[[BatteryMetrics alloc] init] sample];
        sHas = r.hasBattery;
    });
    return sHas;
}

- (BatteryReading *)sample {
    NSDictionary *psDict = nil;
    CFTypeRef psInfo = IOPSCopyPowerSourcesInfo();
    if (psInfo) {
        CFArrayRef list = IOPSCopyPowerSourcesList(psInfo);
        if (list) {
            CFIndex count = CFArrayGetCount(list);
            for (CFIndex i = 0; i < count; i++) {
                CFTypeRef ps = CFArrayGetValueAtIndex(list, i);
                CFDictionaryRef desc = IOPSGetPowerSourceDescription(psInfo, ps);
                if (desc && CFGetTypeID(desc) == CFDictionaryGetTypeID()) {
                    NSDictionary *d = (__bridge NSDictionary *)desc;
                    if ([d[@kIOPSTypeKey] isEqualToString:@kIOPSInternalBatteryType]) {
                        psDict = d;
                        break;
                    }
                }
            }
            CFRelease(list);
        }
        CFRelease(psInfo);
    }

    NSDictionary *smartDict = nil;
    io_service_t batteryService = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"));
    if (batteryService != IO_OBJECT_NULL) {
        CFMutableDictionaryRef props = NULL;
        if (IORegistryEntryCreateCFProperties(batteryService, &props, kCFAllocatorDefault, 0) == KERN_SUCCESS && props) {
            smartDict = CFBridgingRelease(props);
        }
        IOObjectRelease(batteryService);
    }

    NSDictionary *adapterDict = CFBridgingRelease(IOPSCopyExternalPowerAdapterDetails());
    return PulselineParseBatteryDictionaries(psDict, smartDict, adapterDict);
}

@end
