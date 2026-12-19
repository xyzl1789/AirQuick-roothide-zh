THEOS ?= $(HOME)/theos
TARGET := iphone:clang:latest:15.0
THEOS_PACKAGE_SCHEME ?= rootless
ifeq ($(THEOS_PACKAGE_SCHEME),roothide)
ARCHS := arm64e
THEOS_OBJ_DIR_NAME = obj-roothide$(_THEOS_OBJ_DIR_EXTENSION)
AQ_BOOTSTRAP_CFLAGS := -DAPELIN_BOOTSTRAP_ROOTHIDE=1
else ifeq ($(THEOS_PACKAGE_SCHEME),rootless)
ARCHS := arm64 arm64e
AQ_BOOTSTRAP_CFLAGS := -DAPELIN_BOOTSTRAP_ROOTLESS=1
else
$(error Unsupported THEOS_PACKAGE_SCHEME: $(THEOS_PACKAGE_SCHEME))
endif
include $(THEOS)/makefiles/common.mk
APPLICATION_NAME := AirQuickDiagnosticsApp
AirQuickDiagnosticsApp_FILES := App.m ../Report.m
AirQuickDiagnosticsApp_ARCHS := $(ARCHS)
AirQuickDiagnosticsApp_FRAMEWORKS := UIKit Foundation
AirQuickDiagnosticsApp_CFLAGS := -fobjc-arc -Wall -Wextra $(AQ_BOOTSTRAP_CFLAGS)
AirQuickDiagnosticsApp_CODESIGN_FLAGS := -Sentitlements.plist
AirQuickDiagnosticsApp_INSTALL_PATH := /Applications
include $(THEOS_MAKE_PATH)/application.mk
