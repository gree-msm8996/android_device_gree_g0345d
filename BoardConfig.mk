#
# Copyright (C) 2026 The LineageOS Project
#
# SPDX-License-Identifier: Apache-2.0
#

# Inherit from common msm8996-common
-include device/gree/msm8996-common/BoardConfigCommon.mk

DEVICE_PATH := device/gree/g0345d

# Assert
TARGET_OTA_ASSERT_DEVICE := G0345D,g0345d

# Board
TARGET_BOARD_INFO_FILE := $(DEVICE_PATH)/board-info.txt

# Kernel: vendor/gree/g0345d_defconfig + g0345d-msm8996-v3-pmi8996-mtp.dts.
# Hardware: MSM8996 v3 + PMI8996 MTP, single-DSI FT8716/Xinli 1080x2160 panel,
# Synaptics DSX touch i2c12@0x4b, Goodix fingerprint SPI5, PN548 NFC, Si4705 FM,
# TFA98xx, Raon IR (GPIO126/50/11), IMX362 + S5K4E8 rear + IMX268 front cameras.
# Same clang r383902 + LLVM_IAS=1 build parameters as g0215d/g0245d.
# Qualcomm sources #include <local headers>, so bare kbuild needs extra -I paths.
# Kernel cmdline: stock G0345D boot.img baseline (cma=32M), plus Android 11
# requirements: androidboot.selinux, firmware_class.path and boot_devices.
BOARD_KERNEL_CMDLINE := console=ttyHSL0,115200,n8 androidboot.console=ttyHSL0 androidboot.hardware=qcom user_debug=31 msm_rtb.filter=0x237 ehci-hcd.park=3 lpm_levels.sleep_disabled=1 cma=32M@0-0xffffffff androidboot.selinux=enforcing firmware_class.path=/system/etc/firmware androidboot.boot_devices=soc/624000.ufshc
BOARD_VENDOR_SEPOLICY_DIRS += device/gree/g0345d/sepolicy
TARGET_KERNEL_CONFIG := vendor/gree/g0345d_defconfig
TARGET_KERNEL_CLANG_VERSION := r383902
GREE_KERNEL_INCS := drivers/bluetooth sound/soc/msm drivers/gpu/msm \
    drivers/media/platform/msm/camera_v2/common \
    drivers/media/platform/msm/camera_v2/isp \
    drivers/media/platform/msm/camera_v2/sensor/io \
    drivers/media/platform/msm/camera_v2/sensor \
    drivers/platform/msm/ipa/ipa_v2 drivers/platform/msm/mhi \
    drivers/soc/qcom drivers/video/fbdev/msm/msm_dba sound/soc/codecs
GREE_KERNEL_KCFLAGS := $(foreach d,$(GREE_KERNEL_INCS),-Ikernel/gree/msm8996/$(d))
TARGET_KERNEL_ADDITIONAL_FLAGS := LLVM_IAS=1 KCFLAGS="$(GREE_KERNEL_KCFLAGS)"

# Synaptics DSX touch (i2c12@0x4b) has no FocalTech /proc/touchpanel node.
TARGET_TAP_TO_WAKE_NODE :=

# Partitions from G0345D QFIL gpt_main*.bin + rawprogram:
#   LUN0 cache    = index 2 / sda3 = 65536 sectors  = 268435456 B
#   LUN0 userdata = rawprogram userdata region (same layout as g0245d)
#                   = 59212771328 B
#   LUN4 system   = sde18 = 786432 sectors = 3221225472 B (BoardConfigCommon)
#   LUN4 boot     = 16384 sectors = 67108864 B (BoardConfigCommon)
#   LUN4 recovery = 24320 sectors = 99614720 B (override common 64 MiB)
BOARD_BOOTIMAGE_PARTITION_SIZE := 67108864
BOARD_RECOVERYIMAGE_PARTITION_SIZE := 99614720
BOARD_CACHEIMAGE_PARTITION_SIZE := 268435456
BOARD_USERDATAIMAGE_PARTITION_SIZE := 59212771328

# vendor partition: 根据 twrp-g0345d/sde.txt 与 GoTreble/g0345d 的分区表，
# sde 条目 34 由 last_parti 改为 vendor，范围 879664..1048570（含端点）：
#   168907 扇区 x 4096 B = 691843072 B (659.8 MiB)
# 镜像大小向下取整到 BOARD_FLASH_BLOCK_SIZE(262144) 整数倍：
#   floor(691843072 / 262144) x 262144 = 691798016 B
BOARD_VENDORIMAGE_PARTITION_SIZE := 691798016
BOARD_VENDORIMAGE_FILE_SYSTEM_TYPE := ext4
TARGET_COPY_OUT_VENDOR := vendor

TARGET_VENDOR_PROP += $(DEVICE_PATH)/vendor.prop
TARGET_SYSTEM_PROP += $(DEVICE_PATH)/system.prop

# Inherit from the proprietary version
-include vendor/gree/g0345d/BoardConfigVendor.mk
