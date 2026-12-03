#import "SLAODHost.h"
#import "SLClockView.h"

#import <objc/runtime.h>

typedef NSArray *(*SLAllWindowsFn)(id, SEL, BOOL, BOOL);

@interface SLAODHost ()
@property (nonatomic, strong) NSMutableArray<UIView *> *chips;
@property (nonatomic, strong) NSTimer *holdTimer;
@end

@implementation SLAODHost

+ (instancetype)shared {
    static SLAODHost *s; static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [SLAODHost new]; });
    return s;
}

- (instancetype)init {
    if ((self = [super init])) _chips = [NSMutableArray array];
    return self;
}

#pragma mark - 找 AOD 宿主窗口

/*
 15 Pro 上 AOD 由 SpringBoard 的 always-on 容器承载，类名随版本变化（SBAlwaysOn* / CSAlwaysOn*）。
 这里不硬编码类名，按「类名含 alwayson/aod」优先，找不到再按 windowLevel 兜底。
 ⚠︎ 真机必须先用 `class-dump SpringBoard | grep -i alwayson` 确认实际类名，再补进前两条分支。
 */
static UIWindow *SLFindAlwaysOnWindow(void) {
    UIApplication *app = [UIApplication sharedApplication];
    if (!app) return nil;

    NSArray *wins = app.windows;
    SEL sel = NSSelectorFromString(@"_allWindowsIncludingInternalWindows:onlyVisibleWindows:");
    if ([app respondsToSelector:sel]) {
        SLAllWindowsFn fn = (SLAllWindowsFn)[app methodForSelector:sel];
        if (fn) {
            NSArray *all = fn(app, sel, YES, NO);
            if (all.count) wins = all;
        }
    }

    // 1) 类名命中
    for (UIWindow *w in wins) {
        NSString *cn = [NSStringFromClass([w class]) lowercaseString];
        if ([cn containsString:@"alwayson"] || [cn containsString:@"aod"]) return w;
    }
    // 2) 锁屏级别且可见
    UIWindow *best = nil;
    for (UIWindow *w in wins) {
        if (!w.isHidden && w.alpha > 0.01 && w.windowLevel >= UIWindowLevelStatusBar) {
            if (!best || w.windowLevel > best.windowLevel) best = w;
        }
    }
    return best;
}

#pragma mark - 挂载

- (void)attachIfNeeded {
    if (![SLPrefs enabled]) return;
    if (self.container && self.container.superview) return;

    UIWindow *host = SLFindAlwaysOnWindow();
    if (!host) return;

    UIView *c = [[UIView alloc] initWithFrame:host.bounds];
    c.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    c.backgroundColor = [UIColor clearColor];
    c.userInteractionEnabled = NO;      // 不抢原生 AOD 的手势
    c.alpha = 0.0;

    SLClockView *clock = [[SLClockView alloc] initWithFrame:c.bounds];
    clock.autoresizingMask = c.autoresizingMask;
    [c addSubview:clock];

    [host addSubview:c];
    self.container = c;
    self.clock = clock;
    SLLog(@"attached to %@ level=%.0f", NSStringFromClass([host class]), host.windowLevel);
}

- (void)detach {
    [self.holdTimer invalidate]; self.holdTimer = nil;
    [self.clock removeFromSuperview];
    [self.container removeFromSuperview];
    self.clock = nil; self.container = nil;
    [self.chips removeAllObjects];
}

#pragma mark - AOD 状态

/*
 背光因子是唯一可靠的 AOD 判据之一：原生 AOD 时因子会被压到 0.02 左右，
 全亮时接近 1.0。不要用「锁屏了没有」判断，AOD 和普通锁屏是两回事。
 */
- (void)noteBacklightFactor:(float)factor {
    BOOL active = (factor > 0.001f && factor < 0.08f);
    if (active == self.aodActive) return;
    self.aodActive = active;

    if (active) {
        [self attachIfNeeded];
        [UIView animateWithDuration:0.4 animations:^{ self.container.alpha = 0.9; }];
        [self.clock start];
    } else {
        [UIView animateWithDuration:0.25 animations:^{ self.container.alpha = 0.0; }];
        [self.clock stop];
    }
}

#pragma mark - 闪示层

- (void)presentOverlay:(UIView *)v {
    if (!self.container) [self attachIfNeeded];
    if (!self.container) return;
    v.frame = self.container.bounds;
    v.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.container addSubview:v];
}

- (void)dismissOverlay:(UIView *)v {
    [UIView animateWithDuration:0.3 animations:^{ v.alpha = 0; } completion:^(BOOL f){ [v removeFromSuperview]; }];
}

#pragma mark - 常驻头像

- (void)addChip:(UIView *)chip {
    if (!self.clock) return;
    [self.chips addObject:chip];
    [self.clock addChip:chip];
    [self.chips sortUsingComparator:^NSComparisonResult(UIView *a, UIView *b){
        return [@(a.tag) compare:@(b.tag)];
    }];
    // 硬上限：到点自动清空，避免整夜常亮
    if ([SLPrefs maxHoldMinutes] > 0) {
        [self.holdTimer invalidate];
        __weak typeof(self) weakSelf = self;
        self.holdTimer = [NSTimer scheduledTimerWithTimeInterval:[SLPrefs maxHoldMinutes] * 60
                                                         repeats:NO block:^(NSTimer *t){
            [weakSelf clearChips];
        }];
    }
}

- (void)removeChip:(UIView *)chip {
    [self.chips removeObject:chip];
    [self.clock removeChip:chip];
}

- (void)clearChips {
    for (UIView *c in [self.chips copy]) [self removeChip:c];
}

@end
