import SwiftUI

/// 詳細の「自分の記録」（2.0）: 行ってみて入れたか・自分用のメモ。「行った」を記録した店（または記録がある店）で出す。
/// 端末の中だけに保存し、店の可否の表示は変えない。運営へ知らせるのは、利用者が自分でメールを送ったときだけ。
struct CafeDetailVisitCard: View {
    let cafe: Cafe
    @ObservedObject var store: VisitRecordStore
    @Environment(\.dogProfile) private var dog
    @Environment(\.openURL) private var openURL
    @State private var memo = ""
    @State private var showMailUnavailable = false
    @FocusState private var isEditing: Bool

    private var record: VisitRecord { store.record(for: cafe.id) }

    var body: some View {
        CafeDetailCard(title: String(localized: "自分の記録")) {
            Text("\(dog?.callName ?? String(localized: "うちの子"))は入れましたか？")
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                ForEach(VisitRecord.Outcome.allCases) { outcome in
                    outcomeButton(outcome)
                }
            }

            TextField(String(localized: "メモ（席・ひとこと・次に頼みたいもの）"), text: $memo, axis: .vertical)
                .lineLimit(2...6)
                .focused($isEditing)
                .padding(10)
                .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 10))
                .onChange(of: memo) { _, new in
                    if new.count > VisitRecord.maxMemoLength { memo = String(new.prefix(VisitRecord.maxMemoLength)) }
                    store.setMemo(memo, for: cafe.id)
                }

            Text("記録とメモはこの端末の中だけに保存されます。お店の表示は変わりません。")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if let url = VisitReportMail.url(cafe: cafe, record: record) {
                Button {
                    openURL(url) { accepted in if !accepted { showMailUnavailable = true } }
                } label: {
                    Label(String(localized: "入れたか断られたかを運営にメールで知らせる"), systemImage: "envelope")
                        .font(.subheadline)
                        .multilineTextAlignment(.leading)
                        .frame(minHeight: 44)
                }
                .accessibilityHint(Text("メールの下書きを開きます。メモは入りません"))
            }
        }
        .onAppear { memo = record.memo }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button(String(localized: "完了")) { isEditing = false }
            }
        }
        .alert(String(localized: "メールアプリを開けませんでした"), isPresented: $showMailUnavailable) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("\(AppEnvironment.supportEmail) へお知らせください。")
        }
    }

    private func outcomeButton(_ outcome: VisitRecord.Outcome) -> some View {
        let isOn = record.outcome == outcome
        return Button {
            store.setOutcome(isOn ? nil : outcome, for: cafe.id)
        } label: {
            Label(outcome.label, systemImage: isOn ? "checkmark.circle.fill" : "circle")
                .font(.subheadline.bold())
                .frame(maxWidth: .infinity, minHeight: 44)
                .foregroundStyle(isOn ? Color.onBrand : Color.primary)
                .background(isOn ? Color.brand : Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}
