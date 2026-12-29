#!/system/bin/sh
# Does nothing unless "Apply again after reboot" is switched on
MODDIR=${0%/*}
. "$MODDIR/common.sh"
log "boot completed, reason: $(getprop sys.boot.reason) / $(getprop ro.boot.bootreason)"
if [ -f "$STATE/trial" ]; then
  rm -f "$STATE/trial" "$STATE/at_boot"
  log "phone restarted within 150 s of the last apply"
  echo "The phone restarted soon after a change, so applying at boot was switched off." > "$STATE/notice"
  exit 0
fi
gov=$(get gov default)
[ -f "$STATE/at_boot" ] && [ "$gov" != default ] || exit 0
sleep "${SGS_SETTLE:-15}"   # let Samsung services finish starting
sh "$MODDIR/ctl.sh" set "$gov"
