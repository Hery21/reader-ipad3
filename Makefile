# Throwaway test: can Theos on Linux build a 32-bit app that runs on an iPad 3 (iOS 9.3)?
TARGET := iphone:clang:9.3:9.0
ARCHS := armv7

include $(THEOS)/makefiles/common.mk

APPLICATION_NAME = HelloPad
HelloPad_FILES = main.m
HelloPad_FRAMEWORKS = UIKit
HelloPad_CFLAGS = -fobjc-arc

include $(THEOS_MAKE_PATH)/application.mk
