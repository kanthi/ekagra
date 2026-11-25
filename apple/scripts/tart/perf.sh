#!/bin/sh
# Measures Ekagra's CPU, idle wake-ups and memory in the VM, one state at a time.
#   perf.sh [theme] [seconds-per-sample]   defaults: aurora, 10
# Run deploy.sh 60 just before, so the app starts idle and intervals run at real speed.
# Output: one line per state, also saved to build/vm-tools/perf-<theme>-<time>.txt
set -e
. "$(dirname "$0")/env.sh"
THEME="${1:-aurora}"; S="${2:-10}"
case "$THEME" in *[!0-9A-Za-z_-]*|"") echo "Invalid theme: $THEME" >&2; exit 1 ;; esac
case "$S" in *[!0-9]*|"") echo "Invalid sample seconds: $S" >&2; exit 1 ;; esac
require_vm
OUT="$VT/perf-$THEME-$(date +%Y%m%d-%H%M%S).txt"
F() {
  case "$1" in *[!0-9A-Za-z_/-]*|"") echo "Invalid hook: $1" >&2; exit 1 ;; esac
  vmssh "open 'ekagra://$1'"
  sleep "${2:-1.5}"
}
# top's second sample covers only the last S seconds; the first is since launch, so skip it.
measure() {
  sleep 2
  line="$(vmssh "top -l 2 -s '$S' -pid \$(pgrep -x Ekagra | head -1) -stats cpu,idlew,mem,power | tail -1")"
  printf '%-26s %s\n' "$1" "$line" | tee -a "$OUT"
}
vmssh 'nohup caffeinate -d -i -t 1800 >/dev/null 2>&1 &'
F close-windows; F "theme/$THEME"; F appearance/light
echo "state                      cpu%  idle-wakeups  mem  power" | tee "$OUT"
measure "idle"
F start 1;                      measure "focus, all closed"
F panel 2;                      measure "focus, panel open"
F panel 1; F settings 2;        measure "focus, Settings open"
F close-windows 1; F history 2; measure "focus, History open"
F close-windows 1; F skip 2;    measure "break waiting (full screen)"
F start-break 2;                measure "break running (full screen)"
F hide-break 1;                 measure "break running, hidden"
F close-windows 0.5
echo "Saved $OUT"
