#!/usr/bin/env bash
# ABSNet Light Core OpenWrt build script for Airtel / Nokia AAP-321NK (Qualcomm IPQ5018, AArch64)
# Uses openwrt@19ff245b9233060bcbf55ec50cc3086d4348b72c + patches 0001..0003 (credit: AKoo7/openwrt)
# and bundles AKoo7/aap321nk-handoff with matched arm64 owrt_Image extracted from Stage A sysupgrade.

set -euo pipefail

TOP="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OPENWRT_DIR="${OPENWRT_DIR:-$TOP/openwrt}"
OPENWRT_URL="${OPENWRT_URL:-https://github.com/openwrt/openwrt.git}"
OPENWRT_REF="${OPENWRT_REF:-19ff245b9233060bcbf55ec50cc3086d4348b72c}"
CORTEX_REPO="${CORTEX_REPO:-https://github.com/ONLINESOLUTIONS0/Nokia-OpenWrt.git}"
HANDOFF_REPO="${HANDOFF_REPO:-https://github.com/AKoo7/aap321nk-handoff.git}"
DIST_DIR="${DIST_DIR:-$TOP/dist}"
BUILD_STAGE="${BUILD_STAGE:-all}" # all | a | b
RELEASE_TAG="${RELEASE_TAG:-local}"
BRANCH_NAME="absnet-aap321nk"
JOBS="${JOBS:-$(nproc 2>/dev/null || echo 4)}"

log() { printf '\n==> %s\n' "$*"; }
die() { printf 'build-aap321nk.sh: %s\n' "$*" >&2; exit 1; }

case "$BUILD_STAGE" in
all|a|b) ;;
*) die "invalid BUILD_STAGE='$BUILD_STAGE' (use all, a, or b)" ;;
esac

# 1. Prepare OpenWrt source tree and apply AAP-321NK support patches (0001..0003)
if [ ! -d "$OPENWRT_DIR/.git" ]; then
	log "Cloning OpenWrt at $OPENWRT_REF into $OPENWRT_DIR"
	git init -q "$OPENWRT_DIR"
	git -C "$OPENWRT_DIR" fetch -q --depth 1 "$OPENWRT_URL" "$OPENWRT_REF"
	git -C "$OPENWRT_DIR" checkout -q -b "$BRANCH_NAME" FETCH_HEAD
	log "Applying Airtel AAP-321NK OpenWrt patches (0001..0003)"
	git -C "$OPENWRT_DIR" -c user.name="ABSNet CI" -c user.email="ci@absnet.local" \
		am -q --committer-date-is-author-date "$TOP"/openwrt-patches/*.patch
else
	log "Using existing OpenWrt tree at $OPENWRT_DIR"
fi

# 2. Prepare pinned OpenWrt feeds + ABSNet luci-cortex feed
CORTEX_DIR=""
if [ -d "$TOP/../Nokia-OpenWrt/luci-cortex/packages" ]; then
	CORTEX_DIR="$(cd "$TOP/../Nokia-OpenWrt/luci-cortex/packages" && pwd)"
elif [ -d "$TOP/build/Nokia-OpenWrt/luci-cortex/packages" ]; then
	CORTEX_DIR="$(cd "$TOP/build/Nokia-OpenWrt/luci-cortex/packages" && pwd)"
elif [ "$BUILD_STAGE" != "b" ]; then
	log "Fetching ABSNet luci-cortex packages from $CORTEX_REPO"
	mkdir -p "$TOP/build"
	git clone --depth 1 --filter=blob:none --sparse "$CORTEX_REPO" "$TOP/build/Nokia-OpenWrt"
	git -C "$TOP/build/Nokia-OpenWrt" sparse-checkout set luci-cortex
	CORTEX_DIR="$TOP/build/Nokia-OpenWrt/luci-cortex/packages"
fi

cp "$TOP/configs/feeds.conf" "$OPENWRT_DIR/feeds.conf"
if [ -n "$CORTEX_DIR" ]; then
	printf 'src-link cortex %s\n' "$CORTEX_DIR" >> "$OPENWRT_DIR/feeds.conf"
fi

log "Updating and installing feeds"
(cd "$OPENWRT_DIR" && ./scripts/feeds update -a && ./scripts/feeds install -a >/dev/null)

# 3. Install ABSNet first-boot overlay files
log "Installing rootfs overlay files/"
rm -rf "$OPENWRT_DIR/files"
cp -a "$TOP/files" "$OPENWRT_DIR/files"
chmod +x "$OPENWRT_DIR"/files/etc/uci-defaults/* "$OPENWRT_DIR"/files/etc/init.d/handoff-ack \
	"$OPENWRT_DIR"/files/usr/sbin/absnet-wifi-bdf-fix 2>/dev/null || true

mkdir -p "$DIST_DIR"
OUT_DIR="$OPENWRT_DIR/bin/targets/qualcommax/ipq50xx"

# 4. Stage A: Build ABSNet Light Core SquashFS-UBI factory & sysupgrade images
if [ "$BUILD_STAGE" = "all" ] || [ "$BUILD_STAGE" = "a" ]; then
	log "Stage A: Applying configs/aap321nk.diffconfig (ABSNet Light Core)"
	cp "$TOP/configs/aap321nk.diffconfig" "$OPENWRT_DIR/.config"
	make -C "$OPENWRT_DIR" defconfig >/dev/null

	grep -q '^CONFIG_TARGET_qualcommax_ipq50xx_DEVICE_airtel_aap321nk=y$' "$OPENWRT_DIR/.config" ||
		die "airtel_aap321nk device was dropped by defconfig"
	grep -q '^CONFIG_PACKAGE_luci-app-cortex=y$' "$OPENWRT_DIR/.config" ||
		die "luci-app-cortex was dropped by defconfig (check cortex feed dependencies)"

	log "Building Stage A (.ubi + sysupgrade.bin) with -j$JOBS"
	make -C "$OPENWRT_DIR" -j"$JOBS"
	cp -f "$OUT_DIR"/*airtel_aap321nk*squashfs-factory.ubi "$DIST_DIR/"
	cp -f "$OUT_DIR"/*airtel_aap321nk*squashfs-sysupgrade.bin "$DIST_DIR/"

	# Package AKoo7/aap321nk-handoff with matched arm64 owrt_Image extracted from sysupgrade kernel FIT
	SYS_BIN="$(ls "$DIST_DIR"/*airtel_aap321nk*squashfs-sysupgrade.bin | head -n1)"
	HANDOFF_DIR="$TOP/build/aap321nk-handoff"
	if [ -f "$SYS_BIN" ]; then
		log "Fetching handoff kit ($HANDOFF_REPO) and extracting matched arm64 owrt_Image"
		rm -rf "$HANDOFF_DIR"
		git clone --depth 1 "$HANDOFF_REPO" "$HANDOFF_DIR"
		K_MEMBER="$(tar -tf "$SYS_BIN" | grep '/kernel$' | head -n1 || true)"
		[ -n "$K_MEMBER" ] || die "could not locate /kernel member inside $SYS_BIN"
		tar -xf "$SYS_BIN" -O "$K_MEMBER" > "$TOP/build/aap321nk-kvol.bin"
		python3 "$HANDOFF_DIR/tools/extract-kernel.py" "$TOP/build/aap321nk-kvol.bin" "$HANDOFF_DIR/kit/owrt_Image"
		rm -f "$TOP/build/aap321nk-kvol.bin"
		rm -rf "$HANDOFF_DIR/.git"
		tar -C "$TOP/build" -czf "$DIST_DIR/absnet-aap321nk-handoff-kit.tar.gz" aap321nk-handoff
	fi
fi

# 5. Stage B: Build U-Boot TFTP initramfs recovery image
if [ "$BUILD_STAGE" = "all" ] || [ "$BUILD_STAGE" = "b" ]; then
	log "Stage B: Applying configs/aap321nk-initramfs.diffconfig (U-Boot TFTP recovery)"
	cp "$TOP/configs/aap321nk-initramfs.diffconfig" "$OPENWRT_DIR/.config"
	make -C "$OPENWRT_DIR" defconfig >/dev/null

	grep -q '^CONFIG_TARGET_ROOTFS_INITRAMFS=y$' "$OPENWRT_DIR/.config" ||
		die "CONFIG_TARGET_ROOTFS_INITRAMFS missing after defconfig"

	log "Building Stage B (initramfs) with -j$JOBS"
	make -C "$OPENWRT_DIR" -j"$JOBS"
	cp -f "$OUT_DIR"/*airtel_aap321nk*initramfs* "$DIST_DIR/"
fi

# 6. Checksums
rm -f "$DIST_DIR/SHA256SUMS" "$DIST_DIR/SHA256SUMS.tmp"
(cd "$DIST_DIR" && sha256sum ./* > SHA256SUMS.tmp && mv SHA256SUMS.tmp SHA256SUMS)
log "Build complete ($RELEASE_TAG). Outputs in $DIST_DIR:"
ls -lh "$DIST_DIR"
cat "$DIST_DIR/SHA256SUMS"
