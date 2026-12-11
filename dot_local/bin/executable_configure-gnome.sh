#!/usr/bin/env bash
set -euo pipefail

DRY_RUN=false
if [[ ${1:-} == "-n" ]]; then
    DRY_RUN=true
fi

set_gsetting() {
    local schema=$1 key=$2 value=$3 current

    current=$(gsettings get "$schema" "$key")
    if [[ "$current" != "$value" ]]; then
        if [[ "$DRY_RUN" == true ]]; then
            printf 'Would run:'
            printf ' %q' gsettings set "$schema" "$key" "$value"
            printf '\n'
        else
            gsettings set "$schema" "$key" "$value"
        fi
    fi
}

# Use the exact desktop-file IDs installed on your system.
FIREFOX_ID="org.mozilla.firefox.desktop"
KITTY_ID="kitty.desktop"
TEAMS_ID="com.github.IsmaelMartinez.teams_for_linux.desktop"
SLACK_ID="com.slack.Slack.desktop"
CHROME_ID="com.google.Chrome.desktop"

# Super+1..5 activate favorites in this order.
# Slack intentionally appears twice, so Super+4 and Super+5 both activate it.
set_gsetting org.gnome.shell favorite-apps \
    "['$FIREFOX_ID', '$KITTY_ID', '$TEAMS_ID', '$SLACK_ID', '$CHROME_ID']"

for n in {1..5}; do
    set_gsetting org.gnome.shell.keybindings \
        "switch-to-application-$n" "['<Super>$n']"
done

# Show the battery charge as a percentage in the top bar.
set_gsetting org.gnome.desktop.interface show-battery-percentage true

# Use fixed, numbered workspaces.
set_gsetting org.gnome.mutter dynamic-workspaces false
set_gsetting org.gnome.desktop.wm.preferences num-workspaces 10

# Switch workspaces with Ctrl+Alt+1..9, and Ctrl+Alt+0 for workspace 10.
for n in {1..9}; do
    set_gsetting org.gnome.desktop.wm.keybindings \
        "switch-to-workspace-$n" "['<Super><Shift>$n']"
    set_gsetting org.gnome.desktop.wm.keybindings \
        "move-to-workspace-$n" "['<Super><Alt>$n']"
done

set_gsetting org.gnome.desktop.wm.keybindings \
    switch-to-workspace-10 "['<Super><Shift>0']"
set_gsetting org.gnome.desktop.wm.keybindings \
    move-to-workspace-10 "['<Super><Alt>0']"

# Basic keyboard tiling.
set_gsetting org.gnome.mutter.keybindings \
    toggle-tiled-left "['<Super>Left']"
set_gsetting org.gnome.mutter.keybindings \
    toggle-tiled-right "['<Super>Right']"

# GNOME's keyboard-driven move/resize operations.
set_gsetting org.gnome.desktop.wm.keybindings \
    begin-move "['<Alt>F7', '<Super><Shift>m']"
set_gsetting org.gnome.desktop.wm.keybindings \
    begin-resize "['<Alt>F8', '<Super><Shift>r']"

# Register two custom shortcuts.
#
# NOTE: This sets the custom-keybindings list to these entries. If you
# already use GNOME custom shortcuts, add their paths to this list as well.
project_path="/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/project-picker/"
toolbox_path="/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/kitty-toolbox/"
python_path="/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/kitty-python/"
power_path="/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/power-profile/"

set_gsetting org.gnome.settings-daemon.plugins.media-keys \
    custom-keybindings \
    "['$project_path', '$toolbox_path', '$python_path', '$power_path']"

custom_schema="org.gnome.settings-daemon.plugins.media-keys.custom-keybinding"

set_gsetting "$custom_schema:$project_path" name "'Open a VS Code project'"
#set_gsetting "$custom_schema:$project_path" command "'$HOME/.local/bin/vscode-zenity'"
set_gsetting "$custom_schema:$project_path" command "kitty -T 'VS Code project picker' vscode-kitty"
set_gsetting "$custom_schema:$project_path" binding "'<Super><Shift>p'"

set_gsetting "$custom_schema:$toolbox_path" name "'Open Kitty in dev toolbox'"
set_gsetting "$custom_schema:$toolbox_path" command "kitty -T 'DEV' toolbox enter dev"
set_gsetting "$custom_schema:$toolbox_path" binding "'<Super><Shift>t'"

# Super+; opens a small floating kitty window attached to a persistent zellij
# session running a Python REPL (see ~/.local/bin/zellij-python). Pressing it
# again re-attaches to the same session rather than starting a fresh REPL.
#
# GNOME has no per-window "floating" mode (everything is floating unless
# tiled), so this just means a small, non-maximized, uniquely-classed window.
# Tiling Shell, below, can be told to leave the kitty-python class alone.
set_gsetting "$custom_schema:$python_path" name "'Floating Python shell'"
set_gsetting "$custom_schema:$python_path" command \
    "kitty --class kitty-python --title 'python3' -o remember_window_size=no -o initial_window_width=100c -o initial_window_height=30c $HOME/.local/bin/zellij-python"
set_gsetting "$custom_schema:$python_path" binding "'<Super>semicolon'"

# Super+b cycles the system power profile (power-saver / balanced /
# performance) via power-profiles-daemon.
set_gsetting "$custom_schema:$power_path" name "'Cycle power profile'"
set_gsetting "$custom_schema:$power_path" command "$HOME/.local/bin/cycle-power-profile"
set_gsetting "$custom_schema:$power_path" binding "'<Super>b'"

# Install and enable Tiling Shell (https://github.com/domferr/tilingshell),
# which adds real tiling layouts on top of GNOME. Downloads the latest release
# from GitHub when the extension is not already present.
#
# NOTE: a newly installed extension only becomes usable after the GNOME Shell
# is restarted -- log out and back in on Wayland.
TILINGSHELL_UUID="tilingshell@ferrarodomenico.com"
TILINGSHELL_REPO="domferr/tilingshell"

install_tilingshell() {
    if ! command -v gnome-extensions >/dev/null 2>&1; then
        echo "tilingshell: gnome-extensions not found; skipping" >&2
        return
    fi

    if gnome-extensions info "$TILINGSHELL_UUID" >/dev/null 2>&1; then
        echo "tilingshell: already installed"
    elif [[ "$DRY_RUN" == true ]]; then
        echo "Would download and install $TILINGSHELL_UUID from $TILINGSHELL_REPO"
        return
    else
        local url tmp asset
        # Releases also carry a legacy "GNOME.42-44." build, so match the
        # asset whose filename is exactly <uuid>.zip (@ is %40 in the URL).
        asset="${TILINGSHELL_UUID/@/%40}.zip"
        url=$(curl -fsSL \
            "https://api.github.com/repos/$TILINGSHELL_REPO/releases/latest" |
            grep -o '"browser_download_url": *"[^"]*\.zip"' |
            cut -d'"' -f4 |
            grep -F "/$asset" | head -n1)

        if [[ -z "$url" ]]; then
            echo "tilingshell: could not find a release asset; skipping" >&2
            return
        fi

        tmp=$(mktemp -d)
        if curl -fsSL -o "$tmp/tilingshell.zip" "$url" &&
            gnome-extensions install --force "$tmp/tilingshell.zip"; then
            echo "tilingshell: installed from $url"
            echo "tilingshell: log out and back in, then re-run this script"
        else
            echo "tilingshell: install failed" >&2
        fi
        rm -rf "$tmp"
        return
    fi

    # Only reachable when the extension is already installed.
    if [[ "$DRY_RUN" == true ]]; then
        echo "Would run: gnome-extensions enable $TILINGSHELL_UUID"
    else
        gnome-extensions enable "$TILINGSHELL_UUID" ||
            echo "tilingshell: enable failed (restart GNOME Shell first)" >&2
    fi
}

install_tilingshell

exit

echo "GNOME configuration:"
gsettings get org.gnome.mutter dynamic-workspaces
gsettings get org.gnome.mutter num-workspaces
gsettings get org.gnome.desktop.wm.keybindings switch-to-workspace-1
gsettings get org.gnome.desktop.wm.keybindings move-to-workspace-1
gsettings get org.gnome.settings-daemon.plugins.media-keys custom-keybindings
gsettings get "$custom_schema:$project_path" binding
gsettings get "$custom_schema:$toolbox_path" binding
gsettings get "$custom_schema:$python_path" binding
gsettings get "$custom_schema:$power_path" binding
gsettings get org.gnome.desktop.interface show-battery-percentage
gnome-extensions info "$TILINGSHELL_UUID" 2>/dev/null | head -n3
