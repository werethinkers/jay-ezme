#!/bin/bash
# Uses the Dynamic Island the way a person does, on a GitHub Mac: types in TextEdit and checks what lands there.
#   APP   the built "KeyDo Island" app      OUT   folder for pictures
set -uo pipefail
APP="$1"; OUT="$2"; mkdir -p "$OUT"; FAIL=0
pass(){ echo "PASS: $*"; }; fail(){ echo "FAIL: $*"; FAIL=1; }
ID=com.ezme.mac.island
for DB in "/Library/Application Support/com.apple.TCC/TCC.db" "$HOME/Library/Application Support/com.apple.TCC/TCC.db"; do
  for S in kTCCServiceAccessibility kTCCServicePostEvent kTCCServiceListenEvent kTCCServiceMicrophone kTCCServiceSpeechRecognition; do
    sudo sqlite3 "$DB" "INSERT OR REPLACE INTO access (service,client,client_type,auth_value,auth_reason,auth_version,indirect_object_identifier,flags) VALUES('$S','$ID',0,2,3,1,'UNUSED',0);" 2>&1 | head -1
  done
done
A="/Applications/KeyDo Island.app"; rm -rf "$A"; ditto "$APP" "$A"
shot(){ screencapture -x "$OUT/$1.png"; }
se(){ perl -e 'alarm 12; exec @ARGV' osascript -e "tell application \"System Events\" to $1" 2>&1 | head -2; }
key(){ se "$1"; }
front(){ se 'set frontmost of process "TextEdit" to true' >/dev/null; sleep 0.5; }
text(){ se 'tell process "TextEdit" to get value of text area 1 of scroll area 1 of window 1'; }
wipe(){ key 'keystroke "a" using command down'; sleep 0.15; key 'key code 51'; sleep 0.35; }
running(){ pgrep -x EzMe >/dev/null; }
now(){ perl -MTime::HiRes=time -e 'printf "%.2f", time'; }
until_(){ perl -MTime::HiRes=time,sleep -e '$w=$ARGV[0]+$ARGV[1]-time; sleep $w if $w>0' "$1" "$2"; }

# 1. every state, for a look (with a pretend notch)
STATES="open type list sum talk done note"
open -n "$A" --env EZME_PILL_NOTCH=1 --env EZME_PILL_PREVIEW="${STATES// /,}"; for i in $(seq 80); do running && break; sleep 0.1; done; T0=$(now); i=0
for n in $STATES; do until_ "$T0" $((12 + i*4)); shot "state-$n"; i=$((i+1)); done
running && pass "app is running" || fail "app quit"
pkill -x EzMe; sleep 2

# 2. real typing
echo -n "" > /tmp/note.txt; open -n "$A"; sleep 12; shot home; open -a TextEdit /tmp/note.txt; sleep 3; front
echo "INFO: text area reads [$(text)]"
t(){ # name, keys, expected
  key "keystroke \"$2\""; sleep 0.8; shot "real-$1"; key "key code 36"; sleep 0.25; shot "real-$1-tick"; sleep 1; G="$(text)"
  case "$G" in *"$3"*) case "$G" in *\\*) fail "$1: a backslash was left behind: [$G]";; *) pass "$1 -> [$G]";; esac;; *) fail "$1: expected [$3], got [$G]"; key 'key code 53'; sleep 0.4;; esac; wipe; }
t exact '\\address' '221 Harbour Street'
t part '\\addr' '221 Harbour Street'
t inv '\\inv' 'a quick note on the invoice'
t byname '\\running' 'running ten minutes late'
t sum '\\186/3' '62'
key 'keystroke "\\m"'; sleep 0.8; key 'key code 125'; sleep 0.6; shot real-arrow; key 'key code 36'; sleep 1.3; G="$(text)"; echo "INFO: \\m, down, return -> [$G]"; case "$G" in *\\*|"") fail "arrow: [$G]";; *) pass "arrow keys choose another match";; esac; wipe
key 'keystroke "\\thanks"'; sleep 0.6; key 'key code 53'; sleep 0.8; echo "INFO: escape leaves -> [$(text)]"; shot real-escape; key 'keystroke " hello"'; sleep 0.6
case "$(text)" in *" hello"*) pass "typing works after escape";; *) fail "typing after escape: [$(text)]";; esac; wipe
key 'keystroke "\\zzqqx"'; sleep 0.9; shot real-nomatch; key 'key code 36'; sleep 1; key 'keystroke "ok"'; sleep 0.5
case "$(text)" in *ok*) pass "typing works after no match -> [$(text)]";; *) fail "typing after no match: [$(text)]";; esac; wipe
# hold to talk: this machine has no voice to hear, so it must say so, leave no backslash and let go of the keyboard
key 'key down "\\"'; sleep 1.1; shot real-hold; sleep 0.9; key 'key up "\\"'; sleep 1.8; shot real-hold-after; G="$(text)"
case "$G" in *\\*) fail "hold left a backslash: [$G]";; *) pass "hold leaves nothing behind";; esac
sleep 3; key 'keystroke "after"'; sleep 0.5; case "$(text)" in *after*) pass "typing works after hold";; *) fail "typing after hold: [$(text)]";; esac; wipe
# the simple window: type in its own try-it card, save a shortcut by finishing the sentence, then use it in TextEdit
se 'set frontmost of process "EzMe" to true' >/dev/null; sleep 1; shot home-front
W="$(se 'tell process "EzMe" to get {position, size} of window 1')"; echo "INFO: window $W"
grab(){ se "tell process \"EzMe\" to get value of (first text area of entire contents of window 1)"; }
se 'tell process "EzMe" to set focused of (first UI element of (entire contents of window 1) whose role is "AXTextArea") to true'; sleep 0.5
key 'keystroke "\\thanks"'; sleep 0.8; shot home-try; key 'key code 36'; sleep 1.5; shot home-tried
T="$(se 'tell process "EzMe" to get value of (first UI element of (entire contents of window 1) whose role is "AXTextArea")')"
case "$T" in *"made my day"*) pass "the try-it card works inside KeyDo -> [$T]";; *) fail "try-it card: [$T]";; esac
key 'key code 48'; sleep 0.4; key 'keystroke "gate"'; sleep 0.2; key 'key code 36'; sleep 0.3; key 'keystroke "The gate code is 4821"'; sleep 0.5; shot home-sentence; key 'key code 36'; sleep 1.2; shot home-saved
front; wipe; t saved '\\gate' 'The gate code is 4821'
pkill -x EzMe; sleep 2
for P in keydo.shortcuts keydo.everything Dashboard Settings; do open -n "$A" --env KEYDO_SECTION=$P; sleep 9; se 'set frontmost of process "EzMe" to true' >/dev/null; sleep 1.2; shot "home-page-$P"; pkill -x EzMe; sleep 2; done
defaults write $ID keydoDarkLook -bool true; open -n "$A"; sleep 9; se 'set frontmost of process "EzMe" to true' >/dev/null; sleep 1.2; shot home-dark
running && pass "still running at the end" || fail "app quit"
if ls ~/Library/Logs/DiagnosticReports/ 2>/dev/null | grep -qi ezme; then fail "crash report"; head -80 ~/Library/Logs/DiagnosticReports/EzMe*; fi
S="$HOME/Library/Application Support"
[ -d "$S/KeyDo Island" ] && pass "the test app keeps its own folder" || fail "no folder of its own"
for d in MiniJ KeyDo EzMe; do [ -e "$S/$d" ] && fail "the test app wrote into the real KeyDo's folder: $d"; done
[ -e /Applications/EzMe.app ] && fail "the test app put itself where the real KeyDo lives" || pass "the real KeyDo's place is untouched"
pkill -x EzMe
[ $FAIL = 0 ] && echo "ALL CHECKS PASSED" || echo "SOME CHECKS FAILED"
exit 0
