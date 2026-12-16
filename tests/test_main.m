#import <Foundation/Foundation.h>
#import "CPUMetrics.h"
#import "MemoryMetrics.h"
#import "NetworkMetrics.h"
#import "DiskMetrics.h"
#import "GPUMetrics.h"
#import "BatteryMetrics.h"
#import "ProcessMetrics.h"
#import "RingBuffer.h"
#import "Prefs.h"
#include <math.h>
#include <string.h>

static int sFailures = 0;

#define CHECK(cond, msg, ...) do { \
    if (!(cond)) { \
        fprintf(stderr, "FAIL: " msg "\n", ##__VA_ARGS__); \
        sFailures++; \
    } \
} while (0)

#define CHECK_NEAR(actual, expected, eps, msg) \
    CHECK(fabs((actual) - (expected)) <= (eps), "%s: expected %.4f, got %.4f", (msg), (double)(expected), (double)(actual))

static void testCPU(void) {
    // Normal delta: 20 user + 5 nice + 15 sys + 60 idle = 100 ticks -> 40% total (25% user, 15% sys, 60% idle)
    PulselineCPUUsage u = PulselineComputeCPUUsage(20, 15, 5, 60);
    CHECK_NEAR(u.userPercent, 25.0, 0.01, "CPU user%");
    CHECK_NEAR(u.systemPercent, 15.0, 0.01, "CPU sys%");
    CHECK_NEAR(u.idlePercent, 60.0, 0.01, "CPU idle%");
    CHECK_NEAR(u.totalPercent, 40.0, 0.01, "CPU total%");

    // Zero delta (hung / identical read): must not divide by zero
    PulselineCPUUsage z = PulselineComputeCPUUsage(0, 0, 0, 0);
    CHECK(isfinite(z.totalPercent) && z.totalPercent == 0.0 && z.idlePercent == 100.0, "CPU zero delta safe");
}

static void testMemory(void) {
    // 16 GB total, 16384 page size
    uint64_t total = 16ULL * 1024 * 1024 * 1024;
    uint64_t ps = 16384ULL;
    // internal=200000, purgeable=10000 -> app=190000 pages
    // wired=50000, compressor=40000, external=80000
    PulselineMemoryBreakdown bd = PulselineComputeMemoryStats(total, ps, 200000, 10000, 50000, 40000, 80000);
    CHECK(bd.appBytes == 190000ULL * ps, "appBytes");
    CHECK(bd.wiredBytes == 50000ULL * ps, "wiredBytes");
    CHECK(bd.compressedBytes == 40000ULL * ps, "compressedBytes");
    CHECK(bd.cachedBytes == 90000ULL * ps, "cachedBytes");
    CHECK(bd.usedBytes == 280000ULL * ps, "usedBytes");

    CHECK(PulselineParseMemoryPressureLevel(1) == PulselineMemoryPressureNormal, "pressure 1 = Normal");
    CHECK(PulselineParseMemoryPressureLevel(2) == PulselineMemoryPressureWarning, "pressure 2 = Warning");
    CHECK(PulselineParseMemoryPressureLevel(4) == PulselineMemoryPressureCritical, "pressure 4 = Critical");
}

static void testRingBuffer(void) {
    PulselineRingBuffer *rb = [[PulselineRingBuffer alloc] initWithCapacity:60];
    for (int i = 1; i <= 75; i++) {
        [rb appendValue:(double)i];
    }
    NSArray<NSNumber *> *vals = rb.values;
    CHECK(vals.count == 60, "ring buffer caps at 60 items");
    CHECK_NEAR(vals.firstObject.doubleValue, 16.0, 0.001, "ring buffer drops oldest (first is 16)");
    CHECK_NEAR(vals.lastObject.doubleValue, 75.0, 0.001, "ring buffer keeps newest (last is 75)");
}

static void testNetwork(void) {
    // Normal delta: 2 MB down, 500 KB up over 2s
    PulselineNetworkDelta d = PulselineComputeNetworkDelta(1000, 500, 1000 + 2097152, 500 + 512000, 2.0);
    CHECK(d.deltaDownBytes == 2097152, "net deltaDown");
    CHECK(d.deltaUpBytes == 512000, "net deltaUp");
    CHECK_NEAR(d.downBytesPerSec, 1048576.0, 1.0, "net down/s = 1 MB/s");
    CHECK_NEAR(d.upBytesPerSec, 256000.0, 1.0, "net up/s = 250 KB/s");

    // Counter reset / wraparound guard: cur < prev -> 0
    PulselineNetworkDelta r = PulselineComputeNetworkDelta(50000, 50000, 100, 200, 2.0);
    CHECK(r.deltaDownBytes == 0 && r.deltaUpBytes == 0 && r.downBytesPerSec == 0.0 && r.upBytesPerSec == 0.0,
          "net counter reset guard");

    // Interface filtering
    CHECK(!PulselineShouldIncludeNetworkInterface("lo0"), "exclude lo0");
    CHECK(!PulselineShouldIncludeNetworkInterface("utun3"), "exclude utun3");
    CHECK(!PulselineShouldIncludeNetworkInterface("awdl0"), "exclude awdl0");
    CHECK(!PulselineShouldIncludeNetworkInterface("llw0"), "exclude llw0");
    CHECK(!PulselineShouldIncludeNetworkInterface("bridge0"), "exclude bridge0");
    CHECK(PulselineShouldIncludeNetworkInterface("en0"), "include en0");

    // Rate formatting in Bytes/s and bits/s
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    BOOL prevBits = [ud boolForKey:PulselineNetworkUseBitsKey];
    [ud setBool:NO forKey:PulselineNetworkUseBitsKey];
    NSString *sep = [NSLocale currentLocale].decimalSeparator ?: @".";
    NSString *expKB = [NSString stringWithFormat:@"2%@0 KB/s", sep];
    NSString *expMB = [NSString stringWithFormat:@"2%@5 MB/s", sep];
    NSString *expGB = [NSString stringWithFormat:@"1%@5 GB/s", sep];
    NSString *expMb = [NSString stringWithFormat:@"1%@0 Mb/s", sep];
    CHECK([[PulselinePrefs formatRateBytesPerSec:500] isEqualToString:@"500 B/s"], "fmt B/s");
    CHECK([[PulselinePrefs formatRateBytesPerSec:2000] isEqualToString:expKB], "fmt KB/s");
    CHECK([[PulselinePrefs formatRateBytesPerSec:2500000] isEqualToString:expMB], "fmt MB/s");
    CHECK([[PulselinePrefs formatRateBytesPerSec:1500000000] isEqualToString:expGB], "fmt GB/s");

    [ud setBool:YES forKey:PulselineNetworkUseBitsKey];
    CHECK([[PulselinePrefs formatRateBytesPerSec:125000] isEqualToString:expMb], "fmt Mb/s");
    [ud setBool:prevBits forKey:PulselineNetworkUseBitsKey];
}

static void testDiskAndGPU(void) {
    PulselineDiskThroughput tp = PulselineComputeDiskThroughput(10000, 20000, 10000 + 4096000, 20000 + 1024000, 2.0);
    CHECK(tp.deltaReadBytes == 4096000 && tp.deltaWriteBytes == 1024000, "disk delta");
    CHECK_NEAR(tp.readBytesPerSec, 2048000.0, 1.0, "disk read/s");
    CHECK_NEAR(tp.writeBytesPerSec, 512000.0, 1.0, "disk write/s");

    PulselineDiskThroughput resetTp = PulselineComputeDiskThroughput(50000, 50000, 100, 100, 2.0);
    CHECK(resetTp.deltaReadBytes == 0 && resetTp.deltaWriteBytes == 0, "disk reset guard");

    double util = 0;
    uint64_t mem = 0;
    NSDictionary *gpuDict = @{@"Device Utilization %": @37, @"In use system memory": @1073741824ULL};
    CHECK(PulselineParseGPUPerformanceStats(gpuDict, &util, &mem), "GPU parse ok");
    CHECK_NEAR(util, 37.0, 0.01, "GPU util 37%");
    CHECK(mem == 1073741824ULL, "GPU mem 1 GB");
    CHECK(!PulselineParseGPUPerformanceStats(@{}, &util, &mem), "GPU empty dict returns NO");
}

static void testBattery(void) {
    // Desktop Mac (no battery)
    BatteryReading *none = PulselineParseBatteryDictionaries(nil, nil, nil);
    CHECK(!none.hasBattery, "no battery -> hasBattery NO");

    // MacBook Air sample (on battery, discharging -11.4W, 82%, 94% health, 47 cycles)
    NSDictionary *mbaPS = @{
        @"Type": @"InternalBattery",
        @"Is Present": @YES,
        @"Current Capacity": @82,
        @"Max Capacity": @100,
        @"Power Source State": @"Battery Power",
        @"Is Charging": @NO,
        @"Time to Empty": @420
    };
    NSDictionary *mbaSmart = @{
        @"CycleCount": @47,
        @"DesignCapacity": @4382,
        @"AppleRawMaxCapacity": @4119,
        @"Voltage": @11400,
        @"Amperage": @(-1000)
    };
    BatteryReading *mba = PulselineParseBatteryDictionaries(mbaPS, mbaSmart, nil);
    CHECK(mba.hasBattery, "MBA hasBattery");
    CHECK_NEAR(mba.chargePercent, 82.0, 0.01, "MBA 82%");
    CHECK(!mba.isCharging && !mba.isPluggedIn, "MBA discharging");
    CHECK(mba.timeRemainingMinutes == 420, "MBA 420m");
    CHECK(mba.cycleCount == 47, "MBA 47 cycles");
    CHECK_NEAR(mba.healthPercent, 94.0, 0.1, "MBA 94% health");
    CHECK_NEAR(mba.powerWatts, -11.4, 0.05, "MBA -11.4W");
    CHECK(mba.adapterWatts == -1, "MBA no adapter");

    // MacBook Pro sample (charging with 96W adapter, +45.0W, NominalChargeCapacity fallback)
    NSDictionary *mbpPS = @{
        @"Type": @"InternalBattery",
        @"Is Present": @YES,
        @"Current Capacity": @65,
        @"Max Capacity": @100,
        @"Power Source State": @"AC Power",
        @"Is Charging": @YES,
        @"Time to Full Charge": @35
    };
    NSDictionary *mbpSmart = @{
        @"CycleCount": @120,
        @"DesignCapacity": @8693,
        @"NominalChargeCapacity": @7998,
        @"Voltage": @12500,
        @"Amperage": @3600
    };
    NSDictionary *mbpAdapter = @{ @"Watts": @96 };
    BatteryReading *mbp = PulselineParseBatteryDictionaries(mbpPS, mbpSmart, mbpAdapter);
    CHECK(mbp.hasBattery && mbp.isCharging && mbp.isPluggedIn, "MBP charging");
    CHECK_NEAR(mbp.chargePercent, 65.0, 0.01, "MBP 65%");
    CHECK(mbp.timeRemainingMinutes == 35, "MBP 35m");
    CHECK(mbp.cycleCount == 120, "MBP 120 cycles");
    CHECK_NEAR(mbp.healthPercent, 92.0, 0.1, "MBP 92% health");
    CHECK_NEAR(mbp.powerWatts, 45.0, 0.05, "MBP +45.0W");
    CHECK(mbp.adapterWatts == 96, "MBP 96W adapter");

    // Missing keys must not crash and must return sentinel values
    BatteryReading *partial = PulselineParseBatteryDictionaries(mbaPS, @{}, nil);
    CHECK(partial.hasBattery && partial.cycleCount == -1 && partial.healthPercent < 0 && isnan(partial.powerWatts),
          "Missing smartBattery keys handled safely");
}

static void testProcesses(void) {
    // 1. mach_timebase_info conversion with numer != denom (Apple Silicon 125/3)
    double ns = PulselineMachTicksToNanoseconds(24000, 125, 3);
    CHECK_NEAR(ns, 1000000.0, 0.1, "mach ticks to ns (125/3)");

    // 2. Helper grouping into parent .app bundle
    NSString *helperPath = @"/Applications/Google Chrome.app/Contents/Frameworks/Google Chrome Framework.framework/Helpers/Google Chrome Helper.app/Contents/MacOS/Google Chrome Helper";
    NSString *parent = PulselineParentAppBundlePath(helperPath);
    CHECK([parent isEqualToString:@"/Applications/Google Chrome.app"], "Helper collapses to parent .app");
    CHECK(PulselineParentAppBundlePath(@"/usr/bin/yes") == nil, "CLI tool has no .app parent");

    // 3. Top-5 sorting and aggregation
    NSMutableArray<AppProcessSummary *> *items = [NSMutableArray array];
    for (int i = 1; i <= 7; i++) {
        AppProcessSummary *a = [[AppProcessSummary alloc] init];
        a.groupKey = [NSString stringWithFormat:@"app%d", i];
        a.displayName = [NSString stringWithFormat:@"App%d", i];
        a.cpuPercent = (double)(i * 10);
        a.memoryBytes = (uint64_t)(8 - i) * 1000000ULL;
        [items addObject:a];
    }
    // Add a helper for App7 to verify aggregation
    AppProcessSummary *helper7 = [[AppProcessSummary alloc] init];
    helper7.groupKey = @"app7";
    helper7.displayName = @"App7";
    helper7.cpuPercent = 5.0;
    helper7.memoryBytes = 500000ULL;
    [items addObject:helper7];

    NSArray<AppProcessSummary *> *topCPU = nil;
    NSArray<AppProcessSummary *> *topRAM = nil;
    PulselineAggregateAndSortTopApps(items, 5, &topCPU, &topRAM, nil);
    CHECK(topCPU.count == 5, "topCPU capped at 5");
    CHECK(topRAM.count == 5, "topRAM capped at 5");
    CHECK([topCPU[0].groupKey isEqualToString:@"app7"], "topCPU[0] is app7");
    CHECK_NEAR(topCPU[0].cpuPercent, 75.0, 0.01, "app7 CPU aggregated to 75%");
    CHECK([topRAM[0].groupKey isEqualToString:@"app1"], "topRAM[0] is app1");

    // 4. Protected process blocklist
    uid_t me = 501;
    pid_t selfPid = 9999;
    CHECK(PulselineIsQuitProtected(@"com.apple.finder", @"Finder", NSApplicationActivationPolicyRegular, me, me, 200, selfPid), "Finder protected");
    CHECK(PulselineIsQuitProtected(@"com.apple.dock", @"Dock", NSApplicationActivationPolicyRegular, me, me, 201, selfPid), "Dock protected");
    CHECK(PulselineIsQuitProtected(@"com.apple.WindowServer", @"WindowServer", NSApplicationActivationPolicyProhibited, 88, me, 150, selfPid), "WindowServer protected");
    CHECK(PulselineIsQuitProtected(@"com.apple.loginwindow", @"loginwindow", NSApplicationActivationPolicyProhibited, me, me, 160, selfPid), "loginwindow protected");
    CHECK(PulselineIsQuitProtected(@"io.github.tikacrazy.pulseline", @"Pulseline", NSApplicationActivationPolicyAccessory, me, me, selfPid, selfPid), "Self protected");
    CHECK(PulselineIsQuitProtected(@"com.example.daemon", @"daemon", NSApplicationActivationPolicyProhibited, me, me, 300, selfPid), "Non-Regular/Accessory protected");
    CHECK(PulselineIsQuitProtected(@"com.example.rootapp", @"RootApp", NSApplicationActivationPolicyRegular, 0, me, 301, selfPid), "Root UID protected");
    CHECK(!PulselineIsQuitProtected(@"com.apple.TextEdit", @"TextEdit", NSApplicationActivationPolicyRegular, me, me, 302, selfPid), "TextEdit allowed");
}

static void testHardware(void) {
    CPUMetrics *cm = [[CPUMetrics alloc] init];
    [cm sample];
    usleep(200000);
    CPUReading *cpu = [cm sample];
    CHECK(cpu != nil && cpu.totalPercent >= 0.0 && cpu.totalPercent <= 100.0, "Hardware CPU reading valid");

    MemoryMetrics *mm = [[MemoryMetrics alloc] init];
    MemoryReading *mem = [mm sample];
    CHECK(mem != nil && mem.totalBytes > 0 && mem.usedBytes > 0, "Hardware Memory reading valid");

    NetworkMetrics *nm = [[NetworkMetrics alloc] init];
    [nm sample];
    usleep(200000);
    NetworkReading *net = [nm sample];
    CHECK(net != nil && net.downBytesPerSec >= 0.0 && net.upBytesPerSec >= 0.0, "Hardware Network reading valid");

    DiskMetrics *dm = [[DiskMetrics alloc] init];
    DiskReading *disk = [dm sample];
    CHECK(disk != nil && disk.rootTotalBytes > 0 && disk.volumes.count > 0, "Hardware Disk reading valid");

    ProcessMetrics *pm = [[ProcessMetrics alloc] init];
    [pm sample];
    usleep(200000);
    ProcessReading *proc = [pm sample];
    CHECK(proc != nil && proc.topCPUApps.count > 0 && proc.topRAMApps.count > 0, "Hardware Process reading valid");
}

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        BOOL unitOnly = (argc > 1 && strcmp(argv[1], "--unit-only") == 0);
        testCPU();
        testMemory();
        testRingBuffer();
        testNetwork();
        testDiskAndGPU();
        testBattery();
        testProcesses();
        if (!unitOnly) {
            testHardware();
        }

        if (sFailures == 0) {
            printf("✅ All Pulseline tests passed.\n");
            return 0;
        }
        fprintf(stderr, "❌ %d test(s) failed.\n", sFailures);
        return 1;
    }
}
