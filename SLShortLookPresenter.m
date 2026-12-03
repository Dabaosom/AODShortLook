#import "SLShortLookPresenter.h"
#import "SLAODHost.h"
#import "SLClockView.h"
#import "SLCommon.h"
#import "SLContactResolver.h"

@interface SLShortLookPresenter ()
@property (nonatomic, strong) NSMutableArray *queue;
@property (nonatomic, assign) BOOL busy;
@end

@implementation SLShortLookPresenter

+ (instancetype)shared {
    static SLShortLookPresenter *s; static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [SLShortLookPresenter new]; });
    return s;
}

- (instancetype)init {
    if ((self = [super init])) _queue = [NSMutableArray array];
    return self;
}

- (void)presentApp:(NSString *)appName title:(NSString *)title subtitle:(NSString *)subtitle
            handle:(NSString *)handle avatar:(UIImage *)avatar {
    if (![SLPrefs enabled]) return;
    if (![SLAODHost shared].aodActive) return;   // 只在 AOD 里弹，亮屏时交给系统

    NSDictionary *item = @{@"app": appName ?: @"",
                           @"title": title ?: @"",
                           @"sub": subtitle ?: @"",
                           @"handle": handle ?: @""};
    [self.queue addObject:item];
    [self pump];
}

- (void)pump {
    if (self.busy || self.queue.count == 0) return;
    self.busy = YES;
    NSDictionary *item = self.queue.firstObject;
    [self.queue removeObjectAtIndex:0];

    NSString *handle = item[@"handle"];
    UIImage *avatar = [SLPrefs showAvatar] ? [SLContactResolver avatarForHandle:handle size:220] : nil;

    UIView *overlay = [self buildOverlayWithItem:item avatar:avatar];
    overlay.alpha = 0;
    [[SLAODHost shared] presentOverlay:overlay];

    [UIView animateWithDuration:0.28 animations:^{ overlay.alpha = 1; }];

    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)([SLPrefs dwellSeconds] * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        typeof(self) self_ = weakSelf;
        if (!self_) return;
        [[SLAODHost shared] dismissOverlay:overlay];
        [self_ collapseToChip:item avatar:avatar];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            self_.busy = NO;
            [self_ pump];
        });
    });
}

- (UIView *)buildOverlayWithItem:(NSDictionary *)item avatar:(UIImage *)avatar {
    UIView *v = [[UIView alloc] init];
    v.backgroundColor = [UIColor blackColor];   // 全屏纯黑，只有卡片区域发光

    CGFloat w = v.bounds.size.width ?: [UIScreen mainScreen].bounds.size.width;
    CGFloat h = v.bounds.size.height ?: [UIScreen mainScreen].bounds.size.height;

    // 联系人头像
    UIView *avatarWrap = [[UIView alloc] initWithFrame:CGRectMake((w - 220) / 2.0, h * 0.26, 220, 220)];
    avatarWrap.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.06];
    avatarWrap.layer.cornerRadius = 110;
    avatarWrap.clipsToBounds = YES;
    if (avatar) {
        UIImageView *iv = [[UIImageView alloc] initWithFrame:avatarWrap.bounds];
        iv.image = avatar;
        iv.contentMode = UIViewContentModeScaleAspectFill;
        [avatarWrap addSubview:iv];
    } else {
        UILabel *mono = [[UILabel alloc] initWithFrame:avatarWrap.bounds];
        NSString *name = item[@"title"];
        mono.text = name.length ? [name substringToIndex:1] : @"•";
        mono.textAlignment = NSTextAlignmentCenter;
        mono.textColor = [UIColor colorWithWhite:1.0 alpha:0.45];
        mono.font = [UIFont systemFontOfSize:96 weight:UIFontWeightLight];
        [avatarWrap addSubview:mono];
    }
    [v addSubview:avatarWrap];

    UILabel *name = [[UILabel alloc] initWithFrame:CGRectMake(0, CGRectGetMaxY(avatarWrap.frame) + 28, w, 34)];
    name.text = item[@"title"];
    name.textAlignment = NSTextAlignmentCenter;
    name.textColor = [UIColor colorWithWhite:1.0 alpha:0.85];
    name.font = [UIFont systemFontOfSize:26 weight:UIFontWeightMedium];
    [v addSubview:name];

    UILabel *body = [[UILabel alloc] initWithFrame:CGRectMake(32, CGRectGetMaxY(name.frame) + 8, w - 64, 26)];
    body.text = item[@"sub"];
    body.textAlignment = NSTextAlignmentCenter;
    body.textColor = [UIColor colorWithWhite:1.0 alpha:0.55];
    body.font = [UIFont systemFontOfSize:16];
    body.lineBreakMode = NSLineBreakByTruncatingTail;
    [v addSubview:body];

    UILabel *app = [[UILabel alloc] initWithFrame:CGRectMake(0, CGRectGetMaxY(body.frame) + 14, w, 20)];
    app.text = item[@"app"];
    app.textAlignment = NSTextAlignmentCenter;
    app.textColor = [UIColor colorWithWhite:1.0 alpha:0.3];
    app.font = [UIFont systemFontOfSize:13 weight:UIFontWeightMedium];
    [v addSubview:app];

    return v;
}

- (void)collapseToChip:(NSDictionary *)item avatar:(UIImage *)avatar {
    CGFloat d = [SLPrefs chipDiameter];
    UIView *chip = [[UIView alloc] initWithFrame:CGRectMake(0, 0, d, d)];
    chip.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.08];
    chip.layer.cornerRadius = d / 2.0;
    chip.clipsToBounds = YES;

    if (avatar) {
        UIImageView *iv = [[UIImageView alloc] initWithFrame:chip.bounds];
        iv.image = avatar;
        iv.contentMode = UIViewContentModeScaleAspectFill;
        [chip addSubview:iv];
    } else {
        UILabel *mono = [[UILabel alloc] initWithFrame:chip.bounds];
        NSString *name = item[@"title"];
        mono.text = name.length ? [name substringToIndex:1] : @"•";
        mono.textAlignment = NSTextAlignmentCenter;
        mono.textColor = [UIColor colorWithWhite:1.0 alpha:0.6];
        mono.font = [UIFont systemFontOfSize:d * 0.5 weight:UIFontWeightMedium];
        [chip addSubview:mono];
    }

    // 边描一圈极淡的白，AOD 压暗后仍能看出边界
    chip.layer.borderWidth = 0.5;
    chip.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.12].CGColor;

    [[SLAODHost shared] addChip:chip];

    chip.transform = CGAffineTransformMakeScale(0.4, 0.4);
    chip.alpha = 0;
    [UIView animateWithDuration:0.35 delay:0 usingSpringWithDamping:0.75 initialSpringVelocity:0.4
                        options:0 animations:^{
        chip.transform = CGAffineTransformIdentity;
        chip.alpha = 1;
    } completion:nil];
}

@end
