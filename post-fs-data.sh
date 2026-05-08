#!/system/bin/sh
# JokeChoke Stock Restore — post-fs-data hook
# Runs as root early in boot after /data is mounted, before most services start.

LOG=/data/local/tmp/jokechoke-restore.log
MODDIR="${0%/*}"

log_msg() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1" >> "$LOG"
}

log_msg "=== JokeChoke Stock Restore: post-fs-data start ==="

# Force SELinux to enforcing (stock Android 12-14 default).
# Does not load a custom policy — uses the device's own stock policy.
setenforce 1
log_msg "SELinux set to Enforcing (stock policy)"

# Restore audio-related system properties suppressed by lockdown modules.
resetprop ro.audio.silent 0
resetprop audio.silent 0
log_msg "Audio silent flags reset to 0"

# Restore USB config to standard MTP (lockdown modules often set this to 'none').
resetprop persist.sys.usb.config mtp
log_msg "USB config restored to mtp"

# Scan /data/adb/modules for modules that look like lockdown modules and disable them.
# "Disable" = touch a 'disable' file in the module dir; Magisk skips disabled modules on next boot.
# This module (jokechoke-restore) skips itself.
SELF_ID="jokechoke-restore"

for mod_dir in /data/adb/modules/*/; do
    [ -d "$mod_dir" ] || continue
    mod_id=$(basename "$mod_dir")
    [ "$mod_id" = "$SELF_ID" ] && continue
    [ -f "$mod_dir/disable" ] && continue  # already disabled

    prop_file="$mod_dir/module.prop"
    [ -f "$prop_file" ] || continue

    desc=$(grep -i "^description=" "$prop_file" 2>/dev/null | cut -d= -f2-)
    name=$(grep -i "^name=" "$prop_file" 2>/dev/null | cut -d= -f2-)

    combined="$name $desc"
    if echo "$combined" | grep -qiE "lockdown|restrict|selinux|permissive|no.?voice|silence|block"; then
        touch "$mod_dir/disable"
        log_msg "Disabled lockdown module: $mod_id ($name)"
    fi
done

log_msg "=== post-fs-data complete ==="
