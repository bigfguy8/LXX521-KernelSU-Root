#!/usr/bin/env bash
#
# Patch a stock init_boot image for the Lava Play Ultra 5G (lxx521) with
# KernelSU-Next.
#
# The stock image is never downloaded and no patched image is shipped here.
# You supply the stock image, the script verifies its hash, downloads the
# pinned KernelSU-Next tools, verifies those hashes too, and patches locally.
#
# Usage: see --help.

set -euo pipefail

# --- Pinned versions and hashes ---------------------------------------------

KSU_VERSION="v3.4.2"
KSU_BASE="https://github.com/KernelSU-Next/KernelSU-Next/releases/download/${KSU_VERSION}"

# Stock init_boot, one per supported build.
A16_STOCK_SHA="343a5fe09b0bebda4b9468da2a1402b85b5636b69f51076014e5671784d011fc"
A15_STOCK_SHA="02a681928e86ff82b37b247715b45f81c5b1d4213bbb5d5bd071303cedab2d0e"

# KernelSU-Next v3.4.2 artifacts.
LKM_NAME="aarch64_android14-6.1_kernelsu.ko"
LKM_SHA="961d2ef0e135a71d2620f10ebdc6932ff5b43069c5cf7da595fba5ab666c4b72"

KSUD_ANDROID_NAME="ksud-aarch64-linux-android"
KSUD_ANDROID_SHA="2771a2ae989b522b5d70f3288ad5a2f379488962d09c1fe11e13a745eba89362"

KSUD_HOST_NAME="ksud-x86_64-unknown-linux-musl"
KSUD_HOST_SHA="4d22f89416e7eef8f684f1ed03d2bea19da33c7d41266546e94fd7d1f6cbeca9"

MANAGER_NAME="KernelSU_Next_v3.4.2_33355-release.apk"
MANAGER_SHA="774a5511f7034a4930e881114e202319cbdc34c5aaaa5c7c6b6d2902364e4c58"

# --- Defaults ----------------------------------------------------------------

BUILD="a16"
STOCK="./init_boot.img"
OUT_DIR="./out"
KMI="android14-6.1"
KSUD=""
LKM=""
WITH_MANAGER=0

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

# --- Helpers -----------------------------------------------------------------

die() {
    printf 'error: %s\n' "$*" >&2
    exit 1
}

warn() {
    printf 'warning: %s\n' "$*" >&2
}

info() {
    printf '%s\n' "$*"
}

usage() {
    cat <<EOF
Patch a stock init_boot image for the Lava Play Ultra 5G (lxx521).

Usage:
  $(basename "$0") [options]

Options:
  --build a16|a15    Expected stock build (default: a16).
  --stock PATH       Stock init_boot.img (default: ./init_boot.img).
  --out DIR          Output directory (default: ./out).
  --kmi KMI          Kernel module interface (default: android14-6.1).
  --ksud PATH        Use an existing, hash-pinned ksud binary.
  --lkm PATH         Use an existing, hash-pinned kernelsu.ko.
  --with-manager     Also download the matching manager APK.
  -h, --help         Show this help.

Android 16 stock hash:
  ${A16_STOCK_SHA}

Android 15 stock hash:
  ${A15_STOCK_SHA}

SuSFS is not part of this image. KernelSU-Next ships it as a runtime LKM
loaded after root with "ksud susfs ..."; its status on this kernel is
UNVERIFIED. See docs/android-16-b-v09-261104.md for the test order.

This script never flashes anything.
EOF
}

hash_file() {
    if command -v sha256sum >/dev/null 2>&1; then
        sha256sum "$1" | awk '{print $1}'
    elif command -v shasum >/dev/null 2>&1; then
        shasum -a 256 "$1" | awk '{print $1}'
    else
        die "need sha256sum or shasum to verify files"
    fi
}

download() {
    local url="$1" dest="$2"

    if command -v curl >/dev/null 2>&1; then
        curl -fSL --retry 3 --retry-delay 2 -o "$dest" "$url"
    elif command -v wget >/dev/null 2>&1; then
        wget -q -O "$dest" "$url"
    else
        die "need curl or wget to download ${url##*/}"
    fi
}

fetch_verified() {
    local url="$1" dest="$2" want="$3"
    local name got

    name="$(basename "$dest")"

    if [ -f "$dest" ]; then
        got="$(hash_file "$dest")"
        if [ "$got" = "$want" ]; then
            info "ok    $name"
            return 0
        fi
        warn "$name has the wrong hash, downloading a fresh copy"
        rm -f "$dest"
    fi

    info "get   $name"
    download "$url" "${dest}.part"
    got="$(hash_file "${dest}.part")"
    if [ "$got" != "$want" ]; then
        rm -f "${dest}.part"
        die "$name hash mismatch
  got      $got
  expected $want"
    fi
    mv -f "${dest}.part" "$dest"
    info "ok    $name"
}

verify_pinned() {
    local path="$1" want="$2" label="$3" got

    [ -f "$path" ] || die "$label not found: $path"
    got="$(hash_file "$path")"
    if [ "$got" != "$want" ]; then
        die "$label is not the pinned file
  got      $got
  expected $want
Build your own patcher if you really want a different version."
    fi
}

# --- Arguments ---------------------------------------------------------------

while [ $# -gt 0 ]; do
    case "$1" in
        --build)
            BUILD="${2:?--build needs a value}"
            shift 2
            ;;
        --stock)
            STOCK="${2:?--stock needs a value}"
            shift 2
            ;;
        --out)
            OUT_DIR="${2:?--out needs a value}"
            shift 2
            ;;
        --kmi)
            KMI="${2:?--kmi needs a value}"
            shift 2
            ;;
        --ksud)
            KSUD="${2:?--ksud needs a value}"
            shift 2
            ;;
        --lkm)
            LKM="${2:?--lkm needs a value}"
            shift 2
            ;;
        --with-manager)
            WITH_MANAGER=1
            shift
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            die "unknown option: $1 (try --help)"
            ;;
    esac
done

case "$BUILD" in
    a16)
        EXPECT_STOCK="$A16_STOCK_SHA"
        OTHER_STOCK="$A15_STOCK_SHA"
        OTHER_BUILD="Android 15 (SW_V13)"
        OUT_NAME="init_boot_patched_a16_261104.img"
        SLOT_HINT="b"
        ;;
    a15)
        EXPECT_STOCK="$A15_STOCK_SHA"
        OTHER_STOCK="$A16_STOCK_SHA"
        OTHER_BUILD="Android 16 (B_V09_261104)"
        OUT_NAME="init_boot_patched_a15_sw_v13.img"
        SLOT_HINT="a"
        ;;
    *)
        die "--build must be a16 or a15"
        ;;
esac

# --- Stock image -------------------------------------------------------------

[ -f "$STOCK" ] || die "stock image not found: $STOCK
Extract init_boot.img from your own build or from the official Lava package."
[ -s "$STOCK" ] || die "stock image is empty: $STOCK"

info "build  $BUILD"
info "stock  $STOCK"

STOCK_SHA="$(hash_file "$STOCK")"
info "sha256 $STOCK_SHA"

if [ "$STOCK_SHA" = "$OTHER_STOCK" ]; then
    die "this is the ${OTHER_BUILD} stock image, not the ${BUILD} one.
Refusing to patch it: the two builds are not interchangeable."
fi

if [ "$STOCK_SHA" != "$EXPECT_STOCK" ]; then
    die "unexpected stock image
  got      $STOCK_SHA
  expected $EXPECT_STOCK
Check that the image comes from the exact build you are running."
fi

if command -v strings >/dev/null 2>&1; then
    patches="$(strings -a "$STOCK" 2>/dev/null | grep -cE 'kernelsu|ksuinit' || true)"
    if [ "${patches:-0}" -gt 3 ]; then
        die "this stock image already contains KernelSU strings; it looks patched"
    fi
fi

# --- Cross-check the local manifest -----------------------------------------

if [ -f "$REPO_DIR/SHA256SUMS" ]; then
    for h in "$A16_STOCK_SHA" "$A15_STOCK_SHA" "$LKM_SHA" \
             "$KSUD_ANDROID_SHA" "$KSUD_HOST_SHA" "$MANAGER_SHA"; do
        if ! grep -qi "^${h}" "$REPO_DIR/SHA256SUMS"; then
            warn "hash ${h:0:12}... is missing from SHA256SUMS; the two files disagree"
        fi
    done
fi

# --- Tools -------------------------------------------------------------------

mkdir -p "$OUT_DIR"
TOOLS_DIR="$OUT_DIR/.tools"
mkdir -p "$TOOLS_DIR"

if [ -z "$KSUD" ]; then
    case "$(uname -m)" in
        x86_64|amd64)
            KSUD="$TOOLS_DIR/$KSUD_HOST_NAME"
            fetch_verified "$KSU_BASE/$KSUD_HOST_NAME" "$KSUD" "$KSUD_HOST_SHA"
            ;;
        aarch64|arm64)
            if [ "$(uname -o 2>/dev/null || true)" = "Android" ]; then
                KSUD="$TOOLS_DIR/$KSUD_ANDROID_NAME"
                fetch_verified "$KSU_BASE/$KSUD_ANDROID_NAME" "$KSUD" "$KSUD_ANDROID_SHA"
            else
                die "no pinned host build for aarch64 Linux here.
Run this on x86_64 Linux, on Termux, or pass --ksud PATH."
            fi
            ;;
        *)
            die "unsupported host architecture: $(uname -m).
Run this on x86_64 Linux, on Termux, or pass --ksud PATH."
            ;;
    esac
else
    [ -f "$KSUD" ] || die "ksud not found: $KSUD"
    got="$(hash_file "$KSUD")"
    if [ "$got" != "$KSUD_HOST_SHA" ] && [ "$got" != "$KSUD_ANDROID_SHA" ]; then
        die "ksud is not a pinned KernelSU-Next ${KSU_VERSION} build
  got      $got
Build your own patcher if you really want a different version."
    fi
fi

if [ -z "$LKM" ]; then
    LKM="$TOOLS_DIR/$LKM_NAME"
    fetch_verified "$KSU_BASE/$LKM_NAME" "$LKM" "$LKM_SHA"
else
    verify_pinned "$LKM" "$LKM_SHA" "kernelsu.ko"
fi

chmod +x "$KSUD"

if [ "$WITH_MANAGER" -eq 1 ]; then
    fetch_verified "$KSU_BASE/$MANAGER_NAME" "$OUT_DIR/$MANAGER_NAME" "$MANAGER_SHA"
fi

# --- Patch -------------------------------------------------------------------

PATCHED="$OUT_DIR/$OUT_NAME"
rm -f "$PATCHED"

info ""
info "patching with KernelSU-Next ${KSU_VERSION} (${KMI})"

"$KSUD" boot-patch \
    --boot "$STOCK" \
    --module "$LKM" \
    --kmi "$KMI" \
    --out "$OUT_DIR" \
    --out-name "$OUT_NAME"

[ -f "$PATCHED" ] || die "patcher did not produce $PATCHED"

magic="$(dd if="$PATCHED" bs=8 count=1 2>/dev/null || true)"
if [ "$magic" != "ANDROID!" ]; then
    rm -f "$PATCHED"
    die "patched image does not start with the ANDROID! magic"
fi

PATCHED_SHA="$(hash_file "$PATCHED")"
SIZE="$(wc -c <"$PATCHED" | tr -d ' ')"

info ""
info "done"
info "  file   $PATCHED"
info "  size   $SIZE bytes"
info "  sha256 $PATCHED_SHA"
info ""
info "Flash only the active slot, for example:"
info "  fastboot getvar current-slot"
info "  fastboot flash init_boot_${SLOT_HINT} $PATCHED"
info "  fastboot reboot"
info ""
info "Rollback:"
info "  fastboot flash init_boot_${SLOT_HINT} $STOCK"
info ""
info "SuSFS: not enabled by this image. After root, load it with"
info "  su -c '/data/adb/ksud susfs load --kmi android14-6.1'"
info "Status on kernel 6.1.145 is UNVERIFIED; see docs/android-16-b-v09-261104.md."
info ""
info "No flashing was performed by this script."
