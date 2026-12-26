# 解密轻传 Windows 测试包

1. 在本机新建私人文件夹，把可信来源的 `Unlock.ps1` 和单独收到的 `QingDrop-Test.pfx` 放在一起。密钥无需安装，无密码，请勿上传、转发或提交到仓库。
2. 从轻传仓库对应的 GitHub Actions 构建下载测试附件 ZIP，保留原样。
3. 在 Windows 中右键单击脚本，选择“使用 PowerShell 运行”，然后选择刚下载的 ZIP。也可以在脚本文件夹内打开 PowerShell 执行以下命令，把路径换成实际的附件路径。

```powershell
.\Unlock.ps1 -Path "D:\Downloads\test.zip"
```

如果已解压附件，选择其中的 `.zip.cms` 即可，请把同名的 `.zip.sha256` 放在旁边。校验成功后，脚本会在所选文件旁生成测试包 ZIP。它不会覆盖同名文件，也不会自动安装或运行程序。

支持 Windows PowerShell 5.1（.NET Framework 4.8）及 PowerShell 7。出现错误时，请确认密钥、附件和清单匹配。若系统限制运行脚本，请先核实脚本来源并遵守设备的执行策略。

SHA-256 用于检查解密结果是否与清单一致。清单和附件来自同一处，请核对仓库、构建记录和下载来源。
