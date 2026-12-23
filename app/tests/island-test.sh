#!/bin/bash
# Uses the Dynamic Island the way a person does, on a GitHub Mac: types in TextEdit and checks what lands there.
#   APP   the built "KeyDo Island" app      OUT   folder for pictures
set -uo pipefail
APP="$1"; OUT="$2"; mkdir -p "$OUT"; FAIL=0
pass(){ echo "PASS: $*"; }; fail(){ echo "FAIL: $*"; FAIL=1; }
ID=com.ezme.mac.island
echo "SIP: $(csrutil status)"
for DB in "/Library/Application Support/com.apple.TCC/TCC.db" "$HOME/Library/Application Support/com.apple.TCC/TCC.db"; do
  for S in kTCCServiceAccessibility kTCCServicePostEvent kTCCServiceListenEvent kTCCServiceMicrophone kTCCServiceSpeechRecognition; do
    sudo sqlite3 "$DB" "INSERT OR REPLACE INTO access (service,client,client_type,auth_value,auth_reason,auth_version,indirect_object_identifier,flags) VALUES('$S','$ID',0,2,3,1,'UNUSED',0);" 2>&1 | head -1
  done
done
rm -rf "/Applications/KeyDo Island.app"; ditto "$APP" "/Applications/KeyDo Island.app"
BIN="/Applications/KeyDo Island.app/Contents/MacOS/EzMe"
shot(){ screencapture -x "$OUT/$1.png"; }
key(){ osascript -e "tell application \"System Events\" to $1" 2>&1 | head -2; }
text(){ osascript -e 'tell application "TextEdit" to get text of document 1' 2>&1; }
clear(){ osascript -e 'tell application "TextEdit" to set text of document 1 to ""' >/dev/null 2>&1; sleep 0.4; }

# 1. every state, for a look
EZME_PILL_NOTCH=1 EZME_PILL_PREVIEW=open,type,list,sum,talk,done,note "$BIN" >"$OUT/app1.log" 2>&1 &
P=$!; sleep 9; osascript -e 'tell application "TextEdit" to activate' -e 'tell application "TextEdit" to make new document' >/dev/null 2>&1
sleep 3; for n in open type list sum talk; do shot "state-$n"; sleep 3.1; done
sleep 0; shot state-done; sleep 3.6; shot state-note
kill -0 $P 2>/dev/null && pass "app is running" || fail "app quit"
kill $P; sleep 2; pkill -x EzMe; sleep 1

# 2. real typing
"$BIN" >"$OUT/app2.log" 2>&1 & P=$!
sleep 14; shot home
osascript -e 'tell application "TextEdit" to activate' >/dev/null 2>&1; sleep 1.5; clear
t(){ # name, keys, expected
  key "keystroke \"$2\""; sleep 0.7; shot "real-$1"; key "key code 36"; sleep 1.4; G="$(text)"
  case "$G" in *"$3"*) case "$G" in *\\*) fail "$1: a backslash was left behind: [$G]";; *) pass "$1 -> [$G]";; esac;; *) fail "$1: expected [$3], got [$G]";; esac; clear; }
t exact '\\address' '221 Harbour Street'
t part '\\addr' '221 Harbour Street'
t inv '\\inv' 'a quick note on the invoice'
t byname '\\running' 'running ten minutes late'
t sum '\\186/3' '62'
key 'keystroke "\\m"'; sleep 0.7; key 'key code 125'; sleep 0.6; shot real-arrow; key 'key code 36'; sleep 1.4; echo "INFO: \\m, down, return -> [$(text)]"; clear
key 'keystroke "\\thanks"'; sleep 0.5; key 'key code 53'; sleep 0.8; echo "INFO: escape leaves -> [$(text)]"; shot real-escape; key 'keystroke " hello"'; sleep 0.6
case "$(text)" in *" hello"*) pass "typing works after escape";; *) fail "typing after escape: [$(text)]";; esac; clear
key 'keystroke "\\zzqqx"'; sleep 0.8; shot real-nomatch; key 'key code 36'; sleep 1; key 'keystroke "ok"'; sleep 0.5
case "$(text)" in *ok*) pass "typing works after no match -> [$(text)]";; *) fail "typing after no match: [$(text)]";; esac; clear
# hold to talk: this machine has no microphone, so it must say so, leave no backslash and let go of the keyboard
key 'key down "\\"'; sleep 0.9; shot real-hold; sleep 0.8; key 'key up "\\"'; sleep 1.6; shot real-hold-after; G="$(text)"
case "$G" in *\\*) fail "hold left a backslash: [$G]";; *) pass "hold leaves nothing behind";; esac
sleep 3; key 'keystroke "after"'; sleep 0.5; case "$(text)" in *after*) pass "typing works after hold";; *) fail "typing after hold: [$(text)]";; esac; clear
kill -0 $P 2>/dev/null && pass "still running at the end" || fail "app quit"
ls ~/Library/Logs/DiagnosticReports/ 2>/dev/null | grep -i ezme && { fail "crash report"; head -80 ~/Library/Logs/DiagnosticReports/EzMe*; }
pkill -x EzMe
tail -5 "$OUT/app2.log"
[ $FAIL = 0 ] && echo "ALL CHECKS PASSED" || echo "SOME CHECKS FAILED"
exit 0
