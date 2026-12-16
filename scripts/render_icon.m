// Draws the 1024x1024 Pulseline icon: rose-crimson rounded square (#E11D48) with an ECG pulse line.
// Build and run: clang -fobjc-arc -framework Cocoa scripts/render_icon.m -o /tmp/render_icon && /tmp/render_icon icon.png
// Then: scripts/make_icns.sh icon.png
#import <Cocoa/Cocoa.h>

static NSColor *C(CGFloat r, CGFloat g, CGFloat b, CGFloat a) {
    return [NSColor colorWithSRGBRed:r/255.0 green:g/255.0 blue:b/255.0 alpha:a];
}

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        const CGFloat S = 1024;
        NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL
                                                                        pixelsWide:S
                                                                        pixelsHigh:S
                                                                     bitsPerSample:8
                                                                   samplesPerPixel:4
                                                                          hasAlpha:YES
                                                                          isPlanar:NO
                                                                    colorSpaceName:NSDeviceRGBColorSpace
                                                                       bytesPerRow:0
                                                                      bitsPerPixel:0];
        [NSGraphicsContext saveGraphicsState];
        [NSGraphicsContext setCurrentContext:[NSGraphicsContext graphicsContextWithBitmapImageRep:rep]];

        // Rounded-square background (#E11D48 -> #9F1239)
        NSBezierPath *body = [NSBezierPath bezierPathWithRoundedRect:NSMakeRect(100, 100, 824, 824) xRadius:185 yRadius:185];
        NSShadow *sh = [NSShadow new];
        sh.shadowColor = [NSColor colorWithWhite:0 alpha:0.35];
        sh.shadowBlurRadius = 28;
        sh.shadowOffset = NSMakeSize(0, -12);
        [NSGraphicsContext saveGraphicsState];
        [sh set];
        [C(225, 29, 72, 1) setFill];
        [body fill];
        [NSGraphicsContext restoreGraphicsState];

        [[[NSGradient alloc] initWithStartingColor:C(244, 63, 94, 1) endingColor:C(159, 18, 57, 1)] drawInBezierPath:body angle:-60];
        [C(255, 255, 255, 0.16) setStroke];
        body.lineWidth = 3;
        [body stroke];

        // Subtle baseline grid lines
        [NSGraphicsContext saveGraphicsState];
        [body addClip];
        [C(255, 255, 255, 0.12) setStroke];
        for (int i = 1; i <= 3; i++) {
            CGFloat y = 260 + i * 125;
            NSBezierPath *g = [NSBezierPath bezierPath];
            [g moveToPoint:NSMakePoint(130, y)];
            [g lineToPoint:NSMakePoint(894, y)];
            g.lineWidth = 4;
            [g stroke];
        }

        // Glow + crisp ECG pulse line
        NSShadow *pulseShadow = [NSShadow new];
        pulseShadow.shadowColor = [NSColor colorWithWhite:0 alpha:0.25];
        pulseShadow.shadowBlurRadius = 16;
        pulseShadow.shadowOffset = NSMakeSize(0, -6);

        NSBezierPath *pulse = [NSBezierPath bezierPath];
        [pulse moveToPoint:NSMakePoint(170, 500)];
        [pulse lineToPoint:NSMakePoint(310, 500)];
        [pulse lineToPoint:NSMakePoint(365, 390)];
        [pulse lineToPoint:NSMakePoint(455, 760)];
        [pulse lineToPoint:NSMakePoint(555, 270)];
        [pulse lineToPoint:NSMakePoint(635, 580)];
        [pulse lineToPoint:NSMakePoint(695, 500)];
        [pulse lineToPoint:NSMakePoint(854, 500)];
        pulse.lineWidth = 46;
        pulse.lineJoinStyle = NSLineJoinStyleRound;
        pulse.lineCapStyle = NSLineCapStyleRound;

        [NSGraphicsContext saveGraphicsState];
        [pulseShadow set];
        [C(255, 241, 242, 0.98) setStroke];
        [pulse stroke];
        [NSGraphicsContext restoreGraphicsState];

        [NSGraphicsContext restoreGraphicsState];
        [NSGraphicsContext restoreGraphicsState];

        NSData *png = [rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
        [png writeToFile:[NSString stringWithUTF8String:argc > 1 ? argv[1] : "icon.png"] atomically:YES];
    }
    return 0;
}
