#!/bin/bash
# App Store に出す前の確認。Archive の .app を渡す。
# 使い方: tools/check_release.sh <…/Products/Applications/DokoWanCafe.app>
set -u
app="${1:?.app のパスを渡してください}"; ng=0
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
echo "版 $(value CFBundleShortVersionString)（$(value CFBundleVersion)）"
exit $ng
