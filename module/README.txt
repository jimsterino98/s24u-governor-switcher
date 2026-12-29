Samsung Governor Switcher (KernelSU Next)
Open the module's WebUI, pick a governor, tap Apply.

Any governor other than walt: Samsung's "adaptive boost" is turned off (it crashes the kernel
otherwise), the edited HyPer files are mounted over the originals, and HyPer is restarted.
walt or Default: the originals come back. /vendor is never written to, so a reboot is also stock.
The edited files only fit the exact originals they were made from; on others it refuses.
