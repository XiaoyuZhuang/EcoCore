#!/system/bin/sh
cd "$(dirname "$0")" || exit 1
if [ "${AO_LOCK:-}" != yes ]; then export AO_LOCK=yes; exec /data/adb/ksu/bin/busybox flock -n .watch.lock sh ./watch.sh "$@"; fi
unset AO_LOCK
B=/data/adb/ksu/bin/busybox
# Android replaces package metadata by rename. Watch the parent.
"$B" inotifyd - /data/system:yw | while read -r event dir file; do
 case "$file" in packages.list)
   sleep 1
   sh ./sync-apps.sh || { sleep 5; sh ./sync-apps.sh || echo "sync failed" > sync.error; }
 ;; esac
done

