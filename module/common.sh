STATE="${SGS_STATE:-/data/adb/samsung_governor}"
CPU="${SGS_CPU:-/sys/devices/system/cpu/cpufreq}"
HYPER="${SGS_HYPER:-/vendor/etc/hyper}"
mkdir -p "$STATE"
# SELinux label of a file, trying two tools
label_of() {
  c=$(stat -c %C "$1" 2>/dev/null)
  case $c in u:object_r:*) ;; *) c=$(ls -Z "$1" 2>/dev/null | grep -o 'u:object_r:[^ ]*' | head -n 1) ;; esac
  echo "$c"
}
# kept across reboots, included in the report
log() { echo "$(date '+%m-%d %H:%M:%S') up=$(cut -d. -f1 /proc/uptime)s $*" >> "$STATE/log.txt"; sync; }
get() { cat "$STATE/$1" 2>/dev/null || echo "$2"; }
# governors that every CPU cluster supports
governors() {
  total=0; all=""
  for p in "$CPU"/policy*; do
    [ -f "$p/scaling_available_governors" ] || continue
    total=$((total + 1))
    all="$all $(cat "$p/scaling_available_governors")"
  done
  echo "$all" | tr ' ' '\n' | grep . | sort | uniq -c | while read -r n g; do [ "$n" -ge "$total" ] && echo "$g"; done
}
BOOT_ID=$(cat /proc/sys/kernel/random/boot_id)
RUN="$STATE/run"
# Runtime data (originals, loop pid) is only valid for the current boot
if [ "$(cat "$RUN/boot_id" 2>/dev/null)" != "$BOOT_ID" ]; then
  rm -rf "$RUN"; mkdir -p "$RUN"; echo "$BOOT_ID" > "$RUN/boot_id"
fi
