#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

#define SLLog(fmt, ...) do { \
    NSLog((@"[AODShortLook] " fmt), ##__VA_ARGS__); \
    SLDbgAppend([NSString stringWithFormat:(@"[AODShortLook] " fmt), ##__VA_ARGS__]); \
} while (0)

// 设备上无 log/ps 工具，日志同时落到 /var/mobile/aod.log 便于 SSH 取证
FOUNDATION_EXPORT void SLDbgAppend(NSString *line);

// dyld 初始化期专用：纯 C，不碰 CF/objc，写多个候选路径绕开沙盒
FOUNDATION_EXPORT void SLMarker(const char *tag);

// 延迟阶段专用：SpringBoard 沙箱会吞文件日志，用 CFPreferences 留可读回的证据
FOUNDATION_EXPORT void SLMarkerPrefs(NSString *stage);

@interface SLPrefs : NSObject
+ (BOOL)enabled;
+ (BOOL)showAvatar;
+ (CGFloat)dwellSeconds;      // 全屏闪示时长，默认 3s
+ (CGFloat)chipDiameter;      // 常驻头像直径，默认 40
+ (NSInteger)maxHoldMinutes;  // 常驻上限，默认 15，0 = 不限制（不建议）
+ (BOOL)pixelShift;           // 像素位移防烧屏，默认 YES
+ (BOOL)probeOnly;            // 只留注入标记、不跑任何功能，默认 YES（首轮验证用）
+ (void)reload;
@end
