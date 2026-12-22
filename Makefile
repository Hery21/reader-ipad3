# `make PHONE=1` builds the 64-bit iPhone version (iOS 16.5 SDK, arm64); the default is the iPad 3.
ifeq ($(PHONE),1)
TARGET := iphone:clang:16.5:14.0
ARCHS := arm64
MUPDF := third_party/mupdf-arm64
PHONE_CFLAGS := -Wno-deprecated-declarations
RESOURCES := build-phone/Resources
else
TARGET := iphone:clang:9.3:9.0
ARCHS := armv7
MUPDF := third_party/mupdf
RESOURCES := Resources
endif

include $(THEOS)/makefiles/common.mk

APPLICATION_NAME = Reader
Reader_FILES = $(wildcard src/UI/*.m src/Core/*.m)
Reader_FRAMEWORKS = UIKit ImageIO
Reader_LIBRARIES = z
Reader_RESOURCE_DIRS = $(RESOURCES)
Reader_CFLAGS = -fobjc-arc $(PHONE_CFLAGS) -Isrc/Core -isystem $(MUPDF)/include -Wall -Werror
# PDF pages and text: MuPDF, built by tools/build-mupdf.sh (libc++ because one of its files is C++).
Reader_LDFLAGS = -L$(MUPDF)/lib -lmupdf -lmupdf-third -lc++
ifeq ($(wildcard $(MUPDF)/lib/libmupdf.a),)
$(error MuPDF is not built: run tools/build-mupdf.sh first)
endif
# `make DEVICE_TESTS=1` also builds the Core tests into the app so they can run on the iPad (see docs/plan.md).
ifneq ($(DEVICE_TESTS),)
Reader_FILES += $(filter-out tests/core/RDTestMain.m,$(wildcard tests/core/*.m))
Reader_CFLAGS += -Itests/core -DRD_DEVICE_TESTS=1
endif

include $(THEOS_MAKE_PATH)/application.mk

# Host-side checks. Not part of the app build: see docs/plan.md.
FORMAT_FILES = $(wildcard src/*/*.m src/*/*.h tests/core/*.m tests/core/*.h)
CLANG_FORMAT = $(THEOS)/toolchain/linux/iphone/bin/clang-format

.PHONY: check test test-core format format-check
# Everything that must be green before a commit: formatting, both test suites, and the device build.
check: format-check test
	@$(MAKE) --no-print-directory all
test: test-core
test-core:
	@$(MAKE) --no-print-directory -C tests test-core
format:
	@$(CLANG_FORMAT) -i $(FORMAT_FILES)
format-check:
	@$(CLANG_FORMAT) --dry-run -Werror $(FORMAT_FILES)
