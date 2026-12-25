export THEOS = /home/kola/theos
export ARCHS = arm64
export TARGET = iphone:clang:12.4:12.0
export THEOS_PACKAGE_SCHEME =
export TARGET_CODESIGN = /home/kola/theos/bin/ldid
export TARGET_CODESIGN_FLAGS = -S

include $(THEOS)/makefiles/common.mk

APPLICATION_NAME = iList

iList_FILES = $(wildcard *.m)
iList_FRAMEWORKS = UIKit Foundation CoreGraphics QuartzCore AVFoundation MediaPlayer WebKit Security
iList_CFLAGS = -fobjc-arc -O2 -Wno-deprecated-declarations
iList_RESOURCE_FILES =
iList_RESOURCE_DIRS = Resources

include $(THEOS_MAKE_PATH)/application.mk
