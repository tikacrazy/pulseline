#import <Foundation/Foundation.h>
#import "CPUMetrics.h"
#import "MemoryMetrics.h"
#import "RingBuffer.h"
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

static void testHardware(void) {
    CPUMetrics *cm = [[CPUMetrics alloc] init];
    [cm sample];
    usleep(200000);
    CPUReading *cpu = [cm sample];
    CHECK(cpu != nil && cpu.totalPercent >= 0.0 && cpu.totalPercent <= 100.0, "Hardware CPU reading valid");

    MemoryMetrics *mm = [[MemoryMetrics alloc] init];
    MemoryReading *mem = [mm sample];
    CHECK(mem != nil && mem.totalBytes > 0 && mem.usedBytes > 0, "Hardware Memory reading valid");
}

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        BOOL unitOnly = (argc > 1 && strcmp(argv[1], "--unit-only") == 0);
        testCPU();
        testMemory();
        testRingBuffer();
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
