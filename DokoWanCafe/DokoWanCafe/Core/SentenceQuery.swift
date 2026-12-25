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
    var isUseful: Bool { outsideTokyoName == nil && (clueCount >= 2 || targetTime != nil) }

    /// 読み取った内容（「中目黒の周り」「土 14:00」「テラス席OK」）
    var labels: [String] {
        var labels: [String] = []
        if let area { labels.append(String(localized: "\(area.name)の周り")) }
        if let targetTime { labels.append(TargetTime.shortLabel(targetTime)) }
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

        query.targetTime = targetTime(in: rest, now: now)
        query.conditions = conditions(in: rest, hasTargetTime: query.targetTime != nil)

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
        if dog == nil { query.conditions.removeAll { $0 == .myDog } }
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
        for name in [area.name] + SearchArea.parts(of: area.name) {
            // 「高尾（八王子）」の括弧書きは名前に含めない
            let base = normalize(name).replacingOccurrences(of: #"\(.*?\)"#, with: "", options: .regularExpression)
            for candidate in [base, trimmingSuffix("駅周辺", from: base), trimmingSuffix("周辺", from: base), trimmingSuffix("駅", from: base)]
            where candidate.count >= 2 {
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
            if !(before.map(placePrefixes.contains) ?? false), isPlaceEnd(after) { return true }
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
            "月曜", "火曜", "水曜", "木曜", "金曜", "土曜", "日曜", "土日", "カフェ", "ランチ", "モーニング", "ディナー", "ドッグ", "雨",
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

    private static func targetTime(in text: String, now: Date) -> Date? {
        let day = dayOffset(in: text, now: now)
        let minutes = minutesOfDay(in: text)
        guard day != nil || minutes != nil else { return nil }
        // 日だけのときは「いつ行く？」の初期値と同じ昼12時
        let clock = minutes ?? TargetTime.defaultMinutes
        var offset = day ?? 0
        // 時刻だけで、今日のその時刻を過ぎていれば明日
        if day == nil, clock <= TargetTime.minutesOfDay(now) { offset = 1 }
        // 24時以降（夜12時・深夜1時）は翌日の0時から数える
        guard let start = TargetTime.date(dayOffset: offset, minutes: 0, now: now) else { return nil }
        return start.addingTimeInterval(Double(clock) * 60)
    }

    private static func dayOffset(in text: String, now: Date) -> Int? {
        if text.contains("明後日") || text.contains("あさって") { return 2 }
        if text.contains("明日") || text.contains("あした") { return 1 }
        if text.contains("今日") || text.contains("きょう") || text.contains("今夜") { return 0 }
        let options = TargetTime.dayOptions(now: now)
        func offset(of weekday: String) -> Int? {
            options.first { TargetTime.weekdayName(of: $0.startOfDay) == weekday }?.offset
        }
        for weekday in ["月", "火", "水", "木", "金", "土", "日"] where text.contains(weekday + "曜") {
            return offset(of: weekday)
        }
        if text.contains("週末") || text.contains("土日") {
            // 今日が日曜なら今日、それ以外は次の土曜
            return TargetTime.weekdayName(of: now) == "日" ? 0 : offset(of: "土")
        }
        return nil
    }

    /// 0時からの分。翌日にかかる時刻（夜12時・深夜1時）は 1440 以上になる
    private static func minutesOfDay(in text: String) -> Int? {
        let pattern = #"(?<![0-9])([0-9]{1,2})(?::([0-9]{2})(?![0-9])|時(?!間)(?:(半)|([0-9]{1,2})分)?)"#
        if let regex = try? NSRegularExpression(pattern: pattern),
           let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) {
            func group(_ index: Int) -> String? { Range(match.range(at: index), in: text).map { String(text[$0]) } }
            var hour = Int(group(1) ?? "") ?? 99
            let minute = group(3) != nil ? 30 : Int(group(2) ?? group(4) ?? "0") ?? 0
            guard hour <= 24, minute < 60, hour < 24 || minute == 0 else { return nil }
            let isMorning = text.contains("朝") || text.contains("午前") || text.contains("早朝")
            let isNight = text.contains("夜") || text.contains("深夜")
            let isAfternoon = text.contains("午後") || text.contains("夕方") || text.contains("昼")
            if isNight, hour <= 4 || hour == 12 {
                // 夜12時は翌0時、夜1時は翌1時
                hour = hour == 12 ? 24 : hour + 24
            } else if !isMorning, hour < 12, isNight || isAfternoon && hour < 7 {
                hour += 12
            } else if !isMorning, (1...6).contains(hour) {
                // 「3時に」はお昼すぎの3時と読む（読み取った時刻は画面に出す）
                hour += 12
            }
            return hour * 60 + minute
        }
        // 大まかな時間帯
        if ["朝", "モーニング", "午前"].contains(where: text.contains) { return 9 * 60 }
        if ["昼", "ランチ"].contains(where: text.contains) { return 12 * 60 }
        if text.contains("午後") { return 15 * 60 }
        if text.contains("夕方") { return 17 * 60 }
        if ["夜", "ディナー"].contains(where: text.contains) { return 18 * 60 }
        return nil
    }
}
