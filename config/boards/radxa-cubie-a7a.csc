# Allwinner A733 (sun60iw2) octa-core 2-16GB LPDDR5, GbE, PCIe, USB, WiFi6/BT (USB AIC8800)
#
# TODO: DWC3 USB2 hub / AIC8800 enumeration is still being validated.
# Ethernet, SD boot, UART and the eMMC module are working.
BOARD_NAME="Cubie A7A"
BOARD_VENDOR="radxa"
BOARDFAMILY="sun60iw2"
BOARD_MAINTAINER=""
INTRODUCED="2026"
KERNEL_TARGET="edge"
KERNEL_TEST_TARGET="edge"
IMAGE_PARTITION_TABLE="msdos"
HAS_VIDEO_OUTPUT="no" # no mainline HDMI driver yet

BOOTCONFIG_EDGE="radxa_cubie_a7a_defconfig"
BOOT_FDT_FILE="allwinner/sun60i-a733-cubie-a7a.dtb"

# WiFi/BT is an AIC8800D80 connected over USB (not SDIO).
MODULES="aic_load_fw_usb aic8800_fdrv_usb aic_btusb_usb"
PACKAGE_LIST_BOARD="rfkill bluetooth bluez bluez-tools"
AIC8800_TYPE="usb"
enable_extension "radxa-aic8800"

# The kernel's parallel dtbs_install target can race while creating the
# vendor subdirectory. Pre-create it to keep the install step deterministic.
# The kernel's parallel dtbs_install target uses "install -D" for every DTB.
# With -j24 two jobs can try to mkdir the same vendor directory at once and
# install(1) fails with "cannot create directory .../dtbs/<vendor>". Pre-create
# every first-level dts directory so install only ever creates files, never
# directories. Applies to mainline 7.4 as well as the old 7.2 vendor tree.
function kernel_make_config__cubie_a7a_precreate_dtbs_dirs() {
	[[ -n "${kernel_dest_install_dir:-}" ]] || return 0

	local dts_root="${kernel_work_dir:-${SRC}/cache/sources/${LINUXSOURCEDIR}}/arch/arm64/boot/dts"
	local dest="${kernel_dest_install_dir}/dtbs"
	local d

	mkdir -p "${dest}"
	if [[ -d "${dts_root}" ]]; then
		for d in "${dts_root}"/*/; do
			[[ -d "${d}" ]] || continue
			mkdir -p "${dest}/$(basename "${d}")"
		done
	fi
	mkdir -p "${dest}/allwinner/overlay"
}

# Build the XuanTie E902 fan firmware and install it in the image. The
# firmware drives the 5 V fan on PL9; the mainline 7.3 kernel has no
# driver for the A733 PWM controller yet.
function post_family_tweaks_bsp__cubie_a7a_e902_fan() {
	local tool_dir="${SRC}/cache/riscv-none-elf-gcc-15.2.0-1"
	local tool_bin="${tool_dir}/bin/riscv-none-elf-"
	local tool_archive="${SRC}/cache/xpack-riscv-none-elf-gcc-15.2.0-1-linux-x64.tar.gz"
	local tool_url="https://github.com/xpack-dev-tools/riscv-none-elf-gcc-xpack/releases/download/v15.2.0-1/xpack-riscv-none-elf-gcc-15.2.0-1-linux-x64.tar.gz"
	local fw_dir="${SRC}/packages/bsp/radxa-cubie-a7a-e902-fan"

	if [[ ! -x "${tool_dir}/bin/riscv-none-elf-gcc" ]]; then
		display_alert "Cubie A7A" "Downloading the RISC-V toolchain for the E902 fan firmware" "info"
		if ! curl -fsSL -o "${tool_archive}" "${tool_url}"; then
			display_alert "Cubie A7A" "Toolchain download failed; skipping E902 fan firmware" "wrn"
			return 0
		fi
		tar xzf "${tool_archive}" -C "${SRC}/cache"
	fi

	if [[ ! -x "${tool_dir}/bin/riscv-none-elf-gcc" ]]; then
		display_alert "Cubie A7A" "RISC-V toolchain missing; skipping E902 fan firmware" "wrn"
		return 0
	fi

	display_alert "Cubie A7A" "Building the E902 fan firmware" "info"
	run_host_command_logged make -C "${fw_dir}" clean
	run_host_command_logged make -C "${fw_dir}" CORE=e902 TARGET=e902-fan CROSS_COMPILE="${tool_bin}"

	install -Dm644 "${fw_dir}/e902-fan.elf" "${destination}/lib/firmware/e902-firmware.elf"
	install -Dm644 "${fw_dir}/e902-fan.service" "${destination}/lib/systemd/system/e902-fan.service"
	install -Dm755 "${fw_dir}/e902-fan-start.sh" "${destination}/usr/local/bin/e902-fan-start.sh"
}

function post_family_tweaks__cubie_a7a_e902_fan() {
	[[ -f "${SDCARD}/lib/systemd/system/e902-fan.service" ]] || return 0
	chroot_sdcard systemctl enable e902-fan.service
}
