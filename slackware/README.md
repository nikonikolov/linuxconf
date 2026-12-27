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

Power saving is configured per machine, because it depends on what the hardware supports. See
[Power saving](#power-saving-1) for all settings, what `configure.sh` applies on which machine and how to verify them.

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

## Power saving

Settings which keep the laptops cool and quiet while idle or under light use. Most of them are not defaults: without
them the CPU, the chipset and the NVIDIA GPU stay awake all the time, the machine runs hot and the fans never stop.

`configure.sh` applies them per machine: each hardware-specific setting is applied only if its config file exists in
`configs/<hardware-id>/` of that machine. They are never taken from the main machine as a fallback, because settings
like forced PCIe power saving can cause lockups on hardware which does not support them. To enable a setting on a
machine, add its file to that directory.

### Overview

| Setting | What it does | Where | 9530 | 9550 |
|---|---|---|---|---|
| CPU governor `powersave` + EPP `balance_power` | Lets the CPU drop its frequency when idle. Slackware's `rc.cpufreq` picks `performance` for `intel_pstate`, which keeps all cores near full speed | `rc.local` | Yes | Yes |
| Dell platform profile | Firmware thermal mode: fan curve and power limits | `platform_profile` (one word, written to `/sys/firmware/acpi/platform_profile` and remembered by the firmware) | - | `balanced` |
| NVIDIA GPU powered off | See [NVIDIA power management](#nvidia-power-management) | `nvidia-blacklist.conf`, `80-nvidia-pm.rules` | Yes | Yes, without the driver |
| PCIe link power saving (ASPM) | Lets PCIe links sleep. Required for deep CPU package idle states | `grub-pcie-aspm.cfg` | `powersupersave` | `powersave`, own file |
| Audio power saving | Powers down the audio codec when silent | `snd-hda-intel.conf` | - | Yes |
| PCI runtime power management | Lets idle PCI devices suspend | `80-pci-pm.rules` | - | Yes |
| Display power saving (PSR, DC states, FBC) | Panel self refresh and display idle states | `i915.conf` | Yes | Not applied yet, see below |
| Wi-Fi power saving | | `iwlwifi.conf` | Yes | No: Broadcom card (`brcmfmac`), power save is already on |
| Fan sensor | Fan speed in `sensors` | `rc.modules.local` (`dell_smm_hwmon force=1`) | Yes | Yes |
| Applications on the Intel GPU | Wayland, hardware video decoding, no NVIDIA wakeups | `applications/*.desktop` | Yes | Yes. The installed `chromium.desktop` of the current user has `--password-store=basic` removed, because the saved passwords of that profile are encrypted with the KWallet key |

### PCIe kernel parameters

The PCIe parameters are in `/etc/default/grub.d/pcie-aspm.cfg` and not in `/etc/default/grub`, because slackpkg
replaces that file if you choose to overwrite config files after a grub upgrade. `on_kernel_update.sh` checks that they
are still there. To check that they are active:
```
cat /proc/cmdline                               # Should contain pcie_aspm=force pcie_aspm.policy=<policy>
cat /sys/module/pcie_aspm/parameters/policy     # Should show [<policy>]
```
The policy is `powersupersave` on the 9530 and `powersave` on the 9550.

### XPS 15 9550: what was wrong and what fixed it

Measured on 2026-12-25 (Slackware current, kernel 7.3.11, Plasma Wayland), mostly with `powertop` and `sensors`.

| Problem | Evidence | Fix | Result |
|---|---|---|---|
| CPU always near full speed | Governor `performance`: 3.1 - 3.3 GHz on all cores at zero load | Governor `powersave`, EPP `balance_power` | ~900 MHz when idle |
| NVIDIA GPU always powered, although nothing used it | `nvidia-smi`: 0 MiB, no processes, 50 - 66 °C | Driver removed, GPU in `D3cold` | GPU off |
| CPU package never idled deeper than PC3 | `powertop`: PC3 90 %, PC6 and deeper 0 %. ASPM was disabled on the NVMe link, and the firmware does not let the kernel change it (`echo powersave > /sys/module/pcie_aspm/parameters/policy` fails with "Operation not permitted") | `pcie_aspm=force pcie_aspm.policy=powersave` | PC8 75 %, chipset (PCH) from 55 - 59 °C to 40 °C |
| Audio codec and USB controller always awake | `powertop`: 100 % | `snd_hda_intel power_save=1`, PCI runtime PM `auto` | 0 %, PCH about 4 °C cooler |
| Fans never stopped | 2500 RPM all the time, with the idle CPU at 38 - 42 °C and the PCH at 55 - 59 °C | All of the above: the idle CPU and PCH are now at about 35 °C | 0 RPM when idle, but see the notes on the fans |
| Thermal throttling | 28,000 throttle events (CPU at 100 °C) during a package upgrade, before any of the fixes | All of the above | No throttle events since |

Notes:
- Fans: the firmware starts them at about 70 °C and, once they run, keeps them at the lowest speed (2500 RPM) until
  the machine has cooled down to about 35 °C. This took 10 minutes or more after a 3 minute load, in every profile.
  Before the fixes the idle temperature was above that point, so the fans never stopped. Writing a profile to
  `/sys/firmware/acpi/platform_profile` stops them immediately, which makes a profile look better right after
  switching to it.
- Platform profile: `cool` and `balanced` were compared with the same load (4 threads for 3 minutes). Both held
  2.6 GHz, peaked at 78 - 79 °C without throttling and behaved the same afterwards. `cool` ran the fans faster
  (4100 vs 3700 RPM), so `balanced`, the firmware default, is used. `quiet` was not measured under load.
- `powersupersave` (ASPM L1 substates) also works on the 9550, but showed no gain over `powersave` (PC8 70 % vs
  75 %, within noise), so the more conservative setting is used.
- The package still does not reach PC9/PC10. Those need display power saving: PSR is supported by the panel but
  disabled (`i915_edp_psr_status`), and DC6 is never entered (`i915_dmc_info`). The 9530 `i915.conf` is the candidate
  fix. It is not applied yet because PSR can cause flicker on some panels and needs a test.
- Turbo Boost is left enabled. If throttling comes back under load, `echo 1 > /sys/devices/system/cpu/intel_pstate/no_turbo`
  caps the CPU at 2.6 GHz.
- BIOS (1.13.1) settings were checked and are as needed: Virtualization, SpeedStep, C-States, TurboBoost and
  HyperThreading enabled, all cores active.

### Verifying power saving

```
cat /proc/cmdline                                                        # contains pcie_aspm=force pcie_aspm.policy=powersave
cat /sys/module/pcie_aspm/parameters/policy                              # [powersave] selected
cat /sys/firmware/acpi/platform_profile                                  # balanced
cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor                # powersave
cat /sys/devices/system/cpu/cpu0/cpufreq/energy_performance_preference   # balance_power
cat /sys/module/snd_hda_intel/parameters/power_save                      # 1
cat /sys/bus/pci/devices/*/power/control | sort | uniq -c                # all auto
cat /sys/bus/pci/devices/0000:01:00.0/power_state                        # D3cold
cat /sys/devices/system/cpu/cpu0/thermal_throttle/package_throttle_count # 0, or not growing
sensors | grep fan                                                       # 0 RPM when idle, 10+ minutes after a load
sudo lspci -vv -s 04:00.0 | grep LnkCtl:                                 # ASPM L1 Enabled (the NVMe drive)
sudo powertop --time=30 --html=/tmp/powertop.html                        # Package mostly in PC8, cores in C7
```

## NVIDIA power management

Both laptops are hybrid: the Intel GPU drives the display and the NVIDIA GPU is only needed for compute (CUDA). The
goal is that the NVIDIA GPU is **powered off** whenever nothing uses it. An idle but powered GPU wastes several watts
and heats the cooler it shares with the CPU.

`bumblebee` and `bbswitch` are no longer used. They are X-only / out-of-tree and are not needed with the setup below.
`nvidia_control.sh` (installed to `~/bin` by `configure.sh` and wrapped by the `nvidia` function in `bashrc.txt`)
remains as a helper to load and unload the driver by hand and to print the runtime status of the GPU, e.g.
`nvidia status`.

### How the GPU is powered off

1. **No driver is bound at boot.** `nvidia-blacklist.conf` keeps the `nvidia*` modules from auto-loading, and the
   `xf86-video-nouveau-blacklist` package (`/etc/modprobe.d/BLACKLIST-nouveau.conf`) does the same for `nouveau`.
2. **Runtime power management is set to `auto`.** `80-nvidia-pm.rules` writes `auto` to `power/control` of the GPU
   (the kernel default is `on`, which keeps the device powered forever).
3. **The PCIe port above the GPU powers it off.** With no driver bound and `power/control=auto`, the port
   runtime-suspends and cuts power to the GPU through its ACPI power resource. The GPU ends up in `D3cold`.

| File in `configs/<hardware-id>/` | Destination                          |
|--------------------------------|----------------------------------------|
| `nvidia-blacklist.conf`        | `/etc/modprobe.d/nvidia-blacklist.conf`|
| `80-nvidia-pm.rules`           | `/etc/udev/rules.d/80-nvidia-pm.rules` |
| `nvidia-pm.conf` (9530 only)   | `/etc/modprobe.d/nvidia-pm.conf`       |

Do **not** run `nvidia-modprobe -c 0 -u` from `rc.local`. It loads the driver on every boot and defeats the setup.

### Per machine

| | XPS 15 9530 | XPS 15 9550 (GTX 960M) |
|---|---|---|
| NVIDIA driver installed | Yes, loaded on demand (e.g. by CUDA through `nvidia-modprobe`) | No, removed |
| `nvidia-blacklist.conf` | Yes | Yes (harmless without the driver, keeps both machines the same) |
| `80-nvidia-pm.rules` | Yes | Yes |
| `nvidia-pm.conf` | Yes: runtime D3 while the driver is loaded, and s2idle support | No: the GTX 960M does not support runtime D3, and the machine suspends with `deep`, not s2idle |
| `nouveau` blacklisted | Yes | Yes |

Notes for the 9550:
- The NVIDIA GPU is kept off at the PCIe level: no driver is installed or bound, and the PCIe port above the GPU cuts
  its power (`D3cold`). Nothing on that machine needs the GPU (Chromium and VirtualBox run on the Intel GPU). This
  also means there is no kernel module to rebuild on every kernel update.
- If a driver is needed, there are two options:
  - `nouveau`, which is part of the kernel. Remove the `xf86-video-nouveau-blacklist` package
    (`/etc/modprobe.d/BLACKLIST-nouveau.conf`) and reboot. It powers the GPU off by itself when idle. Not tested on
    this machine.
  - The legacy NVIDIA driver from SlackBuilds.org: `nvidia-legacy580-driver` and `nvidia-legacy580-kernel`. Newer
    driver branches are not expected to support the GTX 960M. `nvidia-blacklist.conf` only stops the modules from
    loading at boot, so load them with `nvidia load_driver`. While they are loaded the GPU stays powered: this GPU
    has no runtime D3 support. Unload them with `nvidia unload_driver` to power it off again. The kernel package
    must be rebuilt after every kernel upgrade.
- `configure.sh` installs `nvidia-blacklist.conf` and `80-nvidia-pm.rules` from `configs/xps-15-9550/`. There is no
  `nvidia-pm.conf` in that directory, so it is skipped.

### Verifying

Find the GPU address with `lspci | grep -i nvidia` (`01:00.0` on both machines), then:

```
lsmod | grep -E 'nvidia|nouveau'                              # expect: nothing
cat /sys/bus/pci/devices/0000:01:00.0/power/control           # expect: auto
cat /sys/bus/pci/devices/0000:01:00.0/power_state             # expect: D3cold
cat /sys/bus/pci/devices/0000:00:01.0/power/runtime_status    # expect: suspended (the port above the GPU)
```

Read `power_state` before running `lspci`: `lspci` wakes the GPU for a few seconds.

Verified on the XPS 15 9550 on 2026-12-25 with kernel 7.3.11 and a Plasma Wayland session running.

### Keeping applications off the GPU (machines with the driver installed)

Applications which probe every GPU wake it up, or load the driver. Where the NVIDIA driver is installed:
- `bash_profile.txt` sets `__EGL_VENDOR_LIBRARY_FILENAMES` so that EGL in the GUI session only uses Mesa.
- The `.desktop` files in `configs/<hardware>/applications/` start Chromium and VLC with Mesa and the Intel video
  driver.

Neither is needed on the 9550, because no NVIDIA libraries are installed there.

### Troubleshooting

- **`power_state` stays `D0`**: check that no driver is bound (`ls -l /sys/bus/pci/devices/0000:01:00.0/driver`)
  and that `power/control` is `auto`. If it is `on`, the udev rule did not apply.
- **The port has no power resource**: `ls /sys/bus/pci/devices/0000:00:01.0/firmware_node/power_resources_D3hot`
  must list one. Without it the port cannot cut power and this method does not work on that hardware.
