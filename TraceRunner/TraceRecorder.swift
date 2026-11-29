// TraceRecorder.swift
// iOS XCUITest 轻量执行序列采集器（与 Windows/Python 端 schemas.ExecutionTrace 100% 协议兼容）
// 功能：在真实 Apple Silicon macOS + Xcode iOS 模拟器中，捕获每一步交互前/后截图（XCUIScreen）、
// 控件定位摘要（XCUIElement）与真实视图层级树（app.debugDescription），并导出标准 trace.json。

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
            // 若受容器权限限制则自动回退至模拟器临时目录
            let fallbackDir = FileManager.default.temporaryDirectory.appendingPathComponent(traceId, isDirectory: true)
            let fallbackShots = fallbackDir.appendingPathComponent("screenshots", isDirectory: true)
            try FileManager.default.createDirectory(at: fallbackShots, withIntermediateDirectories: true)
            self.outputDir = fallbackDir
            self.screenshotsDir = fallbackShots
        }
    }

    private func captureScreenshot(name: String, testCase: XCTestCase?) throws -> String {
        let shot = XCUIScreen.main.screenshot()
        let filename = "\(name).png"
        let fileURL = screenshotsDir.appendingPathComponent(filename)
        try shot.pngRepresentation.write(to: fileURL)

        if let tc = testCase {
            let attachment = XCTAttachment(screenshot: shot)
            attachment.name = "\(traceId)_\(filename)"
            attachment.lifetime = .keepAlways
            tc.add(attachment)
        }
        return "screenshots/\(filename)"
    }

    /// 规范化裁剪 app.debugDescription 视图树，保留真实控件类型、label、identifier 与坐标框架
    private func captureHierarchySnippet(app: XCUIApplication, maxChars: Int = 2500) -> String {
        let raw = app.debugDescription
        let compactLines = raw
            .split(separator: "\n", omittingEmptySubsequences: true)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        let joined = compactLines.joined(separator: "\n")
        if joined.count <= maxChars {
            return joined
        }
        return String(joined.prefix(maxChars))
    }

    /// 包装并记录单个用户交互步骤（自动抓取操作前/后截图、XCUIElement 坐标及视图层级树）
    func recordStep(
        app: XCUIApplication,
        actionType: String,
        actionDesc: String,
        targetElement: XCUIElement? = nil,
        testCase: XCTestCase? = nil,
        waitAfterSeconds: TimeInterval = 1.2,
        captureBefore: Bool = true,
        action: () -> Void
    ) throws {
        stepCounter += 1
        var beforePath: String? = nil
        if captureBefore {
            beforePath = try captureScreenshot(name: String(format: "step_%02d_before", stepCounter), testCase: testCase)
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

        let afterPath = try captureScreenshot(name: String(format: "step_%02d_after", stepCounter), testCase: testCase)
        let hierarchy = captureHierarchySnippet(app: app)

        steps.append(
            RecordedStep(
                step_id: stepCounter,
                action_type: actionType,
                action_desc: actionDesc,
                target_element: elemSummary,
                screenshot_before: beforePath,
                screenshot_after: afterPath,
                ui_hierarchy_snippet: hierarchy
            )
        )
    }

    /// 导出标准 trace.json，并同步以 XCTAttachment 备份到 xcresult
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

        if let tc = testCase {
            let attachment = XCTAttachment(data: data, uniformTypeIdentifier: "public.json")
            attachment.name = "\(traceId)_trace.json"
            attachment.lifetime = .keepAlways
            tc.add(attachment)
        }
        print("[TraceRecorder] Exported \(steps.count)-step trace to: \(outputDir.path)")
        return outputDir
    }
}
