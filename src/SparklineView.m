#import "SparklineView.h"

@implementation SparklineView

- (instancetype)initWithFrame:(NSRect)frameRect {
    self = [super initWithFrame:frameRect];
    if (self) {
        _maxValue = 100.0;
        _lineColor = [NSColor colorWithSRGBRed:225/255.0 green:29/255.0 blue:72/255.0 alpha:1.0];
        _values = @[];
    }
    return self;
}

- (void)setValues:(NSArray<NSNumber *> *)values {
    _values = [values copy] ?: @[];
    [self setNeedsDisplay:YES];
}

- (void)drawRect:(NSRect)dirtyRect {
    [super drawRect:dirtyRect];

    NSRect bounds = self.bounds;
    if (bounds.size.width <= 2 || bounds.size.height <= 2) return;

    // Subtle background track
    [[NSColor colorWithWhite:0.5 alpha:0.10] setFill];
    [[NSBezierPath bezierPathWithRoundedRect:bounds xRadius:4.0 yRadius:4.0] fill];

    if (_values.count < 2) return;

    double ceiling = (_maxValue > 0) ? _maxValue : 100.0;
    NSUInteger maxPts = 60;
    NSUInteger count = _values.count;
    CGFloat w = bounds.size.width - 4.0;
    CGFloat h = bounds.size.height - 6.0;
    CGFloat stepX = (maxPts > 1) ? (w / (CGFloat)(maxPts - 1)) : w;
    CGFloat startX = 2.0 + (CGFloat)(maxPts - MIN(maxPts, count)) * stepX;

    NSBezierPath *line = [NSBezierPath bezierPath];
    NSBezierPath *fill = [NSBezierPath bezierPath];

    for (NSUInteger i = 0; i < count; i++) {
        double v = MAX(0.0, MIN(ceiling, _values[i].doubleValue));
        CGFloat x = startX + (CGFloat)i * stepX;
        CGFloat y = 3.0 + (CGFloat)(v / ceiling) * h;
        if (i == 0) {
            [line moveToPoint:NSMakePoint(x, y)];
            [fill moveToPoint:NSMakePoint(x, 2.0)];
            [fill lineToPoint:NSMakePoint(x, y)];
        } else {
            [line lineToPoint:NSMakePoint(x, y)];
            [fill lineToPoint:NSMakePoint(x, y)];
        }
        if (i == count - 1) {
            [fill lineToPoint:NSMakePoint(x, 2.0)];
            [fill closePath];
        }
    }

    NSColor *col = _lineColor ?: [NSColor controlAccentColor];
    [[col colorWithAlphaComponent:0.18] setFill];
    [fill fill];

    [col setStroke];
    line.lineWidth = 1.5;
    line.lineJoinStyle = NSLineJoinStyleRound;
    line.lineCapStyle = NSLineCapStyleRound;
    [line stroke];
}

@end

NSImage *PulselineMakeMiniChartImage(NSArray<NSNumber *> *values,
                                     double maxValue,
                                     NSSize size,
                                     NSColor *_Nullable tintColor) {
    NSImage *img = [NSImage imageWithSize:size flipped:NO drawingHandler:^BOOL(NSRect dstRect) {
        NSRect box = NSInsetRect(dstRect, 1.0, 2.0);
        NSColor *strokeCol = tintColor ?: [NSColor labelColor];

        [[strokeCol colorWithAlphaComponent:0.25] setStroke];
        NSBezierPath *border = [NSBezierPath bezierPathWithRoundedRect:box xRadius:2.5 yRadius:2.5];
        border.lineWidth = 1.0;
        [border stroke];

        if (values.count == 0) return YES;

        double ceiling = (maxValue > 0) ? maxValue : 100.0;
        NSUInteger n = MIN((NSUInteger)14, values.count);
        NSUInteger startIdx = values.count - n;
        CGFloat innerW = box.size.width - 2.0;
        CGFloat innerH = box.size.height - 2.0;
        CGFloat barW = innerW / 14.0;

        [strokeCol setFill];
        for (NSUInteger i = 0; i < n; i++) {
            double v = MAX(0.0, MIN(ceiling, values[startIdx + i].doubleValue));
            CGFloat bh = MAX(1.5, (CGFloat)(v / ceiling) * innerH);
            CGFloat bx = box.origin.x + 1.0 + (CGFloat)(14 - n + i) * barW;
            NSRect r = NSMakeRect(bx, box.origin.y + 1.0, MAX(1.0, barW - 0.5), bh);
            NSRectFill(r);
        }
        return YES;
    }];
    [img setTemplate:(tintColor == nil)];
    return img;
}
