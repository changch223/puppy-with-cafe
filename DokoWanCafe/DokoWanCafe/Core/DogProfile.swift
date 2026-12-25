import Foundation

/// 犬の大きさ（再設計 段階3）。データの `size_max_*` と同じ3値（小さい順）。
enum DogSize: String, Codable, CaseIterable, Comparable, Identifiable, Sendable {
    case small
    case medium
    case large

    var id: String { rawValue }

    private var rank: Int {
        switch self {
        case .small: return 0
        case .medium: return 1
        case .large: return 2
        }
    }

    static func < (lhs: DogSize, rhs: DogSize) -> Bool { lhs.rank < rhs.rank }

    /// 「小型犬」「中型犬」「大型犬」
    var displayName: String {
        switch self {
        case .small: return String(localized: "小型犬")
        case .medium: return String(localized: "中型犬")
        case .large: return String(localized: "大型犬")
        }
    }

    /// 検索バーの犬ボタンに添える頭文字（「小」「中」「大」）
    var initial: String {
        switch self {
        case .small: return String(localized: "小")
        case .medium: return String(localized: "中")
        case .large: return String(localized: "大")
        }
    }
}

/// お店での過ごし方（再設計 段階3）。データの `indoor_style` と同じ3語。
enum DogStyle: String, Codable, CaseIterable, Identifiable, Sendable {
    case floor
    case carrier
    case hold

    var id: String { rawValue }

    /// 設定の選択肢の表記
    var displayName: String {
        switch self {
        case .floor: return String(localized: "床で待てる")
        case .carrier: return String(localized: "カート・キャリー")
        case .hold: return String(localized: "抱っこ")
        }
    }

    /// 「〜での入店が明記されています」に続く短い表記
    var admissionLabel: String {
        switch self {
        case .floor: return String(localized: "床（足元・席）")
        case .carrier: return String(localized: "カート・キャリー")
        case .hold: return String(localized: "抱っこ")
        }
    }
}

/// うちの子の設定（端末内のみ。名前は任意で、外へ送らない, 憲章 原則III）。写真は `DogPhotoStore` がファイルで持つ。
struct DogProfile: Codable, Equatable, Sendable {
    var size: DogSize
    var styles: Set<DogStyle>
    /// 名前（任意）。2.0 で追加。以前の保存データには無いので nil として読む
    private(set) var name: String?

    /// 名前の最大文字数（一覧の1行に収める）
    static let maxNameLength = 10

    init(size: DogSize, styles: Set<DogStyle> = [], name: String? = nil) {
        self.size = size
        self.styles = styles
        self.name = Self.normalizedName(name)
    }

    /// 前後の空白と改行を除き、長すぎる分を切る。空なら nil
    static func normalizedName(_ raw: String?) -> String? {
        let joined = (raw ?? "").components(separatedBy: .newlines).joined(separator: " ")
        let trimmed = joined.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : String(trimmed.prefix(maxNameLength))
    }

    /// 文の主語に使う呼び名。名前があれば名前、なければ「うちの子」
    var callName: String { name ?? String(localized: "うちの子") }

    /// 並びを固定した過ごし方（床→カート・キャリー→抱っこ）
    var orderedStyles: [DogStyle] {
        DogStyle.allCases.filter { styles.contains($0) }
    }

    /// 「床で待てる、抱っこ」。未選択なら nil
    var stylesSummary: String? {
        let names = orderedStyles.map(\.displayName)
        return names.isEmpty ? nil : names.joined(separator: "、")
    }
}

/// 初回の2問（うちの子の設定）を今出すかの判定（純ロジック・UI非依存, 憲章 原則IV）。
/// データを表示できていて、まだ一度も出しておらず、設定もまだなく、ほかのモーダル（検索画面・「いつ行く？」・
/// 共有シート・アプリ内ブラウザなど）が開いていないときだけ出す。モーダルが開いているだけなら「待つ」（閉じたら出す）。
enum OnboardingGate {
    enum Decision: Equatable, Sendable {
        /// 今出す
        case present
        /// 出したいが、ほかのモーダルが開いている（閉じたら出し直す）
        case waitForModal
        /// 出さない（データ未表示・すでに出した・すでに設定済み）
        case skip
    }

    /// モーダルが閉じるのを待つ再試行の上限回数（1.5秒おき＝約30秒）
    static let maxRetries = 20

    static func decide(
        dataDisplayed: Bool, hasShown: Bool, hasProfile: Bool, anotherModalOpen: Bool
    ) -> Decision {
        guard dataDisplayed, !hasShown, !hasProfile else { return .skip }
        return anotherModalOpen ? .waitForModal : .present
    }
}
