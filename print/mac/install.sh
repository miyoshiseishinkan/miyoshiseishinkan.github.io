#!/bin/zsh
# ====================================================
# 成進館 印刷係を Mac mini に入れる（2026-12-05）
#   ターミナルで、次の1行を貼りつけて実行する：
#   zsh -c "$(curl -fsSL https://miyoshiseishinkan.github.io/print/mac/install.sh)"
#   もう一度実行すると、入れ直し（設定もやり直し）になる。
# ====================================================
set -e
BASE="https://miyoshiseishinkan.github.io/print/mac"
GAS="https://script.google.com/macros/s/AKfycbwd55wmx0UBvO-fkwcInT4KjJoA4UVAqF5F5J1qIJ3GWFIeXxlT2dvsgIv1Kbcg_rIb/exec"
DIR="$HOME/Library/Application Support/SeishinkanPrint"
PLIST="$HOME/Library/LaunchAgents/jp.seishinkan.print.plist"
LABEL="jp.seishinkan.print"
mkdir -p "$DIR" "$HOME/Library/LaunchAgents" "$HOME/Library/Logs"

print "成進館 印刷係を入れます。"
curl -fsSL "$BASE/seishinkan-print.sh" -o "$DIR/seishinkan-print.sh"
chmod 755 "$DIR/seishinkan-print.sh"

# プリンタを選ぶ
printers=("${(@f)$(lpstat -e 2>/dev/null || true)}")
printers=(${printers:#})
PRINTER=""
if (( ${#printers} == 0 )); then
  # プリンタがまだないときも入れられる（2026-12-15）。印刷アプリの流れは試せる（刷るところで「プリンタがまだつながっていません」になる）
  print "\nこの Mac にはまだプリンタがありません。プリンタなしで入れます。"
  print "プリンタを追加したら、この1行をもう一度実行してください。"
else
  print "\nプリンタを番号で選んでください："
  for i in {1..${#printers}}; do print "  $i）${printers[$i]}"; done
  read "n?番号："
  PRINTER=${printers[$n]}
  [[ -n "$PRINTER" ]] || { print "番号がちがいます"; exit 1; }
fi

# 合言葉（GAS エディタで macKeyMake を実行して、ログに出たもの）
print "\n合言葉を貼りつけて Enter を押してください（画面には出ません）："
read -s "KEY?合言葉："
print
[[ ${#KEY} -ge 32 ]] || { print "合言葉が短すぎます"; exit 1; }

umask 077
cat > "$DIR/config" <<CONF
# 成進館 印刷係の設定（合言葉が入っているので人に見せない）
URL="$GAS"
KEY="$KEY"
PRINTER="$PRINTER"
# 用紙の名前（プリンタによって変わる。うまく刷れないときは、ここを直す）
MEDIA_B5="jis_b5_182x257mm"
MEDIA_B4="jis_b4_257x364mm"
# 両面（長辺とじ・短辺とじ）。模試の裏が逆さまになるときは、SIDES_SHORT を two-sided-long-edge にする
SIDES_LONG="two-sided-long-edge"
SIDES_SHORT="two-sided-short-edge"
# 白黒
COLOR_OPTS="-o print-color-mode=monochrome -o ColorModel=Gray"
EXTRA_OPTS="-o fit-to-page"
# 動く曜日（1＝月 … 7＝日）と時刻（START 時から END 時の前まで）
DAYS="1 2 3 4 5"
START=15
END=23
CONF
umask 022

zsh "$DIR/seishinkan-print.sh" test

cat > "$PLIST" <<PL
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>$LABEL</string>
  <key>ProgramArguments</key><array><string>/bin/zsh</string><string>$DIR/seishinkan-print.sh</string></array>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><true/>
  <key>ThrottleInterval</key><integer>30</integer>
</dict>
</plist>
PL
launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
launchctl bootstrap "gui/$(id -u)" "$PLIST"
print "\n入れ終わりました。月〜金の15時〜23時に、印刷アプリから送られたものを自動で刷ります。"
[[ -z "$PRINTER" ]] && print "（いまはプリンタなし。送られたものは「プリンタがまだつながっていません」で終わります）"
print "記録：~/Library/Logs/SeishinkanPrint.log"
