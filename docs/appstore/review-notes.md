# 審査メモ（App Review Information > Notes に貼り付ける）

> 英語だけを貼る（審査担当は英語で読む。4000字の上限に近いので日本語は併記しない）。
> 下記以外の項目: サインイン情報は「Sign-in required」を **OFF**（デモアカウント不要）。連絡先（氏名・電話・メール）は申請者本人のものを入力。

## 貼り付け用（English・v2.0）

```
Thank you for reviewing Puppy With Cafe (version 2.0).

[What is new in 2.0]
- One-sentence search: tap the search bar and type e.g. "土曜の14時、渋谷でテラス" (Saturday 14:00, Shibuya, terrace). It is read by an on-device dictionary; on iOS 26 with Apple Intelligence a button can use Apple's on-device model. The text is not sent to any AI service, and the AI only fills search filters; it never writes cafe information.
- Optional dog name and photo (one picked photo via the system picker; stored on device).
- Visit notes on the cafe detail ("入れた" got in / "断られた" refused, memo), stored on device. "Report by mail" only opens a mail draft.
- Notices when a saved cafe closes or its information changes; Home Screen widget; Siri/Shortcuts; Spotlight.
- Ads: Google AdMob banners, labelled "広告", at the bottom of the cafe detail and in the "保存" tab. Non-personalized requests only; no ATT prompt because we do not track and the IDFA is not used; the SDK's location collection is turned off. Privacy policy and App Privacy are updated.

[Purpose and audience]
Puppy With Cafe helps dog owners in Tokyo, Japan find cafes they can visit with their dog. Whether a cafe accepts dogs is scattered and often unclear. The app shows about 800 Tokyo cafes on a map and states, for each one, whether dogs are allowed inside or on the terrace, with the source type and the date it was verified. Unconfirmed items are shown as "未確認" (unconfirmed), never guessed. The UI is in Japanese.

[How to use: no login, no setup]
- Launch the app. Allow location (optional). A one-time sheet asks the dog's size; it can be skipped with "あとで設定する".
- IMPORTANT: only Tokyo cafes are listed. If the device is outside Tokyo, tap the search bar at the top ("店名・駅・エリアで検索") and type "渋谷" (Shibuya) and choose the area "渋谷駅周辺" from the suggestions. Cafes then appear on the map and in the bottom list.
- Tab "さがす" (Search): map, search bar and four chips ("絞り込み" = more filters, "いつ行く？" = open at a chosen day/time, "うちの子OK" = explicitly allows my dog, "営業中" = open now). Tap a pin for a card; swipe the card sideways to compare nearby cafes; tap "詳しく見る" for details. The detail starts with an answer card; tap its evidence line to see the sources.
- Tab "保存" (Saved): cafes marked "行きたい" (want to go) / "行った" (visited).
- Tab "うちの子" (My dog): optional dog size settings, data update date, pin legend, about. Stored on the device only.

[External services]
- Apple MapKit / CoreLocation: map display; place search (MKLocalSearch / CLGeocoder) only when the user submits a search query. The user's location is never sent anywhere.
- GitHub Pages: hosts our own static data file (https://changch223.github.io/puppy-with-cafe/data/cafes.json) and the support and privacy pages. A bundled copy works offline.
- Google AdMob: banner ads (see above).
- Instagram official embed: on some cafe detail screens, one post from the cafe's account is shown in a web view.
- Cafe websites: the device fetches the link preview (title/image) of the cafe's own page directly.
- Not used: login, payment, cloud AI, analytics or crash-reporting services, and no backend server of our own.

[Regional differences]
All listed cafes are in Tokyo. Ads appear only for the Japan App Store in the Japan time zone; elsewhere the ad SDK is not started, so you may not see ads. Everything else is the same in all regions.

[Regulated industry / third-party material]
Not in a regulated industry. Cafe information is factual data (name, address, hours, dog policy) compiled by us from public sources, each shown with its source and a link to it. We do not copy third-party photos or articles: images appear only through Instagram's official embed or as link previews loaded from the cafe's own page. The open address data we used (Japan Digital Agency, Address Base Registry) is credited in the app.

Support: https://changch223.github.io/puppy-with-cafe/docs/support.html
Privacy Policy: https://changch223.github.io/puppy-with-cafe/docs/privacy.html
```

## v2.0 で変えた所（自分用の控え）

- 先頭を 2.0 の新しい点に差し替え、広告（AdMob）と端末内のAIの説明を足した。「広告なし・収集なし」の記述は消した。
- 審査の端末は日本の外のことが多く、そのとき広告は出ない。「広告が見つからない」と聞かれないよう、地域差の節に書いた。
- 目的と対象・使い方・権利関係は、v1.0 の審査（ガイドライン 2.1 の追加情報の依頼）に答えた内容を残している。

## 注意（提出前に確認）

- 審査中に GitHub Pages（cafes.json・support.html・privacy.html）が **公開状態・到達可能** であること。
- v1.0 は報告フォームなしで提出する。報告フォーム URL が未設定（`nil`）の間は店詳細の「情報の誤りを報告」ボタンが自動で非表示になり、審査メモの記載と一致する。フォームを導入する版では審査メモを更新すること（`google-form-setup.md`）。
- 審査メモ内の UI ラベル（検索バー「店名・駅・エリアで検索」・入力中の候補のエリア「渋谷駅周辺」・タブ名「さがす／保存／うちの子」・「詳しく見る」・「確認の根拠」）は、スクリーンショット撮影時にアプリの実際の表示と一致しているか確認する（2026-10-26 時点の表示に合わせてある）。
- 審査担当の端末が東京都外のとき、起動直後は「この場所は現在サービス対象外です」の画面になり、「地域を選んで探す」ボタンからも同じ検索画面に進める。メモに書いた手順（検索バー →「渋谷」と入力 → 候補の「渋谷駅周辺」）と合わせて確認する。
