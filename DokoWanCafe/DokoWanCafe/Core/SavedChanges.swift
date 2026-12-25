import Foundation

/// 保存したお店の、前に確認したときの内容（端末内の比較用。店のデータの写しだけを持つ）
struct SavedCafeSnapshot: Codable, Equatable, Sendable {
    var name: String
    var isClosed: Bool
    var status: DogPolicyStatus
    var condition: String?
    var sizeLimit: String?
    var amenities: DogAmenities?
    var hours: OpeningHours?
    var hoursText: String?
    var holidayNote: String?

    init(cafe: Cafe) {
        name = cafe.name
        isClosed = cafe.isClosed
        status = cafe.dogPolicyStatus
        condition = cafe.dogPolicyCondition
        sizeLimit = cafe.dogSizeLimit
        amenities = cafe.dogAmenities
        hours = cafe.hours
        hoursText = cafe.hoursText
        holidayNote = cafe.holidayNote
    }
}

/// 保存したお店に起きた変化1件
struct SavedCafeChange: Equatable, Identifiable, Sendable {
    enum Kind: Equatable, Sendable {
        case closed
        case removed
        case reopened
        case dogPolicy
        case hours

        var text: String {
            switch self {
            case .closed: return String(localized: "閉店または休業のため、今は載せていません")
            case .removed: return String(localized: "掲載を終えました")
            case .reopened: return String(localized: "掲載を再開しました")
            case .dogPolicy: return String(localized: "犬の入店の情報が変わりました")
            case .hours: return String(localized: "営業時間の情報が変わりました")
            }
        }
    }

    let id: UUID
    let name: String
    let kinds: [Kind]

    var text: String { kinds.map(\.text).joined(separator: "・") }
    /// 詳細を開けるか（閉店・掲載終了の店は開けない）
    var canOpen: Bool { !kinds.contains(.closed) && !kinds.contains(.removed) }
}

/// 保存したお店の変化の計算（純ロジック, 憲章 原則IV）
enum SavedChanges {
    /// - Parameters:
    ///   - baseline: 前に確認したときの内容
    ///   - savedIDs: 今保存している店
    ///   - cafes: 今の全データ（閉店を含む）。空なら何も言わない（読み込めていないだけなので）
    static func diff(baseline: [UUID: SavedCafeSnapshot], savedIDs: Set<UUID>, cafes: [Cafe]) -> [SavedCafeChange] {
        guard !cafes.isEmpty else { return [] }
        let current = Dictionary(cafes.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return savedIDs.compactMap { id -> SavedCafeChange? in
            guard let before = baseline[id] else { return nil }
            guard let cafe = current[id] else {
                return before.isClosed ? nil : SavedCafeChange(id: id, name: before.name, kinds: [.removed])
            }
            let after = SavedCafeSnapshot(cafe: cafe)
            // is_closed には一時休業の店も入るので、「閉店」と言い切らない
            if after.isClosed { return before.isClosed ? nil : SavedCafeChange(id: id, name: cafe.name, kinds: [.closed]) }
            if before.isClosed { return SavedCafeChange(id: id, name: cafe.name, kinds: [.reopened]) }
            var kinds: [SavedCafeChange.Kind] = []
            if (before.status, before.condition, before.sizeLimit) != (after.status, after.condition, after.sizeLimit)
                || before.amenities != after.amenities {
                kinds.append(.dogPolicy)
            }
            if before.hours != after.hours || before.hoursText != after.hoursText || before.holidayNote != after.holidayNote {
                kinds.append(.hours)
            }
            return kinds.isEmpty ? nil : SavedCafeChange(id: id, name: cafe.name, kinds: kinds)
        }
        .sorted { $0.name < $1.name }
    }

    /// 保存していない店を外し、新しく保存した店の今の内容を足す（すでにある店の内容は変えない）
    static func mergedBaseline(_ baseline: [UUID: SavedCafeSnapshot], savedIDs: Set<UUID>, cafes: [Cafe]) -> [UUID: SavedCafeSnapshot] {
        var result = baseline.filter { savedIDs.contains($0.key) }
        for cafe in cafes where savedIDs.contains(cafe.id) && result[cafe.id] == nil {
            result[cafe.id] = SavedCafeSnapshot(cafe: cafe)
        }
        return result
    }
}
