#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, PulselineMenuDisplayStyle) {
    PulselineMenuDisplayStyleCompactText = 0,
    PulselineMenuDisplayStyleTwoLines = 1,
    PulselineMenuDisplayStyleMiniChart = 2
};

extern NSString * const PulselineCheckForUpdatesKey;
extern NSString * const PulselineMenuDisplayStyleKey;
extern NSString * const PulselinePollIntervalKey;
extern NSString * const PulselineNetworkUseBitsKey;

extern NSString * const PulselineShowCPUKey;
extern NSString * const PulselineShowGPUKey;
extern NSString * const PulselineShowRAMKey;
extern NSString * const PulselineShowNetworkKey;
extern NSString * const PulselineShowDiskKey;
extern NSString * const PulselineShowBatteryKey;

extern NSString * const PulselinePanelShowCPUKey;
extern NSString * const PulselinePanelShowGPUKey;
extern NSString * const PulselinePanelShowRAMKey;
extern NSString * const PulselinePanelShowNetworkKey;
extern NSString * const PulselinePanelShowDiskKey;
extern NSString * const PulselinePanelShowBatteryKey;
extern NSString * const PulselinePanelShowTopAppsKey;

extern NSString * const PulselineOrangeThresholdKey;
extern NSString * const PulselineRedThresholdKey;

extern NSString * const PulselinePrefsDidChangeNotification;

@interface PulselinePrefs : NSObject

+ (void)registerDefaults;
+ (PulselineMenuDisplayStyle)menuDisplayStyle;
+ (NSTimeInterval)pollIntervalSeconds;
+ (BOOL)networkUseBits;

+ (BOOL)showCPUInMenu;
+ (BOOL)showGPUInMenu;
+ (BOOL)showRAMInMenu;
+ (BOOL)showNetworkInMenu;
+ (BOOL)showDiskInMenu;
+ (BOOL)showBatteryInMenu;

+ (double)orangeThresholdPercent;
+ (double)redThresholdPercent;

+ (NSString *)formatBytes:(uint64_t)bytes;
+ (NSString *)formatRateBytesPerSec:(double)bytesPerSec;
+ (NSString *)formatRateFixedWidth:(double)bytesPerSec;
+ (NSString *)formatDuration:(NSTimeInterval)seconds;

@end

NS_ASSUME_NONNULL_END
