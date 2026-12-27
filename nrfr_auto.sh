#!/system/bin/sh
# Nrfr UI auto helper (parameterized)
# usage:
#   sh nrfr_auto.sh apply "<country>" "<carrier>" "<iso>" "<kw1|kw2|...>"
#   sh nrfr_auto.sh restore
# country: friendly or Nrfr text, matched against list items like "<country> (<ISO_UPPER>)" (simp/trad tried)
# carrier: exact text as shown in Nrfr carrier list; not found => FAIL, no other entry is tapped
D=/sdcard/nrfr_ui.xml
A=com.github.nrfr
ACT=${1:-apply}

dump() { uiautomator dump $D >/dev/null 2>&1; }

bounds_of() {
  sed -n "s/.*text=\"$1\"[^>]*bounds=\"\[\([0-9]*\),\([0-9]*\)\]\[\([0-9]*\),\([0-9]*\)\]\".*/\1 \2 \3 \4/p" $D | head -1
}

tap_bounds() {
  set -- $1
  [ $# -eq 4 ] || return 1
  # ignore zero-size bounds (offscreen pre-rendered nodes report [0,0][0,0])
  [ "$3" -gt "$1" ] 2>/dev/null || return 1
  [ "$4" -gt "$2" ] 2>/dev/null || return 1
  input tap $(( ($1 + $3) / 2 )) $(( ($2 + $4) / 2 ))
}

tap_any() {
  for t in "$@"; do
    [ -n "$t" ] || continue
    b=$(bounds_of "$t")
    [ -n "$b" ] || continue
    tap_bounds "$b" && return 0
  done
  return 1
}

tap_text() {
  n=${1:-5}; shift
  i=0
  while [ $i -lt $n ]; do
    dump
    tap_any "$@" && return 0
    sleep 1; i=$((i+1))
  done
  return 1
}

scroll_tap() {
  i=0
  while [ $i -lt 20 ]; do
    dump
    tap_any "$@" && return 0
    input swipe 600 2200 600 1200 350
    sleep 0.8; i=$((i+1))
  done
  return 1
}

clear_dialog() {
  dump
  for t in "始终允许" "Always allow" "Allow" "确定" "確定"; do
    b=$(bounds_of "$t")
    [ -n "$b" ] && { tap_bounds "$b"; sleep 1; return 0; }
  done
  return 0
}

cur_alpha() { getprop gsm.sim.operator.alpha; }
cur_iso() { getprop gsm.sim.operator.iso-country; }
cur_num() { getprop gsm.sim.operator.numeric; }

trad() {
  printf '%s' "$1" | sed 's/国/國/g; s/湾/灣/g; s/电/電/g; s/讯/訊/g; s/远/遠/g; s/传/傳/g; s/门/門/g; s/华/華/g; s/动/動/g; s/联/聯/g; s/际/際/g; s/马/馬/g; s/来/來/g; s/韩/韓/g; s/亚/亞/g; s/兰/蘭/g; s/尔/爾/g; s/爱/愛/g; s/东/東/g; s/车/車/g; s/龙/龍/g; s/广/廣/g; s/兴/興/g; s/业/業/g; s/务/務/g; s/网/網/g; s/络/絡/g; s/数/數/g; s/码/碼/g'
}

mcc_iso() {
  m=$(cur_num | cut -c1-3)
  case "$m" in
    460) echo cn ;; 454) echo hk ;; 466) echo tw ;; 440) echo jp ;;
    310|311|312|313|314|315|316) echo us ;;
    234|235) echo gb ;; 525) echo sg ;; 502) echo my ;; 520|521) echo th ;;
    452) echo vn ;; 510) echo id ;; 515) echo ph ;; 404|405) echo in ;;
    505) echo au ;; 302) echo ca ;; 262) echo de ;; 208) echo fr ;;
    222) echo it ;; 214) echo es ;; 250) echo ru ;; 724) echo br ;;
    655) echo za ;; *) echo "?" ;;
  esac
}

open_app() {
  am force-stop $A
  sleep 1
  am start -n $A/.MainActivity >/dev/null 2>&1
  sleep 2
}

select_sim() {
  if ! tap_text 4 "選擇 SIM 卡"; then
    tap_text 2 "SIM 1 ([^\"]*)" || return 1
  fi
  sleep 1
  tap_text 3 "SIM 1 ([^\"]*)" || return 1
  return 0
}

if [ "$ACT" = "restore" ]; then
  mcc=$(mcc_iso)
  iso0=$(cur_iso)
  if [ "$mcc" != "?" ] && [ "$iso0" = "$mcc" ]; then
    echo "ALREADY: clean country=$iso0 sim=$(cur_alpha)"
    exit 0
  fi
  open_app
  select_sim || { echo "FAIL: sim select"; exit 1; }
  sleep 1
  tap_text 5 "還原設定" || { echo "FAIL: restore button"; exit 1; }
  sleep 2
  clear_dialog
  i=0
  while [ $i -lt 8 ]; do
    iso=$(cur_iso); a=$(cur_alpha)
    if [ "$mcc" != "?" ] && [ "$iso" = "$mcc" ]; then
      echo "OK: restored country=$iso sim=$a"; exit 0
    fi
    sleep 1; i=$((i+1))
  done
  echo "FAIL: restore not effective country=$(cur_iso) sim=$(cur_alpha) mcc=$mcc"
  exit 1
fi

COUNTRY="$2"
NAME="$3"
ISO="$4"
KWS="$5"
if [ -z "$COUNTRY" ] || [ -z "$NAME" ] || [ -z "$ISO" ] || [ -z "$KWS" ]; then
  echo "FAIL: missing args: apply <country> <carrier> <iso> <keywords>"
  exit 1
fi

# reject group headers / special labels so we never tap a non-carrier row
case "$NAME" in
  "選擇電信業者"|"自訂"|"中國"|"中國香港"|"中國澳門"|"中國台灣"|"日本"|"南韓"|"美國"|"英國"|"新加坡"|"馬來西亞"|"泰國"|"越南"|"印尼"|"菲律賓"|"印度"|"澳洲"|"加拿大"|"德國"|"法國"|"義大利"|"西班牙"|"俄羅斯"|"巴西")
    echo "FAIL: not a carrier entry in Nrfr list"
    exit 1 ;;
esac

kws_match() {
  _a=$(cur_alpha)
  oldIFS="$IFS"; IFS='|'
  for kw in $KWS; do
    [ -n "$kw" ] || continue
    case "$_a" in
      *"$kw"*) IFS="$oldIFS"; return 0 ;;
    esac
  done
  IFS="$oldIFS"
  return 1
}

is_target() {
  [ "$(cur_iso)" = "$ISO" ] || return 1
  kws_match
}

if is_target; then
  echo "ALREADY: sim=$(cur_alpha) country=$(cur_iso)"
  exit 0
fi

UP=$(printf '%s' "$ISO" | tr 'a-z' 'A-Z')
CT=$(trad "$COUNTRY")
C1="$COUNTRY ($UP)"
C2="$CT ($UP)"

open_app
select_sim || { echo "FAIL: sim select"; exit 1; }

# country: candidates are "<country> (ISO_UPPER)" and its simplified/traditional variant
sleep 1
if ! tap_text 4 "選擇國家碼"; then
  tap_text 2 "$C1" "$C2" "$COUNTRY" "$CT" || { echo "FAIL: country dropdown"; exit 1; }
fi
sleep 1
scroll_tap "$C1" "$C2" "$COUNTRY" "$CT" || { echo "FAIL: country not found in Nrfr list"; exit 1; }

# carrier: exact text only; not found => clear failure, never tap other entries
sleep 1
if ! tap_text 4 "選擇電信業者"; then
  tap_text 2 "$NAME" || { echo "FAIL: carrier dropdown"; exit 1; }
fi
sleep 1
scroll_tap "$NAME" || { echo "FAIL: carrier not found in Nrfr list"; exit 1; }

# save & apply
sleep 1
tap_text 5 "儲存並套用" || { echo "FAIL: save button"; exit 1; }
sleep 2
clear_dialog
sleep 1

i=0
while [ $i -lt 6 ]; do
  is_target && { echo "OK: sim=$(cur_alpha) country=$(cur_iso)"; exit 0; }
  sleep 1; i=$((i+1))
done
echo "FAIL: sim=$(cur_alpha) country=$(cur_iso) expected_iso=$ISO"
exit 1
