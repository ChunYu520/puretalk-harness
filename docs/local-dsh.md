# 鸿蒙本机 DSH

手机端在应用进程内启动 Node.js，DSH Host 与原生会话界面通过带鉴权的本机回环连接通信。在「设置 → 模型服务商」中可添加兼容 Chat Completions 的 HTTPS 服务商。服务商地址和模型 ID 写入内核模型配置，密钥单独通过凭据服务保存。会话使用各自选中的模型。

开发构建时先运行 `pwsh -File scripts/local-dsh/prepare.ps1`。修改 Kotlin 共享层后，在项目根目录运行 `.\gradlew.bat -c settings.ohos.gradle.kts :shared:stageDebugOhosRuntime`，将当前共享库放入 DevEco 工程，然后打包 HAP。`node scripts/local-dsh/check-host.cjs` 使用独立数据目录验证启动、本机鉴权和会话等功能。应用的 DSH 配置和会话保留在私有目录的 `local-dsh/profile` 下。

## 如何更新内核

在「设置 → 内核管理」里检查更新、导入内核或恢复内置内核。

- **检查内核更新**查询 [PureTalk-Kernel](https://github.com/ChunYu520/PureTalk-Kernel/releases)，选择更高的兼容版本。当前为 RC 时也能收到 RC，正式版只接收正式版。确认下载后校验独立的 Actions 签名、版本和 SHA-256，复用导入及试启动回退流程。可打开「自动检查内核更新」，启动时每 24 小时最多查询一次，默认关闭。不会自动安装。
- [GitHub Actions](https://github.com/ChunYu520/PureTalk-Kernel/actions) 每日检查官方 npm latest 和上游同名版本标签，完成适配和桌面模拟服务测试后签名发布。Actions 私钥只保存在该仓库的 PTK_SIGNING_KEY，公钥在 DshActionsKey.ets。旧客户端需先安装包含该公钥的 HAP。工作流仅适用于兼容的 0.3.x 版本，无法自动升级原生库。

- **导入内核**通过系统文件选择器打开受信任的 PureTalk 鸿蒙 ARM64 签名包（`.ptk`）。校验完成后先保存草稿，再完全退出并重新打开应用。导入不会中断当前会话。内核相同只提示校验结果，不重复解压。普通 ZIP、npm 包和桌面安装包不能直接导入。

「设置 → 关于 PureTalk Harness」显示当前运行的内核版本和来源。该页的「检查更新」通过华为应用市场更新整个应用，开发签名和测试渠道可能查不到在架更新。

导入后可在「设置 → 内核管理」选择「下次启动使用内置内核」。若新内核试启动未就绪，下一次完整冷启动回到内置内核。如果新版 HAP 更换内置内核指纹，先使用新版 HAP 自带的内核。回退不会逆转上游对用户数据做过的迁移。请勿卸载应用或清除应用数据来升级。

开发者在仓库根目录操作。先把 `scripts/local-dsh/package.json` 中的 `@deepseek-ai/dsh` 改为目标精确版本。保留上次签名包用于回归比较，先在测试设备用测试数据检查旧会话兼容性。

```powershell
pwsh -File .\scripts\local-dsh\prepare.ps1
node .\scripts\local-dsh\check-host.cjs
node .\scripts\local-dsh\check-composer.cjs
node .\scripts\local-dsh\check-runtime-cache.cjs
pwsh -File .\scripts\local-dsh\package-kernel.ps1
node .\scripts\local-dsh\check-kernel-import.cjs
```

更新依赖时不要带 `-ReuseDependencies`。该开关只适合依赖版本不变、仅改本机适配层时使用。建议使用 Node 24 执行测试。遇到上游插件、协议、预设或原生扩展变化时，先修复兼容性再发布。若改了 Kotlin，按上文重新生成共享库。最后在 DevEco Studio 生成签名 HAP，覆盖安装，验收首次启动、再次启动、旧会话、工具调用、附件和服务商切换。

构建脚本会检查安装的版本，生成 `entry/src/main/resources/rawfile/local-dsh.zip` 和 `DshRuntimeId.ets`。两者配套使用，后者记录内核版本和 ZIP 的 SHA-256。不要单独替换 ZIP。回退时还原原先的依赖版本和适配代码，重新执行上述步骤，以可覆盖安装的应用版本号重新签名。若新内核更改过数据格式，先验证旧内核能否读取。

启动日志可按 `PTKernel` 过滤。首次出现新指纹会记录 `cache=extract`，完整解压到临时目录后再改名。后续启动应记录 `cache=hit`。启动成功后异步清理带有内核文件和完成标记的旧版本目录，`retired` 表示本次清理数量。用户配置及会话在 `profile`，工作文件在 `workspace`，均独立于内核缓存。切换时会短暂同时占用旧内核、新内核和临时 ZIP 的空间。

## 生成可导入包

打包脚本会读取已经准备好的 ZIP，核对 DSH 版本、路径和必要入口，然后生成 `entry/build/default/outputs/default/PureTalk-<版本>.ptk`。文件头包含兼容标记、版本和归档摘要，以及对上述内容的 RSA 签名。导入器使用随 HAP 编译的公钥核对签名，分块计算归档 SHA-256，校验成功才解压。只有已适配当前鸿蒙宿主、Node 和桥接接口的发行包才应签名。需要更换原生运行时、密钥或宿主接口时请发新的签名 HAP。

本机已初始化专用签名密钥，公钥在 `DshKernelKey.ets`。私钥由 Windows 当前账户的 DPAPI 保护，文件为 `keystore/puretalk-kernel-signing.dpapi`。保留原签名环境，不要上传私钥文件。单独复制该文件到其他电脑不能保证可恢复。丢失签名环境时需通过应用更新发布新公钥。仅在首次创建全新签名身份且公私钥均不存在时才使用 `-InitializeKey`。

## 运行时来源

- [DeepSeek Harness](https://github.com/deepseek-ai/deepseek-harness/releases/tag/dsh-v0.3.0-rc.3) `0.3.0-rc.3` 预发布版。依赖源码和许可证随核心资源归档保留。该包声明 Node 版本为 `^24.22.3 || >=26.13.1`。现有鸿蒙嵌入式 Node 低于声明范围，本次构建仅供兼容性测试。升级 libnode 时还需要重新核对 libuv 适配及原生扩展。
- 1.0.4 的 [Python 运行卡及验收说明](acceptance-1.0.4.md) 使用随 HAP 发布的 CPython WASI。DSH 只负责生成回复，内核导入不会替换本机执行器。
- [lakutata/libnode](https://github.com/lakutata/libnode/releases/tag/v24.20.0) 的鸿蒙 ARM64 Node.js `24.20.0`。构建脚本校验发布归档及 ELF 的 SHA-256，并让 libuv 在鸿蒙应用沙箱中走 epoll 回退。
- [DSHM](https://github.com/sol5766/dshm/tree/43294882fe70118f06c4ff6ff389f79dfb579d74) 的 JITless 兼容代码，MIT 许可证随代码保留。原生会话文件锁来自上游 `@deepseek-ai/node-addon-system`，BSD-3-Clause 许可证随源码保留。
- [ohdsh-api-facade](https://github.com/litestartup-com/dsh-api-gateway/tree/f73cc2d83eaab00100f72bf175d0b7d362e71d4f) `0.2.9`，本地适配版本为 `0.2.9-puretalk.1`，兼容 0.3 的模型目录和会话鉴权，MIT 许可证随代码保留。
