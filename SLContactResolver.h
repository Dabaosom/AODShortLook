#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

@interface SLContactResolver : NSObject
// 按手机号/邮箱/handle 取联系人头像；取不到返回 nil
+ (UIImage *)avatarForHandle:(NSString *)handle size:(CGFloat)size;
@end
