# 轻传 · QingDrop

**轻传是 [zheznanohana](https://github.com/zheznanohana) 与社区贡献者开发的开源项目 [NekoDrop](https://github.com/zheznanohana/nekodrop) 的非官方 Windows 客户端，采用轻系列独立设计的控制面板。**

设备发现、文件收发、跨设备转发、传输协议、系统服务和驱动均沿用 NekoDrop 的实现。感谢原作者和所有贡献者开放源码，持续完善硬件支持并分享实机测试结果。

[原项目主页](https://github.com/zheznanohana/nekodrop) · [下载原版](https://github.com/zheznanohana/nekodrop/releases) · [贡献者、代码来源与许可](https://github.com/zheznanohana/nekodrop/blob/main/docs/CREDITS.zh-CN.md)

## 轻传做了哪些调整

- **控制面板**　沿用轻投的双页布局。发送页可选择、拖入文件或粘贴链接，选好设备再开始发送。文件与链接分批发送。接收页可修改设备名、保存目录和各协议的接收范围，收到请求时在页内确认。
- **窗口与托盘**　传输记录与设置各自独立，切换时保留待发文件。托盘可以直接打开收发面板与记录。附近设备保留雷达、列表等已启用视图。
- **源码**　[控制面板实现](panel.patch) 使用原有 GPUI 和 NekoDrop 的状态与命令接口。[Windows 外观](windows.patch) 和[主题](qingdrop.nekotheme)提供轻系列图标和浅色、深色配色。
- **版本与更新**　轻传跟随 NekoDrop 正式版，沿用对应版本号。轻传只从[轻传发布页](https://github.com/HakunaMatata-CN/qingdrop-releases/releases)检查更新。

## 在 Windows 上使用

首次安装可选择本机硬盘上的独立目录。覆盖安装和自动更新沿用已登记的轻传目录。如需更换位置，请先卸载轻传再重新安装。轻传与原版可按任意顺序安装，版本无需相同。文件传完后，从系统托盘退出当前应用，再启动另一款。

- 两款应用各有安装目录、卸载项、快捷方式、设置、设备身份、记录和更新渠道。接收文件仍会保存在你选择的文件夹。轻传使用独立的经典右键菜单，保留原版的系统分享入口和插件关联。
- AirDrop 共用一套 Windows 服务、驱动和网卡。先装原版时，轻传复用原版组件。先装轻传时，轻传负责安装，之后安装原版会接管系统组件。原版更新可能短暂中断 AirDrop，服务不可用时请查看轻传内的提示。
- 卸载轻传时会保留原版管理的服务和驱动。若卸载原版导致 AirDrop 不可用，可重新运行轻传安装程序修复。
- 安装和启动适配见[安装程序](Desktop.iss)、[系统组件](platform.patch)、[本地配置](data.patch)、[启动与系统菜单](shell.patch)、[诊断](report.patch)和[服务状态提示](notice.patch)。早期对照包及其组合安装工具仅供查阅，当前构建不再使用。

轻传由本仓库独立适配和维护，未使用 NekoDrop 官方代码签名。如遇轻传界面或安装问题，欢迎[在此反馈](https://github.com/HakunaMatata-CN/qingdrop-releases/issues)。

## 开源许可与署名

保留 NekoDrop 原作者和贡献者的版权声明。轻传对相关代码的修改同样采用 [GPL-2.0-only](LICENSE)，并沿用桌面客户端的 [GPUI 链接例外](GPUI.md)。第三方组件保留各自的许可和署名。

每次正式发布均注明原作者、原项目、所用源码和修改范围，并随安装包提供对应源码及构建说明。

## 构建与验证

GitHub Actions 每小时检查一次上游已发布的 Windows 正式版，跳过草稿、预发布和已处理的版本。发现新版后按标签锁定源码提交，校验版本、应用补丁、检查改动范围，在 Windows 上运行自动化测试。补丁冲突或测试未通过时请查看[构建记录](https://github.com/HakunaMatata-CN/qingdrop-releases/actions)，修复后可手动重新构建。

测试安装包及对应源码经加密后作为构建附件保留 30 天。解密方法见[测试说明](Unlock.md)。仓库仅保存测试收件人的公开证书。测试通过并经维护者确认后才会发布正式版。

本地复现可在 Windows x64 上参照[构建配置](.github/workflows/windows.yml)安装工具，将对应的原版提交检出至空目录 `U`。应用补丁前关闭 Git 自动换行转换。运行 `python Prepare.py Build 版本号 上游提交哈希` 和 `./Build.ps1`。随附的 `source.zip` 中 `U` 已应用补丁，可直接运行对应的 PowerShell 构建脚本，版本及提交见 `resolved.json`。
