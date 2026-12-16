#import "StatusItemController.h"
#import "MetricsMonitor.h"
#import "SparklineView.h"
#import "Prefs.h"
#import "Localization.h"
#include <math.h>

@interface PulselinePopoverViewController : NSViewController
@property (nonatomic, copy, nullable) void (^onOpenSettings)(void);
@property (nonatomic, copy, nullable) void (^onCheckForUpdates)(void);
- (void)updateWithSnapshot:(nullable MetricsSnapshot *)snapshot;
@end

@implementation PulselinePopoverViewController {
    NSScrollView *_scrollView;
    NSStackView *_rootStack;
    NSMutableSet<NSString *> *_collapsedSections;
    MetricsSnapshot *_lastSnapshot;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _collapsedSections = [NSMutableSet set];
    }
    return self;
}

- (void)loadView {
    NSView *container = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 340, 420)];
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
    lbl.font = [NSFont systemFontOfSize:size weight:weight];
    lbl.textColor = color ?: [NSColor labelColor];
    lbl.lineBreakMode = NSLineBreakByTruncatingTail;
    return lbl;
}

- (NSView *)makeKVRow:(NSString *)k value:(NSString *)v {
    NSView *row = [[NSView alloc] init];
    row.translatesAutoresizingMaskIntoConstraints = NO;
    [row.widthAnchor constraintEqualToConstant:296].active = YES;
    [row.heightAnchor constraintEqualToConstant:16].active = YES;

    NSTextField *kl = [self makeLabel:k size:11.5 weight:NSFontWeightRegular color:[NSColor secondaryLabelColor]];
    NSTextField *vl = [self makeLabel:v size:11.5 weight:NSFontWeightMedium color:[NSColor labelColor]];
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
    return row;
}

- (void)onToggleSection:(NSButton *)sender {
    NSString *secId = sender.identifier;
    if (!secId) return;
    if ([_collapsedSections containsObject:secId]) {
        [_collapsedSections removeObject:secId];
    } else {
        [_collapsedSections addObject:secId];
    }
    [self updateWithSnapshot:_lastSnapshot];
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

- (NSView *)makeSectionCard:(NSString *)secId
                     symbol:(NSString *)symbolName
                      title:(NSString *)title
                      value:(NSString *)valText
                 valueColor:(nullable NSColor *)valColor
                    history:(NSArray<NSNumber *> *)history
                   maxValue:(double)maxVal
                  lineColor:(NSColor *)lineColor
                detailViews:(NSArray<NSView *> *)details {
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
    NSTextField *vLbl = [self makeLabel:valText size:12.0 weight:NSFontWeightSemibold color:(valColor ?: [NSColor labelColor])];
    vLbl.font = [NSFont monospacedDigitSystemFontOfSize:12.0 weight:NSFontWeightSemibold];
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

    if (!collapsed) {
        if (history.count > 0) {
            SparklineView *spark = [[SparklineView alloc] initWithFrame:NSMakeRect(0, 0, 296, 36)];
            spark.translatesAutoresizingMaskIntoConstraints = NO;
            [spark.widthAnchor constraintEqualToConstant:296].active = YES;
            [spark.heightAnchor constraintEqualToConstant:36].active = YES;
            spark.lineColor = lineColor;
            spark.maxValue = maxVal;
            spark.values = history;
            [items addObject:spark];
        }

        [items addObjectsFromArray:details];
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

    return card;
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
    NSString *appPath = @"/Applications/Fanline.app";
    if ([[NSFileManager defaultManager] fileExistsAtPath:appPath]) {
        [[NSWorkspace sharedWorkspace] openApplicationAtURL:[NSURL fileURLWithPath:appPath]
                                              configuration:[NSWorkspaceOpenConfiguration configuration]
                                          completionHandler:nil];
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

- (void)updateWithSnapshot:(nullable MetricsSnapshot *)snapshot {
    _lastSnapshot = snapshot;
    if (!_rootStack) return;

    for (NSView *v in [_rootStack.arrangedSubviews copy]) {
        [_rootStack removeArrangedSubview:v];
        [v removeFromSuperview];
    }

    NSColor *rose = [NSColor colorWithSRGBRed:225/255.0 green:29/255.0 blue:72/255.0 alpha:1.0];

    // Header bar with app icon badge, title, and compact icon buttons
    NSView *topBar = [[NSView alloc] init];
    topBar.translatesAutoresizingMaskIntoConstraints = NO;
    [topBar.widthAnchor constraintEqualToConstant:316].active = YES;
    [topBar.heightAnchor constraintEqualToConstant:24].active = YES;

    NSView *appBadge = [self makeIconBadge:@"waveform.path.ecg" color:rose size:20.0];
    NSTextField *appTitle = [self makeLabel:@"Pulseline" size:13.5 weight:NSFontWeightBold color:[NSColor labelColor]];
    appTitle.translatesAutoresizingMaskIntoConstraints = NO;

    NSButton *gearBtn = [NSButton buttonWithImage:([NSImage imageWithSystemSymbolName:@"gearshape" accessibilityDescription:L(@"Settings…")] ?: [NSImage new])
                                           target:self
                                           action:@selector(onSettingsClicked:)];
    gearBtn.bordered = NO;
    gearBtn.toolTip = L(@"Settings…");
    gearBtn.contentTintColor = [NSColor secondaryLabelColor];
    gearBtn.translatesAutoresizingMaskIntoConstraints = NO;

    NSButton *updBtn = [NSButton buttonWithImage:([NSImage imageWithSystemSymbolName:@"arrow.clockwise.circle" accessibilityDescription:L(@"Check for Updates…")] ?: [NSImage new])
                                          target:self
                                          action:@selector(onUpdatesClicked:)];
    updBtn.bordered = NO;
    updBtn.toolTip = L(@"Check for Updates…");
    updBtn.contentTintColor = [NSColor secondaryLabelColor];
    updBtn.translatesAutoresizingMaskIntoConstraints = NO;

    NSButton *pwrBtn = [NSButton buttonWithImage:([NSImage imageWithSystemSymbolName:@"power" accessibilityDescription:L(@"Quit")] ?: [NSImage new])
                                          target:self
                                          action:@selector(onQuitClicked:)];
    pwrBtn.bordered = NO;
    pwrBtn.toolTip = L(@"Quit");
    pwrBtn.contentTintColor = [NSColor secondaryLabelColor];
    pwrBtn.translatesAutoresizingMaskIntoConstraints = NO;

    [topBar addSubview:appBadge];
    [topBar addSubview:appTitle];
    [topBar addSubview:gearBtn];
    [topBar addSubview:updBtn];
    [topBar addSubview:pwrBtn];
    [NSLayoutConstraint activateConstraints:@[
        [appBadge.leadingAnchor constraintEqualToAnchor:topBar.leadingAnchor],
        [appBadge.centerYAnchor constraintEqualToAnchor:topBar.centerYAnchor],
        [appTitle.leadingAnchor constraintEqualToAnchor:appBadge.trailingAnchor constant:7],
        [appTitle.centerYAnchor constraintEqualToAnchor:topBar.centerYAnchor],
        [pwrBtn.trailingAnchor constraintEqualToAnchor:topBar.trailingAnchor],
        [pwrBtn.centerYAnchor constraintEqualToAnchor:topBar.centerYAnchor],
        [updBtn.trailingAnchor constraintEqualToAnchor:pwrBtn.leadingAnchor constant:-10],
        [updBtn.centerYAnchor constraintEqualToAnchor:topBar.centerYAnchor],
        [gearBtn.trailingAnchor constraintEqualToAnchor:updBtn.leadingAnchor constant:-10],
        [gearBtn.centerYAnchor constraintEqualToAnchor:topBar.centerYAnchor]
    ]];
    [_rootStack addArrangedSubview:topBar];

    // 1. CPU
    if ([[NSUserDefaults standardUserDefaults] boolForKey:PulselinePanelShowCPUKey]) {
        CPUReading *cpu = snapshot.cpu;
        NSString *val = cpu ? [NSString stringWithFormat:@"%.0f%%", cpu.totalPercent] : @"--%";
        NSColor *vCol = [NSColor labelColor];
        if (cpu.totalPercent >= [PulselinePrefs redThresholdPercent]) vCol = [NSColor systemRedColor];
        else if (cpu.totalPercent >= [PulselinePrefs orangeThresholdPercent]) vCol = [NSColor systemOrangeColor];

        NSMutableArray<NSView *> *det = [NSMutableArray array];
        if (cpu) {
            [det addObject:[self makeKVRow:L(@"User / System / Idle")
                                     value:[NSString stringWithFormat:@"%.1f%% / %.1f%% / %.1f%%", cpu.userPercent, cpu.systemPercent, cpu.idlePercent]]];
            if (cpu.hasPEBreakdown) {
                [det addObject:[self makeKVRow:[NSString stringWithFormat:L(@"Performance (%ld) / Efficiency (%ld)"), (long)cpu.pCoreCount, (long)cpu.eCoreCount]
                                         value:[NSString stringWithFormat:@"%.0f%% / %.0f%%", cpu.pCorePercent, cpu.eCorePercent]]];
            }
            [det addObject:[self makeKVRow:L(@"Load average")
                                     value:[NSString stringWithFormat:@"%.2f · %.2f · %.2f", cpu.load1m, cpu.load5m, cpu.load15m]]];
            [det addObject:[self makeKVRow:L(@"Uptime") value:[PulselinePrefs formatDuration:cpu.uptimeSeconds]]];
        }
        [_rootStack addArrangedSubview:[self makeSectionCard:@"cpu"
                                                        symbol:@"cpu"
                                                         title:L(@"CPU")
                                                       value:val
                                                  valueColor:vCol
                                                     history:(snapshot.cpuHistory ?: @[])
                                                    maxValue:100.0
                                                   lineColor:rose
                                                 detailViews:det]];
    }

    // 1b. GPU (only when available)
    if ([[NSUserDefaults standardUserDefaults] boolForKey:PulselinePanelShowGPUKey] && snapshot.gpu && snapshot.gpu.available) {
        GPUReading *gpu = snapshot.gpu;
        NSString *val = [NSString stringWithFormat:@"%.0f%%", gpu.utilizationPercent];
        NSColor *vCol = [NSColor labelColor];
        if (gpu.utilizationPercent >= [PulselinePrefs redThresholdPercent]) vCol = [NSColor systemRedColor];
        else if (gpu.utilizationPercent >= [PulselinePrefs orangeThresholdPercent]) vCol = [NSColor systemOrangeColor];

        NSMutableArray<NSView *> *det = [NSMutableArray array];
        if (gpu.modelName.length > 0) {
            [det addObject:[self makeKVRow:L(@"Model") value:gpu.modelName]];
        }
        if (gpu.inUseMemoryBytes > 0) {
            [det addObject:[self makeKVRow:L(@"GPU Memory") value:[PulselinePrefs formatBytes:gpu.inUseMemoryBytes]]];
        }
        [_rootStack addArrangedSubview:[self makeSectionCard:@"gpu"
                                                        symbol:@"square.grid.2x2"
                                                         title:L(@"GPU")
                                                       value:val
                                                  valueColor:vCol
                                                     history:(snapshot.gpuHistory ?: @[])
                                                    maxValue:100.0
                                                   lineColor:[NSColor systemPurpleColor]
                                                 detailViews:det]];
    }

    // 2. RAM
    if ([[NSUserDefaults standardUserDefaults] boolForKey:PulselinePanelShowRAMKey]) {
        MemoryReading *mem = snapshot.memory;
        NSString *val = mem ? [NSString stringWithFormat:@"%@ / %@", [PulselinePrefs formatBytes:mem.usedBytes], [PulselinePrefs formatBytes:mem.totalBytes]] : @"--";
        NSColor *vCol = [NSColor labelColor];
        if (mem.usedPercent >= [PulselinePrefs redThresholdPercent]) vCol = [NSColor systemRedColor];
        else if (mem.usedPercent >= [PulselinePrefs orangeThresholdPercent]) vCol = [NSColor systemOrangeColor];

        NSMutableArray<NSView *> *det = [NSMutableArray array];
        if (mem) {
            NSString *pStr = (mem.pressureLevel == PulselineMemoryPressureCritical) ? L(@"Critical") :
                             (mem.pressureLevel == PulselineMemoryPressureWarning) ? L(@"Warning") : L(@"Normal");
            [det addObject:[self makeKVRow:L(@"Memory pressure") value:pStr]];
            [det addObject:[self makeKVRow:L(@"App / Wired / Compressed")
                                     value:[NSString stringWithFormat:@"%@ / %@ / %@",
                                            [PulselinePrefs formatBytes:mem.appBytes],
                                            [PulselinePrefs formatBytes:mem.wiredBytes],
                                            [PulselinePrefs formatBytes:mem.compressedBytes]]]];
            [det addObject:[self makeKVRow:L(@"Cached / Swap")
                                     value:[NSString stringWithFormat:@"%@ / %@",
                                            [PulselinePrefs formatBytes:mem.cachedBytes],
                                            [PulselinePrefs formatBytes:mem.swapUsedBytes]]]];
        }
        [_rootStack addArrangedSubview:[self makeSectionCard:@"ram"
                                                        symbol:@"memorychip"
                                                         title:L(@"RAM")
                                                       value:val
                                                  valueColor:vCol
                                                     history:(snapshot.ramHistory ?: @[])
                                                    maxValue:100.0
                                                   lineColor:[NSColor systemBlueColor]
                                                 detailViews:det]];
    }

    // 3. Network
    if ([[NSUserDefaults standardUserDefaults] boolForKey:PulselinePanelShowNetworkKey]) {
        NetworkReading *net = snapshot.network;
        NSString *val = net ? [NSString stringWithFormat:@"↓%@  ↑%@",
                               [PulselinePrefs formatRateBytesPerSec:net.downBytesPerSec],
                               [PulselinePrefs formatRateBytesPerSec:net.upBytesPerSec]] : @"--";
        NSMutableArray<NSView *> *det = [NSMutableArray array];
        if (net) {
            if (net.primaryInterface.length > 0) {
                NSString *ifaceLabel = net.interfaceDisplayName.length > 0
                    ? [NSString stringWithFormat:@"%@ (%@)", net.interfaceDisplayName, net.primaryInterface]
                    : net.primaryInterface;
                [det addObject:[self makeKVRow:L(@"Interface") value:ifaceLabel]];
            }
            if (net.localIPv4.length > 0) {
                [det addObject:[self makeKVRow:L(@"Local IP") value:net.localIPv4]];
            }
            [det addObject:[self makeKVRow:L(@"Session (Down / Up)")
                                     value:[NSString stringWithFormat:@"%@ / %@",
                                            [PulselinePrefs formatBytes:net.sessionDownBytes],
                                            [PulselinePrefs formatBytes:net.sessionUpBytes]]]];
        }
        [_rootStack addArrangedSubview:[self makeSectionCard:@"network"
                                                        symbol:@"network"
                                                         title:L(@"Network")
                                                       value:val
                                                  valueColor:[NSColor labelColor]
                                                     history:(snapshot.netDownHistory ?: @[])
                                                    maxValue:0.0
                                                   lineColor:[NSColor systemGreenColor]
                                                 detailViews:det]];
    }

    // 4. Disk
    if ([[NSUserDefaults standardUserDefaults] boolForKey:PulselinePanelShowDiskKey]) {
        DiskReading *disk = snapshot.disk;
        NSString *val = disk && disk.rootTotalBytes > 0
            ? [NSString stringWithFormat:@"%@ %@", [PulselinePrefs formatBytes:disk.rootFreeBytes], L(@"free")]
            : @"--";
        NSMutableArray<NSView *> *det = [NSMutableArray array];
        if (disk) {
            [det addObject:[self makeKVRow:L(@"Read / Write")
                                     value:[NSString stringWithFormat:@"%@ / %@",
                                            [PulselinePrefs formatRateBytesPerSec:disk.readBytesPerSec],
                                            [PulselinePrefs formatRateBytesPerSec:disk.writeBytesPerSec]]]];
            for (DiskVolumeInfo *vol in disk.volumes) {
                [det addObject:[self makeKVRow:vol.name
                                         value:[NSString stringWithFormat:@"%@ / %@ (%.0f%%)",
                                                [PulselinePrefs formatBytes:vol.usedBytes],
                                                [PulselinePrefs formatBytes:vol.totalBytes],
                                                vol.usedPercent]]];
            }
        }
        [_rootStack addArrangedSubview:[self makeSectionCard:@"disk"
                                                        symbol:@"internaldrive"
                                                         title:L(@"Disk")
                                                       value:val
                                                  valueColor:[NSColor labelColor]
                                                     history:@[]
                                                    maxValue:100.0
                                                   lineColor:[NSColor systemTealColor]
                                                 detailViews:det]];
    }

    // 5. Battery (only when machine has a battery)
    if ([[NSUserDefaults standardUserDefaults] boolForKey:PulselinePanelShowBatteryKey] && snapshot.battery && snapshot.battery.hasBattery) {
        BatteryReading *bat = snapshot.battery;
        NSString *stateStr = bat.isCharging ? L(@"Charging") : (bat.isPluggedIn ? L(@"Plugged in") : L(@"On battery"));
        NSString *val = [NSString stringWithFormat:@"%.0f%% · %@", bat.chargePercent, stateStr];
        NSColor *vCol = (!bat.isPluggedIn && bat.chargePercent <= 15.0) ? [NSColor systemRedColor] : [NSColor labelColor];

        NSMutableArray<NSView *> *det = [NSMutableArray array];
        if (bat.timeRemainingMinutes >= 0) {
            NSInteger hrs = bat.timeRemainingMinutes / 60;
            NSInteger mins = bat.timeRemainingMinutes % 60;
            NSString *tStr = (hrs > 0)
                ? [NSString stringWithFormat:@"%ldh %ldm", (long)hrs, (long)mins]
                : [NSString stringWithFormat:@"%ldm", (long)mins];
            [det addObject:[self makeKVRow:L(@"Time remaining") value:tStr]];
        }
        if (!isnan(bat.powerWatts)) {
            [det addObject:[self makeKVRow:L(@"Power") value:[NSString stringWithFormat:@"%+.1f W", bat.powerWatts]]];
        }
        if (bat.healthPercent >= 0.0) {
            [det addObject:[self makeKVRow:L(@"Health") value:[NSString stringWithFormat:@"%.0f%%", bat.healthPercent]]];
        }
        if (bat.cycleCount >= 0) {
            [det addObject:[self makeKVRow:L(@"Cycle count") value:[NSString stringWithFormat:@"%ld", (long)bat.cycleCount]]];
        }
        if (bat.adapterWatts > 0) {
            [det addObject:[self makeKVRow:L(@"Adapter") value:[NSString stringWithFormat:@"%ld W", (long)bat.adapterWatts]]];
        }
        [_rootStack addArrangedSubview:[self makeSectionCard:@"battery"
                                                        symbol:(bat.isCharging ? @"battery.100percent.bolt" : @"battery.100percent")
                                                         title:L(@"Battery")
                                                       value:val
                                                  valueColor:vCol
                                                     history:@[]
                                                    maxValue:100.0
                                                   lineColor:[NSColor systemGreenColor]
                                                 detailViews:det]];
    }

    // 6. Top Apps (only sampled while popover is open)
    if ([[NSUserDefaults standardUserDefaults] boolForKey:PulselinePanelShowTopAppsKey]) {
        ProcessReading *proc = snapshot.processes;
        NSMutableArray<NSView *> *det = [NSMutableArray array];
        if (proc && (proc.topCPUApps.count > 0 || proc.topRAMApps.count > 0)) {
            if (proc.topCPUApps.count > 0) {
                [det addObject:[self makeLabel:L(@"Top CPU") size:11.0 weight:NSFontWeightSemibold color:[NSColor secondaryLabelColor]]];
                for (AppProcessSummary *a in proc.topCPUApps) {
                    NSString *m = [NSString stringWithFormat:@"%.1f%%", a.cpuPercent];
                    [det addObject:[self makeProcessRow:a metricText:m]];
                }
            }
            if (proc.topRAMApps.count > 0) {
                [det addObject:[self makeLabel:L(@"Top Memory") size:11.0 weight:NSFontWeightSemibold color:[NSColor secondaryLabelColor]]];
                for (AppProcessSummary *a in proc.topRAMApps) {
                    [det addObject:[self makeProcessRow:a metricText:[PulselinePrefs formatBytes:a.memoryBytes]]];
                }
            }
        } else {
            [det addObject:[self makeLabel:L(@"Sampling processes…") size:11.5 weight:NSFontWeightRegular color:[NSColor secondaryLabelColor]]];
        }
        NSButton *amBtn = [NSButton buttonWithTitle:L(@"Open Activity Monitor") target:self action:@selector(onOpenActivityMonitor:)];
        amBtn.bezelStyle = NSBezelStyleInline;
        amBtn.font = [NSFont systemFontOfSize:11.0 weight:NSFontWeightMedium];
        [det addObject:amBtn];

        [_rootStack addArrangedSubview:[self makeSectionCard:@"topapps"
                                                        symbol:@"flame"
                                                         title:L(@"Top Apps")
                                                       value:L(@"⌥ Force Quit")
                                                  valueColor:[NSColor secondaryLabelColor]
                                                     history:@[]
                                                    maxValue:100.0
                                                   lineColor:[NSColor systemPinkColor]
                                                 detailViews:det]];
    }

    // Footer: Fanline link + Settings/Quit
    NSButton *fanlineBtn = [NSButton buttonWithTitle:L(@"Temperatures and fans → Fanline") target:self action:@selector(onOpenFanline:)];
    fanlineBtn.bezelStyle = NSBezelStyleInline;
    fanlineBtn.font = [NSFont systemFontOfSize:11.5 weight:NSFontWeightMedium];
    [_rootStack addArrangedSubview:fanlineBtn];

    [_rootStack layoutSubtreeIfNeeded];
    CGFloat contentH = _rootStack.fittingSize.height;
    self.preferredContentSize = NSMakeSize(340, MIN(MAX(contentH, 160.0), 580.0));
}

@end

@interface StatusItemController () <NSPopoverDelegate>
@property (nonatomic, strong) NSStatusItem *statusItem;
@property (nonatomic, strong) NSPopover *popover;
@property (nonatomic, strong) PulselinePopoverViewController *popoverVC;
@property (nonatomic, copy) NSString *lastRenderSignature;
@end

@implementation StatusItemController

- (instancetype)init {
    self = [super init];
    if (self) {
        _statusItem = [[NSStatusBar systemStatusBar] statusItemWithLength:NSVariableStatusItemLength];
        _statusItem.button.target = self;
        _statusItem.button.action = @selector(togglePopover:);
        [self updateStatusButtonWithSnapshot:nil];

        _popoverVC = [[PulselinePopoverViewController alloc] init];
        __weak typeof(self) weakSelf = self;
        _popoverVC.onOpenSettings = ^{
            [weakSelf closePopover];
            if (weakSelf.onOpenSettings) weakSelf.onOpenSettings();
        };
        _popoverVC.onCheckForUpdates = ^{
            [weakSelf closePopover];
            if (weakSelf.onCheckForUpdates) weakSelf.onCheckForUpdates();
        };

        _popover = [[NSPopover alloc] init];
        _popover.contentViewController = _popoverVC;
        _popover.behavior = NSPopoverBehaviorTransient;
        _popover.delegate = self;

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
    NSImage *sym = [NSImage imageWithSystemSymbolName:symbolName accessibilityDescription:nil];
    if (sym) {
        NSImageSymbolConfiguration *cfg = [NSImageSymbolConfiguration configurationWithPointSize:11.0 weight:NSFontWeightMedium];
        sym = [sym imageWithSymbolConfiguration:cfg];
        [sym setTemplate:YES];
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
            [charts addObject:PulselineMakeMiniChartImage(snapshot.cpuHistory ?: @[], 100.0, NSMakeSize(28, 18), c)];
        }
        if (showGPU && snapshot.gpu) {
            NSColor *c = [self colorForPercent:snapshot.gpu.utilizationPercent];
            if (c) anyAlert = YES;
            [charts addObject:PulselineMakeMiniChartImage(snapshot.gpuHistory ?: @[], 100.0, NSMakeSize(28, 18), c)];
        }
        if (showRAM && snapshot.memory) {
            NSColor *c = [self colorForPercent:snapshot.memory.usedPercent];
            if (c) anyAlert = YES;
            [charts addObject:PulselineMakeMiniChartImage(snapshot.ramHistory ?: @[], 100.0, NSMakeSize(28, 18), c)];
        }
        if (showNet && snapshot.network) {
            [charts addObject:PulselineMakeMiniChartImage(snapshot.netDownHistory ?: @[], 0.0, NSMakeSize(28, 18), nil)];
        }
        CGFloat totalW = charts.count * 28.0 + (charts.count > 1 ? (charts.count - 1) * 4.0 : 0.0);
        NSImage *combined = [NSImage imageWithSize:NSMakeSize(MAX(28, totalW), 18) flipped:NO drawingHandler:^BOOL(NSRect dstRect) {
            CGFloat x = 0;
            for (NSImage *ch in charts) {
                [ch drawInRect:NSMakeRect(x, 0, 28, 18) fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1.0];
                x += 32.0;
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

    // CompactText with crisp SF Symbols
    NSMutableArray<NSString *> *sigParts = [NSMutableArray array];
    NSColor *alertCol = nil;
    if (showCPU && snapshot.cpu) {
        [sigParts addObject:[NSString stringWithFormat:@"C%.0f", snapshot.cpu.totalPercent]];
        alertCol = [self colorForPercent:snapshot.cpu.totalPercent];
    }
    if (showGPU && snapshot.gpu) {
        [sigParts addObject:[NSString stringWithFormat:@"G%.0f", snapshot.gpu.utilizationPercent]];
        NSColor *gc = [self colorForPercent:snapshot.gpu.utilizationPercent];
        if (gc == [NSColor systemRedColor] || (!alertCol && gc)) alertCol = gc;
    }
    if (showRAM && snapshot.memory) {
        [sigParts addObject:[NSString stringWithFormat:@"R%.0f", snapshot.memory.usedPercent]];
        NSColor *rc = [self colorForPercent:snapshot.memory.usedPercent];
        if (rc == [NSColor systemRedColor] || (!alertCol && rc)) alertCol = rc;
    }
    if (showDisk && snapshot.disk) {
        [sigParts addObject:[NSString stringWithFormat:@"D%.0f", snapshot.disk.rootUsedPercent]];
    }
    if (showBatt && snapshot.battery) {
        [sigParts addObject:[NSString stringWithFormat:@"B%.0f", snapshot.battery.chargePercent]];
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

    NSFont *font = [NSFont monospacedDigitSystemFontOfSize:12.0 weight:NSFontWeightMedium];
    NSColor *fg = alertCol ?: [NSColor labelColor];
    NSMutableAttributedString *attr = [[NSMutableAttributedString alloc] init];

    if (showCPU && snapshot.cpu) {
        [self appendSymbol:@"cpu" text:[NSString stringWithFormat:@"%.0f%%", snapshot.cpu.totalPercent] toAttributedString:attr font:font color:fg];
    }
    if (showGPU && snapshot.gpu) {
        [self appendSymbol:@"square.grid.2x2" text:[NSString stringWithFormat:@"%.0f%%", snapshot.gpu.utilizationPercent] toAttributedString:attr font:font color:fg];
    }
    if (showRAM && snapshot.memory) {
        [self appendSymbol:@"memorychip" text:[NSString stringWithFormat:@"%.0f%%", snapshot.memory.usedPercent] toAttributedString:attr font:font color:fg];
    }
    if (showDisk && snapshot.disk) {
        [self appendSymbol:@"internaldrive" text:[NSString stringWithFormat:@"%.0f%%", snapshot.disk.rootUsedPercent] toAttributedString:attr font:font color:fg];
    }
    if (showBatt && snapshot.battery) {
        NSString *bSym = snapshot.battery.isCharging ? @"battery.100percent.bolt" : @"battery.100percent";
        [self appendSymbol:bSym text:[NSString stringWithFormat:@"%.0f%%", snapshot.battery.chargePercent] toAttributedString:attr font:font color:fg];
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
}

- (void)popoverDidClose:(NSNotification *)notification {
    [MetricsMonitor sharedMonitor].fullScanEnabled = NO;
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
