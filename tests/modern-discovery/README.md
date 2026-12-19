# C 浏览结果与 Swift `NWBrowser` 测试桩

该测试在独立的 iOS 17 arm64e 进程中运行。ElleKit 的 `MSHookFunction` 捕获 `_aqfixture._tcp` 公共 `NWBrowser` 的 C handler，并把独立创建的 Bonjour endpoint 与 TXT 作为新增事件传入。Swift handler 会检查 endpoint 名称、service type、TXT 和新增差异；随后从创建的 C result 重新取得 endpoint 并检查 device ID。此测试不会 hook 设备 UI 或 AirDrop 进程。

```sh
./tests/modern-discovery/build.sh
```

运行时需要越狱环境中的 `/var/jb/usr/lib/libsubstrate.dylib`。输出文件为 `.build/modern-discovery/aq-browser-fixture`。测试结果和实机范围见 `docs/notes/modern-discovery.md`。

此测试调用的 private C 函数依据 iOS 17.0 实机反汇编和独立测试；不代表公开 API，也不代表其他系统版本兼容。Bonjour endpoint 不是 name/model 私有 setter 接受的 application-service 类型，因此不会调用这些 setter。本测试不验证原生 AirDrop 候选展示、选择、传输或移除事件。

## application-service endpoint 独立实机测试

```sh
./tests/modern-discovery/build-app-endpoint-fixture.sh
```

生成独立输出 `.build/modern-discovery-appfixture/aq-app-endpoint-fixture`。脚本不会签名、启动或传输。测试把另行创建的 application-service endpoint C result 传给与原 fixture 相同的自建 Bonjour browser handler；不使用真实 `.applicationService("airdrop")` browser 或 AirDrop 进程。

检查项包括独立 endpoint 的 16 字节 service UUID、设备名称和型号、endpoint 的 `deviceRelationship=2`、result 的 `fixture=result` 等 C 读取结果，以及 Swift 的 `.opaque`、`endpoint.txtRecord`、result metadata 和 added change。iOS 17 的 `NWEndpoint.init(nw:)` 指令显示：endpoint 包含 TXT 时，会先进入与 opaque 相当的处理路径，再判断 endpoint 类型。该独立 fixture 已在 iOS 17.0 21A329 上确认 endpoint / TXT / UUID / added 均通过，退出码为 0（`research/evidence/modern-app-endpoint-ownership-sh-20261031.txt`）。这不是原生 AirDrop UI 的验证。

private 函数的参数形式是依据 iOS 17.0 二进制指令提出的候选。常规模式不会释放 private 返回值对应的原始引用；只有显式指定 `AQ_FIXTURE_RELEASE_PRIVATE_CREATE=1` 时才运行释放试验。对公共 endpoint 对照和两种 private creator，测试在 autorelease pool 结束后依次释放额外 retain 与 create 原始引用，并观察 weak 引用消失。该结果结合静态分析支持 21A329 正常路径上的 +1 引用计数，但不保证其他 OS ABI。测试不检查签名指针、native browser queue、多 callback、变更/删除/取消竞态、UI 绘制或发送。优先检查设备状态；是否允许实机执行应另行判断。

静态引用计数依据：iOS 17 Network image SHA-256 `25d1c176490bba657293c71710d932989917a2b36f82abb36839c90cef365edf` 中，`nw_browse_result_create` 通过 `_objc_storeStrong`（`0x1883f03a4–0x1883f03ac`）持有输入 endpoint，`nw_endpoint_set_txt_record` 通过 `_objc_storeStrong`（`0x18849e638–0x18849e640`）持有 TXT object。fixture 的 weak 生命周期检查也支持该 binary 中 private creator 的 +1。当前 SDK header 将公开的 `nw_endpoint_copy_txt_record`、`nw_browse_result_copy_endpoint`、`nw_browse_result_copy_txt_record_object` 和 `nw_txt_record_create_dictionary` 标为 `NW_RETURNS_RETAINED`。

## C browser bridge 主机模拟

```sh
./tests/modern-discovery/test-native-mock.sh
```

`AQModernDiscovery.x` 没有 constructor，在显式调用前不会注册 hook。安装函数会验证目标进程、21A329、已知的 AirDrop / Network / DeviceDiscoveryUI image UUID 和所需 symbol；selection-ready 默认是 NO。受管理的 `applicationService("airdrop")` browser 的原生 result 会一直被拦截到进程结束，只有合成 result 会传给已保存的原 handler。非目标 browser 的原生 callback 和 state callback 原样放行。安装必须在 browser 创建前进行，恢复原状态需要重启 AirDrop 进程。

主机模拟检查非目标 browser 透传、目标原生 result 持续拦截、原 handler 生命周期、ready / waiting、两个 browser 共享发现、合成 add/change/remove、generation 不匹配、callback 期间取消、UUID lookup / tombstone、同名设备 PIN，以及广告消失期间 PIN 展示和设备重新出现时不重新激活。设备消失且所有 browser 停止后，同一 device ID 再次出现时会分配新 UUID，旧 UUID 保持 unavailable。每个进程最多保留 2048 个 tombstone；达到上限后不再添加新候选。

为让同一 UUID 的显示名称变化能被检测，合成 result 的 TXT 会附加每个 browser 单调递增的 `aqRevision`；endpoint 自身的 TXT 不变。21A329 的 `nw_browse_result_get_changes`（Network `0x1883f1f80–0x1883f2110`）比较 interface 和 result TXT，不比较 endpoint 名称。TXT 差异能否设置 change flag 属于静态推断；真实 Swift callback 和 AirDrop UI 是否显示新名称尚未验证。mock 只检查 revision 变化和 TXT 所在位置。

**尚未完成或启用的部分：** 根据独立 fixture 在 21A329 上的 +1 证据，private creator 已使用 retained 类型声明，但尚未连接真实 AirDrop browser。主机模拟也检查 builder 正常路径和 TXT 设置失败时的释放。合成 callback 在以 native queue 为目标的串行队列中排序，但主机模拟不覆盖原生与合成 callback 的并发顺序或 queue identity、并发取消竞态、部分 hook 失败、区分 descriptor 相同的其他 browser、native UI、真实选择或真实发送。selection-ready 在选择 gate 和安全发送流程齐备前不会设为 YES。

## 实机启动路径

构建脚本不会部署文件、执行程序或改动 trustcache。iOS 17.0 实机记录显示，同一个已签名 arm64e C marker 在 `/tmp` 中退出码为 137；放在 `/var/jb/usr/local/libexec/AirQuickFixture/` 时，constructor 和 main 均执行到并以退出码 0 结束。这只是对照观察，不能证明失败根因，也不能证明 application-service fixture 正常工作。如需实机测试，应优先使用该 rootless 专用目录，并单独记录执行、签名和 trust 操作及结果。

### 引用计数试验复现注意事项

`research/evidence/modern-app-endpoint-ownership-sh-20261031.txt` 记录了仅将专用测试进程自身 PID 标记为 debugged 后，三种 weak 引用消失、C result → Swift `.opaque`、UUID、分别设置 endpoint 与 result TXT、added change，以及退出码 0。之前 zsh 的 `fixture_exit=145` 是等待停止状态子进程时的观测，不应当作最终失败码；之后通过 `sh` wrapper 确认退出码为 0。

复现时只操作专用测试进程和它持有的文件；确认进程状态与 PID 后，只将该 PID 设为 `proc_set_debugged` 目标。若确实需要 trust，只处理该二进制的 CDHash，不要清空整个 trustcache。试验结束时只终止所属进程、只删除所属路径。新增的 CDHash 可能保留，应记录下来；不要清除已有 trustcache。构建脚本本身不会执行这些操作。private 引用释放结论只针对目标 ABI 的有限验证，不可推广到任意 OS 或产品进程。

## 专用页面 decoration enum / PAC fixture

```sh
./tests/modern-discovery/test-decoration.sh
./tests/modern-discovery/build-device-decoration-fixture.sh /absolute/path/to/decoration-fixture
```

第一个脚本运行主机模拟、resilient Swift 模拟 dylib 和 iOS 17 arm64e 独立编译。第二个脚本只生成供独立进程使用的未签名 arm64e 可执行文件，不会部署、签名、启动或操作 trustcache。省略输出路径时会生成到临时目录。

实机 fixture 会核对 DeviceDiscoveryUI 的特定 UUID，并测试 `waiting`、`sending(0.25)`、`sent`、`cancelled`、`failed("", nil)` 五种 enum 构造、tag / payload 和通过 value witness 释放的过程；不会调用 native picker 或 `decorate`。iOS 17.0 21A329 的独立进程试验记录确认五种情况和退出码 0（`research/evidence/modern-decoration-device-enum-20261031.txt`）；证据和限制见 [native integration](https://github.com/yyyywaiwai/AirQuick-research/blob/main/docs/notes/native-integration.md#专用页面-decoration-独立-enum-fixtureios-170-21a329)。Swift mock 与该 enum fixture 均不验证真实 UI、进度单位、PIN、发送或取消。

reservation / PIN API 只能在 main queue 调用。连接前预留可用 UUID、device ID 和 transfer ID；同一次传输即使广告消失后仍可写入 PIN。只接受 4 位 ASCII PIN；nil 仅能释放相同 transfer ID 的 reservation，其他 transfer ID 不能覆盖它。最后一个 browser 停止或 selection-ready 变为 NO 时会释放全部 reservation。实机 UI 中 PIN 是否足够清晰尚未验证。日志只输出生命周期状态和数量，不记录 PIN 或设备 ID。
