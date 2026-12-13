# Credits, sources, and licenses

## Logos used in the banner

| Asset | File | Source | License / note |
|---|---|---|---|
| itel Mobile logo (2023) | `assets/itel-logo.svg` | [Wikimedia Commons — Itel Mobile logo 2023.svg](https://commons.wikimedia.org/wiki/File:Itel_Mobile_logo_2023.svg), originally from [itel-life.com](https://www.itel-life.com/) | Simple text/geometry logo, public domain on Commons; **itel is a trademark of itel Mobile Limited** |
| Android robot | `assets/android-logo.svg` | [Wikimedia Commons — Android robot.svg](https://commons.wikimedia.org/wiki/File:Android_robot.svg) (Android Open Source Project) | AOSP asset; **Android is a trademark of Google LLC** |
| Magisk icon | `assets/root-icon.png` | [Wikimedia Commons — Magisk Logo.png](https://commons.wikimedia.org/wiki/File:Magisk_Logo.png) (316×316 square icon) | Magisk project; GPL-3.0 project assets |
| Animated floating icons | `assets/floating-logos.svg` | Built from the three original assets above | Transparent SMIL animation; original composition |

The logos are included as unmodified originals for identification/educational purposes. Trademark rights remain with their respective owners. This project is not affiliated with, endorsed by, or sponsored by itel Mobile, Google, or the Magisk project.

## Software and knowledge this guide depends on

- **Magisk** — [topjohnwu/Magisk](https://github.com/topjohnwu/Magisk), GPL-3.0. `boot_patch.sh`, `util_functions.sh`, and the native `magiskboot` / `magiskinit` / `magisk` / `magiskpolicy` / `busybox` binaries are extracted from the official release APK. Documentation: [topjohnwu.github.io/Magisk](https://topjohnwu.github.io/Magisk/).
- **spd_dump / spreadtrum_flash** — [TomKing062/spreadtrum_flash](https://github.com/TomKing062/spreadtrum_flash), based on [ilyakurdyukov/spreadtrum_flash](https://github.com/ilyakurdyukov/spreadtrum_flash). BootROM/FDL communication and partition read/write tooling.
- **CVE-2022-38694 BootROM signature bypass** — the `exec_addr 0x4ee8` technique that allows unsigned loaders to execute from BootROM on affected UNISOC chipsets.
- **Unisoc-SU / EngineerMode vulnerability research** — community documentation of CVE-2022-47339 and the `com.sprd.engineermode` attack surface. This alternative root path is documented for context but was not needed because the bootloader was unlocked first.
- **Wikimedia Commons** — official logo assets.

## Device documentation

- itel A70 / A665L firmware listings and build IDs were cross-checked against public firmware indexes to confirm the exact build (`A665L-SE673SBCEFHJKLMNOPQRSTUVWX-TGo-OP-260116V1755`).
- `PHONE_RESTORE` u-boot hash (`04A728B3AFC4F7AAF28ED4AB683E7FA78F7A1C7776729E9CB3793993744D7E3F`) was verified against the original u-boot dumped from the physical device.

## License of this repository

The original documentation and scripts in this repository are released under the [MIT License](../LICENSE). Third-party tools and assets keep their own licenses as listed above.
