# AirQuick — RootHide 适配与简体中文实验分支

> 本仓库基于 [yyyywaiwai/AirQuickTweak](https://github.com/yyyywaiwai/AirQuickTweak)，保留原作者署名、提交历史及 AGPL-3.0-only 许可证。2026-12-20 的修改包括简体中文界面与 Core 提示、rootless/roothide 运行路径适配、安全维护脚本和独立诊断包双目标配置。
>
> **当前为实验性源码，尚未通过本分支的完整编译或实机验证，不是稳定发行版。** Actions 仅执行编译检查，不制作、上传或发布 `.deb`，也不创建 GitHub Release。下文上游设备验证记录不代表本分支已经验证；本分支尚未提供安装包。

简体中文 | [日本語](README.ja.md)

AirQuick 是一款适用于 rootless 或 RootHide 越狱设备的 tweak。它把 Android 设备上的 Quick Share 接入 iOS 原生“隔空投送”界面，使 iPhone 与 Android 可以互相发送和接收文件，也保留与 Apple 设备之间原有的 AirDrop。它注入 `sharingd` 和 `AirDrop`，不会给共享界面增加按钮或新页面。

传输、文件保存位置、系统界面行为和设备稳定性仍有未解决的问题。安装前请备份数据，并确认自己知道如何移除此软件包。

<img src="havoc/en-US/01-send.png" alt="从隔空投送界面向 Android 发送文件" width="46%"> <img src="havoc/en-US/02-receive.png" alt="在隔空投送提示中接受 Android 发来的文件" width="46%">

## 功能

- 在系统隔空投送列表中显示附近的 Android 设备。
- 通过系统隔空投送确认提示接收 Android 发来的内容。只有把隔空投送接收范围设为“所有人”时，Quick Share 接收才会开启。
- 在系统隔空投送进度界面显示传输进度。
- 文件数据优先通过 Wi-Fi 传输：Android 设备可在同一局域网内访问时使用该局域网；否则先通过 BLE 建立连接，再切换到 Android 为本次传输创建的 Wi-Fi 网络，因此不要求两台设备预先处于同一局域网（0.1.2 起支持；0.1.5 起优先尝试 5 GHz 信道）。
- 可单独设置 Quick Share 使用的设备名称。
- 可选关闭“所有人”接收范围的 10 分钟自动限制。

## 工作方式

AirQuick 不添加独立应用或页面。附近支持 Quick Share 的 Android 设备会像 AirDrop 设备一样出现在系统界面中；选择 Android 设备后，AirQuick 在同一界面背后使用 Quick Share 协议传输。反向接收时，只有隔空投送接收范围为“所有人”期间，iPhone 才会对 Quick Share 可见；收到的请求会显示在系统隔空投送确认提示中。与 Apple 设备之间的传输仍由 AirDrop 原样处理。

以下说明依据源代码。只有[兼容性](#兼容性)中列出的配置有实机验证记录。

### 组件所在位置

```mermaid
flowchart TB
    subgraph SETTINGS["设置应用"]
        PREFS["AirQuickPrefs.bundle<br/>通过 PreferenceLoader 打开"]
    end
    FILTER["AirQuick.plist<br/>MobileSubstrate 过滤器"]
    BLEPERM["AirQuickBLEPermission<br/>仅 iOS 15 安装时运行"]
    subgraph SHARINGD["sharingd（负责 AirDrop 的 iOS 系统守护进程）"]
        T1["AirQuick.dylib"]
        C1["AirQuickCore.framework"]
        T1 -- "调用" --> C1
    end
    subgraph AIRDROP["AirDrop（显示专用隔空投送页面的扩展）"]
        T2["AirQuick.dylib"]
        C2["AirQuickCore.framework"]
        MP["AirQuickModernProgress18.dylib<br/>AirQuickModernProgress27.dylib<br/>仅在需要时加载"]
        T2 -- "调用" --> C2
        T2 -- "调用" --> MP
    end
    ANDROID["Android 设备<br/>Quick Share"]
    HELPER["AirQuickWiFiHelper<br/>以 root 身份运行的 LaunchDaemon"]
    WIFI["iPhone 的 Wi-Fi"]
    PREFS -- "保存设置并发送变更通知" --> SHARINGD
    FILTER -. "将 AirQuick.dylib 注入" .-> SHARINGD
    FILTER -. "将 AirQuick.dylib 注入" .-> AIRDROP
    BLEPERM -. "缺少时补充 Bluetooth 权限记录" .-> AIRDROP
    SHARINGD -- "本地 UNIX 套接字" --> HELPER
    AIRDROP -- "本地 UNIX 套接字" --> HELPER
    HELPER -- "加入传输 Wi-Fi，结束后恢复原网络" --> WIFI
    SHARINGD <-- "Quick Share（BLE / Wi-Fi）" ----> ANDROID
    AIRDROP <-- "Quick Share（BLE / Wi-Fi）" ----> ANDROID
```

软件包包含以下组件：

- `AirQuick.dylib` 是 tweak 主体；`AirQuick.plist` 是 MobileSubstrate 过滤器，仅选择 `sharingd` 和 `AirDrop`。
- `sharingd` 负责在共享列表中加入 Android 候选、启动发送，并处理接收。它约每 2 秒读取一次隔空投送接收范围；仅当范围为“所有人”时才开启接收。解除 10 分钟限制的选项也在此进程生效（`Sources/AirQuickTweak/Tweak.x`、`AQLifecycle.x`、`AQReceiving.x`、`AQEveryoneTimeout.xm`）。
- `AirDrop` 是显示专用隔空投送页面的系统扩展。tweak 在此进程中添加候选、启动发送并更新进度；旧页面和新页面分别由 `AQBrowser.x` 与 `AQModern*.x*` 处理。
- `AirQuickCore.framework` 负责 Quick Share 设备发现、连接和数据传输，由 [AirQuickCore](https://github.com/yyyywaiwai/AirQuickCore) 构建。
- `AirQuickModernProgress18.dylib` 与 `AirQuickModernProgress27.dylib` 为 iOS 18 和 iOS 27 的隔空投送页面绘制进度。它们只在对应页面出现时加载，仅适用于分析过的系统版本 iOS 18.0 22A3354 和 iOS 27.0 24A437，尚无实机验证。无法使用原生进度通道时，状态会显示在候选名称中。
- `AirQuickWiFiHelper` 是以 root 身份运行的 LaunchDaemon，也是唯一会切换 Wi-Fi 连接的组件。tweak 通过仅在本机使用的 UNIX 套接字联系它，详见[辅助程序的安全措施](#辅助程序的安全措施)。
- `AirQuickPrefs.bundle` 提供“设置”页面；PreferenceLoader 负责打开它，tweak 读取页面保存的值。
- `AirQuickBLEPermission` 仅在 iOS 15 安装时运行。iOS 15 上，AirDrop 扩展没有 Bluetooth 权限记录时，tweak 的 BLE 扫描不会启动；安装程序只在该记录不存在时补充它，详见[安装](#安装)。

### 向 Android 发送

1. 打开系统共享表单或专用隔空投送页面。
2. 页面打开时，AirQuick 开始查找 Quick Share 设备，并把发现的 Android 设备加入系统列表。
3. 选择 Android 候选后，AirQuick 将共享内容交给 AirQuickCore，并通过 UKEY2 执行密钥交换。
4. 两台设备会得到相同的 4 位确认码。核对确认码和共享内容后，在 Android 设备上接受。
5. 数据通过可用的网络路径传输，系统进度界面显示传输状态。

AirQuick 只处理自己添加的候选；点按 Apple 设备仍走原有 AirDrop 代码。确认码由 Quick Share 使用的 UKEY2 密钥交换产生；iPhone 上它会随 Android 设备名称显示，有些页面将它标为 `PIN`。如果页面不支持系统进度更新，状态会显示为候选名称的文字。

### 从 Android 接收

1. 将 iPhone 的隔空投送接收范围设为“所有人”。
2. Android 用户在 Quick Share 中选择 iPhone，并发起连接和 UKEY2 密钥交换。
3. 系统隔空投送显示发送者、确认码和待接收内容。
4. 核对确认码和内容，并在系统提示中点按“接受”。AirQuick 只在系统返回有效保存目录后才接受 Android 端的请求。
5. 文件写入系统提供的目录，之后由系统隔空投送完成接收。

接收范围设为“关闭”或“仅限联系人”时，AirQuick 会停止接收。AirQuick 没有实现 Quick Share 联系人验证，所以不会在“仅限联系人”时让 iPhone 对 Quick Share 可见。无效文件名、文件大小或保存目录会导致请求在接受前被拒绝。确认提示中的发送者名称格式为 `<设备名> (PIN: 1234)`。iPhone 12 mini（iOS 17.0）的记录显示，文件保存在 iCloud Drive 的 Downloads 文件夹，单张照片则导入“照片”。

### 网络路径

```mermaid
flowchart TD
    START["已发现 Quick Share 设备，需要建立连接"]
    Q1{"Android 设备能否通过双方所在的局域网访问？"}
    LAN["通过 Wi-Fi 局域网传输"]
    BLE["先通过 BLE 建立连接"]
    Q2{"AirQuick 能否联系 Wi-Fi 辅助程序？"}
    STAY["继续使用 BLE（速度较慢）"]
    ASK["请 Android 创建传输用 Wi-Fi 网络"]
    JOIN["辅助程序查找并加入 WPA 网络"]
    Q3{"是否在时限内加入？"}
    FAIL["本次尝试结束，请重新选择设备"]
    DATA["通过传输用 Wi-Fi 发送数据"]
    RESTORE["结束后恢复原网络并移除临时网络项"]
    START --> Q1
    Q1 -- "是" --> LAN
    Q1 -- "否" --> BLE
    BLE --> Q2
    Q2 -- "否" --> STAY
    Q2 -- "是" --> ASK
    ASK --> JOIN
    JOIN --> Q3
    Q3 -- "否" --> FAIL
    Q3 -- "是" --> DATA
    DATA --> RESTORE
```

设备通过 BLE（Bluetooth Low Energy，低功耗蓝牙）发现彼此；若处于同一局域网，也会通过局域网发现。局域网可达时，数据直接通过该局域网传输。否则连接从 BLE 开始，Android 会创建临时 Wi-Fi 网络供此次传输使用，数据直接发往 Android，不经过互联网中继。Nearby Connections 将运行中的连接切换到更快链路称为 bandwidth upgrade（带宽升级）。

自 0.1.5 起，AirQuick 会先向 Android 提供 iPhone 可加入的 5 GHz Wi-Fi 信道，再提供 2.4 GHz 信道；最终信道由 Android 决定，因此仍可能使用 2.4 GHz。使用临时传输网络期间，iPhone 会断开原 Wi-Fi；传输结束、失败或取消后，辅助程序会尝试恢复原网络，若此前未连接 Wi-Fi，则保持未连接。该恢复行为已在 iPhone 12 mini（iOS 17.0）记录中确认；辅助程序使用 iOS 私有 Wi-Fi 接口，其他 iOS 版本和越狱环境仍需各自验证。

辅助程序最多查找传输网络 15 秒，再等待最多 25 秒加入。超时后需要重新选择设备。若 tweak 无法联系辅助程序，Android 端只会获得 BLE 通道，传输速度会明显降低。

### 与普通 AirDrop 共存

AirQuick 只扩展系统行为：Apple 设备仍在原列表中，只有 AirQuick 添加的候选才交给 Quick Share，其他点按和 Apple 设备接收都保持原样。Quick Share 接收在 `sharingd` 中并行运行，并使用同一个系统确认提示。

iPhone 12 mini（iOS 17.0）的记录中，Mac 与 Android 设备同时出现在同一列表，未增加额外按钮，小型测试文件可在四个方向传输。连续向两个设备发送也在两种顺序下成功。一个传输尚未结束时再启动 Quick Share 传输尚未验证，建议等待当前传输结束后再开始下一次。

### 解除 10 分钟限制

系统的 10 分钟期限会把隔空投送接收范围从“所有人”切换回“仅限联系人”。打开“解除 10 分钟限制”后，AirQuick 只阻止 `sharingd` 中的这次自动切换，并取消尚未触发的期限计时器。它不会替用户选择“所有人”或改写接收范围；手动改为“关闭”或“仅限联系人”仍按系统流程生效。

关闭该选项后，期限管理交回 iOS，并从最初选择“所有人”的时间继续计时。如果 10 分钟已过，接收范围会立即回到“仅限联系人”。系统设置中的原有标签不会改变。该选项延长设备可被发现的时间，不会跳过接收确认。若系统中找不到 AirQuick 预期的期限处理方法，tweak 不会安装对应 hook，系统行为保持原样。iPhone 12 mini（iOS 17.0）的记录确认，开启后“所有人”可保持超过 11 分钟，关闭后限制会恢复。

### 辅助程序的安全措施

`AirQuickWiFiHelper` 以 root 身份运行，因此其功能受到严格限制：

- 只监听本地 UNIX 套接字，不打开网络端口。每个连接都会验证调用者的用户 ID 和内核报告的可执行文件路径，只接受 `sharingd` 和 `AirDrop` 扩展；tweak 发送 Wi-Fi 密码前也会检查套接字是否由 root 所有。
- 请求只包含网络名称（SSID）、密码和可选频率；会检查类型、长度与字符，不接受命令或文件路径。
- 只加入 WPA 保护的网络，拒绝开放网络。如果 iPhone 已保存同名网络，则拒绝覆盖。
- 只在套接字连接期间停留在传输网络。传输结束、失败、取消或请求进程退出后，会恢复先前网络，并只删除自己添加的临时网络项。
- 日志不会记录网络名称、密码或文件内容。

## 兼容性

- 需要支持向 `sharingd` 和 `AirDrop` 注入 tweak 的 rootless 或 RootHide 越狱环境。
- iOS 15.0 或更高版本，arm64 或 arm64e。
- 软件包依赖 `mobilesubstrate`（Substrate 兼容 hook 库）、`preferenceloader` 和 `ldid`。

RootHide 版尚无实机验证。已验证的 rootless 设备为 iPhone 12 mini（iOS 17.0）与 iPhone 6s（iOS 15.8.8）。iOS 16、18、26 和 27 设备上的发送与接收尚未验证。

## 安装

可将 `https://repo.yyyywaiwai.com/` 添加到 Sileo 或 Zebra，再从软件包源安装；后续更新由软件包管理器提供。

- 在设备上打开 [repo.yyyywaiwai.com](https://repo.yyyywaiwai.com/)，点按“添加到 Sileo”。使用 Zebra 时，点按旁边的下拉菜单并选择“添加到 Zebra”。
- 也可在 Sileo 或 Zebra 的“软件源”页面点按“+”，输入 `https://repo.yyyywaiwai.com/`。

从 [Releases](https://github.com/yyyywaiwai/AirQuickTweak/releases) 手动安装时，应根据设备上 `dpkg --print-architecture` 的输出选择 DEB，而不是按 CPU 型号选择：

- rootless：`com.yyyywaiwai.airquick_<version>_iphoneos-arm64.deb`
- RootHide：`com.yyyywaiwai.airquick_<version>_iphoneos-arm64e.deb`

安装或更新只会重新注册 AirQuick 自己的 Wi-Fi helper 守护进程，不会终止 `sharingd`、`AirDrop` 或重启设备。更新后的 tweak 会在系统相关进程下次自然启动时载入；请等待其自然重启后再验证新版本。iOS 15 上，安装程序只在 AirDrop 扩展缺少 Bluetooth 权限记录时添加；已有设置不会被覆盖，本软件包添加的记录在未被更改时会于卸载或降级时撤销。旧版 `dev.airquick` 会依据 `Conflicts` / `Replaces` 关系被替换。

版本变更见[变更记录](CHANGELOG.md)（[日本語](CHANGELOG.ja.md)）。

## 使用方法

- **与 Apple 设备互传：**照常使用系统 AirDrop。
- **iPhone → Android：**在 Android 上打开 Quick Share 接收页面，在 iOS 共享界面中选择 Android 设备；核对 4 位确认码和共享内容后，在 Android 上接受。
- **Android → iPhone：**把隔空投送接收范围设为“所有人（10 分钟）”，在 Android Quick Share 中选择 iPhone；核对确认码和内容后，在 iPhone 系统提示中接受。

## 设置

打开“设置”→“AirQuick”。设置页默认使用简体中文。

- **解除 10 分钟限制**（默认关闭）：打开后，“所有人”不会在 10 分钟后自动关闭。该开关不会替用户切换接收范围；手动切换为“关闭”或“仅限联系人”仍然有效。关闭本选项后，系统从原先选择“所有人”的时间继续计时。**启用期间，附近设备可持续发现 iPhone，直到手动更改接收范围。**
- **Quick Share 设备名称：**只影响 Quick Share 使用的名称，不会改动 AirDrop 或系统设备名称。最多 100 个 UTF-8 字节，不能含控制字符；留空或名称无效时使用系统设备名称。没有传输时应用更改。
- **许可证：**位于页面底部，包含 AirQuick 的 AGPLv3 许可证和第三方声明。文件安装在 `<jbroot>/usr/share/doc/com.yyyywaiwai.airquick/`，也可在“设置”→“AirQuick”→“许可证”中查看。

## 限制

- 只有接收范围为“所有人”时才能接收 Quick Share；不支持“仅限联系人”接收。
- Quick Share 文本和 URL 分享上限为 4 MiB UTF-8 数据。
- 单次发送文件总量上限为 4 GiB，设备至少保留 64 MiB 可用空间；从共享来源应用读取项目最长等待 30 秒。
- 接收文件保存到系统 AirDrop 提供的目录；没有有效目录时拒绝接收。
- 可在“文件”应用中选择文件夹，再点按“共享”→“AirDrop”并选择 Android 设备。会保留子文件夹结构，但跳过隐藏文件和空目录。iPhone 12 mini（iOS 17.0）与 Android 间的双向文件夹传输已验证，包括不同子目录内的同名文件。
- 视频、联系人、Live Photo、混合类型分享以及其他应用的文件提供器尚未验证。

## 问题报告

可根据[诊断说明](diagnostics/README.md)另行构建 **AirQuick Diagnostics**（`com.yyyywaiwai.airquick.diagnostics`）。本分支已配置 rootless / roothide 两个目标，但尚无已验证的诊断安装包：

1. 打开主屏幕上的 **AirQuick Diagnostics**，点按“开始诊断”→“开始记录”。每次开始会覆盖设备上旧日志；若要保留，请先分享。
2. 离开应用，在系统隔空投送界面重现问题。可分别尝试 Android → iPhone 与 iPhone → Android，并等待操作完成。
3. 返回应用，点按“停止并分享”，将单个 JSONL 文件附加到 [GitHub Issue](https://github.com/yyyywaiwai/AirQuickTweak/issues)，并说明尝试的方向、时间，以及另一台设备是否实际保存文件。

无需电脑。每次最多记录 10 分钟或 8 MiB。日志不会保存原始系统日志、设备名称、UUID、MAC 地址、PIN、文件名或文件内容。详见[诊断说明](diagnostics/README.md)。

## 卸载

在软件包管理器中移除 `com.yyyywaiwai.airquick`，或通过 SSH 运行 `./scripts/uninstall.sh`。请在没有传输时操作；已接收文件不会删除。

## 从源码构建

需要 macOS、包含 iPhoneOS SDK 的 Xcode、XcodeGen、Theos（默认路径 `$HOME/theos`，可用 `THEOS` 覆盖）、`ldid`、`dpkg-deb`，以及可访问 SwiftPM 和固定版 Google Nearby 源码的网络连接。

```sh
git clone --recursive https://github.com/xyzl1789/AirQuick-roothide-zh.git
cd AirQuick-roothide-zh
./scripts/build-package.sh
```

脚本会准备并验证固定版本的 Nearby 源码、构建核心 framework 与 tweak，并检查 `.deb`。如有 `gmake` 会优先使用，也可通过 `AQ_MAKE` 指定。软件包路径记录在 `.theos/last_package`。

默认构建 rootless。构建 RootHide 版时，应准备含子模块的 [RootHide Theos](https://github.com/roothide/theos)，然后运行：

```sh
THEOS="$HOME/roothide-theos" THEOS_PACKAGE_SCHEME=roothide AQ_REUSE_CORE=1 ./scripts/build-package.sh
```

通过 USB SSH 安装时，可在另一个终端启动 `iproxy`：

```sh
iproxy --source 127.0.0.1 --udid <UDID> 2222:22
./scripts/install.sh "$(cat .theos/last_package)"
```

连接参数 `SSH_HOST` / `SSH_PORT` / `SSH_USER` 可覆盖默认值 `127.0.0.1` / `2222` / `root`。其他入口：`./scripts/build-diagnostics.sh` 构建诊断包，`./scripts/test.sh` 运行主机测试，`./AirQuickCore/scripts/test.sh` 运行通信核心测试。

## 相关项目

- [AirQuickCore](https://github.com/yyyywaiwai/AirQuickCore)：共享的 Quick Share 通信核心，本仓库通过 `AirQuickCore` 子模块使用。
- [AirQuickApp](https://github.com/yyyywaiwai/AirQuickApp)：适用于未越狱 iOS 的独立应用，使用相同的通信核心。
- [AirQuick-research](https://github.com/yyyywaiwai/AirQuick-research)：研究记录和设备验证报告。

## 许可证

AirQuickTweak 原创部分采用 [GNU Affero 通用公共许可证第 3 版（AGPL-3.0-only）](LICENSE)。第三方代码和资源继续遵循各自许可证。许可证原文保持不变。

详见 [THIRD_PARTY_NOTICES.md](https://github.com/yyyywaiwai/AirQuickCore/blob/main/THIRD_PARTY_NOTICES.md)。二进制包将许可证文件安装在 `<jbroot>/usr/share/doc/com.yyyywaiwai.airquick/`，也可在“设置”→“AirQuick”→“许可证”中查看。Quick Share 和 AirDrop 是各自所有者的商标；本项目与 Google 或 Apple 均无关联。
