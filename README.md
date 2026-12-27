# 轻传 · QingDrop

轻传是轻系列的 Windows 文件互传应用，基于 [zheznanohana](https://github.com/zheznanohana) 与社区贡献者开发的开源项目 [NekoDrop](https://github.com/zheznanohana/nekodrop) 独立适配，属于非官方版本。

**[下载轻传正式版](https://github.com/HakunaMatata-CN/qingdrop-releases/releases/latest)** · [全部版本与预发布版](https://github.com/HakunaMatata-CN/qingdrop-releases/releases) · [反馈问题](https://github.com/HakunaMatata-CN/qingdrop-releases/issues)

设备发现、文件收发、跨设备转发、传输协议、系统服务和驱动沿用 NekoDrop 的实现。轻传重新设计了桌面界面，调整了 Windows 安装、启动和更新方式。感谢原作者和所有贡献者开放源码、完善硬件支持并分享实机测试结果。

[原项目主页](https://github.com/zheznanohana/nekodrop) · [下载 NekoDrop 原版](https://github.com/zheznanohana/nekodrop/releases) · [上游贡献者与第三方许可](https://github.com/zheznanohana/nekodrop/blob/main/docs/CREDITS.zh-CN.md)

## 安装与更新

在 [GitHub Releases](https://github.com/HakunaMatata-CN/qingdrop-releases/releases) 选择版本，展开 **Assets**，下载 `QingDrop_Windows_版本号.exe` 并运行。日常使用建议选正式版，想提前体验新功能可选标有 **Pre-release** 的版本。安装包适用于 Windows 10 / 11 x64。

轻传沿用 NekoDrop 对应的版本号和发布类型。作者公开发布 Windows 正式版或预发布版后，轻传会自动同步源码、应用补丁并构建测试。全部检查通过后，安装包和对应源码自动发布到轻传的 Releases。预发布版单独标记，不替换最新正式版。

在侧栏底部打开 **关于与更新**，调整下列开关后点 **保存**。

| 选项 | 开启 | 关闭 |
| --- | --- | --- |
| 自动检查更新 | 后台检查并提醒 | 仍可手动点“检查更新” |
| 包括预览版 | 检查正式版和预发布版 | 仅检查正式版 |

客户端只检查轻传的发布页。发现新版时，可查看 **更新内容**，点 **更新** 确认下载和安装，或点 **以后** 暂缓。安装前会校验 GitHub 公布的 SHA-256。关闭“包括预览版”不会降级已安装的预发布版。

## 发送与接收

- **发送文件**　选择文件、直接拖入面板，或按 `Ctrl + V` 粘贴文件或链接。选中接收设备后点 **开始发送**。文件和链接需分批发送。
- **接收文件**　默认设备名为「轻传 · 电脑名称」。在 **修改名称** 中可以自定义，也可点 **恢复默认** 后保存。保存位置和接收范围可单独调整。收到请求后在面板内确认。
- **附近设备**　在侧栏点 **附近设备**，可切换已启用的雷达、列表等视图。打开传输记录或设置时会保留待发文件。

接收权限在 **接收文件** 中调整。打开 **网络与接收** 可查看当前连接状态、选择 Wi-Fi 与 AirDrop 的使用方式，或设置自动接收范围。**互传与中继** 中保留了中继规则。需要诊断时，可从 **关于与更新** 或托盘右键菜单生成报告。

### 从屏幕边缘拖放发送

1. 在 **常规 → 启动与窗口** 打开 **拖动文件时显示悬浮窗** 并保存。旧安装若缺少内置模块，点击后按提示启用，Windows 可能会请求管理员权限。
2. 先将主面板最小化，再从桌面或资源管理器拖动文件，悬浮窗会从屏幕边缘出现。拖到目标设备上松手即可发送。需要群发时，可拖到暂存区再勾选多台设备。
3. 首次使用默认停靠在屏幕右侧。要放到右下角，可把悬浮窗拖到该位置，轻传会记住它。也可在 **常规** 中把 **默认停靠位置** 设为右侧、左侧、顶部或底部并保存。

## 与原版共存

轻传和 NekoDrop 可以按任意顺序安装，版本无需相同。**同一时间只运行一款**。切换前请等待传输完成，从系统托盘退出当前应用，再启动另一款。

- 首次安装轻传可选择本机硬盘上的独立目录。覆盖安装和更新沿用已登记的轻传目录。更换位置时，请先卸载轻传再重新安装。
- 两款应用各有安装目录、卸载项、快捷方式、设置、设备身份、记录和更新渠道。轻传使用独立的经典右键菜单，保留原版的系统分享入口和插件关联。
- AirDrop 共用一套 Windows 服务、驱动和网卡。先装原版时，轻传复用原版组件。先装轻传时，轻传负责安装，之后安装原版会接管系统组件。原版更新可能短暂中断 AirDrop，若组件不可用或不兼容，请查看轻传内的提示。
- 卸载轻传时会保留原版管理的服务和驱动。若卸载原版导致 AirDrop 不可用，可重新运行轻传安装程序修复。

## 开源许可与署名

轻传由本仓库独立维护，未使用 NekoDrop 官方代码签名。项目保留原作者和贡献者的版权声明，相关修改同样采用 [GPL-2.0-only](LICENSE)，并沿用桌面客户端的 [GPUI 链接例外](GPUI.md)。第三方组件保留各自的许可和署名。

正式版和预发布版均随安装包提供对应源码及构建说明。请下载同一版本附件中的 `source.zip`，其中的 `resolved.json` 记录了上游版本和源码提交。GitHub 自动生成的仓库源码压缩包仅包含本仓库文件。

## 构建与验证

[GitHub Actions](.github/workflows/windows.yml) 计划每半小时检查一次上游公开发布的 Windows 版本，跳过草稿和已处理的版本。上游发布与轻传上架之间会有构建和测试时间。若补丁冲突、版本校验或测试失败，该版本暂停发布，可在[构建记录](https://github.com/HakunaMatata-CN/qingdrop-releases/actions)查看原因。

轻传使用同一套[主面板](desk.rs)、[发送页](cast_send.rs)和[接收页](cast_receive.rs)。设置侧栏从上游读取已注册的页面及插件，各页和托盘菜单沿用原有操作逻辑。新协议可通过运行状态或插件清单进入接收页。没有明确开关定义的协议会引导到共享设置，避免写入错误的偏好项。

构建按上游标签锁定源码提交。[Prepare.py](Prepare.py) 按文件匹配源码，复用[公共修改](shared.patch)，并针对不同接口选择[早期](legacy.patch)、[过渡](bridge.patch)、[新版](modern.patch)或[新版接收菜单](current.patch)适配。上游在不同位置做的改动会保留，无法安全合并的改动需要人工处理。上游主分支的未发布改动仅作源码兼容检查，不会推送给用户。全新交互流程或接口变更可能仍需适配。

标题栏、主面板和任务栏共用[轻传图标](QingDrop.svg)的多尺寸资源。外观和安装向导分别使用[轻传主题](qingdrop.nekotheme)和[安装程序模板](Desktop.iss)。早期分散补丁、对照包和组合安装工具仅供历史查阅，不参与当前构建。

手动测试使用加密的 Actions 附件，解密方法见[测试说明](Unlock.md)。仓库仅保存测试收件人的公开证书。正常安装直接下载 Releases 中的公开安装包即可。

### 在本地复现

在 Windows x64 上按[构建配置](.github/workflows/windows.yml)准备工具，使用 64 位 PowerShell 7。若已解压对应版本的 `source.zip`，其中的 `U` 已应用补丁，在解压目录执行以下命令。

```powershell
pwsh -NoProfile -File ./Build.ps1
```

从仓库构建时，先在本仓库根目录将对应的 NekoDrop 提交检出至空目录 `U`，关闭 Git 自动换行转换，保持工作区干净。将下列命令中的版本号和上游提交哈希替换为实际值，版本号不带 `v` 前缀。

```powershell
python Prepare.py Build 版本号 上游提交哈希
pwsh -NoProfile -File ./Build.ps1
```
