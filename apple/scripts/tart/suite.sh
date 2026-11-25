#!/bin/sh
# Runs Ekagra in the VM and screenshots every surface in light and dark: the glass panel, the drop-down menu,
# Settings, History, the heads-up card and the three full-screen break states.
# Uses the ekagra:// test hooks over SSH, and VNC for screenshots. Output: build/vm-tools/shots/<time>/.
set -e
. "$(dirname "$0")/env.sh"
OUT="$VT/shots/$(date +%Y%m%d-%H%M%S)"; mkdir -p "$OUT"
S() { vnc capture "$OUT/$1.png" >/dev/null; echo "  shot: $1"; }
F() {
  case "$1" in *[!0-9A-Za-z_/-]*|"") echo "Invalid hook: $1" >&2; exit 1 ;; esac
  vmssh "open 'ekagra://$1'"
  sleep "${2:-1.5}"
}
set_dark() {
  case "$1" in true|false) ;; *) echo "Invalid mode: $1" >&2; exit 1 ;; esac
  vmssh "osascript -e 'tell application \"System Events\" to tell appearance preferences to set dark mode to $1'" >/dev/null 2>&1 || echo "  (could not switch appearance)"
  sleep 3
}
# 1 s per minute: a 25-minute focus lasts 25 s, a 5-minute break 5 s. Breaks wait for Start (auto-start is off).
"$(dirname "$0")/deploy.sh" 1
# keep the guest display awake for the run
vmssh 'nohup caffeinate -d -t 900 >/dev/null 2>&1 &'; vnc move 640 400 pause 1 >/dev/null
for mode in light dark; do
  [ "$mode" = dark ] && set_dark true || set_dark false
  F quit 1; vmssh "open -n --env EKAGRA_TEST_HOOKS=1 --env EKAGRA_SUPPORT_DIR=EkagraTest --env EKAGRA_SECONDS_PER_MINUTE=1 ~/EkagraTest/Ekagra.app"; sleep 3
  F panel; S "$mode-panel-idle"; F panel 0.5
  F start 3; F panel; S "$mode-panel-running"; F panel 0.5
  F menu; S "$mode-menu"; vnc key esc >/dev/null; sleep 0.5
  F settings 2; S "$mode-settings"; F close-windows 0.5
  F history 2; S "$mode-history"; F close-windows 0.5
  F headsup 0.8; S "$mode-headsup"
  sleep 4; S "$mode-headsup-gone"
  # wait for the 25 s focus to end: the full screen should be waiting for Start break
  sleep 20; S "$mode-break-waiting"
  F delay 1; S "$mode-after-delay-1"
  sleep 5; S "$mode-break-waiting-2"
  F start-break 2; S "$mode-break-running"
  sleep 6; S "$mode-break-over"
  F hide-break 1; S "$mode-hidden"
done
set_dark false
echo "alive: $(vmssh 'pgrep -x Ekagra >/dev/null && echo yes || echo no')" | tee "$OUT/result.txt"
echo "cpu%, rss KB: $(vmssh 'ps -o %cpu=,rss= -p $(pgrep -x Ekagra | head -1)')" | tee -a "$OUT/result.txt"
echo "Results in $OUT"
