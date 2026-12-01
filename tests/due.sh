#!/usr/bin/env bash
# Sandbox tests for `nudnik due`: fake curl, temp repo, real files untouched.
set -u
REAL=$(cd "$(dirname "$0")/.." && pwd); S=$(mktemp -d); F=$(mktemp -d); LOG=$F/sent.log
mkdir -p $S/bin && cp $REAL/bin/nudnik $S/bin/
cat > $F/curl <<'C'
#!/usr/bin/env bash
case "${FAKE:-ok}" in fail) exit 22;; slow) sleep 3;; esac
for a in "$@"; do [[ $a == text@* ]] && { cat "${a#text@}"; echo; } >> "$FAKE_LOG"; done; exit 0
C
chmod +x $F/curl; export PATH=$F:$PATH FAKE_LOG=$LOG
R=$S/reminders; past=$(date -d '-1 min' '+%F %H:%M'); pass=0
reset() { rm -rf $R; mkdir -p $R; : > $LOG; }
check() { if eval "$2"; then echo "PASS $1"; pass=$((pass+1)); else echo "FAIL $1"; echo "  scheduled: $(cat $R/scheduled.tsv 2>/dev/null | tr '\t\n' '→|')"; echo "  sent: $(tr '\n' '|' < $LOG)"; fi; }
due() { $S/bin/nudnik due; }

reset; printf '%s\tpast one\n2099-01-01 09:00\tfuture one\n' "$past" > $R/scheduled.tsv; due
check "1 due vs future" 'grep -q "past one" $LOG && grep -q "past one" $R/done.tsv && grep -q "future one" $R/scheduled.tsv && ! grep -q "past one" $R/scheduled.tsv'

reset; printf '%s\tretry me\n' "$past" > $R/scheduled.tsv; FAKE=fail due
check "2 send failure = retry" 'grep -q "retry me" $R/scheduled.tsv && [ ! -s $R/done.tsv ]'

reset; printf '%s\tslow one\n' "$past" > $R/scheduled.tsv; FAKE=slow due & sleep 1
printf '2099-01-01 10:00\tadded by chat\n' >> $R/scheduled.tsv; wait
check "3 race: chat line survives" 'grep -q "added by chat" $R/scheduled.tsv && grep -q "slow one" $R/done.tsv'

reset; printf '%s\tfrom crash\n' "$past" > $R/.due-work; due
check "4 crash recovery" 'grep -q "from crash" $LOG && [ ! -e $R/.due-work ]'

reset; printf '\ncall mom\n%s\ttrailing   \n\n' "$past" > $R/scheduled.tsv; due
check "5 messy input" 'grep -qx "call mom" $R/scheduled.tsv && [ $(grep -c . $R/scheduled.tsv) -eq 1 ] && grep -qx "⏰ trailing" $LOG'

echo "== $pass/5 passed"; rm -rf $S $F
