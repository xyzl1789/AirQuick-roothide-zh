THEOS ?= $(HOME)/theos
TARGET := iphone:clang:latest:15.0
THEOS_PACKAGE_SCHEME ?= rootless
ifeq ($(THEOS_PACKAGE_SCHEME),roothide)
ARCHS := arm64e
THEOS_OBJ_DIR_NAME = obj-roothide$(_THEOS_OBJ_DIR_EXTENSION)
AQ_BOOTSTRAP_CFLAGS := -DAPELIN_BOOTSTRAP_ROOTHIDE=1
AQ_PACKAGE_PREFIX :=
AQ_PACKAGE_ARCHITECTURE := iphoneos-arm64e
AQ_PACKAGE_ROOTFS := /rootfs
else ifeq ($(THEOS_PACKAGE_SCHEME),rootless)
ARCHS := arm64 arm64e
AQ_BOOTSTRAP_CFLAGS := -DAPELIN_BOOTSTRAP_ROOTLESS=1
AQ_PACKAGE_ARCHITECTURE := iphoneos-arm64
AQ_PACKAGE_PREFIX := /var/jb
AQ_PACKAGE_ROOTFS :=
else
$(error Unsupported THEOS_PACKAGE_SCHEME: $(THEOS_PACKAGE_SCHEME))
endif
include $(THEOS)/makefiles/common.mk

TWEAK_NAME := AirQuickDiagnostics
AirQuickDiagnostics_FILES := Tweak.x Capability.m
AirQuickDiagnostics_ARCHS := $(ARCHS)
AirQuickDiagnostics_CFLAGS := -fobjc-arc -Wall -Wextra $(AQ_BOOTSTRAP_CFLAGS)
AirQuickDiagnostics_FRAMEWORKS := Foundation
include $(THEOS_MAKE_PATH)/tweak.mk

TOOL_NAME := airquick-diagnostics-logger
airquick-diagnostics-logger_FILES := Logger.m Filter.m Report.m
airquick-diagnostics-logger_ARCHS := $(ARCHS)
airquick-diagnostics-logger_CFLAGS := -fobjc-arc -Wall -Wextra $(AQ_BOOTSTRAP_CFLAGS)
airquick-diagnostics-logger_FRAMEWORKS := Foundation
airquick-diagnostics-logger_CODESIGN_FLAGS := -SLogger.entitlements.plist
airquick-diagnostics-logger_INSTALL_PATH := /usr/libexec
include $(THEOS_MAKE_PATH)/tool.mk

SUBPROJECTS += App
export THEOS_PACKAGE_SCHEME
include $(THEOS_MAKE_PATH)/aggregate.mk

before-package::
	@set -e; \
	  for file in "$(THEOS_STAGING_DIR)/DEBIAN/control" "$(THEOS_STAGING_DIR)/DEBIAN/postinst" "$(THEOS_STAGING_DIR)/DEBIAN/prerm" "$(THEOS_STAGING_DIR)/DEBIAN/postrm" "$(THEOS_STAGING_DIR)/Library/LaunchDaemons/com.yyyywaiwai.airquick.diagnostics.logger.plist"; do \
	    [ -f "$$file" ] || { echo "缺少打包输入：$$file" >&2; exit 1; }; \
	    AQ_PACKAGE_PREFIX='$(AQ_PACKAGE_PREFIX)' AQ_PACKAGE_ROOTFS='$(AQ_PACKAGE_ROOTFS)' AQ_PACKAGE_ARCHITECTURE='$(AQ_PACKAGE_ARCHITECTURE)' perl -pi -e 's/\@PREFIX\@/$$ENV{AQ_PACKAGE_PREFIX}/g; s/\@ROOTFS\@/$$ENV{AQ_PACKAGE_ROOTFS}/g; s/\@ARCH\@/$$ENV{AQ_PACKAGE_ARCHITECTURE}/g' "$$file"; \
	  done

after-stage::
	mkdir -p "$(THEOS_STAGING_DIR)/usr/share/doc/com.yyyywaiwai.airquick.diagnostics"
	cp ../LICENSE README.md licenses/* "$(THEOS_STAGING_DIR)/usr/share/doc/com.yyyywaiwai.airquick.diagnostics/"
