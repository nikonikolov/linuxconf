#!/bin/bash

# MAKE SURE TO FIRST ALLOW SUDO AND CONNECT TO THE INTERNET !!!

# ===================== CONFIRM READY =====================
echo -n "DID YOU ENABLE SUDO AND CONNECT TO THE INTERNET [y/n]?"
read ready
if [ "$ready" != "y" ]; then
  echo "Exiting"
  exit 0
else
  echo "Continuing execution"
fi

if [[ $UID == 0 ]]; then
    echo "Make sure not to run this script with sudo!"
    exit 1
fi

# ===================== CONFIRM READY =====================

DIRPATH="$( cd "$( dirname "${BASH_SOURCE[0]}" )" >/dev/null && pwd )"
source $DIRPATH/../common/helpers.sh

# Determine the directory where configs are stored
SLACK_HARDWARE_BACKUP_DIR="$DIRPATH/configs/$HARDWARE_ID"
if [ ! -d $SLACK_HARDWARE_BACKUP_DIR ]; then
  SLACK_HARDWARE_BACKUP_DIR="$DIRPATH/configs/$MAIN_HARDWARE_ID"
fi


mkdir -p ~/bin

# Prompt for the sudo password once
sudo -v || exit 1

# ------------------------ quotes ------------------------
message "Removing Quotes"
if [  -f /etc/profile.d/bsd-games-login-fortune.sh ]; then
  sudo chmod -x /etc/profile.d/bsd-games-login-fortune.sh
fi


# ------------------------ groups ------------------------
message "Adding to power group"
# sudo usermod -aG power niko
sudo usermod -aG power $USER


# ------------------------ git ------------------------
message "Configuring git"
git config --global user.name "nikonikolov"
git config --global user.email "niko.b.nikolov@gmail.com"
git config --global core.editor "nvim -w"


# ------------------------ bashrc and bash_profile ------------------------

message "Configuring .bashrc"
cp $SLACK_HARDWARE_BACKUP_DIR/bash_profile.txt ~/.bash_profile
cp $SLACK_HARDWARE_BACKUP_DIR/bashrc.txt ~/.bashrc

source ~/.bash_profile


# ------------------------ konsole profiles ------------------------
message "Configuring konsole profiles"

mkdir -p $HOME/.local/share/konsole/
for FILE in $HOME/.local/share/konsole/*
do
  [ -e "$FILE" ] || continue
  mv $FILE "$FILE.original"
done
cp $SLACK_HARDWARE_BACKUP_DIR/konsole/* $HOME/.local/share/konsole/


# ------------------------ tmux ------------------------
configure_tmux $SLACK_HARDWARE_BACKUP_DIR


# ------------------------ autostart programs ------------------------
message "Configuring autostart programs"

mkdir -p $HOME/.config/autostart/
cp $SLACK_HARDWARE_BACKUP_DIR/autostart/* $HOME/.config/autostart/


# ------------------------ vim ------------------------
# This is deprecated in favor of neovim which needs to be installed and is done in install.sh
# configure_vim $SLACK_HARDWARE_BACKUP_DIR
# sudo ln -s "/home/$USER/.vimrc" /root/.vimrc
# sudo ln -s "/home/$USER/.vim" /root/.vim
# sudo ln -s /home/niko/.vimrc /root/.vimrc
# sudo ln -s /home/niko/.vim /root/.vim


# ------------------------ swappiness ------------------------
message "Setting swappiness"
# Applied on every boot by /etc/rc.d/rc.S
echo "vm.swappiness=10" | sudo tee /etc/sysctl.d/99-swappiness.conf > /dev/null
sudo sysctl -p /etc/sysctl.d/99-swappiness.conf


# ------------------------ nvidia ------------------------
message "Adding nvidia control script"
# Add the nvidia control script so that bashrc finds it
cp $SLACK_HARDWARE_BACKUP_DIR/nvidia_control.sh ~/bin/nvidia_control.sh
chmod +x ~/bin/nvidia_control.sh


# ------------------------ startw ------------------------
message "Adding startw command"
# Start a KDE Plasma Wayland session from the console with `startw`. ~/bin is added to PATH in bashrc
ln -sfn /usr/bin/startkwayland ~/bin/startw


# ------------------------ KDE ------------------------
# Night Light, desktops, keyboard layout, touchpad, power management, lock screen and keyboard shortcuts
$DIRPATH/configure_kde.sh


# ======================== !! NOTE !! ========================
# It is a bad idea to copy your backups of slackpkg blacklist since you might overwrite system files.
# Copying rc.local, rc.local_shutdown, etc. is OK since these are user-specific files
# ======================== !! NOTE !! ========================


# ------------------------ slackpkg blacklist ------------------------
message "Blacklisting packages in slackpkg"

sudo tee -a /etc/slackpkg/blacklist > /dev/null <<EOT

# Blacklist trustable sources:
[0-9]+_bbsb
# [0-9]+_SBo
# [0-9]+alien
# [0-9]+compat32

# Blacklist all xfce packages
xfce
# Blacklist all games in y/
bsd-games
nethack

# Make sure that nouveau driver is not automatically updated because this will overwrite the nvidia libraries
xf86-video-nouveau
# Blacklist specific packages
google-chrome
EOT

message "Greylisting packages in slackpkg"

sudo tee -a /etc/slackpkg/greylist > /dev/null <<EOT

# Make sure installed SBo packages show on upgrade (will be deselected):
[0-9]+_SBo
EOT


# ------------------------ slackpkg mirror ------------------------
message "Configuring slackpkg mirrors"

LINE_NUM=$(sudo grep -n '# file://path/to/some/directory/' /etc/slackpkg/mirrors | cut -d: -f 1)
sudo sed -i "$LINE_NUM a file://home/$USER/SlackWare/mirrors/slackware64-current/" /etc/slackpkg/mirrors
# sudo sed -i "$LINE_NUM a file://home/niko/SlackWare/mirrors/slackware64-current/" /etc/slackpkg/mirrors


# ------------------------ aleinbob scripts for mirroring slackware sources ------------------------
message "Configuring alienbob mirror scripts"

mkdir -p $HOME/SlackWare/mirrors
cp $SLACK_HARDWARE_BACKUP_DIR/mirror-slackware-current.conf $HOME/SlackWare/mirrors/
cp $SLACK_HARDWARE_BACKUP_DIR/mirror-slackware-current.exclude $HOME/SlackWare/mirrors/
cp $SLACK_HARDWARE_BACKUP_DIR/mirror-slackware-current.sh $HOME/SlackWare/mirrors/


# ------------------------ rc.local ------------------------
message "Configuring /etc/rc.d/rc.local"
sudo cp $SLACK_HARDWARE_BACKUP_DIR/rc.local /etc/rc.d/rc.local
sudo chmod +x /etc/rc.d/rc.local


# ------------------------ rc.local_shutdown ------------------------
message "Configuring /etc/rc.d/rc.local_shutdown"
sudo cp $SLACK_HARDWARE_BACKUP_DIR/rc.local_shutdown /etc/rc.d/rc.local_shutdown
sudo chmod +x /etc/rc.d/rc.local_shutdown


# ------------------------ rc.modules.local ------------------------
message "Configuring /etc/rc.d/rc.modules.local"
sudo cp $SLACK_HARDWARE_BACKUP_DIR/rc.modules.local /etc/rc.d/rc.modules.local
sudo chmod +x /etc/rc.d/rc.modules.local


# ------------------------ elogind sleep hook ------------------------
sudo mkdir -p /etc/elogind/system-sleep
sudo cp $SLACK_HARDWARE_BACKUP_DIR/elogind_network_hook.sh /etc/elogind/system-sleep/network_hook.sh
sudo chmod +x /etc/elogind/system-sleep/network_hook.sh


# ------------------------ DHCP ------------------------
message "Setting DHCP client"
sudo sed -i '/dhcp=dhcpcd/c\#dhcp=dhcpcd' /etc/NetworkManager/conf.d/00-dhcp-client.conf
sudo sed -i '/dhcp=dhclient/c\dhcp=dhclient' /etc/NetworkManager/conf.d/00-dhcp-client.conf


# ------------------------ Pipewire ------------------------
message "Configuring pipewire. Remember to reboot for changes to take effect"
sudo pipewire-enable.sh
# # Enable the pipewire autostart configuration files
# sudo mv /etc/xdg/autostart/pipewire-pulse.desktop.sample /etc/xdg/autostart/pipewire-pulse.desktop
# sudo mv /etc/xdg/autostart/pipewire.desktop.sample /etc/xdg/autostart/pipewire.desktop
# sudo mv /etc/xdg/autostart/wireplumber.desktop.sample /etc/xdg/autostart/wireplumber.desktop
# # sudo mv /etc/xdg/autostart/pipewire-media-session.desktop.sample /etc/xdg/autostart/pipewire-media-session.desktop
# # Disable pulseaudio autostart configuration file
# sudo mv /etc/xdg/autostart/pulseaudio.desktop /etc/xdg/autostart/pulseaudio.desktop.sample
# # Disable pulseaudio
# # sudo sed -i '/autospawn = yes/c\autospawn = no' /etc/pulse/client.conf
# sudo sed -i "s/autospawn = yes/autospawn = no/g" /etc/pulse/client.conf
# sudo sed -i "s/allow-autospawn-for-root = yes/allow-autospawn-for-root = no/g" /etc/pulse/client.conf

# ------------------------ CPU ------------------------

message "Checking CPU driver configuration"
DRIVER=$(cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_driver 2>/dev/null)
STATUS=$(cat /sys/devices/system/cpu/intel_pstate/status 2>/dev/null)

if [ "$DRIVER" != "intel_pstate" ] || [ "$STATUS" != "active" ]; then
  message $(make_red "System not configured to use intel_pstate driver. Make sure to enable Intel Speed Shift Technology in your BIOS settings. Look under Power Management or Performance settings.")
else
  message "intel_pstate operating correctly. SUCCESS"
fi

# NOTE: The following two CPU settings expected to be set via /etc/rc.d/rc.local
# cat /sys/devices/system/cpu/intel_pstate/status  # Expected: active
# cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_driver  # Expected: intel_pstate

# ------------------------ HARDWARE-SPECIFIC POWER SAVING ------------------------

message "Configuring hardware-specific power saving"

# These settings depend on what the hardware supports, e.g. forcing PCIe power saving can cause lockups on machines
# which don't support it properly. Each one is applied only if its config file exists in the directory of THIS
# hardware. They are never taken from the main hardware as a fallback. See "Power
# saving" in README.md
POWER_CONFIG_DIR="$DIRPATH/configs/$HARDWARE_ID"

# PCIe power saving kernel boot parameters
# Don't add these to /etc/default/grub - they would be lost when the file is replaced on a grub upgrade
if [ -f "$POWER_CONFIG_DIR/grub-pcie-aspm.cfg" ]; then
  sudo mkdir -p /etc/default/grub.d
  sudo cp "$POWER_CONFIG_DIR/grub-pcie-aspm.cfg" /etc/default/grub.d/pcie-aspm.cfg
  sudo grub-mkconfig -o /boot/grub/grub.cfg
  # The policy differs between machines, so take the expected parameters from the config file
  PCIE_PARAMS=$(grep -o 'pcie_aspm=force pcie_aspm.policy=[a-z]*' "$POWER_CONFIG_DIR/grub-pcie-aspm.cfg" | head -n 1)
  if [ -n "$PCIE_PARAMS" ] && sudo grep -q "$PCIE_PARAMS" /boot/grub/grub.cfg; then
    message "PCIe power saving kernel boot parameters configured ($PCIE_PARAMS). SUCCESS"
  else
    message "$(printf "$(make_red "PCIe power saving kernel boot parameters missing from /boot/grub/grub.cfg. Fix manually")")"
  fi
else
  message "Skipping PCIe power saving: not configured for $HARDWARE_ID"
fi

# nvidia: don't load the driver on boot. It is loaded on demand, e.g. by CUDA
[ -f "$POWER_CONFIG_DIR/nvidia-blacklist.conf" ] && sudo cp "$POWER_CONFIG_DIR/nvidia-blacklist.conf" /etc/modprobe.d/nvidia-blacklist.conf
# nvidia: enable PCI runtime power management for the GPU, so that it is powered off when no driver uses it
[ -f "$POWER_CONFIG_DIR/80-nvidia-pm.rules" ] && sudo cp "$POWER_CONFIG_DIR/80-nvidia-pm.rules" /etc/udev/rules.d/80-nvidia-pm.rules
# nvidia: turn the GPU off when idle while the driver is loaded and allow it to sleep during suspend. Requires a GPU
# with runtime D3 support
[ -f "$POWER_CONFIG_DIR/nvidia-pm.conf" ] && sudo cp "$POWER_CONFIG_DIR/nvidia-pm.conf" /etc/modprobe.d/nvidia-pm.conf

# Power down the audio codec when nothing is playing
[ -f "$POWER_CONFIG_DIR/snd-hda-intel.conf" ] && sudo cp "$POWER_CONFIG_DIR/snd-hda-intel.conf" /etc/modprobe.d/snd-hda-intel.conf

# Let idle PCI devices suspend
[ -f "$POWER_CONFIG_DIR/80-pci-pm.rules" ] && sudo cp "$POWER_CONFIG_DIR/80-pci-pm.rules" /etc/udev/rules.d/80-pci-pm.rules

# Dell thermal mode (fan curve and power limits). The firmware remembers it across reboots
if [ -f "$POWER_CONFIG_DIR/platform_profile" ] && [ -e /sys/firmware/acpi/platform_profile ]; then
  cat "$POWER_CONFIG_DIR/platform_profile" | sudo tee /sys/firmware/acpi/platform_profile > /dev/null
fi

# ------------------------ PSR POWER SAVING ------------------------

if [ -f $SLACK_HARDWARE_BACKUP_DIR/i915.conf ]; then
  message "Configuring PSR power saving via /etc/modprobe.d/i915.conf"
  sudo cp $SLACK_HARDWARE_BACKUP_DIR/i915.conf /etc/modprobe.d/i915.conf
else
  message "Skipping PSR power saving: not configured for $HARDWARE_ID"
fi

# ------------------------ WI-FI POWER SAVING ------------------------

if [ -f $SLACK_HARDWARE_BACKUP_DIR/iwlwifi.conf ]; then
  message "Configuring Wi-Fi power saving via /etc/modprobe.d/iwlwifi.conf"
  sudo cp $SLACK_HARDWARE_BACKUP_DIR/iwlwifi.conf /etc/modprobe.d/iwlwifi.conf
else
  message "Skipping Wi-Fi power saving: not configured for $HARDWARE_ID"
fi


# ===============================================
# ===================== OLD =====================
# ===============================================

# message "Configuring mutt"
# mkdir -p ~/.mutt
# cp $SLACK_HARDWARE_BACKUP_DIR/mutt.txt ~/.mutt/muttrc

# message "Enabling Network Manager"
# sudo chmod +x /etc/rc.d/rc.networkmanager
# sudo /etc/rc.d/rc.networkmanager restart

# message "Disabling inet1"
# sudo chmod -x /etc/rc.d/rc.inet1
