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
    NetworkMetrics *_networkMetrics;
    DiskMetrics *_diskMetrics;
    GPUMetrics *_gpuMetrics;
    BatteryMetrics *_batteryMetrics;
    ProcessMetrics *_processMetrics;
    PulselineRingBuffer *_cpuHistory;
    PulselineRingBuffer *_ramHistory;
    PulselineRingBuffer *_gpuHistory;
    PulselineRingBuffer *_netDownHistory;
    PulselineRingBuffer *_netUpHistory;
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
        _networkMetrics = [[NetworkMetrics alloc] init];
        _diskMetrics = [[DiskMetrics alloc] init];
        _gpuMetrics = [[GPUMetrics alloc] init];
        _batteryMetrics = [[BatteryMetrics alloc] init];
        _processMetrics = [[ProcessMetrics alloc] init];
        _cpuHistory = [[PulselineRingBuffer alloc] initWithCapacity:60];
        _ramHistory = [[PulselineRingBuffer alloc] initWithCapacity:60];
        _gpuHistory = [[PulselineRingBuffer alloc] initWithCapacity:60];
        _netDownHistory = [[PulselineRingBuffer alloc] initWithCapacity:60];
        _netUpHistory = [[PulselineRingBuffer alloc] initWithCapacity:60];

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
    } else if (!fullScanEnabled) {
        dispatch_async(_workQueue, ^{
            [self->_processMetrics resetBaseline];
        });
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
    BOOL needNet = full || [PulselinePrefs showNetworkInMenu];
    BOOL needDisk = full || [PulselinePrefs showDiskInMenu];
    BOOL needGPU = full || [PulselinePrefs showGPUInMenu];
    BOOL needBatt = full || [PulselinePrefs showBatteryInMenu];

    __weak typeof(self) weakSelf = self;
    dispatch_async(_workQueue, ^{
        [weakSelf sampleOnWorkQueueCPU:needCPU ram:needRAM net:needNet disk:needDisk gpu:needGPU batt:needBatt proc:full];
    });
}

- (void)sampleOnWorkQueueCPU:(BOOL)needCPU ram:(BOOL)needRAM net:(BOOL)needNet disk:(BOOL)needDisk gpu:(BOOL)needGPU batt:(BOOL)needBatt proc:(BOOL)needProc {
    if (_isSampling) return;
    _isSampling = YES;

    CPUReading *cpu = needCPU ? [_cpuMetrics sample] : nil;
    MemoryReading *mem = needRAM ? [_memoryMetrics sample] : nil;
    NetworkReading *net = needNet ? [_networkMetrics sample] : nil;
    DiskReading *disk = needDisk ? [_diskMetrics sample] : nil;
    GPUReading *gpu = needGPU ? [_gpuMetrics sample] : nil;
    BatteryReading *batt = needBatt ? [_batteryMetrics sample] : nil;
    ProcessReading *proc = needProc ? [_processMetrics sample] : nil;

    if (cpu) [_cpuHistory appendValue:cpu.totalPercent];
    if (mem) [_ramHistory appendValue:mem.usedPercent];
    if (gpu && gpu.available) [_gpuHistory appendValue:gpu.utilizationPercent];
    if (net) {
        [_netDownHistory appendValue:net.downBytesPerSec];
        [_netUpHistory appendValue:net.upBytesPerSec];
    }

    MetricsSnapshot *snap = [[MetricsSnapshot alloc] init];
    snap.cpu = cpu;
    snap.memory = mem;
    snap.network = net;
    snap.disk = disk;
    snap.gpu = gpu;
    snap.battery = batt;
    snap.processes = proc;
    snap.cpuHistory = _cpuHistory.values;
    snap.ramHistory = _ramHistory.values;
    snap.gpuHistory = _gpuHistory.values;
    snap.netDownHistory = _netDownHistory.values;
    snap.netUpHistory = _netUpHistory.values;

    _isSampling = NO;

    dispatch_async(dispatch_get_main_queue(), ^{
        self->_latestSnapshot = snap;
        [[NSNotificationCenter defaultCenter] postNotificationName:PulselineMetricsDidUpdateNotification
                                                            object:self];
    });
}

@end
