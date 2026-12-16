#import "RingBuffer.h"

@implementation PulselineRingBuffer {
    NSMutableArray<NSNumber *> *_items;
}

- (instancetype)initWithCapacity:(NSUInteger)capacity {
    self = [super init];
    if (self) {
        _capacity = MAX(1, capacity);
        _items = [NSMutableArray arrayWithCapacity:_capacity];
    }
    return self;
}

- (void)appendValue:(double)value {
    if (_items.count >= _capacity) {
        [_items removeObjectAtIndex:0];
    }
    [_items addObject:@(value)];
}

- (NSArray<NSNumber *> *)values {
    return [_items copy];
}

@end
