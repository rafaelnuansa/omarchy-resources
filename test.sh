#!/bin/bash
# kill "PID:inode" harus menolak proses lain dan menghentikan proses yang benar
set -e
sleep 60 & pid=$!
trap 'env kill $pid 2>/dev/null || true' EXIT
id=$(getino -p $pid)
[[ $id == $pid:* ]]
if env kill -- "$pid:$((${id#*:} + 1))" 2>/dev/null; then echo "identitas salah diterima" >&2; exit 1; fi
[[ -d /proc/$pid ]]
env kill -- "$id"
rc=0; wait $pid || rc=$?
[[ $rc == 143 ]]
echo ok
