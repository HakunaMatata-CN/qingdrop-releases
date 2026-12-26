# 轻传 · QingDrop

**轻传是 [zheznanohana](https://github.com/zheznanohana) 与社区贡献者开发的开源项目 [NekoDrop](https://github.com/zheznanohana/nekodrop) 的非官方 Windows 界面版。**

设备发现、文件收发、跨设备转发、传输协议、系统服务和驱动均沿用 NekoDrop 的实现。感谢原作者和所有贡献者开放源码，持续完善硬件支持并分享实机测试结果。

[原项目主页](https://github.com/zheznanohana/nekodrop) · [下载原版](https://github.com/zheznanohana/nekodrop/releases) · [贡献者、代码来源与许可](https://github.com/zheznanohana/nekodrop/blob/main/docs/CREDITS.zh-CN.md)

## 轻传做了哪些调整

- **界面与图标**　采用轻系列图标和浅色、深色配色，调整标题栏、系统托盘和资源管理器菜单。具体改动见 [Windows 补丁](windows.patch) 和 [主题文件](qingdrop.nekotheme)。
- **安装方式**　完整安装包与原版共用 Windows 服务及驱动，安装时会检查冲突。请勿同时安装两套完整包。
- **版本与更新**　轻传跟随 NekoDrop 的正式版，沿用对应版本号。客户端只从[轻传发布页](https://github.com/HakunaMatata-CN/qingdrop-releases/releases)检查更新，避免更新后覆盖轻传界面。测试包通过验收后才会正式发布。

轻传由本仓库独立适配和维护，未使用 NekoDrop 官方代码签名。如遇轻传界面或安装问题，欢迎[在此反馈](https://github.com/HakunaMatata-CN/qingdrop-releases/issues)。

## 开源许可与署名

保留 NekoDrop 原作者和贡献者的版权声明。轻传对相关代码的修改同样采用 [GPL-2.0-only](LICENSE)，并沿用桌面客户端的 [GPUI 链接例外](GPUI.md)。第三方组件保留各自的许可和署名。

每次正式发布均注明原作者、原项目、所用源码和修改范围，并随安装包提供对应源码及构建说明。

## 构建与验证

Windows 构建流程会核对上游源码，应用界面补丁，检查变更范围，并运行工作区测试和客户端自检。可查阅[构建配置](.github/workflows/windows.yml)、[补丁校验](Prepare.py)、[打包脚本](Build.ps1)和[构建记录](https://github.com/HakunaMatata-CN/qingdrop-releases/actions)。
