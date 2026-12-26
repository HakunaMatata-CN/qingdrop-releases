# 轻传 · QingDrop

**轻传是 [zheznanohana](https://github.com/zheznanohana) 与社区贡献者开发的开源项目 [NekoDrop](https://github.com/zheznanohana/nekodrop) 的非官方 Windows 界面版。**

设备发现、文件收发、跨设备转发、传输协议、系统服务和驱动均沿用 NekoDrop 的实现。感谢原作者和所有贡献者开放源码，持续完善硬件支持并分享实机测试结果。

[原项目主页](https://github.com/zheznanohana/nekodrop) · [下载原版](https://github.com/zheznanohana/nekodrop/releases) · [原作者列出的贡献者、代码来源与许可](https://github.com/zheznanohana/nekodrop/blob/v3.6.5/docs/CREDITS.zh-CN.md)

## 本版来源与改动

- **源码版本**　[NekoDrop v3.6.5](https://github.com/zheznanohana/nekodrop/releases/tag/v3.6.5)，对应提交 [d54b1df](https://github.com/zheznanohana/nekodrop/tree/d54b1dfea0e7acbc4490719e24fb7d47f2474c59)。轻传沿用原项目版本号。
- **界面适配**　采用轻系列的图标、浅色与深色配色，调整可见名称、标题栏、托盘和资源管理器菜单。具体差异可查看 [Windows 补丁](windows.patch) 和 [主题文件](qingdrop.nekotheme)。
- **安装与更新**　轻传和原版共用系统服务及驱动，安装时会检查冲突，请勿同时安装。客户端从轻传自己的发布页检查更新，以免原版安装包覆盖界面。轻传的适配、测试和发布由本仓库独立负责。
- **测试状态**　目前尚未正式发布。轻传界面和安装问题请在[本仓库反馈](https://github.com/HakunaMatata-CN/qingdrop-releases/issues)。如需使用原作者提供的安装包，请通过上方原版链接下载。

## 开源许可与署名

保留 NekoDrop 原作者和贡献者的版权声明。轻传对相关代码的修改同样采用 [GPL-2.0-only](LICENSE)，并沿用桌面客户端的 [GPUI 链接例外](GPUI.md)。第三方组件保留各自的许可和署名。

每次正式发布均注明原项目、原作者、对应版本和修改范围，随安装包提供对应源码及构建说明。轻传未使用 NekoDrop 官方代码签名。

## 本地复现

使用 Windows x64、Visual Studio C++ 工具链、Windows SDK、Git、Python 3、Node.js 22、Rust stable MSVC（含 i686 目标）、PowerShell 7 和 Inno Setup 6，在此仓库根目录运行。

```powershell
git -c core.autocrlf=false clone --depth=1 --branch v3.6.5 https://github.com/zheznanohana/nekodrop.git U
python Prepare.py
pwsh -NoProfile -File ./Build.ps1
```

本地构建结果位于 out 目录。请使用干净的 Windows 构建环境。上游构建包含驱动打包和临时证书测试，不会启动安装器。完整上游源码由固定提交提供，源代码差异见 windows.patch，图标及配色文件和构建脚本位于本仓库根目录。测试工作流只有读取权限，仅上传加密的临时构建物，无权发布。发布前需人工验收。
