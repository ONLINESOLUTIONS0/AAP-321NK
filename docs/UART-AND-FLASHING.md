# AAP-321NK UART Inspection & Cold-Boot Handoff Guide

## 1. UART Pinout & Voltage Safety Check (Multimeter First!)

The serial console on AAP-321NK runs at **`115200 8N1`** (`console=ttyMSM0,115200n8`).

Before soldering or attaching jumpers to an unpopulated 3-pin or 4-pin PCB header near the SoC/shield:

1. **Find `GND` (Router OFF):** Use multimeter continuity mode between the metal Ethernet RJ-45 shield and each header pad — the pad that beeps (`~0 Ω`) is **`GND`**.
2. **Measure Logic Voltage (Router ON, DC Volts):** Check the remaining pins referenced to `GND`:
   - **Check whether high level is `1.8V` or `3.3V`!** Some Qualcomm IPQ5018 (`AP-MP03.x`) boards run `1.8V` LVTTL UART instead of `3.3V`. Never connect a `3.3V` USB-TTL `TX` line directly to a `1.8V` SoC pin without confirming the voltage level (use a `1.8V` adapter or resistive divider/level shifter if `1.8V`).
   - **`TX` (Router -> PC):** Voltage fluctuates rapidly around `1.8V` or `3.3V` during boot output -> connect to USB-TTL **`RX`**.
   - **`RX` (PC -> Router):** Steady low/pull-up level -> connect to USB-TTL **`TX`** (through level matching if `1.8V`).
   - **`VCC` (Steady `3.3V`):** Leave **disconnected**. Never power the router from USB-TTL.

## 2. Dual-Slot NAND Rule (`mtd18` vs `mtd19`)

- Signed `U-Boot` (`0:APPSBL`) always boots the **active** stock slot (`mtd18 rootfs` = Slot A, or `mtd19 rootfs_1` = Slot B).
- **Never overwrite the active stock slot.** Flash `openwrt-...-squashfs-factory.ubi` only to the **inactive** slot, and boot it with the matching DTB (`owrt_mem.dtb` for Slot B `rootfs_1`, or `owrt_mem.slotA.dtb` for Slot A `rootfs`).
- If active stock is Slot B (`HJL.K95` variant), use `owrt_mem.slotA.dtb` (`ubi.mtd=rootfs`). If active stock is Slot A (`JJM.I34` variant), use `owrt_mem.dtb` (`ubi.mtd=rootfs_1`).
- `/etc/init.d/handoff-ack` (`S00`) is built into ABSNet images so `/configs/handoff.ack` increments automatically on boot and keeps the stock hook armed cleanly while auto-disarming on failure.

## 3. Restore Full `30 dBm` Wi-Fi TX Power

Generic upstream `ath11k` board files limit 5 GHz TX power to `22 dBm`. Once booted in mainline OpenWrt, run:

```sh
absnet-wifi-bdf-fix
reboot
```

This pulls your unit's own factory `bdwlan.b24` and `qcn6122/bdwlan.b60` from the untouched stock `wifi_fw` UBI volume and verifies MD5 checksums.
