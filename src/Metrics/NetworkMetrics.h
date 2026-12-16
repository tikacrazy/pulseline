#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef struct {
    uint64_t deltaDownBytes;
    uint64_t deltaUpBytes;
    double downBytesPerSec;
    double upBytesPerSec;
} PulselineNetworkDelta;

/// Pure calculation with counter-reset / wraparound guard (negative deltas become 0).
PulselineNetworkDelta PulselineComputeNetworkDelta(uint64_t prevIn,
                                                   uint64_t prevOut,
                                                   uint64_t curIn,
                                                   uint64_t curOut,
                                                   double elapsedSeconds);

/// Filters out loopback, tunnel, AWDL, low-latency Wi-Fi, and bridge interfaces.
BOOL PulselineShouldIncludeNetworkInterface(const char * _Nullable ifName);

@interface NetworkReading : NSObject
@property (nonatomic, assign) double downBytesPerSec;
@property (nonatomic, assign) double upBytesPerSec;
@property (nonatomic, assign) uint64_t sessionDownBytes;
@property (nonatomic, assign) uint64_t sessionUpBytes;
@property (nonatomic, copy, nullable) NSString *primaryInterface;
@property (nonatomic, copy, nullable) NSString *interfaceDisplayName;
@property (nonatomic, copy, nullable) NSString *localIPv4;
@end

@interface NetworkMetrics : NSObject
- (nullable NetworkReading *)sample;
@end

NS_ASSUME_NONNULL_END
