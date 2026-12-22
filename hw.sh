# Sensor untuk dropdown: "kunci|nilai..." per baris
for f in /sys/class/hwmon/hwmon*/fan*_input; do
  [ -r "$f" ] || continue
  l=${f%_input}_label; n=$(cat "$l" 2>/dev/null || cat "${f%/*}/name")
  echo "fan|$n|$(cat "$f")"
done
for h in /sys/class/hwmon/hwmon*; do
  [[ $(cat $h/name) =~ ^(coretemp|k10temp|zenpower)$ ]] && echo "cputemp|$(($(cat $h/temp1_input) / 1000))"
done
for c in /sys/class/drm/card[0-9]; do
  case $(cat $c/device/vendor) in
    0x8086) [ -r $c/gt_act_freq_mhz ] && echo "igpu|$(cat $c/gt_act_freq_mhz)|$(cat $c/gt_max_freq_mhz)" ;;
    0x10de)
      # jangan bangunkan dGPU yang sedang tidur
      if [ "$(cat $c/device/power/runtime_status)" = active ]; then
        echo "dgpu|$(nvidia-smi --query-gpu=utilization.gpu,temperature.gpu,memory.used,memory.total --format=csv,noheader,nounits | tr -d ' ' | tr , '|')"
      else echo "dgpu|off"; fi ;;
  esac
done

# Baris detail: "i|tab|label|nilai"
export LC_ALL=C
row() { [ -n "$3" ] && echo "i|$1|$2|$3"; return 0; }
ghz() { awk -v k="$1" 'BEGIN { printf "%.2f GHz", k / 1000000 }'; }
cpu=/sys/devices/system/cpu
ls_cpu=$(lscpu); get() { sed -n "s/^ *$1: *//p" <<<"$ls_cpu" | head -1; }
row cpu Model "$(get 'Model name')"
row cpu "Core / thread" "$(($(get 'Core(s) per socket') * $(get 'Socket(s)'))) core · $(get 'CPU(s)') thread"
row cpu "Clock min – maks" "$(ghz $(cat $cpu/cpu0/cpufreq/cpuinfo_min_freq)) – $(ghz $(cat $cpu/cpu0/cpufreq/cpuinfo_max_freq))"
row cpu Governor "$(cat $cpu/cpu0/cpufreq/scaling_governor) · $(cat $cpu/cpu0/cpufreq/energy_performance_preference 2>/dev/null)"
row cpu "Cache L1d / L1i" "$(get 'L1d cache') / $(get 'L1i cache')"
row cpu "Cache L2 / L3" "$(get 'L2 cache') / $(get 'L3 cache')"
row cpu "Arsitektur" "$(get Architecture) · $(get Virtualization)"
read -r a b c _ </proc/loadavg; row cpu "Load 1/5/15 mnt" "$a · $b · $c"
row cpu Uptime "$(uptime -p | sed 's/^up //')"
for h in /sys/class/hwmon/hwmon*; do
  [[ $(cat $h/name) =~ ^(coretemp|k10temp|zenpower)$ ]] || continue
  for t in $h/temp*_input; do row cpu "Suhu $(cat ${t%_input}_label)" "$(($(cat $t) / 1000))°C"; done
done
i=0; while [ -r $cpu/cpu$i/cpufreq/scaling_cur_freq ]; do echo "freq|$i|$(cat $cpu/cpu$i/cpufreq/scaling_cur_freq)"; i=$((i + 1)); done

m() { awk -v k="$1:" '$1 == k { printf "%.2f GiB", $2 / 1048576 }' /proc/meminfo; }
for k in MemTotal:Total MemAvailable:Tersedia MemFree:Kosong Cached:Cache Buffers:Buffer Shmem:Shared Dirty:"Belum ditulis" SwapTotal:"Swap total" SwapFree:"Swap kosong"; do
  row mem "${k#*:}" "$(m ${k%%:*})"
done
row mem "Swap aktif" "$(swapon --noheadings --show=NAME,TYPE,USED | tr -s ' ' | paste -sd,)"

for c in /sys/class/drm/card[0-9]; do
  addr=$(basename $(readlink -f $c/device))
  case $(cat $c/device/vendor) in 0x8086) n=iGPU ;; 0x10de) n=dGPU ;; *) n=GPU ;; esac
  row gpu "$n" "$(lspci -s $addr | sed 's/^[^ ]* [^:]*: //; s/ (rev.*//')"
  row gpu "$n driver" "$(basename $(readlink $c/device/driver)) · $(cat $c/device/power/runtime_status)"
  if [ $n = iGPU ] && [ -r $c/gt_cur_freq_mhz ]; then
    row gpu "iGPU clock" "$(cat $c/gt_cur_freq_mhz) MHz (min $(cat $c/gt_min_freq_mhz), maks $(cat $c/gt_max_freq_mhz))"
  elif [ $n = dGPU ] && [ "$(cat $c/device/power/runtime_status)" = active ] && command -v nvidia-smi >/dev/null; then
    IFS=, read -r ver ps sm mc pw <<<"$(nvidia-smi --query-gpu=driver_version,pstate,clocks.sm,clocks.mem,power.draw --format=csv,noheader)"
    row gpu "dGPU versi driver" "$ver"
    row gpu "dGPU performa" "${ps# }"
    row gpu "dGPU clock core / memori" "${sm# } / ${mc# }"
    row gpu "dGPU daya" "${pw# }"
  fi
done

lsblk -dno NAME,SIZE,TRAN,MODEL | grep -Ev '^(zram|loop)' | while read -r name size tran model; do
  row disk "/dev/$name" "$model · $size · $tran"
done
for h in /sys/class/hwmon/hwmon*; do
  [ "$(cat $h/name)" = nvme ] && row disk "Suhu NVMe" "$(($(cat $h/temp1_input) / 1000))°C"
done
# satu baris per perangkat (subvolume btrfs digabung)
df -B1 --output=source,fstype,size,used,target -x tmpfs -x devtmpfs -x efivarfs -x overlay -x squashfs |
  awk 'NR > 1 && $1 ~ /^\// && !seen[$1]++ { print "disk|" $5 "|" $4 "|" $3 "|" $2 "|" $1 }'
echo "mode|$(powerprofilesctl get)"
