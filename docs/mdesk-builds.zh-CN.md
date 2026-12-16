# MDesk 原生客户端测试版

MDesk 是基于 RustDesk 的非官方自编译版。此分支保留了原版的远程控制授权、加密、权限提醒和用户可见的连接状态。修改日期为 2026 年 12 月 16 日。原版权与 [AGPL-3.0 许可证](../LICENCE) 继续适用。

## 下载与核对

在本仓库的 [Actions](https://github.com/MAXHONG/mdesk/actions) 选择 `feature/mdesk-builds` 分支，打开与你要测试的提交对应的工作流。只使用成功的构建产物。检查压缩包里的 `SOURCE.txt` 与该次运行的提交一致，并用 `SHA256SUMS` 核对文件。测试包保留 14 天，不会自动发布到应用商店或 GitHub Releases。

| 系统 | 测试范围 |
| --- | --- |
| Windows、macOS、Linux | 原生 Flutter 桌面端。macOS 打包后使用临时签名并检查完整性。未提供正式开发者签名或公证。 |
| Android | 按 CPU 选择 arm64-v8a、armeabi-v7a 或 x86_64。使用构建机的临时调试证书，后续构建的签名可能不同。 |
| iOS | 面向 ARM64 真机的未签名 Xcode 归档。安装需 Apple 开发团队签名和匹配的描述文件。iOS 仍受原客户端平台能力限制。 |

请在独立的测试设备或系统环境中验证。应用展示名称已标明 MDesk，在 Windows、Linux 和 Android 上，部分系统标识、服务、配置路径和 URL 协议仍与 RustDesk 共用。不要在运行中的官方版上直接覆盖安装，也不要为安装测试包关闭系统安全功能。仓库不含完整 Web 会话运行时代码，未生成浏览器客户端。

## macOS 双开测试

Mac 本地测试版使用临时签名。提交 `6539f00` 的原始 Actions 包在没有 Apple Team ID 的情况下启用了强化运行时，可能在启动时加载 Flutter 框架失败。请使用修复后的打包流程。测试包通过签名结构验证后，架构匹配的构建机还会运行路径检查，验证启动时能加载框架且不会选用官方版的配置路径。交叉编译包需要在目标设备补做启动检查。对外发行请使用独立的 Developer ID 签名和公证流程。

只使用解压后名为 `MDesk.app` 的新包。早期 `RustDesk.app` 包仍会与原版共享数据。新版本的 Bundle ID 为 `com.8aai.mdesk`，协议是 `mdesk://`，配置保存在 `~/Library/Preferences/com.8aai.MDesk/`，日志位于 `~/Library/Logs/MDesk/`。启动前可运行 `MDesk.app/Contents/MacOS/MDesk --mdesk-check-paths` 检查配置路径与两种 IPC 路径。只使用用户目录下的 GUI，不用安装系统后台服务。

新配置使用独立随机 ID。请勿复制另一套软件的 ID、密钥、密码和信任记录。macOS 可能要求对 MDesk 独立授权屏幕录制、辅助功能。只对获准设备进行测试。为避免争用，Mac 版不监听局域网发现端口，保持直连 IP 服务器关闭。该版本不会使用原版更新器，升级请核对本分支构建。撤回测试时退出 MDesk，只移走自己的应用包即可。

变更涉及 macOS Runner 的应用标识、`build.py` 和桌面工作流的产物路径、`src/common.rs` 的命名空间、`src/core_main.rs` 的首次 ID 分配，以及 macOS 平台服务、更新目录与局域网监听。请复测首次启动、再次启动 ID 保留、原版 IPC 独立、服务器注册与手动授权。

## 选择构建目标

在 `feature/mdesk-builds` 上推送构建相关变更时，默认编译全部相应目标。可在提交说明中另起一行写 `MDesk-Desktop: macos-arm64` 或 `MDesk-Mobile: ios`，仅运行所选目标。桌面端可用空格分隔多个目标。只修改桌面或移动工作流时不会额外触发另一端。只修改 iOS 工程时不触发桌面工作流。

Apple 芯片构建机紧缺时，可在提交说明中加 `[mdesk-intel]` 选择 GitHub 的 Intel 主机。iOS 仍编译真机 ARM64。此时 macOS ARM64 走交叉编译，使用软件编解码，不包含依赖宿主 FFmpeg 的硬件编解码选项。默认原生 ARM64 任务保留硬件编解码。构建脚本核对应用、辅助服务和核心库的目标架构。签名和实机验证需要另行完成。

## iOS 身份和本地签名

iOS 的 Debug、Profile 和 Release 统一使用 `com.8aai.mdesk`，处理 `mdesk://` 链接，避免与原版竞争 `rustdesk://`。仓库不指定开发团队。编译未签名归档不代表该标识已在 Apple 注册，也不会自动上传至 App Store Connect。

需要真机调试时，在完整 Xcode 中选自己的团队，确认显式 App ID、开发证书、测试设备及所需的推送和 Wi-Fi 信息权限。签名时使用匹配的描述文件，可由 Xcode 自动管理。请在上传首个构建前确认标识的归属。不要在仓库中提交账号、证书私钥或描述文件。

## 服务端兼容性

服务器地址与公钥需在本地设置。构建不会嵌入服务器地址、密码或私钥。保留默认 UDP 注册即可连接标准开源版服务器。

只有在管理员允许远程访问，并已验证 [MDesk Server 的 TCP 注册](https://github.com/MAXHONG/mdesk-server/blob/feature/native-tcp-registration/docs/native-tcp-registration.zh-CN.md) 后，才适合在已登记设备上测试该选项。客户端没有自动切换协议或自动更改网络设置。若原本依靠 RustDesk 管理该电脑，请先准备独立管理通道。

## 对应源码与变更范围

每个构建包都有指向对应 Git 提交的源码链接。可从该提交递归检出子模块，按同版本的工作流重现构建。公开分支不需要上传个人证书。

- `flutter/lib/desktop/pages/desktop_home_page.dart` 和 `flutter/lib/mobile/pages/home_page.dart` 标明所用版本。Android 的清单与 iOS 的 Info.plist 同步显示名称。
- `flutter/lib/common.dart` 保存源码链接。桌面和移动端设置页展示来源并说明 TCP 注册前提。`src/lang/{cn,tw,en}.rs` 提供简体中文、繁体中文和英文文案。
- 分支内的构建任务使用仓库的 Flutter Rust Bridge 生成流程。原版认证、更新验证、屏幕共享授权、系统服务和设备 ID 生成逻辑不变。
