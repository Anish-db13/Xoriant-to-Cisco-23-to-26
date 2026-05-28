#!/bin/bash

# Usage: ./compare_ssa_images.sh <MAKE_SSA_PATH> <BAZEL_SSA_PATH>

set -e

if [ "$#" -ne 2 ]; then
    echo "Usage: $0 <MAKE_SSA_PATH> <BAZEL_SSA_PATH>"
    exit 1
fi

MAKE_SSA="$1"
BAZEL_SSA="$2"

TIMESTAMP=$(date +%Y%m%d_%H%M%S)
WORKDIR="ssa_compare_$TIMESTAMP"
mkdir -p "$WORKDIR"

LFBFF_PARSER="/auto/rtp-asa/stbu-tools/lfbff_parser"

# Function to parse and extract SSA
process_ssa() {
    local ssa_path="$1"
    local label="$2"
    local base_dir
    base_dir=$(dirname "$ssa_path")

    echo "[INFO] Processing $label SSA: $ssa_path"
    
    $LFBFF_PARSER -p -f "$ssa_path" -o "$base_dir" > /dev/null 2>&1

    local temp_dir="$WORKDIR/temp_$label"
    mkdir -p "$temp_dir"
    cp "$base_dir/InitRd" "$temp_dir/rootfs.cpio.xz"

    (
        cd "$temp_dir"
        xz -d rootfs.cpio.xz
        cpio -idv < rootfs.cpio >& files.txt
        sort files.txt > sorted_files.txt
    )

    echo "[INFO] Done processing $label SSA."
}

# Process both SSA images
process_ssa "$MAKE_SSA" "make"
process_ssa "$BAZEL_SSA" "bazel"

# Generate diff report
REPORT_FILE="$WORKDIR/ssa_diff_report.txt"
MAKE_LIST="$WORKDIR/temp_make/sorted_files.txt"
BAZEL_LIST="$WORKDIR/temp_bazel/sorted_files.txt"

echo "Missing in Bazel --" > "$REPORT_FILE"
comm -23 "$MAKE_LIST" "$BAZEL_LIST" >> "$REPORT_FILE"
echo -e "\nExtra in Bazel --" >> "$REPORT_FILE"
comm -13 "$MAKE_LIST" "$BAZEL_LIST" >> "$REPORT_FILE"

echo "[INFO] Comparison complete."
echo "[INFO] Report saved to: $REPORT_FILE"

