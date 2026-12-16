#import "ProcessMetrics.h"
#import <libproc.h>
#import <sys/proc_info.h>
#import <mach/mach_time.h>
#include <unistd.h>
#include <stdlib.h>

double PulselineMachTicksToNanoseconds(uint64_t ticks, uint32_t numer, uint32_t denom) {
    if (denom == 0) return (double)ticks;
    return ((double)ticks * (double)numer) / (double)denom;
}

NSString *PulselineParentAppBundlePath(NSString *execPath) {
    if (!execPath || execPath.length == 0) return nil;
    // Find the first ".app/" or trailing ".app" component so nested Helpers inside
    // Foo.app/Contents/Frameworks/.../Helper.app collapse into Foo.app.
    NSRange appRange = [execPath rangeOfString:@".app/"];
    if (appRange.location != NSNotFound) {
        return [execPath substringToIndex:appRange.location + 4];
    }
    if ([execPath hasSuffix:@".app"]) {
        return execPath;
    }
    return nil;
}

BOOL PulselineIsQuitProtected(NSString *bundleId,
                              NSString *processName,
                              NSInteger activationPolicy,
                              uid_t procUid,
                              uid_t currentUid,
                              pid_t pid,
                              pid_t selfPid) {
    if (pid <= 1 || pid == selfPid) return YES;
    if (procUid != currentUid) return YES;
    if (activationPolicy != NSApplicationActivationPolicyRegular &&
        activationPolicy != NSApplicationActivationPolicyAccessory) {
        return YES;
    }
    static NSSet<NSString *> *sProtectedBundles = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        sProtectedBundles = [NSSet setWithArray:@[
            @"com.apple.finder",
            @"com.apple.dock",
            @"com.apple.WindowServer",
            @"com.apple.loginwindow",
            @"com.apple.SystemUIServer",
            @"io.github.tikacrazy.pulseline"
        ]];
    });
    if (bundleId && [sProtectedBundles containsObject:bundleId]) return YES;
    if (processName) {
        NSString *lower = processName.lowercaseString;
        if ([lower isEqualToString:@"finder"] ||
            [lower isEqualToString:@"dock"] ||
            [lower isEqualToString:@"windowserver"] ||
            [lower isEqualToString:@"loginwindow"] ||
            [lower isEqualToString:@"pulseline"]) {
            return YES;
        }
    }
    return NO;
}

static NSImage *PulselineSmallIconForApp(NSRunningApplication * _Nullable app, NSString * _Nullable key) {
    if (!app) return nil;
    static NSCache<NSString *, NSImage *> *sIconCache = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        sIconCache = [[NSCache alloc] init];
        sIconCache.countLimit = 48;
    });
    NSString *cacheKey = key ?: app.bundleIdentifier ?: @(app.processIdentifier).stringValue;
    NSImage *cached = [sIconCache objectForKey:cacheKey];
    if (cached) return cached;

    NSImage *raw = app.icon;
    if (!raw) return nil;
    NSImage *small = [NSImage imageWithSize:NSMakeSize(16, 16) flipped:NO drawingHandler:^BOOL(NSRect dstRect) {
        [raw drawInRect:dstRect fromRect:NSZeroRect operation:NSCompositingOperationCopy fraction:1.0];
        return YES;
    }];
    if (small) {
        [sIconCache setObject:small forKey:cacheKey];
    }
    return small;
}

void PulselineAggregateAndSortTopApps(NSArray<AppProcessSummary *> *items,
                                      NSUInteger limit,
                                      NSArray<AppProcessSummary *> **outTopCPU,
                                      NSArray<AppProcessSummary *> **outTopRAM,
                                      NSArray<AppProcessSummary *> **outTopEnergy) {
    NSMutableDictionary<NSString *, AppProcessSummary *> *grouped = [NSMutableDictionary dictionary];
    for (AppProcessSummary *item in items) {
        if (!item.groupKey) continue;
        AppProcessSummary *acc = grouped[item.groupKey];
        if (!acc) {
            acc = [[AppProcessSummary alloc] init];
            acc.groupKey = item.groupKey;
            acc.displayName = item.displayName;
            acc.bundleId = item.bundleId;
            acc.bundlePath = item.bundlePath;
            acc.icon = item.icon;
            acc.canQuit = item.canQuit;
            acc.primaryPid = item.primaryPid;
            acc.energyIsEstimated = item.energyIsEstimated;
            grouped[item.groupKey] = acc;
        }
        acc.cpuPercent += item.cpuPercent;
        acc.memoryBytes += item.memoryBytes;
        acc.energyImpact += item.energyImpact;
        if (item.energyIsEstimated) acc.energyIsEstimated = YES;
        if (item.canQuit && !acc.canQuit) {
            acc.canQuit = YES;
            acc.primaryPid = item.primaryPid;
            acc.bundleId = item.bundleId ?: acc.bundleId;
            acc.icon = item.icon ?: acc.icon;
        }
    }

    NSArray<AppProcessSummary *> *all = grouped.allValues;

    NSArray<AppProcessSummary *> *byCPU = [all sortedArrayUsingComparator:^NSComparisonResult(AppProcessSummary *a, AppProcessSummary *b) {
        if (a.cpuPercent > b.cpuPercent) return NSOrderedAscending;
        if (a.cpuPercent < b.cpuPercent) return NSOrderedDescending;
        return [a.displayName localizedCaseInsensitiveCompare:b.displayName];
    }];
    *outTopCPU = (byCPU.count > limit) ? [byCPU subarrayWithRange:NSMakeRange(0, limit)] : byCPU;

    NSArray<AppProcessSummary *> *byRAM = [all sortedArrayUsingComparator:^NSComparisonResult(AppProcessSummary *a, AppProcessSummary *b) {
        if (a.memoryBytes > b.memoryBytes) return NSOrderedAscending;
        if (a.memoryBytes < b.memoryBytes) return NSOrderedDescending;
        return [a.displayName localizedCaseInsensitiveCompare:b.displayName];
    }];
    *outTopRAM = (byRAM.count > limit) ? [byRAM subarrayWithRange:NSMakeRange(0, limit)] : byRAM;

    if (outTopEnergy) {
        NSArray<AppProcessSummary *> *byEnergy = [all sortedArrayUsingComparator:^NSComparisonResult(AppProcessSummary *a, AppProcessSummary *b) {
            if (a.energyImpact > b.energyImpact) return NSOrderedAscending;
            if (a.energyImpact < b.energyImpact) return NSOrderedDescending;
            return [a.displayName localizedCaseInsensitiveCompare:b.displayName];
        }];
        *outTopEnergy = (byEnergy.count > limit) ? [byEnergy subarrayWithRange:NSMakeRange(0, limit)] : byEnergy;
    }
}

@implementation AppProcessSummary
@end

@implementation ProcessReading
@end

@implementation ProcessMetrics {
    NSMutableDictionary<NSNumber *, NSNumber *> *_prevCPUTicks;
    NSMutableDictionary<NSNumber *, NSNumber *> *_prevEnergy;
    uint64_t _prevTimeNs;
    mach_timebase_info_data_t _timebase;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _prevCPUTicks = [NSMutableDictionary dictionary];
        _prevEnergy = [NSMutableDictionary dictionary];
        mach_timebase_info(&_timebase);
    }
    return self;
}

- (void)resetBaseline {
    [_prevCPUTicks removeAllObjects];
    [_prevEnergy removeAllObjects];
    _prevTimeNs = 0;
}

- (ProcessReading *)sample {
    uint64_t nowNs = mach_absolute_time();
    double nowWallNs = PulselineMachTicksToNanoseconds(nowNs, _timebase.numer, _timebase.denom);
    double prevWallNs = PulselineMachTicksToNanoseconds(_prevTimeNs, _timebase.numer, _timebase.denom);
    double elapsedNs = (_prevTimeNs > 0 && nowWallNs > prevWallNs) ? (nowWallNs - prevWallNs) : 0.0;

    uid_t myUid = getuid();
    pid_t myPid = getpid();

    // Build lookup of running GUI/accessory apps by bundleURL path
    NSMutableDictionary<NSString *, NSRunningApplication *> *runningByPath = [NSMutableDictionary dictionary];
    NSMutableDictionary<NSNumber *, NSRunningApplication *> *runningByPid = [NSMutableDictionary dictionary];
    for (NSRunningApplication *app in [NSWorkspace sharedWorkspace].runningApplications) {
        runningByPid[@(app.processIdentifier)] = app;
        if (app.bundleURL.path) {
            runningByPath[app.bundleURL.path] = app;
        }
    }

    int countGuess = proc_listallpids(NULL, 0);
    if (countGuess <= 0) countGuess = 512;
    int bufCount = countGuess + 128;
    pid_t *pids = (pid_t *)calloc((size_t)bufCount, sizeof(pid_t));
    if (!pids) return [[ProcessReading alloc] init];

    int bytesReturned = proc_listallpids(pids, bufCount * (int)sizeof(pid_t));
    int pidCount = bytesReturned > 0 ? bytesReturned / (int)sizeof(pid_t) : 0;

    NSMutableDictionary<NSNumber *, NSNumber *> *nextCPU = [NSMutableDictionary dictionaryWithCapacity:(NSUInteger)pidCount];
    NSMutableDictionary<NSNumber *, NSNumber *> *nextEnergy = [NSMutableDictionary dictionaryWithCapacity:(NSUInteger)pidCount];
    NSMutableArray<AppProcessSummary *> *samples = [NSMutableArray array];

    for (int i = 0; i < pidCount; i++) {
        pid_t pid = pids[i];
        if (pid <= 0) continue;

        struct proc_bsdinfo bsd;
        if (proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &bsd, sizeof(bsd)) <= 0) {
            continue; // skip EPERM / exited
        }

        struct rusage_info_v4 ru;
        if (proc_pid_rusage(pid, RUSAGE_INFO_V4, (rusage_info_t *)&ru) != 0) {
            continue;
        }

        uint64_t cpuTicks = ru.ri_user_time + ru.ri_system_time;
        NSNumber *pidKey = @(pid);
        nextCPU[pidKey] = @(cpuTicks);
        nextEnergy[pidKey] = @(ru.ri_billed_energy);

        double cpuPct = 0.0;
        if (elapsedNs > 1e6) {
            NSNumber *prevObj = _prevCPUTicks[pidKey];
            if (prevObj && cpuTicks >= prevObj.unsignedLongLongValue) {
                uint64_t deltaTicks = cpuTicks - prevObj.unsignedLongLongValue;
                double cpuNs = PulselineMachTicksToNanoseconds(deltaTicks, _timebase.numer, _timebase.denom);
                cpuPct = (cpuNs / elapsedNs) * 100.0;
            }
        }

        double energyDelta = 0.0;
        BOOL energyEst = NO;
        NSNumber *prevE = _prevEnergy[pidKey];
        if (prevE && ru.ri_billed_energy > prevE.unsignedLongLongValue) {
            energyDelta = (double)(ru.ri_billed_energy - prevE.unsignedLongLongValue);
        } else {
            energyDelta = cpuPct;
            energyEst = YES;
        }

        char pathBuf[PROC_PIDPATHINFO_MAXSIZE];
        NSString *execPath = nil;
        if (proc_pidpath(pid, pathBuf, sizeof(pathBuf)) > 0) {
            execPath = [NSString stringWithUTF8String:pathBuf];
        }
        NSString *appBundlePath = PulselineParentAppBundlePath(execPath);
        NSRunningApplication *runApp = runningByPid[pidKey] ?: (appBundlePath ? runningByPath[appBundlePath] : nil);

        NSString *procName = [NSString stringWithUTF8String:bsd.pbi_name];
        if (procName.length == 0 && execPath) procName = execPath.lastPathComponent;
        if (procName.length == 0) procName = [NSString stringWithFormat:@"pid %d", pid];

        NSString *groupKey = appBundlePath ?: (runApp.bundleIdentifier ?: [NSString stringWithFormat:@"proc:%@", procName]);
        NSString *dispName = runApp.localizedName ?: (appBundlePath ? [[appBundlePath lastPathComponent] stringByDeletingPathExtension] : procName);

        NSInteger policy = runApp ? (NSInteger)runApp.activationPolicy : -1;
        BOOL protectedProc = PulselineIsQuitProtected(runApp.bundleIdentifier,
                                                      dispName,
                                                      policy,
                                                      bsd.pbi_uid,
                                                      myUid,
                                                      runApp ? runApp.processIdentifier : pid,
                                                      myPid);

        AppProcessSummary *sum = [[AppProcessSummary alloc] init];
        sum.groupKey = groupKey;
        sum.displayName = dispName;
        sum.bundleId = runApp.bundleIdentifier;
        sum.bundlePath = appBundlePath;
        sum.icon = PulselineSmallIconForApp(runApp, groupKey);
        sum.cpuPercent = cpuPct;
        sum.memoryBytes = ru.ri_phys_footprint;
        sum.energyImpact = energyDelta;
        sum.energyIsEstimated = energyEst;
        sum.canQuit = (runApp != nil) && !protectedProc;
        sum.primaryPid = runApp ? runApp.processIdentifier : pid;
        [samples addObject:sum];
    }

    free(pids);
    _prevCPUTicks = nextCPU;
    _prevEnergy = nextEnergy;
    _prevTimeNs = nowNs;

    NSArray<AppProcessSummary *> *topCPU = @[];
    NSArray<AppProcessSummary *> *topRAM = @[];
    NSArray<AppProcessSummary *> *topEnergy = @[];
    PulselineAggregateAndSortTopApps(samples, 5, &topCPU, &topRAM, &topEnergy);

    ProcessReading *reading = [[ProcessReading alloc] init];
    reading.topCPUApps = topCPU;
    reading.topRAMApps = topRAM;
    reading.topEnergyApps = topEnergy;
    return reading;
}

@end
