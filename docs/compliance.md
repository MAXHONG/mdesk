# MDesk 客户端发布核对

更新于 2026 年 12 月 20 日。本分支是 MAXHONG 修改的非官方 RustDesk 1.5.5 客户端。保留版权与[AGPLv3](../LICENCE)声明。用户享有适用许可下的再分发权。当前核对结论为待完成，适用于本分支以后的构建，既有下载包没有被替换。

用户可以在桌面和移动端的“关于”中查看[隐私说明](../flutter/assets/mdesk_privacy.txt)、[使用与开源许可说明](../flutter/assets/mdesk_terms.txt)、[本地许可文本](../flutter/assets/mdesk_notices.txt)和对应客户端源码。隐私说明与使用说明是中国大陆个人开发者草案。服务运营者须另行显著提供实际运行版本的[服务端源码](https://github.com/MAXHONG/mdesk-server/blob/feature/mdesk-1.0/docs/operator.md)。客户端无法从对方的域名推断其程序版本。

## 第三方组件

[依赖清单](../compliance/dependencies.tsv)覆盖根 Cargo.lock、两个 Flutter 锁文件组合及列明的原生组件。Cargo 目标来自指定功能下的普通和构建依赖树，含构建期工具。仅出现在锁文件中的条目标为 `lock-only`。Flutter 列标出 SDK 版本，包含开发和传递依赖。行数包含多个版本和许可文件，不能当作实际装入二进制的库数。

| 组件 | 本分支处理 |
| --- | --- |
| [hbb_common 4aa4ed2](https://github.com/rustdesk/hbb_common/tree/4aa4ed26519b15ede45ca3fa5b955c687b4cd3ae) | 客户端和服务端均使用。未找到可单独证明这一提交授权范围的声明。保留原子模块和来源，列为待核实。不能用自己的署名补发许可 |
| [hwcodec ec38eba](https://github.com/rustdesk-org/hwcodec/tree/ec38ebaf2454269d4c5668a57e3813c6e5541be7) | MDesk 两个 Actions 构建流程不启用 hwcodec 或 vram，移除该配置下的 FFmpeg 和 MFX 构建请求。可选开发依赖仍在锁文件。软件编解码可能增加 CPU 负载，不能依赖硬件 H.264 或 H.265 支持 |
| [impersonate-system 2f42901](https://github.com/rustdesk-org/impersonate-system/tree/2f429010a5a10b1fe5eceb553c6672fd53d20167) | 保留为可选开发依赖，默认不编译。Windows 便携版不启动需要切换至 SYSTEM 的辅助进程。不要以打开全部功能的方式分发 |
| [default_net 78f8f70](https://github.com/rustdesk-org/default_net/tree/78f8f70cd85151a3a2c4a3230d80d5272703c02e) | 以本项目独立编写的接口适配器和已有的 mac_address 替换。版本检查指纹所取网卡可能变化。登记用的 get_uuid、密钥和 ID 存储路径未改。局域网发现所用的 default-net 是另一项依赖 |
| [flutter_gpu_texture_renderer 08a471b](https://github.com/rustdesk-org/flutter_gpu_texture_renderer/blob/08a471bb8ceccdd50483c81cdfa8b81b07b14b87/LICENSE) | 该版本许可文件只有待填写提示。移除 Flutter 依赖、Windows 多窗口注册和显存纹理创建与销毁路径。使用已有 RGBA 纹理实现。此分支不支持手动打开 vram |
| 图标 | 原六个无独立来源记录的图标字体已换为 Flutter Material 图标。继续核查其余 SVG、图片与实际 SDK 的声明 |
| Linux、Apple 与媒体 | 复核 rust-pulsectl 的 GPL、webm 和部分 Rust 及 Dart 包的 MPL、contextmenu 的 EUPL，以及实际分发的原生库、媒体专利和 SDK 义务。按适用许可提供源码、修改和构建材料 |
| Android、Windows | 核对最终 Gradle runtimeClasspath、Java 类库与 Classpath 例外、原生库、Windows 引擎及随附 DLL。仓库的 Android 直接依赖和预置包摘要只能作为起点 |

`package` 和 `source` 标记包内或上游原文，`pom` 标记 Maven 声明，`text-match` 和名称中的 `-like` 为文本初筛。`standard-text` 附标准许可正文，仍需核对原作者要求的额外声明。`verify-attribution` 有许可声明但需核对 copyright 原文。`needs-review` 和 `check-runtime` 保留未决事项。声明文本用 SHA-256 与清单对应。部分组件为多重许可，附上多个文本不会改变权利人给出的选项。Flutter 还会呈现自身和 Dart 包的许可。MDesk 工作流将安装的 vcpkg copyright 追加到本次应用的离线许可页。

Windows x64 补丁引擎的下载包已校验 SHA-256，压缩包没有独立许可清单。已补入 Flutter 3.24.5 引擎 BSD 原文，和[补丁仓库的许可](https://github.com/rustdesk/engine/blob/9176a596b1f82625dfe8831edbcc4f2c9dc22da9/LICENSE)一致。[构建脚本](https://github.com/rustdesk/engine/blob/9176a596b1f82625dfe8831edbcc4f2c9dc22da9/.github/workflows/flutter-engine-windows-x64-release-build.yml)引用分支和外部补丁，尚需证明这些补丁及内部库与成品的对应关系。

Windows 的 serial-windows 0.4.0 包中仅记录了相对路径，已核对[同一版本仓库根许可](https://github.com/dcuddeback/serial-rs/blob/7ed6540c2789b7c7365cd7a89fcb7bac7c567de8/LICENSE)。对 half、widestring 和 siphasher 采用其允许的 Apache-2.0 选项，补全正文。

取得组件源码时，可按清单中的 URL 下载锁定的 crate 和 pub 包并核对 SHA-256，或检出 Git 提交及其递归子模块。涉及 MPL 的文件按相应 MPL 许可向接收者提供。保存发布时使用的源码副本、SDK 补丁、编解码库构建选项、依赖变更和实际链接记录。须核查再分发义务和用户可下载性，避免仅依赖随时可能消失的第三方链接。

## Apple SDK 与隐私清单

核对了 [Apple 的第三方 SDK 说明](https://developer.apple.com/support/third-party-SDK-requirements/)。此前的 iOS preview.3 归档中，以下七项未发现各自的隐私清单。已选择带清单的上游版本，并更新对应来源和声明。

| Flutter 包 | iOS 依赖 |
| --- | --- |
| device_info_plus 10.1.2、file_picker 8.0.7、package_info_plus 6.0.0、sqflite 2.3.3+1 | DKImagePickerController 4.3.9、DKPhotoGallery 0.0.19、SwiftyGif 5.4.5 |

新版 sqflite 把 FMDB 的实现放在 Darwin 源码中，已另行收录其 `darwin/FMDB_LICENSE.txt`。在完成归档后运行 `python3 tool/mdesk_apple_privacy.py ios 路径/Runner.app` 或 `python3 tool/mdesk_apple_privacy.py macos 路径/MDesk.app`。工作流按已核对的框架路径检查 13 项 iOS 和 2 项 macOS隐私资源及基本字段格式。SDK 更新时须复核预期清单。还需结合实际联网、数据处理、[需要理由的 API](https://developer.apple.com/documentation/bundleresources/describing-use-of-required-reason-api)、SDK 签名和目标分发渠道核验应用本身的隐私披露。文件存在不足以证明符合商店政策。Mac 直接分发和 Mac App Store 必须分别评估。

## 发行前

1. 补足核心库授权证据或替换该实现。复核软件包、版权声明、商标、实际链接结果和源码可重建性。已公开的旧版本也需独立处理。
2. 使用经核实的个人开发者姓名和有效联系方式，补全收集清单、外部接收方、保留地点与期限、删除路径、未成年人及投诉处理机制。首次采集前完成适用告知和授权。用干净安装验证拒绝、撤回、后台行为和实际出站连接。不得把上游公共服务器包装为自营收费服务。
3. 在中国大陆从事 APP 互联网信息服务时履行备案要求，并展示相应信息。收费中继、会员和托管等业务的资质按实际形态核定。核实数据出境和应用商店分发限制后再作决定。
4. Android 测试签名和 iOS 未签名归档只用于开发验证。正式渠道需独立保管 Android 发行或上传密钥，核对签名指纹、应用 ID、隐私披露、无障碍与前台服务用途。iOS 使用对应 App ID 的 Apple Distribution 证书和描述文件，核实隐私清单、所需理由 API、商店隐私标签和出口声明。Mac Developer ID 不适用于 iOS。不得把私钥、证书包、令牌或口令写入源码和 Actions 日志。审查商店限制能否满足 AGPL 再分发要求。
5. 完成下方证据核对。公开发布前应由熟悉软件许可和目标业务的专业人员复核。

## 工具

在仓库根执行 `python3 tool/mdesk_compliance.py check`。它检查输入摘要、子模块版本、许可全文和组件到文本的引用。它不会批准法律结论。`prepare` 和 `native` 会修改临时构建目录中的文件，仅在干净的 CI 构建副本内执行。默认工作流仍会进行构建测试。检查未完成时不上传公开的应用包，标签发布和复用旧包会在发布计划阶段终止。正式版还会拒绝含调试签名或未签名移动包的发布矩阵。

改变锁文件或构建选项后，重新解析目标依赖树，核验包及版权材料，更新清单和对应许可文本。审核后更新 `compliance/inputs.json` 中的摘要。确认不再使用或已取得依据的依赖时，按真实证据更新该行的版本、状态和来源。对每项已审查事项，在 `compliance/evidence/<类别>.md` 中记录可公开的依据及适用版本，在 [review.json](../compliance/review.json) 对应项填入 `status` 为 `reviewed`、证据文件的 `evidence_sha256` 和输入清单的 `inputs_sha256`。均按 LF 换行计算。没有证据时保留待核实状态，不要提交个人证件或保密合同。最后运行 `python3 tool/mdesk_compliance.py release`。原版工作流和旧标签不适用这套检查。

参考[AGPLv3 第 4 至 6、10、13 条](https://opensource.org/license/AGPL-3.0)、[MPL 官方问答](https://www.mozilla.org/en-US/MPL/2.0/FAQ/)、[FFmpeg 许可说明](https://ffmpeg.org/legal.html)、[个人信息保护法](https://www.stats.gov.cn/gk/tjfg/xgfxfg/202503/t20250310_1958923.html)、[网络数据安全管理条例](https://www.cac.gov.cn/2024-09/30/c_1729384452307680.htm)、[工信部 APP 备案通知](https://www.miit.gov.cn/zwgk/zcwj/wjfb/tz/art/2023/art_920db564162e4312916a01bed6540ad8.html)、[Apple 审核指南](https://developer.apple.com/app-store/review/guidelines/)与[Android 签名指南](https://developer.android.com/studio/publish/app-signing)。
