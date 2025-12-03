# CLAUDE.md - TIER IV Automotive HDR Camera Driver

## Project Overview

V4L2 camera drivers for TIER IV Automotive HDR Cameras (C1/C2/C3) on NVIDIA Jetson platforms. Includes kernel modules for camera sensors and GMSL2 SerDes, plus device tree overlay generators.

## Quick Start

```bash
# Install pre-built package
sudo dpkg -i tier4-camera-gmsl_2.1.0_arm64.deb

# Use justfile for common tasks
just --list              # Show all available commands
just info                # Show system and driver info
just build-dtb-2c1       # Generate and compile DTB for 2x C1 cameras
just pre-flight-check    # Verify system ready for DTB changes
```

## Build from Source

```bash
sudo apt install make build-essential debhelper debmake devscripts dkms
dpkg-buildpackage -b -rfakeroot -us -uc
ls ../*.deb
```

## Project Structure

```
tier4_automotive_hdr_camera/
├── drivers/                    # Kernel module source (DKMS)
│   ├── tier4-isx021.c         # C1 camera sensor driver
│   ├── tier4-imx490.c         # C2 camera sensor driver
│   ├── tier4-imx728.c         # C3 camera sensor driver
│   ├── tier4-max9295.c        # GMSL2 serializer driver
│   ├── tier4-max9296.c        # GMSL2 deserializer driver
│   └── tier4-gw5300.c         # ISP driver for C2/C3
├── tools/dts_generator/        # Device tree overlay generator
│   ├── dts_generator/         # Python package
│   │   ├── camera.py          # Camera node definitions
│   │   ├── devicetree.py      # DT node/fragment classes
│   │   ├── gmsl.py            # SerDes node generators
│   │   ├── media_graph.py     # VI/NVCSI endpoint connections
│   │   ├── options.py         # CLI argument parsing
│   │   ├── tegra_nvcsi.py     # NVCSI channel config
│   │   └── tegra_vi.py        # VI port config
│   ├── make_overlay_dts_*.py  # Platform-specific generators
│   └── dtsi/                  # Base overlay templates
└── debian/                     # Debian packaging
```

## DTS Generator Commands

```bash
cd tools/dts_generator

# Generate DTS overlay for specific camera configuration
python3 make_overlay_dts_orin-devkit-r36.py R36.4.0 -2 C1        # 2x C1 cameras
python3 make_overlay_dts_orin-devkit-r36.py R36.4.0 -4 C1 -4 C2  # 4x C1 + 4x C2
python3 make_overlay_dts_orin-devkit-r36.py R36.4.0 -8 C3        # 8x C3 cameras

# Output to stdout for inspection
python3 make_overlay_dts_orin-devkit-r36.py R36.4.0 -2 C1 -o -

# Compile DTS to DTBO
dtc -O dtb -o output.dtbo -@ tier4-*.dts

# Merge overlay with base DTB
fdtoverlay -o merged.dtb -i /boot/kernel_*.dtb overlay.dtbo

# Validate merged DTB
dtc -I dtb -O dts merged.dtb > /dev/null && echo "Valid"
```

## Platform Support

| Generator Script | Platform | Deserializer | Notes |
|-----------------|----------|--------------|-------|
| `make_overlay_dts_orin-devkit-r36.py` | AGX Orin DevKit | 4x MAX9296 | R36.x (JetPack 6) |
| `make_overlay_dts_orin-devkit.py` | AGX Orin DevKit | 4x MAX9296 | R35.x (JetPack 5) |
| `make_overlay_dts_roscube-orin.py` | RQX-59G / AFE-R750 | 4x MAX9296 | Orin-based |
| `make_overlay_dts_roscube.py` | RQX-58G | 4x MAX9296 | Xavier-based |
| `make_overlay_dts_xavier-devkit.py` | AGX Xavier DevKit | 4x MAX9296 | Legacy |

**Note**: Advantech AFE-R750 uses the same generator as ADLINK RQX-59G (`make_overlay_dts_roscube-orin.py`).

## Camera Types

| Type | Sensor | Resolution | Compatible String |
|------|--------|------------|-------------------|
| C1 | ISX021 | 1920x1280 @ 30fps | `nvidia,tier4_isx021` |
| C2 | IMX490 | 2880x1860 @ 30fps | `nvidia,tier4_imx490` |
| C3 | IMX728 | 3840x2160 @ 20fps | `nvidia,tier4_imx728` |

## Hardware Requirements

- **Deserializer**: MAX9296 at I2C address 0x48 (via TCA9546 mux at 0x70)
- **Serializer**: MAX9295 (in camera module)
- **CSI Lanes**: 4 lanes per deserializer
- **I2C Bus**: Bus 2 (0x3180000.i2c) on Orin

**Note**: MAX96712 deserializers are NOT supported by the TIER IV driver.

## DTB Installation (Safe Procedure)

```bash
cd tools/dts_generator

# 1. Generate overlay
python3 make_overlay_dts_orin-devkit-r36.py R36.4.0 -2 C1
dtc -O dtb -o tier4-overlay.dtbo -@ tier4-*.dts

# 2. Test merge (dry run)
fdtoverlay -o /tmp/test.dtb \
    -i /boot/kernel_tegra234-p3737-0000+p3701-0005-nv.dtb \
    tier4-overlay.dtbo

# 3. Validate
dtc -I dtb -O dts /tmp/test.dtb > /dev/null && echo "DTB valid"

# 4. Install
sudo cp /tmp/test.dtb /boot/kernel_tegra234-p3737-0000+p3701-0005-nv-camera.dtb

# 5. Configure extlinux.conf with backup entry (see below), then:
sudo shutdown -h now
# Power on manually (not reboot)
```

Always create a backup boot entry in `/boot/extlinux/extlinux.conf`:

```
TIMEOUT 30
DEFAULT primary

LABEL primary
      MENU LABEL primary kernel (with camera DTB)
      LINUX /boot/Image
      FDT /boot/kernel_tegra234-p3737-0000+p3701-0005-nv-camera.dtb
      APPEND ${cbootargs} root=/dev/mmcblk0p1 rw rootwait rootfstype=ext4 ...

LABEL backup
      MENU LABEL backup kernel (original - SAFE)
      LINUX /boot/Image
      FDT /boot/kernel_tegra234-p3737-0000+p3701-0005-nv.dtb
      APPEND ${cbootargs} root=/dev/mmcblk0p1 rw rootwait rootfstype=ext4 ...
```

Use serial console (115200 baud) to select backup if primary fails.

## Diagnostics

```bash
# Check loaded modules
lsmod | grep tier4

# Scan I2C for deserializers (bus 2 for Orin)
sudo i2cdetect -y 2

# Check video devices
ls /dev/video*

# View camera driver logs
dmesg | grep -iE "tier4|isx021|imx490|imx728|max9296"
```

## Common Issues

1. **I/O failures after DTB change**: Malformed overlay; use backup boot entry
2. **No video devices**: DTB not applied or camera not detected on I2C
3. **Camera probe fails**: Check I2C addresses, deserializer power/reset GPIOs
4. **Wrong deserializer**: This driver requires MAX9296, not MAX96712
5. **Module not loading**: Run `sudo dkms status` to verify DKMS build succeeded

## Documentation

- `device_tree_presentation.pptx` - Overview slides covering:
  - What is Device Tree and how it works (DTS/DTB/DTBO concepts)
  - C1 (ISX021) camera device tree node hierarchy and data flow pipeline
  - DTS generation process with code examples
  - Safe DTB installation steps with extlinux.conf configuration

Tested on Advantech AFE-R750 (Orin-based, use `make_overlay_dts_roscube-orin.py`).

## C1 Camera Data Flow

```
C1 Camera (ISX021) → MAX9295 Serializer → [GMSL2] → MAX9296 Deserializer → [CSI-2] → NVCSI → VI → /dev/video*
```

Key device tree nodes for C1:
- `isx021_*@1a`: Image sensor node (compatible: `nvidia,tier4_isx021`)
- `max9295_*@42/60`: Serializer node (compatible: `nvidia,tier4_max9295`)
- `max9296@48`: Deserializer node (compatible: `nvidia,tier4_max9296`)
- `nvcsi/channel@N`: NVCSI channel configuration
- `tegra-capture-vi/ports/port@N`: VI port endpoints
