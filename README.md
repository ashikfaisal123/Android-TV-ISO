# NeonTV OS

![NeonTV OS banner with vivid neon ink on a midnight background](docs/images/neontv-os-banner.jpg)

NeonTV OS is a rooted Android TV 17 build for Intel x86_64 mini PCs. It includes AFLauncher, a neon boot menu with recovery, and first-run setup for language, network, date, and time zone.

[Download the latest timestamped build](https://github.com/ashikfaisal123/NeonTV-OS/releases/latest) · [Build and test results](https://github.com/ashikfaisal123/NeonTV-OS/actions)

New builds will be tested on more devices over time. Lenovo mini PCs are the current physical test platform. Release notes distinguish physical hardware results from virtual boot, install, and recovery checks.

## Screenshots

[![Neon boot and recovery, Lenovo Home, screensaver, running-app tabs, app folders, and six icon packs](docs/images/gallery-2027-01/feature-collage.jpg)](docs/images/gallery-2027-01/feature-collage.jpg)

### Neon boot and recovery

[![Neon GRUB boot menu with Android TV and the 15-second countdown](docs/images/gallery-2027-01/boot-front.jpg)](docs/images/gallery-2027-01/boot-front.jpg)

Select the primary boot entry to boot immediately or wait for the 15-second countdown. **More options** opens recovery and firmware settings.

| **More options with the original boot menu and firmware settings** | **Original GRUB text menu opened from recovery** |
| --- | --- |
| [![More options with the original boot menu and firmware settings](docs/images/gallery-2027-01/boot-recovery.jpg)](docs/images/gallery-2027-01/boot-recovery.jpg) | [![Original GRUB text menu opened from recovery](docs/images/gallery-2027-01/boot-original-text-menu.jpg)](docs/images/gallery-2027-01/boot-original-text-menu.jpg) |

These boot images come from the last verified virtual install and show the original GRUB menu reached through recovery. The rebranded build changes the primary entry and countdown text to NeonTV OS.

### AFLauncher on Lenovo

| **Wallpaper-first Home on a Lenovo mini PC** | **Lenovo screensaver with its independent background and clock** |
| --- | --- |
| [![Wallpaper-first Home on a Lenovo mini PC](docs/images/gallery-2027-01/lenovo-home.jpg)](docs/images/gallery-2027-01/lenovo-home.jpg) | [![Lenovo screensaver with its independent background and clock](docs/images/gallery-2027-01/lenovo-screensaver.jpg)](docs/images/gallery-2027-01/lenovo-screensaver.jpg) |

| **Fullscreen running-app tabs** | **Fullscreen All Apps with an open folder** |
| --- | --- |
| [![Fullscreen running-app tabs](docs/images/lenovo-iso/fullscreen-tabs.jpg)](docs/images/lenovo-iso/fullscreen-tabs.jpg) | [![Fullscreen All Apps with an open folder](docs/images/lenovo-iso/all-apps.jpg)](docs/images/lenovo-iso/all-apps.jpg) |

Home and the screensaver were captured on a physical Lenovo running AFLauncher 2.1.51. The app switcher and folder screenshots are from earlier Lenovo captures. Browse the [AFLauncher feature gallery](https://github.com/ashikfaisal123/AFLauncher#screenshots) for widget, wallpaper, and icon controls.

## December 1 Monet candidate

The guide below describes the earlier Monet-based candidate and its persistent USB workflow.

Intel x86_64 installer and live USB based on the 2026-12-01 microG edition of CapivaOS (LineageOS 24). The Actions build creates one raw ISO. The firmware test checks for recognizable boot text in both BIOS and UEFI. It does not certify Android startup or TV hardware.

### Android 17 TV experience

Monet is the default Home with the dark glass theme. Open **TV library** for remote-navigable app shelves. Hold OK on a tile, or press Menu, to add or remove a favorite. Open **TV settings → Choose Home launcher** to use the library as Home or return to Monet.

On a new profile, Monet shuffles four offline wallpapers hourly. Open the wallpaper settings in Monet to add pictures or folders, exclude pictures, change the interval, or pause rotation. For a personal collection, select a folder in Android’s file picker and keep your images there. The starter images come from [Wallz](https://github.com/fr0st-xyz/wallz) and [Dusk Linux](https://github.com/dusklinux/images). Existing Monet profiles retain their wallpaper settings.

The boot menu offers **Try NeonTV OS from USB** and **Install NeonTV OS to internal SSD**. The installer shows a disk review, reports the installer service’s progress, and offers shutdown before the first SSD boot. This builds on the Android 17 Intel PC image and takes design cues from [LineageOS TV x86](https://github.com/LineageOS-TV-x86) and its [Ānanda Āropa graphical installer](https://github.com/LineageOS-TV-x86/bootable_aaropa).

### Install to the mini PC’s internal drive

1. Download **NeonTV OS.iso** from the successful GitHub Actions run. Compare its SHA-256 with the run's `sha256.txt`. Flash a separate USB stick using Rufus ISO Image mode and NTFS.
2. Boot the USB in UEFI mode and select **Install NeonTV OS to internal SSD**. Choose an existing eligible partition to keep its layout, or **Erase and use entire SSD** to have the installer create the partitions. The erase confirmation deletes every file and operating system on that SSD.
3. When the installer says installation is complete, shut down, unplug the USB and boot the internal **LineageOS** entry.

The easy installer uses the existing FAT32 EFI System Partition on the target disk. It installs into an AndroidTV folder on a writable ext4, F2FS, Btrfs, NTFS or exFAT partition. NTFS and exFAT use an 8 GiB Android data image. The whole-disk option creates GPT, a 512 MiB FAT32 EFI System Partition and an ext4 Android partition. The installer excludes the boot source and USB disks from whole-disk formatting. Back up any files you want to keep. No MOK password is requested. Use Secure Boot off for this test build unless its signing key is already trusted.

The CI installer test boots the actual UEFI USB menu, selects and repartitions a disposable MBR disk and confirms using a virtual keyboard, then verifies two internal disk boots with the USB detached. Physical Lenovo hardware still needs verification.

### Make a persistent test USB on Windows

Download the ISO artifact from the candidate build while signed in to GitHub. Compare its SHA-256 using `Get-FileHash ".\NeonTV OS.iso"` with `sha256.txt` from the same run. Use [Rufus](https://rufus.ie/) with a spare 16 GB or larger stick. Check its drive letter and capacity before Start, which erases the selected USB drive. Choose ISO Image mode and NTFS. Boot the USB and select **LineageOS (persistent: keep data on the USB stick)**. Select a data image size that fits. The ordinary live entry keeps changes only in memory. The test does not need the installer.

### TV settings and hardware checks

1. Complete local user setup. Open Settings, then press Home on the physical remote. Verify Monet Launcher appears. From an authorized Android debugging shell, use `cmd package resolve-activity --brief --user current -a android.intent.action.MAIN -c android.intent.category.HOME`. The expected package is `com.klevico.monet`. Check `logcat -d -s TvSetup` for the app installer results.
2. Connect to Wi-Fi, play a streaming video, and confirm reconnection following a cold reboot. Capture `cmd wifi status`, the exact adapter PCI ID from PC Diagnostics, and the kernel driver. Recheck with Ethernet disconnected. New hardware requires a matching kernel module and firmware. A generic Internet driver installer is outside the current build.
3. Verify all four screen edges at the display’s native logical resolution. Open a landscape app, portrait app, permission dialog and video. Record letterboxing or floating windows. New installations leave screen size on automatic. Monet selects Projectivy by default. TV Library uses Projectivy, then Minimalist, then the app’s own artwork. Third-party artwork retains its original detail and proportions. SecondScreen supplies profiles. Verify a second aspect ratio after power cycling the same persistent USB. Use `wm size reset` to restore automatic logical size. A logical size override does not set the physical HDMI timing.
4. Play known H.264, HEVC, VP9 and AV1 video plus AAC, Opus, FLAC and AC-3 audio in VLC. Compare with playback in Brave and a streaming app on the same network. Record resolution, frame rate, dropped frames, seek/resume behavior, HDMI audio and decoder name from `dumpsys media.codec` during playback. VLC's decoders are app-local. Record software fallback separately from Intel acceleration.
5. Sideload a compatible APK, launch it, uninstall it using Settings and reboot twice. Verify it stays removed. Apps with ARM-only native libraries need compatible translation. The build records the ABIs of staged APKs. User-space package installation preserves the Uninstall option. F-Droid and the upstream file manager are part of the base.
6. Magisk Manager is staged. The upstream PC boots a custom initrd; installing the manager alone grants no app root. A permission prompt and successful `su -c id` from an ordinary app are required for acceptance. Upstream rooted debugging is a separate capability.

Each build pins the sources and hashes in [tv/apps.tsv](tv/apps.tsv). The bootstrap requests fullscreen and a default HOME activity once. Playback, display persistence and physical remote behavior require testing on the target Intel PC. The list of bundled packages and known omissions belongs to the matching run and commit.

[Upstream PC device tree](https://github.com/mateusseiboth/android_device_pc_x86_64) · [Base images](https://sourceforge.net/projects/capivaos/files/android-17/) · [Actions builds](../../actions)

The candidate also records a separate Android guest test after uploading the firmware-tested image. Look for `TVTEST boot_completed=1` and a resumed Monet activity in the evidence. A failed guest check leaves the ISO available for diagnosis. The input APKs include Brave, Metrolist, Material Files, Stremio TV x86_64, VLC, Monet Launcher, Minimalist Icons, SecondScreen, Magisk, Button Mapper, Unlinked, Aptoide TV, Aurora, Droid-ify, Neo Store and Obtainium. The build skips incompatible native ABIs and logs each decision. Downloader, Send Files to TV, tvQuickActions, Uptodown and APKPure require separate publisher downloads until verified packages are available. Button Mapper and tvQuickActions are distinct applications.

### Checking multiple Intel PCs

Run `tests/check-intel.ps1 -Serial <authorized-adb-serial>` from a Windows machine with Android platform-tools. It records CPU, PCI IDs, bound graphics/network drivers, renderer, app list and a synthetic Home-key check. A report can contain a Wi-Fi network name or address; keep it local. After a physical reboot of the test PC, repeat with `-PreviousReport <first.json>` to compare boot ID, display size and HOME. Pressing Home on the actual remote is a separate input-device check. One ISO serves every test row; keep one result per CPU, Intel GPU PCI ID, Wi-Fi PCI/USB ID and firmware boot mode. The product targets x86_64 and upstream reports SSE4.2 is required.
