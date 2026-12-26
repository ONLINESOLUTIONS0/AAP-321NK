# ABSNet Light Core — Airtel / Nokia AAP-321NK

ABSNet Light Core build configuration and overlays for the **Airtel / Nokia AAP-321NK** (`Qualcomm IPQ5018`, Dual-core ARM Cortex-A53 `aarch64`, 512 MB RAM / ~366 MiB usable, Wi-Fi 6 `IPQ5018` + `QCN6122`, `QCA8337` switch + `gmac0` GE-PHY WAN).

> **Important Hardware Distinction:** This is **not** a GPON optical ONT and is **not** compatible with `EcoNet EN751221/EN7528` (`Nokia G-140W-F` / `G-2425G`) images.

## Architecture & Upstream Credit

- OpenWrt target patches (`0001..0003`) are sourced from [AKoo7/openwrt (`add-airtel-aap321nk`)](https://github.com/AKoo7/openwrt/tree/add-airtel-aap321nk) on upstream commit `19ff245b9233060bcbf55ec50cc3086d4348b72c` (Linux `6.18`).
- Cold-boot TrustZone handoff (`SMC 0x0200010F`) uses [AKoo7/aap321nk-handoff](https://github.com/AKoo7/aap321nk-handoff) (GPL-2.0) because fused Qualcomm Secure Boot only autoboots RSA-signed vendor firmware.

## Why Light Core Profile

Per community testing ([rootuserafk/AAP321NK-OpenWrt](https://github.com/rootuserafk/AAP321NK-OpenWrt)), `ath11k` Wi-Fi 6 drivers leave ~366 MiB usable RAM. `configs/aap321nk.diffconfig` keeps ABSNet Cortex UI, Multi-WAN, WireGuard, SQM QoS, and DDNS while intentionally omitting RAM-heavy daemons (`AdGuard Home`, `Tailscale`, `ksmbd`, `rrdtool`).

## First-Boot & Wi-Fi Defaults

- Default LAN Gateway: `192.168.1.254/24` with bridge STP disabled (`92-absnet-network`).
- Default Wi-Fi (`93-absnet-wifi`): `ABSNet-2.4G` / `ABSNet-5G`, country `IN`, passphrase `12345678`.
- After booting OpenWrt, run `absnet-wifi-bdf-fix && reboot` to extract the factory `board.bin` limits from stock `wifi_fw` and unlock full `30 dBm` TX power.

See [docs/UART-AND-FLASHING.md](docs/UART-AND-FLASHING.md) for safe UART multimeter verification, U-Boot/NAND slot rules (`mtd18` vs `mtd19`), and handoff deployment.
