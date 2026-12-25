import Foundation

/// 保存したお店の変化のお知らせ。データが新しくなるたびに端末の中で前の内容と比べる（外へは何も送らない, 憲章 原則III）。
@MainActor
final class SavedChangesStore: ObservableObject {
    static let storageKey = "saved.snapshots.v1"

    private let defaults: UserDefaults
    private var baseline: [UUID: SavedCafeSnapshot]
    private var savedIDs: Set<UUID> = []
    private var cafes: [Cafe] = []
    @Published private(set) var changes: [SavedCafeChange] = []

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        baseline = defaults.data(forKey: Self.storageKey)
            .flatMap { try? JSONDecoder().decode([UUID: SavedCafeSnapshot].self, from: $0) } ?? [:]
    }

    /// - Parameter cafes: 閉店を含む全データ
    func update(savedIDs: Set<UUID>, cafes: [Cafe]) {
        guard !cafes.isEmpty else { return }
        self.savedIDs = savedIDs
        self.cafes = cafes
        setBaseline(SavedChanges.mergedBaseline(baseline, savedIDs: savedIDs, cafes: cafes))
        let latest = SavedChanges.diff(baseline: baseline, savedIDs: savedIDs, cafes: cafes)
        if latest != changes { changes = latest }
    }

    /// 「確認しました」: 今の内容を次の比較のもとにする
    func acknowledge() {
        // 掲載を終えた店は今の内容が無いので、もとの内容を消して二度と知らせない
        setBaseline(SavedChanges.mergedBaseline([:], savedIDs: savedIDs, cafes: cafes))
        changes = []
    }

    private func setBaseline(_ next: [UUID: SavedCafeSnapshot]) {
        guard next != baseline else { return }
        baseline = next
        if let data = try? JSONEncoder().encode(next) { defaults.set(data, forKey: Self.storageKey) }
    }
}
