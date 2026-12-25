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
}
