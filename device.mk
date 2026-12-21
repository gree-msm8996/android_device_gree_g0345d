#
# Copyright (C) 2026 The LineageOS Project
#
# SPDX-License-Identifier: Apache-2.0
#

# Get non-open-source specific aspects
$(call inherit-product, vendor/gree/g0345d/g0345d-vendor.mk)

# Inherit from gree msm8996-common
$(call inherit-product, device/gree/msm8996-common/msm8996.mk)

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

# Fingerprint: Goodix via G0215D fa79 ABI-closed stack + gx_fpd (stock G0345D
# firmware does not launch a daemon; hardware closure documented in
# fingerprint/BLOBS.md and treble_blobs/BLOBS.md).
PRODUCT_PACKAGES += \
    android.hardware.biometrics.fingerprint@2.0-service \
    binder_bridge

PRODUCT_COPY_FILES += \
    $(LOCAL_PATH)/fingerprint/fingerprint.qcom.so:$(TARGET_COPY_OUT_VENDOR)/lib64/hw/fingerprint.qcom.so \
    $(LOCAL_PATH)/fingerprint/libfphal.so:$(TARGET_COPY_OUT_VENDOR)/lib64/libfphal.so \
    $(LOCAL_PATH)/fingerprint/libfpservice.so:$(TARGET_COPY_OUT_VENDOR)/lib64/libfpservice.so \
    $(LOCAL_PATH)/treble_blobs/gx_fpd:$(TARGET_COPY_OUT_VENDOR)/bin/gx_fpd

# Telephony: platform radio stack from msm8996-common/radio
-include device/gree/msm8996-common/radio/radio.mk

# IR blaster: Raon controller at /dev/remote_ctrl_dev (GPIO126/50/11).
PRODUCT_PACKAGES += \
    android.hardware.ir@1.0-service.g0345d

PRODUCT_COPY_FILES += \
    frameworks/native/data/etc/android.hardware.consumerir.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.consumerir.xml

# NFC: NXP PN548 (NQ NCI on i2c_8@0x28, PM8994 GPIO12 eSE, BBCLK2 clock).
# Config and permissions from stock; HAL blob list is in proprietary-files.txt.
# TODO(nfc): msm8996-common provides android.hardware.nfc@1.1-service package;
# G0345D stock legacy libgrnfc HAL requires a matching nfc_nci HIDL wrapper
# before enforcing startup. Blobs/config are installed, service enablement TODO.
PRODUCT_COPY_FILES += \
    frameworks/native/data/etc/android.hardware.nfc.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.nfc.xml \
    frameworks/native/data/etc/android.hardware.nfc.hce.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.nfc.hce.xml \
    frameworks/native/data/etc/android.hardware.nfc.hcef.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.nfc.hcef.xml \
    $(LOCAL_PATH)/nfc/libnfc-gree.conf:$(TARGET_COPY_OUT_VENDOR)/etc/libnfc-gree.conf \
    $(LOCAL_PATH)/nfc/libnfc-gree.conf:$(TARGET_COPY_OUT_SYSTEM)/etc/libnfc-gree.conf \
    $(LOCAL_PATH)/nfc/nfcee_access.xml:$(TARGET_COPY_OUT_SYSTEM)/etc/nfcee_access.xml \
    $(LOCAL_PATH)/nfc/nfcee_access.xml:$(TARGET_COPY_OUT_SYSTEM)/etc/grnfcee_access.xml \
    $(LOCAL_PATH)/nfc/nfcee_access.xml:$(TARGET_COPY_OUT_SYSTEM)/etc/grnfcse_access.xml

# G0345D ships the newer Android 7 mm-camera platform stack from its stock
# firmware; the 94 prebuilt camera/lib modules inherited from msm8996-common
# would install to the same /vendor/lib paths, so drop them here and let
# vendor/gree/g0345d install the G0345D versions instead.
PRODUCT_PACKAGES := $(filter-out \
    gree_vend_libjpegdhw \
    gree_vend_libjpegdmahw \
    gree_vend_libjpegehw \
    gree_vend_libmmcamera2_c2d_module \
    gree_vend_libmmcamera2_cpp_module \
    gree_vend_libmmcamera2_frame_algorithm \
    gree_vend_libmmcamera2_iface_modules \
    gree_vend_libmmcamera2_imglib_modules \
    gree_vend_libmmcamera2_is \
    gree_vend_libmmcamera2_isp_modules \
    gree_vend_libmmcamera2_mct \
    gree_vend_libmmcamera2_pp_buf_mgr \
    gree_vend_libmmcamera2_pproc_modules \
    gree_vend_libmmcamera2_q3a_core \
    gree_vend_libmmcamera2_stats_algorithm \
    gree_vend_libmmcamera_dbg \
    gree_vend_libmmcamera_dummyalgo \
    gree_vend_libmmcamera_eebinparse \
    gree_vend_libmmcamera_eeprom_util \
    gree_vend_libmmcamera_eztune_module \
    gree_vend_libmmcamera_hdr_gb_lib \
    gree_vend_libmmcamera_hvx_add_constant \
    gree_vend_libmmcamera_hvx_grid_sum \
    gree_vend_libmmcamera_hvx_zzHDR \
    gree_vend_libmmcamera_imglib \
    gree_vend_libmmcamera_imglib_faceproc_adspstub \
    gree_vend_libmmcamera_isp_abf47 \
    gree_vend_libmmcamera_isp_aec_bg_stats47 \
    gree_vend_libmmcamera_isp_bf_stats47 \
    gree_vend_libmmcamera_isp_bg_stats46 \
    gree_vend_libmmcamera_isp_bhist_stats44 \
    gree_vend_libmmcamera_isp_black_level47 \
    gree_vend_libmmcamera_isp_bpc47 \
    gree_vend_libmmcamera_isp_cac47 \
    gree_vend_libmmcamera_isp_chroma_enhan40 \
    gree_vend_libmmcamera_isp_chroma_suppress40 \
    gree_vend_libmmcamera_isp_clamp_encoder40 \
    gree_vend_libmmcamera_isp_clamp_video40 \
    gree_vend_libmmcamera_isp_clamp_viewfinder40 \
    gree_vend_libmmcamera_isp_color_correct46 \
    gree_vend_libmmcamera_isp_color_xform_encoder46 \
    gree_vend_libmmcamera_isp_color_xform_video46 \
    gree_vend_libmmcamera_isp_color_xform_viewfinder46 \
    gree_vend_libmmcamera_isp_cs_stats46 \
    gree_vend_libmmcamera_isp_demosaic47 \
    gree_vend_libmmcamera_isp_demux40 \
    gree_vend_libmmcamera_isp_fovcrop_encoder46 \
    gree_vend_libmmcamera_isp_fovcrop_video46 \
    gree_vend_libmmcamera_isp_fovcrop_viewfinder46 \
    gree_vend_libmmcamera_isp_gamma44 \
    gree_vend_libmmcamera_isp_gic46 \
    gree_vend_libmmcamera_isp_gtm46 \
    gree_vend_libmmcamera_isp_hdr46 \
    gree_vend_libmmcamera_isp_hdr_be_stats46 \
    gree_vend_libmmcamera_isp_ihist_stats46 \
    gree_vend_libmmcamera_isp_linearization40 \
    gree_vend_libmmcamera_isp_ltm47 \
    gree_vend_libmmcamera_isp_mce40 \
    gree_vend_libmmcamera_isp_mesh_rolloff44 \
    gree_vend_libmmcamera_isp_pedestal_correct46 \
    gree_vend_libmmcamera_isp_rs_stats46 \
    gree_vend_libmmcamera_isp_scaler_encoder46 \
    gree_vend_libmmcamera_isp_scaler_video46 \
    gree_vend_libmmcamera_isp_scaler_viewfinder46 \
    gree_vend_libmmcamera_isp_sce40 \
    gree_vend_libmmcamera_isp_snr47 \
    gree_vend_libmmcamera_isp_sub_module \
    gree_vend_libmmcamera_pdaf \
    gree_vend_libmmcamera_pdafcamif \
    gree_vend_libmmcamera_ppbase_module \
    gree_vend_libmmcamera_thread_services \
    gree_vend_libmmcamera_tintless_algo \
    gree_vend_libmmcamera_tintless_bg_pca_algo \
    gree_vend_libmmcamera_tuning \
    gree_vend_libmmcamera_tuning_lookup \
    gree_vend_libmmjpeg \
    gree_vend_libmmqjpeg_codec \
    gree_vend_libmmqjpegdma \
    gree_vend_libqomx_jpegdec \
    gree_vend_libqomx_jpegenc \
    gree_vend_libqomx_jpegenc_pipe \
    gree_vend_libsensor1 \
,$(PRODUCT_PACKAGES))
