#import "NetworkMetrics.h"
#import <SystemConfiguration/SystemConfiguration.h>
#include <sys/sysctl.h>
#include <sys/socket.h>
#include <net/if.h>
#include <net/if_dl.h>
#include <net/route.h>
#include <time.h>
#include <string.h>
#include <stdlib.h>

PulselineNetworkDelta PulselineComputeNetworkDelta(uint64_t prevIn,
                                                   uint64_t prevOut,
                                                   uint64_t curIn,
                                                   uint64_t curOut,
                                                   double elapsedSeconds) {
    PulselineNetworkDelta d = {0, 0, 0.0, 0.0};
    d.deltaDownBytes = (curIn >= prevIn) ? (curIn - prevIn) : 0;
    d.deltaUpBytes = (curOut >= prevOut) ? (curOut - prevOut) : 0;
    if (elapsedSeconds > 0.001) {
        d.downBytesPerSec = (double)d.deltaDownBytes / elapsedSeconds;
        d.upBytesPerSec = (double)d.deltaUpBytes / elapsedSeconds;
    }
    return d;
}

BOOL PulselineShouldIncludeNetworkInterface(const char *ifName) {
    if (!ifName || ifName[0] == '\0') return NO;
    static const char * const excludedPrefixes[] = {
        "lo", "utun", "awdl", "llw", "bridge", "gif", "stf", "anpi", "XHC", "vnic"
    };
    for (size_t i = 0; i < sizeof(excludedPrefixes) / sizeof(excludedPrefixes[0]); i++) {
        size_t len = strlen(excludedPrefixes[i]);
        if (strncmp(ifName, excludedPrefixes[i], len) == 0) {
            return NO;
        }
    }
    return YES;
}

@implementation NetworkReading
@end

@implementation NetworkMetrics {
    BOOL _hasBaseline;
    uint64_t _prevInBytes;
    uint64_t _prevOutBytes;
    uint64_t _prevTimeNs;
    uint64_t _sessionDownBytes;
    uint64_t _sessionUpBytes;
    SCDynamicStoreRef _scStore;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _scStore = SCDynamicStoreCreate(NULL, CFSTR("io.github.tikacrazy.pulseline"), NULL, NULL);
    }
    return self;
}

- (void)dealloc {
    if (_scStore) {
        CFRelease(_scStore);
        _scStore = NULL;
    }
}

- (BOOL)readTotalBytesIn:(uint64_t *)outIn bytesOut:(uint64_t *)outOut {
    int mib[6] = {CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, 0};
    size_t len = 0;
    if (sysctl(mib, 6, NULL, &len, NULL, 0) < 0 || len == 0) {
        return NO;
    }
    uint8_t *buf = (uint8_t *)malloc(len);
    if (!buf) return NO;

    if (sysctl(mib, 6, buf, &len, NULL, 0) < 0) {
        free(buf);
        return NO;
    }

    uint64_t totalIn = 0;
    uint64_t totalOut = 0;
    uint8_t *next = buf;
    uint8_t *lim = buf + len;

    while (next < lim) {
        struct if_msghdr *ifm = (struct if_msghdr *)next;
        if (ifm->ifm_msglen == 0) break;
        next += ifm->ifm_msglen;

        if (ifm->ifm_type == RTM_IFINFO2) {
            struct if_msghdr2 *if2m = (struct if_msghdr2 *)ifm;
            struct sockaddr_dl *sdl = (struct sockaddr_dl *)(if2m + 1);
            char ifName[IFNAMSIZ + 1];
            memset(ifName, 0, sizeof(ifName));
            if ((uint8_t *)sdl + sizeof(struct sockaddr_dl) <= next && sdl->sdl_family == AF_LINK) {
                size_t nlen = sdl->sdl_nlen < IFNAMSIZ ? sdl->sdl_nlen : IFNAMSIZ;
                memcpy(ifName, sdl->sdl_data, nlen);
            }
            if (PulselineShouldIncludeNetworkInterface(ifName)) {
                totalIn += if2m->ifm_data.ifi_ibytes;
                totalOut += if2m->ifm_data.ifi_obytes;
            }
        }
    }

    free(buf);
    *outIn = totalIn;
    *outOut = totalOut;
    return YES;
}

- (void)readPrimaryInterface:(NSString **)outIfName displayName:(NSString **)outDisplayName localIPv4:(NSString **)outIP {
    if (!_scStore) return;
    NSDictionary *globalIPv4 = CFBridgingRelease(SCDynamicStoreCopyValue(_scStore, CFSTR("State:/Network/Global/IPv4")));
    if (![globalIPv4 isKindOfClass:[NSDictionary class]]) return;

    NSString *primaryIf = globalIPv4[@"PrimaryInterface"];
    if (![primaryIf isKindOfClass:[NSString class]] || primaryIf.length == 0) return;
    *outIfName = primaryIf;

    NSString *ifKey = [NSString stringWithFormat:@"State:/Network/Interface/%@/IPv4", primaryIf];
    NSDictionary *ifIPv4 = CFBridgingRelease(SCDynamicStoreCopyValue(_scStore, (__bridge CFStringRef)ifKey));
    if ([ifIPv4 isKindOfClass:[NSDictionary class]]) {
        NSArray *addrs = ifIPv4[@"Addresses"];
        if ([addrs isKindOfClass:[NSArray class]] && addrs.count > 0 && [addrs[0] isKindOfClass:[NSString class]]) {
            *outIP = addrs[0];
        }
    }

    NSArray *interfaces = CFBridgingRelease(SCNetworkInterfaceCopyAll());
    for (id obj in interfaces) {
        SCNetworkInterfaceRef iface = (__bridge SCNetworkInterfaceRef)obj;
        NSString *bsd = (__bridge NSString *)SCNetworkInterfaceGetBSDName(iface);
        if ([bsd isEqualToString:primaryIf]) {
            NSString *disp = (__bridge NSString *)SCNetworkInterfaceGetLocalizedDisplayName(iface);
            if (disp.length > 0) *outDisplayName = disp;
            break;
        }
    }
}

- (nullable NetworkReading *)sample {
    uint64_t curIn = 0, curOut = 0;
    if (![self readTotalBytesIn:&curIn bytesOut:&curOut]) {
        return nil;
    }

    uint64_t nowNs = clock_gettime_nsec_np(CLOCK_UPTIME_RAW);

    NetworkReading *reading = [[NetworkReading alloc] init];
    if (_hasBaseline) {
        double elapsed = (double)(nowNs - _prevTimeNs) / 1e9;
        PulselineNetworkDelta d = PulselineComputeNetworkDelta(_prevInBytes, _prevOutBytes, curIn, curOut, elapsed);
        reading.downBytesPerSec = d.downBytesPerSec;
        reading.upBytesPerSec = d.upBytesPerSec;
        _sessionDownBytes += d.deltaDownBytes;
        _sessionUpBytes += d.deltaUpBytes;
    }

    _hasBaseline = YES;
    _prevInBytes = curIn;
    _prevOutBytes = curOut;
    _prevTimeNs = nowNs;

    reading.sessionDownBytes = _sessionDownBytes;
    reading.sessionUpBytes = _sessionUpBytes;

    NSString *pIf = nil, *disp = nil, *ip = nil;
    [self readPrimaryInterface:&pIf displayName:&disp localIPv4:&ip];
    reading.primaryInterface = pIf;
    reading.interfaceDisplayName = disp;
    reading.localIPv4 = ip;

    return reading;
}

@end
