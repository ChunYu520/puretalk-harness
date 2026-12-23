# PureTalk Harness 1.0.3 真机验收

记录日期为 2026-12-15。应用版本码 1000003，内置 DSH 0.3.0-rc.2。当前目录不含 Git 元数据，以下使用版本和 SHA-256 识别测试包。

| 产物 | SHA-256 |
|---|---|
| 最终签名调试 HAP | `3124D5A3DC842DFE05DA4E4AC491C0A42DFE13134D87BCA7CA3F1ACB6F016BCA` |
| 内置 ZIP | `836B9BD2FAF903D85954179F112D1B88C273CBA6FCBFADB3D8B129A09B16A107` |
| 同版签名 PTK | `902BA7A55AC35775CCAFCA861EBC849743C4B3DDC3B2FC5790743F6823DF5EF3` |

## 真机与真实服务

各项在同一台鸿蒙手机上分阶段验证。附件修复包的 HAP 摘要以 BD556680 开头，动画包以 173BFF5A 开头。最后一包新增内核导入和应用市场检查，已覆盖安装并启动。三包使用相同的内置 ZIP。

- 从首页发送「为什么局部极大值不一定是最大值？讲完考我一道。」。点图内左右两座峰，点「看矮峰附近」，再点「看全图」，最后点选答案。真实 DeepSeek-V4.1-Flash 返回了讲解、图和题，批改在卡内完成。另一次早期提问模型给了两题，出题数量有波动。换说法也出卡，普通问候未出卡。见 [原题真机录屏](walkthrough.mp4)、[换问法图](paraphrase-graph.jpeg)、[换问法题](paraphrase.jpeg)、[普通闲聊](short30.jpeg)。录屏由手机连续抓帧按时间戳编码，无音频，采样间隔较长，不能逐帧验收 240 ms 动画。
- 长、短回复和深浅主题都做过检查。点「复制」显示成功提示。点「⋯」后分开验证了「另存回复」文件保存成功、「存为笔记」成功和「记住这条」在独立会话提示仅项目可固定。开关菜单不改变列表位置。已恢复原来跟随系统的主题。见 [旧工具栏](before.jpeg)、[新工具栏](after.jpeg)、[悬浮菜单](more.jpeg)、[复制](copy.jpeg)、[笔记](note.jpeg)、[记住](remember.jpeg)。
- 先用 21 字节的测试附件 PT103-A145.md（仅含 PT103_ATTACHMENT_A145）正常发送，再次附上同一文件，输入「断网复测PT103，请只回复恢复成功。」。关闭 Wi-Fi 和移动数据，发送，恢复两个开关，等失败条出现后点「重试原请求」。真机保留文字和附件，只显示一条对应用户消息。回复「恢复成功」，失败条消失，历史仍显示第一次网络错误。[正常发送](online15.jpeg) · [草稿恢复](offline15.jpeg) · [重试后](retry15.jpeg) · [请求记录](requests.log)。最早的 not-dispatched-attachment 是修复前的预检。修复后 77ca7d28-7ed 正常完成，1a039282-2fb 断网，e5f73a87-d76 续答完成。日志未采到中断瞬间，真机未对服务端收到的附件字节作比对。
- 在「设置 → 模型服务商 → DeepSeek 官方服务」用已存凭据测试成功，仅临时改模型 ID 时出现「模型不可用」。未保存错误配置。这项实测在升级内核前完成。探测只构造 Hi，未附加会话。
- 在「设置 → 关于 PureTalk Harness」点击「检查更新」，市场返回「应用市场暂未提供更新」。点「导入内核」能打开系统选择器，格式不兼容时拒绝导入，内置版本仍为 0.3.0-rc.2。[关于页](about.jpeg) · [内核缓存记录](kernel.log)。首次升级解压后回收一份旧内核，再次打开显示 cache=hit。

## 本地或模拟验证

- 卡片解析与判分 11 项测试通过，包含前后正文、坏卡片降级、滑块反转、等高峰和局部采样。
- [模拟接收端记录](synthetic-host.log) 覆盖断网后重试的图片内容比对、重复请求去重、切换服务商未确认时零请求、确认后一次请求。断言检查历史、固定项目资料、文件引用和目标模型的图片能力。目标为纯文本模型时未传图片像素和文件原文。
- `check-composer.cjs` 验证输入框恢复、旧请求状态隔离、预览取消和确认。`check-runtime-cache.cjs` 验证缓存和文件降级逻辑。`check-kernel-import.cjs` 使用实际 PTK 字节和公钥，模拟手机文件系统及解压，验证签名、内容篡改、同包跳过、切换和启动失败回退。

## 未验证与限制

- 设备只配了一家服务商。两家真实服务商的收包比对、第三方自定义服务商真实连接、收到一半正文后断网及项目内固定回复成功尚未实测。没有专门验收屏幕朗读。
- 尚无比当前版本更高的市场版本和另一份不同版本的受信任 PTK，未实测市场弹窗更新、在手机上导入另一版本成功及启动回退。与内置包相同的 PTK 设计为校验后跳过。
- 强制结束应用后失败草稿不能恢复。DSH 0.3.0-rc.2 是预发布版，鸿蒙 Node 24.20.0 低于其声明的 ^24.22.3 或 >=26.13.1，本包仅供测试。

## 本轮改动文件

- 工程与更新说明涉及 `.gitignore`、`docs/local-dsh.md` 及本验收目录。
- `entry/src/main/ets/` 下修改了 `pages/Index.ets`、`hds/PureTalkHdsSettings.ets`、`hds/PureTalkUiHost.ets`、`kuikly/modules/KRBridgeModule.ets` 及 `kuikly/native/` 下的 `DshLocalHost.ets`、`DshRuntimeId.ets`、`DshKernelImport.ets`、`DshKernelKey.ets`、`PureTalkLocalApi.ets`。
- Kotlin 共享层涉及 `DshInlineChoiceView.kt`、`DshMessageRowView.kt`、`DshHomePage.kt`、`DshStreamingTurnController.kt`、`DshStudyCardsView.kt`、`DshStudyPlotView.kt`、`DshHostWireProtocol.kt`、`DshStudyComponents.kt`、`DshMarkdownView.kt`、`DshInlineComponentsTest.kt` 及两份 reply SVG，鸿蒙资源同步至 resfile/common。
- `scripts/local-dsh/` 下涉及 `package.json`、`prepare.ps1`、`write-runtime-id.ps1`、`package-kernel.ps1`、`patch-attachments.cjs`、`bootstrap.cjs`、`transport.cjs`、`reply-components.md`、上述测试脚本及 `check-host.cjs`。内置 ohdsh-api-facade 修改了 `package.json` 和 `lib/{adapter,index,puretalk}.js`。生成的内核归档为 `entry/src/main/resources/rawfile/local-dsh.zip`。
