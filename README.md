# 轻传 · QingDrop

面向 Windows x64 的 [NekoDrop](https://github.com/zheznanohana/nekodrop) 非官方界面适配，沿用原作者的传输协议、服务、驱动和版本号。项目处于测试阶段，尚未发布正式安装包。

本仓库用于保存界面差异和可重复的构建说明。首个构建以 [v3.6.5](https://github.com/zheznanohana/nekodrop/tree/d54b1dfea0e7acbc4490719e24fb7d47f2474c59) 为基础。客户端沿用 GPL-2.0-only 及上游 GPUI 链接例外。第三方组件保留各自许可。

轻传与原版共用 Windows 服务和驱动标识，请勿并行安装。原项目的官方发布渠道请访问 [NekoDrop Releases](https://github.com/zheznanohana/nekodrop/releases)。

## 本地复现

使用 Windows x64、Visual Studio C++ 工具链、Windows SDK、Git、Python 3、Node.js 22、Rust stable MSVC（含 i686 目标）、PowerShell 7 和 Inno Setup 6，在此仓库根目录运行。

```powershell
git -c core.autocrlf=false clone --depth=1 --branch v3.6.5 https://github.com/zheznanohana/nekodrop.git U
python Prepare.py
pwsh -NoProfile -File ./Build.ps1
```

本地构建结果位于 out 目录。请使用干净的 Windows 构建环境。上游构建包含驱动打包和临时证书测试，不会启动安装器。完整上游源码由固定提交提供，源代码差异见 windows.patch，图标及配色文件和构建脚本位于本仓库根目录。测试工作流只有读取权限，仅上传加密的临时构建物，无权发布。发布前需人工验收。

## 项目边界

协议、设备发现、传输、驱动、服务、账号和权限均沿用上游。改动限于界面、可见名称、安装器的原版冲突提示以及独立更新源。保留原作者署名，界面差异同样适用 [GPLv2](LICENSE) 和 [GPUI 链接例外](GPUI.md)。此版本未使用 NekoDrop 官方签名。正式分发将同时提供完整对应源码。
