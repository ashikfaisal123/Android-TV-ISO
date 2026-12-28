# Rooted Lenovo profile correction (2026-12-28)

The Neon ISO from run 52181192322 is superseded as a Lenovo-profile candidate: it used Arc 4164 and generic apps. This build uses the pinned public Lenovo capture (30 packages, 131 preference entries, two explicit custom banner keys), Arc 2.1.42 (4252) and the matching shortcut. A fresh-install VM test must verify the actual captured package versions, split APK bytes, media and banner-key persistence before an ISO can be delivered. The current physical profile has not been compared with this capture; historical 44 banners and any later customizations remain unverified. See [shared evidence](validation/dual-boot-status.md). No private account data or APKs are embedded. The older generic app/wallpaper descriptions and historic links below are retained as historical records, not current release claims.

# Mini PC changes for the Android TV ISO

This directory is the shared handoff between the mini PC work and the **Build Android TV ISO** chat. Bring each future device-verified change here in the same ISO branch, record how it was tested, and pass the commit to the ISO chat. Review a fresh installation and a second boot before releasing an ISO.

[Current dual-boot verification](validation/dual-boot-status.md) tracks the physical Arc 4160 baseline, the unmodified AK47Sports app test, and what the production unrooted payload still needs.

## Included in the build

- Arc Launcher TV, package `local.minipc.arc`, is the fresh-install Home app. `arc-tv.patch` applies to [Arc Launcher 1.3.0](https://github.com/meddouribadis/arclauncher/tree/1.3.0), commit `fd87562f`. The included x86-64 APK is version 2.1.42 (version code 4252). Custom banners take priority, followed by matching bundled TV banners. For other apps Arc uses the installed Arcticons pack, a monochrome adaptive icon, or a locally generated grayscale tile. New installations are themed on discovery. Its SHA-256 is `da64627070c028ed2a94808af0fdc10aefba576565aff012d831c5d97caa6d63`. Build with Flutter 3.41.9, Android SDK 36, JDK 21, and the `github` release flavor. The patched Gradle file reads `ARC_LOCAL_SIGNER` and `ARC_LOCAL_SIGNER_PASSWORD` at build time. Keep the existing signing key in private build storage for compatible updates. This directory contains no signing key. Build 4164 adds Home icon opacity, dark wallpaper tint, animated wallpapers and the Arc Home screensaver. Source and signed updates are in [Arc Launcher Development](https://github.com/ashikfaisal123/Arc-Launcher-Development).
- The fullscreen, hidden navigation, and direct owner-boot overlays come from the physical trial. Android's generic keyboard mapping makes Esc go Back and Home go Home. The live installer keeps its own onboarding path. Verify a fresh installed boot and credential-protected profiles.
- Fourteen dark wallpapers seed the current user's Pictures/Arc-TV-Dark directory. Arc's own Wallpaper settings provide folder browsing, Shuffle/In order/Off, the interval, and Next wallpaper. Arc rotates wallpapers directly, defaults to one hour on fresh installs, and pauses rotation when a wallpaper is picked by hand. See [wallpaper credits](wallpapers.md).
- SmartTube is pinned to the publisher's tested x86 package. The existing app list retains VLC, Brave, file browsing, stores, and display controls. Preserve application signatures when updating packages.
- The vendor codec profile combines the tested VP9 limit update with Android's built-in MPEG-2 TV decoder. [Device codec inventory](validation/system-codecs-after.tsv) and the [primary](validation/playback-results.txt) and [additional](validation/extra-results.txt) decode probes record what the hardware actually played.

## Fresh-install integration and verification

- The SSD installer themes the installed UEFI GRUB menu when Secure Boot is off and the installed loader matches the packaged Fedora 2.12-83.fc45 modules. It derives the entries from the installer's own config and saves that config as `grub.cfg.before-arc-theme`. The TV icon boots the newly installed system after 15 seconds and the four-dot icon retains the other generated entries. Incompatible loader or Secure Boot configurations keep the upstream text menu. The live USB retains its installer menu. [Module source package](https://kojipkgs.fedoraproject.org/packages/grub2/2.12/83.fc45/src/grub2-2.12-83.fc45.src.rpm).
- The first boot seeds [Arcticons-derived banners](arc-banners/) before launching Arc Home and preserves existing banner preferences. These assets come from [Arcticons](https://github.com/Arcticons-Team/Arcticons). CI checks that Arc's preferences and the matching Settings banner are present on both installed boots.
- Reconcile the remaining APK and base-system versions against the existing ISO manifest. Verify the SmartTube default quality and playback on Intel before baking any preference changes. The physical tests decoded 2160p AVC, 8-bit HEVC, VP9 and AV1 clips. Hardware HEVC and the tested 10-bit HEVC clip did not pass. The 4K TV link, refresh matching, HDR and actual streaming are separate tests.
- Verify fresh install, boot without the USB, keyboard/remote at GRUB, launcher startup, normal app fullscreen behavior, wallpaper controls and rotation, and MPEG-2. GitHub CI is the ISO build and virtual-install entry point; physical display and remote checks still need the mini PC.

### Shared verification notes

User device evidence from the physical Lenovo mini PC, rather than fresh-install CI: the owner activated Arc 4144’s own tile and confirmed that it opened Arc settings. All 44 custom icon assignments survived the update. With Arc 4145 and Arc Icon Match shortcut v2, the owner applied a banner from the hosted converter to a temporary app. On returning Home, Arc displayed the chosen tile. The owner removed the test app and banner and confirmed all 44 existing custom banners remained.

The same user device evidence verifies Arc 4146: long-pressing a tile and choosing **Customize Icon** opened Arc Icon Match with the installed app’s icon and name prefilled. Applying the design saved the banner for the source app, returned to Arc and refreshed that exact tile. The standalone shortcut remained compatible. These interaction checks have not yet been repeated from the current installer ISO.

The current verified installer includes `c4501a66f1529dd7aa011a1f4193919265c94379` through descendant `552992d889731ad3eefc6b6bf5f96fc130e0478a`. Current CI verified installed Arc 4146 and the shortcut’s signature permission after reboot before publishing the ISO link below.

A multi-install fixture verifies that the TV icon follows the installer-generated default ID even when a different installation sorts first. The recovery submenu includes an explicit original text menu. The easy SSD installer uses UEFI. BIOS USB boot keeps the upstream BIOS modules and live/installer menu; the build does not copy EFI modules into a BIOS loader.

The saved 2160p VP9 software probe produced 30 frames in 0.90 seconds. AV1 took 1.45 or 2.04 seconds for 30 frames, and the tested HEVC Main10 clip failed. These short samples do not establish sustained 4K60, HDR, or SmartTube streaming. SmartTube retains publisher defaults on the tested 1080p display.

### Verified installer download

[Android-TV-Intel-Installer.iso](https://github.com/ashikfaisal123/Android-TV-ISO/actions/runs/47761351202/artifacts/16035717521) was built from `552992d889731ad3eefc6b6bf5f96fc130e0478a`, a verified descendant of `c4501a66f1529dd7aa011a1f4193919265c94379`. Size is 5,708,906,496 bytes. The raw ISO build checksum and uploaded artifact digest both equal SHA-256 `e5180109b345b1da4ac1fc22f0c0a81fd38de73f58a9b2f3baa95e7e6bfcf40e`. GitHub expires the file at 2027-01-06 06:37:40 UTC.

- [Current build and evidence](https://github.com/ashikfaisal123/Android-TV-ISO/actions/runs/47761351202). BIOS and UEFI USB startup, installation to a disposable UEFI disk, graphical countdown and recovery, two boots with the ISO detached, persisted data, Arc Home, installed Arc 4146, installed Arcticons, wallpaper state and the shortcut’s signature permission after reboot passed. CI exercised shortcut v2 and observed the protected Arc Icon Match activity, then returned Home. The [evidence artifact](https://github.com/ashikfaisal123/Android-TV-ISO/actions/runs/47761351202/artifacts/16036306194) expires at 2027-03-07 06:07:35 UTC.
- [Earlier interactive erase-wizard evidence](https://github.com/ashikfaisal123/Android-TV-ISO/actions/runs/47615610643). Diagnostic commit `a63a9ac68e2730e2b73cc8d367e04ffbafbff81c` exercised the wizard against the earlier installer source, confirmed whole-disk erase, prepared the virtual SSD, installed Android and opened graphical GRUB recovery. This was a separate evidence-only run; the current CI used its preformatted disposable-disk service path.
- Physical reinstallation of the current ISO, remote operation of its boot menu, repetition of the Arc 4146 tile-customization interaction and SmartTube 4K/HDR streaming remain pending.

**Whole-disk erase warning:** the physical installer’s erase option destroys every partition and file on the selected disk. Back up the target and disconnect other drives before confirming it.

Arc Icon Match is bundled as `arc-icon-match-shortcut.apk`. Its launcher tile opens the public converter in Arc and can apply a selected banner to an installed app. The shortcut sources are inside `icon-match-shortcut`. Sign the shortcut and Arc Launcher with the same existing key so Android grants the shortcut permission to open the converter in Arc.

In Arc Launcher, long-press an app tile and choose **Customize Icon**. The converter starts with the app's installed icon and applies the selected design to that app. It uses the same custom banner preference as the manual banner picker.

### Dual-boot handoff for Arc 4160

The customization baseline is `09183966ba77fa86047570a81e677ea41c93b4bf`. The mini-PC audit reports Android 17 userdebug with su and permissive boot. Retain the original entry and recovery byte for byte. Keep the supplied AK47Sports 1.7 APK in the private audit workspace under `work/ak47-test-boot/`. Store neither the APK nor stream URLs in Actions artifacts.

The pinned PC device tree builds userdebug, includes PcRoot (manager, daemon and su), and supplies a permissive boot argument pending vendor policy work. The preferred production path is a separate LineageOS PC user product: exclude PcRoot and root-capable debugging at build time, integrate the Arc TV defaults under enforcing policy, and validate the Intel HALs and app isolation on installed boots. A Google x86_64 GSI is an evaluation candidate only after a compatible Treble vendor layout is demonstrated. Its architecture alone does not establish PC boot, HAL, or app compatibility.

The host layout test uses fixture files and the upstream mount planner. Before release, verify both actual systems with the ISO detached, separate persistent data, unchanged original boot behavior, Arc widgets, gestures, wallpaper and audio-only playback. On the production boot verify enforcing policy and denial of app and ADB root. Compare the rooted and unrooted Arc Home screens on the Lenovo.

## ISO and APK version tracking

Use `vYYYYMMDD-HHMMSSZ` (UTC) for new ISO build IDs and APK build IDs. The ISO artifact is named after its actual build stamp, and the image contains `/system/etc/tv-apks/build-version.txt`. The pinned signed Arc release is recorded separately in `arc-release.tsv`: its date is the published release timestamp when the build time was not recorded. On a new signed Arc release, update the pin and APK together, check the signature against the matching shortcut, and run installed verification before delivering. No git tag is necessary.
