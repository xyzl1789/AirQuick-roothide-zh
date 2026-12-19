THEOS ?= $(HOME)/theos
TARGET := iphone:clang:latest:15.0
ARCHS := arm64 arm64e
THEOS_PACKAGE_SCHEME ?= rootless
ifeq ($(THEOS_PACKAGE_SCHEME),roothide)
# Never relink a RootHide package from rootless objects (or vice versa).
THEOS_OBJ_DIR_NAME = obj-roothide$(_THEOS_OBJ_DIR_EXTENSION)
ARCHS := arm64e
AQ_PACKAGE_PREFIX :=
AQ_PACKAGE_ARCHITECTURE := iphoneos-arm64e
AQ_PACKAGE_ROOTFS := /rootfs
AQ_BOOTSTRAP_CFLAGS := -DAPELIN_BOOTSTRAP_ROOTHIDE=1
else ifeq ($(THEOS_PACKAGE_SCHEME),rootless)
ARCHS := arm64 arm64e
AQ_PACKAGE_ARCHITECTURE := iphoneos-arm64
AQ_PACKAGE_PREFIX := /var/jb
AQ_PACKAGE_ROOTFS :=
AQ_BOOTSTRAP_CFLAGS := -DAPELIN_BOOTSTRAP_ROOTLESS=1
else
$(error Unsupported THEOS_PACKAGE_SCHEME: $(THEOS_PACKAGE_SCHEME))
endif
AQ_PACKAGE_VERSION := $(shell awk -F': *' '$$1=="Version"{print $$2; exit}' control)
AQ_CORE_SOURCE_DIR ?= AirQuickCore
AQ_CORE_DERIVED_DATA ?= $(CURDIR)/.build/core-p2p
AQ_SOURCE_PACKAGES_DIR ?= $(AQ_CORE_DERIVED_DATA)/SourcePackages
AQ_MODERN_PROGRESS_BUILD_DIR ?= $(CURDIR)/.build/modern-progress

include $(THEOS)/makefiles/common.mk

TWEAK_NAME := AirQuick
AirQuick_FILES := $(wildcard Sources/AirQuickTweak/*.m Sources/AirQuickTweak/*.mm Sources/AirQuickTweak/*.x Sources/AirQuickTweak/*.xm)
AirQuick_CFLAGS := -fobjc-arc $(AQ_BOOTSTRAP_CFLAGS)
AIRQUICK_MODERN ?= 1
AirQuick_CFLAGS += -DAQ_MODERN_INTEGRATION=$(AIRQUICK_MODERN)
AirQuick_FRAMEWORKS := Foundation CoreGraphics ImageIO
AirQuick_LIBRARIES := substrate
AirQuick_LDFLAGS := -F"$(AQ_CORE_DERIVED_DATA)/Build/Products/Release-iphoneos" -framework AirQuickCore

include $(THEOS_MAKE_PATH)/tweak.mk

TOOL_NAME := AirQuickWiFiHelper AirQuickBLEPermission
AirQuickWiFiHelper_FILES := Sources/AirQuickWiFiHelper/main.m Sources/AirQuickWiFiHelper/AQWiFiJoiner.m
AirQuickWiFiHelper_ARCHS := $(ARCHS)
AirQuickWiFiHelper_CFLAGS := -fobjc-arc -Wall -Wextra -Wno-unused-parameter $(AQ_BOOTSTRAP_CFLAGS)
AirQuickWiFiHelper_FRAMEWORKS := Foundation
AirQuickWiFiHelper_CODESIGN_FLAGS := -SSources/AirQuickWiFiHelper/entitlements.plist
AirQuickWiFiHelper_INSTALL_PATH := /usr/libexec
AirQuickBLEPermission_FILES := Sources/AirQuickBLEPermission/main.c Sources/AirQuickBLEPermission/AQBLEPermissionPaths.m
AirQuickBLEPermission_ARCHS := $(ARCHS)
AirQuickBLEPermission_CFLAGS := -Wall -Wextra -Werror $(AQ_BOOTSTRAP_CFLAGS)
AirQuickBLEPermission_LIBRARIES := sqlite3
AirQuickBLEPermission_FRAMEWORKS := Foundation
AirQuickBLEPermission_OBJCFLAGS := -fobjc-arc
AirQuickBLEPermission_CODESIGN_FLAGS := -S
AirQuickBLEPermission_INSTALL_PATH := /usr/libexec
include $(THEOS_MAKE_PATH)/tool.mk

BUNDLE_NAME := AirQuickPrefs
AirQuickPrefs_FILES := $(wildcard Sources/AirQuickPrefs/*.m)
AirQuickPrefs_RESOURCE_DIRS := Sources/AirQuickPrefs/Resources
AirQuickPrefs_FRAMEWORKS := UIKit Foundation
AirQuickPrefs_LDFLAGS := -F"$(CURDIR)/Sources/AirQuickPrefs/Stubs" -framework Preferences
AirQuickPrefs_INSTALL_PATH := /Library/PreferenceBundles
AirQuickPrefs_CFLAGS := -fobjc-arc -Wall -Wextra -Wno-unused-parameter -DAQ_PACKAGE_VERSION=\"$(AQ_PACKAGE_VERSION)\" $(AQ_BOOTSTRAP_CFLAGS)
include $(THEOS_MAKE_PATH)/bundle.mk

.PHONY: verify-core-framework
verify-core-framework:
	python3 scripts/prepare-core-localization.py --verify-source "$(AQ_CORE_SOURCE_DIR)"
	python3 scripts/prepare-core-localization.py --verify-framework "$(AQ_CORE_DERIVED_DATA)/Build/Products/Release-iphoneos/AirQuickCore.framework"
	@set -e; key=$$(./scripts/core-build-key.sh); cd "$(AQ_CORE_DERIVED_DATA)"; \
	  receipt="$$PWD/airquick-framework-$$key.sha256"; cd Build/Products/Release-iphoneos; \
	  expected=$$(shasum -a 256 AirQuickCore.framework/AirQuickCore AirQuickCore.framework/Info.plist AirQuickCore.framework/zh-Hans.lproj/AirQuickCore.strings); \
	  printf '%s\n' "$$expected" | cmp - "$$receipt" || \
	    { echo "Core does not match current build inputs; run scripts/build-package.sh" >&2; exit 1; }

AQ_CORE_PATH := /Library/Frameworks/AirQuickCore.framework/AirQuickCore
AQ_TWEAK_PATH := /Library/MobileSubstrate/DynamicLibraries/AirQuick.dylib
before-package::
	@set -e; \
	  for file in "$(THEOS_STAGING_DIR)/DEBIAN/control" "$(THEOS_STAGING_DIR)/DEBIAN/postinst" "$(THEOS_STAGING_DIR)/DEBIAN/prerm" "$(THEOS_STAGING_DIR)/Library/LaunchDaemons/com.yyyywaiwai.airquick.wifi-helper.plist"; do \
	    [ -f "$$file" ] || continue; \
	    AQ_PACKAGE_PREFIX='$(AQ_PACKAGE_PREFIX)' AQ_PACKAGE_ROOTFS='$(AQ_PACKAGE_ROOTFS)' AQ_PACKAGE_ARCHITECTURE='$(AQ_PACKAGE_ARCHITECTURE)' perl -pi -e 's/\@PREFIX\@/$$ENV{AQ_PACKAGE_PREFIX}/g; s/\@ROOTFS\@/$$ENV{AQ_PACKAGE_ROOTFS}/g; s/\@ARCH\@/$$ENV{AQ_PACKAGE_ARCHITECTURE}/g' "$$file"; \
	  done

after-stage:: verify-core-framework
	@test -n "$(AQ_PACKAGE_VERSION)" || { echo "Missing Version in control" >&2; exit 1; }
	plutil -replace CFBundleShortVersionString -string "$(AQ_PACKAGE_VERSION)" "$(THEOS_STAGING_DIR)/Library/PreferenceBundles/AirQuickPrefs.bundle/Info.plist"
	@cd "$(CURDIR)" && shasum -a 256 -c "$(AQ_MODERN_PROGRESS_BUILD_DIR)/source.sha256"
	@cd "$(AQ_MODERN_PROGRESS_BUILD_DIR)" && shasum -a 256 -c helpers.sha256
	mkdir -p "$(THEOS_STAGING_DIR)/usr/lib"
	@for version in 18 27; do \
	  helper="/usr/lib/AirQuickModernProgress$$version.dylib"; \
	  cp "$(AQ_MODERN_PROGRESS_BUILD_DIR)/ios$$version/AirQuickModernProgress.dylib" "$(THEOS_STAGING_DIR)$$helper" || exit 1; \
	  if [ "$(THEOS_PACKAGE_SCHEME)" = roothide ]; then \
	    xcrun install_name_tool -id "@loader_path/.jbroot$$helper" "$(THEOS_STAGING_DIR)$$helper" || exit 1; \
	  fi; \
	  ldid -S "$(THEOS_STAGING_DIR)$$helper" || exit 1; \
	done
	mkdir -p "$(THEOS_STAGING_DIR)/Library/Frameworks/AirQuickCore.framework" "$(THEOS_STAGING_DIR)/usr/share/doc/com.yyyywaiwai.airquick"
	cp "$(AQ_CORE_DERIVED_DATA)/Build/Products/Release-iphoneos/AirQuickCore.framework/AirQuickCore" "$(AQ_CORE_DERIVED_DATA)/Build/Products/Release-iphoneos/AirQuickCore.framework/Info.plist" "$(THEOS_STAGING_DIR)/Library/Frameworks/AirQuickCore.framework/"
	mkdir -p "$(THEOS_STAGING_DIR)/Library/Frameworks/AirQuickCore.framework/zh-Hans.lproj"
	cp "$(AQ_CORE_DERIVED_DATA)/Build/Products/Release-iphoneos/AirQuickCore.framework/zh-Hans.lproj/AirQuickCore.strings" "$(THEOS_STAGING_DIR)/Library/Frameworks/AirQuickCore.framework/zh-Hans.lproj/AirQuickCore.strings"
ifeq ($(THEOS_PACKAGE_SCHEME),roothide)
	plutil -replace ProgramArguments -json '["/usr/libexec/AirQuickWiFiHelper"]' "$(THEOS_STAGING_DIR)/Library/LaunchDaemons/com.yyyywaiwai.airquick.wifi-helper.plist"
	@set -eu; test -n "$(THEOS_STAGING_DIR)"; \
	  for binary in "$(THEOS_STAGING_DIR)$(AQ_CORE_PATH)" "$(THEOS_STAGING_DIR)/usr/lib/AirQuickModernProgress18.dylib" "$(THEOS_STAGING_DIR)/usr/lib/AirQuickModernProgress27.dylib"; do \
	    xcrun lipo "$${binary:?}" -thin arm64e -output "$${binary:?}.arm64e"; \
	    mv "$${binary:?}.arm64e" "$${binary:?}"; \
	    ldid -S "$${binary:?}"; \
	  done
	# 仅改写暂存副本，不改动 Core 缓存与收据。
	xcrun install_name_tool -id "@loader_path/.jbroot$(AQ_CORE_PATH)" "$(THEOS_STAGING_DIR)$(AQ_CORE_PATH)"
	xcrun install_name_tool -change "/var/jb$(AQ_CORE_PATH)" "@loader_path/.jbroot$(AQ_CORE_PATH)" "$(THEOS_STAGING_DIR)$(AQ_TWEAK_PATH)"
	ldid -S "$(THEOS_STAGING_DIR)$(AQ_TWEAK_PATH)"
endif
	ldid -S "$(THEOS_STAGING_DIR)$(AQ_CORE_PATH)"
	cp LICENSE "$(THEOS_STAGING_DIR)/usr/share/doc/com.yyyywaiwai.airquick/"
	cp "$(AQ_CORE_SOURCE_DIR)/vendor/NearDrop/UNLICENSE" "$(THEOS_STAGING_DIR)/usr/share/doc/com.yyyywaiwai.airquick/NearDrop-UNLICENSE"
	cp "$(AQ_SOURCE_PACKAGES_DIR)/checkouts/swift-protobuf/LICENSE.txt" "$(THEOS_STAGING_DIR)/usr/share/doc/com.yyyywaiwai.airquick/SwiftProtobuf-LICENSE"
	cp "$(AQ_SOURCE_PACKAGES_DIR)/checkouts/SwiftECC/LICENSE" "$(THEOS_STAGING_DIR)/usr/share/doc/com.yyyywaiwai.airquick/SwiftECC-LICENSE"
	cp "$(AQ_SOURCE_PACKAGES_DIR)/checkouts/BigInt/LICENSE" "$(THEOS_STAGING_DIR)/usr/share/doc/com.yyyywaiwai.airquick/BigInt-LICENSE"
	cp "$(AQ_SOURCE_PACKAGES_DIR)/checkouts/ASN1/LICENSE" "$(THEOS_STAGING_DIR)/usr/share/doc/com.yyyywaiwai.airquick/ASN1-LICENSE"
	cp "$(AQ_CORE_SOURCE_DIR)/licenses/GPL-3.0-only.txt" "$(THEOS_STAGING_DIR)/usr/share/doc/com.yyyywaiwai.airquick/"
	cp "$(AQ_CORE_SOURCE_DIR)/vendor/google-nearby/licenses/"* "$(THEOS_STAGING_DIR)/usr/share/doc/com.yyyywaiwai.airquick/"
	cp "$(AQ_CORE_SOURCE_DIR)/THIRD_PARTY_NOTICES.md" "$(THEOS_STAGING_DIR)/usr/share/doc/com.yyyywaiwai.airquick/THIRD_PARTY_NOTICES.md"
