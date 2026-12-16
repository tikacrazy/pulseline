#import <Foundation/Foundation.h>
#import "CPUMetrics.h"
#import "MemoryMetrics.h"
#import "NetworkMetrics.h"
#import "DiskMetrics.h"
#import "GPUMetrics.h"
#import "BatteryMetrics.h"
#include <unistd.h>

static NSString *FmtGB(uint64_t bytes) {
    return [NSString stringWithFormat:@"%.2f GB", (double)bytes / (1024.0 * 1024.0 * 1024.0)];
}

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        CPUMetrics *cpuMetrics = [[CPUMetrics alloc] init];
        MemoryMetrics *memMetrics = [[MemoryMetrics alloc] init];
        NetworkMetrics *netMetrics = [[NetworkMetrics alloc] init];
        DiskMetrics *diskMetrics = [[DiskMetrics alloc] init];
        GPUMetrics *gpuMetrics = [[GPUMetrics alloc] init];
        BatteryMetrics *batMetrics = [[BatteryMetrics alloc] init];

        // First sample establishes baseline for delta metrics
        [cpuMetrics sample];
        [netMetrics sample];
        [diskMetrics sample];
        sleep(2);

        CPUReading *cpu = [cpuMetrics sample];
        MemoryReading *mem = [memMetrics sample];
        NetworkReading *net = [netMetrics sample];
        DiskReading *disk = [diskMetrics sample];
        GPUReading *gpu = [gpuMetrics sample];
        BatteryReading *bat = [batMetrics sample];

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

        printf("\n=== DISK ===\n");
        if (disk) {
            printf("  Throughput: Read %.1f KB/s  Write %.1f KB/s\n",
                   disk.readBytesPerSec / 1024.0, disk.writeBytesPerSec / 1024.0);
            for (DiskVolumeInfo *v in disk.volumes) {
                printf("  Volume %-16s (%s): %s / %s (%.1f%% used, %s free)\n",
                       v.name.UTF8String, v.mountPoint.UTF8String,
                       FmtGB(v.usedBytes).UTF8String, FmtGB(v.totalBytes).UTF8String,
                       v.usedPercent, FmtGB(v.freeBytes).UTF8String);
            }
        } else {
            printf("  N/A\n");
        }

        printf("\n=== GPU ===\n");
        if (gpu && gpu.available) {
            printf("  Model:      %s\n", gpu.modelName ? gpu.modelName.UTF8String : "Apple GPU");
            printf("  Util:       %.1f%%  (in-use mem %s)\n",
                   gpu.utilizationPercent, FmtGB(gpu.inUseMemoryBytes).UTF8String);
        } else {
            printf("  Unavailable (hidden in UI)\n");
        }

        printf("\n=== BATTERY ===\n");
        if (bat && bat.hasBattery) {
            printf("  Charge:     %.0f%% (%s)\n",
                   bat.chargePercent, bat.isCharging ? "Charging" : (bat.isPluggedIn ? "Plugged in" : "On battery"));
            printf("  Health:     %.1f%%  Cycles=%ld  Power=%+.1f W  Adapter=%ld W\n",
                   bat.healthPercent, (long)bat.cycleCount, bat.powerWatts, (long)bat.adapterWatts);
        } else {
            printf("  No battery (desktop Mac — hidden in UI)\n");
        }
    }
    return 0;
}
