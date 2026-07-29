# Copyright (c) 2026 The Fyde OS Authors. All rights reserved.
# Distributed under the terms of the GPL-2

EAPI="7"

inherit linux-info

# Upstream release tag; bump this (and re-run `ebuild ... manifest`) to
# move to a newer driver drop.
BCMDHD_TAG="101.10.591.52.27-7"

DESCRIPTION="Broadcom BCMDHD sdio/pcie WiFi kernel modules (AP6XXX)"
HOMEPAGE="https://github.com/armbian/bcmdhd-dkms/"
SRC_URI="https://github.com/armbian/bcmdhd-dkms/archive/refs/tags/${BCMDHD_TAG}.tar.gz -> ${PN}-${BCMDHD_TAG}.tar.gz"
RESTRICT="mirror"

LICENSE="GPL-2"
SLOT="0"
KEYWORDS="arm64"
IUSE="kernel-6_1 kernel-6_12"

# Build-time only: we compile against the board kernel tree.
DEPEND="virtual/linux-sources"
# The driver requests chip firmware (fw_bcm43752a2*, nvram_ap6275p, ...)
# shipped by armbian-firmware under /lib/firmware.
RDEPEND="sys-kernel/armbian-firmware"

S="${WORKDIR}/bcmdhd-dkms-${BCMDHD_TAG}/src"

PATCHES=( "${FILESDIR}/01-chromiumos-config.patch" )

MODULE_VARIANTS=( sdio pcie )

# NOTE: nothing rebuilds this package when the kernel changes. After any
# kernel version or kconfig change (e.g. DEBUG_INFO_BTF_MODULES), re-emerge
# it before build-image, or the stale .ko can panic at module load.
pkg_setup() {
	if use kernel-6_12; then
		export KERNEL_DIR="/mnt/host/source/src/third_party/kernel/v6.12"
	elif use kernel-6_1; then
		export KERNEL_DIR="/mnt/host/source/src/third_party/kernel/v6.1-rockchip"
	else
		die "no supported kernel-* USE flag set for ${PN}"
	fi
	export KBUILD_OUTPUT="${ROOT}/usr/src/linux"
	# Not linux-info_pkg_setup: the CrOS eclass fork no-ops it unless
	# linux-mod is inherited, leaving KV_FULL unset.
	linux-info_get_any_version
}

src_compile() {
	local variant
	for variant in "${MODULE_VARIANTS[@]}"; do
		einfo "Building bcmdhd_${variant} ..."
		# Same clang/LLVM toolchain set the kernel builds with
		# (cros-kernel.eclass); LLVM=1 is unusable here because the
		# SDK wrappers reject unprefixed `clang` calls.
		# KCFLAGS: kernel headers trip clang 21's
		# default-const-init-unsafe under CONFIG_WERROR=y; 6.1 predates
		# the upstream Makefile.extrawarn suppression, so pass it here.
		emake LINUXDIR="${KERNEL_DIR}" ARCH=arm64 \
			CROSS_COMPILE="${CHOST}-" \
			CC="${CHOST}-clang" LD="ld.lld" \
			NM="llvm-nm" AR="llvm-ar" \
			OBJCOPY="llvm-objcopy" STRIP="llvm-strip" \
			KCFLAGS="-Wno-default-const-init-unsafe" \
			"bcmdhd_${variant}"
	done
}

src_install() {
	insinto "/lib/modules/${KV_FULL}/kernel/drivers/net/wireless/bcmdhd"
	doins bcmdhd_sdio.ko bcmdhd_pcie.ko
}

pkg_postinst() {
	# linux-mod's depmod path is broken under EAPI 7 (${D} trailing-slash
	# idiom); run depmod ourselves so bare `modprobe bcmdhd_*` keeps working.
	depmod -a -b "${ROOT:-/}" "${KV_FULL}"
}
