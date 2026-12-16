#import "Prefs.h"

NSString * const PulselineCheckForUpdatesKey  = @"PulselineCheckForUpdates";
NSString * const PulselineMenuDisplayStyleKey = @"PulselineMenuDisplayStyle";
NSString * const PulselinePollIntervalKey     = @"PulselinePollInterval";
NSString * const PulselineNetworkUseBitsKey   = @"PulselineNetworkUseBits";

NSString * const PulselineShowCPUKey          = @"PulselineShowCPU";
NSString * const PulselineShowGPUKey          = @"PulselineShowGPU";
NSString * const PulselineShowRAMKey          = @"PulselineShowRAM";
NSString * const PulselineShowNetworkKey      = @"PulselineShowNetwork";
NSString * const PulselineShowDiskKey         = @"PulselineShowDisk";
NSString * const PulselineShowBatteryKey      = @"PulselineShowBattery";

NSString * const PulselinePanelShowCPUKey     = @"PulselinePanelShowCPU";
NSString * const PulselinePanelShowGPUKey     = @"PulselinePanelShowGPU";
NSString * const PulselinePanelShowRAMKey     = @"PulselinePanelShowRAM";
NSString * const PulselinePanelShowNetworkKey = @"PulselinePanelShowNetwork";
NSString * const PulselinePanelShowDiskKey    = @"PulselinePanelShowDisk";
NSString * const PulselinePanelShowBatteryKey = @"PulselinePanelShowBattery";
NSString * const PulselinePanelShowTopAppsKey = @"PulselinePanelShowTopApps";

NSString * const PulselineOrangeThresholdKey  = @"PulselineOrangeThreshold";
NSString * const PulselineRedThresholdKey     = @"PulselineRedThreshold";

NSString * const PulselinePrefsDidChangeNotification = @"PulselinePrefsDidChangeNotification";

@implementation PulselinePrefs

+ (void)registerDefaults {
    [[NSUserDefaults standardUserDefaults] registerDefaults:@{
        PulselineCheckForUpdatesKey: @YES,
        PulselineMenuDisplayStyleKey: @(PulselineMenuDisplayStyleCompactText),
        PulselinePollIntervalKey: @2.0,
        PulselineNetworkUseBitsKey: @NO,
        PulselineShowCPUKey: @YES,
        PulselineShowGPUKey: @NO,
        PulselineShowRAMKey: @YES,
        PulselineShowNetworkKey: @YES,
        PulselineShowDiskKey: @NO,
        PulselineShowBatteryKey: @NO,
        PulselinePanelShowCPUKey: @YES,
        PulselinePanelShowGPUKey: @YES,
        PulselinePanelShowRAMKey: @YES,
        PulselinePanelShowNetworkKey: @YES,
        PulselinePanelShowDiskKey: @YES,
        PulselinePanelShowBatteryKey: @YES,
        PulselinePanelShowTopAppsKey: @YES,
        PulselineOrangeThresholdKey: @80.0,
        PulselineRedThresholdKey: @95.0
    }];
}

+ (PulselineMenuDisplayStyle)menuDisplayStyle {
    NSInteger v = [[NSUserDefaults standardUserDefaults] integerForKey:PulselineMenuDisplayStyleKey];
    if (v < 0 || v > 2) return PulselineMenuDisplayStyleCompactText;
    return (PulselineMenuDisplayStyle)v;
}

+ (NSTimeInterval)pollIntervalSeconds {
    double v = [[NSUserDefaults standardUserDefaults] doubleForKey:PulselinePollIntervalKey];
    if (v <= 1.0) return 1.0;
    if (v >= 5.0) return 5.0;
    return 2.0;
}

+ (BOOL)networkUseBits { return [[NSUserDefaults standardUserDefaults] boolForKey:PulselineNetworkUseBitsKey]; }
+ (BOOL)showCPUInMenu { return [[NSUserDefaults standardUserDefaults] boolForKey:PulselineShowCPUKey]; }
+ (BOOL)showGPUInMenu { return [[NSUserDefaults standardUserDefaults] boolForKey:PulselineShowGPUKey]; }
+ (BOOL)showRAMInMenu { return [[NSUserDefaults standardUserDefaults] boolForKey:PulselineShowRAMKey]; }
+ (BOOL)showNetworkInMenu { return [[NSUserDefaults standardUserDefaults] boolForKey:PulselineShowNetworkKey]; }
+ (BOOL)showDiskInMenu { return [[NSUserDefaults standardUserDefaults] boolForKey:PulselineShowDiskKey]; }
+ (BOOL)showBatteryInMenu { return [[NSUserDefaults standardUserDefaults] boolForKey:PulselineShowBatteryKey]; }

+ (double)orangeThresholdPercent {
    double v = [[NSUserDefaults standardUserDefaults] doubleForKey:PulselineOrangeThresholdKey];
    return (v >= 50.0 && v <= 95.0) ? v : 80.0;
}

+ (double)redThresholdPercent {
    double v = [[NSUserDefaults standardUserDefaults] doubleForKey:PulselineRedThresholdKey];
    return (v >= 60.0 && v <= 100.0) ? v : 95.0;
}

+ (NSNumberFormatter *)decimalFormatter:(NSInteger)decimals {
    NSNumberFormatter *fmt = [[NSNumberFormatter alloc] init];
    fmt.numberStyle = NSNumberFormatterDecimalStyle;
    fmt.minimumFractionDigits = decimals;
    fmt.maximumFractionDigits = decimals;
    return fmt;
}

+ (NSString *)formatBytes:(uint64_t)bytes {
    double val = (double)bytes;
    if (val < 1024.0) return [NSString stringWithFormat:@"%llu B", bytes];
    if (val < 1024.0 * 1024.0) return [NSString stringWithFormat:@"%.0f KB", val / 1024.0];
    if (val < 1024.0 * 1024.0 * 1024.0) {
        NSString *s = [[self decimalFormatter:1] stringFromNumber:@(val / (1024.0 * 1024.0))];
        return [NSString stringWithFormat:@"%@ MB", s];
    }
    NSString *s = [[self decimalFormatter:2] stringFromNumber:@(val / (1024.0 * 1024.0 * 1024.0))];
    return [NSString stringWithFormat:@"%@ GB", s];
}

+ (NSString *)formatRateBytesPerSec:(double)bytesPerSec {
    if (bytesPerSec < 0) bytesPerSec = 0;
    BOOL useBits = [self networkUseBits];
    double v = useBits ? (bytesPerSec * 8.0) : bytesPerSec;
    NSString *unitSuffix = useBits ? @"b/s" : @"B/s";

    if (v < 1000.0) {
        return [NSString stringWithFormat:@"%.0f %@", v, unitSuffix];
    }
    if (v < 1000.0 * 1000.0) {
        NSString *s = [[self decimalFormatter:1] stringFromNumber:@(v / 1000.0)];
        return [NSString stringWithFormat:@"%@ K%@", s, unitSuffix];
    }
    if (v < 1000.0 * 1000.0 * 1000.0) {
        NSString *s = [[self decimalFormatter:1] stringFromNumber:@(v / (1000.0 * 1000.0))];
        return [NSString stringWithFormat:@"%@ M%@", s, unitSuffix];
    }
    NSString *s = [[self decimalFormatter:1] stringFromNumber:@(v / (1000.0 * 1000.0 * 1000.0))];
    return [NSString stringWithFormat:@"%@ G%@", s, unitSuffix];
}

+ (NSString *)formatRateFixedWidth:(double)bytesPerSec {
    NSString *raw = [self formatRateBytesPerSec:bytesPerSec];
    // Pad to 8 chars with leading spaces so menu bar width stays stable with monospaced digits.
    if (raw.length < 8) {
        return [[@"" stringByPaddingToLength:(8 - raw.length) withString:@" " startingAtIndex:0] stringByAppendingString:raw];
    }
    return raw;
}

+ (NSString *)formatDuration:(NSTimeInterval)seconds {
    if (seconds < 0) seconds = 0;
    NSInteger total = (NSInteger)seconds;
    NSInteger days = total / 86400;
    NSInteger hrs = (total % 86400) / 3600;
    NSInteger mins = (total % 3600) / 60;
    if (days > 0) return [NSString stringWithFormat:@"%ldd %ldh %ldm", (long)days, (long)hrs, (long)mins];
    if (hrs > 0) return [NSString stringWithFormat:@"%ldh %ldm", (long)hrs, (long)mins];
    return [NSString stringWithFormat:@"%ldm", (long)mins];
}

@end
