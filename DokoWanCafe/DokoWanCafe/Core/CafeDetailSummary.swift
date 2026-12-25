import CoreGraphics
import Foundation

// 店詳細の再設計（段階1b）で使う純ロジック群（UI非依存, 憲章 原則IV）。

// MARK: - 3つの要点タイル

/// 「今日」「予約」「大型犬」の小タイル1枚分。
struct CafeDetailHighlight: Equatable, Sendable {
    enum Tone: Equatable, Sendable {
        /// 良い知らせ（営業中・大型犬可）
        case good
        /// 注意（本日定休・大型犬不可）
        case caution
        /// 中立の情報
        case neutral
        /// 情報なし
        case unknown
    }

    let title: String
    let value: String
    let tone: Tone
}

enum CafeDetailHighlights {
    /// 予約タイルに出す文字数の上限（超えたら末尾を省略。全文は「店舗情報」にある）
    static let reservationMaxLength = 16

    static func all(
        cafe: Cafe,
        at date: Date = Date(),
        isTargetTime: Bool = false,
        timeZone: TimeZone = OpeningHoursEvaluator.tokyoTimeZone
    ) -> [CafeDetailHighlight] {
        // 分かっていることだけを出す（「情報なし」のタイルは出さず、分からない項目は CafeDetailUnknowns が1か所にまとめる）
        let tiles = [
            today(
                hours: cafe.hours, hoursText: cafe.hoursText, at: date,
                isTargetTime: isTargetTime, timeZone: timeZone
            ),
            reservation(cafe.reservation),
            largeDogs(
                cafe.dogAmenities?.largeDogs,
                confirmed: CafeDetailAnswer.isConfirmed(cafe),
                hasSizeLimit: hasText(cafe.dogSizeLimit),
                headlineSeatIsNotLargeOK: headlineSeatIsNotLargeOK(cafe)
            ),
        ]
        return tiles.filter { $0.tone != .unknown }
    }

    /// 今日: 「営業中・19:00まで」／「営業時間外」／「本日定休」／「営業時間は下記」（曜日別の時間は無く
    /// hours_text だけがある店）／「営業時間は分かりません」。
    /// 「いつ行く？」で対象時刻を決めているとき（`isTargetTime`）は、行の「土 12:00 は営業中」と食い違って見えないよう、
    /// タイルの見出しを「土 12:00」にして、その時刻の営業を示す（定休は「定休」。「本日」とは言わない）。
    static func today(
        hours: OpeningHours?,
        hoursText: String? = nil,
        at date: Date = Date(),
        isTargetTime: Bool = false,
        timeZone: TimeZone = OpeningHoursEvaluator.tokyoTimeZone
    ) -> CafeDetailHighlight {
        let title = isTargetTime ? TargetTime.shortLabel(date) : String(localized: "今日")
        switch OpeningHoursEvaluator.state(hours: hours, at: date, timeZone: timeZone) {
        case .open:
            // 一覧の行と同じく、今の時刻で閉店まで60分以内なら「あと◯分で閉店」（未来の時刻には出さない）
            if !isTargetTime,
               let remaining = OpeningHoursEvaluator.minutesUntilClosingIfOpen(hours: hours, at: date, timeZone: timeZone),
               (1...OpenLine.closingSoonMinutes).contains(remaining) {
                return CafeDetailHighlight(title: title, value: String(localized: "あと\(remaining)分で閉店"), tone: .caution)
            }
            let value: String
            if let closing = OpeningHoursEvaluator.closingTimeIfOpen(hours: hours, at: date, timeZone: timeZone) {
                value = String(localized: "営業中・\(closing)まで")
            } else {
                value = String(localized: "営業中")
            }
            return CafeDetailHighlight(title: title, value: value, tone: .good)
        case .outsideHours:
            return CafeDetailHighlight(title: title, value: String(localized: "営業時間外"), tone: .neutral)
        case .closedToday:
            let value = isTargetTime ? String(localized: "定休") : String(localized: "本日定休")
            return CafeDetailHighlight(title: title, value: value, tone: .caution)
        case .unknown:
            if hasText(hoursText) {
                return CafeDetailHighlight(title: title, value: String(localized: "営業時間は下記"), tone: .neutral)
            }
            return CafeDetailHighlight(title: title, value: String(localized: "営業時間は分かりません"), tone: .unknown)
        }
    }

    /// 予約: reservation の要約（最初の1行・長ければ省略）。なければ「情報なし」
    static func reservation(_ text: String?) -> CafeDetailHighlight {
        let title = String(localized: "予約")
        guard let firstLine = reservationFirstLine(text) else {
            return CafeDetailHighlight(title: title, value: String(localized: "情報なし"), tone: .unknown)
        }
        let value = firstLine.count > reservationMaxLength
            ? String(firstLine.prefix(reservationMaxLength - 1)) + "…"
            : firstLine
        return CafeDetailHighlight(title: title, value: value, tone: .neutral)
    }

    /// 予約の記載の最初の1行（空白だけ・未記載は nil。タイルと「まだ分かっていないこと」で同じ判定を使う）
    static func reservationFirstLine(_ text: String?) -> String? {
        guard let firstLine = text?
            .split(whereSeparator: \.isNewline).first
            .map({ $0.trimmingCharacters(in: .whitespaces) }),
            !firstLine.isEmpty
        else { return nil }
        return firstLine
    }

    /// 答えのカードの見出しが指す席（店内／テラス）が、大型犬で入れると DogFit で言えないか。
    /// 見出しが席を言わない店（conditional・seatUnknown など）は false（タイルは今のまま）。
    /// 例: 店内OKの見出しなのに、大型犬の明記（large_dogs・席ごとの上限）がテラスだけの店。
    static func headlineSeatIsNotLargeOK(_ cafe: Cafe) -> Bool {
        let seat: KeyPath<DogFit.Result, DogFit.Verdict>
        switch CafeDetailAnswer.make(cafe: cafe).kind {
        case .indoor: seat = \.indoor
        case .terrace: seat = \.terrace
        default: return false
        }
        return DogFit.evaluate(cafe: cafe, dog: DogProfile(size: .large))[keyPath: seat] != .fits
    }

    /// 大型犬: 可／不可／情報なし。確認済みでない店（未確認・確認日なし）は「可」と言い切らず中立の
    /// 「記載あり（未確認）」にする。サイズ制限の記載がある店の「可」は「条件つきで可」にする。
    /// 答えのカードの見出しの席が大型犬で入れると言えない店（`headlineSeatIsNotLargeOK`）の「可」も「条件つきで可」にする
    /// （答えのカードの「大型犬もOK」が出ない店と食い違わないように）。
    static func largeDogs(
        _ value: Bool?, confirmed: Bool = true, hasSizeLimit: Bool = false, headlineSeatIsNotLargeOK: Bool = false
    ) -> CafeDetailHighlight {
        let title = String(localized: "大型犬")
        switch value {
        case nil:
            return CafeDetailHighlight(title: title, value: String(localized: "情報なし"), tone: .unknown)
        case _? where !confirmed:
            return CafeDetailHighlight(title: title, value: String(localized: "記載あり（未確認）"), tone: .neutral)
        case true?:
            if hasSizeLimit || headlineSeatIsNotLargeOK {
                return CafeDetailHighlight(title: title, value: String(localized: "条件つきで可"), tone: .neutral)
            }
            return CafeDetailHighlight(title: title, value: String(localized: "可"), tone: .good)
        case false?:
            return CafeDetailHighlight(title: title, value: String(localized: "不可"), tone: .caution)
        }
    }

    static func hasText(_ value: String?) -> Bool {
        value?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
    }
}

// MARK: - まだ分かっていないこと

/// 「まだ分かっていないこと」の1行に並べる項目（純ロジック。データが空の項目だけを、決まった順に返す）。
/// 憲章 原則I: 分からないことを「なし」や「不可」と言わず、分からないと言う。
/// 答えのカードが「確認中」（未確認・確認日なし）または「同伴不可」と言っている店・閉店の店では、
/// 席や大型犬などを「分かっていない」と並べると答えのカードと矛盾するので出さない（空を返す）。
enum CafeDetailUnknowns {
    static func make(cafe: Cafe) -> [String] {
        guard !cafe.isClosed, CafeDetailAnswer.isConfirmed(cafe), cafe.dogPolicyStatus != .notAllowed else { return [] }
        var items: [String] = []
        let amenities = cafe.dogAmenities
        if amenities?.indoor == nil {
            items.append(String(localized: "店内に入れるか"))
        }
        // 席ごとの上限（構造化された列）があれば、大型犬の可否は「分からない」とは言えない。
        // 自由記述の dogSizeLimit は「大型犬は記載なし」「テラス4席限定」のような文も入るので、判定に使わない。
        let hasSizeLimit = amenities?.sizeMaxIndoor != nil || amenities?.sizeMaxTerrace != nil
        if amenities?.largeDogs == nil, !hasSizeLimit {
            items.append(String(localized: "大型犬が入れるか"))
        }
        if CafeDetailHighlights.reservationFirstLine(cafe.reservation) == nil {
            items.append(String(localized: "予約が要るか"))
        }
        if cafe.hours?.hasAnyDay != true, !CafeDetailHighlights.hasText(cafe.hoursText) {
            items.append(String(localized: "営業時間"))
        }
        if amenities?.dogMenu == nil {
            items.append(String(localized: "犬用メニューがあるか"))
        }
        return items
    }
}

// MARK: - 営業時間の曜日別表

/// 曜日別の表の1行。
struct CafeDetailHoursRow: Equatable, Sendable {
    let weekday: Weekday
    /// 「11:00〜22:00」「定休」「—」（時間が不明な曜日）
    let text: String
    let isToday: Bool
}

enum CafeDetailHoursTable {
    /// 月〜日の7行。今日の行に `isToday`。キー欠落（不明）は「—」、空配列は「定休」。
    static func rows(
        hours: OpeningHours,
        at date: Date = Date(),
        timeZone: TimeZone = OpeningHoursEvaluator.tokyoTimeZone
    ) -> [CafeDetailHoursRow] {
        let today = weekday(at: date, timeZone: timeZone)
        return Weekday.allCases.map { day in
            CafeDetailHoursRow(weekday: day, text: text(for: hours.ranges(for: day)), isToday: day == today)
        }
    }

    static func text(for ranges: [TimeRange]?) -> String {
        guard let ranges else { return "—" }
        if ranges.isEmpty { return String(localized: "定休") }
        return ranges.map { "\($0.open)〜\($0.close)" }.joined(separator: ", ")
    }

    static func weekday(at date: Date, timeZone: TimeZone = OpeningHoursEvaluator.tokyoTimeZone) -> Weekday? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return Weekday.from(calendarWeekday: calendar.component(.weekday, from: date))
    }
}

// MARK: - わんちゃん向け情報（状態を言葉で）

struct CafeDetailAmenityRow: Equatable, Sendable {
    enum State: Equatable, Sendable {
        case yes, no, unknown
        /// 記載はあるが未確認（✓/✕ にせず中立に示す）
        case unconfirmed
        /// 可だがサイズ・席の条件がある（緑の ✓ にせず中立に示す。タイルの「条件つきで可」と同じ）
        case conditional
        /// 一部の席に大型犬未満の上限があるだけで、可とは言えない（「店内は小型犬まで」。✓ にせず中立に示す）
        case limited
    }

    let label: String
    let state: State
    /// 状態の言葉（「可」「不可」「あり」「なし」「分かりません」）
    let valueText: String
}

enum CafeDetailAmenities {
    /// 店内・テラス・大型犬・犬メニューの4行。不明は「分かりません」（「不可」と混同しない, FR-104）。
    /// `confirmed == false`（未確認・確認日なしの店）では記載があっても「記載あり（未確認）」の中立表示にする。
    /// `hasSizeLimit`（サイズ・席の条件の記載がある店）の大型犬「可」は、タイルと同じ「条件つきで可」の中立表示にする
    /// （条件の中身は答えのカードと「席・サイズの条件」にあるので、この行は状態の言葉だけ）。
    static func rows(
        _ amenities: DogAmenities, confirmed: Bool = true, hasSizeLimit: Bool = false
    ) -> [CafeDetailAmenityRow] {
        [
            row(String(localized: "店内"), amenities.indoor, confirmed, yes: String(localized: "可"), no: String(localized: "不可")),
            row(String(localized: "テラス"), amenities.terrace, confirmed, yes: String(localized: "可"), no: String(localized: "不可")),
            largeDogsRow(amenities, confirmed: confirmed, hasSizeLimit: hasSizeLimit),
            row(String(localized: "犬メニュー"), amenities.dogMenu, confirmed, yes: String(localized: "あり"), no: String(localized: "なし")),
        ]
    }

    /// 大型犬の行。席ごとのサイズ上限（可と明記された席の上限）があるときは、`large_dogs` が true でも nil でも、
    /// 明記された席だけを言う（タイルと同じく席が絞られた言い方。`large_dogs` の true を上限のない別の席に流用しない）:
    /// - 上限が大型犬の席があれば「店内は可」「テラスは可」（`.conditional`＝中立のチェック。可の緑ではない）
    /// - 大型犬が入れる席が残っていない（すべての席が不可か大型犬未満の上限）なら「不可」（`.no`）
    /// - 上限が小型犬・中型犬の席があり、もう片方が分からないときは「店内は小型犬まで」（`.limited`＝可に見せない）
    /// 席ごとの上限がなければ `large_dogs` のとおり（true/false/nil。従来どおり）。
    private static func largeDogsRow(
        _ amenities: DogAmenities, confirmed: Bool, hasSizeLimit: Bool
    ) -> CafeDetailAmenityRow {
        let label = String(localized: "大型犬")
        let limits: [(seat: DogFit.Seat, max: DogSize)] = [
            (.indoor, amenities.indoor == true ? amenities.sizeMaxIndoor : nil),
            (.terrace, amenities.terrace == true ? amenities.sizeMaxTerrace : nil),
        ].compactMap { seat, max in max.map { (seat, $0) } }
        // large_dogs == false は店全体の「大型犬は不可」。席ごとの文より優先する
        guard !limits.isEmpty, amenities.largeDogs != false else {
            return row(
                label, amenities.largeDogs, confirmed, yes: String(localized: "可"), no: String(localized: "不可"),
                yesIsConditional: hasSizeLimit
            )
        }
        if !confirmed {
            return CafeDetailAmenityRow(label: label, state: .unconfirmed, valueText: String(localized: "記載あり（未確認）"))
        }
        let largeSeats = limits.filter { $0.max == .large }.map(\.seat.label)
        if !largeSeats.isEmpty {
            let seats = largeSeats.joined(separator: "・")
            return CafeDetailAmenityRow(label: label, state: .conditional, valueText: String(localized: "\(seats)は可"))
        }
        // 大型犬未満の上限の席しかない。もう片方の席が不可・上限つきなら、大型犬の入れる席は残っていない
        let noLargeSeatLeft = [amenities.indoor, amenities.terrace].enumerated().allSatisfy { index, allowed in
            let max = index == 0 ? amenities.sizeMaxIndoor : amenities.sizeMaxTerrace
            return allowed == false || (allowed == true && max != nil)
        }
        if noLargeSeatLeft {
            return CafeDetailAmenityRow(label: label, state: .no, valueText: String(localized: "不可"))
        }
        let text = limits.map { limit -> String in
            let seat = limit.seat.label
            let size = limit.max.displayName
            return String(localized: "\(seat)は\(size)まで")
        }.joined(separator: "・")
        return CafeDetailAmenityRow(label: label, state: .limited, valueText: text)
    }

    private static func row(
        _ label: String, _ value: Bool?, _ confirmed: Bool, yes: String, no: String, yesIsConditional: Bool = false
    ) -> CafeDetailAmenityRow {
        guard let value else {
            return CafeDetailAmenityRow(label: label, state: .unknown, valueText: String(localized: "分かりません"))
        }
        if !confirmed {
            return CafeDetailAmenityRow(label: label, state: .unconfirmed, valueText: String(localized: "記載あり（未確認）"))
        }
        if value, yesIsConditional {
            return CafeDetailAmenityRow(label: label, state: .conditional, valueText: String(localized: "条件つきで可"))
        }
        return CafeDetailAmenityRow(label: label, state: value ? .yes : .no, valueText: value ? yes : no)
    }
}

// MARK: - 共有文

enum CafeDetailShare {
    /// 座標で開く Google マップの検索URL
    static func mapsURL(for cafe: Cafe) -> URL? {
        URL(string: "https://www.google.com/maps/search/?api=1&query=\(cafe.latitude),\(cafe.longitude)")
    }

    /// 共有する文: 店名・住所・Google マップURL・「Puppy With Cafe で見つけました」・App Store の URL
    static func message(for cafe: Cafe) -> String {
        var lines = [cafe.name]
        if let address = cafe.address?.trimmingCharacters(in: .whitespacesAndNewlines), !address.isEmpty {
            lines.append(address)
        }
        if let url = mapsURL(for: cafe) {
            lines.append(url.absoluteString)
        }
        lines.append(String(localized: "Puppy With Cafe で見つけました"))
        lines.append(AppEnvironment.appStoreURL.absoluteString)
        return lines.joined(separator: "\n")
    }
}

// MARK: - 写真の帯

enum CafeDetailBand {
    /// 帯に使う色相の候補（店IDから決まる落ち着いた色）
    static let hues: [Double] = [0.02, 0.08, 0.12, 0.30, 0.42, 0.50, 0.58, 0.66, 0.75, 0.88]

    /// 店IDから決まる色相（同じIDなら常に同じ。`hashValue` は起動ごとに変わるため使わない）
    static func hue(for id: UUID) -> Double {
        let sum = withUnsafeBytes(of: id.uuid) { $0.reduce(0) { $0 &+ Int($1) } }
        return hues[sum % hues.count]
    }

    /// 帯に出す頭文字（先頭の空白・記号を飛ばした最初の1文字）。取れなければ空文字（呼び出し側で記号に置き換える）。
    static func initial(of name: String) -> String {
        guard let first = name.first(where: { $0.isLetter || $0.isNumber }) else { return "" }
        return String(first).uppercased()
    }

    /// 写真として帯に使える画像か。og:image に小さなロゴ・アイコンが指定されていることがあり、
    /// 引き伸ばすとぼやけるので、小さい画像は写真として扱わない。
    static func isUsablePhoto(size: CGSize) -> Bool {
        size.width >= 300 && size.height >= 160
    }
}
