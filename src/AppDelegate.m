#import "AppDelegate.h"
#import "Prefs.h"
#import "MetricsMonitor.h"
#import "StatusItemController.h"
#import "SettingsWindowController.h"
#import "UpdateChecker.h"
#import <ServiceManagement/ServiceManagement.h>

@interface AppDelegate ()
@property (nonatomic, strong) StatusItemController *statusController;
@property (nonatomic, strong) SettingsWindowController *settingsController;
@property (nonatomic, strong) UpdateChecker *updateChecker;
@end

@implementation AppDelegate

- (void)applicationDidFinishLaunching:(NSNotification *)notification {
    [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
    [PulselinePrefs registerDefaults];

    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    if (![ud boolForKey:@"PulselineDidSetupLoginItem"]) {
        [ud setBool:YES forKey:@"PulselineDidSetupLoginItem"];
        NSError *err = nil;
        [[SMAppService mainAppService] registerAndReturnError:&err];
    }

    self.updateChecker = [[UpdateChecker alloc] initWithRepository:@"tikacrazy/pulseline" defaultsPrefix:@"Pulseline"];
    self.statusController = [[StatusItemController alloc] init];

    __weak typeof(self) weakSelf = self;
    self.statusController.onOpenSettings = ^{
        [weakSelf.statusController closePopover];
        if (!weakSelf.settingsController) {
            weakSelf.settingsController = [[SettingsWindowController alloc] init];
        }
        [weakSelf.settingsController showSettings];
    };
    self.statusController.onCheckForUpdates = ^{
        [weakSelf.updateChecker checkNow];
    };

    [[MetricsMonitor sharedMonitor] start];

    if ([[NSUserDefaults standardUserDefaults] boolForKey:PulselineCheckForUpdatesKey]) {
        [self.updateChecker checkInBackgroundIfDue];
    }
}

- (void)applicationWillTerminate:(NSNotification *)notification {
    [[MetricsMonitor sharedMonitor] stop];
}

@end
