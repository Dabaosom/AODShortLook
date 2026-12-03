# AODShortLook 0.1.0

iPhone 15 Pro（原生 AOD）上的 ShortLook 风格通知：通知到达时在 AOD 上全屏闪示联系人，之后收成常驻小头像。

**状态：骨架已写完，未编译、未真机验证。** 下面标 ⚠︎ 的地方必须在设备上确认后才能编译通过或正常工作。

---

## 设计取舍（为什么和"伪 AOD"方案不一样）

15 Pro 有 LTPO 1Hz 原生 AOD，所以：

| 不做 | 原因 |
|---|---|
| 不自建 UIWindow | 逃出系统的 AOD 亮度/刷新/防烧屏策略，反而更亮更费电 |
| 不 hook `turnOnScreenFullyWithBacklightSource:` | 会吃掉系统"完全点亮"语义，来电/闹钟会错乱 |
| 不常亮满屏照片 | 大面积高亮 + 1Hz 静止 = 烧屏 |

改为：

1. 把容器 view 挂到 **AOD 自己的视图树**里（跟着系统一起被压暗）
2. 通知到达：3 秒全屏黑底 + 联系人头像（只有这一小块发光）
3. 之后收成 40pt 圆形头像，挂进 AOD 的时钟行
4. 每分钟 1–2px 像素位移，15 分钟硬上限自动清空

---

## 文件

```
Makefile                      Theos，arm64/arm64e
control                       包信息（rootless: iphoneos-arm64）
Tweak.xm                      入口 + BBObserver 通知观察 + 背光因子 hook
SLAODHost.h/.m                找 AOD 宿主窗口、挂容器、管理常驻头像
SLClockView.h/.m              纯黑底 + 超细时钟 + 头像行 + 像素位移
SLShortLookPresenter.h/.m     全屏闪示 → 收成 chip 的动画与队列
SLContactResolver.h/.m        头像：CNContactStore 优先，AddressBook.sqlite 兜底
SLCommon.h/.m                 偏好读取
```

---

## 关键实现点

**AOD 判据**：hook `SBBacklightController -_animateBacklightToFactor:duration:source:silently:completion:`，因子落在 `0.001 ~ 0.08` 视为 AOD 激活。不要用"是否锁屏"判断，AOD 和普通锁屏是两回事。

**AOD 宿主**：不硬编码类名，先按窗口类名含 `alwayson`/`aod` 找，找不到再按 `windowLevel` 兜底。

**头像来源**：SpringBoard 进程一般没有通讯录 TCC 权限，所以 CNContactStore 大概率返回空，真正的兜底是直读 `/var/mobile/Library/AddressBook/AddressBook.sqlitedb`（越狱环境可读）。SQL 按号码后 7 位模糊匹配 `ABMultiValue.value`。

**通知来源**：用 `BBObserver` + `BBObserverFeedLockScreen`，比 hook NC 内部方法稳，SEL 全部运行时探测，不用编译期依赖私有签名。

---

## ⚠︎ 上机前必须确认的三件事

1. **AOD 宿主类名**
   ```bash
   # 设备上
   ssh root@<ip>
   class-dump -H /System/Library/CoreServices/SpringBoard.app/SpringBoard 2>/dev/null | grep -i alwayson
   # 或 frida：枚举 SpringBoard 的 window 层级，看 AOD 那个 window 的类名
   ```
   把结果补进 `SLFindAlwaysOnWindow()` 的第一条分支，能少踩很多坑。

2. **BBObserver feed 常量**
   iOS 17 上是 `BBObserverFeedLockScreen`；如果编译报未定义，换成数值 `1 << 3` 或查当前 SDK 的 `BBObserver.h`。

3. **`_animateBacklightToFactor:` 是否还被调用**
   15 Pro 上 AOD 的亮度路径可能走别的 SPI。若 hook 打不到，退路是观察 `SBLockScreenManager` 的 AOD 状态通知，或直接采样 `SBBacklightController.backlightLevel`（1 秒一次，成本可忽略）。

---

## 编译与部署

```bash
export THEOS=~/theos
make package THEOS_PACKAGE_SCHEME=rootless
make install THEOS_DEVICE_IP=<设备IP> THEOS_DEVICE_PORT=22
```

装完 `killall -9 SpringBoard`（或直接 respring），然后：

```bash
ssh root@<ip> log stream --predicate 'process == "SpringBoard"' | grep AODShortLook
```

看到 `attached to <类名> level=<数值>` 才算挂上了。

---

## 验证清单

- [ ] 锁屏静置 → 屏幕进入 AOD，时钟出现且跟着系统一起变暗
- [ ] 来一条短信 → 全屏头像闪 3 秒 → 收成圆形 chip
- [ ] 连续 3 条通知 → 队列依次播放，chip 排成一行
- [ ] 亮屏 → 容器 alpha 归 0，不挡正常锁屏
- [ ] 放置 15 分钟 → chip 自动清空
- [ ] 来电 / 闹钟 → 正常全亮，没有"只亮一点"的异常（这是别人那版最容易翻车的地方）

---

## 已知未做

- 联系人头像缓存（现在每条通知都查一次库，SQLite 有索引的话影响不大，但没有 LRU）
- 微信/QQ 的群消息头像（`BBBulletin` 里拿不到群成员，需要额外接 IMCore）
- 设置界面（现在只读 `/var/mobile/Library/Preferences/com.doubao.aodshortlook.plist`，可用 Filza 手改）
- 深色/浅色 AOD 壁纸适配（当前强制纯黑底，视觉上更省电，但不是所有人都喜欢）
