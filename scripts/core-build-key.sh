#!/bin/bash
# Bind a reusable framework to packaging inputs and the exact Core source tree.
set -euo pipefail
cd "$(dirname "$0")/.."
export LC_ALL=C
CORE_SOURCE_DIR="${AQ_CORE_SOURCE_DIR:-AirQuickCore}"
[[ -d "$CORE_SOURCE_DIR/Sources/AirQuickCore" ]] || { echo 'AirQuickCore source is missing' >&2; exit 1; }
root_hash=$(shasum -a 256 control Makefile scripts/build-package.sh scripts/core-build-key.sh \
  scripts/prepare-core-localization.py localization/AirQuickCore-zh-Hans.patch \
  localization/AirQuickCore-zh-Hans.strings | shasum -a 256 | awk '{print $1}')
core_hash=$(
  cd "$CORE_SOURCE_DIR"
  {
    printf '%s\0' project.yml scripts/build-framework.sh scripts/resolve-packages.sh scripts/prepare-nearby-sdk.sh \
      scripts/verify-swiftpm-lock.sh scripts/audit-p2p-build-flags.py \
      vendor/google-nearby/Package.resolved vendor/google-nearby/source-files.sha256 \
      vendor/google-nearby/source-symlinks.tsv vendor/google-nearby/patches/*.patch
    find Sources/AirQuickCore -type f -print0
  } | sort -z | xargs -0 shasum -a 256 | shasum -a 256 | awk '{print $1}'
)
printf '%s\n%s\n' "$root_hash" "$core_hash" | shasum -a 256 | cut -d ' ' -f 1
