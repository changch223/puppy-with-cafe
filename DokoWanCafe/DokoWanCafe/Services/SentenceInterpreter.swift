import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// 辞書で読み取れなかったひとことを、iPhone 内蔵のAI（対応機種・iOS 26以降だけ）で検索の条件に直す。
/// 端末の中だけで動き、外へは送らない（憲章 原則III）。AI には店の可否を答えさせず、条件の言葉だけを選ばせる（原則I）。
/// 出てきた条件は必ず `SentenceQuery.parse` に通すので、索引に無い場所や辞書に無い条件は入らない。
enum SentenceInterpreter {
    static var isAvailable: Bool {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            return SystemLanguageModel.default.isAvailable
        }
        #endif
        return false
    }

    /// 検索の言葉に直した文（「土曜 14:00 中目黒 テラス」）。読み取れなければ nil
    static func rewrite(_ text: String, areaNames: [String]) async -> String? {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            guard SystemLanguageModel.default.isAvailable else { return nil }
            let session = LanguageModelSession(instructions: """
            犬と入れる東京のカフェを探す文から、検索の条件だけを取り出します。書かれていない条件は空のままにします。
            場所は次の一覧から、文の場所にいちばん近い1つを選びます。一覧で表せなければ空にします。
            一覧: \(areaNames.prefix(150).joined(separator: "、"))
            """)
            let options = GenerationOptions(sampling: .greedy)
            guard let reading = try? await session.respond(
                to: String(text.prefix(AppRoute.maxQueryLength)), generating: SentenceReading.self, options: options
            ).content else { return nil }
            return canonicalText(
                place: reading.place, day: reading.day, hour: reading.hour, seat: reading.seat,
                dogSize: reading.dogSize, wantsDogMenu: reading.wantsDogMenu, areaNames: areaNames
            )
        }
        #endif
        return nil
    }

    /// AI の答えを、辞書が読める言葉だけに直す。決めた選択肢の外の値は捨てる
    static func canonicalText(
        place: String, day: String, hour: Int, seat: String, dogSize: String, wantsDogMenu: Bool, areaNames: [String]
    ) -> String? {
        var words: [String] = []
        if areaNames.contains(place) { words.append(place) }
        if ["今日", "明日", "明後日", "週末", "月曜", "火曜", "水曜", "木曜", "金曜", "土曜", "日曜"].contains(day) { words.append(day) }
        if (0...23).contains(hour) { words.append(hour < 12 ? "午前\(hour)時" : "\(hour)時") }
        if ["店内", "テラス"].contains(seat) { words.append(seat) }
        if ["小型犬", "中型犬", "大型犬"].contains(dogSize) { words.append(dogSize) }
        if wantsDogMenu { words.append("犬メニュー") }
        return words.isEmpty ? nil : words.joined(separator: " ")
    }
}

#if canImport(FoundationModels)
@available(iOS 26.0, *)
@Generable
private struct SentenceReading {
    @Guide(description: "一覧にある場所の名前。文に場所が無ければ空")
    var place: String
    @Guide(description: "行く日。文に無ければ「なし」", .anyOf(["なし", "今日", "明日", "明後日", "週末", "月曜", "火曜", "水曜", "木曜", "金曜", "土曜", "日曜"]))
    var day: String
    @Guide(description: "行く時刻（24時間で0〜23）。文に無ければ -1")
    var hour: Int
    @Guide(description: "席。雨や寒さを避けたいなら店内、外がよければテラス。文に無ければ「なし」", .anyOf(["なし", "店内", "テラス"]))
    var seat: String
    @Guide(description: "犬の大きさ。文に無ければ「なし」", .anyOf(["なし", "小型犬", "中型犬", "大型犬"]))
    var dogSize: String
    @Guide(description: "犬用のメニューが欲しいと書いてあるか")
    var wantsDogMenu: Bool
}
#endif
