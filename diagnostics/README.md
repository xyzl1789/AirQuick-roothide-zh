# AirQuick Diagnostics 0.2.5 — 无需电脑的诊断工具

诊断 deb 包含状态记录 tweak、设备端日志收集服务，以及主屏幕应用 **AirQuick Diagnostics**。**无需电脑、USB、Python 或 SSH，即可在 iPhone 上完成记录与分享。** 仍需另行安装 AirQuick 主软件，本包不包含 AirQuick 本体。

## 使用方法

- 支持 **rootless 与 roothide**，iOS 15.0 或更高版本。rootless 包适用于 arm64 / arm64e；roothide 包仅含 arm64e。包名分别以 `iphoneos-arm64.deb` 和 `iphoneos-arm64e.deb` 结尾。
1. 从 Sileo、Zebra、Filza 等工具安装与 bootstrap 匹配的 `com.yyyywaiwai.airquick.diagnostics` 软件包。
2. 打开主屏幕上的 **AirQuick Diagnostics**，点按“开始诊断”→“开始记录”。开始记录会覆盖设备上的旧日志；如需保留，请先分享。
3. 离开应用，在系统隔空投送界面重现问题。建议在接收范围设为 Everyone 时，先尝试 Android → iPhone，再尝试 iPhone → Android，并等待操作完成。常规诊断状态每 15 秒记录一次；应用启动和接收确认请求到达时会额外进行轻量观察。
4. 返回应用，点按“停止并分享”。在共享表单中选择 GitHub Issue，或选择“存储到‘文件’”；只分享生成的 **一个 JSONL 文件**。

不需要获取 Android 侧日志，也不需要 Apple Developer Team。诊断工具不会改动系统隔空投送页面的外观或按钮，诊断操作都在独立应用中完成。

安装、更新或删除诊断包时只会注册或停止诊断包自己的日志服务，不会结束 `sharingd`、`AirDrop`、诊断应用或重启设备。更新注入状态需等相关系统进程自然重启；正在进行的分享不会因包脚本被主动中断。

## 记录内容

- 设备型号标识、OS 和 build、运行架构，以及是否存在 rootless 布局。
- AirQuick 与诊断包的版本和安装状态、Core / tweak 的加载状态，以及磁盘文件的 SHA-256。
- 所需 class、method、参数类型、实现它的 library，以及 Combine / Network 符号是否存在。
- Everyone 设置的类型、值分类和读取结果；实际共享页面的 controller / navigation 类以及共享请求方法的类型。
- 现有通知中的候选设备数量、发送和接收所处阶段，以及已有的 `AQBLE-DIAG` 数值事件。
- iOS Bluetooth 日志中的连接结果、错误码和 ready 前断开。`4803` / `762` 会保留为数字，不会猜测其含义。
- 日志收集服务的启动、停止、错误、各类型事件数量和每条记录的 UTC 时间。

root 服务被动订阅 LoggingSupport activity stream，并在写盘前按允许列表过滤事件、字段和类型。**不会保存原始系统日志、设备名称、设备 UUID、MAC 地址、PIN、文件名或文件内容，也不会保存任意错误文本。** `session` 是每次诊断随机生成的值，不是设备标识符。`localToken` 是仅在进程内使用的短序号，与 PID 一起阅读；不同进程里的相同序号不会被关联。

诊断过程不会更改显示 private 值的全局设置，不会新启动扫描、广播、连接，也不会执行传输 accept / cancel。诊断 tweak 只注入 `sharingd` / `AirDrop`，不会注入 Bluetooth daemon。

## 保存位置与上限

- 每次记录最多 **10 分钟或 8 MiB**。达到上限时只会停止当前收集，不会自动开始下一次。
- 通常服务会等待用户点按开始；离开应用后 root 服务仍会继续记录。
- 原始日志：`/var/mobile/Library/Logs/AirQuickDiagnostics/current.jsonl`
- 状态文件：`/var/mobile/Library/Logs/AirQuickDiagnostics/status.json`
- 原始目录属主为 root:mobile，权限 0750；文件属主为 root:mobile，权限 0640。只有 root 服务写入。
- 分享前会先停止并等待 flush 完成，再把同一会话的固定副本以 0600 权限写入应用临时目录；不会直接分享仍在写入的原文件。
- 共享表单完成或取消时会删除副本。若应用被强制结束，副本可能留在应用临时目录。
- 服务会检查保存位置的链接、属主和文件类型，并拒绝符号链接。磁盘已满或读取被拒绝不算正常完成。

## 状态说明

应用会显示当前状态、已保存事件数，以及诊断 / BLE / Bluetooth / AirQuick 各类事件数。存在事件不代表发送或接收成功，也不代表 UI 兼容性已经验证。

- `streaming`：收集流已启动。如果诊断事件数为 0，请打开系统隔空投送界面并等待至少 15 秒。
- `stream_unavailable`：无法确认 private API / class / 类型。可分享本次采集到的错误状态。
- `stream_error` / `stream_stopped`：收集流异常结束；不要立即认定是对端故障。
- `no_events` / `stream_not_started`：没有事件或尚未确认启动，不会标记为成功。
- `time_limit` / `size_limit`：达到设置的时长或容量上限后停止。
- `terminated`：服务退出等原因造成中断。下次启动仍保留现有会话，使其可以分享。
- `package_status_unreadable` / `sha256=unavailable`：可能是读取权限等问题，不等同于未安装或文件不存在。

若开始或停止操作没有收到响应，应用最多等待 10 秒。设备上可能仍有旧状态文件，因此不会把状态不明的原文件当作已完成日志分享。无法读取原文件或会话不匹配时，可能只生成带原因说明的状态报告。

异常退出后恢复的事件数来自最近一次状态保存（通常最多比退出时间早约 2 秒），可能与日志尾部的实际行数不同。

## 移除与恢复

在 Sileo / Zebra 中仅移除 **AirQuick Diagnostics**（`com.yyyywaiwai.airquick.diagnostics`）。卸载会停止并取消注册专用日志服务和诊断应用，并使诊断 tweak 不再注入目标进程；不会改动 AirQuick 主软件、隔空投送接收设置或已接收文件。

为避免丢失调查数据，卸载时会保留原始日志目录。如确认不再需要，可在设备上的 Filza 等工具中仅删除 `/var/mobile/Library/Logs/AirQuickDiagnostics`。通过“存储到‘文件’”保存或分享出去的副本，需要在其保存位置另行删除。

## 实现依据与限制

- Activity stream 函数声明参考 [LLDB ActivityStreamSPI.h](https://github.com/llvm-mirror/lldb/blob/master/tools/debugserver/source/MacOSX/DarwinLog/ActivityStreamSPI.h)。不会直接读取 entry 结构体布局，而是使用系统提供的 `OSActivityEvent` factory。
- LoggingSupport wrapper 参考 [Antoine 的实现](https://github.com/NSAntoine/Antoine/tree/main/Antoine/Backend)。由于依赖 private API / entitlement，启动时会检查 class、selector 类型和 symbol。相关许可随 deb 的 doc 目录提供。
- 只记录 iOS 侧信息，不会补全被系统抑制或隐藏的日志，也无法获得 Android 侧断开原因。
- 不包含 rootful deb。rootless 目标为 arm64 / arm64e，roothide 目标为 arm64e；列出 iOS 15.0 及更高版本不代表每个系统版本都已实机验证。
- 即使诊断功能不改变传输行为，日志处理和状态读取仍会增加系统负载；调查结束后建议移除。

## 构建与检查

```sh
tests/diagnostics/test.sh
scripts/build-diagnostics.sh
```

host fixture 检查允许列表和敏感信息删除、设置和软件包解析、SHA-256、属主与链接拒绝、写入失败和容量上限、status 原子更新、共享会话匹配及不完整行处理。旧的 USB 采集脚本仍可选用，但不参与 0.2.1 起的设备端记录和分享流程。

0.2.0 曾收到报告者在 iPhone 8 / iOS 16.7.9 上完成日志读取与分享的记录。0.2.1 新增诊断的验证范围以验证记录为准；0.2.1 在 iPhone 8 / iOS 16.7.9 上的实机运行尚未验证。

## 诊断版本记录

### 0.2.5

保存 AirQuick 0.1.13 的发现和广播启动结果，字段为 `discovery result` / `advertising result`。`ok` 用 1 表示成功、0 表示失败；`code` 是数值错误码。借此区分“发现启动失败”和“发现已启动但没有候选设备”。不会记录设备名、PIN 或任意错误文本。

### 0.2.4

将传输通知中的进度保存为 `progressPermille`：取值为 0 到 1000 的整数，例如 850 表示 85%，1000 表示 100%。可对照记录时间与进度，检查后段进度停滞时通知如何变化。该字段只表示 AirQuick 收到的进度，不代表实测速度或对端已完成保存；不会因此额外保存 PIN、设备名或文件名。

### 0.2.3

- 通过 `fallbackInstalled` 记录 AirQuick 0.1.9 对常规接收 delegate 的 hook 是否安装，并把常规 delegate 的 class、接受和取消方法加入 runtime snapshot。
- `receive queue-entry` 用数值记录用户接受状态 `accepted`、保存位置是否就绪 `askReady`、是否已回复通信层 `responded`，以及保存位置是否存在 `destinationPresent`。传输失败时也可以据此确认哪些确认条件尚未满足。

### 0.2.2

- 只保存固定类别的局域网接收结束原因和帧解析失败阶段。这些信息在先前版本的诊断中被丢弃，旧日志不会补上。
- 从 AirQuick 0.1.8 起，以 `p2p phase` 记录 P2P 阶段变化，以 `p2p failure` 记录失败位置。`phase` 含义：-1=建立会话前，0=加密确认，1=密钥确认结果，2=等待共享内容，3=等待接收确认，4=登记保存许可，5=接收并保存数据，6=等待对端结束，7=完成，8=失败。`site` 是对应构建中 `AQP2PTransport.swift` 的调用方行号，不应与其他版本的源代码行号比较。
- 仍不保存设备名、PIN、文件名、保存位置或任意错误文本。重现问题之前启动记录，可以检查确认前后的阶段。

### 0.2.1

- 将以数值 0 / 1 输出的存在性判断规范化为 JSON true / false，修复 `present` / `loaded` / `bridgePresent` 等字段保存时消失的问题；无法恢复旧日志已丢失的数据。
- 启动时异步进行轻量 runtime 观察，把文件哈希和设置读取延后，便于在短命的 AirDrop 进程退出前记录 class、method 和 symbol。
- 通过 `capability` 记录 UIKit lifecycle、Combine symbol、必要 Network symbols、controller 发送、legacy browser 和接收 API 条件，并附上具体 symbol / method 类型。
- 记录 ClassroomKit / ClassKit / Sharing / Network / Combine / UIKitCore 是否已加载，以便区分目标 class 不存在与候选 framework 尚未加载。不会保存任意镜像列表或路径，也不会主动加载 framework。
- `phase` 可为 `initial` / `periodic` / `consent`。收到接收确认通知时，即使普通 snapshot 的 1 秒抑制期尚未结束，也会重新检查 runtime 状态。数据反映队列执行时的状态，不保证与通知瞬间原子一致。
- 从已有日志中以数字和固定标签记录确认时的 class / metadata 判断、native UI 创建、manager / queue 是否存在、completion 结果，以及接收 UI 的 accept / cancel callback。
- 使用进程内 `t1` / `t2` 等 `localToken` 关联同一传输的现有通知，不保存原始 ID。对应表最多 128 项；下一条事件到达时会清理超过 600 秒未更新的项。传输结束后若同一 ID 重新开始，会分配新 token。没有 token 的行（例如容量超限）应视为无法关联。

**`capability` 只表示观察时刻的静态条件，不表示 hook 已成功或初始化实际走过哪个分支。** 条件全部满足时，尚未运行的 endpoint 往返测试或获取 hook original 仍可能失败。诊断不会主动运行这些流程，也不会额外加载 ClassKit 等 framework。
