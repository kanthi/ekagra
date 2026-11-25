#!/bin/sh
# Creates the Ekagra test VM on first use, boots it and waits for SSH. Safe to re-run.
#   up.sh          headless (for the scripted suite)
#   up.sh --window opens the VM in a window on this Mac so you can use it by hand
set -e
. "$(dirname "$0")/env.sh"

if ! vm_exists "$VM"; then
  if vm_exists "$BASE_VM"; then
    echo "Cloning $BASE_VM to $VM (copy-on-write, takes seconds)..."
    "$TART" clone "$BASE_VM" "$VM"
  else
    [ -f "$IPSW" ] || { echo "No base VM and no restore image at: $IPSW (set EKAGRA_IPSW)"; exit 1; }
    echo "Creating $VM from the restore image (10-20 minutes, once)..."
    "$TART" create "$VM" --from-ipsw "$IPSW" --disk-size 50 --disk-format asif
  fi
  "$TART" set "$VM" --cpu 2 --memory 4096 --display 1280x800
fi

[ -x "$VT/venv/bin/vncdo" ] || { python3 -m venv "$VT/venv" && "$VT/venv/bin/pip" install --quiet "vncdotool==1.4.2"; }

GFX="--no-graphics"; [ "$1" = "--window" ] && GFX=""
if ! vm_running; then
  echo "Booting $VM (2 CPUs, 4 GB${GFX:+, no window})..."
  nohup "$TART" run "$VM" $GFX --no-audio --no-clipboard --no-usb-accessories --vnc-experimental \
    --provisioning-opts="fullName=Ekagra Test,username=admin,password=admin,logsInAutomatically=true,enablesRemoteLogin=true" \
    > "$VT/tart-run.log" 2>&1 &
fi
"$TART" ip "$VM" --wait 240 >/dev/null

# One-time: a throwaway SSH key, installed with the VM's first-boot password.
[ -f "$VT/id_vm" ] || ssh-keygen -q -t ed25519 -N "" -C ekagra-vm-test -f "$VT/id_vm"
trap 'rm -f "$VT/askpass.sh"' EXIT
(umask 077; printf '#!/bin/sh\necho admin\n' > "$VT/askpass.sh"; chmod 700 "$VT/askpass.sh")
i=0
until vmssh true 2>/dev/null; do
  SSH_ASKPASS="$VT/askpass.sh" SSH_ASKPASS_REQUIRE=force DISPLAY=:0 ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile="$VT/known_hosts" \
    -o PreferredAuthentications=password,keyboard-interactive -o PubkeyAuthentication=no -o ConnectTimeout=15 -o LogLevel=ERROR \
    admin@"$(vm_ip)" 'mkdir -p ~/.ssh && chmod 700 ~/.ssh && cat >> ~/.ssh/authorized_keys && chmod 600 ~/.ssh/authorized_keys' < "$VT/id_vm.pub" 2>/dev/null || true
  i=$((i+1)); [ $i -gt 30 ] && { echo "SSH never came up"; exit 1; }; sleep 5
done
rm -f "$VT/askpass.sh"
echo "VM ready: $(vm_ip). Guest macOS $(vmssh 'sw_vers -productVersion')."
