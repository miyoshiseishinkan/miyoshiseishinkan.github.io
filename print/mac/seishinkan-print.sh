#!/bin/zsh
# ====================================================
# 成進館 印刷係（塾の Mac mini で動かす。2026-12-05）
#   印刷アプリ（GAS）に3秒ごとに「刷るものある？」と聞き、あれば PDF を受け取ってプリンタで刷る。
#   設定：~/Library/Application Support/SeishinkanPrint/config（install.sh が作る。合言葉が入るので人に見せない）
#   記録：~/Library/Logs/SeishinkanPrint.log
#   「zsh seishinkan-print.sh test」で、つながるかだけ確かめる。
# ====================================================
DIR="$HOME/Library/Application Support/SeishinkanPrint"
CONF="$DIR/config"
LOG="$HOME/Library/Logs/SeishinkanPrint.log"
WORK="$HOME/Library/Caches/SeishinkanPrint"
mkdir -p "$WORK" "${LOG:h}"

# ふだんの設定（config で上書きする）
URL=""
KEY=""
PRINTER=""
MEDIA_B5="jis_b5_182x257mm"
MEDIA_B4="jis_b4_257x364mm"
SIDES_LONG="two-sided-long-edge"
SIDES_SHORT="two-sided-short-edge"
COLOR_OPTS="-o print-color-mode=monochrome -o ColorModel=Gray"
EXTRA_OPTS="-o fit-to-page"
# 動く曜日（1＝月 … 7＝日）と時刻（START 時から END 時の前まで）
DAYS="1 2 3 4 5"
START=15
END=23
INTERVAL=3
[[ -f "$CONF" ]] && source "$CONF"

log() { print -r -- "$(date '+%Y/%m/%d %H:%M:%S') $*" >> "$LOG"; }
api() {
  local -a args
  args=(--data-urlencode "mac=$KEY")
  local kv
  for kv in "$@"; do args+=(--data-urlencode "$kv"); done
  curl -sfL --max-time 90 -G "$URL" "${args[@]}"
}
in_hours() {
  local dow=$(date +%u) h=$((10#$(date +%H)))
  [[ " $DAYS " == *" $dow "* ]] && (( h >= START && h < END ))
}

# PDF を受け取る（かけらに分けて来る）
fetch() {
  local job=$1 fid=$2 out=$3 n=0 total=1 r head
  : > "$out"
  while (( n < total )); do
    r=$(api op=get "job=$job" "fid=$fid" "n=$n") || return 1
    head=${r%%$'\n'*}
    [[ "$head" == <-> ]] || { log "受け取れません：${r[1,120]}"; return 1; }
    total=$head
    print -rn -- "${r#*$'\n'}" | base64 -D >> "$out" || return 1
    n=$((n + 1))
  done
  [[ -s "$out" ]]
}

# 1つの PDF を刷って、プリンタから出終わるまで待つ（4分まで）
print_one() {
  local file=$1 media=$2 sides=$3 name=$4 m s rid i
  [[ -n "$PRINTER" ]] || { ERR="プリンタがまだつながっていません"; return 1; }
  [[ "$media" == B4 ]] && m=$MEDIA_B4 || m=$MEDIA_B5
  [[ "$sides" == short ]] && s=$SIDES_SHORT || s=$SIDES_LONG
  rid=$(lp -d "$PRINTER" -t "$name" -o media="$m" -o sides="$s" ${=COLOR_OPTS} ${=EXTRA_OPTS} "$file" 2>&1) || { ERR="プリンタに送れません：$rid"; return 1; }
  rid=$(print -r -- "$rid" | sed -n 's/^request id is \([^ ]*\).*/\1/p')
  log "送りました：$name（$m・$s）$rid"
  [[ -z "$rid" ]] && return 0
  for i in {1..120}; do
    lpstat -o "$PRINTER" 2>/dev/null | grep -q "^$rid " || return 0
    sleep 2
  done
  ERR="プリンタで止まっています（紙づまり・用紙切れなど）"
  return 1
}

do_job() {
  local res=$1 job="" line ok=1 i=0
  local -a f
  ERR=""
  for line in "${(@f)res}"; do
    f=("${(@ps:\t:)line}")
    if [[ "${f[1]}" == job ]]; then job=${f[2]}; log "印刷待ち $job"; continue; fi
    [[ "${f[1]}" == file && -n "$job" ]] || continue
    i=$((i + 1))
    local out="$WORK/$job-$i.pdf"
    if ! fetch "$job" "${f[2]}" "$out"; then ok=0; ERR=${ERR:-"PDF を受け取れませんでした"}; break; fi
    if ! print_one "$out" "${f[3]}" "${f[4]}" "${f[5]}"; then ok=0; break; fi
    rm -f "$out"
  done
  [[ -z "$job" ]] && return
  (( ok )) && log "終わりました $job" || log "うまくいきませんでした $job：$ERR"
  api op=done "job=$job" "ok=$ok" "msg=$ERR" > /dev/null
  rm -f -- "$WORK/$job"-*.pdf(N)
}

if [[ "$1" == test ]]; then
  [[ -n "$URL" && -n "$KEY" ]] || { print "設定がありません（install.sh をやり直してください）"; exit 1; }
  r=$(api op=ping) && [[ "$r" == ok ]] && print "印刷アプリにつながりました。" || { print "つながりません：$r"; exit 1; }
  if [[ -z "$PRINTER" ]]; then print "プリンタはまだありません（あとで install.sh をやり直す）。"; exit 0; fi
  lpstat -p "$PRINTER" > /dev/null 2>&1 && print "プリンタ「$PRINTER」が見つかりました。" || { print "プリンタ「$PRINTER」が見つかりません"; exit 1; }
  exit 0
fi

log "はじめます（プリンタ：${PRINTER:-なし}）"
while true; do
  if ! in_hours; then sleep 60; continue; fi
  res=$(api op=next)
  if [[ $? -ne 0 ]]; then sleep 10; continue; fi
  case "${res%%$'\n'*}" in
    none) sleep $INTERVAL ;;
    job*) do_job "$res" ;;
    *) log "返事がおかしい：${res[1,120]}"; sleep 30 ;;
  esac
done
