#!/usr/bin/env bash
set -euo pipefail

DRY_RUN=false
if [[ ${1:-} == "-n" ]]; then
    DRY_RUN=true
fi

if [[ -z ${XDG_CURRENT_DESKTOP:-} || "$XDG_CURRENT_DESKTOP" != *KDE* ]]; then
    echo "Run this script from a KDE Plasma session." >&2
    exit 1
fi

for cmd in kwriteconfig6; do
    command -v "$cmd" >/dev/null || {
        echo "Required command not found: $cmd" >&2
        exit 1
    }
done

CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}"
KWINRC="$CONFIG_DIR/kwinrc"
SHORTCUTS="$CONFIG_DIR/kglobalshortcutsrc"
APPLETS="$CONFIG_DIR/plasma-org.kde.plasma.desktop-appletsrc"

# Edit these IDs to match the .desktop files installed on your system.
FIREFOX_ID="org.mozilla.firefox.desktop"
KITTY_ID="kitty.desktop"
TEAMS_ID="com.github.IsmaelMartinez.teams_for_linux.desktop"
SLACK_ID="com.slack.Slack.desktop"
CHROME_ID="com.google.Chrome.desktop"

# These are pinned in this order; Super+1 through Super+5 activate them.
FAVORITES=(
    "$FIREFOX_ID"
    "$KITTY_ID"
    "$TEAMS_ID"
    "$SLACK_ID"
    "$CHROME_ID"
)

backup_config() {
    local file=$1
    if [[ "$DRY_RUN" == false && -f "$file" ]]; then
        cp -a "$file" "$file.bak.$(date +%Y%m%d-%H%M%S)"
    fi
}

write_config() {
    local file=$1 group=$2 key=$3 value=$4
    if [[ "$DRY_RUN" == true ]]; then
        printf 'Would set [%s] %s=%s in %s\n' "$group" "$key" "$value" "$file"
    else
        kwriteconfig6 --file "$file" --group "$group" --key "$key" "$value"
    fi
}

backup_config "$KWINRC"
backup_config "$SHORTCUTS"
backup_config "$APPLETS"

# Use ten fixed virtual desktops.
write_config "$KWINRC" "Desktops" "Number" "10"
write_config "$KWINRC" "Desktops" "Rows" "1"

# Workspace switching and moving shortcuts.
# Note: the attached script's actual bindings are Super+Shift and Super+Alt,
# despite its comment saying Ctrl+Alt.
for n in {1..9}; do
    write_config "$SHORTCUTS" "kwin" "Switch to Desktop $n" \
        "Meta+Shift+$n,Meta+Shift+$n,Switch to Desktop $n"
    write_config "$SHORTCUTS" "kwin" "Window to Desktop $n" \
        "Meta+Alt+$n,Meta+Alt+$n,Window to Desktop $n"
done

write_config "$SHORTCUTS" "kwin" "Switch to Desktop 10" \
    "Meta+Shift+0,Meta+Shift+0,Switch to Desktop 10"
write_config "$SHORTCUTS" "kwin" "Window to Desktop 10" \
    "Meta+Alt+0,Meta+Alt+0,Window to Desktop 10"

# Basic keyboard tiling and window move/resize.
write_config "$SHORTCUTS" "kwin" "Quick Tile Window to the Left" \
    "Meta+Left,Meta+Left,Quick Tile Window to the Left"
write_config "$SHORTCUTS" "kwin" "Quick Tile Window to the Right" \
    "Meta+Right,Meta+Right,Quick Tile Window to the Right"
write_config "$SHORTCUTS" "kwin" "Window Move" \
    "Alt+F7,Alt+F7,Window Move"
write_config "$SHORTCUTS" "kwin" "Window Resize" \
    "Alt+F8,Alt+F8,Window Resize"

# Super+1 through Super+5 activate the corresponding pinned task-manager entry.
for n in {1..5}; do
    action="activate task manager entry $n"
    write_config "$SHORTCUTS" "plasmashell" "$action" \
        "Meta+$n,Meta+$n,Activate Task Manager Entry $n"
done

# Update existing Task Manager applets so their pinned apps match FAVORITES.
if [[ -f "$APPLETS" ]]; then
    mapfile -t TASK_MANAGER_GROUPS < <(
        python3 - "$APPLETS" <<'PY'
import re
import sys

path = sys.argv[1]
section = None

with open(path, encoding="utf-8") as f:
    for line in f:
        line = line.strip()
        match = re.fullmatch(r"\[(.*)\]", line)
        if match:
            section = match.group(1)
        elif line == "plugin=org.kde.plasma.taskmanager" and section:
            print(section + "][Configuration][General")
PY
    )

    if ((${#TASK_MANAGER_GROUPS[@]})); then
        launchers=""
        for id in "${FAVORITES[@]}"; do
            [[ -n "$launchers" ]] && launchers+=","
            launchers+="applications:$id"
        done

        for group in "${TASK_MANAGER_GROUPS[@]}"; do
            write_config "$APPLETS" "$group" "launchers" "$launchers"
        done
    else
        echo "No Task Manager applet found; pinned apps were not changed."
        echo "Pin the apps to the Task Manager, then run this script again."
    fi
else
    echo "Plasma applet config not found; pinned apps were not changed."
fi

if [[ "$DRY_RUN" == true ]]; then
    echo "Dry run complete. No files were changed."
else
    echo "Configuration written. Log out and back in, or restart Plasma, to apply all changes."
    echo "Backups of existing configuration files were created alongside the originals."
fi
