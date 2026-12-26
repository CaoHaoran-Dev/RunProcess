//
//  SettingsDetailContainer.swift
//  RunProcess
//
//  Created by Haoran on 2026/11/11.
//

import SwiftUI

/// 二级列表里可推入下一页的行：左内容 + 右 chevron。
struct SettingsNavigationRow<Value: Hashable, Label: View>: View {
    let value: Value
    @ViewBuilder var label: () -> Label

    init(value: Value, @ViewBuilder label: @escaping () -> Label) {
        self.value = value
        self.label = label
    }

    var body: some View {
        NavigationLink(value: value) {
            HStack(spacing: 10) {
                label()
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(.secondary.opacity(0.6))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
