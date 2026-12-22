#!/bin/bash
set -euo pipefail
legacy=0
if [[ ${1:-} == --legacy ]]; then
  legacy=1; shift
  echo "Legacy mode: old package ID is accepted and SDK license completeness is not checked; use only for historical rollback." >&2
fi
[[ $# == 1 && -f $1 ]] || { echo "Usage: $0 [--legacy] package.deb" >&2; exit 2; }
package=$1
package_id=$(dpkg-deb -f "$package" Package)
version=$(dpkg-deb -f "$package" Version)
case "$package_id" in
  com.yyyywaiwai.airquick) ;;
  dev.airquick) [[ $legacy == 1 ]] || { echo 'Old package ID requires --legacy' >&2; exit 1; } ;;
  *) echo "Unexpected package ID: $package_id" >&2; exit 1 ;;
esac
architecture=$(dpkg-deb -f "$package" Architecture)
case "$architecture" in
  iphoneos-arm64) prefix=var/jb/; loader=/var/jb ;;
  iphoneos-arm64e) prefix=''; loader=@loader_path/.jbroot ;;
  *) echo "Unexpected package architecture: $architecture" >&2; exit 1 ;;
esac
contents=$(dpkg-deb -c "$package")
paths=$(awk '{print $NF}' <<< "$contents" | sed 's|^\./||')
if [[ $architecture == iphoneos-arm64e ]] && grep -Eq '^var/jb(/|$)' <<< "$paths"; then
  echo 'RootHide package contains a rootless installation tree' >&2; exit 1
fi
doc="usr/share/doc/$package_id"
tweak=Library/MobileSubstrate/DynamicLibraries/AirQuick
core=Library/Frameworks/AirQuickCore.framework/AirQuickCore
daemon=Library/LaunchDaemons/com.yyyywaiwai.airquick.wifi-helper.plist
required=(
  "$tweak.dylib"
  "$tweak.plist"
  "$core"
  Library/Frameworks/AirQuickCore.framework/Info.plist
  "$doc/THIRD_PARTY_NOTICES.md"
  "$doc/NearDrop-UNLICENSE"
  "$doc/SwiftProtobuf-LICENSE"
  "$doc/SwiftECC-LICENSE"
  "$doc/BigInt-LICENSE"
  "$doc/ASN1-LICENSE"
)
if [[ $legacy == 0 ]]; then
  required+=(
    Library/Frameworks/AirQuickCore.framework/zh-Hans.lproj/AirQuickCore.strings
    "$doc/LICENSE"
    "$doc/GoogleNearby-LICENSE"
    "$doc/GoogleProtobuf-LICENSE"
    "$doc/UTF8Range-LICENSE"
    "$doc/UKEY2-LICENSE"
    "$doc/UKEY2-NOTICE"
    "$doc/NlohmannJson-LICENSE"
    "$doc/MurmurHash3-source.txt"
    "$doc/Abseil-LICENSE"
    "$doc/BoringSSL-LICENSE"
  )
fi
if [[ $version != 0.1.0 && $version != 0.1.1 ]]; then
  required+=(usr/libexec/AirQuickWiFiHelper "$daemon")
fi
if [[ $package_id == com.yyyywaiwai.airquick ]] && dpkg --compare-versions "$version" ge 0.1.15; then
  required+=(usr/libexec/AirQuickBLEPermission)
fi
preferences=Library/PreferenceLoader/Preferences/AirQuick.plist
icon=$(dpkg-deb -f "$package" Icon)
if [[ -n $icon ]]; then
  [[ $icon == "file:///${prefix}Library/PreferenceLoader/Preferences/AirQuick@3x.png" ]] || { echo 'Unexpected package icon' >&2; exit 1; }
  required+=(Library/PreferenceLoader/Preferences/AirQuick.png
             Library/PreferenceLoader/Preferences/AirQuick@2x.png
             Library/PreferenceLoader/Preferences/AirQuick@3x.png)
fi
check_preferences=0
check_prefs_bundle=0
if [[ $package_id == com.yyyywaiwai.airquick ]] && dpkg --compare-versions "$version" ge 0.1.6; then
  check_preferences=1
  required+=("$preferences")
  dpkg-deb -f "$package" Depends | grep -Eq '(^|,)[[:space:]]*preferenceloader([[:space:]]*\([^)]*\))?[[:space:]]*(,|$)' || { echo 'Missing preferenceloader dependency' >&2; exit 1; }
  if dpkg --compare-versions "$version" ge 0.1.15; then
    check_prefs_bundle=1
    prefs_bundle=Library/PreferenceBundles/AirQuickPrefs.bundle
    required+=(
      "$prefs_bundle/AirQuickPrefs"
      "$prefs_bundle/Info.plist"
      "$prefs_bundle/Root.plist"
      "$prefs_bundle/AirQuick.png"
      "$prefs_bundle/AirQuick@2x.png"
      "$prefs_bundle/AirQuick@3x.png"
      "$prefs_bundle/HeaderIcon.png"
      "$prefs_bundle/HeaderIcon@2x.png"
      "$prefs_bundle/HeaderIcon@3x.png"
      "$prefs_bundle/en.lproj/Root.strings"
      "$prefs_bundle/ja.lproj/Root.strings"
      "$prefs_bundle/zh-Hans.lproj/Root.strings"
    )
  fi
fi
progress_helpers=()
if [[ $package_id == com.yyyywaiwai.airquick ]] && dpkg --compare-versions "$version" ge 0.1.7; then
  progress_helpers=(usr/lib/AirQuickModernProgress18.dylib usr/lib/AirQuickModernProgress27.dylib)
  required+=("${progress_helpers[@]}")
fi
for file in "${required[@]}"; do
  grep -Fxq "$prefix$file" <<< "$paths" || { echo "Missing: $file" >&2; exit 1; }
done
tmp=$(mktemp -d "${TMPDIR:-/tmp}/airquick-package.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
# Decompress once and read only the requested entries, without unpacking the tree.
dpkg-deb --fsys-tarfile "$package" > "$tmp/data.tar"
plist="$tmp/entry"
read_entry() {
  local member
  member=$(awk -v file="$prefix$1" '$NF == file || $NF == "./" file {print $NF}' <<< "$contents")
  tar -xOf "$tmp/data.tar" "$member" > "$plist"
}
if [[ $legacy == 0 ]]; then
  read_entry Library/Frameworks/AirQuickCore.framework/zh-Hans.lproj/AirQuickCore.strings
  python3 "$(dirname "$0")/prepare-core-localization.py" --verify-strings "$plist"
fi
if [[ $architecture == iphoneos-arm64e ]]; then
  dpkg-deb -e "$package" "$tmp/control"
  for script in postinst prerm; do
    [[ -x "$tmp/control/$script" ]] || { echo "Missing executable: $script" >&2; exit 1; }
    if grep -Fq '/var/jb/' "$tmp/control/$script"; then
      echo "Rootless path in $script" >&2; exit 1
    fi
  done
fi
if [[ $version != 0.1.0 && $version != 0.1.1 ]]; then
  read_entry "$daemon"
  [[ $(plutil -extract ProgramArguments raw -expect array -o - "$plist") == 1 &&
     $(plutil -extract ProgramArguments.0 raw -o - "$plist") == "/${prefix}usr/libexec/AirQuickWiFiHelper" ]] || { echo 'Unexpected Wi-Fi helper path' >&2; exit 1; }
fi
read_entry "$tweak.plist"
[[ $(plutil -extract Filter json -o - "$plist") == '{"Executables":["sharingd","AirDrop"]}' ]] || { echo "Unexpected tweak filter" >&2; exit 1; }
if [[ $check_preferences == 1 ]]; then
  read_entry "$preferences"
  if [[ -n $icon ]]; then
    [[ $(plutil -extract entry.icon raw -o - "$plist") == AirQuick.png ]] || { echo 'Unexpected PreferenceLoader icon' >&2; exit 1; }
  fi
  [[ $(plutil -extract entry.cell raw -o - "$plist") == PSLinkCell &&
     $(plutil -extract entry.label raw -o - "$plist") == AirQuick ]] || { echo 'Unexpected PreferenceLoader entry' >&2; exit 1; }
  if [[ $check_prefs_bundle == 1 ]]; then
    [[ $(plutil -extract entry.bundle raw -o - "$plist") == AirQuickPrefs &&
       $(plutil -extract entry.detail raw -o - "$plist") == AQRootListController &&
       $(plutil -extract entry.isController raw -expect bool -o - "$plist") == true ]] || { echo 'Unexpected PreferenceBundle entry' >&2; exit 1; }
    read_entry "$prefs_bundle/Info.plist"
    [[ $(plutil -extract CFBundleExecutable raw -o - "$plist") == AirQuickPrefs &&
       $(plutil -extract NSPrincipalClass raw -o - "$plist") == AQRootListController &&
       $(plutil -extract CFBundleShortVersionString raw -o - "$plist") == "$version" ]] || { echo 'Unexpected PreferenceBundle Info.plist' >&2; exit 1; }
    read_entry "$prefs_bundle/Root.plist"
    item_count=$(plutil -extract items raw -expect array -o - "$plist") && [[ $item_count =~ ^[1-9][0-9]*$ ]] || { echo 'Unexpected third-party licenses link' >&2; exit 1; }
    for ((item = 0; item < item_count; item++)); do
      if [[ $(plutil -extract "items.$item.cell" raw -expect string -o - "$plist" 2>/dev/null) == PSLinkCell &&
            $(plutil -extract "items.$item.detail" raw -expect string -o - "$plist" 2>/dev/null) == AQLicensesListController ]]; then
        break
      fi
    done
    (( item < item_count )) || { echo 'Unexpected third-party licenses link' >&2; exit 1; }
  fi
  if [[ -n $icon ]]; then
    [[ $(plutil -extract items.2.cell raw -o - "$plist") == PSGroupCell &&
       $(plutil -extract items.2.label raw -expect string -o - "$plist") == 'Quick Share device name' &&
       $(plutil -extract items.3.cell raw -o - "$plist") == PSEditTextCell &&
       $(plutil -type items.3.label "$plist") == string &&
       $(plutil -extract items.3.label raw -o - "$plist") == '' &&
       $(plutil -extract items.3.defaults raw -o - "$plist") == com.yyyywaiwai.airquick &&
       $(plutil -extract items.3.key raw -o - "$plist") == QuickShareDeviceName &&
       $(plutil -extract items.3.default raw -o - "$plist") == '' &&
       $(plutil -extract items.3.autoCaps raw -expect string -o - "$plist") == none &&
       $(plutil -extract items.3.textFieldShouldPopOnReturn raw -expect bool -o - "$plist") == true &&
       $(plutil -extract items.3.PostNotification raw -o - "$plist") == com.yyyywaiwai.airquick/preferences-changed ]] || { echo 'Unexpected Quick Share device name setting' >&2; exit 1; }
  fi
  [[ $(plutil -extract title raw -o - "$plist") == AirQuick &&
     $(plutil -extract items.1.cell raw -o - "$plist") == PSSwitchCell &&
     $(plutil -extract items.1.label raw -o - "$plist") == 'Disable 10min restrictions' &&
     $(plutil -extract items.1.default raw -expect bool -o - "$plist") == false &&
     $(plutil -extract items.1.defaults raw -o - "$plist") == com.yyyywaiwai.airquick &&
     $(plutil -extract items.1.key raw -o - "$plist") == DisableEveryoneTimeout &&
     $(plutil -extract items.1.PostNotification raw -o - "$plist") == com.yyyywaiwai.airquick/preferences-changed ]] || { echo 'Unexpected PreferenceLoader settings' >&2; exit 1; }
fi
dual_arch_binaries=(
  "$tweak.dylib"
  "$core"
  ${progress_helpers[@]+"${progress_helpers[@]}"}
)
if [[ $check_prefs_bundle == 1 ]]; then
  dual_arch_binaries+=("$prefs_bundle/AirQuickPrefs")
fi
for file in "${dual_arch_binaries[@]}"; do
  read_entry "$file"
  archs=(arm64e)
  [[ $architecture == iphoneos-arm64e ]] || archs+=(arm64)
  for arch in "${archs[@]}"; do
    xcrun lipo "$plist" -verify_arch "$arch" || { echo "Missing $arch: $file" >&2; exit 1; }
    if [[ $legacy == 0 && ( $file == "$tweak.dylib" || $file == "$core" ) ]]; then
      links=$(xcrun otool -arch "$arch" -L "$plist" | awk '{print $1}')
      grep -Fxq "$loader/$core" <<< "$links" || { echo "Wrong Core link: $file ($arch)" >&2; exit 1; }
      if [[ $architecture == iphoneos-arm64e && $file == "$tweak.dylib" ]]; then
        grep -Fxq "$loader/usr/lib/libsubstrate.dylib" <<< "$links" || { echo "Wrong RootHide substrate link ($arch)" >&2; exit 1; }
      fi
    fi
  done
done
if [[ $package_id == com.yyyywaiwai.airquick ]] && dpkg --compare-versions "$version" ge 0.1.15; then
  file=usr/libexec/AirQuickBLEPermission
  read_entry "$file"
  helper_arch=arm64
  if [[ $architecture == iphoneos-arm64e ]]; then helper_arch=arm64e; fi
  xcrun lipo "$plist" -verify_arch "$helper_arch" || { echo "Missing $helper_arch: $file" >&2; exit 1; }
fi
printf '%s\n' "$contents"
