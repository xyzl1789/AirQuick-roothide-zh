# AirQuickTweak 维护说明

## 目标与运行路径

- 本仓库主包支持 rootless 与 roothide。rootless 产物包含 arm64/arm64e；roothide 产物只包含 arm64e。
- 所有 Objective-C 组件必须根据目标定义 `APELIN_BOOTSTRAP_ROOTHIDE` 或 `APELIN_BOOTSTRAP_ROOTLESS`。bootstrap 内部文件由 `ApelinBootstrapPath()` 在运行时解析；系统路径与 `/var/mobile` 路径不经过转换。
- 包控制文件、维护脚本和 launchd plist 使用 `@PREFIX@` / `@ROOTFS@` 令牌；包架构使用 `@ARCH@`。打包阶段在主包与诊断包的 control、维护脚本和各自的 daemon plist 中替换令牌：rootless 前缀为 `/var/jb`、系统根前缀为空、架构为 `iphoneos-arm64`；roothide 前缀为空、系统根前缀为 `/rootfs`、架构为 `iphoneos-arm64e`。
- 主包维护脚本只处理自己的 Wi-Fi helper 守护进程，以及受限的 iOS 15 Bluetooth 权限记录。不得结束 `sharingd`、`AirDrop`、TCC、诊断应用或执行 respring、注销、设备重启。更新后的 tweak 等相关目标进程自然重启后载入。
- `diagnostics/` 是独立诊断包，Makefile 和 `scripts/build-diagnostics.sh` 支持 rootless 与 roothide；安装树、包架构、daemon 路径和维护脚本由目标选择。诊断包维护脚本不得主动结束任何系统进程。

## AirQuickCore 中文资源

- Core 固定源码提交：`f3392323a2dd6b22b4d3e4a4f4995617486ed374`；归档 SHA-256：`b54774be882a45a60efb7e43d8b4eb6426a900a252449ddef9a241154f29af30`。
- 使用 `scripts/prepare-core-localization.py <项目内归档路径> <尚不存在的项目内输出目录>` 生成独立源码副本。脚本核对归档哈希、运行补丁检查与应用，并审计稳定错误码字符串覆盖。
- 主包构建入口默认从 `AQ_CORE_ARCHIVE`（默认 `tmp/airquickcore/source.zip`）生成固定源码中文副本，也接受 `AQ_CORE_SOURCE_DIR` 但会验证其 manifest、补丁痕迹和字符串文件。缓存键、源码构建、framework、deb 内资源均有强制校验；缺少任一资源会终止构建。
- 上游 rootless 发布包虽含 arm64e Core slice，但没有本次的简体中文资源，不能作为本次中文 Core 的预编译替代品。

## 构建与验证限制

- 本机没有 Theos、Xcode 命令行工具（包括 `xcodebuild` / `xcrun`）、SwiftPM 和 xcodegen；完整外部构建只能在具备这些工具的 macOS 环境完成。本轮未运行构建或安装。
- 本轮静态核对覆盖主包和诊断包的架构选择、daemon 路径令牌、维护脚本、Core 中文资源的 source/framework/deb 门禁。包内容与实机行为仍须外部构建验证。
- 改动后的维护脚本可用 `sh -n` 做语法检查；Python 源文件可用 `ast.parse` 静态检查。已有的维护脚本和打包检查位于 `tests/packaging/` 与 `scripts/check-package.sh`。设备行为只有在安装并实际验证后才能确认；未经明确授权，不安装、不 respring。

## 交付状态

路径替换、目标架构宏、主包与诊断包的安全生命周期调整以及 Core 本地化补丁准备均已写入工作树。构建、包内内容验证、安装后行为和设备运行效果尚未验证。