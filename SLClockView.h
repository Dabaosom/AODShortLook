#import <UIKit/UIKit.h>

@interface SLClockView : UIView
- (void)start;
- (void)stop;
- (void)addChip:(UIView *)chip;
- (void)removeChip:(UIView *)chip;
@end
