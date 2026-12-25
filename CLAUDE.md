# DokoWanCafe — プロジェクト指針（AIエージェント向け）

犬同伴OKカフェを現在地から地図で探す iOS アプリ。Spec-Driven Development（Spec Kit）で開発。

> 🤝 **引き継ぎ・別PCで再開する場合は [`HANDOFF.md`](HANDOFF.md) を最初に読むこと**（現状・環境構築・次の作業・注意点の全体像）。

**製品名（表示名）: 「Puppy With Cafe」**（2026-07-05 決定）。リポジトリ・Xcodeターゲット等のコードネームは DokoWanCafe のまま（表示名は `INFOPLIST_KEY_CFBundleDisplayName` で設定）。

**GitHub**: https://github.com/changch223/puppy-with-cafe （public）。**データ配信**: GitHub Pages `https://changch223.github.io/puppy-with-cafe/data/cafes.json`（`AppEnvironment.defaultCafesDataURL` に設定済み・E2E確認済み）。プライバシーポリシー: 同 `docs/privacy.html`。データ反映＝`export_cafes.py` 実行 → `build_area_pages.py` 実行（エリア別の紹介ページ） → commit → **push**（pushで配信される）。

## データ調査（database構築）
- カフェ調査の引き継ぎブリーフ: **`research-agent/README.md`**（収集項目・絶対ルール・手順のすべて）＋ `research-agent/progress.md`（エリア別進捗）
- 専用エージェント定義: `.claude/agents/cafe-researcher.md` —「cafe-researcher で代官山エリアを調査して」のように依頼する
- 調査エージェントは**コミットしない**。差分（CHANGELOG・git diff）を運営がレビューして反映＝承認（FR-024 の運営承認と同じ構図）
- 姉妹リポジトリ **CafeResearchAgent**（`../CafeResearchAgent/`）が spec-kit で独立運用する調査基盤。手動調査バッチを `staging/<日付>-<エリア>/` に納品し、本リポジトリへは運営レビュー後に `export_cafes.py --check` 通過を確認して反映する。2026-07-18 に初期34エリア268件を反映し、その後 2026-08 の wave2〜4 等で **859件**（2026-11-02 時点）まで拡大（詳細: 同リポジトリ `HANDOFF.md` / `agent/progress.md`）。座標は 2026-10-17 に abr-geocoder + 国土地理院で住所照合し167件を更新済み＋住所修正2店（台帳 `data/master/coord_sources.csv`）。さらに manual 40店のうち38店と町字止まり keep_coarse 92店は食べログ等の店舗ページのピン（原則2出典・単一出典5店は GSI 町丁目一致で採用）で更新済み（2026-10-17〜18・method=shop_pin / shop_pin_single）。台帳の現在の内訳: fix 566（バッチR・S・T・U・V・W・X・Y・Z・AA・AB の新規264店を含む）・keep 274・manual 0・keep_coarse 0。ERIC ROSE は 2026-10-20 に食べログのピン（食べログ・公式埋め込み・さんたつの3本が22m以内で一致）で更新済み。manual だったパークス光が丘も 2026-10-24 に運営確認の Google マップのピンと食べログのピンの一致で解消

## データ反映の運用（2026-08〜10・cc-crew）
- 調査は CSV に直接書かず **JSON で納品 → 1体が集約して CSV 反映 → qa-reviewer が原文突き合わせ QA → PR → 運営がマージ（＝承認＝Pages 配信）**。営業時間の構造化は二重独立変換で一致分のみ採用。手順・ルールの詳細は `HANDOFF.md` §5 と `research-agent/gap-handover-2026-08.md`。未掲載店を新しく載せるときの採用基準（店舗側の根拠・営業継続・店内の判定・営業時間・座標）は `research-agent/new-shops-handover-2026-11.md`。

## 進め方
- ワークフロー: `/speckit-constitution` → `/speckit-specify` → `/speckit-clarify` → `/speckit-plan` → `/speckit-tasks` → `/speckit-implement`
- 憲章: `.specify/memory/constitution.md`（**最優先。特に 原則I 信頼できるデータ / 原則III プライバシー は必須ゲート**）
- フィーチャー: `specs/001-dog-cafe-map/`（中核: 発見・信頼・報告。contracts/ にデータ契約）、`specs/002-cafe-rich-info/`（詳細充実: 営業時間+営業中バッジ・電話/予約・公式リンク・犬向け設備4項目・運営転記メモ）

## 画面構成（再設計 段階1〜4 完了・2026-10-26）
- 下に3タブ: **さがす**（地図＋検索バー＋条件チップ4つ〔絞り込み・いつ行く？・うちの子OK・営業中〕＋3段の一覧シート＋横にめくれるピンのカード＋引いたときのエリア表示。`Features/Map/SearchTabView.swift`）／**保存**（行きたい・行った。`Features/Saved/SavedView.swift`）／**うちの子**（犬の設定・データ更新日・ピンの見かた・このアプリについて。`Features/About/MyDogView.swift`）。
- 店の詳細（`Features/CafeDetail/`）は先頭に**答えのカード**（`Core/CafeDetailAnswer.swift`）と根拠の1行。根拠をタップすると参考記事の**根拠のシート**。
- 「いつ行く？」（`Features/Map/PlanTimeSheet.swift`・`Core/TargetTime.swift`）で日時を選ぶと、その時刻に営業中の店だけを表示。決めた時刻は保存しない。
- 「うちの子」（`Core/DogProfile.swift`・`Core/DogFit.swift`・`Services/DogProfileStore.swift`）: 大きさ・過ごし方を端末内（UserDefaults）にだけ保存し、席（店内・テラス）ごとに入れるかを判定する。**データに明記された事実だけで判定し、推測で「うちの子OK」と言わない（原則I）。**
- **v2.0**: ひとことで探す・犬の名前と写真・自分の記録・保存した店の変化・ウィジェット・Siri/Spotlight・広告（AdMob）。中身と主要ファイルは `HANDOFF.md` §2。**広告は憲章 原則III の決まり（「広告」と明示・地図と一覧に混ぜない・現在地や犬の情報を渡さない・ATT なし）に従う。**
- 主要ファイルの一覧と全体像は `HANDOFF.md` §2.5。旧「右上のアイコン」「お気に入り」「AreaPickerView」は上記に置き換わった（お気に入りは「行きたい」へ移行）。

## 技術スタック（plan.md 準拠）
- **Swift 5.9+ / iOS 17+**、UIは **SwiftUI 優先**、地図（形と色のピン・衝突間引き）のみ **MKMapView を UIViewRepresentable で橋渡し**
- アーキテクチャ **MVVM**。純ロジック（距離/名寄せ/矛盾解決/フィルタ）は `Core/` に隔離し **XCTest 必須**
- MapKit / CoreLocation（**WhenInUse**）。サインインなし（AuthenticationServices は旧A案の保管コードのみ）
- **バックエンド（2026-07-05 構成Bに改訂, research.md R11）**: サーバーレス。**マスターCSV `data/master/*.csv`（Google Sheet 移行まで）→ `tools/export_cafes.py`（検証・矛盾/代表導出・差分CHANGELOG）→ `cafes.json`** をアプリにバンドル＋静的URL（GitHub Pages 予定）から遠隔更新（`Services/StaticCafeRepository.swift`）。検索・距離計算は端末内完結（位置情報を送信しない）。実データ: **859件・東京都内**（出典1907件。初期268件＝天王洲アイル5＋姉妹リポジトリ `../CafeResearchAgent/` の手動調査263件に、2026-08 の wave2〜4 で追加。大型犬可否 約264件・曜日別営業時間 約663件を構造化済み。座標は 2026-10-17 の ABR/GSI 照合で167件＋住所修正2店を更新済み、さらに manual 40店のうち38店と keep_coarse 92店は店舗ページのピンで更新済み（台帳: fix 566・keep 274・manual 0・keep_coarse 0）。件数は 2026-11-02 時点）。テストは凍結フィクスチャ（`DokoWanCafeTests/Fixtures/`）を使用
- 誤り報告は **Google フォーム**（プリフィル。`AppEnvironment.defaultReportFormTemplate`（`App/AppConfig.swift`）に設定予定）— **フォーム未作成。v1.0 は GitHub Issues を窓口にして提出**（報告ボタンは URL 未設定の間は自動で非表示。後日導入の手順は `docs/appstore/google-form-setup.md`）。**サインインなし**（FR-028改訂）。運営がマスター反映＝承認
- 旧A案（Supabase: `supabase/` の SQL・`Services/Supabase*`/`AuthService` 等）は**保管**。規模拡大時の移行先。v1では配線しない
- 依存管理は **SwiftPM**。文字列は **String Catalog（日本語第一）**

## 重要な設計判断
- 犬同伴可否の**初期データは運営が手動整備（東京・数十件）**、外部集約は住所/座標の補助
- 可否は `allowed/conditional/not_allowed/unverified`。**憶測で allowed にしない**。出典・確認日・由来(provenance)を必須保持
- 矛盾解決: **確認日最新 → 由来の信頼順 → 決まらなければ未確認**（`Core/ConflictResolver`）
- 修正提案は **投稿時サインイン必須**、**v1は運営承認のみ**（Supabaseダッシュボード流用）。AI自動スクリーニングは第2段階（Edge Function）
- 外部データの取得手段（API/スクレイピング）は**未確定**。規約・著作権を要確認

## 制約
- 位置情報は保存しない（検索座標のみ送信）。`PrivacyInfo.xcprivacy` 同梱
- 機密（Supabase URL/key 等）はリポジトリに含めない
