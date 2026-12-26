## Android 17 TV — Neon boot menu (tested rooted installer)

This prerelease preserves the **exact original ISO** produced by the successful [installer build and installation tests](https://github.com/ashikfaisal123/Android-TV-ISO/actions/runs/51986652699) at commit `1d3707a50f0d46673680d779954c7187dfdced0d`. It is not a rebuild.

- New vivid neon GRUB background, large color-coded boot icons, and accessible keyboard guidance.
- Verified BIOS/UEFI startup, fresh virtual disk installation, graphical countdown and recovery navigation, two ISO-detached boots, and Android 17 / Arc Launcher verification.
- Rooted, single-boot candidate. The dual-boot production payload and physical Lenovo validation are not part of this release.

### One-click Windows download and reconstruction

Download **Reconstruct-Android-TV-ISO.cmd** and double-click it in a folder on a drive with at least 12 GB free (NTFS or exFAT, not FAT32). It downloads the three public release parts (or reuses already downloaded parts in the same folder), verifies each SHA-256, concatenates them, and verifies the resulting ISO. It does not install the OS, modify system settings, or delete the parts. If interrupted during a download, rerun it to resume.

Manual alternative: download all three `.part01`–`.part03` files into the same folder and run the script. No GitHub sign-in is required for these public release assets.

Original ISO: 5,710,086,144 bytes; SHA-256:

```
c55770f109a198396620c5bdf2c4141d298694deb94e9422a35162d1f256c017
```

The JSON manifest and SHA256SUMS.txt contain the part checksums and source artifact identity.
