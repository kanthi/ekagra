# Sourced by the other tart scripts. Everything they create lives in build/vm-tools/ (git-ignored).
# Ekagra is never launched on the host Mac: these scripts build on the host and run the app in the VM.
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
VT="$ROOT/build/vm-tools"
TART="${TART:-$HOME/.local/opt/tart/tart.app/Contents/MacOS/tart}"
VM="${EKAGRA_VM:-ekagra-test}"
# First run: clone an existing tart VM (fast, copy-on-write) or create one from a restore image.
BASE_VM="${EKAGRA_VM_BASE:-meter-test}"
IPSW="${EKAGRA_IPSW:-$HOME/Library/Application Support/VirtualBuddy/_Downloads/UniversalMac_27.0.1_26A434_Restore.ipsw}"
mkdir -p "$VT"

vm_exists() { "$TART" list 2>/dev/null | awk -v n="$1" '$2==n {f=1} END {exit !f}'; }
vm_ip() { "$TART" ip "$VM" 2>/dev/null; }
vm_running() { "$TART" list 2>/dev/null | awk -v n="$VM" '$2==n && $NF=="running" {f=1} END {exit !f}'; }

vmssh() { ssh -i "$VT/id_vm" -o IdentitiesOnly=yes -o StrictHostKeyChecking=no -o UserKnownHostsFile="$VT/known_hosts" -o ConnectTimeout=15 -o LogLevel=ERROR admin@"$(vm_ip)" "$@"; }
vmscp() { scp -q -r -i "$VT/id_vm" -o IdentitiesOnly=yes -o StrictHostKeyChecking=no -o UserKnownHostsFile="$VT/known_hosts" "$@"; }

# Screen and input over the VM's VNC server. Port and password come from the tart run log, never printed.
vnc() {
  URL="$(grep -o 'vnc://[^ ]*' "$VT/tart-run.log" | tail -1 | sed 's/[.]*$//')"
  PASS="$(printf '%s' "$URL" | sed -E 's#vnc://:([^@]*)@.*#\1#')"
  HP="$(printf '%s' "$URL" | sed -E 's#.*@([^ ]*)#\1#' | sed 's#:#::#')"
  "$VT/venv/bin/vncdo" -s "$HP" -p "$PASS" "$@" 2>&1 | grep -v -i "CryptographyDeprecationWarning\|encryptor =" || true
}

# Refuse to run anything unless the target really is a VM.
require_vm() {
  vm_running || { echo "VM $VM is not running. Run scripts/tart/up.sh first."; exit 1; }
  [ "$(vmssh 'sysctl -n kern.hv_vmm_present')" = "1" ] || { echo "Refusing: the target does not look like a VM"; exit 1; }
}
