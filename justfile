# TIER IV Automotive HDR Camera - System Configuration
# Usage: just <recipe>
# Run `just --list` to see all available recipes

# Default recipe
default:
    @just --list

# =============================================================================
# System Information
# =============================================================================

# Show system and driver information
info:
    @echo "=== System Information ==="
    @uname -a
    @echo ""
    @echo "=== Device Model ==="
    @cat /proc/device-tree/model 2>/dev/null | tr -d '\0' && echo ""
    @echo ""
    @echo "=== L4T Version ==="
    @head -1 /etc/nv_tegra_release 2>/dev/null || echo "Not found"
    @echo ""
    @echo "=== TIER IV Driver ==="
    @dpkg -l | grep tier4 || echo "Not installed"
    @echo ""
    @echo "=== Loaded Modules ==="
    @lsmod | grep -E "tier4|max92|isx021|imx490|imx728" || echo "No camera modules loaded"
    @echo ""
    @echo "=== Video Devices ==="
    @ls /dev/video* 2>/dev/null || echo "No video devices found"

# Scan I2C buses for GMSL devices
i2c-scan:
    @echo "=== I2C Bus 2 (Camera) ==="
    sudo i2cdetect -y 2
    @echo ""
    @echo "Expected addresses:"
    @echo "  0x48 - MAX9296 deserializer"
    @echo "  0x59 - MAX96712 deserializer (NOT supported)"
    @echo "  0x70 - TCA9546/TCA9548 I2C mux"

# Show kernel messages related to cameras
dmesg-camera:
    dmesg | grep -iE "tier4|isx021|imx490|imx728|max9295|max9296|gmsl|nvcsi|vi-" | tail -50

# =============================================================================
# DTS Generator
# =============================================================================

# Generate DTS for 2x C1 cameras (default configuration)
generate-dts-2c1:
    cd tools/dts_generator && python3 make_overlay_dts_orin-devkit-r36.py R36.4.0 -2 C1

# Generate DTS for 4x C1 + 4x C2 cameras
generate-dts-4c1-4c2:
    cd tools/dts_generator && python3 make_overlay_dts_orin-devkit-r36.py R36.4.0 -4 C1 -4 C2

# Generate DTS for 8x C1 cameras
generate-dts-8c1:
    cd tools/dts_generator && python3 make_overlay_dts_orin-devkit-r36.py R36.4.0 -8 C1

# Generate DTS for 8x C2 cameras
generate-dts-8c2:
    cd tools/dts_generator && python3 make_overlay_dts_orin-devkit-r36.py R36.4.0 -8 C2

# Generate DTS for 8x C3 cameras
generate-dts-8c3:
    cd tools/dts_generator && python3 make_overlay_dts_orin-devkit-r36.py R36.4.0 -8 C3

# Generate custom DTS (usage: just generate-dts-custom "-4 C1 -4 C2")
generate-dts-custom args:
    cd tools/dts_generator && python3 make_overlay_dts_orin-devkit-r36.py R36.4.0 {{args}}

# Preview DTS output to stdout
preview-dts args:
    cd tools/dts_generator && python3 make_overlay_dts_orin-devkit-r36.py R36.4.0 {{args}} -o -

# =============================================================================
# DTB Compilation and Installation
# =============================================================================

# Base DTB file (auto-detected for Orin DevKit)
base_dtb := "/boot/kernel_tegra234-p3737-0000+p3701-0005-nv.dtb"
output_dtb := "/boot/kernel_tegra234-p3737-0000+p3701-0005-nv-camera.dtb"

# Compile DTS to DTBO
compile-dtbo dts_file:
    dtc -O dtb -o /tmp/tier4-overlay.dtbo -@ {{dts_file}}
    @echo "Created /tmp/tier4-overlay.dtbo"

# Test merge overlay with base DTB (dry run)
test-merge:
    @echo "Testing overlay merge..."
    fdtoverlay -o /tmp/test-merged.dtb -i {{base_dtb}} /tmp/tier4-overlay.dtbo
    @echo "Validating merged DTB..."
    dtc -I dtb -O dts /tmp/test-merged.dtb > /dev/null && echo "DTB is valid"

# Install merged DTB to /boot (requires sudo)
install-dtb:
    @echo "Installing DTB..."
    sudo cp /tmp/test-merged.dtb {{output_dtb}}
    @echo "Installed to {{output_dtb}}"
    @echo ""
    @echo "IMPORTANT: Update /boot/extlinux/extlinux.conf with:"
    @echo "  FDT {{output_dtb}}"
    @echo ""
    @echo "Run 'just setup-extlinux' to configure boot entries"

# Full DTB build pipeline for 2x C1 cameras
build-dtb-2c1: generate-dts-2c1
    #!/usr/bin/env bash
    set -euo pipefail
    cd tools/dts_generator
    dts_file=$(ls -t tier4-*-orin-devkit-*.dts 2>/dev/null | head -1)
    if [ -z "$dts_file" ]; then
        echo "Error: No DTS file found"
        exit 1
    fi
    echo "Compiling $dts_file..."
    dtc -O dtb -o /tmp/tier4-overlay.dtbo -@ "$dts_file"
    echo "Merging with base DTB..."
    fdtoverlay -o /tmp/test-merged.dtb -i {{base_dtb}} /tmp/tier4-overlay.dtbo
    echo "Validating..."
    dtc -I dtb -O dts /tmp/test-merged.dtb > /dev/null && echo "DTB is valid"
    echo ""
    echo "Ready to install. Run: just install-dtb"

# =============================================================================
# Boot Configuration
# =============================================================================

# Backup current extlinux.conf
backup-extlinux:
    sudo cp /boot/extlinux/extlinux.conf /boot/extlinux/extlinux.conf.backup.$(date +%Y%m%d_%H%M%S)
    @echo "Backup created"

# Show current extlinux.conf
show-extlinux:
    cat /boot/extlinux/extlinux.conf

# Setup extlinux.conf with backup entry (interactive)
setup-extlinux:
    @echo "This will modify /boot/extlinux/extlinux.conf"
    @echo "Current config:"
    @cat /boot/extlinux/extlinux.conf
    @echo ""
    @echo "TODO: Interactive setup not implemented yet"
    @echo "Please manually edit /boot/extlinux/extlinux.conf to add:"
    @echo ""
    @echo "LABEL primary"
    @echo "      MENU LABEL primary kernel (with camera DTB)"
    @echo "      LINUX /boot/Image"
    @echo "      INITRD /boot/initrd"
    @echo "      FDT {{output_dtb}}"
    @echo "      APPEND \${cbootargs} root=/dev/mmcblk0p1 rw rootwait rootfstype=ext4 ..."
    @echo ""
    @echo "LABEL backup"
    @echo "      MENU LABEL backup kernel (original - SAFE)"
    @echo "      LINUX /boot/Image"
    @echo "      INITRD /boot/initrd"
    @echo "      FDT {{base_dtb}}"
    @echo "      APPEND \${cbootargs} root=/dev/mmcblk0p1 rw rootwait rootfstype=ext4 ..."

# =============================================================================
# Driver Management
# =============================================================================

# Check DKMS status
dkms-status:
    sudo dkms status | grep tier4 || echo "No TIER IV DKMS modules found"

# Rebuild DKMS modules
dkms-rebuild:
    @echo "Rebuilding TIER IV camera modules..."
    sudo dkms remove tier4-camera-gmsl/2.1.0 --all 2>/dev/null || true
    sudo dkms add /usr/src/tier4-camera-gmsl-2.1.0
    sudo dkms build tier4-camera-gmsl/2.1.0
    sudo dkms install tier4-camera-gmsl/2.1.0

# Load camera modules manually
load-modules:
    sudo modprobe tier4_max9296
    sudo modprobe tier4_max9295
    sudo modprobe tier4_isx021
    @echo "Modules loaded. Check with: lsmod | grep tier4"

# Unload camera modules
unload-modules:
    sudo modprobe -r tier4_isx021 2>/dev/null || true
    sudo modprobe -r tier4_imx490 2>/dev/null || true
    sudo modprobe -r tier4_imx728 2>/dev/null || true
    sudo modprobe -r tier4_max9295 2>/dev/null || true
    sudo modprobe -r tier4_max9296 2>/dev/null || true
    sudo modprobe -r tier4_gw5300 2>/dev/null || true
    @echo "Modules unloaded"

# =============================================================================
# Package Building
# =============================================================================

# Install build dependencies
install-build-deps:
    sudo apt update
    sudo apt install -y make build-essential debhelper debmake devscripts dkms

# Build debian package
build-package:
    dpkg-buildpackage -b -rfakeroot -us -uc
    @echo ""
    @echo "Package built. Find it at:"
    @ls -la ../*.deb 2>/dev/null | tail -5

# Clean build artifacts
clean:
    rm -f tools/dts_generator/*.dts
    rm -f tools/dts_generator/*.dtbo
    rm -f /tmp/tier4-overlay.dtbo
    rm -f /tmp/test-merged.dtb
    @echo "Cleaned build artifacts"

# =============================================================================
# Safety / Recovery
# =============================================================================

# Verify system is ready for DTB changes
pre-flight-check:
    @echo "=== Pre-flight Check ==="
    @echo ""
    @echo "1. Base DTB exists:"
    @ls -la {{base_dtb}} 2>/dev/null && echo "   OK" || echo "   MISSING!"
    @echo ""
    @echo "2. dtc installed:"
    @which dtc > /dev/null && echo "   OK" || echo "   MISSING! Install with: sudo apt install device-tree-compiler"
    @echo ""
    @echo "3. fdtoverlay installed:"
    @which fdtoverlay > /dev/null && echo "   OK" || echo "   MISSING!"
    @echo ""
    @echo "4. Serial console recommended for recovery"
    @echo "   Connect to debug UART at 115200 baud"
    @echo ""
    @echo "5. Backup boot entry configured:"
    @grep -q "LABEL backup" /boot/extlinux/extlinux.conf 2>/dev/null && echo "   OK" || echo "   NOT CONFIGURED! Run: just setup-extlinux"

# Restore original DTB (emergency recovery)
restore-original:
    @echo "Restoring original DTB..."
    sudo cp {{base_dtb}} {{output_dtb}}
    @echo "Done. Reboot to apply."

# Shutdown (not reboot) - required after DTB changes
shutdown:
    @echo "Shutting down... Power on manually after shutdown completes."
    sudo shutdown -h now
