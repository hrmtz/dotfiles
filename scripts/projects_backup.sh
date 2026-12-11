#!/usr/bin/env bash
# Daily snapshot of ~/projects (chichibu WSL) to laddie's two USB SSDs.
# Each disk gets an independent rsync from the source (a corrupt bkA never
# propagates to bkB). Snapshots are hardlinked against the previous one
# (--link-dest), so unchanged files cost no space; each timestamped dir is a
# full, browsable tree.
# Restore: rsync -aH laddie:/Volumes/bkA/projects/latest/<repo>/ <dest>/
# Known limits (rsync): live repos are copied mid-change (rc 24 accepted),
# ACLs/xattrs not kept, same-size+same-second edits can be missed.
set -uo pipefail

SRC="$HOME/projects/"
HOST=laddie
RSYNC_REMOTE=/opt/homebrew/bin/rsync   # macOS /usr/bin/rsync is openrsync
VOLUMES=(bkA bkB)
KEEP=${KEEP:-30}                       # snapshots kept per disk
((KEEP >= 1)) || KEEP=1
STAMP=$(date +%F_%H%M)
SNAP_GLOB='20[0-9][0-9]-[0-9][0-9]-[0-9][0-9]_[0-9][0-9][0-9][0-9]'

mkdir -p "$HOME/.cache"
exec 9>"$HOME/.cache/projects_backup.lock" || exit 1
flock -n 9 || { echo "already running"; exit 0; }

fail=()
for v in "${VOLUMES[@]}"; do
  mark="/Volumes/$v/.bk_marker" root="/Volumes/$v/projects"
  # Marker lives on the volume itself: an unmounted disk leaves /Volumes/$v
  # absent (or an empty dir on the boot disk) and we must not write there.
  # A leftover .inprogress from an interrupted incremental run may hold inodes
  # shared with published snapshots (rsync would chmod them in place): drop it.
  # Without latest (interrupted first run) it shares nothing, so it is resumed.
  if ! ssh "$HOST" "test -f $mark && mkdir -p $root && cd $root \
        && { test ! -e latest || rm -rf .inprogress; }"; then
    echo "[$v] not mounted"; fail+=("$v:unmounted"); continue
  fi
  echo "[$v] $(date '+%T') start"
  rsync -aH --delete --numeric-ids \
    --rsync-path="$RSYNC_REMOTE" \
    --link-dest="$root/latest/" \
    "$SRC" "$HOST:$root/.inprogress/"
  rc=$?
  # 24 = files vanished during transfer (live repos); snapshot is still usable.
  if [[ $rc -ne 0 && $rc -ne 24 ]]; then
    echo "[$v] rsync rc=$rc"; fail+=("$v:rsync$rc"); continue
  fi
  ssh "$HOST" "test -f $mark && cd $root && test -d .inprogress \
    && mv .inprogress $STAMP && ln -sfn $STAMP latest \
    && ls -1d $SNAP_GLOB | sort -r | tail -n +$((KEEP + 1)) | while read -r d; do rm -rf -- \"\$d\"; done" \
    || { fail+=("$v:finalize"); continue; }
  echo "[$v] $(date '+%T') done -> $STAMP (rc=$rc)"
done

if ((${#fail[@]})); then
  discord-bot post dotfiles "**⚠️ projects backup failed** ${fail[*]} ($STAMP)" || true
  exit 1
fi
