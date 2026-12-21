#!/bin/bash
#
# Copyright (C) 2026 The LineageOS Project
#
# SPDX-License-Identifier: Apache-2.0
#

if [ "${BASH_SOURCE[0]}" != "${0}" ]; then
    return
fi

# G0345D: vendor/gree/g0345d keeps pristine stock bytes only. Patched camera
# daemon/modules, fingerprint HAL/gx_fpd and shims live in the device tree.
# Common fixups are applied by device/gree/msm8996-common/extract-files.sh.

set -e

export DEVICE=g0345d
export DEVICE_COMMON=msm8996-common
export VENDOR=gree

"./../../${VENDOR}/${DEVICE_COMMON}/extract-files.sh" "$@"
