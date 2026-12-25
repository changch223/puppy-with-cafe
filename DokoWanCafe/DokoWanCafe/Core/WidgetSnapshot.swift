import Foundation

/// ウィジェットへ渡す「行きたい」の写し（2.0）。アプリが共有フォルダに書き、ウィジェットは読むだけ。
/// 保存データの元は今までどおりアプリ側の UserDefaults。位置情報・うちの子の情報・メモは入れない。
struct WidgetSnapshot: Codable, Equatable {
    struct Item: Codable, Equatable, Identifiable {
        let id: UUID
        let name: String
        let area: String?
        let hours: OpeningHours?
    }

    static let appGroup = "group.com.dokowancafe.app"
    static let fileName = "widget-want-to-go.json"
    static let maxItems = 20

    var items: [Item]

    static func fileURL() -> URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup)?.appendingPathComponent(fileName)
    }

    static func load(from url: URL? = fileURL()) -> WidgetSnapshot {
        guard let url, let data = try? Data(contentsOf: url),
              let snapshot = try? JSONDecoder().decode(WidgetSnapshot.self, from: data) else {
            return WidgetSnapshot(items: [])
        }
        return snapshot
    }

    /// 内容が変わったときだけ書く。書いたら true
    func save(to url: URL? = fileURL()) -> Bool {
        guard let url, self != Self.load(from: url) || !FileManager.default.fileExists(atPath: url.path),
              let data = try? JSONEncoder().encode(self) else { return false }
        return (try? data.write(to: url, options: .atomic)) != nil
    }

    /// その時刻に開いている店を先に。同じ状態の中は元の並び（追加が新しい順）
    func ordered(at date: Date) -> [Item] {
        let open = items.filter { OpeningHoursEvaluator.state(hours: $0.hours, at: date) == .open }
        let ids = Set(open.map(\.id))
        return open + items.filter { !ids.contains($0.id) }
    }
}

extension WidgetSnapshot.Item {
    /// 「営業中」「時間外」「定休」。営業時間が分からない店は「営業時間は不明」（推測しない, 原則I）
    func openText(at date: Date) -> String {
        switch OpeningHoursEvaluator.state(hours: hours, at: date) {
        case .open: return String(localized: "営業中")
        case .outsideHours: return String(localized: "時間外")
        case .closedToday: return String(localized: "定休")
        case .unknown: return String(localized: "営業時間は不明")
        }
    }
}
