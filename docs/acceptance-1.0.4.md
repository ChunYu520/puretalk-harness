# PureTalk Harness 1.0.4 本机代码与静态预览验收

> 下文记录的是首轮构建。当前版本的多产物、AI 修正、静态网页及回归命令请看[远程回归记录](acceptance-1.0.4-remote.md)。

## 交给独立验收者

使用现有工程构建的 entry/build/default/outputs/default/entry-default-signed.hap。版本 1.0.4，versionCode 1000004，包名 com.yuki.puretalk，调试签名，arm64。包长 242696575 字节。SHA-256 为 40C129C795665B74662579CE20C74353F21AA4DDE9907663B79D65338A3E24EE。请记录设备、系统、应用版本、模型、各步结果和失败位置。使用测试账号，不使用真实成绩或私聊。

1. 安装本次签名包。在「设置 → 关于」确认应用版本与内核 0.3.0-rc.3。准备 UTF-8 文件 [scores.csv](../scripts/local-python/scores.csv)，内容如下。可在手机上自行创建，不依赖工程或电脑。

```csv
name,score
A,40
B,60
C,80
D,100
```

2. 从首页新建普通聊天，用已配置的模型问「分析这个 CSV，算平均值和及格率，再导出汇总」。不要先在聊天输入框上传文件。文件留在手机，等助手给出 Python 运行卡再点「选择本地 CSV」。如模型要求表头，告知成绩列为 score、60 分及格。记录首轮是否自然出卡。额外提示后才出现应单独记录。
3. 展开「代码与日志」，核对使用 input.csv、summary.csv 和标准库。点「复制」验证剪贴板，点「保存代码」检查 main.py。选 scores.csv 后断网，点「运行」。验收应看到平均值 70、及格率 75%。点「保存 summary.csv」，用文件应用打开核对数值。若模型给出了错误算法，原样记录错误。
4. 回到会话列表再打开，重启后再打开。结果和汇总应可再次保存，没有自动执行。冷启动后需重新选择输入。另开测试会话不能复用前一张卡的输入或结果。
5. 在同一张卡点「编辑」，分别改为以下三段，点「应用修改」不会执行，须再点「运行」。先试 x=，应见 SyntaxError。再试 while True: pass，等到超时。重跑同一死循环并点「停止」，应为已取消。期间聊天应可滚动。最后改为 print(6*7)，重跑应见 42。点请 AI 修正只应准备草稿，联网发出前检查草稿中有无不想分享的数据。结束后恢复网络。
6. 分别尝试写 input.csv、读 ../other.csv、读 /etc/passwd、创建 socket.socket()、import pandas 和 bytearray(90000000)。应失败且下一次可以正常运行。只用合成数据验证。运行器不接收真实用户目录、密钥、聊天历史或网络句柄。
7. 在普通对话请求生成含标题和内联颜色的 HTML。点「静态预览」，确认可见标题。用编辑添加脚本、外链图片、iframe 和自动跳转标签，确认只显示静态文字，不联网、不跳转。在「保存 HTML」后核对原始文件。另从会话产物打开 .html，检查预览与源码切换。导出的原始 HTML 在外部浏览器打开时不受应用预览限制。
8. 独立验收只看签名包和上述步骤，不修改代码。当前 HDC 为 [Empty]，安装、鸿蒙 ArkWeb、系统文件选择器、真实模型、离线手机、独立复测均未验收。此包属于测试候选，不能据此宣称真机发布通过。

## 实现与取舍

- 既有 1.0.3 HAP 的 local-dsh.zip 摘要匹配 rc.2，rc.3 原先为独立签名 PTK。1.0.4 使用已验签 rc.3 归档，更新 bootstrap.cjs 及 reply-components.md，保留移动端禁用项。包内 ZIP SHA-256 为 5ae7e010078eb8d5a17404e5774ca411c804d1e8c81fc7fc6b5ab6dd225c9a6a。标准预设保留 tool-fs，禁用 Bash、PowerShell、文件搜索和工作流，PTC 工作流执行也关闭。应用未解除 subprocess 限制。已有自定义 AGENTS.md 不强行覆盖，可能影响模型主动出卡。
- 未把原生 ARM64 CPython 链入应用。现有工程没有验证过的原生进程文件和系统调用隔离，直接嵌入无法满足本次权限要求，没有测量该路线包体。选用 [VMware Labs CPython 3.12.0 WASI](https://github.com/vmware-labs/webassembly-language-runtimes/releases/tag/python%2F3.12.0%2B20231211-040d5a6) 的 python-3.12.0-wasi-sdk-20.0.tar.gz。通过上游 SHA-256 校验，移除调试段并将内存最大值设为 1024 页，保留许可证。版本较旧，正式分发前建议复核运行时版本和依赖安全更新。
- Python 仅随 HAP 签入。可信本地 ArkWeb 页面加载固定的 WASM，禁网、禁文件、禁持久化，无 JS 代理。每次在独立 Worker 内实例化，WASI 只有内存文件与基础计时、随机数等接口，其他调用拒绝。没有从用户代码到 JS 或 Node 的接口。运行前探测标准库、只读输入、产物、越权和 socket。检测失败则不执行用户代码。停止或 8 秒超时销毁 Worker，外层还有 22 秒启动保护。资源限制为线性内存 64 MiB、代码 32 KiB、输入 512 KiB、日志 16 KiB、产物 256 KiB。线性内存不等于整个 Web 渲染进程的内存。仅支持标准库子集和单个 UTF-8 CSV，无通用 JS、装包或 Excel。
- 临时文件仅在本次 WASI 内存映射存在。应用侧可保留最多四个已选择的只读副本用于手动重跑，移除或页面销毁后释放。普通聊天附件仍走原有模型发送链路，运行卡选择的 CSV 不会自动发给模型。按会话、回复内容标识、重复序号、代码位置及原始代码计算记录键。私有 local-results 目录保存最新的代码、脱敏输出及汇总，手动导出复用 saveConversationFile。编辑或重跑会替换原结果，重要汇总请先保存。未做独立版本历史、删除会话后孤立结果清理或自动上传。错误修复会将代码和部分日志填入草稿，未做自动差异视图。
- 静态 HTML 产物经受限解析后使用 ArkUI Text 显示，支持标题、段落、列表、标签样式及部分内联颜色和字号。最多解析前 64 Ki 字符与约 160 段。复杂 CSS、图像、脚本与动态交互不支持。

## 本机可重复检查

1. 在工程根目录，使用 Node 24。运行资源已随工程保存。若需重建，把公开发布压缩包存为 .hvigor/py104/python.tgz，解压至同目录，执行 node scripts/local-python/package.cjs。脚本校验归档、WASM、标准库三个摘要。裁剪后 WASM 9641080 字节，标准库 3598015 字节，Base64 捆绑资源 17652159 字节。
2. 运行 node scripts/local-python/check.cjs。实际 CPython 在桌面 Worker 中执行，固定 CSV 输出通过。语法错误、只读输入、非法路径、环境变量、socket、内存、日志、产物上限、超时、手动停止与重跑通过。该测试执行器没有读取宿主密钥。
3. 用 scripts/local-dsh/prepare.ps1 准备本地运行时，或按本轮做法将 HAP 中的 local-dsh.zip 解压到 .hvigor/local-dsh-0.3.0-rc.3，在该测试目录补齐 Windows 专用 koffi 和 sharp 助手。不要打包 Windows 助手。运行 node scripts/local-dsh/check-host.cjs。实际 rc.3、模拟服务商、普通 session.prompt 和 history 回放，会话、附件、切换服务商、工具调用及 CSV 指令检查通过。
4. 运行 scripts/local-python/check-cards.ps1，再运行 node scripts/local-python/check-browser.cjs "C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe"。实际 Kotlin 解析回放，混合围栏、坏卡及未闭合代码回退通过。实际桌面 Edge 执行卡片代码，冷启动首轮约 331 ms（含运行器自检和轮询，未计页面加载），首次用户 Worker 内编译到执行结束约 128 ms。语法错误、8 秒超时、停止后重跑通过。产物重读为 mean,pass_percent 和 70,75。
5. 运行 node scripts/local-python/check-native.cjs。用模拟 ArkUI 文件选择器和桥接验证输入授权绑定、结果重开、跨会话隔离、编辑、导出与 HTML 解析。另跑 check-composer.cjs、check-runtime-cache.cjs 和 rc.3 签名包导入测试，均通过。上述测试没有测量手机内存、耗电和启动耗时。
6. JDK 17 运行 .\gradlew.bat -c settings.ohos.gradle.kts :shared:stageDebugOhosRuntime --offline，再用 DevEco 的 assembleHap 构建 debug。已核对包内 Python 资源与 local-dsh.zip 摘要、libshared.so 中 localCode、module.json 版本，hap-sign-tool verify-app 验签成功。
