# Dual-boot verification

## Physical Lenovo baseline

ADB confirmed Arc Launcher TV 4160 as Home, Arcticons installed, and 44 existing custom banner assignments. The screen was 1920 × 1080 at 60 Hz. Both system bars were hidden through the immersive policy. The generic keyboard map binds Esc to Back and Home to Home. Arc's rotation was set to five-minute Shuffle after testing its 10-second mode. Clock and Music were the enabled widgets during this audit.

The physical boot was Android 17 on x86-64, `userdebug/test-keys`, from the `AndroidTV-Fullscreen` installation. SELinux was permissive. `su -c id` returned UID 0. This provides the rooted reference. The physical installation and original recovery entry were left in place.

## Coverage in the shared candidate

| Feature | Build input and verification |
|---|---|
| Arc workspace and widgets | The physical rooted baseline used signed Arc 4160. The current shared candidate carries compatible signed successor Arc 4162 with configurable built-in widgets, pointer/D-pad placement, installed-app widgets, fullscreen photo slideshows, hourly weather, audio-only streaming, and wallpaper-derived widget accents. The physical test covered installed-widget add, restart and removal only on Arc 4160; Arc 4162 hardware parity is pending. |
| Wallpaper | Arc rotates the bundled dark library in order or shuffle. Physical testing observed consecutive 10-second changes and on-screen updates. Candidate CI checks that Arc produces a rotated image during first boot and after reboot. |
| Icons | Arcticons and the derived starter banners are staged. Arc Icon Match is bundled with its signature-protected apply shortcut. The 44 user-specific banner assignments are local evidence and are outside the public seed profile. |
| Boot and display | Current candidate inputs include the graphical GRUB menu, 15-second default, original recovery, immersive overlays, key mappings and owner-boot overlay. Physical HDMI 4K, HDR and remote navigation on a clean dual installation are pending. |
| Media | SmartTube and the vendor decoder profile are pinned. The earlier Intel codec tests cover short 2160p AVC, HEVC 8-bit, VP9 and AV1 decode. Sustained streaming, HEVC Main10 and hardware acceleration are separate acceptance checks. |

## Unrooted compatibility and release criteria

The unchanged AK47Sports 1.7 APK (package `app.aksports.live`, version code 8) opened its TV activity and populated Live Events in a Google TV Android 16 x86-64 emulator. The emulator reported a `user` build, debugging disabled for the OS build, SELinux enforcing, shell UID 2000, and no `su` on the shell path. Stream playback and the app's behavior on the Lenovo's installed Android 17 system are pending. Keep the original APK local.

The current candidate workflow installs a single PC payload. The dual-boot fixture verifies two separate `pc-init` system, data and metadata paths. The published CapivaOS PC base is a debug build and fails the production-image check. A production Android 17 x86-64 payload with the PC kernel, initrd and vendor integration is still needed.

The installer accepts a second payload when `TV_UNROOTED_PAYLOAD` points to a directory containing `kernel`, `initrd.img` and `system.img`. Run `bash tools/dual-boot/stage-production-arc.sh /path/to/android-source` before building that image. It adds the signed Arc apps, checksummed Arcticons, bundled banners, wallpapers and TV overlays to the Android product. The installer mounts the completed image read-only and compares those inputs against the rooted profile. The UEFI installer stages the second payload on the selected ext4 partition, verifies its checksums, and saves the current EFI configuration as `grub.cfg.before-unrooted`. The graphical menu puts the unrooted entry beside the rooted entry and retains **More boot options**. A temporary fixture on the mini PC confirmed both a successful staged copy and rejection of a corrupt image. This test used synthetic files and left both installed partitions untouched.

The production source patch at `tools/dual-boot/lineage-pc-production.patch` applies to the PC device tree commit `135e323829800da2287a115ebb9fe9d40f9ad05a` in a dedicated checkout. It selects the Android `user` variant, removes PcRoot and its policy from the build, and sets the validation boot arguments to SELinux enforcing. Use the [upstream build instructions](https://github.com/mateusseiboth/android_device_pc_x86_64#build) with the production variant. The upstream PC tree documents permissive boot while vendor policy is incomplete, so collect enforcing-boot denials and verify graphics, networking and audio on real hardware before packaging. The source patch and CI fixtures do not establish that the production image boots.

Before identifying an artifact as the final ISO, boot both installed entries with the USB detached and confirm that each uses its own data. Verify the rooted and unrooted system states, then compare Arc Home on the same display, including the shared icons, starter banners, wallpaper, widgets, fullscreen styling and remote interaction. Repeat the Home check after reboot and verify that the original recovery entry remains reachable. AK47Sports 1.7 is a named release check on installed production-unrooted Android 17. Use a private copy only after verifying the package identity and legitimate distribution. Record launch, Live Events listings, and observed audio/video playback separately.

Android's [Play Integrity verdicts](https://developer.android.com/google/play/integrity/verdicts) include device and app integrity signals in addition to observed root state. Test each required app on the installed unrooted system.


## CI checkpoint at 2186b270

GitHub Actions run 48963392903 completed the existing **single-payload** installer workflow. In a virtual machine it built the hybrid ISO, checked the boot catalog and firmware starts, installed to a disposable disk, and completed two boots with the ISO detached. This remains an intermediate candidate and does not demonstrate an installed rooted/unrooted pair.

Run 48963392835 separately passed the dual-install layout fixture and production-unrooted preflight tests. The fixture verifies distinct `pc-init` system, userdata and metadata paths and rejects incomplete or root-bearing unrooted image layouts; it does not supply or boot the missing production Android 17 PC payload.

Both results are CI/virtual evidence. No new Lenovo dual installation, installed unrooted root-state check, AK47Sports validation on Android 17 PC, or playback result was produced. The single-payload ISO artifact is therefore not a final release and its download is intentionally not promoted here.

## CI checkpoint at production-source staging

At verified descendant `5fc76ffcadc0be1739e82c5756c47906a54b860d`, GitHub Actions run 49002351198 passed the installed-layout checks. CI compiled the pinned LineageOS PC mount planner, checked both installed targets and missing-payload handling, verified the production-unrooted preflight, exercised staged-payload checksums and rollback, and verified that `tools/dual-boot/lineage-pc-production.patch` applies. This is CI fixture and source-preparation evidence only; it did not build or boot the production Android 17 unrooted payload.

The companion single-payload run 49002351181 built the 5.44 GB hybrid ISO, produced SHA-256 `e76ddb99df67bfc44cc389fd9d0bc76ca46bdf7b318b274aab8346808f96f33e`, and passed boot-catalog and firmware-launch checks. Its virtual install step then timed out after 25 minutes under QEMU TCG while still at the installer boot path, so the workflow failed and intentionally skipped artifact upload. This checksum identifies only that failed intermediate CI build and is not a final-release checksum.

These runs add no physical Lenovo result: neither installed mode has completed two ISO-detached hardware boots, the production unrooted root state and separate persistent userdata remain unverified, and AK47Sports launch, listings, and playback on the installed Android 17 unrooted target remain pending.

## CI checkpoint: rooted-base recovery

At descendant `32fb7e764219ac0e591b064bb67e08d5aae6c09c`, GitHub Actions run 49025057343 restored the pinned rooted CapivaOS base from the installer build cache, verified SHA-256 `0c86cb65f63a266043e9f3907fb7d01d792aadd8856c6b8d0871a326168252cb`, and exported a 4,831,660,032-byte `base.iso` CI artifact. GitHub reports that intermediate artifact expires on 2026-12-19 at 20:59:31 UTC. It is only the rooted source payload, not a dual-mode installer or final release, so no download is promoted.

The two preceding source-preparation descendants added the pinned PcFiles network-library sources and a narrowly scoped zstd visibility patch needed by the PC container service. Installed-layout runs 49006796730 and 49007173934 both passed, including application of the updated production device-tree patch. These checks demonstrate that the source patch remains mechanically applicable; they do not demonstrate a successful Android 17 production build or boot.

No new VM or hardware boot evidence was produced. The production unrooted PC payload, two ISO-detached boots per installed mode, isolated persistent data, production root-state checks, retained recovery/Arc behavior, and installed-target AK47Sports launch/listings/playback tests remain pending.

## CI checkpoint: dual-mode visual harness

Descendants through `ac744fcc805cdd000d6a43d96b6266fe8d5ef5d6` add a three-entry installed GRUB layout and CI checks intended to prove that inserting **Android TV (Unrooted)** leaves the rooted entry and saved original recovery configuration unchanged. The harness can select the unrooted entry, require an enforcing kernel command line, reject a kernel panic, capture timed unrooted display frames, and capture the rooted Arc Home display after the persistence reboot. It also opens the recovery submenu, selects the preserved original boot configuration, and uses display capture plus OCR to require a recognizable original GRUB/LineageOS/Android TV menu. The UEFI graphical terminal is kept active with an explicit Unicode font so that the preserved text menu remains readable. Layout-fixture runs 49035285077 and 49035339615 passed the expanded menu/theme checks. Single-payload run 49065756282 passed after the first recovery-check change, but the original-menu OCR branch is gated by `TV_EXPECT_DUAL_BOOT=1` and therefore was not exercised.

This is harness and fixture progress, not a dual-mode boot result. The active candidate workflow still labels and builds a single hybrid test ISO and does not set `TV_UNROOTED_PAYLOAD` or `TV_EXPECT_DUAL_BOOT=1`; consequently the new unrooted boot and visual-comparison paths are not exercised by the current runs. Runs 49035148424, 49035285147, 49035402191 and 49036032710 subsequently completed successfully: each built the single hybrid test ISO, passed firmware launch, installed it in a VM, completed two ISO-detached boots, and uploaded its intermediate ISO. The workflow supplied neither `TV_UNROOTED_PAYLOAD` nor `TV_EXPECT_DUAL_BOOT=1`, so none exercised the unrooted boot or visual-comparison path. Do not count these passes or their artifacts as dual-mode evidence.

There is still no production Android 17 unrooted payload, no verified unrooted ordinary-app/ADB root result, no separate-data persistence result, and no physical Lenovo or AK47Sports result from these changes.

## CI checkpoint: Arc 4162 and cursor-mode Back

At descendant `35573b6d9f611d3d405c7fbbe60a16f07916aa8e`, the shared candidate updates Arc Home to signed version code 4162 (APK SHA-256 `346592a598bf9da6199f53aafee9b29e3c6c8be1dbe947b3852a9465bdd42da7`). The changes add pointer selection for Home widgets and derive widget accents from the active wallpaper. The production staging path now applies a narrowly scoped Android input-reader patch for USB receiver VID `2420`, PID `0130`, converting its cursor-mode secondary button to Android Back. The rooted permissive payload stages a separate boot-time keymap helper for the same receiver; neither mechanism is installed into the opposite security mode.

Layout run 49072855508 passed all fixture, preflight, checksum/rollback and production device-tree patch checks after these changes. Single-payload VM run 49081268573 then completed two ISO-detached boots on Android 17 under QEMU TCG. Its first installed boot reported Arc Arcticons defaults and a ready rotated wallpaper; the second reported the persistence marker, Arc version code 4162, installed Arcticons, the signature-protected Arc Icon Match permission granted, and the wallpaper rotation image ready. This remains rooted/single-payload CI evidence only. No run has verified pointer behavior, receiver Back behavior, visual parity, or the shortcut permission on the production unrooted payload or Lenovo hardware.

The source-preparation descendant `e52e9a6e7a9c5891bfc9ffb39b1e40a11123d2de` additionally gates the upstream `pc_installd`, `pc_containerd`, `pc_disksd`, `pc_adblock_apply` and `pc_netctl` permissive declarations behind `userdebug_or_eng`, so a production `user` build must compile those services without permissive domains. Layout run 49081662518 verified that the resulting production patch still applies. This does not establish that the enforcing image compiles or boots; policy denials and service behavior remain hardware acceptance work.

## Production enforcing blockers: ODM, Mesa and Gatekeeper

Descendants through `08b2a3c0410f7911b935f5d4faeecb51f7967e40` add scoped source-policy corrections for concrete enforcing-boot failure signatures: Zygote denial while loading embedded `system/vendor/odm/etc/selinux/odm_seapp_contexts`; SurfaceFlinger denial while loading Mesa's process-local `libui.so`, graphics-allocator libraries, aconfig storage library and GBM backend; denial while enumerating `/dev/dri` and using render/card nodes; missing composer-to-allocator access and DRM hotplug socket permissions; denial while reading PCI GPU identity from sysfs; incorrect labeling of the PC Lights HAL executable; system-server denial while examining the graphics device; and software Gatekeeper denial while registering `ISharedSecret/gatekeeper`. The patch labels those libraries, executables, device nodes and limited PCI identity files, connects composer to allocator, permits the hotplug socket, and enables same-process graphics use. The unrooted VM harness fails if those denial signatures recur and rejects a guest that remains on Android's first-start screen after its 120-second display capture. Layout runs through 49713293901 pass and confirm that the amended production source patch applies.

This is source and fixture evidence only. The repository contains no attached production build log, enforcing serial log, successful unrooted display capture, or installed boot proving that these policy changes resolve the failures. The production Android 17 `user` payload therefore remains blocked pending a clean build and boot; after that, two ISO-detached installed boots, separate userdata persistence, no-app/no-ADB-root checks, recovery, shared Arc UI and AK47Sports testing are still required on the Lenovo.

## Candidate UI successor: Arc 4164

Descendant `7692c597d5e4eccd78e36fcc1151057059d299af` updates the shared candidate from Arc 4162 to signed Arc 4164 (APK SHA-256 `1bc695b883bea89717fd2ad4401f9dd808c6cbf1b62ab12f7ca10936fe60ec19`). It adds Home-icon opacity and wallpaper tint controls, animated wallpaper selection, and an Arc Home screensaver with wallpaper/black/photo/slideshow/video backgrounds, dimming, clock/date and optional weather. The source is pinned in the separate Arc Launcher Development repository.

At descendant `4a45c339442f3250ca258e1ed5c0e162ca4a588d`, single-payload VM run 49713644356 completed installation and two ISO-detached Android 17 boots under QEMU TCG. The first boot reported Arc Arcticons defaults and a ready rotated wallpaper. After reboot it found the persistence marker and reported Arc version code 4164, installed Arcticons, the signature-protected Arc Icon Match permission granted, the wallpaper library and a ready rotation image. The test derives the expected version from the APK pinned into the ISO. This verifies Arc 4164 only in the rooted single-payload CI candidate; it does not exercise the new 4164 display controls, production-unrooted parity, Lenovo hardware, or the final dual-mode release.

## Dual-mode CI coverage gap

Source review at `706e01b105b66028c4e6047a0a74f5d472882c4f` found that `tv/install-ci.sh` runs the installed unrooted entry through `tv/capture-unrooted-boot.sh` once. That script attaches the installed target disk with QEMU `snapshot=on` and records serial output and display captures. Its result can support boot diagnosis. It cannot establish persistence across two unrooted boots or isolation from the rooted mode. The Arc Icon Match permission assertion in `tv/install-ci.sh` also runs only when dual mode is disabled.

Dual-mode acceptance still requires two ISO-detached boots of each installed mode with separate persistent userdata. Record approved ordinary-app UID 0 on the rooted side, the ordinary-app and ADB non-root results on the production `user` side, and the Arc shortcut permission on each. Verify the original entry and recovery and the private app test on the installed Lenovo. No new VM or physical boot was performed for this source review.

### Rooted shortcut check in dual-mode CI

The rooted guest now exercises the actual Arc Icon Match shortcut on the second installed boot in both single-payload and dual-mode CI. The VM harness requires the successful activity-resume marker in either mode. Shell syntax checks passed, and a local shell fixture with mocked Android commands exercised the first-boot skip, granted path, return to Home, and rejection of the denied path. This fixture did not run Android. A dual-payload VM run and Lenovo verification are still pending. The unrooted snapshot capture and unrooted shortcut, persistence, and root-state checks are unchanged.

## Upstream production payload check, 2026-12-26

Downloaded the official CapivaOS `lineage-pc-combined-20261225-1604.iso` from the project mirror for read-only inspection. The 2,873,075,712-byte file independently hashed to `cb2ede9b9f4140d17f148aff11d1948f3682026704bd541ed31fb01a1aa167dd`, matching the [publisher's SHA-256](https://sourceforge.net/projects/capivaos/files/android-17/lineage-pc-combined-20261225-1604.iso/download). The ISO's GRUB configuration requests `androidboot.selinux=permissive`. Its EROFS system image reports Android 17 / SDK 37 and `userdebug/test-keys`. It contains `/system/system_ext/bin/pc-rootd` and `/system/system_ext/bin/adb_root`. The production release gate rejects this image. A separate enforcing Android 17 PC `user` build is still required.

This was offline inspection of upstream media. It produced no VM or Lenovo boot, runtime root-state check, persistence result or app test.

### Android version and root-component preflight

The mounted system-image gate now requires Android release 17 and SDK 37 in addition to the production build and security properties. It also rejects the `adb_root` service binary and the `pcroot-client` helper. Seven local preflight fixtures passed, including rejection of an Android 16 `user` image, missing or conflicting version properties, and root helpers planted in a `user` image. These are filesystem fixtures. The production payload and installed Android boot validation are pending.

## Refreshed GRUB theme, 2026-12-26

At verified descendant `1d3707a50f0d46673680d779954c7187dfdced0d`, [theme preview run 51986652650](https://github.com/ashikfaisal123/Android-TV-ISO/actions/runs/51986652650) rendered the refreshed boot and recovery screens in QEMU with inert menu entries. This verifies the graphical GRUB fixture. It does not boot the original recovery system or the production unrooted entry.

[Single-payload installer run 51986652699](https://github.com/ashikfaisal123/Android-TV-ISO/actions/runs/51986652699) passed firmware launch, installation on a disposable VM disk and two boots with the ISO detached. The second boot recorded userdata marker persistence, Arc version code 4164, and successful Arc Icon Match shortcut permission. The 5,710,086,144-byte intermediate ISO's build SHA-256 and raw artifact digest both equal `c55770f109a198396620c5bdf2c4141d298694deb94e9422a35162d1f256c017`. GitHub lists intermediate artifact `17928826623` as expiring January 25, 2027 at 18:31:03 UTC. This is single-payload VM evidence. The production unrooted payload, Lenovo dual-mode checks and installed-target AK47Sports tests remain pending.

### Single-payload candidate preservation

At descendant `244669b527b9662f2bf1e605c4d9853a62313681`, [preservation run 51993917610](https://github.com/ashikfaisal123/Android-TV-ISO/actions/runs/51993917610) restored the exact raw ISO from run 51986652699 and verified that reconstructing its three parts produced 5,710,086,144 bytes with the original SHA-256 `c55770f109a198396620c5bdf2c4141d298694deb94e9422a35162d1f256c017`. The Windows reconstruction utility passed a three-part fixture and the publication job verified the uploaded asset sizes and digests. These checks preserve the existing single-payload candidate. They add no production unrooted image, Android boot, Lenovo hardware result, or installed-target app result.

## Upstream ISO refresh preflight, 2026-12-26

The newer CapivaOS `lineage-pc-combined-20261226-1213.iso` also fails the production gate. The 2,873,264,128-byte download independently hashed to `759ed048b8fedf74a4c9d018f58d7460116050dd51b56cb94d809280fe223877`, matching the [publisher's SHA-256](https://sourceforge.net/projects/capivaos/files/android-17/lineage-pc-combined-20261226-1213.iso/download). Read-only inspection found Android 17 / SDK 37 with build fingerprint `LineageOS/lineage_pc_x86_64/pc_x86_64:17/CP2A.260605.016/202612261213:userdebug/test-keys`, permissive SELinux arguments in GRUB, and bundled `adb_root` and `pc-rootd` binaries. This was an offline check. The enforcing Android 17 PC `user` payload and installed validation remain pending.

## Separate rooted Lenovo profile build, 2026-12-27

The `release/rooted-lenovo` branch at `cd5aa96cab7b9c3a5e0ebbdc3eaf3a01bb37a19a` packages Arc 2.1.42 (version code 4252) and a public Lenovo profile. [CI run 52129641124](https://github.com/ashikfaisal123/Android-TV-ISO/actions/runs/52129641124) passed boot catalog, firmware launch, packaged-launcher verification, and a comparison of the baked package manifest against its input. The published package manifest does not list AK47Sports. CI skipped the installed two-boot test for this image. This separate rooted build adds no physical Lenovo or production-unrooted result to the dual-boot audit.

## Upstream ISO refresh preflight, 2026-12-27

The official CapivaOS `lineage-pc-combined-20261227-1200.iso` fails the production gate. The 2,873,313,280-byte mirror download independently hashed to `ad3a84a52160823a4118558cd648e7576d7cc9100b28139ecd68eefa374a398a`, matching the [publisher's SHA-256](https://sourceforge.net/projects/capivaos/files/android-17/lineage-pc-combined-20261227-1200.iso/download). The EROFS system image reports Android 17 / SDK 37 and `userdebug/test-keys` with `ro.debuggable=0`. Its x86-64 fingerprint is `LineageOS/lineage_pc_x86_64/pc_x86_64:17/CP2A.260605.016/202612271200:userdebug/test-keys`. GRUB requests permissive SELinux, and the image contains `adb_root` and `pc-rootd`. An enforcing Android 17 PC `user` payload is still required.

This was read-only inspection of upstream media. VM and Lenovo boots, runtime root state, separate userdata persistence, original recovery boot and installed-target AK47Sports launch, listings and playback remain unverified for the dual-mode release.

## Uploaded neon boot-menu reference, 2026-12-27

At verified descendant `761a345df4f46209910203f93f760b30ae56f2bf`, the 1280×720 GRUB background is regenerated directly from the user's clean Neon Ink Cloud Swirl WebP and the matching cyan Android TV card identifies the rooted mode. The existing gold More Options card, cyan selected outline, 15-second countdown, unrooted shield card, recovery menu and keyboard shortcuts are retained. The change is restricted to the three GRUB artwork files and renderer. [Real GRUB preview run 52181192368](https://github.com/ashikfaisal123/Android-TV-ISO/actions/runs/52181192368) passed and captured both boot menus and both recovery menus at 1280×720 in QEMU with inert entries. Screenshot artifact 18004686229 contains the four images.

[Installer candidate run 52181192322](https://github.com/ashikfaisal123/Android-TV-ISO/actions/runs/52181192322) built one rooted payload from the same commit and passed the ISO boot catalog and firmware-launch checks. The disposable-disk installation and two ISO-detached VM boots were still in progress at this checkpoint. No production Android 17 unrooted payload or physical Lenovo test is supplied by the GRUB artwork change.

## Revised release scope, 2026-12-27

The user has retired the unrooted Android and dual-boot work. The release target is now one rooted Android 17 TV installer with the uploaded neon artwork, original recovery, 15-second countdown, functioning root, persistent userdata and existing Arc UI and shortcut features. Track [rooted installer run 52181192322](https://github.com/ashikfaisal123/Android-TV-ISO/actions/runs/52181192322) and verified descendants for release acceptance. Prior dual-mode entries remain historical evidence. Record the two ISO-detached installed boots and any runtime-root, recovery, app and hardware checks as actually observed. Deliver the raw ISO with verified SHA-256, expiry and erase warning after applicable rooted validation passes.

## Rooted neon installer validation and delivery, 2026-12-27

[CI run 52181192322](https://github.com/ashikfaisal123/Android-TV-ISO/actions/runs/52181192322) at `761a345df4f46209910203f93f760b30ae56f2bf` succeeded. It passed firmware launch, disposable-disk installation, two ISO-detached VM boots, persistent userdata marker, Android 17 SDK 37, Arc version code 4164, Arcticons defaults, wallpaper rotation image and Arc Icon Match signature permission. Installed-GRUB captures in evidence artifact 18006053608 show the neon background, rooted entry, 15-second countdown and recovery submenu with the original text boot menu option. New physical Lenovo testing, ordinary-app root approval and actual media playback remain unverified; the earlier physical `su` UID 0 reference is unchanged.

The raw [Android-TV-Intel-Installer.iso](https://github.com/ashikfaisal123/Android-TV-ISO/actions/runs/52181192322/artifacts/18006517125) is 5,709,955,072 bytes. The build SHA-256, evidence file and raw upload digest agree at `688e9992611925c4340cf2f1cf985cd81e9e3c95a661d18208ac5afe02b366ca`. GitHub lists expiry January 26, 2027 at 23:11:42 UTC. This is the requested rooted-only installer delivery with CI scope. Installation to a selected disk can erase existing data.

### 2026-12-28 rooted-only Lenovo parity correction

The owner reported the installed Neon ISO did not reproduce the original Lenovo. Run 52181192322 used commit 761a345df4f46209910203f93f760b30ae56f2bf with Arc 4164 and the generic app list. The previous green VM gate checked the embedded version instead of the latest release and did not compare the device export. Do not distribute that ISO as a Lenovo-profile match.

The separate rooted Lenovo branch at cd5aa96cab7b9c3a5e0ebbdc3eaf3a01bb37a19a used the existing pinned sanitized capture (SHA-256 fcb7419e938b324ac84b28e1caec313f93d48f486c3874a18e6f80d1783471e8), and Arc 2.1.42 / 4252, SHA-256 da64627070c028ed2a94808af0fdc10aefba576565aff012d831c5d97caa6d63, matching the newest published signed Arc release checked today. The older capture's evidence from run 52129641124 contains 30 packages and 131 exported preferences including only two explicit custom-banner keys. It does not prove the historical 44 assignments were restored, or that the capture reflects today's original Lenovo. That run skipped installed boot tests. Newer Arc source changes exist without a verified newer published signed APK.

This rooted-only correction combines the existing Neon GRUB and recovery with the captured Lenovo profile, pinned current signed Arc and matching shortcut, current rooted overlay/remote/Wi-Fi idle changes, and installs the actual package inventory on both the normal and CI first-boot paths. The CI gate checks exact installed APK bytes and split counts/versions, imports the captured preference XML before first launch, checks the captured banner keys and media, checks root state, Home, shortcut and two ISO-detached VM boots. The existing Android 17 base remains pinned. No private APK, account login, Wi-Fi credential, or unsanitized backup is included. App installation is not proof of launch or playback. No new physical tests: the cloud environment has no route to the owner's LAN. Request a LAN-connected environment and fresh export from the original Lenovo to verify current parity. Do not label the correction final until verification passes; no merge/tag/public status/email.

**Version tracking:** Every subsequent ISO gets a UTC `vYYYYMMDD-HHMMSSZ` build stamp in the delivered filename and baked provenance. Track Arc version name/code, signed SHA-256 and release timestamp separately in `arc-release.tsv`; the current published APK label is `Arc-Launcher-2.1.42-v20261227-152228Z-x86_64.apk` (release publication time, not an independently observed compiler time). Do not invent an APK build timestamp or create Git tags. Use the actual build UTC timestamp for future APKs when the signer/build environment can produce them.

### 2026-12-28 APK signing-report gate correction

[Run 52229112184](https://github.com/ashikfaisal123/Android-TV-ISO/actions/runs/52229112184), stamp `v20261228-050749Z`, at `36ec77f26e91ed2d5fb2b28740f38ba719a434ea`, and [run 52228934029](https://github.com/ashikfaisal123/Android-TV-ISO/actions/runs/52228934029) both stopped before ISO construction at the certificate report comparison. Both had verified the public profile hash and Arc 2.1.42 / 4252 APK hash. Independent offline inspection of the release APK preserved in run 52129641124's evidence and the branch shortcut APK (SHA-256 `ae8e1f53aef32a866ec8a48539a21fdeb3407a2b747f45c383acede390050ac1`) extracted matching X.509 signer DER fingerprints from APK signing blocks: `1f8ad44fd94fb3ab02094b6bf82cdab6523a81956614315d2c5f15dc8dd09cf6`. The shortcut's v1, v2 and v3 signer fingerprints also agree. This read-only inspection identifies certificate bytes, not a complete signature verification or Android permission test. The CI gate now verifies each signature using apksigner, filters only actual APK signer certificate SHA-256 fields (not source-stamp certificate/report text), requires exactly one distinct signer and compares both against the same known certificate fingerprint. Both full reports and normalized fingerprints are retained in evidence. No ISO or installed tests from the failed runs; no raw ISO hash or expiry. Latest published signed Arc remains 2.1.42 (4252), release stamp `v20261227-152228Z`. No newer signed 2.1.43 publication observed; newer source remains at `5c27a023d4f5b1e4c5d8c7811b64e2ec4b5e661b`.
