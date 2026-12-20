# MDesk 客户端发布

发布流程所在分支为 `feature/mdesk-1.0`。在包含 `.github/workflows/mdesk-release.yml` 的提交上推送新的 MDesk 版本标签即可触发发布。普通提交继续测试构建。许可、运营和分发证据待核实时，会暂停公开上传安装包及创建 Release。开始前请先阅读[发行核对](compliance.md)。首次公开预览版通过复用已验证构建发布，后续请从包含发布流程的开发分支打标签。

## 新版本

1. 完成代码和版本信息更新。可将本次变更写入 `docs/releases/mdesk-v版本号.md`，文件名和标签一致。检查文件内容适合公开。
2. 在已推送的目标提交上创建新标签。例如预览版用 `git tag mdesk-v1.0.0-preview.3`，然后运行 `git push origin refs/tags/mdesk-v1.0.0-preview.3`。也接受 `alpha.N`、`beta.N` 和 `rc.N`。只有 `mdesk-v主版本.次版本.修订号` 形式会发布为正式版。不要使用上游的纯数字或 `v` 前缀标签。
3. 在 Actions 的 **MDesk release** 中查看结果。标签不会自动修改应用内部版本。macOS 发布包自动签名和公证，其他平台的签名及真机验收需分别安排。

## macOS 签名和公证

在仓库的 **Settings → Environments** 中创建 `mdesk-macos-release`，限制为 `mdesk-v*` 标签和复用已审核构建的 `feature/mdesk-1.0` 分支。只有可信维护者应能更新这些引用。把以下五项放在该环境的 Secrets 中，禁止提交到 Git 或用公开变量保存。

| 环境密钥 | 用途 |
| --- | --- |
| `MDESK_MAC_CERT_P12_BASE64` | 经 Base64 编码的加密 PKCS#12 文件，含独立的 Developer ID Application 证书、私钥及中间证书 |
| `MDESK_MAC_CERT_PASSWORD` | PKCS#12 导出口令 |
| `MDESK_APPLE_API_KEY_P8_BASE64` | 经 Base64 编码的 App Store Connect 团队 API 私钥 |
| `MDESK_APPLE_API_KEY_ID` | 对应的 Key ID |
| `MDESK_APPLE_API_ISSUER` | 对应的 Issuer ID |

普通构建继续使用临时签名。发布作业核对构建摘要后，单独在 macOS 上使用临时钥匙串签署嵌套组件、服务和主应用。每个架构分别提交 Apple，获批后给应用装订票据并重新打包。重新解压后必须通过签名、票据和 Gatekeeper 检查。任一步失败都会阻止发布。续期时请保留应用标识及开发团队，成对替换证书与导出口令。

在下载目录中比对下载包和 `SHA256SUMS` 中对应的一行。以 Apple Silicon 为例，解压后在同一目录运行以下命令。

```sh
grep '  mdesk-macos-arm64.zip$' SHA256SUMS | shasum -a 256 -c -
codesign --verify --deep --strict MDesk.app
xcrun stapler validate MDesk.app
spctl --assess --type execute --verbose MDesk.app
```

## 发布内容和失败处理

自动发版复用一套 Flutter 桥接文件，运行桌面和移动端构建，强制清空四个自定义服务器构建变量。发布作业只接受十个预期包、对应 Git 提交和子模块的源码、许可及 SHA-256 清单。只在最终上传作业开放仓库内容写入权限。上传完成后逐个比对草稿附件的 SHA-256，再发布到 Releases。已有版本不会被覆盖。

构建失败时先查看失败的任务。上传或校验失败可能保留草稿，检查后再处理。不要复用已公开的版本号。不要把私有服务器地址、密钥、用户配置、部署文件或连接测试记录写进公开仓库或发布说明。

## 复用已审查的测试包

如果已经有同一提交的两次完整、成功构建，可以单独更新 `.github/mdesk/reuse-builds.json`。其中 `desktop`、`mobile` 是两次 Actions 运行编号，`archives` 固定十个原始 Actions ZIP 的 SHA-256。必须先确认这些包可以公开且未内置任何私人配置。推送到 `feature/mdesk-1.0` 时会按清单核对，不会自动选择最近一次构建。直接用标签发布无需修改这个文件。

清单中的 `tag_target` 取 `release-commit`。发布标签指向当前提交，附件中的源码包与安装包按 `source` 对应到实际编译提交。两者之间只允许发布清单、工作流、发布工具和发布文档的差异。客户端代码或子模块变更需要构建新版本。

修正发布脚本后，如需对同一批构建重试，请先确认没有同名标签或草稿。可在同一提交中递增清单中的 `attempt` 触发一次新运行。该数字仅用于记录重试，不改变版本号或构建摘要。
