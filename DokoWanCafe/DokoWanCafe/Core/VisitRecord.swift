import Foundation

/// 自分の記録（2.0）: 行ってみて入れたか、と自分用のメモ。端末の中だけに保存し、店の可否の表示には使わない（原則I・III）。
struct VisitRecord: Codable, Equatable, Sendable {
    enum Outcome: String, Codable, CaseIterable, Identifiable, Sendable {
        case entered
        case refused

        var id: String { rawValue }

        var label: String {
            switch self {
            case .entered: return String(localized: "入れた")
            case .refused: return String(localized: "断られた")
            }
        }
    }

    static let maxMemoLength = 300

    var outcome: Outcome?
    /// 入れた／断られたを記録した日
    var outcomeDate: Date?
    var memo: String = ""

    var isEmpty: Bool { outcome == nil && memo.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    /// 「入れた（12/25）」
    var outcomeText: String? {
        guard let outcome else { return nil }
        guard let outcomeDate else { return outcome.label }
        return String(localized: "\(outcome.label)（\(TargetTime.monthDayText(outcomeDate))）")
    }
}

/// 運営に知らせるメールの下書き。送るかどうかは利用者がメールアプリで決める。
/// 自分用のメモ・うちの子の設定・位置情報は入れない。
enum VisitReportMail {
    static func url(cafe: Cafe, record: VisitRecord) -> URL? {
        guard let outcome = record.outcome else { return nil }
        var body = [
            String(localized: "店名: \(cafe.name)"),
            String(localized: "店のID: \(cafe.id.uuidString.lowercased())"),
            String(localized: "結果: \(outcome.label)"),
        ]
        if let date = record.outcomeDate { body.append(String(localized: "行った日: \(TargetTime.monthDayText(date))")) }
        body.append(String(localized: "席や犬の大きさなど、分かることがあれば書いてください:"))
        var components = URLComponents()
        components.scheme = "mailto"
        components.path = AppEnvironment.supportEmail
        components.queryItems = [
            URLQueryItem(name: "subject", value: String(localized: "犬の入店について: \(cafe.name)")),
            URLQueryItem(name: "body", value: body.joined(separator: "\n") + "\n"),
        ]
        // メールアプリは「+」を空白に読み替えないが、店名の「+」「&」が区切りと混ざらないようにする
        components.percentEncodedQuery = components.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        return components.url
    }
}
