[ -d /vendor/etc/hyper ] || ui_print "! /vendor/etc/hyper not found on this device"
ui_print "- Reboot, then open the module's WebUI"
set_perm_recursive "$MODPATH" 0 0 0755 0644
for f in ctl.sh post-fs-data.sh boot-completed.sh uninstall.sh; do set_perm "$MODPATH/$f" 0 0 0755; done
