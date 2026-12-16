#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface PulselineRingBuffer : NSObject

@property (nonatomic, assign, readonly) NSUInteger capacity;
@property (nonatomic, copy, readonly) NSArray<NSNumber *> *values;

- (instancetype)initWithCapacity:(NSUInteger)capacity;
- (void)appendValue:(double)value;

@end

NS_ASSUME_NONNULL_END
