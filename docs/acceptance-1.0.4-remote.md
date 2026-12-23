# PureTalk Harness 1.0.4 远程回归

这份记录针对远程开发阶段，未连接 HDC。后续真实模型和手机测试结果见[真机记录](acceptance-1.0.4-device.md)。

## 桌面复测

在工程根目录使用 PowerShell、Node 24、JDK 17、已有 Gradle 依赖缓存及本地 Edge。使用工程现有的 .hvigor/local-dsh-0.3.0-rc.3 暂存目录，含桌面运行需要的 koffi 和 sharp Windows 依赖。更换暂存目录后应确保其中的 bootstrap.cjs、reply-components.md、ohdsh-api-facade 与 scripts/local-dsh 的版本一致。

```powershell
./scripts/local-python/check-desktop.ps1
node scripts/local-python/check-native.cjs
node scripts/local-python/check-sqlite.cjs
```

第一条执行完整桌面回归，包含 DSH 模拟服务商、Kotlin 解析、无界面浏览器中的真实 CPython WASI、桌面鼠标事件、模拟系统选择器和缓存检查。后两条可单独回归最近改动。check-native.cjs 复用完整测试生成的 .hvigor/run-70.json、104-code.py、104-summary.csv。测试未调用真实模型。桌面柱状图事件使用 AWT 事件分发和生产 Kotlin 命中计算，Kuikly 真机触摸、布局及手势冲突未测。

## 可操作场景

1. 新建普通聊天，问“分析这个 CSV，算平均值和及格率，再导出汇总”。在运行卡选择 [scores.csv](../scripts/local-python/scores.csv)，不要把文件附加到聊天请求。确认得分列 score、及格线 60。运行后点每根柱子和人数表头，分别点开和保存 summary.csv、groups.csv。返回会话应能看到结果且不自动执行。再选 [second.csv](../scripts/local-python/second.csv)，应先提示上次结果，重跑后更新。

| 输入 | 平均分 | 及格率 | 0–59 | 60–79 | 80–100 |
| --- | ---: | ---: | ---: | ---: | ---: |
| scores.csv | 70 | 75% | 1 | 1 | 2 |
| second.csv | 55 | 50% | 2 | 2 | 0 |

桌面回放两组结果及两份文件逐字节检查已通过。测试用 [fixture.py](../scripts/local-python/fixture.py) 是模拟模型回复。真实模型是否主动遵循结构化输出协议未测。

2. 编辑原卡为 `print(6*7` 并运行。点「让 AI 修正」，检查目标地址、模型和全部请求文本。取消不发送，确认后可保留原版或应用修正版。应用不执行，再点重新运行。桌面使用真实语法错误和模拟模型修正版，结果为 42，过程记录显示 v1 语法错误、AI 修正、v2 成功。请求断言只含修正指令、用户可见源码和允许的错误类别及行号，不附带 CSV、文件名、日志、会话或项目资料。代码本身可能包含私密内容，发送前需自行核对。

3. 在会话生成含 table、th、td、pre、code 的 HTML。对照会话预览和文件预览，横向查看宽表和代码，纵向浏览长文，切换源码并保存。解析器测试已通过。仅原生文本静态展示，最多 160 段、每行最多 12 列，复杂布局请查看源码。外部程序打开原始 HTML 不受本应用静态预览控制。

4. 「设置 → 关于 PureTalk Harness」底部显示重庆玲雨栖信息技术有限公司及 [渝ICP备2026029371号](https://beian.miit.gov.cn/)。已核对源代码中的显示文本和系统跳转目标，实际跳转未测。

## 协议与边界

标准输出保留普通文字。首个以 `PT1 ` 开头的独立行用于结果数据，例如以下 Python 语句。

```python
import json
print("PT1 " + json.dumps({"columns": ["分数段", "人数"], "rows": [["0-59", 1], ["60-79", 1], ["80-100", 2]], "bar": True}))
```

最多 4096 字符，2–4 列，1–12 行。柱状图取首列标签和第二列数值，表头点击可排序。数据只用于原生文本和 Canvas。格式错误会降级当前图表，保留普通输出和有效文件。每次运行最多 4 个 UTF-8 CSV、TXT、JSON，合计 256 KiB，只允许简单文件名。新运行替换原卡上次的文件，使用运行编号和卡片归属拒绝过期导出。兼容旧 summary.csv 记录。停止后立即再次运行、超时、迟到回调、越权读写、错误文件与损坏历史回退都已做桌面测试。内存 SQLite 测试首轮聚合 42，第二轮表数 0，没有增加持久数据库或开放脚本权限。

## 改动位置

- scripts/local-dsh 下的 bootstrap.cjs、reply-components.md、check-host.cjs、vendor/ohdsh-api-facade/lib/{index,puretalk,proxy}.js，内置 local-dsh.zip 及 DshRuntimeId.ets。旧版适配层不提供 code.repair，切换外部内核前需确认兼容。
- entry/src/main/resources/rawfile/python/{host,wasi}.js，entry/src/main/ets/hds 下的 PureTalkCode、PureTalkPython、PythonRepair、StaticPage、PureTalkArtifactViewer、PureTalkHdsSettings，pages/Index.ets 及 kuikly/native/PureTalkLocalApi.ets。
- shared/src/commonMain/kotlin/io/github/yukiykchen/dsh 下的 model/RunTable.kt、feature/home/{DshCodeCard,DshMessageRowView,DshStudyPlotView}.kt。
- scripts/local-python 下的样本、回放、回归和暂存脚本，entry/obfuscation-rules.txt 中的持久化字段保留规则。
