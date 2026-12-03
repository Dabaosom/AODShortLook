#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>

#import "SLCommon.h"
#import "SLAODHost.h"
#import "SLShortLookPresenter.h"

// BulletinBoard 私有框架没有公开头文件，这里手写最小声明
// ⚠︎ feed 常量按 0xFFFFFFFF 全订阅，先保证收得到，再按日志收窄
@interface BBSectionInfo : NSObject
- (NSString *)displayName;
@end

@interface BBBulletin : NSObject
- (NSString *)title;
- (NSString *)subtitle;
- (NSString *)sender;
- (BBSectionInfo *)sectionInfo;
- (NSString *)sectionID;
@end

@class BBObserver, BBBulletin;

@protocol BBObserverDelegate <NSObject>
@optional
- (void)observer:(BBObserver *)observer addBulletin:(BBBulletin *)bulletin forFeed:(unsigned long long)feed;
@end

@interface BBObserver : NSObject
- (void)setDelegate:(id)delegate;
- (void)setObserverFeed:(unsigned long long)feed;
@end

static const unsigned long long kSLFeedAll = 0xFFFFFFFFULL;

#pragma mark - 通知观察

@interface SLBulletinWatcher : NSObject <BBObserverDelegate>
@property (nonatomic, strong) BBObserver *observer;
@end

@implementation SLBulletinWatcher

+ (instancetype)shared {
    static SLBulletinWatcher *s; static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [SLBulletinWatcher new]; });
    return s;
}

- (void)start {
    if (self.observer) return;
    Class cls = NSClassFromString(@"BBObserver");
    if (!cls) { SLLog(@"BBObserver 不存在，通知通道不可用"); return; }

    BBObserver *o = [[cls alloc] init];
    o.delegate = self;
    [o setObserverFeed:kSLFeedAll];
    self.observer = o;
    SLLog(@"bulletin watcher started");
}

- (void)observer:(BBObserver *)observer addBulletin:(BBBulletin *)bulletin forFeed:(unsigned long long)feed {
    if (![SLPrefs enabled]) return;
    if (![SLAODHost shared].aodActive) return;

    NSString *appName = nil;
    NSString *title = nil, *sub = nil, *handle = nil;

    appName = [[bulletin sectionInfo] displayName];
    if (!appName.length) appName = @"通知";

    title = [bulletin title];
    sub   = [bulletin subtitle];

    // 发件人：优先 sender，其次 title（短信/微信的 title 就是联系人名）
    handle = [bulletin sender];
    if (!handle.length) handle = title;
    if (![SLPrefs showAvatar]) handle = nil;

    SLLog(@"bulletin app=%@ title=%@ sub=%@ handle=%@", appName, title, sub, handle);

    [[SLShortLookPresenter shared] presentApp:appName title:title ?: appName
                                     subtitle:sub ?: @"" handle:handle avatar:nil];
}

@end

#pragma mark - 背光（AOD 判据）

%hook SBBacklightController

// 该签名来自社区 hook 表，iOS 16/17 一致；AOD 时 factor 会被压到 ~0.02
- (void)_animateBacklightToFactor:(float)factor duration:(double)duration source:(long long)source silently:(BOOL)silently completion:(id)completion {
    %orig;
    SLLog(@"backlight factor=%.4f", factor);
    [[SLAODHost shared] noteBacklightFactor:factor];
}

%end

#pragma mark - 入口

static void SLOnPrefsChanged(CFNotificationCenterRef center, void *observer,
                             CFStringRef name, const void *object, CFDictionaryRef info);

static void SLStart(void) {
    // 延迟阶段：CF 已就绪，留一份可 plutil 读回的注入证据
    SLMarkerPrefs(@"start");
    if ([SLPrefs probeOnly]) { SLMarkerPrefs(@"probe-only"); return; }
    if (![SLPrefs enabled]) { SLMarkerPrefs(@"disabled"); return; }
    [[SLBulletinWatcher shared] start];
    // AOD 容器可能晚于 SpringBoard 起来，2 秒轮询一次，幂等
    [NSTimer scheduledTimerWithTimeInterval:2.0 repeats:YES block:^(NSTimer *t){
        [[SLAODHost shared] attachIfNeeded];
    }];
    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL,
        SLOnPrefsChanged, CFSTR("com.doubao.aodshortlook/reload"), NULL,
        CFNotificationSuspensionBehaviorDeliverImmediately);
    SLLog(@"loaded");
}

static void SLOnPrefsChanged(CFNotificationCenterRef center, void *observer,
                             CFStringRef name, const void *object, CFDictionaryRef info) {    [SLPrefs reload];
    SLLog(@"prefs reloaded");
}

%ctor {
    @autoreleasepool {
        // dyld 初始化期只能纯 C：不碰 CF/objc，先证明自己进来了
        SLMarker("ctor");

        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3.0 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{ SLStart(); });
    }
}
