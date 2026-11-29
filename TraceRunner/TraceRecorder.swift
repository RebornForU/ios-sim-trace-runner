// TraceRecorder.swift (v2 — 对齐 Apple 官方 Xcode Testing / XCTest 文档最佳实践)
// 核心特性：
// 1. 使用 XCTContext.runActivity(named:block:) 按步骤分层归档 .xcresult 测试活动与截图附件；
// 2. 在 Swift 端先行过滤无语义空壳 Other 容器与十六进制指针，再截取高密度视图层级树（避免深层模态页被截断）；
// 3. 集成 Apple 官方 iOS 17+ app.performAccessibilityAudit(for: .all) 非阻断审计采集器，
//    同步记录系统原生无障碍告警（contrast / textClipped / hitRegion / dynamicType 等），支撑“苹果原生审计 vs 多模态常识预言机”互补分析；
// 4. 导出 100% 兼容 Windows/Python 端 schemas.ExecutionTrace 的标准 trace.json。

import Foundation
import XCTest

struct RecordedUIElement: Codable {
    let element_type: String
    let identifier: String
    let label: String
    let frame: [Double]?
}

struct RecordedStep: Codable {
    let step_id: Int
    let action_type: String
    let action_desc: String
    let target_element: RecordedUIElement?
    let screenshot_before: String?
    let screenshot_after: String
    let ui_hierarchy_snippet: String?
    let accessibility_audit_issues: [String]
}

struct RecordedTrace: Codable {
    let trace_id: String
    let app_repo: String
    let app_name: String
    let ios_version: String
    let device_model: String
    let feature_goal: String
    let steps: [RecordedStep]
    let ground_truth_is_bug: Bool
}

final class TraceRecorder {
    private let traceId: String
    private let appRepo: String
    private let appName: String
    private let deviceModel: String
    private let iosVersion: String
    private let featureGoal: String
    private let groundTruthIsBug: Bool
    private let outputDir: URL
    private let screenshotsDir: URL
    private var steps: [RecordedStep] = []
    private var stepCounter: Int = 0

    init(
        traceId: String,
        appRepo: String,
        appName: String,
        featureGoal: String,
        deviceModel: String = TraceRunConfig.deviceModel,
        iosVersion: String = TraceRunConfig.iosVersion,
        groundTruthIsBug: Bool = false,
        baseOutputDir: URL? = nil
    ) throws {
        self.traceId = traceId
        self.appRepo = appRepo
        self.appName = appName
        self.deviceModel = deviceModel
        self.iosVersion = iosVersion
        self.featureGoal = featureGoal
        self.groundTruthIsBug = groundTruthIsBug

        let preferredRoot = baseOutputDir ?? URL(fileURLWithPath: TraceRunConfig.outputRootPath, isDirectory: true)
        let candidateDir = preferredRoot.appendingPathComponent(traceId, isDirectory: true)
        let candidateShots = candidateDir.appendingPathComponent("screenshots", isDirectory: true)

        do {
            try FileManager.default.createDirectory(at: candidateShots, withIntermediateDirectories: true)
            self.outputDir = candidateDir
            self.screenshotsDir = candidateShots
        } catch {
            let fallbackDir = FileManager.default.temporaryDirectory.appendingPathComponent(traceId, isDirectory: true)
            let fallbackShots = fallbackDir.appendingPathComponent("screenshots", isDirectory: true)
            try FileManager.default.createDirectory(at: fallbackShots, withIntermediateDirectories: true)
            self.outputDir = fallbackDir
            self.screenshotsDir = fallbackShots
        }
    }

    private func captureScreenshot(name: String, activity: XCTActivity?) throws -> String {
        let shot = XCUIScreen.main.screenshot()
        let filename = "\(name).png"
        let fileURL = screenshotsDir.appendingPathComponent(filename)
        try shot.pngRepresentation.write(to: fileURL)

        if let act = activity {
            let attachment = XCTAttachment(screenshot: shot)
            attachment.name = "\(traceId)_\(filename)"
            attachment.lifetime = .keepAlways
            act.add(attachment)
        }
        return "screenshots/\(filename)"
    }

    /// Swift 端结构化语义精简视图树：先剥离无 label/identifier 的 Other 空壳与 0x 指针，再裁剪，保障模态页与深层按钮完整入树
    private func captureHierarchySnippet(app: XCUIApplication, maxChars: Int = 4000) -> String {
        let raw = app.debugDescription
        let keepPrefixes = [
            "Application", "Window", "NavigationBar", "TabBar", "Toolbar",
            "Button", "StaticText", "Cell", "TextField", "SecureTextField",
            "SearchField", "Switch", "Slider", "Picker", "Alert", "Sheet",
            "Popover", "WebView", "Link", "Menu", "MenuItem"
        ]
        let hexRegex = try? NSRegularExpression(pattern: ",\\s*0x[0-9a-fA-F]+")
        var kept: [String] = []
        var prev = ""

        for rawLine in raw.split(separator: "\n", omittingEmptySubsequences: true) {
            var line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("→") {
                line = String(line.dropFirst()).trimmingCharacters(in: .whitespaces)
            }
            if line.isEmpty || line.hasPrefix("Attributes:") || line.hasPrefix("Element subtree:") {
                continue
            }
            let hasSemantic = line.contains("label:") || line.contains("identifier:") || line.contains("value:")
                || line.contains("Selected") || line.contains("Disabled") || line.contains("Focused")
            let startsCore = keepPrefixes.contains { line.hasPrefix($0) }
            if !hasSemantic && (line.hasPrefix("Other,") || line.hasPrefix("Image,") || line.hasPrefix("CollectionView,") || line.hasPrefix("ScrollView,") || !startsCore) {
                continue
            }
            if let regex = hexRegex {
                let range = NSRange(line.startIndex..<line.endIndex, in: line)
                line = regex.stringByReplacingMatches(in: line, range: range, withTemplate: "")
            }
            if line == prev { continue }
            prev = line
            kept.append(line)
        }

        let joined = kept.joined(separator: "\n")
        return joined.count <= maxChars ? joined : String(joined.prefix(maxChars))
    }

    /// 非阻断运行 Apple 官方 iOS 17+ Accessibility Audit，收集原生无障碍/对比度/文本截断告警
    private func runNonBlockingAccessibilityAudit(app: XCUIApplication, maxIssues: Int = 8) -> [String] {
        var collected: [String] = []
        if #available(iOS 17.0, *) {
            do {
                try app.performAccessibilityAudit(for: .all) { issue in
                    let desc = issue.compactDescription.trimmingCharacters(in: .whitespacesAndNewlines)
                    let elemDesc = issue.element?.label ?? ""
                    let entry = elemDesc.isEmpty ? desc : "\(desc) [element='\(elemDesc)']"
                    if !entry.isEmpty && !collected.contains(entry) && collected.count < maxIssues {
                        collected.append(entry)
                    }
                    // 返回 true 表示已记录该审计项且不中断 UI 测试执行
                    return true
                }
            } catch {
                // 忽略个别页面短暂动画态的审计异常，确保轨迹录制不断流
            }
        }
        return collected
    }

    /// 包装并记录单个用户交互步骤（使用 XCTContext.runActivity 分组 + 截图 + 精简视图树 + Apple 无障碍审计）
    func recordStep(
        app: XCUIApplication,
        actionType: String,
        actionDesc: String,
        targetElement: XCUIElement? = nil,
        testCase: XCTestCase? = nil,
        waitAfterSeconds: TimeInterval = 1.5,
        captureBefore: Bool = true,
        runAccessibilityAudit: Bool = true,
        action: () -> Void
    ) throws {
        stepCounter += 1
        let currentStepId = stepCounter
        var capturedError: Error?

        XCTContext.runActivity(named: "Step \(currentStepId) [\(actionType)]: \(actionDesc)") { activity in
            do {
                var beforePath: String? = nil
                if captureBefore {
                    beforePath = try self.captureScreenshot(
                        name: String(format: "step_%02d_before", currentStepId),
                        activity: activity
                    )
                }

                let elemSummary: RecordedUIElement? = targetElement.flatMap { el in
                    guard el.exists else { return nil }
                    let f = el.frame
                    return RecordedUIElement(
                        element_type: "\(el.elementType.rawValue)",
                        identifier: el.identifier,
                        label: el.label,
                        frame: [
                            Double((f.origin.x * 10).rounded() / 10),
                            Double((f.origin.y * 10).rounded() / 10),
                            Double((f.size.width * 10).rounded() / 10),
                            Double((f.size.height * 10).rounded() / 10),
                        ]
                    )
                }

                action()
                Thread.sleep(forTimeInterval: waitAfterSeconds)

                let afterPath = try self.captureScreenshot(
                    name: String(format: "step_%02d_after", currentStepId),
                    activity: activity
                )
                let hierarchy = self.captureHierarchySnippet(app: app)
                let auditIssues = runAccessibilityAudit ? self.runNonBlockingAccessibilityAudit(app: app) : []

                self.steps.append(
                    RecordedStep(
                        step_id: currentStepId,
                        action_type: actionType,
                        action_desc: actionDesc,
                        target_element: elemSummary,
                        screenshot_before: beforePath,
                        screenshot_after: afterPath,
                        ui_hierarchy_snippet: hierarchy,
                        accessibility_audit_issues: auditIssues
                    )
                )
            } catch {
                capturedError = error
            }
        }

        if let err = capturedError {
            throw err
        }
    }

    @discardableResult
    func finishAndExport(testCase: XCTestCase? = nil) throws -> URL {
        let trace = RecordedTrace(
            trace_id: traceId,
            app_repo: appRepo,
            app_name: appName,
            ios_version: iosVersion,
            device_model: deviceModel,
            feature_goal: featureGoal,
            steps: steps,
            ground_truth_is_bug: groundTruthIsBug
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(trace)
        let jsonURL = outputDir.appendingPathComponent("trace.json")
        try data.write(to: jsonURL)

        XCTContext.runActivity(named: "Export trace.json (\(traceId))") { activity in
            let attachment = XCTAttachment(data: data, uniformTypeIdentifier: "public.json")
            attachment.name = "\(traceId)_trace.json"
            attachment.lifetime = .keepAlways
            activity.add(attachment)
        }
        print("[TraceRecorder] Exported \(steps.count)-step trace to: \(outputDir.path)")
        return outputDir
    }
}
