import SwiftUI

struct ClipboardHistoryView: View {
    @StateObject private var manager = ClipboardHistoryManager.shared
    @State private var searchText = ""
    @State private var copiedID: UUID?

    private var filtered: [ClipboardHistoryManager.ClipItem] {
        if searchText.isEmpty { return manager.items }
        return manager.items.filter { $0.text.localizedCaseInsensitiveContains(searchText) }
    }

    var body: some View {
        List {
            if manager.items.isEmpty {
                Section {
                    VStack(spacing: 12) {
                        Image(systemName: "clipboard")
                            .font(.system(size: 40))
                            .foregroundStyle(.tertiary)
                        Text("Nothing copied yet")
                            .font(.headline)
                            .foregroundStyle(.secondary)
                        Text("Copy text anywhere on your device.\nIt will appear here automatically.")
                            .font(.subheadline)
                            .foregroundStyle(.tertiary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 32)
                }
            } else {
                Section {
                    ForEach(filtered) { item in
                        ClipboardItemRow(item: item, copiedID: $copiedID) {
                            manager.copyItem(item)
                            copiedID = item.id
                            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                                if copiedID == item.id { copiedID = nil }
                            }
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) {
                                manager.deleteItem(item)
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                    }
                } header: {
                    Text("\(manager.items.count) items")
                }
            }
        }
        .searchable(text: $searchText, prompt: "Search clipboard history")
        .navigationTitle("Clipboard History")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !manager.items.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button(role: .destructive) {
                            manager.clearAll()
                        } label: {
                            Label("Clear All", systemImage: "trash")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                }
            }
        }
    }
}

private struct ClipboardItemRow: View {
    let item: ClipboardHistoryManager.ClipItem
    @Binding var copiedID: UUID?
    let onCopy: () -> Void

    private var isCopied: Bool { copiedID == item.id }

    var body: some View {
        Button(action: onCopy) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(item.text.replacingOccurrences(of: "\n", with: " ↵ "))
                        .font(.subheadline)
                        .lineLimit(2)
                        .foregroundStyle(.primary)
                    Text(item.date, style: .relative)
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
                Spacer(minLength: 0)
                Image(systemName: isCopied ? "checkmark.circle.fill" : "doc.on.doc")
                    .font(.body)
                    .foregroundStyle(isCopied ? .green : .accentColor)
                    .contentTransition(.symbolEffect(.replace))
            }
            .padding(.vertical, 4)
        }
        .buttonStyle(.plain)
    }
}
