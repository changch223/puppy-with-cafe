import XCTest
@testable import DokoWanCafe

/// 「ひとことで探す」の読み取り（2.0）
final class SentenceQueryTests: XCTestCase {
    /// 2026-12-25（金）10:00 東京
    private let now = date(2026, 12, 25, 10, 0)

    private static func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        return calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    private func date(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date { Self.date(2026, 12, day, hour, minute) }

    private func area(_ name: String, _ count: Int = 10) -> SearchArea {
        SearchArea(name: name, latitude: 35.6, longitude: 139.7, count: count)
    }

    private var areas: [SearchArea] {
        ["渋谷", "新宿", "中目黒", "目黒", "浅草", "表参道・青山", "天王洲アイル", "二子玉川", "東京駅周辺", "高尾（八王子）"].map { area($0) }
    }

    private func parse(_ text: String, dog: DogProfile? = nil, now: Date? = nil) -> SentenceQuery {
        SentenceQuery.parse(text, areas: areas, dog: dog, now: now ?? self.now)
    }

    func test_場所と日時と席をまとめて読む() {
        let query = parse("土曜の14時、中目黒でテラス")
        XCTAssertEqual(query.area?.name, "中目黒")
        XCTAssertEqual(query.targetTime, date(26, 14))
        XCTAssertEqual(query.conditions, [.terrace])
        XCTAssertTrue(query.isUseful)
        XCTAssertEqual(query.labels, ["中目黒の周り", "12/26 土 14:00", "テラス席OK"])
    }

    func test_長い地名と部分の地名() {
        XCTAssertEqual(parse("青山でランチ").area?.name, "表参道・青山")
        XCTAssertEqual(parse("東京駅の近くで店内").area?.name, "東京駅周辺")
        XCTAssertEqual(parse("高尾で明日").area?.name, "高尾（八王子）")
        XCTAssertEqual(parse("目黒で明日").area?.name, "目黒")
        XCTAssertEqual(parse("明日渋谷テラス").area?.name, "渋谷")
        XCTAssertEqual(parse("渋谷駅で土曜").area?.name, "渋谷")
    }

    func test_別の地名の一部は当てない() {
        XCTAssertNil(parse("浅草橋で土曜14時").area, "浅草橋は浅草ではない")
        XCTAssertNil(parse("西新宿で土曜14時").area)
        XCTAssertNil(parse("新宿御苑で土曜14時").area)
        XCTAssertEqual(parse("浅草で土曜14時").area?.name, "浅草")
        XCTAssertEqual(parse("浅草橋より浅草で土曜").area?.name, "浅草")
    }

    func test_時刻の書き方() {
        XCTAssertEqual(parse("土曜19時30分 渋谷").targetTime, date(26, 19, 30))
        XCTAssertEqual(parse("土曜19時半 渋谷").targetTime, date(26, 19, 30))
        XCTAssertEqual(parse("土曜１９：３０ 渋谷").targetTime, date(26, 19, 30))
        XCTAssertEqual(parse("土曜の夜8時 渋谷").targetTime, date(26, 20))
        XCTAssertEqual(parse("土曜の午後1時 渋谷").targetTime, date(26, 13))
        XCTAssertEqual(parse("土曜3時 渋谷").targetTime, date(26, 15))
        XCTAssertEqual(parse("土曜の朝8時 渋谷").targetTime, date(26, 8))
        XCTAssertEqual(parse("土曜の夜12時 渋谷").targetTime, date(27, 0), "夜12時は翌日の0時")
        XCTAssertEqual(parse("土曜の深夜1時 渋谷").targetTime, date(27, 1))
        XCTAssertEqual(parse("土曜の夜 渋谷").targetTime, date(26, 18))
        XCTAssertNil(parse("渋谷で2時間").targetTime, "時間の長さは時刻ではない")
        XCTAssertNil(parse("渋谷で99時").targetTime)
    }

    func test_日の書き方() {
        XCTAssertEqual(parse("今日の15時 渋谷").targetTime, date(25, 15))
        XCTAssertEqual(parse("明日 渋谷").targetTime, date(26, 12))
        XCTAssertEqual(parse("明後日 渋谷").targetTime, date(27, 12))
        XCTAssertEqual(parse("週末 渋谷").targetTime, date(26, 12))
        XCTAssertEqual(parse("週末 渋谷", now: Self.date(2026, 12, 27, 9, 0)).targetTime, date(27, 12), "日曜なら今日")
        XCTAssertEqual(parse("金曜 渋谷").targetTime, date(25, 12))
        XCTAssertEqual(parse("15時 渋谷").targetTime, date(25, 15))
        XCTAssertEqual(parse("9時 渋谷").targetTime, date(26, 9), "今日の9時は過ぎているので明日")
    }

    func test_午後と夕方は夜の時刻も午後に読む() {
        XCTAssertEqual(parse("土曜の午後7時、渋谷").targetTime, date(26, 19))
        XCTAssertEqual(parse("土曜の午後8時半、渋谷").targetTime, date(26, 20, 30))
        XCTAssertEqual(parse("明日の夕方7時、渋谷").targetTime, date(26, 19))
        XCTAssertEqual(parse("土曜の午後11時、渋谷").targetTime, date(26, 23))
        XCTAssertEqual(parse("土曜の午後12時、渋谷").targetTime, date(26, 12))
        XCTAssertEqual(parse("土曜の昼11時、渋谷").targetTime, date(26, 11))
        XCTAssertEqual(parse("土曜の昼1時、渋谷").targetTime, date(26, 13))
        XCTAssertEqual(parse("土曜の午前11時、渋谷").targetTime, date(26, 11))
    }

    func test_日付と来週() {
        XCTAssertEqual(parse("12月31日の14時 渋谷").targetTime, date(31, 14))
        XCTAssertEqual(parse("12/27 14:30 渋谷").targetTime, date(27, 14, 30))
        XCTAssertEqual(parse("31日の14時 渋谷").targetTime, date(31, 14))
        XCTAssertEqual(parse("大晦日の昼 渋谷").targetTime, date(31, 12))
        XCTAssertEqual(parse("3日後 渋谷").targetTime, date(28, 12))
        // 金曜から見た来週の月曜は3日後、来週の土曜は8日後（選べる7日間の外）
        XCTAssertEqual(parse("来週の月曜14時 渋谷").targetTime, date(28, 14))
        for text in ["来週の土曜14時 渋谷", "来週末 渋谷", "来週 渋谷", "1月2日の14時 渋谷", "元日のランチ 渋谷", "2月30日 渋谷", "再来週の月曜 渋谷", "正月 渋谷", "来月の31日 渋谷", "平日のランチ 渋谷", "休日のランチ 渋谷"] {
            let query = parse(text)
            XCTAssertNil(query.targetTime, text)
            XCTAssertTrue(query.hasUnusableTime, text)
            XCTAssertTrue(query.isUseful, text)
            XCTAssertFalse(query.canApplyDirectly, text)
        }
        XCTAssertEqual(parse("元日のランチ 渋谷", now: date(28, 10)).targetTime, Self.date(2027, 1, 1, 12, 0))
    }

    func test_過ぎた時刻は選ばない() {
        let saturdayEvening = date(26, 18)
        XCTAssertTrue(parse("土曜の14時 渋谷", now: saturdayEvening).hasUnusableTime)
        XCTAssertTrue(parse("今日の9時 渋谷").hasUnusableTime)
        XCTAssertTrue(parse("土曜のランチ 渋谷", now: saturdayEvening).hasUnusableTime, "曜日は「今」に読み替えない")
        for text in ["今日のランチ 渋谷", "今夜 渋谷"] {
            let query = parse(text, now: date(25, 19))
            XCTAssertNil(query.targetTime, text)
            XCTAssertEqual(query.conditions, [.openNow], text)
            XCTAssertFalse(query.hasUnusableTime, text)
        }
        XCTAssertNil(parse("明後日の深夜1時 渋谷", now: date(25, 10)).targetTime.flatMap { $0 <= date(25, 10) ? $0 : nil })
    }

    func test_そのまま検索してよいのは全部読めたときだけ() {
        XCTAssertTrue(parse("中目黒で土曜14時、テラス").canApplyDirectly)
        XCTAssertFalse(parse("中目黒で小型犬OK").canApplyDirectly)
        XCTAssertTrue(parse("中目黒で小型犬OK").isUseful)
        XCTAssertFalse(parse("中目黒でうちの子OK").canApplyDirectly)
        XCTAssertFalse(parse("土曜14時、テラス").canApplyDirectly)
        XCTAssertEqual(parse("長野で土曜14時、テラス").outsideTokyoName, "長野")
    }

    func test_別名と東京を付けた地名() {
        let marunouchi = SearchArea(name: "丸の内・神田", latitude: 35.68, longitude: 139.76, count: 5, keys: ["丸の内・神田", "丸の内", "神田", "東京駅周辺"])
        let query = SentenceQuery.parse("東京駅で土曜14時", areas: [marunouchi], dog: nil, now: now)
        XCTAssertEqual(query.area?.name, "丸の内・神田")
        XCTAssertNil(SentenceQuery.parse("東京でテラス", areas: [marunouchi], dog: nil, now: now).area)
        XCTAssertEqual(parse("東京渋谷でテラス").area?.name, "渋谷")
    }

    func test_打ち消された条件は入れない() {
        XCTAssertEqual(parse("渋谷でテラス以外、明日").conditions, [])
        XCTAssertEqual(parse("渋谷 テラスじゃなくて店内").conditions, [.indoor])
        XCTAssertEqual(parse("雨でも渋谷で").conditions, [.indoor])
    }

    func test_犬の大きさ() {
        XCTAssertEqual(parse("渋谷で大型犬").conditions, [.largeDog])
        let small = parse("渋谷で小型犬")
        XCTAssertEqual(small.conditions, [])
        XCTAssertEqual(small.unusedDogSize, .small, "絞り込みに使えないことを画面で伝える")
        let mine = parse("渋谷で小型犬", dog: DogProfile(size: .small))
        XCTAssertEqual(mine.conditions, [.myDog])
        XCTAssertNil(mine.unusedDogSize)
        XCTAssertEqual(parse("渋谷でうちの子").conditions, [], "未設定なら絞れない")
    }

    func test_都外の地名は伝える() {
        XCTAssertEqual(parse("横浜で土曜14時").outsideTokyoName, "横浜")
        XCTAssertFalse(parse("横浜で土曜14時").isUseful)
        XCTAssertNil(parse("東京都内で土曜").outsideTokyoName, "東京都の「京都」に当てない")
    }

    func test_手がかりが少ない入力では提案しない() {
        XCTAssertFalse(parse("渋谷").isUseful)
        XCTAssertFalse(parse("テラス").isUseful)
        XCTAssertFalse(parse("").isUseful)
        XCTAssertFalse(parse("おいしいコーヒー").isUseful)
    }

    func test_AIの答えは決めた言葉だけに直す() {
        let names = ["渋谷"]
        XCTAssertEqual(
            SentenceInterpreter.canonicalText(place: "渋谷", day: "土曜", hour: 14, seat: "テラス", dogSize: "なし", wantsDogMenu: false, areaNames: names),
            "渋谷 土曜 14時 テラス"
        )
        XCTAssertNil(SentenceInterpreter.canonicalText(
            place: "架空の町", day: "いつか", hour: -1, seat: "屋根裏", dogSize: "超大型", wantsDogMenu: false, areaNames: names
        ))
        XCTAssertEqual(parse("午前6時 渋谷").targetTime, date(26, 6), "AIの朝の時刻を午後に読み替えない")
    }
}
