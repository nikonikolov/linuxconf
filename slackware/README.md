# Slackware laptop setup

## How it works

Settings move between the system and the repo in two directions:

```
             backup_configs.sh
  system  ----------------------->  configs/<hardware-id>/
          <-----------------------
      configure.sh, install.sh
```

- **Files I own** (e.g. `.bashrc`, `rc.local`, `.desktop` files) are changed on the system, copied to the repo with
  `backup_configs.sh`, and copied back by the setup scripts.
- **Files the system owns** (e.g. slackpkg blacklist, KDE settings) change with upgrades, so the
  setup scripts only edit the relevant settings. Changes to these must be made in the scripts by hand. Some are also
  backed up, but only for reference.

## First-time setup

1. Enable sudo for your user and connect to the internet
2. Clone the repo with `git lfs`
3. From a console, as a normal user (the scripts call `sudo` themselves):
   ```
   ./slackware/configure.sh
   ./slackware/install.sh
   ```
4. Do the manual steps from the [main README](../README.md#manual-setup-steps)
5. Reboot and start Plasma with `startw`

Both scripts ask questions and pause on errors, so don't leave them unattended. They are meant for a fresh system: some
steps append to system files, so running a whole script again would duplicate settings. To redo a single step, copy the
relevant commands. `configure_kde.sh` is safe to run again.

## Scripts

| Script | Purpose | When to run |
|---|---|---|
| `configure.sh` | Configures what comes with Slackware: shell, git, groups, services, power saving, slackpkg. Calls `configure_kde.sh` | Once, first |
| `configure_kde.sh` | Night Light, desktops, keyboard layout, touchpad, power management, lock screen and shortcuts | Via `configure.sh`, or after changing it. Log out and in to apply everything |
| `install.sh` | Installs additional packages, together with their configuration | Once, after `configure.sh` |
| `backup_configs.sh` | Copies the current configs from the system to the repo | After changing a config on the system |
| `on_kernel_update.sh` | Regenerates the initrd, updates grub and elilo, and checks that PCIe power saving is still enabled | After every kernel upgrade, before rebooting |
| `update_nvidia_version.sh` | Builds the nvidia packages. You install them manually with the paths it prints | After a kernel upgrade or for a new driver: `DRIVER_VERSION=<version> ./slackware/update_nvidia_version.sh` |
| `rsync/rsync_backup.sh`, `rsync/rsync_restore.sh` | Full system backup to and restore from an external drive. **Uses `--delete`** and hardcoded paths, so check them first. Run from inside `rsync/` | Manually |

Shared helper functions are in `../common/helpers.sh`.

## Configs

Configs are stored per machine in `configs/<hardware-id>/`. The id is the product name reported by the hardware, e.g.
`xps-15-9530`.

- `MAIN_HARDWARE_ID` in `common/helpers.sh` is the main machine and the source of truth
- On other machines, `backup_configs.sh` creates symlinks to the main machine for configs which are the same everywhere
  and only copies the hardware-specific ones
- If there is no directory for the current machine, the setup scripts use the configs of the main machine

### Power saving

PCIe and nvidia power saving are only applied on the `xps-15-9530`. The PCIe kernel parameters are in
`/etc/default/grub.d/pcie-aspm.cfg` and not in `/etc/default/grub`, because slackpkg replaces that file if you choose to
overwrite config files after a grub upgrade. To check that they are active:
```
cat /proc/cmdline                               # Should contain pcie_aspm=force pcie_aspm.policy=powersupersave
cat /sys/module/pcie_aspm/parameters/policy     # Should show [powersupersave]
```

## Packages

`install.sh` gets packages from several sources:

| Source | How |
|---|---|
| Slackware and alienBOB repositories | `slackpkg install` (via `slackpkg+`) |
| SlackBuilds.org | `installsbo` (uses `sbotools`) |
| Own or modified SlackBuilds in `packages/` | `installfromsource` |
| Prebuilt package in `packages/` | `installbinary` |

Source archives and built packages in `packages/` are mostly ignored by git.

## Common tasks

**Save changes made on the system**
```
./slackware/backup_configs.sh
git diff   # Review before committing
```

**Change the launch command of an application**
1. Edit the application in the KDE menu editor. This creates a file in `~/.local/share/applications`
2. If it is a new file, add it to the `.desktop` list in `backup_configs.sh`, and add `installdesktopfile "<name>.desktop"`
   after the installation of the program in `install.sh`
3. Run `backup_configs.sh`

**Add a keyboard shortcut**
1. Set it in System Settings and find it in `~/.config/kglobalshortcutsrc`
2. Add it to `configure_kde.sh` with `setlaunchshortcut` (applications) or `setglobalshortcut` (KDE actions). If the keys
   are a KDE default for something else, disable that default too

**Add a package**: add it to `install.sh`, with its configuration right after it

**Upgrade the kernel**
1. Upgrade the packages with `slackpkg`
2. Run `on_kernel_update.sh`
3. Run `update_nvidia_version.sh` and install the packages it prints
4. Reboot
