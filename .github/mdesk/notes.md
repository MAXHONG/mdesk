{{CHANGES}}

**开源许可与隐私**　MDesk 由 MAXHONG 基于 RustDesk 修改，适用 AGPLv3，依法允许的范围内不附带担保。请查看[使用说明和修改日期](https://github.com/MAXHONG/mdesk/blob/{{SOURCE}}/flutter/assets/mdesk_terms.txt)、[隐私说明](https://github.com/MAXHONG/mdesk/blob/{{SOURCE}}/flutter/assets/mdesk_privacy.txt)、[第三方声明](https://github.com/MAXHONG/mdesk/blob/{{SOURCE}}/flutter/assets/mdesk_notices.txt)和[依赖清单](https://github.com/MAXHONG/mdesk/blob/{{SOURCE}}/compliance/dependencies.tsv)。本批使用软件编解码，Windows 便携版不支持 SYSTEM 模式。请自行配置主 ID 服务或使用直连。

## 选择下载包

| 系统 | 下载 | 使用说明 |
| --- | --- | --- |
| macOS | [Apple Silicon](https://github.com/MAXHONG/mdesk/releases/download/{{TAG}}/mdesk-macos-arm64.zip) · [Intel](https://github.com/MAXHONG/mdesk/releases/download/{{TAG}}/mdesk-macos-x64.zip) | 解压后使用 MDesk.app |
| Windows | [x64](https://github.com/MAXHONG/mdesk/releases/download/{{TAG}}/mdesk-windows-x64.zip) · [ARM64](https://github.com/MAXHONG/mdesk/releases/download/{{TAG}}/mdesk-windows-arm64.zip) | 完整解压后运行 MDesk.exe |
| Linux | [x64](https://github.com/MAXHONG/mdesk/releases/download/{{TAG}}/mdesk-linux-x64.deb) · [ARM64](https://github.com/MAXHONG/mdesk/releases/download/{{TAG}}/mdesk-linux-arm64.deb) | Debian 安装包 |
| Android | [ARM64](https://github.com/MAXHONG/mdesk/releases/download/{{TAG}}/mdesk-android-arm64-v8a-debug-signed.apk) · [ARMv7](https://github.com/MAXHONG/mdesk/releases/download/{{TAG}}/mdesk-android-armeabi-v7a-debug-signed.apk) · [x86_64](https://github.com/MAXHONG/mdesk/releases/download/{{TAG}}/mdesk-android-x86_64-debug-signed.apk) | 多数新手机使用 ARM64。测试签名可能随构建变化 |
| iOS | [ARM64 归档](https://github.com/MAXHONG/mdesk/releases/download/{{TAG}}/mdesk-ios-arm64-unsigned.xcarchive.zip) | 未签名的 Xcode 归档，需要开发团队签名，无法直接安装 |

**签名和权限**　两个 macOS 版本均使用 Developer ID 签名，通过 Apple 公证并附带公证票据。从临时签名版升级时，macOS 可能需要重新授权屏幕录制和辅助功能。Windows 包未签名。请仅在已授权的设备和网络上使用。

**配置**　公开包不预填私有服务器。首次使用请核对目标设备登记的 ID 服务器。选择外连服务器不会更改本机的被控入口。请参阅 [配置说明](https://github.com/MAXHONG/mdesk/blob/{{TAG}}/docs/mdesk-1.0.md)。

**源码和校验**　[构建提交](https://github.com/MAXHONG/mdesk/commit/{{SOURCE}}) · [AGPL-3.0](https://github.com/MAXHONG/mdesk/blob/{{SOURCE}}/LICENCE) · [SHA-256 校验值](https://github.com/MAXHONG/mdesk/releases/download/{{TAG}}/SHA256SUMS)。附件中以 `mdesk-` 开头的 `.tar.gz` 包含对应的 `libs/hbb_common` 子模块和构建脚本。
