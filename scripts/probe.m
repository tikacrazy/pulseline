#import <Foundation/Foundation.h>
#import "CPUMetrics.h"
#import "MemoryMetrics.h"
#import "NetworkMetrics.h"
#include <unistd.h>

static NSString *FmtGB(uint64_t bytes) {
    return [NSString stringWithFormat:@"%.2f GB", (double)bytes / (1024.0 * 1024.0 * 1024.0)];
}

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        CPUMetrics *cpuMetrics = [[CPUMetrics alloc] init];
        MemoryMetrics *memMetrics = [[MemoryMetrics alloc] init];
        NetworkMetrics *netMetrics = [[NetworkMetrics alloc] init];

        // First sample establishes baseline for delta metrics
        [cpuMetrics sample];
        [netMetrics sample];
        sleep(2);

        CPUReading *cpu = [cpuMetrics sample];
        MemoryReading *mem = [memMetrics sample];
        NetworkReading *net = [netMetrics sample];

        printf("=== CPU ===\n");
        if (cpu) {
            printf("  Total:  %.1f%% (user %.1f%%, sys %.1f%%, idle %.1f%%)\n",
                   cpu.totalPercent, cpu.userPercent, cpu.systemPercent, cpu.idlePercent);
            if (cpu.hasPEBreakdown) {
                printf("  Cores:  P(%ld)=%.1f%%, E(%ld)=%.1f%%\n",
                       (long)cpu.pCoreCount, cpu.pCorePercent,
                       (long)cpu.eCoreCount, cpu.eCorePercent);
            }
            printf("  Load:   %.2f / %.2f / %.2f  (uptime %.0f s)\n",
                   cpu.load1m, cpu.load5m, cpu.load15m, cpu.uptimeSeconds);
        } else {
            printf("  N/A\n");
        }

        printf("\n=== MEMORY ===\n");
        if (mem) {
            const char *pStr = (mem.pressureLevel == PulselineMemoryPressureCritical) ? "Critical" :
                               (mem.pressureLevel == PulselineMemoryPressureWarning) ? "Warning" : "Normal";
            printf("  Used:       %s / %s (%.1f%%)  Pressure=%s\n",
                   FmtGB(mem.usedBytes).UTF8String,
                   FmtGB(mem.totalBytes).UTF8String,
                   mem.usedPercent,
                   pStr);
            printf("  Breakdown:  App=%s, Wired=%s, Compressed=%s, Cached=%s\n",
                   FmtGB(mem.appBytes).UTF8String,
                   FmtGB(mem.wiredBytes).UTF8String,
                   FmtGB(mem.compressedBytes).UTF8String,
                   FmtGB(mem.cachedBytes).UTF8String);
            printf("  Swap:       %s / %s\n",
                   FmtGB(mem.swapUsedBytes).UTF8String,
                   FmtGB(mem.swapTotalBytes).UTF8String);
        } else {
            printf("  N/A\n");
        }

        printf("\n=== NETWORK ===\n");
        if (net) {
            printf("  Speed:      ↓ %.1f KB/s  ↑ %.1f KB/s\n",
                   net.downBytesPerSec / 1024.0, net.upBytesPerSec / 1024.0);
            printf("  Interface:  %s (%s)  IP=%s\n",
                   net.interfaceDisplayName ? net.interfaceDisplayName.UTF8String : "N/A",
                   net.primaryInterface ? net.primaryInterface.UTF8String : "N/A",
                   net.localIPv4 ? net.localIPv4.UTF8String : "N/A");
            printf("  Session:    ↓ %llu B  ↑ %llu B\n",
                   net.sessionDownBytes, net.sessionUpBytes);
        } else {
            printf("  N/A\n");
        }
    }
    return 0;
}
