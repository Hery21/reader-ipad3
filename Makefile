TARGET := iphone:clang:9.3:9.0
ARCHS := armv7

include $(THEOS)/makefiles/common.mk

APPLICATION_NAME = Reader
Reader_FILES = $(wildcard src/UI/*.m src/Core/*.m)
Reader_FRAMEWORKS = UIKit
Reader_LIBRARIES = z
Reader_CFLAGS = -fobjc-arc -Isrc/Core -Wall -Werror

include $(THEOS_MAKE_PATH)/application.mk

# Host-side checks. Not part of the app build: see docs/plan.md.
FORMAT_FILES = $(wildcard src/*/*.m src/*/*.h tests/core/*.m tests/core/*.h)
CLANG_FORMAT = $(THEOS)/toolchain/linux/iphone/bin/clang-format

.PHONY: test test-core test-web format format-check
test: test-core test-web
test-core:
	@$(MAKE) --no-print-directory -C tests test-core
test-web:
	@npm test --silent
format:
	@$(CLANG_FORMAT) -i $(FORMAT_FILES)
format-check:
	@$(CLANG_FORMAT) --dry-run -Werror $(FORMAT_FILES)
