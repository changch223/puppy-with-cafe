import Foundation

/// App Store の評価をお願いするタイミングの判定（純ロジック, 憲章 原則IV）。
/// 「行った」を記録した直後だけ。入れたか断られたか・満足したかでは分けない（評価を選別しない）。
/// 実際に出すかどうかは iOS が決める（年3回まで）。
enum ReviewPrompt {
    /// お願いするまでに要る「行った」の数（1軒目の直後はまだ頼まない）
    static let minimumVisits = 2
    /// 前にお願いしてから空ける日数
    static let intervalDays = 120

    static func shouldAsk(visitedBefore: Int, visitedAfter: Int, lastAsked: Date?, now: Date) -> Bool {
        guard visitedAfter > visitedBefore, visitedAfter >= minimumVisits else { return false }
        guard let lastAsked else { return true }
        return now.timeIntervalSince(lastAsked) >= Double(intervalDays) * 86_400
    }
}
