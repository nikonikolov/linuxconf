#!/bin/bash

# Configures KDE Plasma 6 for the current user. Safe to run multiple times.
# Called by configure.sh, but can also be run on its own. It only writes config files, so the applications don't have to
# be installed yet. Best run from a console, i.e. BEFORE starting Plasma with `startw`

if [[ $UID == 0 ]]; then
    echo "Please run this script without sudo:"
    echo "$0 $*"
    exit 1
fi

DIRPATH="$( cd "$( dirname "${BASH_SOURCE[0]}" )" >/dev/null && pwd )"
source $DIRPATH/../common/helpers.sh

if ! command -v kwriteconfig6 > /dev/null; then
  message "$(printf "$(make_red "kwriteconfig6 not found. Is Plasma 6 installed?")")"
  exit 1
fi

CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}"

# ===================== HELPER FUNCTIONS =====================

# Set a KDE config option
setkdeconfig(){
  local FILE="$1"    # $1: config file name in ~/.config, e.g. kwinrc
  local GROUP_PATH="$2" # $2: config group. Separate nested groups with /, e.g. AC/Display
  local KEY="$3"     # $3: name of the option
  local VALUE="$4"   # $4: value of the option
  local GROUP_LIST GROUP_ARGS=() GROUP

  IFS="/" read -ra GROUP_LIST <<< "$GROUP_PATH"
  for GROUP in "${GROUP_LIST[@]}"; do
    GROUP_ARGS+=(--group "$GROUP")
  done
  kwriteconfig6 --notify --file "$FILE" "${GROUP_ARGS[@]}" --key "$KEY" "$VALUE"
}

# Set a shortcut for launching an application
setlaunchshortcut(){
  local DESKTOP_FILE="$1"  # $1: name of the .desktop file, e.g. firefox.desktop
  local SHORTCUT="$2"      # $2: e.g. Meta+F

  kwriteconfig6 --file kglobalshortcutsrc --group services --group "$DESKTOP_FILE" --key _launch "$SHORTCUT"
}

# Set the shortcut(s) for a KDE action.
# Syntax in kglobalshortcutsrc: <id>=<active-shortcuts>,<default-shortcuts>,<name>. Multiple shortcuts are separated
# by a tab. All fields are given explicitly, so this also works before kglobalshortcutsrc is created by Plasma
setglobalshortcut(){
  local GROUP="$1"     # $1: component, e.g. kwin
  local ID="$2"        # $2: action id, e.g. "Window Close"
  local ACTIVE="$3"    # $3: shortcuts to use. Separate multiple with \t. "none" to disable
  local DEFAULT="$4"   # $4: KDE default shortcuts. Separate multiple with \t
  local NAME="${5:-$ID}"  # $5: name displayed in System Settings. Same as the id if not given

  kwriteconfig6 --file kglobalshortcutsrc --group "$GROUP" --key "$ID" "$(printf '%b,%b,%s' "$ACTIVE" "$DEFAULT" "$NAME")"
}


# ------------------------ Night Light ------------------------
# Replaces redshift. Switches at sunset/sunrise (the default mode). --notify applies the change to the running session
message "Configuring Night Light"
kwriteconfig6 --notify --file kwinrc --group NightColor --key DayTemperature 4500
kwriteconfig6 --notify --file kwinrc --group NightColor --key NightTemperature 3000
kwriteconfig6 --notify --file kwinrc --group NightColor --key Active --type bool true


# ------------------------ Virtual desktops ------------------------
message "Configuring virtual desktops"
setkdeconfig kwinrc "Desktops" Number 16
setkdeconfig kwinrc "Desktops" Rows 4


# ------------------------ Keyboard layout ------------------------
message "Configuring keyboard layout"
# US and Bulgarian phonetic. Switch with Alt+Shift
setkdeconfig kxkbrc "Layout" Use true
setkdeconfig kxkbrc "Layout" LayoutList "us,bg"
setkdeconfig kxkbrc "Layout" VariantList ",phonetic"
setkdeconfig kxkbrc "Layout" DisplayNames "US,BG"
setkdeconfig kxkbrc "Layout" ResetOldOptions true
setkdeconfig kxkbrc "Layout" Options "terminate:ctrl_alt_bksp,grp:alt_shift_toggle"


# ------------------------ Touchpad ------------------------
message "Configuring touchpad"
# Specific to the XPS 15 9530 touchpad (<vendor-id>/<product-id>/<name>). Ignored on other machines
setkdeconfig kcminputrc "Libinput/1267/12970/VEN_04F3:00 04F3:32AA Touchpad" PointerAcceleration 0.100


# ------------------------ Power management ------------------------
message "Configuring power management"
setkdeconfig powerdevilrc "AC/Display" DimDisplayIdleTimeoutSec 600
setkdeconfig powerdevilrc "AC/Display" TurnOffDisplayIdleTimeoutSec 1800
setkdeconfig powerdevilrc "AC/Display" UseProfileSpecificDisplayBrightness true
setkdeconfig powerdevilrc "AC/Display" DisplayBrightness 5
setkdeconfig powerdevilrc "AC/Keyboard" UseProfileSpecificKeyboardBrightness true
setkdeconfig powerdevilrc "AC/SuspendAndShutdown" AutoSuspendAction 0  # Never suspend when idle
setkdeconfig powerdevilrc "AC/SuspendAndShutdown" InhibitLidActionWhenExternalMonitorPresent false
setkdeconfig powerdevilrc "Battery/Display" UseProfileSpecificDisplayBrightness true
setkdeconfig powerdevilrc "Battery/Display" DisplayBrightness 5
setkdeconfig powerdevilrc "Battery/SuspendAndShutdown" AutoSuspendIdleTimeoutSec 480
setkdeconfig powerdevilrc "Battery/SuspendAndShutdown" InhibitLidActionWhenExternalMonitorPresent false
setkdeconfig powerdevilrc "LowBattery/Display" DisplayBrightness 3
setkdeconfig powerdevilrc "LowBattery/SuspendAndShutdown" InhibitLidActionWhenExternalMonitorPresent false
setkdeconfig powerdevilrc "BatteryManagement" BatteryLowLevel 15
setkdeconfig powerdevilrc "BatteryManagement" BatteryCriticalLevel 15
setkdeconfig powerdevilrc "BatteryManagement" BatteryCriticalAction 1


# ------------------------ Lock screen ------------------------
message "Configuring lock screen"
setkdeconfig kscreenlockerrc "Daemon" Timeout 30  # Minutes
# The image is not in this repo
LOCK_IMAGE="$HOME/Pictures/lock-2.jpg"
if [ -f "$LOCK_IMAGE" ]; then
  setkdeconfig kscreenlockerrc "Greeter/Wallpaper/org.kde.image/General" Image "$LOCK_IMAGE"
  setkdeconfig kscreenlockerrc "Greeter/Wallpaper/org.kde.image/General" PreviewImage "$LOCK_IMAGE"
else
  echo "[WARNING]: $LOCK_IMAGE does not exist. Using the default lock screen image"
fi


# ------------------------ Keyboard shortcuts ------------------------
message "Configuring keyboard shortcuts"

# Make a backup to make sure you don't mess up something very badly
if [ -f "$CONFIG_DIR/kglobalshortcutsrc" ]; then
  cp "$CONFIG_DIR/kglobalshortcutsrc" "$CONFIG_DIR/kglobalshortcutsrc.backup-$(date +%Y%m%d-%H%M%S)"
fi

# Disable KDE defaults which conflict with the application shortcuts below
setglobalshortcut kwin "Grid View" "none" "Meta+G" "Toggle Grid View"
setglobalshortcut kwin "Show Desktop" "none" "Meta+D" "Peek at Desktop"
setglobalshortcut plasmashell "show-on-mouse-pos" "none" "Meta+V" "Show Clipboard Items at Mouse Position"
setglobalshortcut org_kde_powerdevil "powerProfile" "Battery" "Battery\tMeta+B" "Switch Power Profile"
# Default is Meta+Shift+R and Meta+R
kwriteconfig6 --file kglobalshortcutsrc --group services --group org.kde.spectacle.desktop --key RecordRegion "Meta+Shift+R"

# Launching applications
setlaunchshortcut chromium.desktop "Meta+G"
setlaunchshortcut firefox.desktop "Meta+F"
setlaunchshortcut org.kde.dolphin.desktop "Meta+D"
setlaunchshortcut org.kde.plasma.emojier.desktop "Meta+E"
setlaunchshortcut spotify-client.desktop "Meta+S"
setlaunchshortcut sublime_text.desktop "Meta+B"
setlaunchshortcut telegram.desktop "Meta+R"
setlaunchshortcut vscode-bin.desktop "Meta+V"
setlaunchshortcut zotero.desktop "Meta+Z"

# Switching desktops
setglobalshortcut kwin "Switch One Desktop Down" "Alt+Down\tMeta+Ctrl+Down" "Meta+Ctrl+Down"
setglobalshortcut kwin "Switch One Desktop Up" "Alt+Up\tMeta+Ctrl+Up" "Meta+Ctrl+Up"
setglobalshortcut kwin "Switch One Desktop to the Left" "Alt+Left\tMeta+Ctrl+Left" "Meta+Ctrl+Left"
setglobalshortcut kwin "Switch One Desktop to the Right" "Alt+Right\tMeta+Ctrl+Right" "Meta+Ctrl+Right"

# Moving windows to desktops
setglobalshortcut kwin "Window One Desktop Down" "Ctrl+Alt+Down\tMeta+Ctrl+Shift+Down" "Meta+Ctrl+Shift+Down"
setglobalshortcut kwin "Window One Desktop Up" "Ctrl+Alt+Up\tMeta+Ctrl+Shift+Up" "Meta+Ctrl+Shift+Up"
setglobalshortcut kwin "Window One Desktop to the Left" "Ctrl+Alt+Left\tMeta+Ctrl+Shift+Left" "Meta+Ctrl+Shift+Left"
setglobalshortcut kwin "Window One Desktop to the Right" "Ctrl+Alt+Right\tMeta+Ctrl+Shift+Right" "Meta+Ctrl+Shift+Right"

# Window behavior
setglobalshortcut kwin "Window Close" "Ctrl+Q\tAlt+F4" "Alt+F4" "Close Window"
setglobalshortcut kwin "Window Maximize" "Ctrl+G\tMeta+PgUp" "Meta+PgUp" "Maximize Window"
# Notifications
setglobalshortcut plasmashell "toggle do not disturb" "Meta+N" "none" "Toggle do not disturb"


# On Wayland, shortcuts are handled by KWin itself, which only reads the file on startup
if pgrep -x kwin_wayland > /dev/null; then
  message "$(printf "$(make_yellow "Plasma is running. Log out and back in to apply all settings. Don't edit shortcuts in System Settings before that, or the changes might be overwritten")")"
fi


# TODO: themes
