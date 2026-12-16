#import "StatusItemController.h"
#import "MetricsMonitor.h"
#import "SparklineView.h"
#import "Prefs.h"
#import "Localization.h"
#include <math.h>
#include <unistd.h>

@interface PulselineSectionRefs : NSObject
@property (nonatomic, strong) NSView *cardView;
@property (nonatomic, strong) NSTextField *valueLabel;
@property (nonatomic, strong, nullable) SparklineView *sparkline;
@property (nonatomic, strong) NSStackView *detailsStack;
@property (nonatomic, strong) NSMutableArray<NSTextField *> *kvValueLabels;
@end

@implementation PulselineSectionRefs
@end

@interface PulselinePopoverViewController : NSViewController
@property (nonatomic, copy, nullable) void (^onOpenSettings)(void);
@property (nonatomic, copy, nullable) void (^onCheckForUpdates)(void);
- (void)updateWithSnapshot:(nullable MetricsSnapshot *)snapshot;
- (void)refreshQuitButtonsForModifierChange;
@end

@implementation PulselinePopoverViewController {
    NSScrollView *_scrollView;
    NSStackView *_rootStack;
    NSMutableSet<NSString *> *_collapsedSections;
    NSMutableDictionary<NSString *, PulselineSectionRefs *> *_sections;
    NSInteger _topAppsTab; // 0 = CPU, 1 = RAM, 2 = Energy
    NSSegmentedControl *_topAppsSegment;
    NSMutableArray<NSButton *> *_activeQuitButtons;
    MetricsSnapshot *_lastSnapshot;
    NSString *_layoutSignature;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _collapsedSections = [NSMutableSet set];
        _sections = [NSMutableDictionary dictionary];
        _activeQuitButtons = [NSMutableArray array];
    }
    return self;
}

- (void)loadView {
    NSView *container = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 340, 460)];
    self.view = container;

    _scrollView = [[NSScrollView alloc] initWithFrame:container.bounds];
    _scrollView.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    _scrollView.drawsBackground = NO;
    _scrollView.hasVerticalScroller = YES;
    _scrollView.autohidesScrollers = YES;
    [container addSubview:_scrollView];

    _rootStack = [[NSStackView alloc] initWithFrame:NSMakeRect(0, 0, 340, 100)];
    _rootStack.orientation = NSUserInterfaceLayoutOrientationVertical;
    _rootStack.alignment = NSLayoutAttributeLeading;
    _rootStack.spacing = 8.0;
    _rootStack.edgeInsets = NSEdgeInsetsMake(12, 12, 12, 12);
    _rootStack.translatesAutoresizingMaskIntoConstraints = NO;

    NSView *docView = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 340, 100)];
    docView.translatesAutoresizingMaskIntoConstraints = NO;
    [docView addSubview:_rootStack];

    [NSLayoutConstraint activateConstraints:@[
        [_rootStack.topAnchor constraintEqualToAnchor:docView.topAnchor],
        [_rootStack.leadingAnchor constraintEqualToAnchor:docView.leadingAnchor],
        [_rootStack.trailingAnchor constraintEqualToAnchor:docView.trailingAnchor],
        [_rootStack.bottomAnchor constraintEqualToAnchor:docView.bottomAnchor],
        [docView.widthAnchor constraintEqualToConstant:340]
    ]];

    _scrollView.documentView = docView;
}

- (NSTextField *)makeLabel:(NSString *)text size:(CGFloat)size weight:(NSFontWeight)weight color:(NSColor *)color {
    NSTextField *lbl = [NSTextField labelWithString:text ?: @""];
    lbl.font = [NSFont monospacedDigitSystemFontOfSize:size weight:weight];
    lbl.textColor = color ?: [NSColor labelColor];
    lbl.lineBreakMode = NSLineBreakByTruncatingTail;
    return lbl;
}

- (NSView *)makeIconBadge:(NSString *)symbolName color:(NSColor *)color size:(CGFloat)size {
    NSView *badge = [[NSView alloc] init];
    badge.wantsLayer = YES;
    badge.layer.cornerRadius = 4.5;
    badge.layer.backgroundColor = [color colorWithAlphaComponent:0.16].CGColor;
    badge.translatesAutoresizingMaskIntoConstraints = NO;
    [badge.widthAnchor constraintEqualToConstant:size].active = YES;
    [badge.heightAnchor constraintEqualToConstant:size].active = YES;

    NSImage *img = [NSImage imageWithSystemSymbolName:symbolName accessibilityDescription:nil];
    img = [img imageWithSymbolConfiguration:[NSImageSymbolConfiguration configurationWithPointSize:(size * 0.58) weight:NSFontWeightSemibold]];
    NSImageView *iv = [NSImageView imageViewWithImage:img ?: [NSImage new]];
    iv.contentTintColor = color;
    iv.translatesAutoresizingMaskIntoConstraints = NO;
    [badge addSubview:iv];
    [NSLayoutConstraint activateConstraints:@[
        [iv.centerXAnchor constraintEqualToAnchor:badge.centerXAnchor],
        [iv.centerYAnchor constraintEqualToAnchor:badge.centerYAnchor]
    ]];
    return badge;
}

- (NSView *)makeKVRow:(NSString *)k valueOut:(NSTextField * _Nonnull * _Nonnull)outValLabel {
    NSView *row = [[NSView alloc] init];
    row.translatesAutoresizingMaskIntoConstraints = NO;
    [row.widthAnchor constraintEqualToConstant:296].active = YES;
    [row.heightAnchor constraintEqualToConstant:16].active = YES;

    NSTextField *kl = [self makeLabel:k size:11.5 weight:NSFontWeightRegular color:[NSColor secondaryLabelColor]];
    NSTextField *vl = [self makeLabel:@"--" size:11.5 weight:NSFontWeightMedium color:[NSColor labelColor]];
    vl.alignment = NSTextAlignmentRight;
    kl.translatesAutoresizingMaskIntoConstraints = NO;
    vl.translatesAutoresizingMaskIntoConstraints = NO;
    [row addSubview:kl];
    [row addSubview:vl];

    [NSLayoutConstraint activateConstraints:@[
        [kl.leadingAnchor constraintEqualToAnchor:row.leadingAnchor],
        [kl.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
        [vl.trailingAnchor constraintEqualToAnchor:row.trailingAnchor],
        [vl.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
        [kl.trailingAnchor constraintLessThanOrEqualToAnchor:vl.leadingAnchor constant:-6]
    ]];
    *outValLabel = vl;
    return row;
}

- (PulselineSectionRefs *)buildCard:(NSString *)secId
                             symbol:(NSString *)symbolName
                              title:(NSString *)title
                        hasSparkline:(BOOL)hasSpark
                           maxValue:(double)maxVal
                          lineColor:(NSColor *)lineColor
                             kvKeys:(NSArray<NSString *> *)kvKeys {
    BOOL collapsed = [_collapsedSections containsObject:secId];

    NSView *card = [[NSView alloc] init];
    card.wantsLayer = YES;
    card.layer.cornerRadius = 10.0;
    card.layer.backgroundColor = [NSColor controlBackgroundColor].CGColor;
    card.layer.borderWidth = 0.5;
    card.layer.borderColor = [[NSColor separatorColor] colorWithAlphaComponent:0.4].CGColor;
    card.translatesAutoresizingMaskIntoConstraints = NO;
    [card.widthAnchor constraintEqualToConstant:316].active = YES;

    NSButton *hdr = [[NSButton alloc] init];
    hdr.bordered = NO;
    hdr.title = @"";
    hdr.identifier = secId;
    hdr.target = self;
    hdr.action = @selector(onToggleSection:);
    hdr.translatesAutoresizingMaskIntoConstraints = NO;
    [hdr.widthAnchor constraintEqualToConstant:296].active = YES;
    [hdr.heightAnchor constraintEqualToConstant:22].active = YES;

    NSView *badge = [self makeIconBadge:symbolName color:lineColor size:18.0];
    NSImage *chevImg = [NSImage imageWithSystemSymbolName:(collapsed ? @"chevron.right" : @"chevron.down") accessibilityDescription:nil];
    chevImg = [chevImg imageWithSymbolConfiguration:[NSImageSymbolConfiguration configurationWithPointSize:9.0 weight:NSFontWeightBold]];
    NSImageView *chevView = [NSImageView imageViewWithImage:chevImg ?: [NSImage new]];
    chevView.contentTintColor = [NSColor tertiaryLabelColor];
    chevView.translatesAutoresizingMaskIntoConstraints = NO;

    NSTextField *tLbl = [self makeLabel:title size:12.5 weight:NSFontWeightSemibold color:[NSColor labelColor]];
    NSTextField *vLbl = [self makeLabel:@"--" size:12.0 weight:NSFontWeightSemibold color:[NSColor labelColor]];
    vLbl.alignment = NSTextAlignmentRight;
    tLbl.translatesAutoresizingMaskIntoConstraints = NO;
    vLbl.translatesAutoresizingMaskIntoConstraints = NO;
    [hdr addSubview:badge];
    [hdr addSubview:tLbl];
    [hdr addSubview:chevView];
    [hdr addSubview:vLbl];

    [NSLayoutConstraint activateConstraints:@[
        [badge.leadingAnchor constraintEqualToAnchor:hdr.leadingAnchor],
        [badge.centerYAnchor constraintEqualToAnchor:hdr.centerYAnchor],
        [tLbl.leadingAnchor constraintEqualToAnchor:badge.trailingAnchor constant:7],
        [tLbl.centerYAnchor constraintEqualToAnchor:hdr.centerYAnchor],
        [chevView.leadingAnchor constraintEqualToAnchor:tLbl.trailingAnchor constant:5],
        [chevView.centerYAnchor constraintEqualToAnchor:hdr.centerYAnchor],
        [vLbl.trailingAnchor constraintEqualToAnchor:hdr.trailingAnchor],
        [vLbl.centerYAnchor constraintEqualToAnchor:hdr.centerYAnchor],
        [chevView.trailingAnchor constraintLessThanOrEqualToAnchor:vLbl.leadingAnchor constant:-8]
    ]];

    NSMutableArray<NSView *> *items = [NSMutableArray arrayWithObject:hdr];
    SparklineView *spark = nil;
    NSMutableArray<NSTextField *> *valLabels = [NSMutableArray array];

    NSStackView *detailsStack = [[NSStackView alloc] init];
    detailsStack.orientation = NSUserInterfaceLayoutOrientationVertical;
    detailsStack.alignment = NSLayoutAttributeLeading;
    detailsStack.spacing = 4.0;
    detailsStack.translatesAutoresizingMaskIntoConstraints = NO;

    if (!collapsed) {
        if (hasSpark) {
            spark = [[SparklineView alloc] initWithFrame:NSMakeRect(0, 0, 296, 36)];
            spark.translatesAutoresizingMaskIntoConstraints = NO;
            [spark.widthAnchor constraintEqualToConstant:296].active = YES;
            [spark.heightAnchor constraintEqualToConstant:36].active = YES;
            spark.lineColor = lineColor;
            spark.maxValue = maxVal;
            [items addObject:spark];
        }
        for (NSString *k in kvKeys) {
            NSTextField *vl = nil;
            [detailsStack addArrangedSubview:[self makeKVRow:k valueOut:&vl]];
            [valLabels addObject:vl];
        }
        [items addObject:detailsStack];
    }

    NSStackView *stack = [NSStackView stackViewWithViews:items];
    stack.orientation = NSUserInterfaceLayoutOrientationVertical;
    stack.alignment = NSLayoutAttributeLeading;
    stack.spacing = 4.0;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:stack];

    [NSLayoutConstraint activateConstraints:@[
        [stack.topAnchor constraintEqualToAnchor:card.topAnchor constant:8],
        [stack.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-8],
        [stack.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:10],
        [stack.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-10]
    ]];

    PulselineSectionRefs *refs = [[PulselineSectionRefs alloc] init];
    refs.cardView = card;
    refs.valueLabel = vLbl;
    refs.sparkline = spark;
    refs.detailsStack = detailsStack;
    refs.kvValueLabels = valLabels;
    return refs;
}

- (void)onToggleSection:(NSButton *)sender {
    NSString *secId = sender.identifier;
    if (!secId) return;
    if ([_collapsedSections containsObject:secId]) {
        [_collapsedSections removeObject:secId];
    } else {
        [_collapsedSections addObject:secId];
    }
    _layoutSignature = nil;
    [self updateWithSnapshot:_lastSnapshot];
}

- (void)onTopAppsTabChanged:(NSSegmentedControl *)sender {
    _topAppsTab = sender.selectedSegment;
    [self populateTopAppsRows:_lastSnapshot.processes];
}

- (void)onOpenActivityMonitor:(id)sender {
    NSURL *url = [NSURL fileURLWithPath:@"/System/Applications/Utilities/Activity Monitor.app"];
    [[NSWorkspace sharedWorkspace] openApplicationAtURL:url
                                          configuration:[NSWorkspaceOpenConfiguration configuration]
                                      completionHandler:nil];
}

- (void)onQuitAppClicked:(NSButton *)sender {
    pid_t pid = (pid_t)sender.tag;
    if (pid <= 1 || pid == getpid()) return;
    NSRunningApplication *app = [NSRunningApplication runningApplicationWithProcessIdentifier:pid];
    if (!app) return;

    BOOL force = (([NSEvent modifierFlags] & NSEventModifierFlagOption) != 0);
    if (PulselineIsQuitProtected(app.bundleIdentifier,
                                 app.localizedName,
                                 (NSInteger)app.activationPolicy,
                                 getuid(),
                                 getuid(),
                                 app.processIdentifier,
                                 getpid())) {
        return;
    }

    if (force) {
        NSAlert *alert = [[NSAlert alloc] init];
        alert.alertStyle = NSAlertStyleWarning;
        alert.messageText = [NSString stringWithFormat:L(@"Force quit “%@”?"), app.localizedName ?: L(@"App")];
        alert.informativeText = L(@"Unsaved changes in this app may be lost.");
        [alert addButtonWithTitle:L(@"Force Quit")];
        [alert addButtonWithTitle:L(@"Cancel")];
        if ([alert runModal] == NSAlertFirstButtonReturn) {
            [app forceTerminate];
        }
    } else {
        [app terminate];
    }
}

- (void)refreshQuitButtonsForModifierChange {
    BOOL optDown = (([NSEvent modifierFlags] & NSEventModifierFlagOption) != 0);
    NSString *title = optDown ? L(@"Force Quit") : L(@"Quit");
    for (NSButton *btn in _activeQuitButtons) {
        btn.title = title;
    }
}

- (NSView *)makeProcessRow:(AppProcessSummary *)app metricText:(NSString *)metricText {
    NSView *row = [[NSView alloc] init];
    row.translatesAutoresizingMaskIntoConstraints = NO;
    [row.widthAnchor constraintEqualToConstant:296].active = YES;
    [row.heightAnchor constraintEqualToConstant:22].active = YES;

    NSImageView *iv = [[NSImageView alloc] init];
    iv.translatesAutoresizingMaskIntoConstraints = NO;
    iv.imageScaling = NSImageScaleProportionallyDown;
    iv.image = app.icon ?: [NSImage imageWithSystemSymbolName:@"app" accessibilityDescription:nil];
    [iv.widthAnchor constraintEqualToConstant:16].active = YES;
    [iv.heightAnchor constraintEqualToConstant:16].active = YES;

    NSTextField *nameLbl = [self makeLabel:app.displayName size:11.5 weight:NSFontWeightRegular color:[NSColor labelColor]];
    NSTextField *valLbl = [self makeLabel:metricText size:11.5 weight:NSFontWeightMedium color:[NSColor secondaryLabelColor]];
    valLbl.alignment = NSTextAlignmentRight;
    nameLbl.translatesAutoresizingMaskIntoConstraints = NO;
    valLbl.translatesAutoresizingMaskIntoConstraints = NO;

    [row addSubview:iv];
    [row addSubview:nameLbl];
    [row addSubview:valLbl];

    [NSLayoutConstraint activateConstraints:@[
        [iv.leadingAnchor constraintEqualToAnchor:row.leadingAnchor],
        [iv.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
        [nameLbl.leadingAnchor constraintEqualToAnchor:iv.trailingAnchor constant:6],
        [nameLbl.centerYAnchor constraintEqualToAnchor:row.centerYAnchor]
    ]];

    if (app.canQuit) {
        BOOL optDown = (([NSEvent modifierFlags] & NSEventModifierFlagOption) != 0);
        NSButton *qBtn = [NSButton buttonWithTitle:(optDown ? L(@"Force Quit") : L(@"Quit"))
                                            target:self
                                            action:@selector(onQuitAppClicked:)];
        qBtn.bezelStyle = NSBezelStyleInline;
        qBtn.font = [NSFont systemFontOfSize:10.0 weight:NSFontWeightMedium];
        qBtn.tag = app.primaryPid;
        qBtn.translatesAutoresizingMaskIntoConstraints = NO;
        [row addSubview:qBtn];
        [_activeQuitButtons addObject:qBtn];
        [NSLayoutConstraint activateConstraints:@[
            [qBtn.trailingAnchor constraintEqualToAnchor:row.trailingAnchor],
            [qBtn.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
            [valLbl.trailingAnchor constraintEqualToAnchor:qBtn.leadingAnchor constant:-6],
            [valLbl.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
            [nameLbl.trailingAnchor constraintLessThanOrEqualToAnchor:valLbl.leadingAnchor constant:-6]
        ]];
    } else {
        [NSLayoutConstraint activateConstraints:@[
            [valLbl.trailingAnchor constraintEqualToAnchor:row.trailingAnchor],
            [valLbl.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
            [nameLbl.trailingAnchor constraintLessThanOrEqualToAnchor:valLbl.leadingAnchor constant:-6]
        ]];
    }
    return row;
}

- (void)onOpenFanline:(id)sender {
    [self.view.window performClose:nil];
    NSString *appPath = @"/Applications/Fanline.app";
    if ([[NSFileManager defaultManager] fileExistsAtPath:appPath]) {
        NSArray<NSRunningApplication *> *running = [NSRunningApplication runningApplicationsWithBundleIdentifier:@"io.github.tikacrazy.fanline"];
        if (running.count > 0) {
            NSAlert *alert = [[NSAlert alloc] init];
            alert.alertStyle = NSAlertStyleInformational;
            alert.messageText = @"Fanline";
            alert.informativeText = L(@"Fanline is already running in your menu bar.");
            [alert addButtonWithTitle:L(@"OK")];
            [alert runModal];
        } else {
            [[NSWorkspace sharedWorkspace] openApplicationAtURL:[NSURL fileURLWithPath:appPath]
                                                  configuration:[NSWorkspaceOpenConfiguration configuration]
                                              completionHandler:nil];
        }
    } else {
        [[NSWorkspace sharedWorkspace] openURL:[NSURL URLWithString:@"https://github.com/tikacrazy/fanline"]];
    }
}

- (void)onSettingsClicked:(id)sender {
    if (self.onOpenSettings) self.onOpenSettings();
}

- (void)onUpdatesClicked:(id)sender {
    if (self.onCheckForUpdates) self.onCheckForUpdates();
}

- (void)onQuitClicked:(id)sender {
    [NSApp terminate:nil];
}

- (NSString *)computeLayoutSignature:(nullable MetricsSnapshot *)snapshot {
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    BOOL showCPU = [ud boolForKey:PulselinePanelShowCPUKey];
    BOOL showGPU = [ud boolForKey:PulselinePanelShowGPUKey] && snapshot.gpu && snapshot.gpu.available;
    BOOL showRAM = [ud boolForKey:PulselinePanelShowRAMKey];
    BOOL showNet = [ud boolForKey:PulselinePanelShowNetworkKey];
    BOOL showDisk = [ud boolForKey:PulselinePanelShowDiskKey];
    BOOL showBatt = [ud boolForKey:PulselinePanelShowBatteryKey] && snapshot.battery && snapshot.battery.hasBattery;
    BOOL showTop = [ud boolForKey:PulselinePanelShowTopAppsKey];
    NSUInteger volCount = snapshot.disk ? snapshot.disk.volumes.count : 0;
    BOOL hasPE = snapshot.cpu ? snapshot.cpu.hasPEBreakdown : NO;
    BOOL hasIP = snapshot.network.localIPv4.length > 0;
    NSArray *collapsed = [[_collapsedSections allObjects] sortedArrayUsingSelector:@selector(compare:)];
    return [NSString stringWithFormat:@"%d%d%d%d%d%d%d|v%lu|pe%d|ip%d|%@",
            showCPU, showGPU, showRAM, showNet, showDisk, showBatt, showTop,
            (unsigned long)volCount, hasPE, hasIP, [collapsed componentsJoinedByString:@","]];
}

- (void)rebuildLayout:(nullable MetricsSnapshot *)snapshot {
    for (NSView *v in [_rootStack.arrangedSubviews copy]) {
        [_rootStack removeArrangedSubview:v];
        [v removeFromSuperview];
    }
    [_sections removeAllObjects];
    [_activeQuitButtons removeAllObjects];

    NSColor *rose = [NSColor colorWithSRGBRed:225/255.0 green:29/255.0 blue:72/255.0 alpha:1.0];

    // Header bar
    NSView *topBar = [[NSView alloc] init];
    topBar.translatesAutoresizingMaskIntoConstraints = NO;
    [topBar.widthAnchor constraintEqualToConstant:316].active = YES;
    [topBar.heightAnchor constraintEqualToConstant:22].active = YES;

    NSView *appBadge = [self makeIconBadge:@"waveform.path.ecg" color:rose size:20.0];
    NSTextField *appTitle = [self makeLabel:@"Pulseline" size:13.5 weight:NSFontWeightBold color:[NSColor labelColor]];
    appTitle.translatesAutoresizingMaskIntoConstraints = NO;

    [topBar addSubview:appBadge];
    [topBar addSubview:appTitle];
    [NSLayoutConstraint activateConstraints:@[
        [appBadge.leadingAnchor constraintEqualToAnchor:topBar.leadingAnchor],
        [appBadge.centerYAnchor constraintEqualToAnchor:topBar.centerYAnchor],
        [appTitle.leadingAnchor constraintEqualToAnchor:appBadge.trailingAnchor constant:7],
        [appTitle.centerYAnchor constraintEqualToAnchor:topBar.centerYAnchor]
    ]];
    [_rootStack addArrangedSubview:topBar];

    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];

    if ([ud boolForKey:PulselinePanelShowCPUKey]) {
        NSMutableArray *keys = [NSMutableArray arrayWithObject:L(@"User / System / Idle")];
        if (snapshot.cpu && snapshot.cpu.hasPEBreakdown) {
            [keys addObject:[NSString stringWithFormat:L(@"Performance (%ld) / Efficiency (%ld)"), (long)snapshot.cpu.pCoreCount, (long)snapshot.cpu.eCoreCount]];
        }
        [keys addObject:L(@"Load average")];
        [keys addObject:L(@"Uptime")];
        PulselineSectionRefs *r = [self buildCard:@"cpu" symbol:@"cpu" title:L(@"CPU") hasSparkline:YES maxValue:100.0 lineColor:rose kvKeys:keys];
        _sections[@"cpu"] = r;
        [_rootStack addArrangedSubview:r.cardView];
    }

    if ([ud boolForKey:PulselinePanelShowGPUKey] && snapshot.gpu && snapshot.gpu.available) {
        NSMutableArray *keys = [NSMutableArray array];
        if (snapshot.gpu.modelName.length > 0) [keys addObject:L(@"Model")];
        if (snapshot.gpu.inUseMemoryBytes > 0) [keys addObject:L(@"GPU Memory")];
        PulselineSectionRefs *r = [self buildCard:@"gpu" symbol:@"square.grid.2x2" title:L(@"GPU") hasSparkline:YES maxValue:100.0 lineColor:[NSColor systemPurpleColor] kvKeys:keys];
        _sections[@"gpu"] = r;
        [_rootStack addArrangedSubview:r.cardView];
    }

    if ([ud boolForKey:PulselinePanelShowRAMKey]) {
        NSArray *keys = @[L(@"Memory pressure"), L(@"App / Wired / Compressed"), L(@"Cached / Swap")];
        PulselineSectionRefs *r = [self buildCard:@"ram" symbol:@"memorychip" title:L(@"RAM") hasSparkline:YES maxValue:100.0 lineColor:[NSColor systemBlueColor] kvKeys:keys];
        _sections[@"ram"] = r;
        [_rootStack addArrangedSubview:r.cardView];
    }

    if ([ud boolForKey:PulselinePanelShowNetworkKey]) {
        NSMutableArray *keys = [NSMutableArray array];
        [keys addObject:L(@"Interface")];
        if (snapshot.network.localIPv4.length > 0) [keys addObject:L(@"Local IP")];
        [keys addObject:L(@"Session (Down / Up)")];
        PulselineSectionRefs *r = [self buildCard:@"network" symbol:@"network" title:L(@"Network") hasSparkline:YES maxValue:0.0 lineColor:[NSColor systemGreenColor] kvKeys:keys];
        _sections[@"network"] = r;
        [_rootStack addArrangedSubview:r.cardView];
    }

    if ([ud boolForKey:PulselinePanelShowDiskKey]) {
        NSMutableArray *keys = [NSMutableArray arrayWithObject:L(@"Read / Write")];
        for (DiskVolumeInfo *vol in snapshot.disk.volumes) {
            [keys addObject:vol.name];
        }
        PulselineSectionRefs *r = [self buildCard:@"disk" symbol:@"internaldrive" title:L(@"Disk") hasSparkline:NO maxValue:100.0 lineColor:[NSColor systemTealColor] kvKeys:keys];
        _sections[@"disk"] = r;
        [_rootStack addArrangedSubview:r.cardView];
    }

    if ([ud boolForKey:PulselinePanelShowBatteryKey] && snapshot.battery && snapshot.battery.hasBattery) {
        BatteryReading *bat = snapshot.battery;
        NSMutableArray *keys = [NSMutableArray array];
        if (bat.timeRemainingMinutes >= 0) [keys addObject:L(@"Time remaining")];
        if (!isnan(bat.powerWatts)) [keys addObject:L(@"Power")];
        if (bat.healthPercent >= 0.0) [keys addObject:L(@"Health")];
        if (bat.cycleCount >= 0) [keys addObject:L(@"Cycle count")];
        if (bat.adapterWatts > 0) [keys addObject:L(@"Adapter")];
        PulselineSectionRefs *r = [self buildCard:@"battery"
                                           symbol:(bat.isCharging ? @"battery.100percent.bolt" : @"battery.100percent")
                                            title:L(@"Battery")
                                     hasSparkline:NO
                                         maxValue:100.0
                                        lineColor:[NSColor systemGreenColor]
                                           kvKeys:keys];
        _sections[@"battery"] = r;
        [_rootStack addArrangedSubview:r.cardView];
    }

    if ([ud boolForKey:PulselinePanelShowTopAppsKey]) {
        PulselineSectionRefs *r = [self buildCard:@"topapps"
                                           symbol:@"flame"
                                            title:L(@"Top Apps")
                                     hasSparkline:NO
                                         maxValue:100.0
                                        lineColor:[NSColor systemPinkColor]
                                           kvKeys:@[]];
        r.valueLabel.stringValue = L(@"⌥ Force Quit");
        r.valueLabel.textColor = [NSColor secondaryLabelColor];
        if (![_collapsedSections containsObject:@"topapps"]) {
            BOOL hasBatt = [BatteryMetrics machineHasBattery];
            NSArray<NSString *> *tabs = hasBatt ? @[L(@"CPU"), L(@"RAM"), L(@"Energy (est.)")] : @[L(@"CPU"), L(@"RAM")];
            if (!hasBatt && _topAppsTab > 1) _topAppsTab = 0;
            _topAppsSegment = [NSSegmentedControl segmentedControlWithLabels:tabs
                                                                trackingMode:NSSegmentSwitchTrackingSelectOne
                                                                      target:self
                                                                      action:@selector(onTopAppsTabChanged:)];
            _topAppsSegment.controlSize = NSControlSizeSmall;
            _topAppsSegment.selectedSegment = _topAppsTab;
            _topAppsSegment.translatesAutoresizingMaskIntoConstraints = NO;
            [_topAppsSegment.widthAnchor constraintEqualToConstant:296].active = YES;

            NSStackView *rowsBox = [[NSStackView alloc] init];
            rowsBox.orientation = NSUserInterfaceLayoutOrientationVertical;
            rowsBox.alignment = NSLayoutAttributeLeading;
            rowsBox.spacing = 3.0;
            rowsBox.translatesAutoresizingMaskIntoConstraints = NO;

            NSButton *amBtn = [NSButton buttonWithTitle:L(@"Open Activity Monitor") target:self action:@selector(onOpenActivityMonitor:)];
            amBtn.bezelStyle = NSBezelStyleInline;
            amBtn.font = [NSFont systemFontOfSize:11.0 weight:NSFontWeightMedium];

            [r.detailsStack addArrangedSubview:_topAppsSegment];
            [r.detailsStack addArrangedSubview:rowsBox];
            [r.detailsStack addArrangedSubview:amBtn];
        }
        _sections[@"topapps"] = r;
        [_rootStack addArrangedSubview:r.cardView];
    }

    NSButton *fanlineBtn = [NSButton buttonWithTitle:L(@"Temperatures and fans → Fanline") target:self action:@selector(onOpenFanline:)];
    fanlineBtn.bezelStyle = NSBezelStyleInline;
    fanlineBtn.font = [NSFont systemFontOfSize:11.5 weight:NSFontWeightMedium];
    [_rootStack addArrangedSubview:fanlineBtn];

    NSButton *settingsBtn = [NSButton buttonWithTitle:L(@"Settings…") target:self action:@selector(onSettingsClicked:)];
    settingsBtn.bezelStyle = NSBezelStyleRounded;
    settingsBtn.controlSize = NSControlSizeSmall;
    NSButton *updateBtn = [NSButton buttonWithTitle:L(@"Check for Updates…") target:self action:@selector(onUpdatesClicked:)];
    updateBtn.bezelStyle = NSBezelStyleRounded;
    updateBtn.controlSize = NSControlSizeSmall;
    NSButton *quitBtn = [NSButton buttonWithTitle:L(@"Quit") target:self action:@selector(onQuitClicked:)];
    quitBtn.bezelStyle = NSBezelStyleRounded;
    quitBtn.controlSize = NSControlSizeSmall;

    NSStackView *footer = [NSStackView stackViewWithViews:@[settingsBtn, updateBtn, quitBtn]];
    footer.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    footer.distribution = NSStackViewDistributionFillProportionally;
    footer.spacing = 6.0;
    footer.translatesAutoresizingMaskIntoConstraints = NO;
    [footer.widthAnchor constraintEqualToConstant:316].active = YES;
    [_rootStack addArrangedSubview:footer];

    [_rootStack layoutSubtreeIfNeeded];
    CGFloat contentH = _rootStack.fittingSize.height;
    self.preferredContentSize = NSMakeSize(340, MIN(MAX(contentH, 200.0), 600.0));
}

- (void)populateTopAppsRows:(nullable ProcessReading *)proc {
    PulselineSectionRefs *r = _sections[@"topapps"];
    if (!r || [_collapsedSections containsObject:@"topapps"] || r.detailsStack.arrangedSubviews.count < 2) return;
    NSStackView *rowsBox = (NSStackView *)r.detailsStack.arrangedSubviews[1];
    for (NSView *v in [rowsBox.arrangedSubviews copy]) {
        [rowsBox removeArrangedSubview:v];
        [v removeFromSuperview];
    }
    [_activeQuitButtons removeAllObjects];

    NSArray<AppProcessSummary *> *list = nil;
    if (proc) {
        if (_topAppsTab == 0) list = proc.topCPUApps;
        else if (_topAppsTab == 1) list = proc.topRAMApps;
        else list = proc.topEnergyApps;
    }

    if (list.count > 0) {
        for (AppProcessSummary *a in list) {
            NSString *m = nil;
            if (_topAppsTab == 0) {
                m = [NSString stringWithFormat:@"%.1f%%", a.cpuPercent];
            } else if (_topAppsTab == 1) {
                m = [PulselinePrefs formatBytes:a.memoryBytes];
            } else {
                m = a.energyIsEstimated
                    ? [NSString stringWithFormat:@"%.0f (%@)", a.energyImpact, L(@"est.")]
                    : [NSString stringWithFormat:@"%.0f", a.energyImpact];
            }
            [rowsBox addArrangedSubview:[self makeProcessRow:a metricText:m]];
        }
    } else {
        [rowsBox addArrangedSubview:[self makeLabel:L(@"Sampling processes…") size:11.5 weight:NSFontWeightRegular color:[NSColor secondaryLabelColor]]];
    }
}

- (void)updateWithSnapshot:(nullable MetricsSnapshot *)snapshot {
    _lastSnapshot = snapshot;
    if (!_rootStack) return;

    NSString *sig = [self computeLayoutSignature:snapshot];
    if (![_layoutSignature isEqualToString:sig]) {
        _layoutSignature = sig;
        [self rebuildLayout:snapshot];
    }

    // Update values in place (zero view destruction -> no scroll jitter, low CPU/RAM)
    PulselineSectionRefs *cpuR = _sections[@"cpu"];
    if (cpuR) {
        CPUReading *cpu = snapshot.cpu;
        cpuR.valueLabel.stringValue = cpu ? [NSString stringWithFormat:@"%.0f%%", cpu.totalPercent] : @"--%";
        NSColor *vCol = [NSColor labelColor];
        if (cpu.totalPercent >= [PulselinePrefs redThresholdPercent]) vCol = [NSColor systemRedColor];
        else if (cpu.totalPercent >= [PulselinePrefs orangeThresholdPercent]) vCol = [NSColor systemOrangeColor];
        cpuR.valueLabel.textColor = vCol;
        if (cpuR.sparkline) cpuR.sparkline.values = snapshot.cpuHistory ?: @[];
        if (cpu && cpuR.kvValueLabels.count >= 3) {
            NSUInteger idx = 0;
            cpuR.kvValueLabels[idx++].stringValue = [NSString stringWithFormat:@"%.1f%% / %.1f%% / %.1f%%", cpu.userPercent, cpu.systemPercent, cpu.idlePercent];
            if (cpu.hasPEBreakdown && idx < cpuR.kvValueLabels.count) {
                cpuR.kvValueLabels[idx++].stringValue = [NSString stringWithFormat:@"%.0f%% / %.0f%%", cpu.pCorePercent, cpu.eCorePercent];
            }
            if (idx < cpuR.kvValueLabels.count) {
                cpuR.kvValueLabels[idx++].stringValue = [NSString stringWithFormat:@"%.2f · %.2f · %.2f", cpu.load1m, cpu.load5m, cpu.load15m];
            }
            if (idx < cpuR.kvValueLabels.count) {
                cpuR.kvValueLabels[idx++].stringValue = [PulselinePrefs formatDuration:cpu.uptimeSeconds];
            }
        }
    }

    PulselineSectionRefs *gpuR = _sections[@"gpu"];
    if (gpuR && snapshot.gpu && snapshot.gpu.available) {
        GPUReading *gpu = snapshot.gpu;
        gpuR.valueLabel.stringValue = [NSString stringWithFormat:@"%.0f%%", gpu.utilizationPercent];
        NSColor *vCol = [NSColor labelColor];
        if (gpu.utilizationPercent >= [PulselinePrefs redThresholdPercent]) vCol = [NSColor systemRedColor];
        else if (gpu.utilizationPercent >= [PulselinePrefs orangeThresholdPercent]) vCol = [NSColor systemOrangeColor];
        gpuR.valueLabel.textColor = vCol;
        if (gpuR.sparkline) gpuR.sparkline.values = snapshot.gpuHistory ?: @[];
        NSUInteger idx = 0;
        if (gpu.modelName.length > 0 && idx < gpuR.kvValueLabels.count) gpuR.kvValueLabels[idx++].stringValue = gpu.modelName;
        if (gpu.inUseMemoryBytes > 0 && idx < gpuR.kvValueLabels.count) gpuR.kvValueLabels[idx++].stringValue = [PulselinePrefs formatBytes:gpu.inUseMemoryBytes];
    }

    PulselineSectionRefs *ramR = _sections[@"ram"];
    if (ramR) {
        MemoryReading *mem = snapshot.memory;
        ramR.valueLabel.stringValue = mem ? [NSString stringWithFormat:@"%@ / %@", [PulselinePrefs formatBytes:mem.usedBytes], [PulselinePrefs formatBytes:mem.totalBytes]] : @"--";
        NSColor *vCol = [NSColor labelColor];
        if (mem.usedPercent >= [PulselinePrefs redThresholdPercent]) vCol = [NSColor systemRedColor];
        else if (mem.usedPercent >= [PulselinePrefs orangeThresholdPercent]) vCol = [NSColor systemOrangeColor];
        ramR.valueLabel.textColor = vCol;
        if (ramR.sparkline) ramR.sparkline.values = snapshot.ramHistory ?: @[];
        if (mem && ramR.kvValueLabels.count == 3) {
            NSString *pStr = (mem.pressureLevel == PulselineMemoryPressureCritical) ? L(@"Critical") :
                             (mem.pressureLevel == PulselineMemoryPressureWarning) ? L(@"Warning") : L(@"Normal");
            ramR.kvValueLabels[0].stringValue = pStr;
            ramR.kvValueLabels[1].stringValue = [NSString stringWithFormat:@"%@ / %@ / %@",
                                                 [PulselinePrefs formatBytes:mem.appBytes],
                                                 [PulselinePrefs formatBytes:mem.wiredBytes],
                                                 [PulselinePrefs formatBytes:mem.compressedBytes]];
            ramR.kvValueLabels[2].stringValue = [NSString stringWithFormat:@"%@ / %@",
                                                 [PulselinePrefs formatBytes:mem.cachedBytes],
                                                 [PulselinePrefs formatBytes:mem.swapUsedBytes]];
        }
    }

    PulselineSectionRefs *netR = _sections[@"network"];
    if (netR) {
        NetworkReading *net = snapshot.network;
        netR.valueLabel.stringValue = net ? [NSString stringWithFormat:@"↓%@  ↑%@",
                                             [PulselinePrefs formatRateBytesPerSec:net.downBytesPerSec],
                                             [PulselinePrefs formatRateBytesPerSec:net.upBytesPerSec]] : @"--";
        if (netR.sparkline) netR.sparkline.values = snapshot.netDownHistory ?: @[];
        if (net) {
            NSUInteger idx = 0;
            if (idx < netR.kvValueLabels.count) {
                netR.kvValueLabels[idx++].stringValue = net.primaryInterface.length > 0
                    ? (net.interfaceDisplayName.length > 0 ? [NSString stringWithFormat:@"%@ (%@)", net.interfaceDisplayName, net.primaryInterface] : net.primaryInterface)
                    : @"--";
            }
            if (net.localIPv4.length > 0 && idx < netR.kvValueLabels.count) {
                netR.kvValueLabels[idx++].stringValue = net.localIPv4;
            }
            if (idx < netR.kvValueLabels.count) {
                netR.kvValueLabels[idx++].stringValue = [NSString stringWithFormat:@"%@ / %@",
                                                         [PulselinePrefs formatBytes:net.sessionDownBytes],
                                                         [PulselinePrefs formatBytes:net.sessionUpBytes]];
            }
        }
    }

    PulselineSectionRefs *diskR = _sections[@"disk"];
    if (diskR && snapshot.disk) {
        DiskReading *disk = snapshot.disk;
        diskR.valueLabel.stringValue = disk.rootTotalBytes > 0
            ? [NSString stringWithFormat:@"%@ %@", [PulselinePrefs formatBytes:disk.rootFreeBytes], L(@"free")]
            : @"--";
        NSUInteger idx = 0;
        if (idx < diskR.kvValueLabels.count) {
            diskR.kvValueLabels[idx++].stringValue = [NSString stringWithFormat:@"%@ / %@",
                                                      [PulselinePrefs formatRateBytesPerSec:disk.readBytesPerSec],
                                                      [PulselinePrefs formatRateBytesPerSec:disk.writeBytesPerSec]];
        }
        for (DiskVolumeInfo *vol in disk.volumes) {
            if (idx < diskR.kvValueLabels.count) {
                diskR.kvValueLabels[idx++].stringValue = [NSString stringWithFormat:@"%@ / %@ (%.0f%%)",
                                                          [PulselinePrefs formatBytes:vol.usedBytes],
                                                          [PulselinePrefs formatBytes:vol.totalBytes],
                                                          vol.usedPercent];
            }
        }
    }

    PulselineSectionRefs *batR = _sections[@"battery"];
    if (batR && snapshot.battery && snapshot.battery.hasBattery) {
        BatteryReading *bat = snapshot.battery;
        NSString *stateStr = bat.isCharging ? L(@"Charging") : (bat.isPluggedIn ? L(@"Plugged in") : L(@"On battery"));
        batR.valueLabel.stringValue = [NSString stringWithFormat:@"%.0f%% · %@", bat.chargePercent, stateStr];
        batR.valueLabel.textColor = (!bat.isPluggedIn && bat.chargePercent <= 15.0) ? [NSColor systemRedColor] : [NSColor labelColor];
        NSUInteger idx = 0;
        if (bat.timeRemainingMinutes >= 0 && idx < batR.kvValueLabels.count) {
            NSInteger hrs = bat.timeRemainingMinutes / 60;
            NSInteger mins = bat.timeRemainingMinutes % 60;
            batR.kvValueLabels[idx++].stringValue = (hrs > 0)
                ? [NSString stringWithFormat:@"%ldh %ldm", (long)hrs, (long)mins]
                : [NSString stringWithFormat:@"%ldm", (long)mins];
        }
        if (!isnan(bat.powerWatts) && idx < batR.kvValueLabels.count) {
            batR.kvValueLabels[idx++].stringValue = [NSString stringWithFormat:@"%+.1f W", bat.powerWatts];
        }
        if (bat.healthPercent >= 0.0 && idx < batR.kvValueLabels.count) {
            batR.kvValueLabels[idx++].stringValue = [NSString stringWithFormat:@"%.0f%%", bat.healthPercent];
        }
        if (bat.cycleCount >= 0 && idx < batR.kvValueLabels.count) {
            batR.kvValueLabels[idx++].stringValue = [NSString stringWithFormat:@"%ld", (long)bat.cycleCount];
        }
        if (bat.adapterWatts > 0 && idx < batR.kvValueLabels.count) {
            batR.kvValueLabels[idx++].stringValue = [NSString stringWithFormat:@"%ld W", (long)bat.adapterWatts];
        }
    }

    [self populateTopAppsRows:snapshot.processes];
}

@end

@interface StatusItemController () <NSPopoverDelegate>
@property (nonatomic, strong) NSStatusItem *statusItem;
@property (nonatomic, strong) NSPopover *popover;
@property (nonatomic, strong) PulselinePopoverViewController *popoverVC;
@property (nonatomic, copy) NSString *lastRenderSignature;
@property (nonatomic, strong, nullable) id flagsMonitor;
@end

@implementation StatusItemController

+ (NSImage *)cachedSymbol:(NSString *)symbolName {
    static NSMutableDictionary<NSString *, NSImage *> *sCache = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        sCache = [NSMutableDictionary dictionary];
    });
    NSImage *img = sCache[symbolName];
    if (!img) {
        img = [NSImage imageWithSystemSymbolName:symbolName accessibilityDescription:nil];
        if (img) {
            NSImageSymbolConfiguration *cfg = [NSImageSymbolConfiguration configurationWithPointSize:11.0 weight:NSFontWeightMedium];
            img = [img imageWithSymbolConfiguration:cfg];
            [img setTemplate:YES];
            sCache[symbolName] = img;
        }
    }
    return img;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _statusItem = [[NSStatusBar systemStatusBar] statusItemWithLength:NSVariableStatusItemLength];
        _statusItem.autosaveName = @"io.github.tikacrazy.pulseline";
        NSStatusBarButton *btn = _statusItem.button;
        btn.target = self;
        btn.action = @selector(togglePopover:);

        _popoverVC = [[PulselinePopoverViewController alloc] init];
        __weak typeof(self) weakSelf = self;
        _popoverVC.onOpenSettings = ^{
            if (weakSelf.onOpenSettings) weakSelf.onOpenSettings();
        };
        _popoverVC.onCheckForUpdates = ^{
            if (weakSelf.onCheckForUpdates) weakSelf.onCheckForUpdates();
        };

        _popover = [[NSPopover alloc] init];
        _popover.behavior = NSPopoverBehaviorTransient;
        _popover.contentViewController = _popoverVC;
        _popover.delegate = self;

        [self updateStatusButtonWithSnapshot:nil];

        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(onMetricsUpdated:)
                                                     name:PulselineMetricsDidUpdateNotification
                                                   object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(onMetricsUpdated:)
                                                     name:PulselinePrefsDidChangeNotification
                                                   object:nil];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    if (_flagsMonitor) {
        [NSEvent removeMonitor:_flagsMonitor];
        _flagsMonitor = nil;
    }
}

- (void)onMetricsUpdated:(NSNotification *)note {
    MetricsSnapshot *snap = [MetricsMonitor sharedMonitor].latestSnapshot;
    [self updateStatusButtonWithSnapshot:snap];
    if (_popover.isShown) {
        [_popoverVC updateWithSnapshot:snap];
    }
}

- (NSColor *)colorForPercent:(double)pct {
    if (pct >= [PulselinePrefs redThresholdPercent]) return [NSColor systemRedColor];
    if (pct >= [PulselinePrefs orangeThresholdPercent]) return [NSColor systemOrangeColor];
    return nil;
}

- (void)appendSymbol:(NSString *)symbolName
                text:(NSString *)text
  toAttributedString:(NSMutableAttributedString *)attr
                font:(NSFont *)font
               color:(NSColor *)color {
    if (attr.length > 0) {
        [attr appendAttributedString:[[NSAttributedString alloc] initWithString:@"  " attributes:@{
            NSFontAttributeName: font,
            NSForegroundColorAttributeName: color
        }]];
    }
    NSImage *sym = [StatusItemController cachedSymbol:symbolName];
    if (sym) {
        NSTextAttachment *att = [[NSTextAttachment alloc] init];
        att.image = sym;
        NSSize sz = sym.size;
        att.bounds = NSMakeRect(0, -1.5, sz.width, sz.height);
        [attr appendAttributedString:[NSAttributedString attributedStringWithAttachment:att]];
        [attr appendAttributedString:[[NSAttributedString alloc] initWithString:@" " attributes:@{
            NSFontAttributeName: font,
            NSForegroundColorAttributeName: color
        }]];
    }
    [attr appendAttributedString:[[NSAttributedString alloc] initWithString:text attributes:@{
        NSFontAttributeName: font,
        NSForegroundColorAttributeName: color
    }]];
}

- (NSImage *)labeledMiniChart:(NSString *)tag values:(NSArray<NSNumber *> *)values maxVal:(double)maxVal tint:(nullable NSColor *)tint {
    NSImage *base = PulselineMakeMiniChartImage(values, maxVal, NSMakeSize(30, 18), tint);
    NSImage *img = [NSImage imageWithSize:NSMakeSize(30, 18) flipped:NO drawingHandler:^BOOL(NSRect dstRect) {
        [base drawInRect:dstRect fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1.0];
        NSDictionary *attrs = @{
            NSFontAttributeName: [NSFont systemFontOfSize:7.0 weight:NSFontWeightBold],
            NSForegroundColorAttributeName: (tint ?: [NSColor labelColor])
        };
        [tag drawAtPoint:NSMakePoint(3.0, 8.5) withAttributes:attrs];
        return YES;
    }];
    [img setTemplate:(tint == nil)];
    return img;
}

- (void)updateStatusButtonWithSnapshot:(nullable MetricsSnapshot *)snapshot {
    NSStatusBarButton *btn = _statusItem.button;
    if (!btn) return;

    BOOL showCPU = [PulselinePrefs showCPUInMenu];
    BOOL showGPU = [PulselinePrefs showGPUInMenu] && snapshot.gpu && snapshot.gpu.available;
    BOOL showRAM = [PulselinePrefs showRAMInMenu];
    BOOL showNet = [PulselinePrefs showNetworkInMenu];
    BOOL showDisk = [PulselinePrefs showDiskInMenu];
    BOOL showBatt = [PulselinePrefs showBatteryInMenu] && snapshot.battery && snapshot.battery.hasBattery;
    PulselineMenuDisplayStyle style = [PulselinePrefs menuDisplayStyle];

    if (!snapshot || (!showCPU && !showGPU && !showRAM && !showNet && !showDisk && !showBatt)) {
        if (![_lastRenderSignature isEqualToString:@"ICON"]) {
            _lastRenderSignature = @"ICON";
            NSImage *img = [NSImage imageWithSystemSymbolName:@"waveform.path.ecg" accessibilityDescription:@"Pulseline"];
            if (img) [img setTemplate:YES];
            btn.image = img;
            btn.title = @"";
            btn.imagePosition = NSImageOnly;
        }
        return;
    }

    if (style == PulselineMenuDisplayStyleMiniChart) {
        NSInteger cpuRounded = snapshot.cpu ? llround(snapshot.cpu.totalPercent) : -1;
        NSInteger gpuRounded = (showGPU && snapshot.gpu) ? llround(snapshot.gpu.utilizationPercent) : -1;
        NSInteger ramRounded = snapshot.memory ? llround(snapshot.memory.usedPercent) : -1;
        NSInteger netRounded = snapshot.network ? llround(snapshot.network.downBytesPerSec / 1024.0) : -1;
        NSString *sig = [NSString stringWithFormat:@"CHART:%d:%ld:%d:%ld:%d:%ld:%d:%ld", showCPU, (long)cpuRounded, showGPU, (long)gpuRounded, showRAM, (long)ramRounded, showNet, (long)netRounded];
        if ([_lastRenderSignature isEqualToString:sig]) return;
        _lastRenderSignature = sig;

        NSMutableArray<NSImage *> *charts = [NSMutableArray array];
        BOOL anyAlert = NO;
        if (showCPU && snapshot.cpu) {
            NSColor *c = [self colorForPercent:snapshot.cpu.totalPercent];
            if (c) anyAlert = YES;
            [charts addObject:[self labeledMiniChart:@"C" values:(snapshot.cpuHistory ?: @[]) maxVal:100.0 tint:c]];
        }
        if (showGPU && snapshot.gpu) {
            NSColor *c = [self colorForPercent:snapshot.gpu.utilizationPercent];
            if (c) anyAlert = YES;
            [charts addObject:[self labeledMiniChart:@"G" values:(snapshot.gpuHistory ?: @[]) maxVal:100.0 tint:c]];
        }
        if (showRAM && snapshot.memory) {
            NSColor *c = [self colorForPercent:snapshot.memory.usedPercent];
            if (c) anyAlert = YES;
            [charts addObject:[self labeledMiniChart:@"R" values:(snapshot.ramHistory ?: @[]) maxVal:100.0 tint:c]];
        }
        if (showNet && snapshot.network) {
            [charts addObject:[self labeledMiniChart:@"N" values:(snapshot.netDownHistory ?: @[]) maxVal:0.0 tint:nil]];
        }
        CGFloat totalW = charts.count * 30.0 + (charts.count > 1 ? (charts.count - 1) * 4.0 : 0.0);
        NSImage *combined = [NSImage imageWithSize:NSMakeSize(MAX(30, totalW), 18) flipped:NO drawingHandler:^BOOL(NSRect dstRect) {
            CGFloat x = 0;
            for (NSImage *ch in charts) {
                [ch drawInRect:NSMakeRect(x, 0, 30, 18) fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1.0];
                x += 34.0;
            }
            return YES;
        }];
        [combined setTemplate:!anyAlert];
        btn.image = combined;
        btn.title = @"";
        btn.imagePosition = NSImageOnly;
        return;
    }

    if (style == PulselineMenuDisplayStyleTwoLines) {
        NSMutableArray<NSString *> *topParts = [NSMutableArray array];
        NSMutableArray<NSString *> *botParts = [NSMutableArray array];
        NSColor *alertCol = nil;
        if (showCPU && snapshot.cpu) {
            [topParts addObject:@"CPU"];
            [botParts addObject:[NSString stringWithFormat:@"%2.0f%%", snapshot.cpu.totalPercent]];
            alertCol = [self colorForPercent:snapshot.cpu.totalPercent];
        }
        if (showGPU && snapshot.gpu) {
            [topParts addObject:@"GPU"];
            [botParts addObject:[NSString stringWithFormat:@"%2.0f%%", snapshot.gpu.utilizationPercent]];
            NSColor *gc = [self colorForPercent:snapshot.gpu.utilizationPercent];
            if (gc == [NSColor systemRedColor] || (!alertCol && gc)) alertCol = gc;
        }
        if (showRAM && snapshot.memory) {
            [topParts addObject:@"RAM"];
            [botParts addObject:[NSString stringWithFormat:@"%2.0f%%", snapshot.memory.usedPercent]];
            NSColor *rc = [self colorForPercent:snapshot.memory.usedPercent];
            if (rc == [NSColor systemRedColor] || (!alertCol && rc)) alertCol = rc;
        }
        if (showDisk && snapshot.disk) {
            [topParts addObject:@"DSK"];
            [botParts addObject:[NSString stringWithFormat:@"%2.0f%%", snapshot.disk.rootUsedPercent]];
        }
        if (showBatt && snapshot.battery) {
            [topParts addObject:@"BAT"];
            [botParts addObject:[NSString stringWithFormat:@"%2.0f%%", snapshot.battery.chargePercent]];
        }
        if (showNet && snapshot.network) {
            [topParts addObject:[NSString stringWithFormat:@"↓%@", [PulselinePrefs formatRateFixedWidth:snapshot.network.downBytesPerSec]]];
            [botParts addObject:[NSString stringWithFormat:@"↑%@", [PulselinePrefs formatRateFixedWidth:snapshot.network.upBytesPerSec]]];
        }
        NSString *line1 = [topParts componentsJoinedByString:@"  "];
        NSString *line2 = [botParts componentsJoinedByString:@"  "];
        NSString *sig = [NSString stringWithFormat:@"2L:%@|%@|%d", line1, line2, alertCol != nil];
        if ([_lastRenderSignature isEqualToString:sig]) return;
        _lastRenderSignature = sig;

        btn.image = nil;
        btn.imagePosition = NSNoImage;
        NSMutableParagraphStyle *ps = [[NSMutableParagraphStyle alloc] init];
        ps.maximumLineHeight = 10.0;
        ps.minimumLineHeight = 10.0;
        ps.alignment = NSTextAlignmentCenter;

        NSString *full = [NSString stringWithFormat:@"%@\n%@", line1, line2];
        NSMutableAttributedString *attr = [[NSMutableAttributedString alloc] initWithString:full attributes:@{
            NSFontAttributeName: [NSFont monospacedDigitSystemFontOfSize:9.0 weight:NSFontWeightMedium],
            NSForegroundColorAttributeName: (alertCol ?: [NSColor labelColor]),
            NSParagraphStyleAttributeName: ps
        }];
        btn.attributedTitle = attr;
        return;
    }

    // CompactText with cached SF Symbols + fixed-width padded digits
    NSMutableArray<NSString *> *sigParts = [NSMutableArray array];
    NSColor *alertCol = nil;
    if (showCPU && snapshot.cpu) {
        [sigParts addObject:[NSString stringWithFormat:@"C%2.0f", snapshot.cpu.totalPercent]];
        alertCol = [self colorForPercent:snapshot.cpu.totalPercent];
    }
    if (showGPU && snapshot.gpu) {
        [sigParts addObject:[NSString stringWithFormat:@"G%2.0f", snapshot.gpu.utilizationPercent]];
        NSColor *gc = [self colorForPercent:snapshot.gpu.utilizationPercent];
        if (gc == [NSColor systemRedColor] || (!alertCol && gc)) alertCol = gc;
    }
    if (showRAM && snapshot.memory) {
        [sigParts addObject:[NSString stringWithFormat:@"R%2.0f", snapshot.memory.usedPercent]];
        NSColor *rc = [self colorForPercent:snapshot.memory.usedPercent];
        if (rc == [NSColor systemRedColor] || (!alertCol && rc)) alertCol = rc;
    }
    if (showDisk && snapshot.disk) {
        [sigParts addObject:[NSString stringWithFormat:@"D%2.0f", snapshot.disk.rootUsedPercent]];
    }
    if (showBatt && snapshot.battery) {
        [sigParts addObject:[NSString stringWithFormat:@"B%2.0f", snapshot.battery.chargePercent]];
    }
    NSString *netDownStr = nil;
    NSString *netUpStr = nil;
    if (showNet && snapshot.network) {
        netDownStr = [PulselinePrefs formatRateFixedWidth:snapshot.network.downBytesPerSec];
        netUpStr = [PulselinePrefs formatRateFixedWidth:snapshot.network.upBytesPerSec];
        [sigParts addObject:[NSString stringWithFormat:@"N%@|%@", netDownStr, netUpStr]];
    }
    NSString *sig = [NSString stringWithFormat:@"1L:%@|%d", [sigParts componentsJoinedByString:@"|"], alertCol != nil];
    if ([_lastRenderSignature isEqualToString:sig]) return;
    _lastRenderSignature = sig;

    NSFont *font = [NSFont monospacedDigitSystemFontOfSize:11.5 weight:NSFontWeightMedium];
    NSColor *fg = alertCol ?: [NSColor labelColor];
    NSMutableAttributedString *attr = [[NSMutableAttributedString alloc] init];

    if (showCPU && snapshot.cpu) {
        [self appendSymbol:@"cpu" text:[NSString stringWithFormat:@"%2.0f%%", snapshot.cpu.totalPercent] toAttributedString:attr font:font color:fg];
    }
    if (showGPU && snapshot.gpu) {
        [self appendSymbol:@"square.grid.2x2" text:[NSString stringWithFormat:@"%2.0f%%", snapshot.gpu.utilizationPercent] toAttributedString:attr font:font color:fg];
    }
    if (showRAM && snapshot.memory) {
        [self appendSymbol:@"memorychip" text:[NSString stringWithFormat:@"%2.0f%%", snapshot.memory.usedPercent] toAttributedString:attr font:font color:fg];
    }
    if (showDisk && snapshot.disk) {
        [self appendSymbol:@"internaldrive" text:[NSString stringWithFormat:@"%2.0f%%", snapshot.disk.rootUsedPercent] toAttributedString:attr font:font color:fg];
    }
    if (showBatt && snapshot.battery) {
        NSString *bSym = snapshot.battery.isCharging ? @"battery.100percent.bolt" : @"battery.100percent";
        [self appendSymbol:bSym text:[NSString stringWithFormat:@"%2.0f%%", snapshot.battery.chargePercent] toAttributedString:attr font:font color:fg];
    }
    if (showNet && snapshot.network) {
        [self appendSymbol:@"arrow.down" text:netDownStr toAttributedString:attr font:font color:fg];
        [self appendSymbol:@"arrow.up" text:netUpStr toAttributedString:attr font:font color:fg];
    }

    btn.image = nil;
    btn.imagePosition = NSNoImage;
    btn.attributedTitle = attr;
}

- (void)popoverWillShow:(NSNotification *)notification {
    [MetricsMonitor sharedMonitor].fullScanEnabled = YES;
    if (!_flagsMonitor) {
        __weak typeof(self) weakSelf = self;
        _flagsMonitor = [NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskFlagsChanged handler:^NSEvent * _Nullable(NSEvent * _Nonnull event) {
            [weakSelf.popoverVC refreshQuitButtonsForModifierChange];
            return event;
        }];
    }
}

- (void)popoverDidClose:(NSNotification *)notification {
    [MetricsMonitor sharedMonitor].fullScanEnabled = NO;
    if (_flagsMonitor) {
        [NSEvent removeMonitor:_flagsMonitor];
        _flagsMonitor = nil;
    }
}

- (void)togglePopover:(id)sender {
    if (_popover.isShown) {
        [self closePopover];
    } else {
        [MetricsMonitor sharedMonitor].fullScanEnabled = YES;
        [_popoverVC updateWithSnapshot:[MetricsMonitor sharedMonitor].latestSnapshot];
        [_popover showRelativeToRect:_statusItem.button.bounds ofView:_statusItem.button preferredEdge:NSRectEdgeMinY];
        [NSApp activateIgnoringOtherApps:YES];
    }
}

- (void)closePopover {
    if (_popover.isShown) {
        [_popover performClose:nil];
    }
}

@end
