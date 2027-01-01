//
//  AppEnvironment.swift
//  RunProcess
//
//  Created by Haoran on 2026/10/18.
//

import Foundation

nonisolated enum AppEnvironment {

    /// 是否为测试构建（由 test target 的 Other Swift Flags 注入 -D RUNPROCESS_TEST）
    static var isTest: Bool {
        #if RUNPROCESS_TEST
        return true
        #else
        return false
        #endif
    }

    /// 是否为 Preview / Beta 构建（-D BETA）
    static var isBeta: Bool {
        #if BETA
        return true
        #else
        return false
        #endif
    }

    /// 是否为 Debug 调试构建（-D DEBUG）
    static var isDebug: Bool {
        #if DEBUG
        return true
        #else
        return false
        #endif
    }

    /// 用户数据目录名。
    /// - 正式版：RunProcess
    /// - Preview / Beta：RunProcess-Beta
    /// - Debug：RunProcess-Debug（与正式版数据隔离）
    static var appSupportFolderName: String {
        if isBeta { return "RunProcess-Beta" }
        if isDebug { return "RunProcess-Debug" }
        return "RunProcess"
    }

    /// UserDefaults key 前缀。测试 / Beta / Debug 构建分别隔离。
    static var userDefaultsKeyPrefix: String {
        if isTest { return "test." }
        if isBeta { return "beta." }
        if isDebug { return "debug." }
        return ""
    }

    /// 远程调试日志开关的 key 后缀；非隔离的 RemoteDebugLog 也用它读取设置。
    static let developerRemoteDebugLogKey = "developer.remoteDebugLogEnabled"

    // 底层参数 key 后缀（非隔离服务读取用）
    static let developerPTYColsKey = "developer.ptyCols"
    static let developerPTYRowsKey = "developer.ptyRows"
    static let developerRemoteWebSocketPortKey = "developer.remoteWebSocketPort"
    static let developerRemotePairingPortKey = "developer.remotePairingPort"
    static let developerRemoteHeartbeatIntervalKey = "developer.remoteHeartbeatInterval"
    static let developerRemoteHeartbeatTimeoutKey = "developer.remoteHeartbeatTimeout"
    static let developerRemoteMaxOutputMBKey = "developer.remoteMaxOutputMB"
    static let developerRemoteFileMaxMBKey = "developer.remoteFileMaxMB"

    /// 读取当前渠道的整数配置，未设置或非法时使用默认值。
    static func storedInt(_ keySuffix: String, default defaultValue: Int,
                          range: ClosedRange<Int>) -> Int {
        let key = userDefaultsKeyPrefix + keySuffix
        guard let number = UserDefaults.standard.object(forKey: key) as? NSNumber else {
            return defaultValue
        }
        return min(max(number.intValue, range.lowerBound), range.upperBound)
    }

    /// 读取当前渠道的浮点配置，未设置或非法时使用默认值。
    static func storedDouble(_ keySuffix: String, default defaultValue: Double,
                             range: ClosedRange<Double>) -> Double {
        let key = userDefaultsKeyPrefix + keySuffix
        guard let number = UserDefaults.standard.object(forKey: key) as? NSNumber else {
            return defaultValue
        }
        return min(max(number.doubleValue, range.lowerBound), range.upperBound)
    }
}
