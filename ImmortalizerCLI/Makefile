TARGET ?= iphone:clang:16.5:14.0
THEOS_PACKAGE_SCHEME ?= roothide

include $(THEOS)/makefiles/common.mk

TOOL_NAME = immortalizer
immortalizer_FILES = main.m
immortalizer_CFLAGS = -fobjc-arc
immortalizer_FRAMEWORKS = Foundation CoreFoundation
immortalizer_INSTALL_PATH = /usr/bin
immortalizer_CODESIGN_FLAGS = -SResources/entitlements.plist

include $(THEOS_MAKE_PATH)/tool.mk
