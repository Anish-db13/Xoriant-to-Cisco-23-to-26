#------------------------------------------------------------------
# Copyright (c) 2025-2026 by Cisco Systems, Inc.
# All rights reserved.
#------------------------------------------------------------------

#!/bin/bash

#############################################################################
# Script to download the pre-built BitBake artifacts from the artifactory  #
#############################################################################

platform=$1
target=$2
WORKSPACE=$3

STATUS_FILE="${WORKSPACE}/.prebuilt_bb_status"
INFO_LOG="/tmp/info.log"
ERROR_LOG="/tmp/error.log"
rm -rf $INFO_LOG $ERROR_LOG

# Format file size
format_size() {
    local bytes=$1
    if [ "$bytes" -ge 1073741824 ]; then
        echo "$(awk "BEGIN {printf \"%.2f\", $bytes/1073741824}") GB"
    elif [ "$bytes" -ge 1048576 ]; then
        echo "$(awk "BEGIN {printf \"%.2f\", $bytes/1048576}") MB"
    elif [ "$bytes" -ge 1024 ]; then
        echo "$(awk "BEGIN {printf \"%.2f\", $bytes/1024}") KB"
    else
        echo "$bytes bytes"
    fi
}

# Cleanup prebuilt artifacts on failure to ensure fresh state for fallback build
cleanup_prebuilt() {
    if [ -n "$to_path" ] && [ -d "$to_path" ]; then
        echo "[PREBUILT-BB] Cleaning up downloaded artifacts from $to_path"
        rm -rf "$to_path"
    fi
    if [ -n "$export_path" ] && [ -d "$export_path" ]; then
        echo "[PREBUILT-BB] Cleaning up export path $export_path"
        rm -rf "$export_path"
    fi
    local sysroot_path="$WORKSPACE/linux/${target}/root"
    if [ -n "$target" ] && [ -d "$sysroot_path" ]; then
        echo "[PREBUILT-BB] Cleaning up sysroot $sysroot_path"
        rm -rf "$sysroot_path"
    fi
}

# Exit with status
exit_with_status() {
    local status=$1
    local message=$2
    echo "$status" > "$STATUS_FILE"
    if [ "$status" == "1" ]; then
        echo "[PREBUILT-BB] ============================================"
        echo "[PREBUILT-BB] $message"
        echo "[PREBUILT-BB] Falling back to normal build"
        echo "[PREBUILT-BB] ============================================"
        cleanup_prebuilt
    fi
    echo "$message" >> $INFO_LOG
    exit 0
}

# =============================================================================
# MAIN SCRIPT
# =============================================================================

START_TIME=$(date +%s)

echo ""
echo "[PREBUILT-BB] Start Time: $(date '+%Y-%m-%d %H:%M:%S')"
echo "[PREBUILT-BB] Platform: $platform | Target: $target | User: $ARTIFACTORY_USER"

# Platform check
if [ -z "$platform" ]; then
    echo "[PREBUILT-BB] Platform value is empty or not set"
    exit_with_status "1" "Platform value not set"
fi

# Get version
VERSION=$(grep BITBAKE_CACHE_VERSION "$WORKSPACE/image/bitbake_cache_version.txt" | cut -d '=' -f2)
echo "[PREBUILT-BB] Version: $VERSION"

# Form artifactory path
CRED="$ARTIFACTORY_USER:$ARTIFACTORY_TOKEN"
ART_PATH="engci-maven.cisco.com/artifactory/bb-cache-fxos-generic/fxplatform/uxbridge/$VERSION/$platform/prebuilt_bb"
BITBAKE_SERVER="https://$CRED@$ART_PATH"

# Set paths early so cleanup_prebuilt works for all failure paths (including checksum mismatch)
if echo "$platform" | grep -qiE "arm|arsenal|nineelms"; then
    to_path="$WORKSPACE/fxos/linux/wrlinux-arm/bitbake_build/tmp-glibc/deploy/"
    export_path="$WORKSPACE/fxos/linux/wrlinux-arm/export"
else
    to_path="$WORKSPACE/fxos/linux/wrlinux/bitbake_build/tmp-glibc/deploy/"
    export_path="$WORKSPACE/fxos/linux/wrlinux/export"
fi

# Fetch MD5 checksum file
rm -rf /tmp/bitbake_md5.txt /tmp/sorted_bitbake_md5.txt /tmp/sorted_local_bitbake_md5.txt

echo "[PREBUILT-BB] Downloading MD5 checksum file..."
curl -f -sS -L --globoff -o /tmp/bitbake_md5.txt "$BITBAKE_SERVER/bitbake_md5.txt" >> $INFO_LOG 2>> $ERROR_LOG

if [ $? -ne 0 ] || [ ! -f /tmp/bitbake_md5.txt ]; then
    echo "[PREBUILT-BB] Could not download MD5 checksum file from artifactory"
    exit_with_status "1" "MD5 checksum file not available"
fi

if grep -qi "404 Not Found" /tmp/bitbake_md5.txt 2>/dev/null; then
    echo "[PREBUILT-BB] MD5 checksum file returned 404 Not Found"
    exit_with_status "1" "MD5 checksum file not found (404)"
fi

REMOTE_FILES=$(wc -l < /tmp/bitbake_md5.txt)
echo "[PREBUILT-BB] MD5 downloaded ($REMOTE_FILES files indexed)"

# Calculate local checksums
cd "$WORKSPACE/fxos/linux/" || { echo "[PREBUILT-BB] Directory $WORKSPACE/fxos/linux/ not found"; exit_with_status "1" "Could not change to fxos/linux directory"; }

{
    find cisco -type f 2>/dev/null | sort | xargs md5sum 2>/dev/null
    find scripts -type f 2>/dev/null | sort | xargs md5sum 2>/dev/null
    ls Makefile* 2>/dev/null | sort | xargs md5sum 2>/dev/null
} > /tmp/local_bitbake_md5.txt

sort /tmp/bitbake_md5.txt > /tmp/sorted_bitbake_md5.txt
sort /tmp/local_bitbake_md5.txt > /tmp/sorted_local_bitbake_md5.txt

md5_checksum_diff=$(diff -C1 /tmp/sorted_bitbake_md5.txt /tmp/sorted_local_bitbake_md5.txt 2>/dev/null | wc -l)

if [ "$md5_checksum_diff" != "0" ]; then
    echo "[PREBUILT-BB] Local and remote checksums do not match ($md5_checksum_diff diff lines)"
    exit_with_status "1" "Checksum mismatch ($md5_checksum_diff differences)"
fi

echo "[PREBUILT-BB] Checksum validated"

# Fetch file list
FILES_TXT="files_$platform.txt"
rm -rf /tmp/file.txt

curl -f -sS -L --globoff -o /tmp/file.txt "$BITBAKE_SERVER/$FILES_TXT" >> $INFO_LOG 2>> $ERROR_LOG

if [ $? -ne 0 ] || [ ! -f /tmp/file.txt ]; then
    echo "[PREBUILT-BB] Could not download file list ($FILES_TXT) from artifactory"
    exit_with_status "1" "File list not available"
fi

if head -1 /tmp/file.txt | grep -qiE '^\s*[\[\{<]|"errors"|HTTP.*404|Not Found'; then
    echo "[PREBUILT-BB] File list contains invalid content (possible 404 or error response)"
    exit_with_status "1" "Invalid file list"
fi

TOTAL_FILES=$(grep -c . /tmp/file.txt 2>/dev/null || echo 0)

# Download artifacts
board_type=""
SKIP_COUNT=0
> /tmp/download_list.txt

# First pass: create directories and separate cached vs. to-download files
while IFS= read -r i; do
    [ -z "$i" ] && continue
    
    tgt="$(dirname "$i")"
    [ -z "$board_type" ] && board_type="$(echo "$i" | awk -F / '{ print $2 }')"
    mkdir -p "$to_path/$tgt"
    
    target_file="$to_path$i"
    
    if [ -f "$target_file" ] && [ -s "$target_file" ]; then
        SKIP_COUNT=$((SKIP_COUNT + 1))
    else
        echo "$i" >> /tmp/download_list.txt
    fi
done < /tmp/file.txt

DOWNLOAD_TOTAL=$(wc -l < /tmp/download_list.txt 2>/dev/null || echo 0)
PARALLEL_JOBS=10
echo "[PREBUILT-BB] Downloading $TOTAL_FILES artifacts ($SKIP_COUNT cached, $DOWNLOAD_TOTAL to download, ${PARALLEL_JOBS}x parallel)..."

# Create download helper script (avoids xargs -I {} quoting issues)
cat > /tmp/bb_download_one.sh << 'DLEOF'
#!/bin/bash
file="$1"
err_output=$(curl -f -sS -L --retry 2 --retry-delay 3 --globoff \
    -o "${BB_DL_PATH}${file}" "${BB_DL_SERVER}/${file}" 2>&1)
rc=$?
if [ $rc -ne 0 ]; then
    echo "$file | curl exit code: $rc | $err_output" >> /tmp/bb_dl_failures.txt
fi
echo "." >> /tmp/bb_dl_progress
DLEOF
chmod +x /tmp/bb_download_one.sh

# Export paths for the helper script
export BB_DL_PATH="$to_path"
export BB_DL_SERVER="$BITBAKE_SERVER"

# Parallel download with up to PARALLEL_JOBS concurrent connections
rm -f /tmp/bb_dl_failures.txt
if [ "$DOWNLOAD_TOTAL" -gt 0 ]; then
    > /tmp/bb_dl_progress
    # Background progress monitor
    (
        while true; do
            DONE=$(wc -l < /tmp/bb_dl_progress 2>/dev/null || echo 0)
            printf "\r[PREBUILT-BB] Progress: %d/%d" "$DONE" "$DOWNLOAD_TOTAL"
            [[ "$DONE" -ge "$DOWNLOAD_TOTAL" ]] && break
            sleep 1
        done
    ) &
    MONITOR_PID=$!

    xargs -a /tmp/download_list.txt -d '\n' -P "$PARALLEL_JOBS" -n 1 \
        /tmp/bb_download_one.sh

    wait $MONITOR_PID 2>/dev/null
    echo ""
fi

# Cleanup exports
unset BB_DL_PATH BB_DL_SERVER

# Count downloaded files and total bytes
DOWNLOAD_COUNT=0
FAIL_COUNT=0
TOTAL_BYTES=0
FAILED_FILES=""
while IFS= read -r i; do
    target_file="$to_path$i"
    if [ -f "$target_file" ] && [ -s "$target_file" ]; then
        DOWNLOAD_COUNT=$((DOWNLOAD_COUNT + 1))
        TOTAL_BYTES=$((TOTAL_BYTES + $(stat -c%s "$target_file" 2>/dev/null || echo 0)))
    else
        FAIL_COUNT=$((FAIL_COUNT + 1))
        FAILED_FILES="$FAILED_FILES $i"
    fi
done < /tmp/download_list.txt

printf "[PREBUILT-BB] Downloaded: %d files (%s), Cached: %d files" "$DOWNLOAD_COUNT" "$(format_size $TOTAL_BYTES)" "$SKIP_COUNT"
[ "$FAIL_COUNT" -gt 0 ] && printf ", Failed: %d files" "$FAIL_COUNT"
echo ""

# If any files failed to download, report details and cleanup before fallback
if [ "$FAIL_COUNT" -gt 0 ]; then
    echo ""
    echo "[PREBUILT-BB] ============================================"
    echo "[PREBUILT-BB] $FAIL_COUNT file(s) failed to download:"
    echo "[PREBUILT-BB] ============================================"
    for f in $FAILED_FILES; do
        echo "[PREBUILT-BB]   - $f"
    done
    if [ -f /tmp/bb_dl_failures.txt ]; then
        echo "[PREBUILT-BB]"
        echo "[PREBUILT-BB] Download error details:"
        while IFS= read -r err_line; do
            echo "[PREBUILT-BB]   $err_line"
        done < /tmp/bb_dl_failures.txt
    fi
    echo "[PREBUILT-BB] ============================================"
    exit_with_status "1" "Download failed for $FAIL_COUNT file(s)"
fi

# Setup export links
rm -rf "$export_path"
mkdir -p "$export_path"
ln -sf "$to_path/images/$board_type" "$export_path/images"

echo "$platform" | grep -qiE "ssp|smp|arm|arsenal|nineelms" && ln -sf "$to_path/rpm" "$export_path/RPMS"

if [ ! -d "$export_path/images" ]; then
    echo "[PREBUILT-BB] Export images directory not found at $export_path/images"
    exit_with_status "1" "Export images not created"
fi

cd "$export_path/images" || { echo "[PREBUILT-BB] Could not cd to $export_path/images"; exit_with_status "1" "Could not change to export/images"; }

if echo "$platform" | grep -qiE "arm|arsenal|nineelms"; then
    ln -sf Image--*.bin "Image-$board_type.bin" 2>/dev/null
    ln -sf Image--*.bin Image 2>/dev/null
else
    ln -sf bzImage--*.bin "bzImage-$board_type.bin" 2>/dev/null
    ln -sf bzImage--*.bin bzImage 2>/dev/null
fi

ln -sf modules--*.tgz "modules-$board_type.tgz" 2>/dev/null
ln -sf "wrlinux-small-$board_type"-[0-9]*.testdata.json "wrlinux-small-$board_type.testdata.json" 2>/dev/null
ln -sf "wrlinux-small-$board_type"-[0-9]*.manifest "wrlinux-small-$board_type.manifest" 2>/dev/null
ln -sf "wrlinux-small-$board_type"-[0-9]*.qemuboot.conf "wrlinux-small-$board_type.qemuboot.conf" 2>/dev/null
ln -sf "wrlinux-small-$board_type"-[0-9]*.ext4 wrlinux-image-small-intel-x86-64.ext4 2>/dev/null
ln -sf "wrlinux-small-$board_type"-[0-9]*.cpio.gz wrlinux-image-small-intel-x86-64.cpio.gz 2>/dev/null

# Extract sysroot
TOOLROOT_x86_64="/auto/stbu-tools/wrlinux/lts22/bin/x86/binary-toolchain-16"
TOOLROOT_ARM64="/auto/stbu-tools/wrlinux/lts22/bin/arm/binary-toolchain-16"
GZIP_="/usr/bin/gzip"

if echo "$platform" | grep -qiE "arm|arsenal|nineelms"; then
    GZIP="$TOOLROOT_ARM64/$GZIP_"
    WR_TOOLROOT=$TOOLROOT_ARM64
else
    GZIP="$TOOLROOT_x86_64/$GZIP_"
    WR_TOOLROOT=$TOOLROOT_x86_64
fi

sysroot="$WORKSPACE/linux/${target}/root"
rootfs_path=$(find "$to_path" -name rootfs-dev.tar.gz 2>/dev/null | head -1)

[ ! -d "$sysroot" ] && mkdir -p "$sysroot"

if [ ! -f "$rootfs_path" ] || [ ! -s "$rootfs_path" ]; then
    echo "[PREBUILT-BB] rootfs-dev.tar.gz not found or empty in $to_path"
    exit_with_status "1" "rootfs-dev.tar.gz not found"
fi

ROOTFS_SIZE=$(stat -c%s "$rootfs_path" 2>/dev/null || echo 0)
echo "[PREBUILT-BB] Extracting sysroot ($(format_size $ROOTFS_SIZE))..."

cd "$sysroot" || { echo "[PREBUILT-BB] Could not cd to sysroot at $sysroot"; exit_with_status "1" "Could not change to sysroot"; }

if tar -tzf "$rootfs_path" >/dev/null 2>&1; then
    tar -xzf "$rootfs_path" --strip-components=2
elif command -v "$GZIP" >/dev/null 2>&1 && tar -I "$GZIP" -tf "$rootfs_path" >/dev/null 2>&1; then
    tar -I "$GZIP" -xf "$rootfs_path" --strip-components=2
else
    tar -xf "$rootfs_path" --strip-components=2
fi

if [ $? -ne 0 ]; then
    echo "[PREBUILT-BB] tar extraction not happened for $rootfs_path"
    exit_with_status "1" "Unable to extract rootfs"
fi

EXTRACTED_FILES=$(find "$sysroot" -type f 2>/dev/null | wc -l)
echo "[PREBUILT-BB] Extracted $EXTRACTED_FILES files"

# Patch staging paths
find "$sysroot/usr/bin" "$sysroot/usr/share" \
     -type f -exec grep -Iq . {} \; -print0 2>/dev/null | \
     xargs -0 sed -i \
     -e 's|FIXMESTAGINGDIRTARGET|$(sysroot)|g' \
     -e 's|FIXMESTAGINGDIRHOST|$(WR_TOOLROOT)|g' 2>/dev/null

# Create app directories
app_dir="$WORKSPACE/linux/rootfs/$target-dir"
mkdir -p "$app_dir/usr/lib64" "$app_dir/etc" "$app_dir/opt" "$app_dir/usr"

# Done
END_TIME=$(date +%s)
DURATION=$((END_TIME - START_TIME))
MINUTES=$((DURATION / 60))
SECONDS=$((DURATION % 60))

echo "[PREBUILT-BB] End Time: $(date '+%Y-%m-%d %H:%M:%S')"
printf "[PREBUILT-BB] Total Time: %02d:%02d\n" "$MINUTES" "$SECONDS"
echo "[PREBUILT-BB] SUCCESS"
echo ""

echo "0" > "$STATUS_FILE"
exit 0

