# MDesk 1.0 预览版

这是基于 RustDesk 1.5.5 的独立 AGPL-3.0 项目。连接设备必须事先获得授权。项目不提供默认的 MDesk 生产服务。未指定预设时保留上游网络默认值，使用自己的服务前请检查主界面显示的实际地址。

## 使用

在主界面连接框旁选择目标 ID 服务器。默认项沿用本机当前登记的服务，RustDesk 公共服务使用 @public。添加自建服务时填写名称、主机或主机加端口、对应的 id_ed25519.pub 公钥。不要填写登录密码或私钥。服务器列表及最近 100 个数字 ID 的选择只保存在本机。手动指定的完整跨服地址优先，IP 直连保持原有行为。选择目标不会改变被控端登记的服务器。连接失败时不会把 ID 自动发送给其他服务。

被控端的主服务在设置的网络页面中配置。配合 [MDesk Server 1.0](https://github.com/MAXHONG/mdesk-server/tree/feature/mdesk-1.0) 使用签名登记时开启「禁用 UDP」，兼容模式仍需先完成 UDP 登记。iOS 仅用作主控。远控授权、系统隐私权限和端到端认证保留上游流程。

## 构建与测试

使用仓库内 mdesk-desktop 和 mdesk-mobile Actions。准备 Flutter SDK 后先在仓库根目录运行以下命令。图标生成脚本仅用于全新构建目录。

```sh
dart flutter/test/mdesk/destinations_test.dart
dart tool/mdesk_assets.dart
```

可在 GitHub Actions 仓库变量设置公开的 MDESK_ID_SERVER 和 MDESK_SERVER_PUBLIC_KEY，另可设置 MDESK_RELAY_SERVER、MDESK_TRANSPORT（tcp 或 udp）。变量会编译进客户端，不能含秘密。服务端必须支持选择的登记模式。现有用户的显式配置优先。未提供完整配置时请留空整组变量。原服务不参与自动化测试。

Windows 为解压使用的预览包。Linux 的 mdesk 包独立安装到 /opt/mdesk，不安装上游系统服务。macOS 普通测试构建采用临时签名，从 1.0.0-preview.2 起，GitHub Releases 的 macOS 包使用 Developer ID 签名并通过 Apple 公证。Android 采用临时测试签名，iOS 为未签名的真机归档。保留上游核心版本号以便协议互通。

## 源码和声明

MDesk 由 MAXHONG 修改，基于 [RustDesk](https://github.com/rustdesk/rustdesk)。这不是 RustDesk 官方产品。保留贡献者版权和 [AGPL-3.0](../LICENCE)。包内 SOURCE.txt 指明对应提交。复制发行包时须同时落实许可证和对应源码的提供。网络运营者应在应用和服务界面提供实际运行的修改版源码，包含所需的修改、子模块和构建脚本。不要将用户数据、令牌和私钥放进源码。分发前另行核查第三方库、编解码器、商标和应用商店条款。
