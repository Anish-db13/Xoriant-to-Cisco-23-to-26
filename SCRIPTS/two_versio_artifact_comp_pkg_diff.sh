#!/bin/bash

set -e

# ----------- Input Handling -----------
if [ $# -ne 2 ]; then
    echo "Usage: $0 <make_version> <bazel_version>"
    echo "Example: $0 82.18.0.290 82.18.28.18"
    exit 1
fi

MAKE_VER="$1"
BAZEL_VER="$2"

MAKE_SHORT_VER=$(echo "$MAKE_VER" | awk -F. '{print $1"."$2"."$3}')
BAZEL_SHORT_VER=$(echo "$BAZEL_VER" | awk -F. '{print $1"."$2"."$3}')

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

SUFFIXES=("i" "" "d")  # i -> debug, d -> debug-dev, "" -> release

# ----------- Helpers -----------
get_suffix() {
    local sfx="$1"
    local is_make="$2"
    local base_ver="$([ "$is_make" == "1" ] && echo "$MAKE_VER" || echo "$BAZEL_VER")"
    [[ "$sfx" == "" ]] && echo "$base_ver" || echo "${base_ver}${sfx}"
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

extract_files() {
    SSA_DIR=$1
    SSA_FILE=$2
    SSA_PATH="${SSA_DIR}/${SSA_FILE}"

    $LFBFF_PARSER -p -f "$SSA_PATH" -o "$SSA_DIR" > /dev/null 2>&1

    TEMP_DIR="${SSA_DIR}/temp"
    mkdir -p "$TEMP_DIR"
    cp "${SSA_DIR}/InitRd" "${TEMP_DIR}/rootfs.cpio.xz"

    cd "$TEMP_DIR"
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

    comm -23 "$make_file" "$bazel_file" > /tmp/missing_in_bazel.txt
    comm -13 "$make_file" "$bazel_file" > /tmp/extra_in_bazel.txt

    {
        echo "Missing in Bazelway --"
        cat /tmp/missing_in_bazel.txt
        echo
        echo "Extra in Bazelway --"
        cat /tmp/extra_in_bazel.txt
    } > "$outfile"
}

get_prefix() {
    local platform="$1"
    local suffix="$2"

    case "$platform" in
        arsenalos)     echo "fxos-k8-csf200-lfbff" ;;
        victoriaos)    echo "fxos-k8-csf1200-lfbff" ;;
        smp)
            if [[ "$suffix" == "d" ]]; then
                echo "fxos-k8-smp-dev"
            else
                echo "fxos-k8-smp"
            fi
            ;;
        ssp)           echo "fxos-k8-fpxru-lfbff" ;;
        tpkos)         echo "fxos-k8-fp3k-lfbff" ;;
        waos)          echo "fxos-k8-fp4200-lfbff" ;;
        wmos)          echo "fxos-k8-fp1k-lfbff" ;;
        wpkos)         echo "fxos-k8-csf6100-lfbff" ;;
        arm_virtual-os-tar) echo "" ;;
        *)             echo "UNKNOWN" ;;
    esac
}

get_filename() {
    local platform="$1"
    local suffix="$2"
    local ext="$3"
    local prefix="$4"

    if [[ "$platform" == "arm_virtual-os-tar" ]]; then
        echo "fxos-k8-arm.${suffix}.${ext}"
    else
        echo "${prefix}.${suffix}.${ext}"
    fi
}

fetch_artifacts() {
    local platform="$1"
    local build="$2"
    local make_base="$3"
    local bazel_base="$4"
    local filename_make="$5"
    local filename_bazel="$6"
    local make_dir="$7"
    local bazel_dir="$8"

    local make_url="https://engci-maven.cisco.com/artifactory/ssp-group/fxplatform_old_make/${platform}/${build}/${make_base}/${filename_make}"
    local bazel_url="https://engci-maven.cisco.com/artifactory/ssp-group/fxplatform/${platform}/${build}/${bazel_base}/${filename_bazel}"

    echo "  ↳ Downloading Make: $make_url"
    curl -sfL "$make_url" -o "${make_dir}/${filename_make}" || {
        echo "    ⚠️ Make artifact not found, skipping..."
        return 1
    }

    echo "  ↳ Downloading Bazel: $bazel_url"
    curl -sfL "$bazel_url" -o "${bazel_dir}/${filename_bazel}" || {
        echo "    ⚠️ Bazel artifact not found, skipping..."
        return 1
    }

    return 0
}

handle_diff_and_report() {
    local platform="$1"
    local build="$2"
    local make_suffix="$3"
    local bazel_suffix="$4"
    local ext="$5"
    local make_dir="$6"
    local bazel_dir="$7"
    local filename_make="$8"
    local filename_bazel="$9"

    local diff_make diff_bazel

    if [[ "$ext" == "SSA" || "$ext" == "SSB" ]]; then
        extract_files "$make_dir" "$filename_make"
        extract_files "$bazel_dir" "$filename_bazel"
        diff_make="${make_dir}/files.txt"
        diff_bazel="${bazel_dir}/files.txt"
    elif [[ "$ext" == "tar" ]]; then
        extract_tar "${make_dir}/${filename_make}" "${make_dir}/extract"
        extract_tar "${bazel_dir}/${filename_bazel}" "${bazel_dir}/extract"
        diff_make="${make_dir}/extract/files.txt"
        diff_bazel="${bazel_dir}/extract/files.txt"
    else
        diff_make="${make_dir}/${filename_make}"
        diff_bazel="${bazel_dir}/${filename_bazel}"
    fi

    local report_dir="${REPORT_ROOT}/${platform}/${build}/${MAKE_SHORT_VER}/${make_suffix}_vs_${bazel_suffix}"
    mkdir -p "$report_dir"
    local diff_file="${report_dir}/File_Comparison_Diff.txt"

    echo "  ↳ Generating diff..."
    generate_diff_report "$diff_make" "$diff_bazel" "$diff_file"
    echo "  ✅ Done: $diff_file"
    echo
}

size_to_bytes() {
    local size=$1
    local num unit

    num=$(echo "$size" | grep -oP '^[0-9.]+')
    unit=$(echo "$size" | grep -oP '[A-Za-z]+$' | tr '[:upper:]' '[:lower:]')

    case "$unit" in
        b|"") echo "$num" | awk '{ printf "%.0f", $1 }' ;;
        k|kb) echo "$num" | awk '{ printf "%.0f", $1 * 1024 }' ;;
        m|mb) echo "$num" | awk '{ printf "%.0f", $1 * 1024 * 1024 }' ;;
        g|gb) echo "$num" | awk '{ printf "%.0f", $1 * 1024 * 1024 * 1024 }' ;;
        *) echo "0" ;;
    esac
}

format_bytes_diff() {
    local bytes=$1
    local abs_bytes=${bytes#-}
    local sign=""
    if (( bytes < 0 )); then sign="-"; fi

    if (( abs_bytes >= 1073741824 )); then
        awk -v b="$abs_bytes" -v s="$sign" 'BEGIN { printf "%s%.2f GB", s, b / (1024*1024*1024) }'
    elif (( abs_bytes >= 1048576 )); then
        awk -v b="$abs_bytes" -v s="$sign" 'BEGIN { printf "%s%.2f MB", s, b / (1024*1024) }'
    elif (( abs_bytes >= 1024 )); then
        awk -v b="$abs_bytes" -v s="$sign" 'BEGIN { printf "%s%.2f KB", s, b / 1024 }'
    else
        echo "${sign}${abs_bytes} B"
    fi
}

normalize_filename() {
    echo "$1" | sed -E 's/[0-9]+\.[0-9]+\.[0-9]+(\.[0-9]+)?//g'
}

Compare_Artifacts_Sizes() {
    local platform="$1"
    local build="$2"
    local make_base_path="$3"
    local make_suffix="$4"
    local bazel_base_path="$5"
    local bazel_suffix="$6"

    make_url="https://engci-maven.cisco.com/artifactory/ssp-group/fxplatform_old_make/${platform}/${build}/${make_base_path}/"
    bazel_url="https://engci-maven.cisco.com/artifactory/ssp-group/fxplatform/${platform}/${build}/${bazel_base_path}/"

    report_dir="${REPORT_ROOT}/${platform}/${build}/${MAKE_SHORT_VER}/${make_suffix}_vs_${bazel_suffix}"
    report_file="$report_dir/Artifact_Comparison.txt"
    mkdir -p "$report_dir"
    size_file="${report_dir}/Size.txt"

    tmp_make_sizes="/tmp/make_sizes_$$.txt"
    tmp_bazel_sizes="/tmp/bazel_sizes_$$.txt"

    curl -s "$make_url" | \
    grep -oP '<a href="[^"]+">[^<]+</a>.*' | \
    grep -vE '\.md5$|\.sha1$|\.sha256$|href="\.\./"' | \
    awk '
    {
      match($0, /href="([^"]+)"/, arr)
      filename = arr[1]
      match($0, /[0-9.]+ [KMG]?B/, size_arr)
      size = size_arr[0]
      if (filename != "" && size != "")
        print filename, size
    }' | sort > "$tmp_make_sizes"

    curl -s "$bazel_url" | \
    grep -oP '<a href="[^"]+">[^<]+</a>.*' | \
    grep -vE '\.md5$|\.sha1$|\.sha256$|href="\.\./"' | \
    awk '
    {
      match($0, /href="([^"]+)"/, arr)
      filename = arr[1]
      match($0, /[0-9.]+ [KMG]?B/, size_arr)
      size = size_arr[0]
      if (filename != "" && size != "")
          print filename, size
    }' | sort > "$tmp_bazel_sizes"

    {
        echo "Comparing artifact sizes"
        printf "%-50s %-15s %-15s %-15s\n" "Filename" "Make Size" "Bazel Size" "Size Diff"
        printf '%.0s-' {1..95}; echo
    } > "$report_file"

    declare -A make_files_map=()

    while read -r make_line; do
        make_file=$(echo "$make_line" | awk '{print $1}')
        make_size_raw=$(echo "$make_line" | cut -d' ' -f2-)
        make_key=$(normalize_filename "$make_file")

        make_files_map["$make_key"]="$make_file:$make_size_raw"
    done < "$tmp_make_sizes"

    while read -r bazel_line; do
        bazel_file=$(echo "$bazel_line" | awk '{print $1}')
        bazel_size_raw=$(echo "$bazel_line" | cut -d' ' -f2-)
        bazel_key=$(normalize_filename "$bazel_file")

        if [[ -n "${make_files_map[$bazel_key]}" ]]; then
            make_info="${make_files_map[$bazel_key]}"
            make_file="${make_info%%:*}"
            make_size_raw="${make_info#*:}"

            make_bytes=$(size_to_bytes "$make_size_raw")
            bazel_bytes=$(size_to_bytes "$bazel_size_raw")

            diff_bytes=$((make_bytes - bazel_bytes))
            diff_formatted=$(format_bytes_diff "$diff_bytes")

            printf "%-50s %-15s %-15s %-15s\n" "$make_file" "$make_size_raw" "$bazel_size_raw" "$diff_formatted" >> "$report_file"

            unset make_files_map["$bazel_key"]
        else
            bazel_bytes=$(size_to_bytes "$bazel_size_raw")
            bazel_gb=$(format_bytes_diff "$bazel_bytes")
            printf "%-50s %-15s %-15s %-15s\n" "$bazel_file" "EXTRA" "$bazel_gb" "-" >> "$report_file"
        fi
    done < "$tmp_bazel_sizes"

    for leftover_key in "${!make_files_map[@]}"; do
        make_info="${make_files_map[$leftover_key]}"
        make_file="${make_info%%:*}"
        make_size_raw="${make_info#*:}"
        printf "%-50s %-15s %-15s %-15s\n" "$make_file" "$make_size_raw" "MISSING" "-" >> "$report_file"
    done

    rm -f "$tmp_make_sizes" "$tmp_bazel_sizes"

    echo "✔ Artifact Comparison Report saved to: $report_file"
}


# ----------- Setup Directories -----------
TMPDIR_ROOT="./tmp_pkgdiff"
REPORT_ROOT="./pkgdiff_report"
mkdir -p "$TMPDIR_ROOT" "$REPORT_ROOT"

for platform in "${!PLATFORMS[@]}"; do
    ext=$(get_extension "$platform")

    for sfx in "${SUFFIXES[@]}"; do
        make_suffix=$(get_suffix "$sfx" 1)
        bazel_suffix=$(get_suffix "$sfx" 0)

        build=$(get_directory_type "$platform" "$sfx")
        make_base_path="${MAKE_SHORT_VER}/${make_suffix}"
        bazel_base_path="${BAZEL_SHORT_VER}/${bazel_suffix}"

        # Skip debug-dev for arm_virtual-os-tar
        if [[ "$platform" == "arm_virtual-os-tar" && "$sfx" == "d" ]]; then
            continue
        fi

        Compare_Artifacts_Sizes "$platform" "$build" "$make_base_path" "$make_suffix" "$bazel_base_path" "$bazel_suffix"
    done
done


# ----------- Main Loop -----------
for platform in "${!PLATFORMS[@]}"; do
    ext=$(get_extension "$platform")

    for sfx in "${SUFFIXES[@]}"; do
        make_suffix=$(get_suffix "$sfx" 1)
        bazel_suffix=$(get_suffix "$sfx" 0)

        build=$(get_directory_type "$platform" "$sfx")
        make_base_path="${MAKE_SHORT_VER}/${make_suffix}"
        bazel_base_path="${BAZEL_SHORT_VER}/${bazel_suffix}"

        prefix=$(get_prefix "$platform" "$sfx")
        if [[ "$prefix" == "UNKNOWN" ]]; then
            echo "Unknown platform: $platform"
            continue
        fi

        # Skip debug-dev for arm_virtual-os-tar
        if [[ "$platform" == "arm_virtual-os-tar" && "$sfx" == "d" ]]; then
            continue
        fi

        make_dir="${TMPDIR_ROOT}/${platform}/${build}/make/${make_suffix}"
        bazel_dir="${TMPDIR_ROOT}/${platform}/${build}/bazel/${bazel_suffix}"
        mkdir -p "$make_dir" "$bazel_dir"

        filename_make=$(get_filename "$platform" "$make_suffix" "$ext" "$prefix")
        filename_bazel=$(get_filename "$platform" "$bazel_suffix" "$ext" "$prefix")

        echo "[INFO] Processing: $platform / $build / $make_suffix vs $bazel_suffix"

        fetch_artifacts "$platform" "$build" "$make_base_path" "$bazel_base_path" "$filename_make" "$filename_bazel" "$make_dir" "$bazel_dir" || continue

        handle_diff_and_report "$platform" "$build" "$make_suffix" "$bazel_suffix" "$ext" "$make_dir" "$bazel_dir" "$filename_make" "$filename_bazel"
    done
done

echo "🎉 All pkgdiffs complete. Reports saved in pkgdiff_report/"
