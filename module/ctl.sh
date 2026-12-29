#!/system/bin/sh
MODDIR=${0%/*}
. "$MODDIR/common.sh"
die() { log "failed: $1"; rm -f "$STATE/trial"; echo "$1" >&2; exit 1; }

# Save originals before the first change since boot
snapshot() {
  [ -f "$RUN/saved" ] && return
  for p in "$CPU"/policy*; do
    [ -f "$p/scaling_governor" ] || continue
    d="$RUN/${p##*/}"; mkdir -p "$d/tunables"
    g=$(cat "$p/scaling_governor"); echo "$g" > "$d/governor"
    stat -c %a "$p/scaling_governor" > "$d/mode"
    for k in min max; do
      cat "$p/scaling_${k}_freq" > "$d/$k" 2>/dev/null
      stat -c %a "$p/scaling_${k}_freq" > "$d/${k}_mode" 2>/dev/null
    done
    for f in "$p/$g"/*; do [ -f "$f" ] && cat "$f" > "$d/tunables/${f##*/}" 2>/dev/null; done
  done
  touch "$RUN/saved"
}

# timer that marks the last change as safe after 150 s
stop_timer() { [ -f "$RUN/pid" ] && kill "$(cat "$RUN/pid")" 2>/dev/null; rm -f "$RUN/pid"; }

restore() {
  stop_timer
  [ -f "$RUN/saved" ] || return 0
  for p in "$CPU"/policy*; do
    d="$RUN/${p##*/}"; [ -f "$d/governor" ] || continue
    g=$(cat "$d/governor")
    chmod "$(cat "$d/mode" 2>/dev/null || echo 644)" "$p/scaling_governor"   # unlock
    echo "$g" > "$p/scaling_governor"
    for f in "$d/tunables"/*; do [ -f "$f" ] && { cat "$f" > "$p/$g/${f##*/}"; } 2>/dev/null; done
  done
  return 0
}

# The edited HyPer files are placed over the originals only while a governor other than walt
# is in use. /vendor is never written to, so removing the mount (or rebooting) is the original.
NS="${SGS_NS-nsenter -t 1 -m --}"   # mount where HyPer can see it; -- keeps -o away from nsenter
INIT_ROOT="${SGS_INIT_ROOT-/proc/1/root}"
INIT_MOUNTS="${SGS_INIT_MOUNTS:-/proc/1/mounts}"
FILES="config_chipset.json config_vendor.json"
mounted() { grep -q " $HYPER/$1 " "$INIT_MOUNTS" 2>/dev/null; }

# md5 of the original each edited file was made from
made_from() {
  case $1 in
    config_chipset.json) echo "${SGS_MD5_CHIPSET:-c54f8748b152b7cdaad799edcdafec9a}" ;;
    config_vendor.json) echo "${SGS_MD5_VENDOR:-2cd739e6176d8370f5376b5d1739302d}" ;;
  esac
}

HAL=vendor.samsung.hardware.hyper-service
hal_pid() { if [ -x /system/bin/pidof ] && [ -z "$SGS_CPU" ]; then /system/bin/pidof $HAL; else pidof $HAL; fi; }

restart_hyper() {   # so it reads the files that are there now
  old=$(hal_pid); [ -n "$old" ] || { log "HyPer is not running"; return 1; }
  log "restarting HyPer, pid $old"
  ${SGS_KILL:-kill} $old
  i=0
  while [ $i -lt 30 ]; do
    sleep 1; i=$((i + 1))
    new=$(hal_pid)
    if [ -n "$new" ] && [ "$new" != "$old" ]; then
      sleep 5
      [ "$(hal_pid)" = "$new" ] || return 1
      log "HyPer is back, pid $new"; return 0
    fi
  done
  return 1
}

unmount_files() {
  changed=
  for n in $FILES; do
    mounted $n || continue
    $NS umount "$HYPER/$n" || return 1
    changed=1; log "original $n back"
  done
  [ -z "$changed" ] || restart_hyper
}

abort() { restore; unguard; unmount_files; die "$1 The governor was not changed. Save a report."; }

mount_files() {
  changed=
  for n in $FILES; do
    mounted $n && continue
    f="$HYPER/$n"
    [ "$(md5sum "$f" 2>/dev/null | cut -d' ' -f1)" = "$(made_from $n)" ] ||
      abort "$n on this phone is not the file the edit was made from (different ROM version?)."
    cp "$MODDIR/files/$n" "$STATE/$n"; chmod 644 "$STATE/$n"
    want=$(label_of "$f"); [ -n "$want" ] || want=u:object_r:vendor_configs_file:s0
    chcon "$want" "$STATE/$n"
    [ "$(label_of "$STATE/$n")" = "$want" ] || abort "Could not set the label on $n."
    $NS mount -o bind "$STATE/$n" "$f"
    mounted $n && cmp -s "$STATE/$n" "$INIT_ROOT$f" || abort "Could not put the edited $n in place."
    changed=1; log "edited $n in place"
  done
  [ -z "$changed" ] || restart_hyper || abort "HyPer did not come back. Reboot the phone."
}

# Samsung's limiter calls into WALT for "adaptive boost" whatever governor is running, which
# panics the kernel under schedutil. Editing files cannot stop that; switching it off should.
LIMIT="${SGS_LIMIT:-/sys/devices/system/cpu/cpufreq_limit}"
AB="$LIMIT/ab_enabled"
set_ab() { chmod 644 "$AB"; echo "$1" > "$AB"; }

guard() {
  [ -f "$AB" ] || abort "This kernel has no ab_enabled switch."
  [ "$(cat "$AB")" = 0 ] && return 0
  for n in cpufreq_max_limit cpufreq_min_limit; do echo -1 > "$LIMIT/$n"; done  # release while on walt
  set_ab 0
  [ "$(cat "$AB")" = 0 ] || abort "Could not turn off adaptive boost."
  chmod 444 "$AB"
  log "adaptive boost off"
}

unguard() {
  [ -f "$AB" ] && [ -f "$RUN/ab" ] || return 0
  set_ab "$(cat "$RUN/ab")"
}

case $1 in
  status)
    list=$(governors | sed 's/.*/"&"/' | paste -sd, -)
    pol=""
    for p in "$CPU"/policy*; do
      [ -f "$p/scaling_governor" ] || continue
      pol="$pol${pol:+,}{\"cpus\":\"$(cat "$p/related_cpus")\",\"gov\":\"$(cat "$p/scaling_governor")\"}"
    done
    sel=default; [ -f "$RUN/saved" ] && sel=$(get gov default)
    boot=false; [ -f "$STATE/at_boot" ] && boot=true
    printf '{"selected":"%s","governors":[%s],"policies":[%s],"atBoot":%s,"notice":"%s"}\n' \
      "$sel" "$list" "$pol" "$boot" "$(get notice '')" ;;
  set)
    rm -f "$STATE/notice"
    log "apply $2"
    if [ "$2" = default ]; then
      restore; unguard; echo default > "$STATE/gov"; rm -f "$STATE/trial"
      unmount_files || die "Could not put the original files back. Reboot the phone."
      exit 0
    fi
    governors | grep -qxF -- "$2" || die "Unknown governor"
    stop_timer; touch "$STATE/trial"; sync
    snapshot
    [ -f "$RUN/ab" ] || { [ -f "$AB" ] && cat "$AB" > "$RUN/ab"; }
    [ "$2" = walt ] || { guard; mount_files; }
    echo "$2" > "$STATE/gov"
    for p in "$CPU"/policy*; do
      [ -f "$p/scaling_governor" ] || continue
      chmod 644 "$p/scaling_governor"
      echo "$2" > "$p/scaling_governor"
      chmod 444 "$p/scaling_governor"   # lock it so services cannot change it back
    done
    ( sleep 150; rm -f "$STATE/trial" ) </dev/null >/dev/null 2>&1 &
    echo $! > "$RUN/pid"
    for p in "$CPU"/policy*; do
      [ -f "$p/scaling_governor" ] || continue
      [ "$(cat "$p/scaling_governor")" = "$2" ] || die "The kernel refused $2 on ${p##*/}"
    done
    [ "$2" = walt ] && { unguard; unmount_files || die "Could not put the original files back. Reboot the phone."; }
    log "applied $2" ;;
  atboot)
    if [ "$2" = 1 ]; then touch "$STATE/at_boot"; else rm -f "$STATE/at_boot"; fi ;;
  export)  # report for troubleshooting
    out="$STATE/report"; rm -rf "$out"; mkdir -p "$out"
    {
      echo "module: $(grep ^version= "$MODDIR/module.prop")"
      echo "device: $(getprop ro.product.model) $(getprop ro.build.display.id)"
      echo "governors: $(cat "$CPU"/policy*/scaling_governor | tr '\n' ' ')"
      ls -l "$CPU"/policy*/scaling_governor "$CPU"/policy*/scaling_m??_freq
      grep . "$CPU"/policy*/scaling_m??_freq "$CPU"/policy*/schedutil/rate_limit_us
      echo "--- speed limiter"; ls -l "$LIMIT"; grep . "$AB"
      dmesg | grep -E "cflm_|cpufreq_walt_get_adaptive" | tail -n 30
      echo "--- files in $HYPER"; ls -lRZ "$HYPER"
      echo "--- mounts seen by init"; grep -i hyper "$INIT_MOUNTS"
      echo "--- what running HyPer processes see"
      for pid in $(ps -A -o PID,NAME | grep -i hyper | awk '{print $1}'); do
        echo "pid $pid $(tr '\0' ' ' < /proc/$pid/cmdline)"
        for n in config_chipset.json config_vendor.json; do
          if cmp -s "$MODDIR/files/$n" "/proc/$pid/root$HYPER/$n"; then echo "  $n: edited copy"; else echo "  $n: original"; fi
        done
      done
      echo "--- SELinux denials"; dmesg | grep -i 'avc:.*denied' | grep -iE 'hyper|config_' | tail -n 30
    } > "$out/report.txt" 2>&1
    cp -a "$STATE/stock" "$out/" 2>/dev/null
    cp "$STATE/log.txt" "$out/" 2>/dev/null
    cp "$STATE"/config_*.json "$out/" 2>/dev/null
    cp /sys/fs/pstore/console-ramoops* "$out/" 2>/dev/null
    tar -czf "${SGS_OUT:-/sdcard/Download}/governor-report.tar.gz" -C "$STATE" report ;;
  *) die "usage: ctl.sh status | set <governor|default> | atboot <0|1> | export" ;;
esac
