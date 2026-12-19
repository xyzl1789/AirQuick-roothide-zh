# AirQuickCore 简体中文集成

本目录为 AirQuickCore 固定源码提交 `f3392323a2dd6b22b4d3e4a4f4995617486ed374` 准备了可重复应用的简体中文集成补丁。该核心没有独立语义版本号，因此以固定提交号作为源码版本；归档 SHA-256 为 `b54774be882a45a60efb7e43d8b4eb6426a900a252449ddef9a241154f29af30`。

- `AirQuickCore-zh-Hans.patch`：更新 `AQNearbyBridge.swift` 的用户错误输出，并把简体中文资源目录加入 framework 工程。
- `AirQuickCore-zh-Hans.strings`：稳定诊断类别码到简体中文提示的映射。协议字段、错误分类码和传输实现不变。
- `scripts/prepare-core-localization.py`：核对归档哈希和提交目录，先执行 `git apply --check`，再应用补丁、放入字符串表并审计所有错误码的覆盖情况。

先用 `python3 scripts/prepare-core-localization.py <归档> <新输出目录>` 生成本地化源码副本。`scripts/build-package.sh` 默认读取 `tmp/airquickcore/source.zip`（可用 `AQ_CORE_ARCHIVE` 改路径），自动生成并校验该副本；也可显式指定经过校验的 `AQ_CORE_SOURCE_DIR`。

```sh
AQ_CORE_SOURCE_DIR=tmp/airquickcore/integrated-f3392323a2dd6b22b4d3e4a4f4995617486ed374 \
  ./scripts/build-package.sh
```

构建入口会验证固定提交和补丁状态，从该源码副本编译 framework，将字符串表按 `zh-Hans.lproj` 层级复制到 framework 与最终包，并检查内容和构建收据；不会把未本地化 Core 静默打包。rootless / roothide 目标由同一打包流程分别选择。当前设备不具备完整构建环境，因此相关中文包尚未生成或验证。

脚本只在指定的新目录生成一份已打补丁的源码副本，不改 AirQuickCore 子模块指针，也不覆盖已有目录或原始归档。它会写入 `Sources/AirQuickCore/Resources/zh-Hans.lproj/AirQuickCore.strings`，并生成含提交号、归档哈希与 Strings 审计结果的 manifest。

核心桥接明确选择 `zh-Hans.lproj`，不依赖设备当前首选语言。内部 `print`/`os_log` 仍保留诊断用途；传给传输事件的用户提示通过稳定类别码映射成中文。构建入口会把字符串表嵌入 framework 并在源码、framework 与最终 deb 阶段校验。
