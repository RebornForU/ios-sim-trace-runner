# iOS Simulator XCUITest Trace Recorder (Standalone CI Kit)

本目录是一个**零密钥、零隐私、零版权文件**的极简独立采集套件，专门用于在 **GitHub Actions 官方 Apple Silicon macOS + Xcode iOS 模拟器** 上自动编译开源零泄漏测试目标应用（`Ranchero-Software/NetNewsWire`），运行 `TraceRecorder.swift` 录制包含 **真实 XCUIScreen 截图 + `XCUIElement` 坐标 + `app.debugDescription` 视图层级树** 的标准 `ExecutionTrace` 序列。

---

## 目录清单（共 6 个纯代码/配置文件，不含任何密钥或论文文档）

- `.github/workflows/ios_sim_record.yml`：GitHub Actions 流水线（`macos-26`，最小只读权限 `contents: read`，Artifact 3 天自动销毁）
- `project.yml`：XcodeGen 工程配置（自动生成 `TraceRunner.xcodeproj`，无需苹果开发者证书签名）
- `TraceRunner/TraceRecorder.swift`：XCUITest 序列采集核心类
- `TraceRunner/NetNewsWireTraceUITests.swift`：覆盖浅色/深色共 5 条多步真实交互录制用例
- `TraceRunner/DummyHostApp.swift`：XCUITest 所需最小壳应用
- `TraceRunner/TargetConfig.swift`：运行时目标配置占位文件

---

## Windows 端 4 步运行指南（全程免费、无需 Mac）

### 第 1 步：在 GitHub 新建一个空白公开仓库
1. 打开 https://github.com/new
2. 仓库名建议填写：`ios-sim-trace-runner`
3. 选择 **Public（公开）**（GitHub Actions 公开仓库免费使用 Apple Silicon macOS 运行器）
4. **不要勾选** Add README / .gitignore，点击 **Create repository**。

### 第 2 步：在本地仅推送这一个干净子目录（绝不碰 `D:\毕业设计` 其他文件）
在 Windows PowerShell 中执行（把 `<你的GitHub用户名>` 换成你自己的用户名）：

```powershell
cd D:\毕业设计\03_原型代码\ios_sim_ci_kit
git init -b main
git add .
git status   # 确认只包含上述 6 个纯代码文件，绝对没有 .env 或 PDF！
git commit -m "Add standalone XCUITest iOS simulator trace recorder"
git remote add origin https://github.com/<你的GitHub用户名>/ios-sim-trace-runner.git
git push -u origin main
```

### 第 3 步：在 GitHub Actions 查看构建并下载录好的轨迹
1. 打开你新建仓库的 **Actions** 标签页，等待 `Record Real iOS Simulator Traces (XCUITest)` 跑完（约 8–15 分钟，首次编译 NetNewsWire 需拉取 SwiftPM 依赖）。
2. 运行变成绿勾后，拉到页面最下方的 **Artifacts**，点击下载 `ios-simulator-xcuitest-traces.zip`。
3. 解压到你本地 Windows 目录：`D:\毕业设计\04_数据与评测\eval_traces_sim\`。
4. 下载完成后，你可以随时在 GitHub 仓库 Settings 里把 `ios-sim-trace-runner` 改为 **Private** 或直接删除。

### 第 4 步：回本地 Windows 跑“纯截图 vs 截图+视图树”消融实验
把解压出来的轨迹目录交给本地现有的 `sequence_oracle_detector.py` / `run_evaluation.py` 分析，即可完整补齐任务书要求的 **Xcode 模拟器 + Swift/XCUITest + 视图层级树** 闭环！
