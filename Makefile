ARCHS = armv7
TARGET = iphone:4.2:4.0

include theos/makefiles/common.mk

TWEAK_NAME = UnAssistive Touch
VirtualHome_FILES = Tweak.xm
VirtualHome_FRAMEWORKS = UIKit QuartzCore

include $(THEOS_MAKE_PATH)/tweak.mk

after-install::
	install.exec "killall -9 SpringBoard"
