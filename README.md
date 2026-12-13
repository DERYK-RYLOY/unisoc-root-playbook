<p align="center">
  <img src="assets/floating-logos.svg" alt="Floating itel, Android and Magisk root icons" width="720">
</p>

<h1 align="center">Unisoc / Spreadtrum Root Playbook</h1>

<p align="center">
  <strong>A field-tested, evidence-based guide to unlocking the bootloader and installing Magisk root on itel / Tecno / Infinix phones powered by UNISOC (Spreadtrum) chipsets.</strong>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/device-itel%20A665L%20(A70)-FF073C?style=for-the-badge" alt="Device">
  <img src="https://img.shields.io/badge/chipset-UNISOC%20SC9863A-8A2BE2?style=for-the-badge" alt="Chipset">
  <img src="https://img.shields.io/badge/android-13-3DDC84?style=for-the-badge" alt="Android">
  <img src="https://img.shields.io/badge/root-Magisk%2031.1-4ADE80?style=for-the-badge" alt="Magisk">
  <img src="https://img.shields.io/badge/status-verified%20root-brightgreen?style=for-the-badge" alt="Verified">
</p>

---

## What this is

This repository documents a **real, completed root** of an itel A665L (marketed as itel A70), `sp9863a` / SC9863A, Android 13, and turns it into a reusable playbook for anyone with a similar UNISOC/Spreadtrum phone.

Nothing here is theoretical. Every command in this repo was run against a physical device, and the final state was verified twice — including after a full reboot:

```text
$ su -c id
uid=0(root) gid=0(root) groups=0(root) context=u:r:magisk:s0

$ getprop ro.boot.flash.locked
0
```

The reason this deserves a dedicated playbook: **the usual Android root advice does not work on these phones.** There is no `fastboot flashing unlock`, `fastboot` cannot reliably write partitions here, and turning on "OEM unlocking" in Developer Options does not unlock anything by itself. This guide uses the paths that actually work on this hardware class.

## The three official assets

The floating icons above are the genuine, unmodified logos — no frame, no background, just the three cutouts drifting in a gentle loop:

| Asset | File | Origin |
|---|---|---|
| itel logo | [`assets/itel-logo.svg`](assets/itel-logo.svg) | itel Mobile 2023 logo, sourced from itel-life.com via Wikimedia Commons (public-domain text logo) |
| Android robot | [`assets/android-logo.svg`](assets/android-logo.svg) | Android Open Source Project robot, Wikimedia Commons |
| Root / Magisk icon | [`assets/root-icon.png`](assets/root-icon.png) | Official square Magisk icon, Wikimedia Commons |
| Animated composition | [`assets/floating-logos.svg`](assets/floating-logos.svg) | Transparent, looping animation built from the three originals |

Attribution and license details are in [`docs/CREDITS.md`](docs/CREDITS.md).

## Start here

1. **[THE PLAYBOOK](PLAYBOOK.md)** — the complete, ordered procedure with every command, script, decision point, and safety gate. This is the main document.
2. **[Device matrix](docs/DEVICE-MATRIX.md)** — what transfers to other phones and what must be re-derived.
3. **[Troubleshooting](docs/TROUBLESHOOTING.md)** — the exact failure modes encountered and their fixes.
4. **[Scripts](scripts/)** — the automation used during the real run, generalized with variables.

## Key facts a reader should know up front

- **OEM unlocking toggle = permission, not action.** It authorizes an unlock command; it does not perform one and it does not grant root.
- **This device has no usable fastboot unlock.** `fastboot oem unlock` fails; `fastboot flashing unlock` is unknown. The unlock is done through the BootROM via `spd_dump`.
- **Entering BootROM mode physically requires a button combo.** ADB, wireless debugging, and the developer options cannot replace it. The guide explains the exact combo and why it is unavoidable.
- **Unlocking wipes user data.** Back up first. The playbook treats backups as a hard gate, not an optional step.
- **This device's fastboot `flash` hangs** on `Fetching super`. Patched boot images must be written with the BootROM tool instead.
- **Magisk v31 grants root explicitly** in the Superuser tab; `su` will be denied until the shell is granted. This is expected, not a failed root.

## Safety model

The playbook is built around three rules:

1. **Read before write.** Every destructive step is preceded by a read-only probe that confirms the port, partition, and current state.
2. **Back up before overwrite.** Original `boot_a`, `boot_b`, `init_boot_a/b`, `vbmeta_a/b`, and bootloader partitions are dumped and hashed before anything changes.
3. **Every write has a documented rollback.** A bootloop is fixed with one `spd_dump write` of the backed-up image — no buttons, no factory reset.

See [`docs/TROUBLESHOOTING.md`](docs/TROUBLESHOOTING.md#recovery-paths) for the exact rollback commands.

## Legal and warranty note

Unlocking and rooting typically void the manufacturer warranty and may affect carrier services. This documentation is for devices you own and is provided as technical reference. Verify your local laws and your device's carrier policy before proceeding. OTA updates after rooting will remove root and can re-lock the bootloader — the guide tells you how to avoid that.

## Credits

Built from the public work of the Magisk project, the `spd_dump` / spreadtrum_flash toolchain, and the community documentation of the CVE-2022-38694 BootROM signature bypass. Full list in [`docs/CREDITS.md`](docs/CREDITS.md).

---

> **Read [PLAYBOOK.md](PLAYBOOK.md) next.** It contains the complete procedure.
