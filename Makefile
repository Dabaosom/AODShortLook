TARGET := iphone:clang:latest:15.0
ARCHS = arm64e
INSTALL_TARGET_PROCESSES = SpringBoard

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = AODShortLook
AODShortLook_FILES = Tweak.xm SLCommon.m SLAODHost.m SLClockView.m SLShortLookPresenter.m SLContactResolver.m
AODShortLook_CFLAGS = -fobjc-arc -Wno-deprecated-declarations
AODShortLook_FRAMEWORKS = UIKit QuartzCore Contacts CoreGraphics
# 不链接 SpringBoardUI / BulletinBoard：前者在非 SpringBoard 进程会 assert 崩，
# 后者用 NSClassFromString 动态取即可
AODShortLook_LIBRARIES = sqlite3

include $(THEOS_MAKE_PATH)/tweak.mk
