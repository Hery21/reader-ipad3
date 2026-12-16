TARGET := iphone:clang:9.3:9.0
ARCHS := armv7

include $(THEOS)/makefiles/common.mk

APPLICATION_NAME = Spikes
Spikes_FILES = src/main.m src/SpikePDF.m
Spikes_FRAMEWORKS = UIKit
Spikes_CFLAGS = -fobjc-arc

include $(THEOS_MAKE_PATH)/application.mk
