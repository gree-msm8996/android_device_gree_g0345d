#
# Copyright (C) 2026 The LineageOS Project
#
# SPDX-License-Identifier: Apache-2.0
#

# Get non-open-source specific aspects
$(call inherit-product, vendor/gree/g0345d/g0345d-vendor.mk)

# Inherit from gree msm8996-common
$(call inherit-product, device/gree/msm8996-common/msm8996.mk)

# G0345D-specific framework resources (default gesture nav, low backlight minimum)
DEVICE_PACKAGE_OVERLAYS += \
    $(LOCAL_PATH)/overlay-lineage

# Soong namespaces
PRODUCT_SOONG_NAMESPACES += \
    $(LOCAL_PATH)

# Device init scripts
PRODUCT_PACKAGES += \
    init.target.rc

# Camera XMLs copied verbatim from G0345D stock /system/etc/camera.
# G0345D uses the Android 7 camera_config.xml layout (triple camera):
#   CameraId 0 rear  : IMX362 (csid 2) + BU63165 actuator + OIS + FUDAN FM24C64D EEPROM
#   CameraId 1 rear  : S5K4E8 (csid 0) + DW9714 actuator + FUDAN FM24C64D EEPROM
#   CameraId 2 front : IMX268 (csid 1) + DW9714 actuator + TRULY CMD016 EEPROM
CAMERA_XMLS := \
    camera_config.xml \
    csidtg_camera.xml \
    csidtg_chromatix.xml \
    imx362_chromatix.xml \
    s5k4e8_chromatix.xml \
    imx268_chromatix.xml

PRODUCT_COPY_FILES += \
    $(foreach f,$(CAMERA_XMLS),$(LOCAL_PATH)/camera/$(f):$(TARGET_COPY_OUT_VENDOR)/etc/camera/$(f))

# Patched G0345D mm-qcamera daemon / sensor / stats modules (docs: camera_blobs/BLOBS.md)
PRODUCT_COPY_FILES += \
    $(LOCAL_PATH)/camera_blobs/mm-qcamera-daemon:$(TARGET_COPY_OUT_VENDOR)/bin/mm-qcamera-daemon \
    $(LOCAL_PATH)/camera_blobs/libmmcamera2_sensor_modules.so:$(TARGET_COPY_OUT_VENDOR)/lib/libmmcamera2_sensor_modules.so \
    $(LOCAL_PATH)/camera_blobs/libmmcamera2_stats_modules.so:$(TARGET_COPY_OUT_VENDOR)/lib/libmmcamera2_stats_modules.so

# Input keylayouts: stock gpio-keys.kl + Synaptics DSX virtual/touch keys.
PRODUCT_COPY_FILES += \
    $(LOCAL_PATH)/keylayout/gpio-keys.kl:$(TARGET_COPY_OUT_VENDOR)/usr/keylayout/gpio-keys.kl \
    $(LOCAL_PATH)/keylayout/synaptics_dsx.kl:$(TARGET_COPY_OUT_VENDOR)/usr/keylayout/synaptics_dsx.kl \
    $(LOCAL_PATH)/keylayout/tiny4412-key.kl:$(TARGET_COPY_OUT_VENDOR)/usr/keylayout/tiny4412-key.kl

# Fingerprint: G0345D stock Goodix stack (G-ABI kernel driver + goodixfp TA
# through QSEECom).  Patched blobs/docs live in fingerprint/BLOBS.md.
PRODUCT_PACKAGES += \
    android.hardware.biometrics.fingerprint@2.0-service \
    binder_bridge \
    gx_fp_authd

PRODUCT_COPY_FILES += \
    $(LOCAL_PATH)/fingerprint/fingerprint.qcom.so:$(TARGET_COPY_OUT_VENDOR)/lib64/hw/fingerprint.qcom.so \
    $(LOCAL_PATH)/fingerprint/gxfingerprint.default.so:$(TARGET_COPY_OUT_VENDOR)/lib64/hw/gxfingerprint.default.so \
    $(LOCAL_PATH)/fingerprint/libfp_client.so:$(TARGET_COPY_OUT_VENDOR)/lib64/libfp_client.so \
    $(LOCAL_PATH)/fingerprint/libfpservice.so:$(TARGET_COPY_OUT_VENDOR)/lib64/libfpservice.so \
    $(LOCAL_PATH)/fingerprint/libfpnav.so:$(TARGET_COPY_OUT_VENDOR)/lib64/libfpnav.so \
    $(LOCAL_PATH)/fingerprint/stock/libfp_gf_nav.so:$(TARGET_COPY_OUT_VENDOR)/lib64/libfp_gf_nav.so \
    $(LOCAL_PATH)/treble_blobs/gx_fpd:$(TARGET_COPY_OUT_VENDOR)/bin/gx_fpd \
    $(LOCAL_PATH)/firmware/goodix/goodixfp.b00:$(TARGET_COPY_OUT_VENDOR)/etc/firmware/goodixfp.b00 \
    $(LOCAL_PATH)/firmware/goodix/goodixfp.b01:$(TARGET_COPY_OUT_VENDOR)/etc/firmware/goodixfp.b01 \
    $(LOCAL_PATH)/firmware/goodix/goodixfp.b02:$(TARGET_COPY_OUT_VENDOR)/etc/firmware/goodixfp.b02 \
    $(LOCAL_PATH)/firmware/goodix/goodixfp.b03:$(TARGET_COPY_OUT_VENDOR)/etc/firmware/goodixfp.b03 \
    $(LOCAL_PATH)/firmware/goodix/goodixfp.b04:$(TARGET_COPY_OUT_VENDOR)/etc/firmware/goodixfp.b04 \
    $(LOCAL_PATH)/firmware/goodix/goodixfp.b05:$(TARGET_COPY_OUT_VENDOR)/etc/firmware/goodixfp.b05 \
    $(LOCAL_PATH)/firmware/goodix/goodixfp.b06:$(TARGET_COPY_OUT_VENDOR)/etc/firmware/goodixfp.b06 \
    $(LOCAL_PATH)/firmware/goodix/goodixfp.flist:$(TARGET_COPY_OUT_VENDOR)/etc/firmware/goodixfp.flist \
    $(LOCAL_PATH)/firmware/goodix/goodixfp.mdt:$(TARGET_COPY_OUT_VENDOR)/etc/firmware/goodixfp.mdt

# Telephony: platform radio stack from msm8996-common/radio
-include device/gree/msm8996-common/radio/radio.mk

# IR blaster: Raon controller at /dev/remote_ctrl_dev (GPIO126/50/11).
PRODUCT_PACKAGES += \
    android.hardware.ir@1.0-service.g0345d

PRODUCT_COPY_FILES += \
    frameworks/native/data/etc/android.hardware.consumerir.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.consumerir.xml

# NFC: NXP PN548 (NQ NCI on i2c_8@0x28, PM8994 GPIO12 eSE, BBCLK2 clock).
# Config and permissions from stock; HAL blob list is in proprietary-files.txt.
# NFC: generic HIDL 1.0 passthrough wrapper over legacy nfc_nci.gree HAL.
PRODUCT_PACKAGES += \
    android.hardware.nfc@1.0-service \
    android.hardware.nfc@1.0-impl

PRODUCT_COPY_FILES += \
    frameworks/native/data/etc/android.hardware.nfc.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.nfc.xml \
    frameworks/native/data/etc/android.hardware.nfc.hce.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.nfc.hce.xml \
    frameworks/native/data/etc/android.hardware.nfc.hcef.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.nfc.hcef.xml \
    $(LOCAL_PATH)/nfc/libnfc-gree.conf:$(TARGET_COPY_OUT_VENDOR)/etc/libnfc-gree.conf \
    $(LOCAL_PATH)/nfc/libnfc-gree.conf:$(TARGET_COPY_OUT_SYSTEM)/etc/libnfc-gree.conf \
    $(LOCAL_PATH)/nfc/nfcee_access.xml:$(TARGET_COPY_OUT_SYSTEM)/etc/nfcee_access.xml \
    $(LOCAL_PATH)/nfc/nfcee_access.xml:$(TARGET_COPY_OUT_SYSTEM)/etc/grnfcee_access.xml \
    $(LOCAL_PATH)/nfc/nfcee_access.xml:$(TARGET_COPY_OUT_SYSTEM)/etc/grnfcse_access.xml

# NOTE: G0345D keeps its stock Android 7 mm-camera stack. lineage_g0345d.mk sets
# GREE_G0345D_CAMERA_STACK so vendor/gree/msm8996-common skips the legacy
# gree_vend_libmmcamera*/jpeg/sensor1 prebuilts that g0345d-vendor.mk replaces.
