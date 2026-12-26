# 轻传 · QingDrop

**轻传是 [zheznanohana](https://github.com/zheznanohana) 与社区贡献者开发的开源项目 [NekoDrop](https://github.com/zheznanohana/nekodrop) 的非官方 Windows 界面版。**

设备发现、文件收发、跨设备转发、传输协议、系统服务和驱动均沿用 NekoDrop 的实现。感谢原作者和所有贡献者开放源码，持续完善硬件支持并分享实机测试结果。

[原项目主页](https://github.com/zheznanohana/nekodrop) · [下载原版](https://github.com/zheznanohana/nekodrop/releases) · [贡献者、代码来源与许可](https://github.com/zheznanohana/nekodrop/blob/main/docs/CREDITS.zh-CN.md)

## 轻传做了哪些调整

- **界面与图标**　采用轻系列图标和浅色、深色配色，调整标题栏、系统托盘和资源管理器菜单。具体改动见 [Windows 补丁](windows.patch) 和 [主题文件](qingdrop.nekotheme)。
- **版本与更新**　轻传跟随 NekoDrop 正式版，沿用对应版本号。完整版只从[轻传发布页](https://github.com/HakunaMatata-CN/qingdrop-releases/releases)检查更新。

## Windows 安装方式

| 使用场景 | 安装方式 | 更新与卸载 |
| --- | --- | --- |
| 保留原版做功能对照 | 安装同版本的「轻传（对照测试）」，从开始菜单分别启动两个界面 | 先卸载对照版，再更新或卸载原版。原版升级后需换用匹配的对照包 |
| 独立使用轻传 | 选择完整安装包，由它安装服务和驱动 | 完整包与原版完整包不能并存。切换完整包前请备份设置及传输记录 |

对照版沿用原版的服务、设备身份、设置和传输记录。请等文件传完，从系统托盘退出当前程序，再打开另一版。关闭窗口可能仍会常驻托盘。对照版不接管开机启动、资源管理器菜单、协议关联或原版更新。具体差异见[对照补丁](compare.patch)和[安装脚本](Compare.iss)。

轻传由本仓库独立适配和维护，未使用 NekoDrop 官方代码签名。如遇轻传界面或安装问题，欢迎[在此反馈](https://github.com/HakunaMatata-CN/qingdrop-releases/issues)。

## 开源许可与署名

保留 NekoDrop 原作者和贡献者的版权声明。轻传对相关代码的修改同样采用 [GPL-2.0-only](LICENSE)，并沿用桌面客户端的 [GPUI 链接例外](GPUI.md)。第三方组件保留各自的许可和署名。

每次正式发布均注明原作者、原项目、所用源码和修改范围，并随安装包提供对应源码及构建说明。

## 构建与验证

GitHub Actions 每小时检查一次上游已发布的 Windows 正式版，跳过草稿、预发布和已处理的版本。发现新版后按标签锁定源码提交，校验版本、应用补丁、检查改动范围，在 Windows 上运行自动化测试。补丁冲突或测试未通过时请查看[构建记录](https://github.com/HakunaMatata-CN/qingdrop-releases/actions)，修复后可手动重新构建。

测试安装包及对应源码经加密后作为构建附件保留 30 天。解密方法见[测试说明](Unlock.md)。仓库仅保存测试收件人的公开证书。测试通过并经维护者确认后才会发布正式版。

本地复现可在 Windows x64 上参照[构建配置](.github/workflows/windows.yml)安装工具，将对应的原版提交检出至空目录 `U`。应用补丁前关闭 Git 自动换行转换。运行 `python Prepare.py Build 版本号 上游提交哈希` 和 `./Build.ps1`。对照版将两处 `Build` 换为 `Compare`。随附的 `source.zip` 中 `U` 已应用补丁，可直接运行对应的 PowerShell 构建脚本，版本及提交见 `resolved.json`。
