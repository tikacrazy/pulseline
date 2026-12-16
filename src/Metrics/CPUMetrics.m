#import "CPUMetrics.h"
#import <mach/mach.h>
#import <mach/processor_info.h>
#import <mach/mach_host.h>
#import <sys/sysctl.h>
#include <stdlib.h>

PulselineCPUUsage PulselineComputeCPUUsage(uint64_t userDelta,
                                           uint64_t systemDelta,
                                           uint64_t niceDelta,
                                           uint64_t idleDelta) {
    PulselineCPUUsage out = {0, 0, 0, 100.0};
    uint64_t userAll = userDelta + niceDelta;
    uint64_t total = userAll + systemDelta + idleDelta;
    if (total == 0) {
        return out;
    }
    out.userPercent = ((double)userAll / (double)total) * 100.0;
    out.systemPercent = ((double)systemDelta / (double)total) * 100.0;
    out.idlePercent = ((double)idleDelta / (double)total) * 100.0;
    out.totalPercent = out.userPercent + out.systemPercent;
    if (out.totalPercent > 100.0) out.totalPercent = 100.0;
    return out;
}

@implementation CPUReading
@end

typedef struct {
    uint64_t user;
    uint64_t system;
    uint64_t nice;
    uint64_t idle;
} CoreTicks;

@implementation CPUMetrics {
    CoreTicks *_prevTicks;
    natural_t _prevCoreCount;
    NSInteger _pCoreCount;
    NSInteger _eCoreCount;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        int p = 0, e = 0;
        size_t sz = sizeof(int);
        if (sysctlbyname("hw.perflevel0.logicalcpu", &p, &sz, NULL, 0) == 0 && p > 0) {
            _pCoreCount = p;
        }
        sz = sizeof(int);
        if (sysctlbyname("hw.perflevel1.logicalcpu", &e, &sz, NULL, 0) == 0 && e > 0) {
            _eCoreCount = e;
        }
    }
    return self;
}

- (void)dealloc {
    if (_prevTicks) {
        free(_prevTicks);
        _prevTicks = NULL;
    }
}

- (nullable CPUReading *)sample {
    natural_t numCPUs = 0;
    processor_info_array_t cpuInfo = NULL;
    mach_msg_type_number_t numCpuInfo = 0;

    kern_return_t kr = host_processor_info(mach_host_self(),
                                           PROCESSOR_CPU_LOAD_INFO,
                                           &numCPUs,
                                           &cpuInfo,
                                           &numCpuInfo);
    if (kr != KERN_SUCCESS || !cpuInfo || numCPUs == 0) {
        return nil;
    }

    CoreTicks *cur = calloc(numCPUs, sizeof(CoreTicks));
    if (!cur) {
        vm_deallocate(mach_task_self(), (vm_address_t)cpuInfo, (vm_size_t)(numCpuInfo * sizeof(integer_t)));
        return nil;
    }

    for (natural_t i = 0; i < numCPUs; i++) {
        integer_t *base = &cpuInfo[CPU_STATE_MAX * i];
        cur[i].user   = (uint64_t)(uint32_t)base[CPU_STATE_USER];
        cur[i].system = (uint64_t)(uint32_t)base[CPU_STATE_SYSTEM];
        cur[i].nice   = (uint64_t)(uint32_t)base[CPU_STATE_NICE];
        cur[i].idle   = (uint64_t)(uint32_t)base[CPU_STATE_IDLE];
    }

    vm_deallocate(mach_task_self(), (vm_address_t)cpuInfo, (vm_size_t)(numCpuInfo * sizeof(integer_t)));

    CPUReading *reading = [[CPUReading alloc] init];
    reading.pCoreCount = _pCoreCount;
    reading.eCoreCount = _eCoreCount;

    if (_prevTicks && _prevCoreCount == numCPUs) {
        uint64_t uSum = 0, sSum = 0, nSum = 0, iSum = 0;
        uint64_t eU = 0, eS = 0, eN = 0, eI = 0;
        uint64_t pU = 0, pS = 0, pN = 0, pI = 0;

        // On Apple Silicon, E-cores are listed first (0 .. eCoreCount-1), followed by P-cores.
        BOOL splitPE = (_eCoreCount > 0 && _pCoreCount > 0 && (_eCoreCount + _pCoreCount == (NSInteger)numCPUs));

        for (natural_t i = 0; i < numCPUs; i++) {
            uint64_t du = (cur[i].user   >= _prevTicks[i].user)   ? (cur[i].user   - _prevTicks[i].user)   : 0;
            uint64_t ds = (cur[i].system >= _prevTicks[i].system) ? (cur[i].system - _prevTicks[i].system) : 0;
            uint64_t dn = (cur[i].nice   >= _prevTicks[i].nice)   ? (cur[i].nice   - _prevTicks[i].nice)   : 0;
            uint64_t di = (cur[i].idle   >= _prevTicks[i].idle)   ? (cur[i].idle   - _prevTicks[i].idle)   : 0;

            uSum += du; sSum += ds; nSum += dn; iSum += di;
            if (splitPE) {
                if ((NSInteger)i < _eCoreCount) {
                    eU += du; eS += ds; eN += dn; eI += di;
                } else {
                    pU += du; pS += ds; pN += dn; pI += di;
                }
            }
        }

        PulselineCPUUsage total = PulselineComputeCPUUsage(uSum, sSum, nSum, iSum);
        reading.totalPercent = total.totalPercent;
        reading.userPercent = total.userPercent;
        reading.systemPercent = total.systemPercent;
        reading.idlePercent = total.idlePercent;

        if (splitPE) {
            reading.hasPEBreakdown = YES;
            reading.eCorePercent = PulselineComputeCPUUsage(eU, eS, eN, eI).totalPercent;
            reading.pCorePercent = PulselineComputeCPUUsage(pU, pS, pN, pI).totalPercent;
        }
    } else {
        reading.idlePercent = 100.0;
    }

    if (_prevTicks) free(_prevTicks);
    _prevTicks = cur;
    _prevCoreCount = numCPUs;

    double loads[3] = {0, 0, 0};
    if (getloadavg(loads, 3) == 3) {
        reading.load1m = loads[0];
        reading.load5m = loads[1];
        reading.load15m = loads[2];
    }

    struct timeval boottime;
    size_t btSize = sizeof(boottime);
    int mib[2] = {CTL_KERN, KERN_BOOTTIME};
    if (sysctl(mib, 2, &boottime, &btSize, NULL, 0) == 0 && boottime.tv_sec > 0) {
        time_t now = time(NULL);
        if (now >= boottime.tv_sec) {
            reading.uptimeSeconds = (NSTimeInterval)(now - boottime.tv_sec);
        }
    }

    return reading;
}

@end
