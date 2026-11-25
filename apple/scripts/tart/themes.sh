#!/bin/sh
# Screenshots every theme in the VM, in light and dark: break screen, panel, drop-down menu,
# Settings, History and the heads-up card. Switches theme and appearance with the ekagra:// test links.
#   themes.sh [theme ...]   default: all six
# Output: build/vm-tools/shots/themes-<time>/<mode>-<theme>-<surface>.png
set -e
. "$(dirname "$0")/env.sh"
THEMES="${*:-aurora appleGlass ink midnight forest porcelain highContrast}"
for t in $THEMES; do
  case "$t" in *[!0-9A-Za-z_-]*|"") echo "Invalid theme: $t" >&2; exit 1 ;; esac
done
OUT="$VT/shots/themes-$(date +%Y%m%d-%H%M%S)"; mkdir -p "$OUT"
S() { vnc capture "$OUT/$1.png" >/dev/null; echo "  shot: $1"; }
F() {
  case "$1" in *[!0-9A-Za-z_/-]*|"") echo "Invalid hook: $1" >&2; exit 1 ;; esac
  vmssh "open 'ekagra://$1'"
  sleep "${2:-1.5}"
}
# 2 s per minute: a 25-minute focus lasts 50 s, so the heads-up never fires during one theme's shots.
"$(dirname "$0")/deploy.sh" 2
vmssh 'nohup caffeinate -d -t 1800 >/dev/null 2>&1 &'; vnc move 640 400 pause 1 >/dev/null
F start 1
for mode in light dark; do
  F "appearance/$mode" 1
  for t in $THEMES; do
    echo "$mode / $t"
    F "theme/$t" 1.5
    F skip 1.5; F start-break 2.5; S "$mode-$t-break"
    F skip 1.5            # skipping the break starts focus
    sleep 9
    F panel 1.5; S "$mode-$t-panel"; F panel 0.6
    F menu 1.5; S "$mode-$t-menu"; vnc key esc >/dev/null; sleep 0.6
    F settings 2.5; S "$mode-$t-settings"; F close-windows 0.6
    F history 2.5; S "$mode-$t-history"; F close-windows 0.6
    F headsup 1; S "$mode-$t-headsup"; sleep 3.5
  done
done
F appearance/system 0.5; F theme/aurora 0.5
echo "alive: $(vmssh 'pgrep -x Ekagra >/dev/null && echo yes || echo no')" | tee "$OUT/result.txt"
echo "cpu%, rss KB: $(vmssh 'ps -o %cpu=,rss= -p $(pgrep -x Ekagra | head -1)')" | tee -a "$OUT/result.txt"
echo "Results in $OUT"
