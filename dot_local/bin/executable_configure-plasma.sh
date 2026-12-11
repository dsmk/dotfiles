#!/usr/bin/env bash
set -euo pipefail

DRY_RUN=false
[[ ${1:-} == "-n" ]] && DRY_RUN=true

if [[ ${XDG_CURRENT_DESKTOP:-} != *KDE* ]]; then
    echo "Run this script from a KDE Plasma session." >&2
    exit 1
fi

command -v kwriteconfig6 >/dev/null || {
    echo "kwriteconfig6 is required." >&2
    exit 1
}

CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
APP_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/applications"
BIN_DIR="${HOME}/.local/bin"

# Edit these if your commands live elsewhere.
KITTY="$(command -v kitty || true)"
TOOLBOX="$(command -v toolbox || true)"
VSCODE_PICKER="${BIN_DIR}/vscode-kitty"

[[ -n "$KITTY" ]] || {
    echo "kitty was not found in PATH." >&2
    exit 1
}
[[ -n "$TOOLBOX" ]] || {
    echo "toolbox was not found in PATH." >&2
    exit 1
}
[[ -x "$VSCODE_PICKER" ]] || {
    echo "Expected executable not found: $VSCODE_PICKER" >&2
    echo "Set VSCODE_PICKER in this script to your project-picker command." >&2
    exit 1
}

write_config() {
    local file=$1 group=$2 key=$3 value=$4
    if [[ "$DRY_RUN" == true ]]; then
        printf 'Would set [%s] %s=%s in %s\n' "$group" "$key" "$value" "$file"
    else
        kwriteconfig6 --file "$file" --group "$group" --key "$key" "$value"
    fi
}

write_desktop_file() {
    local path=$1 contents=$2
    if [[ "$DRY_RUN" == true ]]; then
        printf 'Would write %s\n' "$path"
    else
        mkdir -p "$(dirname "$path")"
        printf '%s\n' "$contents" > "$path"
        chmod 0644 "$path"
    fi
}

# Four named, fixed virtual desktops.
write_config kwinrc Desktops Number 5
write_config kwinrc Desktops Rows 1
write_config kwinrc Desktops Name_1 Dev
write_config kwinrc Desktops Name_2 Browsing
write_config kwinrc Desktops Name_3 Communication
write_config kwinrc Desktops Name_4 Mail
write_config kwinrc Desktops Name_5 Emulation

# Switch desktops with Meta+Alt+1..4.
# Move the active window with Meta+Shift+Alt+1..4.
for n in {1..5}; do
    write_config kglobalshortcutsrc kwin "Switch to Desktop $n" \
        "Meta+Alt+$n,Meta+Alt+$n,Switch to Desktop $n"
    write_config kglobalshortcutsrc kwin "Window to Desktop $n" \
        "Meta+Shift+Alt+$n,Meta+Shift+Alt+$n,Window to Desktop $n"
done

# Use KWin's built-in maximize action; Meta+M requires no function key.
write_config kglobalshortcutsrc kwin "Maximize Window" \
    "Meta+M,Meta+M,Maximize Window"

# Three desktop launchers provide the commands and shortcut metadata.
# The Python calculator is a normal floating Kitty window unless you tile it.
write_desktop_file "$APP_DIR/vscode-project-picker.desktop" \
"[Desktop Entry]
Type=Application
Name=VS Code project picker
Exec=$VSCODE_PICKER
Terminal=false
X-KDE-GlobalAccel-ComponentName=VS Code project picker
X-KDE-GlobalAccel-UniqueName=vscode-project-picker
X-KDE-GlobalAccel-Shortcut=Meta+Shift+P"

write_desktop_file "$APP_DIR/dev-toolbox-terminal.desktop" \
"[Desktop Entry]
Type=Application
Name=Terminal in dev toolbox
Exec=$KITTY -T DEV $TOOLBOX enter dev
Terminal=false
X-KDE-GlobalAccel-ComponentName=Dev toolbox terminal
X-KDE-GlobalAccel-UniqueName=dev-toolbox-terminal
X-KDE-GlobalAccel-Shortcut=Meta+Shift+T"

write_desktop_file "$APP_DIR/python-calculator.desktop" \
"[Desktop Entry]
Type=Application
Name=Python calculator
Exec=$KITTY --class plasma-python-calc --title 'Python Calculator' --override initial_window_width=600 --override initial_window_height=400 python3 -q
Terminal=false
X-KDE-GlobalAccel-ComponentName=Python calculator
X-KDE-GlobalAccel-UniqueName=python-calculator
X-KDE-GlobalAccel-Shortcut=Meta+;"

if [[ "$DRY_RUN" == true ]]; then
    echo "Dry run complete; no files were changed."
else
    if command -v kbuildsycoca6 >/dev/null; then
        kbuildsycoca6 --noincremental >/dev/null
    fi
    echo "Configuration written."
    echo "Check System Settings → Keyboard → Shortcuts for conflicts."
    echo "If the new shortcuts do not appear immediately, log out and back in."
fi