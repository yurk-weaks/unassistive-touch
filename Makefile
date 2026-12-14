ARCHS = armv7
TARGET = iphone:4.2:4.0

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = UnAssistiveTouch

UnAssistiveTouch_FILES = Tweak.xm
UnAssistiveTouch_FRAMEWORKS = UIKit QuartzCore CoreGraphics

include $(THEOS_MAKE_PATH)/tweak.mk

after-install::
	install.exec "killall -9 SpringBoard"
