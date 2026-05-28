#!/bin/bash

set -e

# ----------- Input Handling -----------
if [ $# -ne 1 ]; then
    echo "Usage: $0 <full_version>"
    echo "Example: $0 82.18.0.290"
    exit 1
fi

FULL_VER="$1"
SHORT_VER=$(echo "$FULL_VER" | awk -F. '{print $1"."$2"."$3}')

# ----------- Platform List -----------
declare -A PLATFORMS=(
    [arm_virtual-os-tar]=1
    [arsenalos]=1
    [victoriaos]=1
    [smp]=1
    [ssp]=1
    [tpkos]=1
    [waos]=1
    [wmos]=1
    [wpkos]=1
)

SUFFIXES=("i" "d" "")  # i -> debug, d -> debug-dev, "" -> release

# ----------- Helpers -----------
get_suffix() {
    local sfx="$1"
    [[ "$sfx" == "" ]] && echo "$FULL_VER" || echo "${FULL_VER}${sfx}"
}

get_directory_type() {
    local platform=$1
    local suffix=$2
    if [[ "$platform" == "arm_virtual-os-tar" || "$platform" == "arsenalos" || "$platform" == "victoriaos" ]]; then
        [[ "$suffix" == "" ]] && echo "release-arm" || echo "debug-arm"
    else
        [[ "$suffix" == "" ]] && echo "release" || echo "debug"
    fi
}

get_extension() {
    case "$1" in
        arm_virtual-os-tar|smp) echo "tar" ;;
        ssp|wmos) echo "SSB" ;;
        *) echo "SSA" ;;
    esac
}

LFBFF_PARSER="/auto/rtp-asa/stbu-tools/lfbff_parser"

# Function to extract InitRd, unpack, sort files.txt
extract_files() {
    SSA_DIR=$1
    SSA_FILE=$2
    SSA_PATH="${SSA_DIR}/${SSA_FILE}"

    $LFBFF_PARSER -p -f "$SSA_PATH" -o "$SSA_DIR" > /dev/null 2>&1

    TEMP_DIR="${SSA_DIR}/temp"
    mkdir -p "$TEMP_DIR"
    cp "${SSA_DIR}/InitRd" "${TEMP_DIR}/rootfs.cpio.xz"

    cd "$TEMP_DIR"

    # Remove old extraction if exists
    [ -f rootfs.cpio ] && rm -f rootfs.cpio

    xz -d rootfs.cpio.xz
    cpio -idv < rootfs.cpio >& files.txt
    sort files.txt >& sorted_files.txt
    cd - > /dev/null

    cp "${TEMP_DIR}/sorted_files.txt" "${SSA_DIR}/files.txt"
}

extract_tar() {
    local file="$1"
    local dir="$2"
    local output="${dir}/files.txt"

    mkdir -p "$dir"
    tar -xvf "$file" -C "$dir" | sort > "$output"
}

generate_diff_report() {
    local make_file="$1"
    local bazel_file="$2"
    local outfile="$3"

    comm -23 "$make_file" "$bazel_file" > /tmp/missing_in_bazel.txt  # Present in Make, not in Bazel
    comm -13 "$make_file" "$bazel_file" > /tmp/extra_in_bazel.txt    # Present in Bazel, not in Make

    {
        echo "Missing in Bazelway --"
        cat /tmp/missing_in_bazel.txt
        echo
        echo "Extra in Bazelway --"
        cat /tmp/extra_in_bazel.txt
    } > "$outfile"
}

# ----------- Setup Directories -----------
TMPDIR_ROOT="./tmp_pkgdiff"
REPORT_ROOT="./pkgdiff_report"
mkdir -p "$TMPDIR_ROOT" "$REPORT_ROOT"

# ----------- Main Loop -----------
for platform in "${!PLATFORMS[@]}"; do
    ext=$(get_extension "$platform")

    for sfx in "${SUFFIXES[@]}"; do
        suffix=$(get_suffix "$sfx")
        build=$(get_directory_type "$platform" "$sfx")
        base_path="${SHORT_VER}/${suffix}"

        # Skip debug-dev for arm_virtual-os-tar
        if [[ "$platform" == "arm_virtual-os-tar" && "$sfx" == "d" ]]; then
            continue
        fi

        # Construct filename
        if [[ "$platform" == "arm_virtual-os-tar" ]]; then
            filename="fxos-k8-arm.${suffix}.${ext}"
        else
            case "$platform" in
                arsenalos)     prefix="fxos-k8-csf200-lfbff" ;;
                victoriaos)    prefix="fxos-k8-csf1200-lfbff" ;;
                smp)           
                    if [[ "$sfx" == "d" ]]; then
                        prefix="fxos-k8-smp-dev"
                    else
                        prefix="fxos-k8-smp"
                    fi 
                    ;;
                ssp)           prefix="fxos-k8-fpxru-lfbff" ;;
                tpkos)         prefix="fxos-k8-fp3k-lfbff" ;;
                waos)          prefix="fxos-k8-fp4200-lfbff" ;;
                wmos)          prefix="fxos-k8-fp1k-lfbff" ;;
                wpkos)         prefix="fxos-k8-csf6100-lfbff" ;;
                *)             echo "Unknown platform: $platform"; continue ;;
            esac
            filename="${prefix}.${suffix}.${ext}"
        fi

        echo "[INFO] Processing: $platform / $build / $suffix"

        make_url="https://engci-maven-master.cisco.com/artifactory/ssp-temple/fxplatform_old_make/${platform}/${build}/${base_path}/"
        bazel_url="https://engci-maven-master.cisco.com/artifactory/ssp-temple/fxplatform/${platform}/${build}/${base_path}/"

        make_dir="${TMPDIR_ROOT}/${platform}/${build}/make/${suffix}"
        bazel_dir="${TMPDIR_ROOT}/${platform}/${build}/bazel/${suffix}"
        mkdir -p "$make_dir" "$bazel_dir"

        make_url_full="${make_url}${filename}"
        bazel_url_full="${bazel_url}${filename}"

        echo "  ↳ Downloading Make: $make_url_full"
        curl -sfL "$make_url_full" -o "${make_dir}/${filename}" || { echo "    ⚠️ Make artifact not found, skipping..."; continue; }

        echo "  ↳ Downloading Bazel: $bazel_url_full"
        curl -sfL "$bazel_url_full" -o "${bazel_dir}/${filename}" || { echo "    ⚠️ Bazel artifact not found, skipping..."; continue; }

        # Handle based on extension
        if [[ "$ext" == "SSA" || "$ext" == "SSB" ]]; then
            extract_files "$make_dir" "$filename"
            extract_files "$bazel_dir" "$filename"
            diff_make="${make_dir}/files.txt"
            diff_bazel="${bazel_dir}/files.txt"
        elif [[ "$ext" == "tar" ]]; then
            extract_tar "${make_dir}/${filename}" "${make_dir}/extract"
            extract_tar "${bazel_dir}/${filename}" "${bazel_dir}/extract"
            diff_make="${make_dir}/extract/files.txt"
            diff_bazel="${bazel_dir}/extract/files.txt"
        else
            diff_make="${make_dir}/${filename}"
            diff_bazel="${bazel_dir}/${filename}"
        fi

        # Generate diff
        report_dir="${REPORT_ROOT}/${platform}/${build}/${SHORT_VER}/${suffix}"
        mkdir -p "$report_dir"
        diff_file="${report_dir}/diff.txt"

        echo "  ↳ Generating diff..."
        generate_diff_report "$diff_make" "$diff_bazel" "$diff_file"
        echo "  ✅ Done: $diff_file"
        echo
    done
done

echo "🎉 All pkgdiffs complete. Reports saved in pkgdiff_report/"
