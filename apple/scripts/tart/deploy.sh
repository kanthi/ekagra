#!/bin/sh
# Builds Ekagra on the host, copies it into the VM and launches it there.
#   deploy.sh [seconds-per-minute]   default 1: a 25-minute focus lasts 25 seconds (use 60 for real time)
set -e
. "$(dirname "$0")/env.sh"
SPM="${1:-1}"
case "$SPM" in *[!0-9.]*|"") echo "Invalid seconds-per-minute: $SPM" >&2; exit 1 ;; esac
require_vm
ENABLE_TEST_HOOKS=1 "$ROOT/scripts/bundle.sh" >/dev/null
vmssh 'pkill -x Ekagra 2>/dev/null; rm -rf ~/EkagraTest "$HOME/Library/Containers/com.king.ekagra/Data/Library/Application Support/EkagraTest"; mkdir -p ~/EkagraTest'
vmscp "$ROOT/build/Ekagra.app" admin@"$(vm_ip)":EkagraTest/
vmssh 'xattr -dr com.apple.quarantine ~/EkagraTest/Ekagra.app 2>/dev/null; /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f ~/EkagraTest/Ekagra.app'
vmssh "open -n --env EKAGRA_TEST_HOOKS=1 --env EKAGRA_SUPPORT_DIR=EkagraTest --env EKAGRA_SECONDS_PER_MINUTE='$SPM' ~/EkagraTest/Ekagra.app"
sleep 4
vmssh 'pgrep -x Ekagra >/dev/null' && echo "Ekagra is running in the VM ($SPM s per minute)." || { echo "Ekagra did not start"; exit 1; }
