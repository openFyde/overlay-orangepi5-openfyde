# Build the in-tree rockchip_wlan bcmdhd driver as BOTH bus variants
# (bcmdhd_sdio.ko + bcmdhd_pcie.ko). The Orange Pi 5 family mixes SDIO
# (ap6611s/ap6256) and PCIe (ap6275p) wifi chips, but the in-tree Kconfig
# choice allows only one bus per kernel build, so run the driver's
# external-module build twice against the just-built source tree.
#
# Building inside this package is load-bearing, not a convenience:
# chipset-rk3588 kernel patches (001-altcall.patch etc.) change core
# struct layouts (thread_info/task_struct), so any module compiled
# against the unpatched checkout corrupts memory at runtime.

_bcmdhd_variant_config() {
	case "$1" in
		sdio) echo "CONFIG_BCMDHD_SDIO=y" ;;
		pcie) echo "CONFIG_BCMDHD_PCIE=y" ;;
		*) die "unknown bcmdhd variant $1" ;;
	esac
}

cros_post_src_compile_bcmdhd_dual_bus() {
	local drv_rel="drivers/net/wireless/rockchip_wlan/rkwifi/bcmdhd"
	local variant mdir
	for variant in sdio pcie ; do
		mdir="${WORKDIR}/bcmdhd_${variant}"
		rm -rf "${mdir}"
		cp -a "${S}/${drv_rel}" "${mdir}" || die
		einfo "Building bcmdhd_${variant}.ko from in-tree driver"
		# KCFLAGS: the driver Makefile's -I flags are
		# $(srctree)-relative (patch 053 keeps them that way), which
		# only resolves for in-tree builds; external M= builds need
		# the module dir's include paths supplied explicitly. The
		# const-init suppression matches clang 21 against 6.1 headers
		# (mount.h via smp_load_acquire), same as the kernel's own
		# extrawarn handling in newer trees.
		KCFLAGS="-I${mdir}/include -I${mdir} -Wno-default-const-init-unsafe" \
		kmake M="${mdir}" MODULE_NAME="bcmdhd_${variant}" \
			CONFIG_AP6XXX=m $(_bcmdhd_variant_config "${variant}") \
			modules || die "bcmdhd_${variant} build failed"
	done
}

cros_post_src_install_bcmdhd_dual_bus() {
	local ver="$(kernelrelease)"
	local dest="/lib/modules/${ver}/kernel/drivers/net/wireless/rockchip_wlan"
	insinto "${dest}"
	doins "${WORKDIR}/bcmdhd_sdio/bcmdhd_sdio.ko" \
		"${WORKDIR}/bcmdhd_pcie/bcmdhd_pcie.ko"
	# modules_install already ran its depmod; index our additions too.
	depmod -b "${D}" "${ver}" || die
}
