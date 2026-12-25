import Foundation

/// 自分の記録（入れた／断られた・メモ）の端末ローカル保存。サインインなし・同期なし・外へ送らない（憲章 原則III）。
@MainActor
final class VisitRecordStore: ObservableObject {
    static let storageKey = "visit.records.v1"

    private let defaults: UserDefaults
    private let now: () -> Date
    @Published private(set) var records: [String: VisitRecord]

    init(defaults: UserDefaults = .standard, now: @escaping () -> Date = { Date() }) {
        self.defaults = defaults
        self.now = now
        records = defaults.data(forKey: Self.storageKey)
            .flatMap { try? JSONDecoder().decode([String: VisitRecord].self, from: $0) } ?? [:]
    }

    func record(for id: UUID) -> VisitRecord { records[id.uuidString] ?? VisitRecord() }

    /// 入れた／断られたを記録する。nil で取り消し
    func setOutcome(_ outcome: VisitRecord.Outcome?, for id: UUID) {
        update(id) {
            $0.outcome = outcome
            $0.outcomeDate = outcome == nil ? nil : now()
        }
    }

    func setMemo(_ memo: String, for id: UUID) {
        update(id) { $0.memo = String(memo.prefix(VisitRecord.maxMemoLength)) }
    }

    private func update(_ id: UUID, _ change: (inout VisitRecord) -> Void) {
        var record = record(for: id)
        change(&record)
        records[id.uuidString] = record.isEmpty ? nil : record
        if let data = try? JSONEncoder().encode(records) { defaults.set(data, forKey: Self.storageKey) }
    }
}
