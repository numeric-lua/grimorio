#!/bin/sh
# Migrate data from the pre-2.0 lua-notebooks identity to grimorio.
set -eu
BASE=${XDG_DATA_HOME:-$HOME/.local/share}
OLD=${LOVR_OLD_SAVE_DIR:-$BASE/LOVR/lua-notebooks}
NEW=${LOVR_NEW_SAVE_DIR:-$BASE/LOVR/grimorio}
if [ ! -d "$OLD" ]; then
  echo "nothing to migrate: $OLD does not exist"
  exit 0
fi
if [ -d "$NEW" ] && [ "$(ls -A "$NEW" 2>/dev/null)" ]; then
  echo "refusing to overwrite existing data: $NEW" >&2
  exit 1
fi
mkdir -p "$(dirname "$NEW")"
cp -a "$OLD" "$NEW"
echo "migrated $OLD -> $NEW"
echo "the old directory was left in place; remove it after checking the notebooks"
