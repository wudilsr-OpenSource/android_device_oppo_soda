#!/bin/bash
#
# Copyright (C) 2016 The CyanogenMod Project
# Copyright (C) 2017-2022 The LineageOS Project
#
# SPDX-License-Identifier: Apache-2.0
#

set -e

DEVICE=soda
VENDOR=oppo

# Load extract_utils and do some sanity checks
MY_DIR="${BASH_SOURCE%/*}"
if [[ ! -d "${MY_DIR}" ]]; then MY_DIR="${PWD}"; fi

ANDROID_ROOT="${MY_DIR}/../../.."

HELPER="${ANDROID_ROOT}/tools/extract-utils/extract_utils.sh"
if [ ! -f "${HELPER}" ]; then
    echo "Unable to find helper script at ${HELPER}"
    exit 1
fi
source "${HELPER}"

# Default to sanitizing the vendor folder before extraction
CLEAN_VENDOR=true

KANG=
SECTION=

while [ "${#}" -gt 0 ]; do
    case "${1}" in
        -n | --no-cleanup )
                CLEAN_VENDOR=false
                ;;
        -k | --kang )
                KANG="--kang"
                ;;
        -s | --section )
                SECTION="${2}"; shift
                CLEAN_VENDOR=false
                ;;
        * )
                SRC="${1}"
                ;;
    esac
    shift
done

if [ -z "${SRC}" ]; then
    SRC="adb"
fi

function blob_fixup() {
    case "${1}" in
        vendor/lib64/libsdmcore.so)
            [ -n "$2" ] || return 0
            # PDVM00 HWEventsDRM::SetEventState: a disabled callback does not
            # cancel a queued DRM vblank. Keep it pending until HandleVSync.
            local stock=8e571611253bb1ecb137e585d3923e778151f1263be37baf6b95e6ede6d46e30
            local fixed=bd33b184bb8d6abb4a778b0af496d3bdd69861d534a91584a351c44fde52fd51
            if [[ $(sha256sum "$2") == "$stock "* ]]; then
                # ldrb w8, [x20, #0x6d]; tbz w21, #0, done; cbnz w8, done
                "${SIGSCAN}" -p "95 04 00 36 88 B6 41 39 C8 02 00 35" \
                    -P "88 B6 41 39 95 04 00 36 68 04 00 35" -f "$2" || return 1
            fi
            if [[ $(sha256sum "$2") != "$fixed "* ]]; then
                echo "Unexpected libsdmcore.so; recheck the PDVM00 vblank fixup" >&2
                return 1
            fi
            ;;
        system_ext/lib64/libwfdnative.so)
            sed -i "s/android.hidl.base@1.0.so/libhidlbase.so\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00/" "${2}"
            ;;
        vendor/lib64/hw/com.qti.chi.override.so)
            grep -q libcamera_metadata_shim.so "${2}" || "${PATCHELF}" --add-needed libcamera_metadata_shim.so "${2}"
            sed -i "s/com.oem.autotest/\x00om.oem.autotest/" "${2}"
            ;;
        vendor/lib64/vendor.qti.hardware.camera.postproc@1.0-service-impl.so)
            "${SIGSCAN}" -p "13 0A 00 94" -P "1F 20 03 D5" -f "${2}"
            ;;
        system_ext/lib64/lib-imsvideocodec.so)
            grep -q libgui_shim.so "${2}" || "${PATCHELF}" --add-needed libgui_shim.so "${2}"
            ;;
        vendor/etc/init/android.hardware.drm@1.3-service.widevine.rc)
            sed -i 's|/odm/bin/hw/android.hardware.drm@1.3-service.widevine|/vendor/bin/hw/android.hardware.drm@1.3-service.widevine|' "${2}"
            ;;
    esac
}

# Initialize the helper
setup_vendor "${DEVICE}" "${VENDOR}" "${ANDROID_ROOT}" false "${CLEAN_VENDOR}"

extract "${MY_DIR}/proprietary-files.txt" "${SRC}" "${KANG}" --section "${SECTION}"

"${MY_DIR}/setup-makefiles.sh"
