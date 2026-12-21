#
# Copyright (C) 2026 The LineageOS Project
#
# SPDX-License-Identifier: Apache-2.0
#

# G0345D ships its own Android 7 mm-camera stack; tell common vendor makefile
# to skip the legacy g0215d/g0245d camera prebuilts that collide with our copies.
GREE_G0345D_CAMERA_STACK := true

# Inherit from g0345d device
$(call inherit-product, device/gree/g0345d/device.mk)

# GREE bring-up: force USB debugging / no adb auth by default.
WITH_ADB_INSECURE := true

# Inherit some common Lineage stuff.
$(call inherit-product, vendor/lineage/config/common_full_phone.mk)

# Device identifier. This must come after all inclusions.
PRODUCT_NAME := lineage_g0345d
PRODUCT_DEVICE := g0345d
PRODUCT_BRAND := GREE
PRODUCT_MODEL := G0345D
PRODUCT_MANUFACTURER := GREE

# Stock identity from G0345D build.prop (Android 7.1.2 N2G47H).
PRODUCT_BUILD_PROP_OVERRIDES += \
    BuildDesc="GREE/G0345D/G0345D:7.1.2/N2G47H/:user/dev-keys"

BUILD_FINGERPRINT := "GREE/G0345D/G0345D:7.1.2/N2G47H/:user/dev-keys"

TARGET_VENDOR := gree

# Display: single-DSI 1080x2160 (18:9), stock ro.sf.lcd_density=403 -> 400dpi.
TARGET_SCREEN_HEIGHT := 2160
TARGET_SCREEN_WIDTH := 1080
PRODUCT_AAPT_CONFIG := normal
PRODUCT_AAPT_PREF_CONFIG := 400dpi
