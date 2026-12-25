import Foundation

/// 「ひとことで探す」（2.0）: 「土曜の14時、中目黒でテラス」のような文から、場所・日時・条件を読み取る純ロジック（憲章 原則IV）。
/// 端末の中の辞書だけで計算し、入力を外へ送らない（原則III）。店の可否は作らず、既存の絞り込みに渡す条件を組み立てるだけ（原則I）。
/// 読み取れなかった場所・使わなかった言葉は隠さず、画面で伝える。
struct SentenceQuery: Equatable {
    /// 場所の読み取り結果
    enum Place: Equatable {
        /// 索引にあるエリア
        case area(SearchArea)
        /// 都外の地名（掲載は東京都内だけ）
        case outsideTokyo(String)
        /// 場所の言葉を読み取れなかった（今の起点のまま探す）
        case none
    }

    var place: Place = .none
    var conditions: [SearchCondition] = []
    /// 対象時刻（「いつ行く？」と同じ扱い）。nil は指定なし
    var targetTime: Date?
    /// 絞り込みに使わなかった犬の大きさ（「小型犬」「中型犬」で、うちの子の設定と違うとき）
    var unusedDogSize: DogSize?
    /// 「うちの子」と書いてあるが、うちの子が未設定で絞れない
    var needsDogProfile = false
    /// 日時が書いてあるが使えない（過ぎた時刻・7日より先・読めない日付）
    var hasUnusableTime = false

    var area: SearchArea? {
        if case .area(let area) = place { return area }
        return nil
    }

    var outsideTokyoName: String? {
        if case .outsideTokyo(let name) = place { return name }
        return nil
    }

    /// 読み取れた手がかりの数（場所・日時・条件）
    var clueCount: Int { (area == nil ? 0 : 1) + (targetTime == nil ? 0 : 1) + conditions.count }

    /// ひとことの検索として提案するか。手がかりが2つ以上、または日時が入っているとき
    /// 使えなかった言葉があるときは、手がかりが1つでも出して、使えなかったことを伝える
    var isUseful: Bool {
        outsideTokyoName == nil && (clueCount >= 2 || targetTime != nil || clueCount == 1 && hasUnusedWords)
    }

    private var hasUnusedWords: Bool { unusedDogSize != nil || needsDogProfile || hasUnusableTime }

    /// 確かめずにそのまま検索してよいか（Siri・ショートカット・リンクから）。場所が読めない・使えない言葉があるときは、検索画面で伝える
    var canApplyDirectly: Bool { area != nil && !hasUnusedWords }

    /// 読み取った内容（「中目黒の周り」「12/26 土 14:00」「テラス席OK」）
    var labels: [String] {
        var labels: [String] = []
        if let area { labels.append(String(localized: "\(area.name)の周り")) }
        if let targetTime { labels.append("\(TargetTime.monthDayText(targetTime)) \(TargetTime.shortLabel(targetTime))") }
        // 日時があるときの「営業中」はその時刻の営業に含まれる
        labels += conditions.filter { !($0 == .openNow && targetTime != nil) }.map(\.phrase)
        return labels
    }

    // MARK: - 読み取り

    static func parse(_ raw: String, areas: [SearchArea], dog: DogProfile?, now: Date) -> SentenceQuery {
        let text = normalize(raw)
        var query = SentenceQuery()
        guard !text.isEmpty else { return query }

        query.place = place(in: text, areas: areas)
        // 場所の名前に含まれる言葉（「天王洲」など）を条件や時刻と取り違えないよう、当たった部分を除いてから読む
        var rest = text
        if let area = query.area, let hit = matchedKey(of: area, in: text) {
            rest = text.replacingOccurrences(of: hit, with: " ")
        }

        let time = timeReading(in: rest, now: now)
        if case .time(let date) = time { query.targetTime = date }
        query.hasUnusableTime = time == .unusable
        query.conditions = conditions(in: rest, hasTargetTime: query.targetTime != nil)
        if time == .now, !query.conditions.contains(.openNow) { query.conditions.append(.openNow) }

        if let size = dogSize(in: rest) {
            if size == .large {
                query.conditions.append(.largeDog)
            } else if dog?.size == size {
                if !query.conditions.contains(.myDog) { query.conditions.append(.myDog) }
            } else {
                query.unusedDogSize = size
            }
        }
        // うちの子が未設定なら「うちの子OK」では絞れない
        if dog == nil, query.conditions.contains(.myDog) {
            query.conditions.removeAll { $0 == .myDog }
            query.needsDogProfile = true
        }
        query.conditions = SearchCondition.allCases.filter(query.conditions.contains)
        return query
    }

    /// 全角・半角と大文字小文字をそろえる（かなはそのまま。ひらがなの助詞を区切りに使うため）
    static func normalize(_ raw: String) -> String {
        raw.precomposedStringWithCompatibilityMapping.lowercased()
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: 場所

    /// 都外の主な地名（掲載が無いことを伝えるためだけに使う）
    private static let outsideNames = [
        "横浜", "川崎", "鎌倉", "湘南", "江ノ島", "江の島", "箱根", "神奈川", "千葉", "幕張", "船橋", "埼玉", "大宮", "川越",
        "軽井沢", "那須", "熱海", "伊豆", "大阪", "京都", "神戸", "名古屋", "福岡", "札幌", "仙台",
        "長野", "山梨", "静岡", "茨城", "栃木", "群馬", "新潟", "沖縄", "北海道", "広島", "兵庫", "奈良", "愛知",
    ]

    /// 前に付くと別の地名になる文字（「西新宿」「北千住」「中目黒」）
    private static let placePrefixes: Set<Character> = ["東", "西", "南", "北", "新", "上", "下", "中", "元", "本", "小", "大", "奥", "武", "京"]

    private static func place(in text: String, areas: [SearchArea]) -> Place {
        var best: (area: SearchArea, length: Int)?
        for area in areas {
            guard let hit = matchedKey(of: area, in: text) else { continue }
            if let current = best, (current.length, current.area.count) >= (hit.count, area.count) { continue }
            best = (area, hit.count)
        }
        if let best { return .area(best.area) }
        let withoutTokyo = text.replacingOccurrences(of: "東京都", with: " ")
        if let outside = outsideNames.first(where: withoutTokyo.contains) { return .outsideTokyo(outside) }
        return .none
    }

    /// エリアの名前（「表参道・青山」の各部分、「渋谷駅周辺」の「渋谷」）のうち、文の中で場所として書かれているいちばん長いもの
    private static func matchedKey(of area: SearchArea, in text: String) -> String? {
        names(of: area).filter { isStated($0, in: text) }.max { $0.count < $1.count }
    }

    private static func names(of area: SearchArea) -> Set<String> {
        var names: Set<String> = []
        // `keys` には近くのエリアの別名（「東京駅周辺」など）も入っている
        for name in [area.name] + SearchArea.parts(of: area.name) + area.keys {
            // 「高尾（八王子）」の括弧書きは名前に含めない
            let base = normalize(name).replacingOccurrences(of: #"\(.*?\)"#, with: "", options: .regularExpression)
            for candidate in [base, trimmingSuffix("駅周辺", from: base), trimmingSuffix("周辺", from: base), trimmingSuffix("駅", from: base)]
            where candidate.count >= 2 && candidate != "東京" {
                names.insert(candidate)
            }
        }
        return names
    }

    private static func trimmingSuffix(_ suffix: String, from text: String) -> String {
        text.hasSuffix(suffix) ? String(text.dropLast(suffix.count)) : text
    }

    /// `name` が文の中で場所の名前として書かれているか。前後の文字で別の地名の一部（「浅草橋」の「浅草」、「西新宿」の「新宿」）を除く
    private static func isStated(_ name: String, in text: String) -> Bool {
        var searchStart = text.startIndex
        while let range = text.range(of: name, range: searchStart..<text.endIndex) {
            let before = range.lowerBound > text.startIndex ? text[text.index(before: range.lowerBound)] : nil
            let after = text[range.upperBound...]
            // 「東京渋谷」の「京」は別の地名の始まりではない
            let isPrefixed = before.map(placePrefixes.contains) ?? false
            if !isPrefixed || text[..<range.lowerBound].hasSuffix("東京"), isPlaceEnd(after) { return true }
            searchStart = text.index(after: range.lowerBound)
        }
        return false
    }

    /// 地名の直後としてあり得る続き。漢字・カタカナが続くときは、知っている言葉だけを許す
    private static func isPlaceEnd(_ rest: Substring) -> Bool {
        guard let next = rest.first else { return true }
        if !isKanjiOrKatakana(next) { return true }
        let allowed = [
            "駅", "周辺", "付近", "近辺", "近く", "近所", "エリア", "区", "市内", "テラス", "店内", "室内", "屋外", "犬", "愛犬",
            "大型", "中型", "小型", "営業", "今", "明日", "明後日", "週末", "朝", "昼", "午前", "午後", "夕方", "夜", "深夜",
            "来週", "今週", "週末", "月曜", "火曜", "水曜", "木曜", "金曜", "土曜", "日曜", "土日", "カフェ", "ランチ", "モーニング", "ディナー", "ドッグ", "雨",
        ]
        return allowed.contains { rest.hasPrefix($0) }
    }

    private static func isKanjiOrKatakana(_ character: Character) -> Bool {
        guard let value = character.unicodeScalars.first?.value else { return false }
        return (0x4E00...0x9FFF).contains(value) || (0x30A1...0x30FF).contains(value) || value == 0x3005
    }

    // MARK: 条件

    private static let indoorWords = ["店内", "室内", "屋内", "雨", "寒い", "暑い", "indoor"]
    private static let terraceWords = ["テラス", "外の席", "外席", "屋外", "terrace"]
    private static let menuWords = ["犬メニュー", "犬用メニュー", "わんこメニュー", "ドッグメニュー", "犬のメニュー", "犬のごはん", "犬のご飯", "犬のおやつ"]
    private static let openWords = ["今から", "いまから", "今すぐ", "営業中", "開いて", "やってる"]
    private static let myDogWords = ["うちの子", "うちの犬"]

    private static func conditions(in text: String, hasTargetTime: Bool) -> [SearchCondition] {
        var found: [SearchCondition] = []
        if hasAny(terraceWords, in: text) { found.append(.terrace) }
        if hasAny(indoorWords, in: text) { found.append(.indoor) }
        if hasAny(menuWords, in: text) { found.append(.dogMenu) }
        if !hasTargetTime, hasAny(openWords, in: text) { found.append(.openNow) }
        if hasAny(myDogWords, in: text) { found.append(.myDog) }
        return found
    }

    /// 言葉があり、直後で打ち消されていない（「テラスじゃない」「テラス以外」は条件にしない）
    private static func hasAny(_ words: [String], in text: String) -> Bool {
        words.contains { word in
            guard let range = text.range(of: word) else { return false }
            let rest = text[range.upperBound...]
            return rest.range(of: #"^(席)?(じゃ|では|は|が)?(な[いしく]|無[いしく]|以外|ng|不可|だめ|ダメ|嫌|いや)"#, options: .regularExpression) == nil
        }
    }

    private static func dogSize(in text: String) -> DogSize? {
        if hasAny(["大型犬", "大きい犬", "大きな犬", "ゴールデン", "ラブラドール"], in: text) { return .large }
        if hasAny(["中型犬", "柴犬", "コーギー"], in: text) { return .medium }
        if hasAny(["小型犬", "小さい犬", "小さな犬", "トイプードル", "トイプー", "チワワ", "ダックス"], in: text) { return .small }
        return nil
    }

    // MARK: 日時

    /// 日時の読み取り結果
    private enum TimeReading: Equatable {
        /// 日時の言葉が無い
        case none
        case time(Date)
        /// 今日の大まかな時間帯（「今日のランチ」「今夜」）がもう過ぎている。「今」として扱う
        case now
        /// 日時は書いてあるが使えない（過ぎた時刻・選べる7日間の外・読めない日付）。別の日に読み替えず、画面で伝える
        case unusable
    }

    /// 日の読み取り結果
    private enum DayReading: Equatable {
        case none
        /// 今日からの日数
        case offset(Int)
        case unusable
    }

    private static func timeReading(in text: String, now: Date) -> TimeReading {
        let day = dayReading(in: text, now: now)
        let clock = minutesOfDay(in: text)
        var offset = 0
        switch day {
        case .unusable: return .unusable
        case .offset(let value): offset = value
        case .none:
            guard let clock else { return .none }
            // 時刻だけで、今日のその時刻を過ぎていれば明日
            if clock.minutes <= TargetTime.minutesOfDay(now) { offset = 1 }
        }
        // 日だけのときは「いつ行く？」の初期値と同じ昼12時。24時以降（夜12時・深夜1時）は翌日の0時から数える
        guard let start = TargetTime.date(dayOffset: offset, minutes: 0, now: now) else { return .unusable }
        let time = start.addingTimeInterval(Double(clock?.minutes ?? TargetTime.defaultMinutes) * 60)
        if time <= now {
            // 「今」と読み替えてよいのは「今日のランチ」「今夜」のように今日と書いてあるときだけ。曜日や日付は次の週のつもりかもしれない
            let saysToday = ["今日", "きょう", "今夜"].contains(where: text.contains)
            return saysToday && clock?.isExact != true ? .now : .unusable
        }
        return TargetTime.selection(of: time, now: now) == nil ? .unusable : .time(time)
    }

    private static func dayReading(in text: String, now: Date) -> DayReading {
        func matches(_ pattern: String) -> [Int]? {
            guard let regex = try? NSRegularExpression(pattern: pattern),
                  let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
            return (1..<match.numberOfRanges).compactMap { Range(match.range(at: $0), in: text).flatMap { Int(text[$0]) } }
        }
        let options = TargetTime.dayOptions(now: now)
        /// 選べる7日間の中の、その日付
        func reading(month: Int?, day: Int) -> DayReading {
            let hit = options.first { option in
                let parts = option.dateText.split(separator: "/").compactMap { Int($0) }
                return parts.count == 2 && parts[1] == day && (month == nil || parts[0] == month)
            }
            return hit.map { .offset($0.offset) } ?? .unusable
        }

        // どの日か決められない言葉。黙って近い日に読み替えない（「来月の5日」を今月の5日と読まないよう、日付より先に見る）
        if ["再来週", "来月", "再来月", "正月", "祝日", "連休", "年末", "年始", "平日", "休日", "次の次"].contains(where: text.contains) { return .unusable }

        // 日付
        if let value = matches(#"(?<![0-9])([0-9]{1,2})(?:月|/)([0-9]{1,2})(?![0-9:時])"#), value.count == 2 {
            return reading(month: value[0], day: value[1])
        }
        if matches(#"([0-9]{1,2})月"#) != nil { return .unusable }
        if text.contains("大晦日") { return reading(month: 12, day: 31) }
        if text.contains("元日") || text.contains("元旦") { return reading(month: 1, day: 1) }
        if let value = matches(#"(?<![0-9])([0-9]{1,2})日後"#), let days = value.first {
            return options.contains { $0.offset == days } ? .offset(days) : .unusable
        }
        if let value = matches(#"(?<![0-9])([0-9]{1,2})日(?!間)"#), let day = value.first { return reading(month: nil, day: day) }

        if text.contains("明々後日") || text.contains("しあさって") { return .offset(3) }
        if text.contains("明後日") || text.contains("あさって") { return .offset(2) }
        if text.contains("明日") || text.contains("あした") { return .offset(1) }
        if text.contains("今日") || text.contains("きょう") || text.contains("今夜") { return .offset(0) }

        let isNextWeek = text.contains("来週")
        let weekdays = ["月", "火", "水", "木", "金", "土", "日"]
        /// 「来週」は次の月曜から始まる週。それ以外は今日を含む次のその曜日
        func offset(of weekday: String) -> DayReading {
            guard let index = weekdays.firstIndex(of: weekday),
                  let today = weekdays.firstIndex(of: TargetTime.weekdayName(of: now)) else { return .unusable }
            let days = isNextWeek ? 7 - today + index : (index - today + 7) % 7
            return days < TargetTime.dayCount ? .offset(days) : .unusable
        }
        for weekday in weekdays where text.contains(weekday + "曜") { return offset(of: weekday) }
        if text.contains("週末") || text.contains("土日") {
            // 今日が日曜なら今日、それ以外は次の土曜
            return !isNextWeek && TargetTime.weekdayName(of: now) == "日" ? .offset(0) : offset(of: "土")
        }
        return isNextWeek ? .unusable : .none
    }

    /// 0時からの分。翌日にかかる時刻（夜12時・深夜1時）は 1440 以上になる
    private static func minutesOfDay(in text: String) -> (minutes: Int, isExact: Bool)? {
        let pattern = #"(?<![0-9])([0-9]{1,2})(?::([0-9]{2})(?![0-9])|時(?!間)(?:(半)|([0-9]{1,2})分)?)"#
        if let regex = try? NSRegularExpression(pattern: pattern),
           let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) {
            func group(_ index: Int) -> String? { Range(match.range(at: index), in: text).map { String(text[$0]) } }
            var hour = Int(group(1) ?? "") ?? 99
            let minute = group(3) != nil ? 30 : Int(group(2) ?? group(4) ?? "0") ?? 0
            guard hour <= 24, minute < 60, hour < 24 || minute == 0 else { return nil }
            let isAfternoon = text.contains("午後") || text.contains("夕方")
            let isMorning = !isAfternoon && (text.contains("朝") || text.contains("午前"))
            let isNight = text.contains("夜") || text.contains("深夜")
            if isNight, hour <= 4 || hour == 12 {
                // 夜12時は翌0時、夜1時は翌1時
                hour = hour == 12 ? 24 : hour + 24
            } else if !isMorning, hour < 12, isNight || isAfternoon {
                hour += 12
            } else if !isMorning, text.contains("昼"), hour == 0 {
                hour = 12
            } else if !isMorning, (1...6).contains(hour) {
                // 「3時に」はお昼すぎの3時と読む（読み取った時刻は画面に出す）
                hour += 12
            }
            return (hour * 60 + minute, true)
        }
        // 大まかな時間帯
        if ["朝", "モーニング", "午前"].contains(where: text.contains) { return (9 * 60, false) }
        if ["昼", "ランチ"].contains(where: text.contains) { return (12 * 60, false) }
        if text.contains("午後") { return (15 * 60, false) }
        if text.contains("夕方") { return (17 * 60, false) }
        if ["夜", "ディナー"].contains(where: text.contains) { return (18 * 60, false) }
        return nil
    }
}
