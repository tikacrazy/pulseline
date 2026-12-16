#import "AppDelegate.h"
#import "Localization.h"
#import "UpdateChecker.h"

@interface AppDelegate ()
@property (nonatomic, strong) NSStatusItem *statusItem;
@property (nonatomic, strong) UpdateChecker *updateChecker;
@end

@implementation AppDelegate

- (void)applicationDidFinishLaunching:(NSNotification *)notification {
    [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];

    self.updateChecker = [[UpdateChecker alloc] initWithRepository:@"tikacrazy/pulseline" defaultsPrefix:@"Pulseline"];

    self.statusItem = [[NSStatusBar systemStatusBar] statusItemWithLength:NSVariableStatusItemLength];
    NSImage *img = [NSImage imageWithSystemSymbolName:@"waveform.path.ecg" accessibilityDescription:@"Pulseline"];
    if (img) {
        [img setTemplate:YES];
        self.statusItem.button.image = img;
    } else {
        self.statusItem.button.title = @"Pulseline";
    }

    NSMenu *menu = [[NSMenu alloc] init];
    NSMenuItem *quitItem = [[NSMenuItem alloc] initWithTitle:L(@"Quit Pulseline") action:@selector(terminate:) keyEquivalent:@"q"];
    [menu addItem:quitItem];
    self.statusItem.menu = menu;
}

@end
