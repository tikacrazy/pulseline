#import "SettingsWindowController.h"
#import "SettingsKit.h"
#import "AppLanguage.h"
#import "Prefs.h"
#import "Localization.h"
#import "BatteryMetrics.h"
#import <ServiceManagement/ServiceManagement.h>

@implementation SettingsWindowController {
    NSMutableDictionary<NSString *, NSString *> *_switchKeysById;
    NSPopUpButton *_stylePopup;
    NSPopUpButton *_intervalPopup;
    NSPopUpButton *_netUnitPopup;
    NSPopUpButton *_orangePopup;
    NSPopUpButton *_redPopup;
    NSSwitch *_loginSwitch;
}

- (instancetype)init {
    NSWindow *win = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 480, 600)
                                              styleMask:(NSWindowStyleMaskTitled |
                                                         NSWindowStyleMaskClosable |
                                                         NSWindowStyleMaskMiniaturizable |
                                                         NSWindowStyleMaskResizable)
                                                backing:NSBackingStoreBuffered
                                                  defer:NO];
    win.title = L(@"Pulseline Settings");
    win.releasedWhenClosed = NO;

    self = [super initWithWindow:win];
    if (self) {
        _switchKeysById = [NSMutableDictionary dictionary];
        [self buildUI];
    }
    return self;
}

- (void)showSettings {
    [self syncFromPrefs];
    [self.window center];
    [self showWindow:nil];
    [NSApp activateIgnoringOtherApps:YES];
    [self.window makeKeyAndOrderFront:nil];
}

- (NSSwitch *)makePrefSwitchForKey:(NSString *)key {
    NSSwitch *sw = [SettingsKit switchWithTarget:self action:@selector(onBoolSwitchChanged:)];
    sw.identifier = key;
    _switchKeysById[key] = key;
    sw.state = [[NSUserDefaults standardUserDefaults] boolForKey:key] ? NSControlStateValueOn : NSControlStateValueOff;
    return sw;
}

- (void)buildUI {
    NSString *ver = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @"1.0.0";
    NSColor *rose = [NSColor colorWithSRGBRed:225/255.0 green:29/255.0 blue:72/255.0 alpha:1.0];

    NSMutableArray<NSView *> *views = [NSMutableArray array];
    [views addObject:[SettingsKit headerWithTitle:@"Pulseline"
                                         subtitle:[NSString stringWithFormat:L(@"Version %@"), ver]]];

    // 1. General
    [views addObject:[SettingsKit sectionTitle:L(@"General") symbol:@"gearshape" color:rose]];
    _loginSwitch = [SettingsKit switchWithTarget:self action:@selector(onLoginSwitchChanged:)];
    NSPopUpButton *langPopup = [AppLanguage popUpButton];
    NSSwitch *updateSwitch = [self makePrefSwitchForKey:PulselineCheckForUpdatesKey];

    [views addObject:[SettingsKit cardWithRows:@[
        [SettingsKit rowWithTitle:L(@"Launch at Login") subtitle:nil control:_loginSwitch],
        [SettingsKit rowWithTitle:L(@"Language") subtitle:nil control:langPopup],
        [SettingsKit rowWithTitle:L(@"Check for updates automatically") subtitle:nil control:updateSwitch]
    ]]];

    // 2. Menu Bar
    [views addObject:[SettingsKit sectionTitle:L(@"Menu Bar") symbol:@"menubar.rectangle" color:[NSColor systemBlueColor]]];
    _stylePopup = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    [_stylePopup addItemsWithTitles:@[L(@"Compact text"), L(@"Two lines"), L(@"Mini chart")]];
    _stylePopup.target = self;
    _stylePopup.action = @selector(onStyleChanged:);

    _orangePopup = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    for (NSNumber *v in @[@70, @75, @80, @85, @90]) {
        NSMenuItem *it = [[NSMenuItem alloc] initWithTitle:[NSString stringWithFormat:@"%ld%%", (long)v.integerValue]
                                                    action:nil
                                             keyEquivalent:@""];
        it.tag = v.integerValue;
        [_orangePopup.menu addItem:it];
    }
    _orangePopup.target = self;
    _orangePopup.action = @selector(onThresholdChanged:);

    _redPopup = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    for (NSNumber *v in @[@85, @90, @95, @98]) {
        NSMenuItem *it = [[NSMenuItem alloc] initWithTitle:[NSString stringWithFormat:@"%ld%%", (long)v.integerValue]
                                                    action:nil
                                             keyEquivalent:@""];
        it.tag = v.integerValue;
        [_redPopup.menu addItem:it];
    }
    _redPopup.target = self;
    _redPopup.action = @selector(onThresholdChanged:);

    BOOL hasBatt = [BatteryMetrics machineHasBattery];
    NSMutableArray<NSView *> *menuRows = [NSMutableArray arrayWithArray:@[
        [SettingsKit rowWithTitle:L(@"Display style") subtitle:nil control:_stylePopup],
        [SettingsKit rowWithTitle:L(@"CPU") subtitle:nil control:[self makePrefSwitchForKey:PulselineShowCPUKey]],
        [SettingsKit rowWithTitle:L(@"GPU") subtitle:nil control:[self makePrefSwitchForKey:PulselineShowGPUKey]],
        [SettingsKit rowWithTitle:L(@"RAM") subtitle:nil control:[self makePrefSwitchForKey:PulselineShowRAMKey]],
        [SettingsKit rowWithTitle:L(@"Network") subtitle:nil control:[self makePrefSwitchForKey:PulselineShowNetworkKey]],
        [SettingsKit rowWithTitle:L(@"Disk") subtitle:nil control:[self makePrefSwitchForKey:PulselineShowDiskKey]]
    ]];
    if (hasBatt) {
        [menuRows addObject:[SettingsKit rowWithTitle:L(@"Battery") subtitle:nil control:[self makePrefSwitchForKey:PulselineShowBatteryKey]]];
    }
    [menuRows addObject:[SettingsKit rowWithTitle:L(@"Warning threshold (orange)") subtitle:nil control:_orangePopup]];
    [menuRows addObject:[SettingsKit rowWithTitle:L(@"Critical threshold (red)") subtitle:nil control:_redPopup]];
    [views addObject:[SettingsKit cardWithRows:menuRows]];

    // 3. Refresh & Network
    [views addObject:[SettingsKit sectionTitle:L(@"Updates & Network") symbol:@"waveform.path.ecg" color:[NSColor systemGreenColor]]];
    _intervalPopup = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    for (NSNumber *sec in @[@1, @2, @5]) {
        NSMenuItem *it = [[NSMenuItem alloc] initWithTitle:[NSString stringWithFormat:L(@"Every %ld s"), (long)sec.integerValue]
                                                    action:nil
                                             keyEquivalent:@""];
        it.tag = sec.integerValue;
        [_intervalPopup.menu addItem:it];
    }
    _intervalPopup.target = self;
    _intervalPopup.action = @selector(onIntervalChanged:);

    _netUnitPopup = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    [_netUnitPopup addItemsWithTitles:@[L(@"Bytes (MB/s)"), L(@"Bits (Mb/s)")]];
    _netUnitPopup.target = self;
    _netUnitPopup.action = @selector(onNetUnitChanged:);

    [views addObject:[SettingsKit cardWithRows:@[
        [SettingsKit rowWithTitle:L(@"Refresh interval") subtitle:nil control:_intervalPopup],
        [SettingsKit rowWithTitle:L(@"Network units") subtitle:nil control:_netUnitPopup]
    ]]];

    // 4. Popover Panel
    [views addObject:[SettingsKit sectionTitle:L(@"Popover Panel") symbol:@"rectangle.stack" color:[NSColor systemPurpleColor]]];
    NSMutableArray<NSView *> *panelRows = [NSMutableArray arrayWithArray:@[
        [SettingsKit rowWithTitle:L(@"CPU") subtitle:nil control:[self makePrefSwitchForKey:PulselinePanelShowCPUKey]],
        [SettingsKit rowWithTitle:L(@"GPU") subtitle:nil control:[self makePrefSwitchForKey:PulselinePanelShowGPUKey]],
        [SettingsKit rowWithTitle:L(@"RAM") subtitle:nil control:[self makePrefSwitchForKey:PulselinePanelShowRAMKey]],
        [SettingsKit rowWithTitle:L(@"Network") subtitle:nil control:[self makePrefSwitchForKey:PulselinePanelShowNetworkKey]],
        [SettingsKit rowWithTitle:L(@"Disk") subtitle:nil control:[self makePrefSwitchForKey:PulselinePanelShowDiskKey]]
    ]];
    if (hasBatt) {
        [panelRows addObject:[SettingsKit rowWithTitle:L(@"Battery") subtitle:nil control:[self makePrefSwitchForKey:PulselinePanelShowBatteryKey]]];
    }
    [panelRows addObject:[SettingsKit rowWithTitle:L(@"Top Apps") subtitle:nil control:[self makePrefSwitchForKey:PulselinePanelShowTopAppsKey]]];
    [views addObject:[SettingsKit cardWithRows:panelRows]];

    NSStackView *form = [SettingsKit formWithViews:views width:440];
    [SettingsKit installForm:form inWindow:self.window];
    [self syncFromPrefs];
}

- (void)syncFromPrefs {
    _loginSwitch.state = ([SMAppService mainAppService].status == SMAppServiceStatusEnabled) ? NSControlStateValueOn : NSControlStateValueOff;
    [_stylePopup selectItemAtIndex:(NSInteger)[PulselinePrefs menuDisplayStyle]];

    NSInteger sec = (NSInteger)llround([PulselinePrefs pollIntervalSeconds]);
    [_intervalPopup selectItemWithTag:sec];
    [_netUnitPopup selectItemAtIndex:[PulselinePrefs networkUseBits] ? 1 : 0];
    [_orangePopup selectItemWithTag:(NSInteger)llround([PulselinePrefs orangeThresholdPercent])];
    [_redPopup selectItemWithTag:(NSInteger)llround([PulselinePrefs redThresholdPercent])];
}

- (void)notifyPrefsChanged {
    [[NSNotificationCenter defaultCenter] postNotificationName:PulselinePrefsDidChangeNotification object:nil];
}

- (void)onLoginSwitchChanged:(NSSwitch *)sender {
    NSError *err = nil;
    if (sender.state == NSControlStateValueOn) {
        [[SMAppService mainAppService] registerAndReturnError:&err];
    } else {
        [[SMAppService mainAppService] unregisterAndReturnError:&err];
    }
    if (err) {
        NSLog(@"Pulseline login item error: %@", err);
    }
}

- (void)onBoolSwitchChanged:(NSSwitch *)sender {
    NSString *key = sender.identifier;
    if (!key) return;
    [[NSUserDefaults standardUserDefaults] setBool:(sender.state == NSControlStateValueOn) forKey:key];
    [self notifyPrefsChanged];
}

- (void)onStyleChanged:(NSPopUpButton *)sender {
    [[NSUserDefaults standardUserDefaults] setInteger:sender.indexOfSelectedItem forKey:PulselineMenuDisplayStyleKey];
    [self notifyPrefsChanged];
}

- (void)onIntervalChanged:(NSPopUpButton *)sender {
    NSInteger sec = sender.selectedTag;
    if (sec > 0) {
        [[NSUserDefaults standardUserDefaults] setDouble:(double)sec forKey:PulselinePollIntervalKey];
        [self notifyPrefsChanged];
    }
}

- (void)onNetUnitChanged:(NSPopUpButton *)sender {
    [[NSUserDefaults standardUserDefaults] setBool:(sender.indexOfSelectedItem == 1) forKey:PulselineNetworkUseBitsKey];
    [self notifyPrefsChanged];
}

- (void)onThresholdChanged:(NSPopUpButton *)sender {
    NSInteger orange = _orangePopup.selectedTag;
    NSInteger red = _redPopup.selectedTag;
    if (red <= orange) {
        red = MIN(100, orange + 10);
        [_redPopup selectItemWithTag:red];
    }
    [[NSUserDefaults standardUserDefaults] setDouble:(double)orange forKey:PulselineOrangeThresholdKey];
    [[NSUserDefaults standardUserDefaults] setDouble:(double)red forKey:PulselineRedThresholdKey];
    [self notifyPrefsChanged];
}

@end
