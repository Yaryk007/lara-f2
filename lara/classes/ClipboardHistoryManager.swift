import Foundation
import UIKit
import Combine

final class ClipboardHistoryManager: ObservableObject {
    static let shared = ClipboardHistoryManager()

    @Published var items: [ClipItem] = []

    private let defaults = UserDefaults(suiteName: "com.lara.cliphistory")!
    private let maxItems = 200
    private var lastChangeCount = 0
    private var timer: Timer?

    struct ClipItem: Codable, Identifiable {
        let id: UUID
        let text: String
        let date: Date

        init(text: String) {
            self.id = UUID()
            self.text = text
            self.date = Date()
        }
    }

    private init() {
        load()
        lastChangeCount = UIPasteboard.general.changeCount
        startPolling()
    }

    func startPolling() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            self?.checkClipboard()
        }
    }

    func stopPolling() {
        timer?.invalidate()
        timer = nil
    }

    private func checkClipboard() {
        let pb = UIPasteboard.general
        guard pb.changeCount != lastChangeCount else { return }
        lastChangeCount = pb.changeCount
        guard let text = pb.string, !text.isEmpty else { return }
        if let first = items.first, first.text == text { return }

        let item = ClipItem(text: text)
        DispatchQueue.main.async {
            self.items.insert(item, at: 0)
            if self.items.count > self.maxItems {
                self.items = Array(self.items.prefix(self.maxItems))
            }
            self.save()
        }
    }

    func copyItem(_ item: ClipItem) {
        UIPasteboard.general.string = item.text
        lastChangeCount = UIPasteboard.general.changeCount
    }

    func deleteItem(_ item: ClipItem) {
        items.removeAll { $0.id == item.id }
        save()
    }

    func clearAll() {
        items.removeAll()
        save()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(items) {
            defaults.set(data, forKey: "history")
        }
    }

    private func load() {
        guard let data = defaults.data(forKey: "history"),
              let decoded = try? JSONDecoder().decode([ClipItem].self, from: data) else { return }
        items = decoded
    }
}
