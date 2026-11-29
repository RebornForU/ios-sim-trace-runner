// NetNewsWireTraceUITests.swift (v2 — 覆盖浅色 / 深色 / 超大动态字体 Dynamic Type 三重 Apple HIG 环境矩阵)
// 每次用例启动前自动复位回 Feeds 根目录，避免跨用例状态串联，并新增文章阅读页渲染专项录制。

import XCTest

final class NetNewsWireTraceUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = true
    }

    private func launchTargetAppAtFeedsRoot() -> XCUIApplication {
        let app = XCUIApplication(bundleIdentifier: TraceRunConfig.targetBundleID)
        app.launch()
        _ = app.wait(for: .runningForeground, timeout: 15)
        Thread.sleep(forTimeInterval: 2.0)

        // 自动关闭首次启动系统权限弹窗
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for label in ["Allow", "Don’t Allow", "Continue", "OK", "Not Now"] {
            let btn = springboard.buttons[label]
            if btn.exists {
                btn.tap()
                Thread.sleep(forTimeInterval: 0.5)
            }
        }

        // 若上次退出停留在二级页面（如 All Unread / 文章页），自动返回 Feeds 根界面保证每条用例前置状态纯净一致
        for _ in 0..<3 {
            if app.staticTexts["Smart Feeds"].exists || app.cells.matching(NSPredicate(format: "label CONTAINS[cd] 'All Unread'")).firstMatch.exists {
                break
            }
            let backBtn = app.navigationBars.buttons.element(boundBy: 0)
            if backBtn.exists && backBtn.isHittable {
                backBtn.tap()
                Thread.sleep(forTimeInterval: 0.8)
            } else {
                break
            }
        }
        return app
    }

    private func findElement(_ app: XCUIApplication, matchingAny keywords: [String], timeout: TimeInterval = 4.0) -> XCUIElement? {
        for kw in keywords {
            let pred = NSPredicate(format: "label CONTAINS[cd] %@ OR identifier CONTAINS[cd] %@", kw, kw)
            let btn = app.buttons.matching(pred).firstMatch
            if btn.waitForExistence(timeout: timeout) && btn.isHittable {
                return btn
            }
            let cell = app.cells.matching(pred).firstMatch
            if cell.exists && cell.isHittable {
                return cell
            }
            let text = app.staticTexts.matching(pred).firstMatch
            if text.exists && text.isHittable {
                return text
            }
        }
        return nil
    }

    private func navigateBack(_ app: XCUIApplication) {
        let backBtn = app.navigationBars.buttons.element(boundBy: 0)
        if backBtn.exists && backBtn.isHittable {
            backBtn.tap()
        } else {
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.5))
            let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.75, dy: 0.5))
            start.press(forDuration: 0.05, thenDragTo: end)
        }
    }

    private func modeLabels() -> (suffix: String, cn: String) {
        switch TraceRunConfig.appearanceMode {
        case "dark": return ("_dark", "深色模式")
        case "dynamic_type_xl": return ("_dynamic_xl", "超大动态字体 Dynamic Type 模式")
        default: return ("_light", "浅色模式")
        }
    }

    /// 序列 1（三环境全跑）：Feeds -> 进入 All Unread -> 点击第一篇文章查看正文渲染 -> 返回列表
    func test01_BrowseAllUnreadAndOpenArticle() throws {
        let (suffix, modeCN) = modeLabels()
        let app = launchTargetAppAtFeedsRoot()

        let recorder = try TraceRecorder(
            traceId: "sim_v2_nnw_01_article_flow\(suffix)",
            appRepo: TraceRunConfig.targetAppRepo,
            appName: TraceRunConfig.targetAppName,
            featureGoal: "在 iOS 模拟器（\(modeCN)）从 Feeds 进入 All Unread 并打开第一篇文章查看正文排版、对比度与返回交互"
        )

        try recorder.recordStep(
            app: app,
            actionType: "launch",
            actionDesc: "在\(modeCN)下启动 NetNewsWire 进入 Feeds 订阅源主页，检查文字排版、安全区与底部工具栏",
            testCase: self,
            captureBefore: false
        ) {}

        if let unreadCell = findElement(app, matchingAny: ["All Unread", "Today"]) {
            try recorder.recordStep(
                app: app,
                actionType: "tap",
                actionDesc: "点击 All Unread 进入未读文章时间线列表，检查列表项换行、头像对齐与搜索栏布局",
                targetElement: unreadCell,
                testCase: self
            ) {
                unreadCell.tap()
            }

            let firstArticle = app.cells.element(boundBy: 0)
            if firstArticle.waitForExistence(timeout: 5.0) && firstArticle.isHittable {
                try recorder.recordStep(
                    app: app,
                    actionType: "tap",
                    actionDesc: "点击时间线第一篇文章条目进入文章阅读详情页，等待 WebView 正文渲染完成",
                    targetElement: firstArticle,
                    testCase: self,
                    waitAfterSeconds: 2.5
                ) {
                    firstArticle.tap()
                }

                try recorder.recordStep(
                    app: app,
                    actionType: "back_gesture",
                    actionDesc: "点击左上角返回按钮从文章详情页返回未读文章列表",
                    testCase: self
                ) {
                    self.navigateBack(app)
                }
            }
        }

        try recorder.finishAndExport(testCase: self)
    }

    /// 序列 2（三环境全跑）：Feeds -> 打开 Settings 模态页 -> 滑动检查无障碍/大字号排版 -> 点击 Done 关闭
    func test02_SettingsModalAndAccessibilityAudit() throws {
        let (suffix, modeCN) = modeLabels()
        let app = launchTargetAppAtFeedsRoot()

        let recorder = try TraceRecorder(
            traceId: "sim_v2_nnw_02_settings\(suffix)",
            appRepo: TraceRunConfig.targetAppRepo,
            appName: TraceRunConfig.targetAppName,
            featureGoal: "在 iOS 模拟器（\(modeCN)）打开 Settings 模态页检查分组文字截断、对比度并关闭模态页返回"
        )

        try recorder.recordStep(
            app: app,
            actionType: "launch",
            actionDesc: "停留在 Feeds 主页准备点击底部工具栏 Settings 按钮",
            testCase: self,
            captureBefore: false
        ) {}

        if let settingsBtn = findElement(app, matchingAny: ["Settings", "gear", "Preferences"]) {
            try recorder.recordStep(
                app: app,
                actionType: "tap",
                actionDesc: "点击设置按钮弹出 Settings 模态设置页，核查标题、列表行高度与动态字体适配",
                targetElement: settingsBtn,
                testCase: self
            ) {
                settingsBtn.tap()
            }

            try recorder.recordStep(
                app: app,
                actionType: "swipe",
                actionDesc: "在 Settings 模态页向上滑动浏览下方 Appearance 等设置项",
                testCase: self
            ) {
                app.swipeUp()
            }

            if let doneBtn = findElement(app, matchingAny: ["Done", "Close", "Dismiss"], timeout: 3.0) {
                try recorder.recordStep(
                    app: app,
                    actionType: "tap",
                    actionDesc: "点击右上角关闭按钮退出 Settings 模态页并核查主界面恢复情况",
                    targetElement: doneBtn,
                    testCase: self
                ) {
                    doneBtn.tap()
                }
            }
        }

        try recorder.finishAndExport(testCase: self)
    }
}
