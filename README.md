# Android TV ISO

Intel x86_64 installer and live USB based on the 2026-12-01 microG edition of CapivaOS (LineageOS 24). The Actions build creates one raw ISO. The firmware test checks for recognizable boot text in both BIOS and UEFI. It does not certify Android startup or TV hardware.

## Install to the mini PC’s internal drive

1. Download **Android-TV-Intel-Installer.iso** from the successful GitHub Actions run. Compare its SHA-256 with the run's `sha256.txt`. Flash a separate USB stick using Rufus ISO Image mode and NTFS.
2. Start the mini PC's UEFI boot menu, select the USB, and choose **Install Android TV to internal SSD**. This opens the interactive installer. Review the target disk before confirming. The separate **LineageOS** entry starts a live session.
3. Select an existing **ext4** partition on the internal SSD, check the disk name and capacity, and use **AndroidTV** as the folder. Select an image for the system and a folder for user data. A dedicated disk needs a GPT partition table, a FAT32 EFI System Partition and an ext4 data partition. Prepare blank disks before starting the installer. Back up existing data before changing partitions.
4. When installation completes, shut down, unplug the USB and boot the internal **LineageOS** entry. Complete Android setup on the SSD. Restart and check that Monet, display settings and installed apps persist.

The installer test uses a GPT virtual disk with an EFI System Partition and ext4. It exercises the installer service with ISO media attached, then boots from its generated EFI entry with the ISO detached and checks a saved data marker on the next boot. CI also boots the USB menu and checks that the installer activity opens. Physical Lenovo hardware and remote input still need verification.

## Make a persistent test USB on Windows

Download the ISO artifact from the candidate build while signed in to GitHub. Compare its SHA-256 using `Get-FileHash .\Android-TV-Intel-Installer.iso` with `sha256.txt` from the same run. Use [Rufus](https://rufus.ie/) with a spare 16 GB or larger stick. Check its drive letter and capacity before Start, which erases the selected USB drive. Choose ISO Image mode and NTFS. Boot the USB and select **LineageOS (persistent: keep data on the USB stick)**. Select a data image size that fits. The ordinary live entry keeps changes only in memory. The test does not need the installer.

## TV settings and hardware checks

1. Complete local user setup. Open Settings, then press Home on the physical remote. Verify Monet Launcher appears. From an authorized Android debugging shell, use `cmd package resolve-activity --brief --user current -a android.intent.action.MAIN -c android.intent.category.HOME`. The expected package is `com.klevico.monet`. Check `logcat -d -s TvSetup` for the app installer results.
2. Connect to Wi-Fi, play a streaming video, and confirm reconnection following a cold reboot. Capture `cmd wifi status`, the exact adapter PCI ID from PC Diagnostics, and the kernel driver. Recheck with Ethernet disconnected. New hardware requires a matching kernel module and firmware. A generic Internet driver installer is outside the current build.
3. Verify all four screen edges at the 1920×1080 default. Open a landscape app, portrait app, permission dialog and video. Record letterboxing or floating windows. SecondScreen supplies profiles. Verify a second aspect ratio after power cycling the same persistent USB. Use `wm size reset` to restore automatic logical size. A logical size override does not set the physical HDMI timing.
4. Play known H.264, HEVC, VP9 and AV1 video plus AAC, Opus, FLAC and AC-3 audio in VLC. Compare with playback in Brave and a streaming app on the same network. Record resolution, frame rate, dropped frames, seek/resume behavior, HDMI audio and decoder name from `dumpsys media.codec` during playback. VLC's decoders are app-local. Record software fallback separately from Intel acceleration.
5. Sideload a compatible APK, launch it, uninstall it using Settings and reboot twice. Verify it stays removed. Apps with ARM-only native libraries need compatible translation. The build records the ABIs of staged APKs. User-space package installation preserves the Uninstall option. F-Droid and the upstream file manager are part of the base.
6. Magisk Manager is staged. The upstream PC boots a custom initrd; installing the manager alone grants no app root. A permission prompt and successful `su -c id` from an ordinary app are required for acceptance. Upstream rooted debugging is a separate capability.

Each build pins the sources and hashes in [tv/apps.tsv](tv/apps.tsv). The bootstrap requests fullscreen and a default HOME activity once. Playback, display persistence and physical remote behavior require testing on the target Intel PC. The list of bundled packages and known omissions belongs to the matching run and commit.

[Upstream PC device tree](https://github.com/mateusseiboth/android_device_pc_x86_64) · [Base images](https://sourceforge.net/projects/capivaos/files/android-17/) · [Actions builds](../../actions)

The candidate also records a separate Android guest test after uploading the firmware-tested image. Look for `TVTEST boot_completed=1` and a resumed Monet activity in the evidence. A failed guest check leaves the ISO available for diagnosis. The input APKs include Brave, Metrolist, Material Files, Stremio TV x86_64, VLC, Monet Launcher, Minimalist Icons, SecondScreen, Magisk, Button Mapper, Unlinked, Aptoide TV, Aurora, Droid-ify, Neo Store and Obtainium. The build skips incompatible native ABIs and logs each decision. Downloader, Send Files to TV, tvQuickActions, Uptodown and APKPure require separate publisher downloads until verified packages are available. Button Mapper and tvQuickActions are distinct applications.

## Checking multiple Intel PCs

Run `tests/check-intel.ps1 -Serial <authorized-adb-serial>` from a Windows machine with Android platform-tools. It records CPU, PCI IDs, bound graphics/network drivers, renderer, app list and a synthetic Home-key check. A report can contain a Wi-Fi network name or address; keep it local. After a physical reboot of the test PC, repeat with `-PreviousReport <first.json>` to compare boot ID, display size and HOME. Pressing Home on the actual remote is a separate input-device check. One ISO serves every test row; keep one result per CPU, Intel GPU PCI ID, Wi-Fi PCI/USB ID and firmware boot mode. The product targets x86_64 and upstream reports SSE4.2 is required.
