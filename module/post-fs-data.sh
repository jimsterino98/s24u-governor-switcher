#!/system/bin/sh
# Changes nothing. Keeps a backup of the original HyPer files (nothing is mounted this early).
MODDIR=${0%/*}
. "$MODDIR/common.sh"
[ -d "$HYPER" ] && { rm -rf "$STATE/stock"; cp -a "$HYPER" "$STATE/stock"; }
