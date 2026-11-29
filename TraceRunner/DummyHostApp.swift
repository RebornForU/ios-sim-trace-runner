// DummyHostApp.swift
// Xcode UITesting Target 所需的极简宿主壳应用；实际被测目标通过 XCUIApplication(bundleIdentifier:) 驱动真实开源 iOS 应用。

import SwiftUI

@main
struct DummyHostApp: App {
    var body: some Scene {
        WindowGroup {
            Text("iOS TraceRunner Host")
                .padding()
        }
    }
}
