//
//  HighRiskAuthorizer.swift
//  RunProcess
//
//  高风险操作的原生系统授权。使用 Security 框架的 Authorization Services，
//  由 macOS 弹出系统认证对话框并要求输入登录密码。
//

import Foundation
import Security

enum HighRiskAuthorizer {

    /// 请求系统授权。用户取消或授权失败返回 false。
    /// 每次调用都使用全新的 AuthorizationRef 并在结束后销毁权限，
    /// 因此每一次高风险操作都会重新要求密码确认。
    static func authorize() -> Bool {
        var authorizationRef: AuthorizationRef?
        let createStatus = AuthorizationCreate(nil, nil, [], &authorizationRef)
        guard createStatus == errAuthorizationSuccess, let authorizationRef else {
            return false
        }
        defer {
            AuthorizationFree(authorizationRef, [.destroyRights])
        }

        let rightName = kAuthorizationRightExecute
        return rightName.withCString { namePointer in
            var item = AuthorizationItem(
                name: namePointer,
                valueLength: 0,
                value: nil,
                flags: 0
            )
            let flags: AuthorizationFlags = [.interactionAllowed, .extendRights, .preAuthorize]
            return withUnsafeMutablePointer(to: &item) { itemPointer in
                var rights = AuthorizationRights(count: 1, items: itemPointer)
                let status = AuthorizationCopyRights(authorizationRef, &rights, nil, flags, nil)
                return status == errAuthorizationSuccess
            }
        }
    }
}
