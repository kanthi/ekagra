#!/bin/sh
# Quits Ekagra and stops the VM. The VM's disk stays; `tart delete ekagra-test` removes it.
. "$(dirname "$0")/env.sh"
vmssh 'pkill -x Ekagra' 2>/dev/null
"$TART" stop "$VM" 2>&1 | tail -1
echo "VM stopped."
