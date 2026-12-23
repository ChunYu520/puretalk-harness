# PureTalk Harness 1.0.4 真机记录

测试时间为 2026 年 12 月 16 日至 17 日。设备为 HUAWEI Mate 60（BRA-AL00），系统 7.0.0.111(SP10C00E111R5P3)，应用 1.0.4 / 1000004，内置 DSH 0.3.0-rc.3。本轮连续覆盖安装多个调试构建，未清空用户数据。记录按实际验证时的版本区分。

## 真机结果

- 最初启动失败。系统解压器报 unzOpen -103。发现 6 个空文件本地头与目录的压缩信息不一致。改为顺序重建归档，30,339 个条目逐一核对。真机首次解压成功，后续启动的 PTKernel 日志显示 cache=hit。
- 缺密钥时看到了欢迎页、服务商配置和稍后配置。用户在设备上自行配置后重启跳过引导。增加分段淡入和退出过渡后没有删除用户密钥，未实测空配置下的最终引导动画。空配置、官方密钥、自定义密钥分支通过桌面测试。
- 真实模型 DeepSeek-V4.1-Flash 从普通会话生成了 Python 代码。第一次生成前模型尝试读取尚不存在的工作区 input.csv，随后正常生成运行卡。两份合成 CSV 均从卡内手选。平均分与及格率依次为 70 / 75% 和 55 / 50%。模型采用 5 个分数段，分别为 90 分以上、80–89、70–79、60–69、60 分以下。人数由 1、1、0、1、1 变成 0、0、1、1、2。点柱子更新数值，点表头按人数排序。两个文件均可预览，summary.csv 经系统保存并读回，含 4 条有效记录、平均分 70、及格人数 3、及格率 75%。重启后第二次结果和文件仍在。
- 模型生成错误示例 print(6*7，运行得到 SyntaxError。确认预览仅有修正指令、错误类别与行号、代码。第一次停留在差异页时进程退出，未查到对应崩溃记录，原因未确定。复测得到修正版 print(6*7)，点击应用后停在 v2 待重跑，手动重跑显示 42。原卡改为死循环，分别得到已取消及 8 秒超时。随后手动编辑为 assert 6*7==42，成功运行。输入法曾将括号转换为全角符号，编辑 Python 建议使用英文标点。
- 模型生成的 HTML 成绩表与 pre 在聊天内静态显示，切换源码正常；page.html 保存后大小 517 字节。关于页公司和备案号正确，点击进入系统浏览器，检测到工信部地址或标题。脚本拦截与异常 HTML 用桌面解析器测试。
- 实时日志版使用已准备好的 6 步脚本。开始前检查飞行模式已打开，NetId 为 0、ConnStat 为 0，断网运行中看到 Step 1 至 Step 5。最后一次离线截图仍在运行。恢复网络后确认成功结果为 Step 1 至 Step 6 和 42。飞行模式已关闭，网络恢复 IsAvailable 1。又一次手动停止后保留 Step 1 至 Step 3。未在断网完成瞬间单独截取终态，未做完整手机隔离审计。
- 最终调试包在同一会话中恢复取消记录并成功重跑，执行中显示 Step 1 和 Step 2，收起显示 Step 4、5、6 和 42，展开可见完整日志和运行记录。代码、日志和文件预览使用同一淡入滑动过渡；真机点按代码和日志展开、收起，文件动画未单独复测。

## 证据和范围

本地截图和导出样本在 [work/acceptance-104](../work/acceptance-104/)。最终安装的 entry/build/default/outputs/default/entry-default-signed.hap 为调试签名，243307978 字节，较首轮 242696575 字节增加 611403 字节。SHA-256 为 AD9B15FA735C6BEC4C449BFAF7F441674071EAF4C770F87531A6B4716C8BBDE8。SDK 验签通过。未提交应用市场，未进行独立验收人复测。

本轮关键改动位于 scripts/local-python/restage.ps1、check-zip.cjs、check-welcome.cjs、check-browser.cjs，entry/src/main/ets/hds/ProviderWelcome.ets、PureTalkSettingsSheet.ets、PureTalkPython.ets、PureTalkCode.ets、PythonRepair.ets、PureTalkArtifactViewer.ets、pages/Index.ets、kuikly/modules/KRBridgeModule.ets，entry/src/main/resources/rawfile/python 下的 host.js 和 wasi.js，以及共享层 DshHomePage.kt、DshCodeCard.kt、RunTable.kt。远程测试方法见[桌面回归](acceptance-1.0.4-remote.md)。
