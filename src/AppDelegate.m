#import "AppDelegate.h"
#import "Prefs.h"
#import "MetricsMonitor.h"
#import "StatusItemController.h"
#import "UpdateChecker.h"

@interface AppDelegate ()
@property (nonatomic, strong) StatusItemController *statusController;
@property (nonatomic, strong) UpdateChecker *updateChecker;
@end

@implementation AppDelegate

- (void)applicationDidFinishLaunching:(NSNotification *)notification {
    [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
    [PulselinePrefs registerDefaults];

    self.updateChecker = [[UpdateChecker alloc] initWithRepository:@"tikacrazy/pulseline" defaultsPrefix:@"Pulseline"];
    self.statusController = [[StatusItemController alloc] init];

    __weak typeof(self) weakSelf = self;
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
