#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
root=$PWD
export THEOS="${THEOS:-$HOME/theos}"
export THEOS_PACKAGE_SCHEME="${THEOS_PACKAGE_SCHEME:-rootless}"
case "$THEOS_PACKAGE_SCHEME" in
  rootless) architecture=iphoneos-arm64; prefix=/var/jb; archs=(arm64 arm64e) ;;
  roothide) architecture=iphoneos-arm64e; prefix=; archs=(arm64e) ;;
  *) echo '仅支持 rootless / roothide 构建目标' >&2; exit 1 ;;
esac
mkdir -p .build/diagnostics packages
make_tool=${AQ_MAKE:-$(command -v gmake || printf '%s' make)}
"$make_tool" -C diagnostics clean package FINALPACKAGE=1 TARGET_DSYMUTIL= \
  "THEOS_PACKAGE_SCHEME=$THEOS_PACKAGE_SCHEME" \
  "_THEOS_LOCAL_DATA_DIR=$root/.build/diagnostics/theos-$THEOS_PACKAGE_SCHEME" "THEOS_PACKAGE_DIR=$root/packages"
package=$(cat ".build/diagnostics/theos-$THEOS_PACKAGE_SCHEME/last_package")
[[ $(dpkg-deb -f "$package" Package) == com.yyyywaiwai.airquick.diagnostics ]]
[[ $(dpkg-deb -f "$package" Architecture) == "$architecture" ]]
[[ $(dpkg-deb -f "$package" Depends) == 'firmware (>= 15.0), mobilesubstrate, uikittools' ]]
temp=$(mktemp -d); trap 'rm -rf "${temp:?}"' EXIT
dpkg-deb -x "$package" "$temp/payload"
dpkg-deb -e "$package" "$temp/control"
payload="$temp/payload$prefix"
if [[ $THEOS_PACKAGE_SCHEME == roothide && -e "$temp/payload/var/jb" ]]; then
  echo '诊断 roothide 包含 rootless 安装目录' >&2; exit 1
fi
for script in postinst prerm postrm; do
  sh -n "$temp/control/$script"
  if grep -Eq '@(PREFIX|ROOTFS)@|(^|[[:space:]/])(killall|pkill|kill|sbreload|respring|reboot|launchctl[[:space:]]+reboot)([[:space:]]|$)' "$temp/control/$script"; then
    echo "诊断包脚本含未替换路径或禁止的进程终止命令：$script" >&2; exit 1
  fi
  if [[ $THEOS_PACKAGE_SCHEME == roothide ]] && grep -Fq '/var/jb/' "$temp/control/$script"; then
    echo "诊断 roothide 包脚本含 rootless 路径：$script" >&2; exit 1
  fi
done
dylib="$payload/Library/MobileSubstrate/DynamicLibraries/AirQuickDiagnostics.dylib"
logger="$payload/usr/libexec/airquick-diagnostics-logger"
app="$payload/Applications/AirQuickDiagnosticsApp.app"
for binary in "$dylib" "$logger" "$app/AirQuickDiagnosticsApp"; do
  actual=$(xcrun lipo -archs "$binary")
  for arch in "${archs[@]}"; do
    xcrun lipo "$binary" -verify_arch "$arch"
    xcrun vtool -arch "$arch" -show-build "$binary" | grep -Eq 'minos[[:space:]]+15\.0'
  done
  [[ $THEOS_PACKAGE_SCHEME != roothide || $actual == arm64e ]]
done
[[ $(plutil -extract Filter json -o - "$payload/Library/MobileSubstrate/DynamicLibraries/AirQuickDiagnostics.plist") == '{"Executables":["sharingd","AirDrop"]}' ]]
if xcrun otool -L "$dylib" | grep -Eq 'AirQuickCore|UIKit'; then
  echo '诊断 tweak 不应直接链接产品框架或 UI 框架' >&2; exit 1
fi
if [[ $THEOS_PACKAGE_SCHEME == roothide ]]; then
  xcrun otool -L "$dylib" | grep -Fq '@loader_path/.jbroot/usr/lib/libsubstrate.dylib'
fi
daemon="$payload/Library/LaunchDaemons/com.yyyywaiwai.airquick.diagnostics.logger.plist"
[[ $(plutil -extract Label raw -o - "$daemon") == com.yyyywaiwai.airquick.diagnostics.logger ]]
[[ $(plutil -extract ProgramArguments.0 raw -o - "$daemon") == "$prefix/usr/libexec/airquick-diagnostics-logger" ]]
[[ $(plutil -extract CFBundleIdentifier raw -o - "$app/Info.plist") == com.yyyywaiwai.airquick.diagnostics.app ]]
[[ $(plutil -extract MinimumOSVersion raw -o - "$app/Info.plist") == 15.0 ]]
for arch in "${archs[@]}"; do
  if [[ $(xcrun lipo -archs "$logger") == "$arch" ]]; then
    cp "${logger:?}" "${temp:?}/logger-$arch"
  else
    xcrun lipo "$logger" -thin "$arch" -output "$temp/logger-$arch"
  fi
  ldid -e "$temp/logger-$arch" > "$temp/entitlements.plist"
  python3 - "$temp/entitlements.plist" <<'PY'
import plistlib, sys
with open(sys.argv[1], 'rb') as source:
    entitlements = plistlib.load(source)
assert entitlements['com.apple.private.logging.stream'] is True
assert entitlements['com.apple.private.logging.diagnostic'] is True
assert 'com.apple.private.set-atm-diagnostic-flag' not in entitlements
PY
done
shasum -a 256 "$package"
python3 - "$package" "$root" "$(dpkg-deb -f "$package" Version)" "$THEOS_PACKAGE_SCHEME" <<'PY'
import sys
from pathlib import Path
from zipfile import ZipFile, ZIP_DEFLATED
package, root = Path(sys.argv[1]), Path(sys.argv[2])
bundle = package.with_name(f'AirQuickDiagnostics-{sys.argv[3]}-{sys.argv[4]}.zip')
with ZipFile(bundle, 'w', ZIP_DEFLATED) as archive:
    archive.write(package, package.name)
    archive.write(root / 'scripts/collect-ios-diagnostics.py', 'collect-ios-diagnostics.py')
    archive.write(root / 'diagnostics/README.md', 'README.md')
print(bundle)
PY
