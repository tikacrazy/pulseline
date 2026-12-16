#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

@interface SparklineView : NSView

@property (nonatomic, copy) NSArray<NSNumber *> *values;
@property (nonatomic, assign) double maxValue;
@property (nonatomic, strong) NSColor *lineColor;

@end

/// Renders a compact menu bar sparkline image (template when tintColor is nil).
NSImage *PulselineMakeMiniChartImage(NSArray<NSNumber *> *values,
                                     double maxValue,
                                     NSSize size,
                                     NSColor *_Nullable tintColor);

NS_ASSUME_NONNULL_END
