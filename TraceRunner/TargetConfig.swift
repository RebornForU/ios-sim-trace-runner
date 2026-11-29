// TargetConfig.swift
// CI 流水线会在编译前自动覆盖以下常量为真实编译出的目标应用 Bundle ID、模拟器型号与导出路径。

import Foundation

enum TraceRunConfig {
    static let targetBundleID = "com.ranchero.NetNewsWire.iOS"
    static let targetAppName = "NetNewsWire"
    static let targetAppRepo = "Ranchero-Software/NetNewsWire"
    static let deviceModel = "iPhone Simulator"
    static let iosVersion = "iOS"
    static let appearanceMode = "light"
    static let outputRootPath = "/tmp/ios_sim_traces"
}
