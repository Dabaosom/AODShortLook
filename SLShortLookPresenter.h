#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

@interface SLShortLookPresenter : NSObject
+ (instancetype)shared;
- (void)presentApp:(NSString *)appName
             title:(NSString *)title
          subtitle:(NSString *)subtitle
            handle:(NSString *)handle
            avatar:(UIImage *)avatar;
@end
