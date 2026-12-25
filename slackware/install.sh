#!/bin/bash

# ======================== !! NOTE !! ========================
# Rule of thumb is to always recompile SBo packages. This is the principle of Slackware.
# If you use a binary, you might easily miss important dependencies.
# Packages which you normally use from alien, such as chromium, vlc are OK to come in binary
# ======================== !! NOTE !! ========================

if [[ $UID == 0 ]]; then
    echo "Make sure not to run this script with sudo!"
    exit 1
fi

# ===================== CONFIRM READY =====================
echo -n "DID YOU ENABLE SUDO AND CONNECT TO THE INTERNET [y/n]?"
read ready
if [ "$ready" != "y" ]; then
  echo "Exiting"
  exit 0
else
  echo "Continuing execution"
fi
# ===================== HELPER VARIABLES =====================

DIRPATH="$( cd "$( dirname "${BASH_SOURCE[0]}" )" >/dev/null && pwd )"
source $DIRPATH/../common/helpers.sh

SLACK_PKG_DIR="$DIRPATH/packages"

# Determine the directory where configs are stored
SLACK_HARDWARE_BACKUP_DIR="$DIRPATH/configs/$HARDWARE_ID"
if [ ! -d $SLACK_HARDWARE_BACKUP_DIR ]; then
  SLACK_HARDWARE_BACKUP_DIR="$DIRPATH/configs/$MAIN_HARDWARE_ID"
fi

SLACKWARE_VERSION=15.0

# ===================== HELPER FUNCTIONS =====================

installfromsource(){
  local PACKAGE_NAME="$1"
  local PACKAGE_SLACKBUILD_DIR="${2:-$SLACK_PKG_DIR/$PACKAGE_NAME}"

  installstart "$PACKAGE_NAME"
  if [ -d $PACKAGE_SLACKBUILD_DIR ]; then
    cd $PACKAGE_SLACKBUILD_DIR
    # Parse the .info file and download the source
    local PACKAGE_SOURCE_URL=$(grep -oP 'DOWNLOAD_x86_64="\K[^"]+' $PACKAGE_NAME.info)
    # Some packages have the same source for 32 and 64 bit and only DOWNLOAD is present
    if [ -z "$PACKAGE_SOURCE_URL" ]; then
      local PACKAGE_SOURCE_URL=$(grep -oP 'DOWNLOAD="\K[^"]+' $PACKAGE_NAME.info)
    fi
    wget $PACKAGE_SOURCE_URL
    # Compile
    sudo ./$PACKAGE_NAME.SlackBuild
    sudo installpkg /tmp/$PACKAGE_NAME-*.tgz
    installend $PACKAGE_NAME
  else 
    MESSAGE="[ERROR]: $PACKAGE_NAME not found in $PACKAGE_SLACKBUILD_DIR. Continuing without installing $PACKAGE_NAME"
    printf "$(make_yellow "\n$MESSAGE\n")"
    printf "Press any key to continue\n"
    read -n 1 -s -r
  fi
}

installbinary(){
  local PACKAGE_NAME="$1"
  local PACKAGE_BINARY_PATH="$2"
  installstart "$PACKAGE_NAME"
  pkg=$SLACK_PKG_DIR/$PACKAGE_BINARY_PATH
  if [ -f $pkg ]; then
    sudo installpkg $pkg
    installend "$PACKAGE_NAME"
  else 
    message "[ERROR]: $PACKAGE_NAME not available. Continuing without installing $PACKAGE_NAME"
  fi
}

installsbo(){
  local PACKAGE="$1"
  local MESSAGE="$2"
  installstart $PACKAGE
  if [ ! -z "$MESSAGE" ]; then
    printf "$(make_yellow "\n$MESSAGE\n")"
    printf "Press any key to continue\n"
    read -n 1 -s -r
  fi
  sudo sboinstall -j7 $PACKAGE
  if [ $? != 0 ]; then
    printf "$(make_red "\nPackage $PACKAGE did NOT install successfully\n")"
    printf "Press any key to continue\n"
    read -n 1 -s -r
  else
    installend $PACKAGE
  fi
}

# Install the customized .desktop file of a program (e.g. with custom launch command and flags) for the current user.
# Files in ~/.local/share/applications take precedence over /usr/share/applications and survive package upgrades
installdesktopfile(){
  local DESKTOP_FILE="$1"    # $1: name of the .desktop file, e.g. vlc.desktop
  local USER_DIR="$HOME/.local/share/applications"

  mkdir -p "$USER_DIR"
  safecp "$SLACK_HARDWARE_BACKUP_DIR/applications/$DESKTOP_FILE" "$USER_DIR/$DESKTOP_FILE"
  update-desktop-database "$USER_DIR"
}


# ===================== PROMPT FOR SUDO PASSWORD =====================
# Prompt for the sudo password once
sudo -v || exit 1


# ===================== INSTALLING PACKAGES =====================

# ------------------------ slackpkgplus ------------------------
message "Installing slackpkg+"

BASE_URL="https://slackware.nl/slackpkgplus15/pkg/"
LATEST_PKG=$(curl -s "$BASE_URL" | grep -oP 'slackpkg\+-[0-9][^"]+\.txz' | sort -V | tail -n 1)
wget "${BASE_URL}${LATEST_PKG}"
mv slackpkg+*.txz $SLACK_PKG_DIR
sudo installpkg $SLACK_PKG_DIR/slackpkg+*.txz
sudo cp $SLACK_HARDWARE_BACKUP_DIR/slackpkgplus.conf /etc/slackpkg/slackpkgplus.conf
sudo slackpkg update gpg
sudo slackpkg update


# ------------------------ sbotools ------------------------
message "Installing sbotools"
cd $SLACK_PKG_DIR
if [ -d $SLACK_PKG_DIR/slackbuilds ]; then
  cd $SLACK_PKG_DIR/slackbuilds
  git pull
else
  cd $SLACK_PKG_DIR
  git clone git://git.slackbuilds.org/slackbuilds.git
fi
cd -
installfromsource "sbotools" "$SLACK_PKG_DIR/slackbuilds/system/sbotools/"
sudo sboconfig --slackware-version $SLACKWARE_VERSION
sudo sbocheck



# ------------------------ sublime ------------------------
installsbo "sublime_text"
sudo ln -s /usr/bin/sublime_text /usr/bin/sublime
# Configure keyboard shortcuts and extensions for user
configure_sublime $SLACK_HARDWARE_BACKUP_DIR


# ------------------------ neovim ------------------------
installsbo "neovim"
configure_neovim $SLACK_HARDWARE_BACKUP_DIR


# ------------------------ avahi ------------------------
# NOTE: avahi is now part of official slackware64
# Needed for geoclue2
# groupadd -g 214 avahi
# useradd -u 214 -g 214 -c "Avahi User" -d /dev/null -s /bin/false avahi
# installsbo "avahi"
# /etc/rc.d/rc.avahidaemon start


# ------------------------ geoclue2 ------------------------
# Needed for redshift automatic location. Must be installed BEFORE redshift
# TODO: Make sure you get geoclue at least 2.7.2 and your latest geoclue config
# installsbo "geoclue2" "NOTE: Make sure to pass AVAHI=yes"
# TODO: Installing from source requires passing AVAHI=yes - not yet supported in the function
installfromsource "geoclue2" "$SLACK_PKG_DIR/slackbuilds/system/sbotools/"

# Recover geoclue.conf
if [ -f /etc/geoclue/geoclue.conf ]; then
  printf "$(make_yellow "/nWARN: /etc/geoclue/geoclue.conf exists. ")"
  printf "$(make_yellow "Copying config file to /etc/geoclue/geoclue.conf.new. Make sure to resolve conflicts manually\n")"
  printf "Press any key to continue\n"
  read -n 1 -s -r
  sudo cp $SLACK_HARDWARE_BACKUP_DIR/geoclue.conf /etc/geoclue/geoclue.conf.new
else
  sudo cp $SLACK_HARDWARE_BACKUP_DIR/geoclue.conf /etc/geoclue/geoclue.conf
fi

# ------------------------ redshift ------------------------
# Redshift deprecated - doesn't work on Wayland. Use KDE built-in nightlight
# installsbo "redshift"
# sudo cp $SLACK_HARDWARE_BACKUP_DIR/redshift.conf /home/$USER/.config/
# redshift &


# ------------------------ chromium ------------------------
sudo slackpkg install chromium
# Set up keys to enable chromium syncing with the cloud
sudo cp $SLACK_HARDWARE_BACKUP_DIR/01-apikeys.conf /etc/chromium/01-apikeys.conf
installdesktopfile "chromium.desktop"  # Run natively on Wayland, with video acceleration on the Intel GPU


# ------------------------ bash-completion ------------------------
installstart "bash-completion"
sudo slackpkg install bash-completion
installend "bash-completion"
wget https://raw.githubusercontent.com/git/git/master/contrib/completion/git-completion.bash
sudo mv git-completion.bash /usr/share/bash-completion/completions/git


# ------------------------ VPN packages ------------------------
installsbo "pptp"
installsbo "NetworkManager-pptp"
#
installsbo "NetworkManager-l2tp"
installsbo "xl2tpd"
# installfromsource "xl2tpd"
installsbo "strongswan"
#
# installsbo "NetworkManager-openvpn"  # Part of slackware64
#
# openresolv needed for ProtonVPN, but is now part of official Slackware
# installsbo "openresolv" "NOTE: Make sure to pass OPENVPN=yes"


# ------------------------ MasterPDFEditor ------------------------
installsbo "MasterPDFEditor"


# ------------------------ i8kutils ------------------------
# installsbo "i8kutils"  # No longer needed


# ------------------------ telegram ------------------------
installsbo "telegram"


# ------------------------ spotify ------------------------
installsbo "spotify"
installdesktopfile "spotify-client.desktop"  # Run without GPU acceleration


# ------------------------ plex ------------------------
installsbo "plexmediaserver" "NOTE: Make sure to add the plex user and group when prompted by SBo"
sudo chmod +x /etc/rc.d/rc.plexmediaserver

# ------------------------ VS Code ------------------------

installsbo vscode-bin

# Configure .desktop file for opening urls. If it stops working, check the latest version in vscode .deb package
sudo tee -a $HOME/Downloads/code-url-handler.desktop > /dev/null <<EOT
[Desktop Entry]
Name=Visual Studio Code - URL Handler
Comment=Code Editing. Redefined.
GenericName=Text Editor
Exec=/usr/bin/code --open-url %U
Icon=/usr/share/icons/hicolor/1024x1024/apps/code.png
Type=Application
NoDisplay=true
StartupNotify=true
Categories=Utility;TextEditor;Development;IDE;
MimeType=x-scheme-handler/vscode;
Keywords=vscode;
EOT
desktop-file-install --dir=$HOME/.local/share/applications $HOME/Downloads/code-url-handler.desktop
update-desktop-database ~/.local/share/applications
if [ ! -f $HOME/Downloads/code-url-handler.desktop ]; then
  echo
  printf "$(make_yellow "Run the following commands as normal user in a separate terminal:\n\n")"
  echo "desktop-file-install --dir=$HOME/.local/share/applications $HOME/Downloads/code-url-handler.desktop"
  echo "update-desktop-database ~/.local/share/applications"
  printf "\nPress any key when done and ready to continue\n"
  read -n 1 -s -r
fi
rm -f $HOME/Downloads/code-url-handler.desktop

# ------------------------ jdk ------------------------

# These are for Java 8. There is Java 11 now, which is more widely used. They can't exist together
# slackpkg install openjdk
# slackpkg install openjre


# ------------------------ mendeleydesktop ------------------------
# installfromsource "mendeleydesktop"
# installsbo "mendeleydesktop"


# ------------------------ dropbox ------------------------
# slackpkg install dropbox-client
# Alienbob hasn't updated dropbox-client in ages. Use his scripts and a much newer version
# TODO: Update version in the source or look into installing from source
# https://slackbuilds.org/repository/15.0/network/dropbox/
# https://github.com/dropbox/nautilus-dropbox
installfromsource "dropbox-client"


# ------------------------ vlc ------------------------
sudo slackpkg install vlc
# sudo slackpkg install npapi-vlc
# Create the config if it doesn't exist. Just starting VLC doesn't create it, so --reset-config is needed
[ -f $HOME/.config/vlc/vlcrc ] || vlc -I dummy --reset-config vlc://quit
# Configure keyboard shortcuts: Left/Right to jump 10 seconds
sed -i 's/^#\?key-jump-short=.*/key-jump-short=Left/' $HOME/.config/vlc/vlcrc
sed -i 's/^#\?key-jump+short=.*/key-jump+short=Right/' $HOME/.config/vlc/vlcrc
installdesktopfile "vlc.desktop"  # Run with video acceleration on the Intel GPU


# ------------------------ VNC ------------------------
sudo slackpkg install fltk  # Needed for tigervnc to work
sudo slackpkg install tigervnc


# ------------------------ FFMPEG ------------------------
# Update ffmpeg to alienbob's version as it's compiled with x264 and x265 support
# Preference already configured in slackpkgplus.conf
sudo slackpkg upgrade ffmpeg
installsbo "x265"


# ------------------------ libreoffice ------------------------
sudo slackpkg install openjdk11  # jdk and jre are in the same package
sudo slackpkg install libreoffice
# This might be incomplete. Might need boost-compat and icu4c-compat as well as `export MESA_LOADER_DRIVER_OVERRIDE=i915`
# Check your Slackware.md notes and the latest announcements from alien


# ------------------------ emoji ------------------------
installsbo "noto-emoji"  # Needed for emoji to show up properly in KDE emoji selector


# ------------------------ common packages ------------------------
installsbo "FontAwesome"
installsbo "git-lfs"
installsbo "hplip-plugin"
installsbo "nvme-cli"
installsbo "teamviewer"
installsbo "texlive-extra"
installsbo "texlive-fonts"
installsbo "unrar"
installsbo "zoom-linux"
installsbo "deb2tgz"
installsbo "lsb-release"


# ------------------------ python packages ------------------------
sudo pip3 install -U ipython
sudo pip3 install -U matplotlib
sudo pip3 install -U numpy
sudo pip3 install -U youtube-dl
sudo pip3 install -U virtualenv
sudo pip3 install -U ipdb
# Make sure to install cv2 with -no-binary option so it uses the system opencv library. Otherwise, there's a conflict
# in the libraries and you get errors displaying any images. This would probably have to be updated every time you
# update the system opencv
sudo pip3 install -U --no-binary opencv-python opencv-python


# ------------------------ docker ------------------------
installsbo "docker-cli"  # If it doesn't work, use a new terminal or install manually locally. Had such problems before
# source /etc/profile.d/go.sh
sudo usermod -aG docker $USER
message "Added to docker group. Remember to reboot for changes to take effect"
installsbo "docker-buildx"
installsbo "libnvidia-container"
sudo chmod +x /etc/rc.d/rc.docker
# TODO: Install nvidia-container-toolkit - code untested
# cd $HOME/Packages/
# wget https://nvidia.github.io/libnvidia-container/stable/deb/amd64/nvidia-container-toolkit_1.14.5-1_amd64.deb
# deg2tgz nvidia-container-toolkit_1.14.5-1_amd64.deb
# sudo installpkg nvidia-container-toolkit_1.14.5-1_amd64.txz
# cd -

# ------------------------ bazel ------------------------

# You don't need zulu-openjdk11 as long as you have jdk11 from alienbob
# zulu-openjdk11 is just an open-source version
installfromsource "bazel"

# ------------------------ virtualbox ------------------------
sudo groupadd vboxusers
sudo usermod -aG vboxusers $USER


# ------------------------ google-chrome ------------------------
# installbinary "google-chrome" "google-chrome/google-chrome-*-x86_64-1.txz"

# ------------------------ pip3 ------------------------
# installstart "pip3"
# wget https://bootstrap.pypa.io/get-pip.py
# mv get-pip.py $SLACK_PKG_DIR/
# python3 $SLACK_PKG_DIR/get-pip.py
# installend "pip3"

# -------------------------------------
# IMPORTANT: POSSIBLY REQUIRED PACKAGES
# -------------------------------------

# # xvidcore: needed for ffmpeg from SBo
# installsbo "xvidcore"
