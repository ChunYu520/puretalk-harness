# PureTalk Harness

> 把 **DeepSeek Harness（DSH）** 带到鸿蒙的 AI 对话客户端。  
> DeepSeek Harness, ported to HarmonyOS.

PureTalk Harness 由 **重庆玲雨栖信息技术有限公司** 开发，将 DeepSeek Harness 的运行时与本机内核移植到 HarmonyOS，并重新实现了原生 HDS 界面。应用在设备本地运行 DSH 内核，连接用户自行配置的模型服务商（DeepSeek 官方服务或任意兼容 Chat Completions 接口的服务商），会话与配置默认只保存在本机。

- 当前版本：**1.0.2**（versionCode `1000002`）
- 目标系统：HarmonyOS 6 / API 26，设备类型 phone / tablet / 2in1

---

## 截图

| 首页 | 内核插件 | 插件详情 |
| --- | --- | --- |
| ![首页](docs/images/home.jpeg) | ![内核插件](docs/images/plugins.jpeg) | ![插件详情](docs/images/plugin-dialog.jpeg) |

| 会话详情 · 轨迹 | 用户隐私政策 |
| --- | --- |
| ![轨迹](docs/images/trajectory.jpeg) | 通过「设置 → 关于 PureTalk Harness」查看 |

---

## 特性

- **本地 DSH 内核**：内置 Node.js 运行时（`libnode.so`）与 DSH 运行时包，首次启动解压到应用沙箱，通过本机回环 HTTP 接口通信，应用不提供云端会话存储。
- **自带模型服务**：支持 DeepSeek 官方服务与自定义 OpenAI 兼容服务商，模型、API 地址与 API Key 由用户自行配置；API Key 通过系统凭据服务保存。
- **AI 对话与智能体**：流式对话、思考过程、工具调用、子智能体、智能体预设、任务与计划、技能加载。
- **工作区**：按文件夹对会话分组，一个工作区可开多个会话，可新建多个工作区并支持重命名、删除（隐藏）。
- **会话管理**：侧栏右滑呼出、置顶、重命名、分叉、归档、最近删除与恢复；新会话空白状态保护。
- **会话详情**：轨迹（泳道时间线 / 按轮次分组 / 搜索与筛选）、用量与权限、工作区文件、项目资料与笔记。
- **文件与预览**：附件上传、系统文件预览、另存、系统分享；Markdown / 代码 / 网页等产物预览。
- **原生 HDS 界面**：HDS 导航与标题栏、沉浸式渐变模糊顶栏、HDS 菜单与分段控制器、深色玻璃弹窗与开关阻尼动画。
- **隐私合规**：关于页内置用户隐私政策与用户使用条款；接入 AppGallery Connect 隐私管理服务（`privacyManager.requestAppPrivacyConsent`）在首次启动展示系统标准隐私弹窗。

---

## 技术栈

| 层 | 技术 |
| --- | --- |
| 鸿蒙壳与原生 UI | ArkTS / ArkUI，`@kit.UIDesignKit`（HDS）、`@kit.ArkUI`（uiMaterial、bindSheet 等） |
| 共享界面与逻辑 | Kotlin Multiplatform（`shared`，Kuikly UI），编译为 `libshared.so` |
| 本机内核 | Node.js 24.20.0（HarmonyOS arm64 `libnode.so`）+ `@deepseek-ai/dsh` |
| 通信 | 本机 `127.0.0.1` HTTP / WebSocket，Bearer token 鉴权 |
| 构建 | hvigor、Gradle（Kotlin）、DevEco Studio 26.0 |

---

## 仓库结构

```text
.
├─ entry/                  HarmonyOS 应用模块（ArkTS 页面、HDS 组件、原生能力）
│  ├─ src/main/ets/pages/  Index 等页面
│  ├─ src/main/ets/hds/    HDS 风格组件：侧栏、轨迹、弹窗、设置、提示等
│  ├─ src/main/ets/kuikly/ 共享 UI 的原生桥接
│  └─ src/main/resources/  资源（DSH 运行时 zip 不随仓库提交）
├─ shared/                 Kotlin Multiplatform 共享模块（commonMain / ohos）
├─ scripts/local-dsh/      运行时准备脚本（下载 libnode、安装 DSH、打包 zip）
├─ docs/                   设计、验收与本机 DSH 说明
├─ AppScope/               应用级配置（版本号、图标）
├─ build-profile.json5     hvigor 产品与构建配置
├─ docs/images/            README 截图
└─ PureTalk-Kernel/        内核相关子模块（见 .gitmodules）
```

> 运行所需的二进制文件（`entry/libs/` 下的 `libnode.so`、`libshared.so` 以及 `entry/src/main/resources/rawfile/local-dsh-*.zip`）体积较大，已加入 `.gitignore`，需按下面的步骤在本地生成。

---

## 快速开始

### 环境要求

- DevEco Studio 26.0+，HarmonyOS SDK API 26
- JDK 17（Gradle / Kotlin 构建必须使用 JDK 17，JDK 25 会失败）
- Node.js 24（运行 `scripts/local-dsh` 准备脚本）
- 连接一台 HarmonyOS 设备或模拟器（`hdc list targets` 可见）

### 1. 准备本机 DSH 运行时

```powershell
powershell -ExecutionPolicy Bypass -File scripts/local-dsh/prepare.ps1
```

脚本会：

1. 下载并校验 `libnode`（HarmonyOS arm64），生成 `entry/libs/arm64-v8a/libnode.so`；
2. 以 `--os=openharmony --cpu=arm64` 安装 `scripts/local-dsh/package.json` 锁定的 DSH 依赖；
3. 打入移动端补丁（预设、facade、flock 适配）后打包为 `entry/src/main/resources/rawfile/local-dsh-*.zip`。

首次执行需要联网且耗时较长；依赖已存在时可加 `-ReuseDependencies` 跳过 `npm install`。

### 2. 编译共享模块

```powershell
$env:JAVA_HOME = "C:\Program Files\Java\jdk-17"
.\gradlew.bat -c settings.ohos.gradle.kts :shared:stageDebugOhosRuntime --no-daemon
```

产物会复制到 `entry/libs/arm64-v8a/libshared.so`。

### 3. 构建 HAP

使用 DevEco Studio 打开仓库根目录，选择 `entry` 模块与 `default` 产品直接运行；或命令行：

```powershell
$env:DEVECO_SDK_HOME = "C:\Program Files\Huawei\DevEco Studio\sdk"
& "C:\Program Files\Huawei\DevEco Studio\tools\hvigor\bin\hvigorw.bat" `
  --mode module -p product=default -p module=entry@default -p buildMode=debug assembleHap --no-daemon
```

生成物：`entry/build/default/outputs/default/entry-default-signed.hap`（当前约 354 MB）。

### 4. 安装到设备

```powershell
hdc install -r entry/build/default/outputs/default/entry-default-signed.hap
```

首次启动会把 DSH 运行时解压到应用私有目录，需要等待几十秒。

---

## 隐私与合规

- 关于页展示《用户隐私政策》与《用户使用条款》，运营者为重庆玲雨栖信息技术有限公司。
- 首次启动调用系统 **AppGallery Connect 隐私管理服务** 的标准隐私弹窗：
  `privacyManager.requestAppPrivacyConsent(context)`。
- 该能力要求应用在 AppGallery Connect 配置并发布隐私政策 / 用户协议，且使用与 AGC 应用一致的发布签名；`debugKey` 自动签名 + `hdc` 侧载时会返回 `1006700003`，应用会记录日志并跳过，不会阻塞调试。
- 隐私文本中的联系方式：`xingyou163@outlook.com`；注册地址：重庆市璧山区璧青北路1001号附151号。

---

## 已知限制

- 安装包体积较大（约 354 MB），主要来自 `libnode.so`（~109 MB）与 DSH 运行时包（~221 MB）；尚未拆分 HSP。
- 内核插件页已提供独立详情弹窗与开关界面，但宿主机端 `pluginManager.setPluginEnabled` 的实时生效尚未打通，切换后状态可能不会保留。
- 离线调试安装不会弹出官方 AGC 隐私弹窗（原因见「隐私与合规」）。
- 当前仅适配手机竖屏为主的体验，平板与 2in1 仍可使用但未专门优化。

---

## 使用说明（简要）

1. 首次打开应用，阅读并同意隐私政策与使用条款。
2. 进入 **设置 → 模型服务商**：使用 DeepSeek 官方服务并填写 API Key，或添加兼容 Chat Completions 的自定义服务商。
3. 返回首页开始对话；左上角菜单打开侧栏，可新建会话、创建工作区、归档或删除会话。
4. 会话详情（右上角时钟图标）可查看轨迹、用量与权限、工作区文件与项目资料。
5. **设置 → 内核插件** 查看插件运行状态与详情。
6. **设置 → 关于 PureTalk Harness** 查看版本号、隐私政策与使用条款。

---

## 第三方与许可

- 本项目基于 [DeepSeek Harness](https://github.com/deepseek-ai) 的移动端适配移植，运行时包含 `@deepseek-ai/*` 包，遵循其各自许可证。
- `libnode.so` 来自 [lakutata/libnode](https://github.com/lakutata/libnode) 的 HarmonyOS arm64 构建（Node.js 24.20.0）。
- UI 基于 Kuikly（`@kuikly-open/render`）、HarmonyOS Design System（HDS）与 ArkUI 系统能力。
- 本仓库暂未声明统一的开源许可证，第三方组件遵循各自许可证；`scripts/local-dsh/package.json` 中的依赖版本为当前锁定版本。

---

## 联系

重庆玲雨栖信息技术有限公司 · 联系邮箱：xingyou163@outlook.com  
地址：重庆市璧山区璧青北路1001号附151号
