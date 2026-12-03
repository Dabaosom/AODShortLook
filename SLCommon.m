#import "SLCommon.h"
#include <fcntl.h>
#include <unistd.h>
#include <time.h>
#include <stdio.h>

static NSString *const kSLDomain = @"com.doubao.aodshortlook";
static NSDictionary *gCached = nil;

static NSString *const kSLDbgPath = @"/var/mobile/aod.log";

// 纯 C 标记：只在 %ctor 里用，此时 objc/CF 还没准备好
void SLMarker(const char *tag) {
    char buf[256];
    struct tm tmv; time_t t = time(NULL); localtime_r(&t, &tmv);
    int n = snprintf(buf, sizeof buf, "%02d:%02d:%02d pid=%d %s\n",
                     tmv.tm_hour, tmv.tm_min, tmv.tm_sec, getpid(), tag);
    if (n <= 0) return;
    const char *paths[] = {
        "/tmp/aod_marker.log",
        "/var/mobile/Library/Caches/aod_marker.log",
        "/var/mobile/aod_marker.log"
    };
    for (unsigned i = 0; i < sizeof(paths)/sizeof(paths[0]); i++) {
        int fd = open(paths[i], O_WRONLY | O_CREAT | O_APPEND, 0644);
        if (fd >= 0) { write(fd, buf, (size_t)n); close(fd); }
    }
}

void SLMarkerPrefs(NSString *stage) {
    NSString *v = [NSString stringWithFormat:@"pid=%d %@ %@", getpid(), stage, [NSDate date]];
    CFPreferencesSetAppValue(CFSTR("lastMarker"), (__bridge CFStringRef)v,
                             (__bridge CFStringRef)kSLDomain);
    CFPreferencesAppSynchronize((__bridge CFStringRef)kSLDomain);
}

void SLDbgAppend(NSString *line) {
    static dispatch_queue_t q; static dispatch_once_t once;
    dispatch_once(&once, ^{ q = dispatch_queue_create("com.doubao.aodshortlook.dbg", DISPATCH_QUEUE_SERIAL); });
    dispatch_async(q, ^{
        NSDateFormatter *f = [NSDateFormatter new];
        f.dateFormat = @"HH:mm:ss.SSS";
        NSString *s = [NSString stringWithFormat:@"%@ %@\n", [f stringFromDate:[NSDate date]], line];
        FILE *fp = fopen(kSLDbgPath.UTF8String, "a");
        if (fp) { fputs(s.UTF8String, fp); fclose(fp); }
    });
}

@implementation SLPrefs

+ (void)reload {
    gCached = nil;
}

+ (NSDictionary *)plist {
    if (gCached) return gCached;
    NSString *path = @"/var/mobile/Library/Preferences/com.doubao.aodshortlook.plist";
    NSDictionary *d = [NSDictionary dictionaryWithContentsOfFile:path];
    if (!d) d = @{};
    gCached = d;
    return gCached;
}

+ (id)obj:(NSString *)key def:(id)def {
    id v = [self plist][key];
    if (v == nil) v = [[NSUserDefaults standardUserDefaults] objectForKey:key];
    return v ?: def;
}

+ (BOOL)enabled        { return [[self obj:@"enabled" def:@YES] boolValue]; }
+ (BOOL)showAvatar     { return [[self obj:@"showAvatar" def:@YES] boolValue]; }
+ (CGFloat)dwellSeconds{ return [[self obj:@"dwellSeconds" def:@3.0] doubleValue]; }
+ (CGFloat)chipDiameter{ return [[self obj:@"chipDiameter" def:@40.0] doubleValue]; }
+ (NSInteger)maxHoldMinutes { return [[self obj:@"maxHoldMinutes" def:@15] integerValue]; }
+ (BOOL)pixelShift     { return [[self obj:@"pixelShift" def:@YES] boolValue]; }
+ (BOOL)probeOnly      { return [[self obj:@"probeOnly" def:@YES] boolValue]; }

@end
