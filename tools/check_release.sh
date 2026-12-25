#!/bin/bash
# App Store に出す前の確認。Archive の .app を渡す。
# 使い方: tools/check_release.sh <書き出した .ipa>（.app でも可。ただし Archive の中の .app は開発用署名なので、署名の項目は NG になる）
set -u
app="${1:?.app か .ipa のパスを渡してください}"; ng=0
root="$(cd "$(dirname "$0")/.." && pwd)"
if [[ "$app" == *.ipa ]]; then
  work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
  unzip -q "$app" -d "$work" && app="$work/Payload/DokoWanCafe.app"
fi
value() { /usr/libexec/PlistBuddy -c "Print :$1" "$app/Info.plist" 2>/dev/null; }
check() { if [ "$2" = 0 ]; then echo "OK  $1"; else echo "NG  $1"; ng=1; fi; }
id=$(value GADApplicationIdentifier); unit=$(value AdMobBannerUnitID)
[[ "$id" =~ ^ca-app-pub-[0-9]{16}~[0-9]{10}$ ]]; check "AdMob アプリIDの形（${id:-空}）" $?
[[ "$unit" =~ ^ca-app-pub-[0-9]{16}/[0-9]{10}$ ]]; check "バナー広告ユニットIDの形（${unit:-空}）" $?
[[ "$id$unit" != *3940256099942544* ]]; check "Google のテスト用IDではない" $?
[ "${id%%~*}" = "${unit%%/*}" ]; check "アプリIDと広告ユニットIDの発行元が同じ" $?
[ "$(value ITSAppUsesNonExemptEncryption)" = false ]; check "輸出コンプライアンスの設定" $?
[ -f "$app/PrivacyInfo.xcprivacy" ]; check "プライバシーの申告ファイル" $?
[ -z "$(value NSUserTrackingUsageDescription)" ]; check "追跡の許可（ATT）を求めない" $?
widget="$app/PlugIns/DokoWanCafeWidget.appex/Info.plist"
[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$widget" 2>/dev/null)" = "$(value CFBundleShortVersionString)" ]; check "ウィジェットと版が同じ" $?
[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$widget" 2>/dev/null)" = "$(value CFBundleVersion)" ]; check "ウィジェットとビルド番号が同じ" $?
for bundle in "$app" "$app/PlugIns/DokoWanCafeWidget.appex"; do
  rights=$(codesign -d --entitlements - --xml "$bundle" 2>/dev/null)
  [[ "$rights" == *group.com.dokowancafe.app* ]]; check "App Group の権限（$(basename "$bundle")）" $?
  [ -n "$rights" ] && ! grep -q '<key>get-task-allow</key><true/>' <<<"$(tr -d '[:space:]' <<<"$rights")"; check "配布用の署名（$(basename "$bundle")）" $?
done
cmp -s "$app/cafes.json" "$root/data/cafes.json"; check "同梱の店データが最新" $?
grep -q '"is_sample_data": *false' "$root/data/cafes.json"; check "サンプルデータではない" $?
python3 "$root/tools/export_cafes.py" --check >/dev/null 2>&1; check "店データの検証" $?
python3 "$root/tools/build_area_pages.py" --check >/dev/null 2>&1; check "エリア別ページが最新" $?
echo "版 $(value CFBundleShortVersionString)（$(value CFBundleVersion)）"
exit $ng
