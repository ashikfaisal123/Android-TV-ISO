# Mini PC changes for the Android TV ISO

This directory is the shared handoff between the mini PC work and the **Build Android TV ISO** chat. Bring each future device-verified change here in the same ISO branch, record how it was tested, and pass the commit to the ISO chat. Review a fresh installation and a second boot before releasing an ISO.

## Included in the build

- Arc Launcher TV, package `local.minipc.arc`, is the fresh-install Home app. `arc-tv.patch` applies to [Arc Launcher 1.3.0](https://github.com/meddouribadis/arclauncher/tree/1.3.0), commit `fd87562f`. The included x86-64 APK is device-tested version code 4146. Custom banners take priority. For other apps Arc uses the installed Arcticons pack, a monochrome adaptive icon, or a locally generated grayscale tile. New installations are themed on discovery. Its SHA-256 is `4a1392fd0bae92f9699496c9282c5d683fd4a1e3defaa4a16fad313bc0bf36bb`. Build with Flutter 3.41.9, Android SDK 36, JDK 21, and the `github` release flavor. The patched Gradle file reads `ARC_LOCAL_SIGNER` and `ARC_LOCAL_SIGNER_PASSWORD` at build time. Keep the existing signing key in private build storage for compatible updates. This directory contains no signing key.
- The fullscreen, hidden navigation, and direct owner-boot overlays come from the physical trial. Android's generic keyboard mapping makes Esc go Back and Home go Home. The live installer keeps its own onboarding path. Verify a fresh installed boot and credential-protected profiles.
- Fourteen dark wallpapers seed the current user's Pictures/Arc-TV-Dark directory. Arc's own Wallpaper settings provide folder browsing, Shuffle/In order/Off, the interval, and Next wallpaper. The rotation service defaults to one hour and avoids replacing an image selected by hand. See [wallpaper credits](wallpapers.md).
- SmartTube is pinned to the publisher's tested x86 package. The existing app list retains VLC, Brave, file browsing, stores, and display controls. Preserve application signatures when updating packages.
- The vendor codec profile combines the tested VP9 limit update with Android's built-in MPEG-2 TV decoder. [Device codec inventory](validation/system-codecs-after.tsv) and the [primary](validation/playback-results.txt) and [additional](validation/extra-results.txt) decode probes record what the hardware actually played.

## Fresh-install integration and verification

- The SSD installer themes the installed UEFI GRUB menu when Secure Boot is off and the installed loader matches the packaged Fedora 2.12-83.fc45 modules. It derives the entries from the installer's own config and saves that config as `grub.cfg.before-arc-theme`. The TV icon boots the newly installed system after 15 seconds and the four-dot icon retains the other generated entries. Incompatible loader or Secure Boot configurations keep the upstream text menu. The live USB retains its installer menu. [Module source package](https://kojipkgs.fedoraproject.org/packages/grub2/2.12/83.fc45/src/grub2-2.12-83.fc45.src.rpm).
- The first boot seeds [Arcticons-derived banners](arc-banners/) before launching Arc Home and preserves existing banner preferences. These assets come from [Arcticons](https://github.com/Arcticons-Team/Arcticons). CI checks that Arc's preferences and the matching Settings banner are present on both installed boots.
- Reconcile the remaining APK and base-system versions against the existing ISO manifest. Verify the SmartTube default quality and playback on Intel before baking any preference changes. The physical tests decoded 2160p AVC, 8-bit HEVC, VP9 and AV1 clips. Hardware HEVC and the tested 10-bit HEVC clip did not pass. The 4K TV link, refresh matching, HDR and actual streaming are separate tests.
- Verify fresh install, boot without the USB, keyboard/remote at GRUB, launcher startup, normal app fullscreen behavior, wallpaper controls and rotation, and MPEG-2. GitHub CI is the ISO build and virtual-install entry point; physical display and remote checks still need the mini PC.

### Shared verification notes

On the Lenovo mini PC, the owner activated Arc 4144’s own tile and confirmed that it opened Arc settings. All 44 custom icon assignments survived the update. With Arc 4145 and Arc Icon Match shortcut v2, the owner applied a banner from the hosted converter to a temporary app. On returning Home, Arc displayed the chosen tile. The owner removed the test app and banner and confirmed all 44 existing custom banners remained.

On the Lenovo mini PC, the owner verified that long-pressing a tile and choosing **Customize Icon** opened Arc Icon Match with the installed app’s icon and name. Applying the design saved the banner for the source app, returned to Arc and refreshed that exact tile. The standalone shortcut remains compatible.

The final installer must include `c4501a66f1529dd7aa011a1f4193919265c94379` or a descendant. Verify Arc 4146 and the shortcut’s signature permission after reboot before publishing its ISO link.

A multi-install fixture verifies that the TV icon follows the installer-generated default ID even when a different installation sorts first. The recovery submenu includes an explicit original text menu. The easy SSD installer uses UEFI. BIOS USB boot keeps the upstream BIOS modules and live/installer menu; the build does not copy EFI modules into a BIOS loader.

The saved 2160p VP9 software probe produced 30 frames in 0.90 seconds. AV1 took 1.45 or 2.04 seconds for 30 frames, and the tested HEVC Main10 clip failed. These short samples do not establish sustained 4K60, HDR, or SmartTube streaming. SmartTube retains publisher defaults on the tested 1080p display.

### Verified installer download

[Android-TV-Intel-Installer.iso](https://github.com/ashikfaisal123/Android-TV-ISO/actions/runs/47583639026/artifacts/15960403485) was built from `d9ef43913defb7aaa2431bf3b4ecf53e3bf1bd46`. Size is 5,637,341,184 bytes. The build and upload SHA-256 is `77b2771058f7e0825571b4841f30172123dbf75cd2f14843b233eaeabb16fb1d`. GitHub expires the file at 2027-01-05 00:13:07 UTC.

- [Build and two-boot evidence](https://github.com/ashikfaisal123/Android-TV-ISO/actions/runs/47583639026). BIOS and UEFI USB startup, installation to a disposable UEFI disk, graphical countdown and recovery, two USB-detached boots, persisted data, Arc Home, Arcticons preferences and the wallpaper service passed.
- [Interactive erase evidence](https://github.com/ashikfaisal123/Android-TV-ISO/actions/runs/47615610643). Diagnostic commit `a63a9ac68e2730e2b73cc8d367e04ffbafbff81c` exercised the wizard against the same installer source, confirmed whole-disk erase, prepared the virtual SSD, installed Android and opened graphical GRUB recovery. This run published evidence only.
- Physical reinstallation, remote operation of the new boot menu and SmartTube 4K/HDR streaming remain unverified.

Arc Icon Match is bundled as `arc-icon-match-shortcut.apk`. Its launcher tile opens the public converter in Arc and can apply a selected banner to an installed app. The shortcut sources are inside `icon-match-shortcut`. Sign the shortcut and Arc Launcher with the same existing key so Android grants the shortcut permission to open the converter in Arc.

In Arc Launcher, long-press an app tile and choose **Customize Icon**. The converter starts with the app's installed icon and applies the selected design to that app. It uses the same custom banner preference as the manual banner picker.
