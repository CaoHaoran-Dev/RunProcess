//
//  HelpView.swift
//  RunProcess
//
//  Created by Haoran on 2026/10/3.
//

import SwiftUI

// MARK: - 主视图

struct HelpView: View {
    @State private var selected: HelpTopic? = .overview
    @State private var searchText: String = ""

    private var currentTopic: HelpTopic { selected ?? .overview }

    private var filteredTopics: [HelpTopic] {
        let q = searchText.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return HelpTopic.allCases }
        return HelpTopic.allCases.filter { $0.matches(q) }
    }

    var body: some View {
        NavigationSplitView {
            List(selection: $selected) {
                ForEach(filteredTopics) { topic in
                    HelpTopicRow(topic: topic, snippet: topic.snippet(for: searchText))
                        .tag(topic)
                }
            }
            .listStyle(.sidebar)
            .navigationSplitViewColumnWidth(min: 200, ideal: 220)
            .searchable(
                text: $searchText,
                placement: .sidebar,
                prompt: Text(NSLocalizedString("help.search", comment: ""))
            )
            .overlay {
                if filteredTopics.isEmpty {
                    searchEmptyState
                }
            }
            .onChange(of: searchText) { newValue in
                // 搜索时自动跳到第一个命中项，右侧内容跟着更新。
                let q = newValue.trimmingCharacters(in: .whitespaces)
                guard !q.isEmpty,
                      let first = HelpTopic.allCases.first(where: { $0.matches(q) }) else { return }
                selected = first
            }
        } detail: {
            ScrollView {
                HelpContent(topic: currentTopic)
                    .padding(28)
                    .frame(maxWidth: 680, alignment: .leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .textSelection(.enabled)
        }
        .frame(minWidth: 680, minHeight: 400)
    }

    @ViewBuilder
    private var searchEmptyState: some View {
        if #available(macOS 14.0, *) {
            ContentUnavailableView.search(text: searchText)
        } else {
            Text(NSLocalizedString("help.search.noResults", comment: ""))
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }
}

// MARK: - 侧边栏行

private struct HelpTopicRow: View {
    let topic: HelpTopic
    let snippet: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Label(topic.title, systemImage: topic.icon)

            if let snippet = snippet, !snippet.isEmpty {
                Text(snippet)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
    }
}

