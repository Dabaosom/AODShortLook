#import "SLCommon.h"

@class SLClockView;

@interface SLAODHost : NSObject

+ (instancetype)shared;

@property (nonatomic, assign) BOOL aodActive;   // 由背光因子推断
@property (nonatomic, strong) UIView *container;  // 挂在 AOD 视图树上的容器
@property (nonatomic, strong) SLClockView *clock;

- (void)noteBacklightFactor:(float)factor;
- (void)attachIfNeeded;          // 幂等，定时调用
- (void)detach;
- (void)presentOverlay:(UIView *)v;   // 全屏闪示层
- (void)dismissOverlay:(UIView *)v;
- (void)addChip:(UIView *)chip;
- (void)removeChip:(UIView *)chip;

@end
