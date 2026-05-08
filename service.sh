#!/system/bin/sh
# JokeChoke Stock Restore — service hook
# Runs as root after boot_completed. Resets all app permissions to defaults
# and starts an SELinux watchdog to keep stock enforcing state.

LOG=/data/local/tmp/jokechoke-restore.log
ENFORCE_INTERVAL=10   # seconds between SELinux checks
PERM_INTERVAL=300     # seconds between permission re-enforcement passes (5 min)

log_msg() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1" >> "$LOG"
}

log_msg "=== JokeChoke Stock Restore: service start ==="

# Wait until the framework is fully up before touching permissions.
until [ "$(getprop sys.boot_completed)" = "1" ]; do
    sleep 2
done
sleep 5  # brief grace period for PackageManager to settle

# Reset ALL runtime permissions for ALL apps to install-time defaults.
# This is the most direct way to undo blanket appops/pm denials from a lockdown module.
log_msg "Running pm reset-permissions (all packages)"
pm reset-permissions >> "$LOG" 2>&1

# Reset appops for every installed package.
log_msg "Resetting appops for all packages"
for pkg in $(pm list packages 2>/dev/null | cut -d: -f2); do
    appops reset "$pkg" 2>/dev/null
done
log_msg "appops reset complete"

# Explicitly restore audio-related appops that lockdown modules commonly deny.
for audio_pkg in \
    com.android.server.telecom \
    com.google.android.dialer \
    com.android.dialer \
    com.android.phone; do
    appops set "$audio_pkg" RECORD_AUDIO allow 2>/dev/null || true
    appops set "$audio_pkg" PLAY_AUDIO   allow 2>/dev/null || true
done
log_msg "Audio appops restored for telephony packages"

# Re-enable audio silent flags in case they were re-set by another module's service.sh.
resetprop ro.audio.silent 0
resetprop audio.silent 0
log_msg "Audio silent properties cleared"

log_msg "Initial restore pass complete. Starting watchdog..."

# Watchdog loop: keeps SELinux enforcing and re-applies permission reset periodically.
last_perm_reset=$(date +%s)

while true; do
    # SELinux check
    current=$(cat /sys/fs/selinux/enforce 2>/dev/null)
    if [ "$current" != "1" ]; then
        setenforce 1
        log_msg "SELinux reverted to Enforcing (was: $current)"
    fi

    # Periodic permission re-enforcement
    now=$(date +%s)
    elapsed=$(( now - last_perm_reset ))
    if [ "$elapsed" -ge "$PERM_INTERVAL" ]; then
        pm reset-permissions >> "$LOG" 2>&1
        resetprop ro.audio.silent 0
        resetprop audio.silent 0
        last_perm_reset=$now
        log_msg "Periodic permission reset complete"
    fi

    sleep "$ENFORCE_INTERVAL"
done
