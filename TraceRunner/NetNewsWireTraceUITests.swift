// NetNewsWireTraceUITests.swift
// 在真实 Xcode iOS 模拟器中驱动开源零泄漏评测应用 Ranchero-Software/NetNewsWire，
// 录制多条包含真实 XCUIScreen 截图、XCUIElement 坐标与 app.debugDescription 视图树的标准执行序列。

import XCTest

final class NetNewsWireTraceUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = true
    }

    private func launchTargetApp() -> XCUIApplication {
        let app = XCUIApplication(bundleIdentifier: TraceRunConfig.targetBundleID)
        app.launch()
        _ = app.wait(for: .runningForeground, timeout: 15)
        Thread.sleep(forTimeInterval: 2.0)

        // 自动处理首次启动可能出现的系统权限/通知弹窗
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for label in ["Allow", "Don’t Allow", "Continue", "OK", "Not Now"] {
            let btn = springboard.buttons[label]
            if btn.exists {
                btn.tap()
                Thread.sleep(forTimeInterval: 0.6)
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
            // 兜底执行 iOS 原生左边缘右滑返回手势
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.5))
            let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.75, dy: 0.5))
            start.press(forDuration: 0.05, thenDragTo: end)
        }
    }

    /// 序列 1（浅色或深色）：启动 Feeds 主页 -> 点击进入 Today 智能分组 -> 返回 Feeds 主页
    func test01_FeedsToTodayAndBack() throws {
        let mode = TraceRunConfig.appearanceMode
        let suffix = mode == "dark" ? "_dark" : "_light"
        let modeCN = mode == "dark" ? "深色" : "浅色"
        let app = launchTargetApp()

        let recorder = try TraceRecorder(
            traceId: "sim_nnw_01_feeds_today\(suffix)",
            appRepo: TraceRunConfig.targetAppRepo,
            appName: TraceRunConfig.targetAppName,
            featureGoal: "在 iOS 模拟器（\(modeCN)模式）启动 NetNewsWire 进入订阅源首页，点击查看 Today 今日资讯列表并返回主页"
        )

        try recorder.recordStep(
            app: app,
            actionType: "launch",
            actionDesc: "启动 NetNewsWire 应用并进入 Feeds 订阅源主页，检查顶部导航栏、智能分组与安全区布局",
            testCase: self,
            captureBefore: false
        ) {}

        if let todayEl = findElement(app, matchingAny: ["Today", "All Unread"]) {
            try recorder.recordStep(
                app: app,
                actionType: "tap",
                actionDesc: "点击 Smart Feeds 分组中的 Today（或 All Unread）条目进入文章时间线列表",
                targetElement: todayEl,
                testCase: self
            ) {
                todayEl.tap()
            }

            try recorder.recordStep(
                app: app,
                actionType: "back_gesture",
                actionDesc: "点击左上角返回按钮（或右滑返回手势）从时间线返回 Feeds 订阅源主页",
                testCase: self
            ) {
                self.navigateBack(app)
            }
        }

        try recorder.finishAndExport(testCase: self)
        XCTAssertTrue(app.state == .runningForeground, "App should remain running in foreground")
    }

    /// 序列 2：从 Feeds 进入 Settings 设置模态页 -> 浏览设置分组 -> 关闭模态页返回
    func test02_OpenAndDismissSettingsModal() throws {
        let mode = TraceRunConfig.appearanceMode
        let suffix = mode == "dark" ? "_dark" : "_light"
        let modeCN = mode == "dark" ? "深色" : "浅色"
        let app = launchTargetApp()

        let recorder = try TraceRecorder(
            traceId: "sim_nnw_02_settings_modal\(suffix)",
            appRepo: TraceRunConfig.targetAppRepo,
            appName: TraceRunConfig.targetAppName,
            featureGoal: "在 iOS 模拟器（\(modeCN)模式）从 Feeds 主页打开 Settings 设置模态页检查列表排版并关闭返回"
        )

        try recorder.recordStep(
            app: app,
            actionType: "launch",
            actionDesc: "停留在 Feeds 订阅源主页并定位底部工具栏的 Settings 设置图标按钮",
            testCase: self,
            captureBefore: false
        ) {}

        if let settingsBtn = findElement(app, matchingAny: ["Settings", "gear", "Preferences"]) {
            try recorder.recordStep(
                app: app,
                actionType: "tap",
                actionDesc: "点击设置图标弹出 Settings 模态设置页，核查顶部标题、开关与分组排版",
                targetElement: settingsBtn,
                testCase: self
            ) {
                settingsBtn.tap()
            }

            // 向下轻滑浏览更多设置项
            try recorder.recordStep(
                app: app,
                actionType: "swipe",
                actionDesc: "在 Settings 模态页中向上滑动浏览下方的外观与账号配置项",
                testCase: self
            ) {
                app.swipeUp()
            }

            if let doneBtn = findElement(app, matchingAny: ["Done", "Close", "Dismiss"], timeout: 3.0) {
                try recorder.recordStep(
                    app: app,
                    actionType: "tap",
                    actionDesc: "点击 Done/Close 关闭 Settings 模态页并验证主界面布局恢复正常",
                    targetElement: doneBtn,
                    testCase: self
                ) {
                    doneBtn.tap()
                }
            }
        }

        try recorder.finishAndExport(testCase: self)
    }

    /// 序列 3：从 Feeds 点击新建/添加按钮（+）检查添加订阅源菜单或模态交互
    func test03_AddFeedEntryAndBrowseUnread() throws {
        let mode = TraceRunConfig.appearanceMode
        guard mode == "light" else { return } // 避免深色模式重复录过多雷同流程
        let app = launchTargetApp()

        let recorder = try TraceRecorder(
            traceId: "sim_nnw_03_add_and_browse_light",
            appRepo: TraceRunConfig.targetAppRepo,
            appName: TraceRunConfig.targetAppName,
            featureGoal: "在 iOS 模拟器中打开添加订阅源交互菜单并切换到 All Unread 查看列表及文章内容"
        )

        try recorder.recordStep(
            app: app,
            actionType: "launch",
            actionDesc: "启动 NetNewsWire 进入 Feeds 主页查看默认订阅源列表与底部工具栏",
            testCase: self,
            captureBefore: false
        ) {}

        if let addBtn = findElement(app, matchingAny: ["Add", "plus", "New"]) {
            try recorder.recordStep(
                app: app,
                actionType: "tap",
                actionDesc: "点击底部右下角添加（+）按钮展开添加订阅源/文件夹选项菜单",
                targetElement: addBtn,
                testCase: self
            ) {
                addBtn.tap()
            }

            // 点击取消或空白处收起菜单
            if let cancelBtn = findElement(app, matchingAny: ["Cancel", "Dismiss"], timeout: 2.0) {
                try recorder.recordStep(
                    app: app,
                    actionType: "tap",
                    actionDesc: "点击取消收起添加菜单并返回 Feeds 主页",
                    targetElement: cancelBtn,
                    testCase: self
                ) {
                    cancelBtn.tap()
                }
            } else {
                try recorder.recordStep(
                    app: app,
                    actionType: "tap",
                    actionDesc: "点击空白区域收起弹出菜单并返回 Feeds 主页",
                    testCase: self
                ) {
                    app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25)).tap()
                }
            }
        }

        if let unreadEl = findElement(app, matchingAny: ["All Unread", "Starred"]) {
            try recorder.recordStep(
                app: app,
                actionType: "tap",
                actionDesc: "点击 All Unread 进入全部未读列表，检查文章卡片排版、搜索栏与底部安全区",
                targetElement: unreadEl,
                testCase: self
            ) {
                unreadEl.tap()
            }
        }

        try recorder.finishAndExport(testCase: self)
    }
}
