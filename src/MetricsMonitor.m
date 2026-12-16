#import "MetricsMonitor.h"
#import "RingBuffer.h"
#import "Prefs.h"

NSString * const PulselineMetricsDidUpdateNotification = @"PulselineMetricsDidUpdateNotification";

@implementation MetricsSnapshot
@end

@implementation MetricsMonitor {
    dispatch_queue_t _workQueue;
    NSTimer *_timer;
    BOOL _running;
    BOOL _isSampling;
    CPUMetrics *_cpuMetrics;
    MemoryMetrics *_memoryMetrics;
    PulselineRingBuffer *_cpuHistory;
    PulselineRingBuffer *_ramHistory;
}

+ (instancetype)sharedMonitor {
    static MetricsMonitor *sInstance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        sInstance = [[MetricsMonitor alloc] init];
    });
    return sInstance;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _workQueue = dispatch_queue_create("io.github.tikacrazy.pulseline.metrics", DISPATCH_QUEUE_SERIAL);
        _cpuMetrics = [[CPUMetrics alloc] init];
        _memoryMetrics = [[MemoryMetrics alloc] init];
        _cpuHistory = [[PulselineRingBuffer alloc] initWithCapacity:60];
        _ramHistory = [[PulselineRingBuffer alloc] initWithCapacity:60];

        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(onPrefsChanged:)
                                                     name:PulselinePrefsDidChangeNotification
                                                   object:nil];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [self stop];
}

- (void)setFullScanEnabled:(BOOL)fullScanEnabled {
    if (_fullScanEnabled == fullScanEnabled) return;
    _fullScanEnabled = fullScanEnabled;
    if (fullScanEnabled && _running) {
        [self refreshNow];
    }
}

- (void)onPrefsChanged:(NSNotification *)note {
    if (_running) {
        [self scheduleTimer];
        [self refreshNow];
    }
}

- (void)start {
    if (_running) return;
    _running = YES;
    [self scheduleTimer];
    [self refreshNow];
}

- (void)stop {
    _running = NO;
    if (_timer) {
        [_timer invalidate];
        _timer = nil;
    }
}

- (void)scheduleTimer {
    if (_timer) {
        [_timer invalidate];
        _timer = nil;
    }
    NSTimeInterval interval = [PulselinePrefs pollIntervalSeconds];
    __weak typeof(self) weakSelf = self;
    _timer = [NSTimer scheduledTimerWithTimeInterval:interval repeats:YES block:^(NSTimer * _Nonnull timer) {
        [weakSelf refreshNow];
    }];
    _timer.tolerance = 0.5;
}

- (void)refreshNow {
    BOOL full = _fullScanEnabled;
    BOOL needCPU = full || [PulselinePrefs showCPUInMenu];
    BOOL needRAM = full || [PulselinePrefs showRAMInMenu];

    __weak typeof(self) weakSelf = self;
    dispatch_async(_workQueue, ^{
        [weakSelf sampleOnWorkQueueCPU:needCPU ram:needRAM];
    });
}

- (void)sampleOnWorkQueueCPU:(BOOL)needCPU ram:(BOOL)needRAM {
    if (_isSampling) return;
    _isSampling = YES;

    CPUReading *cpu = needCPU ? [_cpuMetrics sample] : nil;
    MemoryReading *mem = needRAM ? [_memoryMetrics sample] : nil;

    if (cpu) [_cpuHistory appendValue:cpu.totalPercent];
    if (mem) [_ramHistory appendValue:mem.usedPercent];

    MetricsSnapshot *snap = [[MetricsSnapshot alloc] init];
    snap.cpu = cpu;
    snap.memory = mem;
    snap.cpuHistory = _cpuHistory.values;
    snap.ramHistory = _ramHistory.values;

    _isSampling = NO;

    dispatch_async(dispatch_get_main_queue(), ^{
        self->_latestSnapshot = snap;
        [[NSNotificationCenter defaultCenter] postNotificationName:PulselineMetricsDidUpdateNotification
                                                            object:self];
    });
}

@end
