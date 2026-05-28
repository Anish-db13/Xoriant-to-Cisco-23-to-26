#!/bin/bash

#------------------------------------------------------------------
# Copyright (c) 2025-2026 by Cisco Systems, Inc.
# All rights reserved.
#------------------------------------------------------------------

set -e

platform=$2

INFO_LOG="/tmp/fxmgr_info.log"
ERROR_LOG="/tmp/fxmgr_error.log"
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

# Print elapsed time
print_elapsed() {
    local start=$1
    local end=$(date +%s)
    local duration=$((end - start))
    local minutes=$((duration / 60))
    local seconds=$((duration % 60))
    echo "[PREBUILT-FXMGR] End Time: $(date '+%Y-%m-%d %H:%M:%S')"
    printf "[PREBUILT-FXMGR] Total Time: %02d:%02d\n" "$minutes" "$seconds"
}

START_TIME=$(date +%s)

echo ""
echo "[PREBUILT-FXMGR] Start Time: $(date '+%Y-%m-%d %H:%M:%S')"
echo "[PREBUILT-FXMGR] Mode: $1 | Platform: $platform | User: $ARTIFACTORY_USER"
 
CRED="${ARTIFACTORY_USER}:${ARTIFACTORY_TOKEN}"

VERSION=$(grep BAZEL_CACHE_VERSION "$WORKSPACE/image/bazel_cache_version.txt" | cut -d '=' -f2)

PUT_PREBUILT_SERVER="https://$CRED@engci-maven-master.cisco.com/artifactory/bazel-cache-fxos-generic-local/fxplatform/uxbridge/${VERSION}/${platform}/prebuilt_fxmgr"
PULL_PREBUILT_SERVER="https://$CRED@engci-maven.cisco.com/artifactory/bazel-cache-fxos-generic/fxplatform/uxbridge/${VERSION}/${platform}/prebuilt_fxmgr"
 
# Generate MD5 checksums for specific fxmgr files (XML/XSD files only)
generate_check_files_md5() {
    local output_file="$1"
    
    > "$output_file"
    echo "[PREBUILT-FXMGR] Generating MD5 checksums for specific fxmgr files..."
    
    # Find all .xml files from fxmgr/common, fxmgr/xsd, fxmgr/model, fxmgr/ids
    find fxmgr/common -type f -name "*.xml" -exec md5sum {} \; 2>/dev/null >> "$output_file" || true
    find fxmgr/xsd -type f -name "*.xml" -exec md5sum {} \; 2>/dev/null >> "$output_file" || true
    find fxmgr/model -type f -name "*.xml" -exec md5sum {} \; 2>/dev/null >> "$output_file" || true
    find fxmgr/ids -type f -name "*.xml" -exec md5sum {} \; 2>/dev/null >> "$output_file" || true
    
    # Find all .xsd files from fxmgr/xsd
    find fxmgr/xsd -type f -name "*.xsd" -exec md5sum {} \; 2>/dev/null >> "$output_file" || true
    
    # Find all files from fxmgr/mofmodel and fxmgr/ngen
    find fxmgr/mofmodel -type f -exec md5sum {} \; 2>/dev/null >> "$output_file" || true
    find fxmgr/ngen -type f -exec md5sum {} \; 2>/dev/null >> "$output_file" || true
    
    # Sort the output
    sort -o "$output_file" "$output_file"
    
    local file_count=$(wc -l < "$output_file")
    echo "[PREBUILT-FXMGR] Processed $file_count files"
}
 
# Generate MD5 checksums for all fxmgr files (for pre/post java comparison)
generate_fxmgr_files_md5() {
    local output_file="$1"
    
    > "$output_file"
    echo "[PREBUILT-FXMGR] Generating MD5 checksums for all fxmgr files..."
    
    find fxmgr -type f -exec md5sum {} \; 2>/dev/null | sort > "$output_file" || true
    
    local file_count=$(wc -l < "$output_file")
    echo "[PREBUILT-FXMGR] Processed $file_count files"
}

# Function to update version header and files after extracting prebuilt artifacts
update_version_header() {
    echo "[PREBUILT-FXMGR] Updating version files and header..."
    
    # Source global variables
    source $WORKSPACE/global_variable_declaration.sh
    
    # Get interim version
    INTERIM_VERSION=`$WORKSPACE/tools/convertVersionTool.py -a "${BUILD_VERSION}"`
    
    # Generate version files
    date > ngen_version.txt
    echo $USER >> ngen_version.txt
    hostname >> ngen_version.txt
    echo ${INTERIM_VERSION} >> ngen_version.txt

    # Create directories and copy version files
    mkdir -p $WORKSPACE/fxmgr/sam/src/$FXMGR_BUILD_TYPE//install-ucsm/isan/etc/
    mkdir -p $WORKSPACE/fxmgr/sam/src/$FXMGR_BUILD_TYPE//install-kp/isan/etc/

    cp ngen_version.txt $WORKSPACE/fxmgr/sam/src/$FXMGR_BUILD_TYPE//install-ucsm/isan/etc/.ngen_version.txt 
    cp ngen_version.txt $WORKSPACE/fxmgr/sam/src/$FXMGR_BUILD_TYPE//install-kp/isan/etc/.ngen_version.txt 

    # Update version header file
    cp -vf $WORKSPACE/fxmgr/ngen/version-header-replacement.txt $WORKSPACE/fxmgr/sam/src/lib/osiris/core/base/Version.h
    
    # Cleanup
    rm -f ngen_version.txt
    
    echo "[PREBUILT-FXMGR] Version files and header update completed"
}
 
# Upload MD5 checksums to artifactory
if [[ "$1" == "md5_upload" ]]; then
    PRE_CHECK_MD5="${platform}_check_fxmgr_md5_list.txt"
    PRE_NGEN_FXMGR_MD5="${platform}_pre_fxmgr_md5_list.txt"
    
    # Generate XML/XSD MD5 for comparison
    generate_check_files_md5 "$PRE_CHECK_MD5"
    
    # Generate full fxmgr MD5 for pre-java state
    generate_fxmgr_files_md5 "$PRE_NGEN_FXMGR_MD5"
    
    # Upload to artifactory
    curl -f -sS -u "$CRED" -L -X PUT "$PUT_PREBUILT_SERVER/$PRE_CHECK_MD5" -T "$PRE_CHECK_MD5" 2>>$ERROR_LOG
    if [ $? -ne 0 ]; then
        echo "[PREBUILT-FXMGR] Unable to upload $PRE_CHECK_MD5 to artifactory"
    else
        echo "[PREBUILT-FXMGR] Uploaded $PRE_CHECK_MD5 to artifactory"
    fi

    print_elapsed $START_TIME
    echo "[PREBUILT-FXMGR] SUCCESS"
    echo ""
fi
 
# Upload differing files to artifactory
if [[ "$1" == "files_upload" ]]; then
    POST_NGEN_FXMGR_MD5="${platform}_post_fxmgr_md5_list.txt"
    PRE_NGEN_FXMGR_MD5="${platform}_pre_fxmgr_md5_list.txt"
    FILE_DIFF="file_diff.txt"
    
    # Generate full fxmgr MD5 for post-java state
    generate_fxmgr_files_md5 "$POST_NGEN_FXMGR_MD5"
    
    # Create temporary directory for comparison
    TMP_DIR=$(mktemp -d)
    trap 'rm -rf "$TMP_DIR"' EXIT
    
    TMP_FILE1_NAMES="$TMP_DIR/file1_names"
    TMP_FILE1_MD5="$TMP_DIR/file1_md5"
    TMP_FILE2_NAMES="$TMP_DIR/file2_names"
    TMP_FILE2_MD5="$TMP_DIR/file2_md5"
    TMP_NEW_FILES="$TMP_DIR/new_files"
    TMP_MISMATCH_FILES="$TMP_DIR/mismatch_files"
    
    # Extract filenames and MD5s (handle spaces in filenames)
    awk '{md5=$1; $1=""; filename=substr($0,2); print filename}' "$PRE_NGEN_FXMGR_MD5" | sort > "$TMP_FILE1_NAMES"
    awk '{md5=$1; $1=""; filename=substr($0,2); print filename " " md5}' "$PRE_NGEN_FXMGR_MD5" | sort > "$TMP_FILE1_MD5"
    awk '{md5=$1; $1=""; filename=substr($0,2); print filename}' "$POST_NGEN_FXMGR_MD5" | sort > "$TMP_FILE2_NAMES"
    awk '{md5=$1; $1=""; filename=substr($0,2); print filename " " md5}' "$POST_NGEN_FXMGR_MD5" | sort > "$TMP_FILE2_MD5"
 
    # Find new files and MD5 mismatches
    comm -13 "$TMP_FILE1_NAMES" "$TMP_FILE2_NAMES" > "$TMP_NEW_FILES"
    
    > "$TMP_MISMATCH_FILES"
    while IFS= read -r line; do
        md5_file2="${line##* }"
        filename="${line% *}"
        md5_file1=$(grep -F "$filename " "$TMP_FILE1_MD5" | awk '{print $NF}')
        
        if [[ -n "$md5_file1" && "$md5_file1" != "$md5_file2" ]]; then
            echo "$filename" >> "$TMP_MISMATCH_FILES"
        fi
    done < "$TMP_FILE2_MD5"
    
    # Count and report results
    NEW_COUNT=$(wc -l < "$TMP_NEW_FILES")
    MISMATCH_COUNT=$(wc -l < "$TMP_MISMATCH_FILES")
    TOTAL_DIFF=$((NEW_COUNT + MISMATCH_COUNT))
    
    echo "[PREBUILT-FXMGR] Newly added: $NEW_COUNT, MD5 mismatch: $MISMATCH_COUNT, Total diff: $TOTAL_DIFF"
    
    # Create file diff list
    > "$FILE_DIFF"
    [[ "$NEW_COUNT" -gt 0 ]] && cat "$TMP_NEW_FILES" >> "$FILE_DIFF"
    [[ "$MISMATCH_COUNT" -gt 0 ]] && cat "$TMP_MISMATCH_FILES" >> "$FILE_DIFF"
    echo "[PREBUILT-FXMGR] $FILE_DIFF generated with the list of differing files"
    
    # Create and upload tar file if there are differences
    if [[ "$TOTAL_DIFF" -gt 0 ]]; then
        TAR_FILE="${platform}_fxmgr_ngen_artifacts.tar.gz"
        echo "[PREBUILT-FXMGR] Creating compressed tar file with differing files..."
        
        if tar -czf "$TAR_FILE" --null -T <(tr '\n' '\0' < "$FILE_DIFF") 2>/dev/null; then
            TAR_SIZE=$(stat -c%s "$TAR_FILE" 2>/dev/null || echo 0)
            echo "[PREBUILT-FXMGR] Created $TAR_FILE with $TOTAL_DIFF files ($(format_size $TAR_SIZE))"
            curl -f -sS -u "$CRED" -L -X PUT "$PUT_PREBUILT_SERVER/$TAR_FILE" -T "$TAR_FILE" --compressed 2>>$ERROR_LOG
            echo "[PREBUILT-FXMGR] Uploaded $TAR_FILE to artifactory"
        else
            echo "[PREBUILT-FXMGR] Could not create tar file"
        fi
    else
        echo "[PREBUILT-FXMGR] No differing files found, skipping tar creation"
    fi
    
    # Cleanup
    rm -f "$PRE_CHECK_MD5" "$PRE_NGEN_FXMGR_MD5" "$POST_NGEN_FXMGR_MD5" "$FILE_DIFF" "$TAR_FILE"
    
    # Update version header after upload
    update_version_header

    print_elapsed $START_TIME
    echo "[PREBUILT-FXMGR] SUCCESS"
    echo ""
fi

# Pull and compare files from artifactory
if [[ "$1" == "files_pull" ]]; then
    LOCAL_CHECK_MD5_FILE="${platform}_local_check_fxmgr_md5_list.txt"
    REMOTE_CHECK_MD5_FILE="${platform}_check_fxmgr_md5_list.txt"
    
    generate_check_files_md5 "$LOCAL_CHECK_MD5_FILE"
    
    # Download remote MD5 list
    echo "[PREBUILT-FXMGR] Downloading $REMOTE_CHECK_MD5_FILE from artifactory..."
    if ! curl -f -sS -u "$CRED" -L --globoff -o "$REMOTE_CHECK_MD5_FILE" "$PULL_PREBUILT_SERVER/$REMOTE_CHECK_MD5_FILE" 2>>$ERROR_LOG; then
        echo "[PREBUILT-FXMGR] Unable to download $REMOTE_CHECK_MD5_FILE from artifactory"
        rm -f "$LOCAL_CHECK_MD5_FILE"
        print_elapsed $START_TIME
        echo ""
        exit 1
    fi
    echo "[PREBUILT-FXMGR] Downloaded $REMOTE_CHECK_MD5_FILE"
 
    # Compare local and remote MD5 lists
    TEMP_DIR=$(mktemp -d)
    trap 'rm -rf "$TEMP_DIR"' EXIT
    
    SORTED_LOCAL="$TEMP_DIR/sorted_local_md5.txt"
    SORTED_REMOTE="$TEMP_DIR/sorted_remote_md5.txt"
    
    sort "$LOCAL_CHECK_MD5_FILE" > "$SORTED_LOCAL"
    sort "$REMOTE_CHECK_MD5_FILE" > "$SORTED_REMOTE"
    
    md5_checksum_diff=$(diff -C1 "$SORTED_REMOTE" "$SORTED_LOCAL" | wc -l)
    
    if [[ "$md5_checksum_diff" != "0" ]]; then
        echo "[PREBUILT-FXMGR] MD5 differences found ($md5_checksum_diff) - Need to run JAVA Ngen Code"
        # Cleanup
        rm -f "$LOCAL_CHECK_MD5_FILE" "$REMOTE_CHECK_MD5_FILE"

        print_elapsed $START_TIME
        echo "[PREBUILT-FXMGR] SKIPPED (checksum mismatch)"
        echo ""
        exit 1
    else
        echo "[PREBUILT-FXMGR] Checksum validated - No MD5 differences found"
        
        # Download and extract tar file
        TAR_FILE="${platform}_fxmgr_ngen_artifacts.tar.gz"
        echo "[PREBUILT-FXMGR] Downloading $TAR_FILE from artifactory..."
 
        if curl -f -sS -u "$CRED" -L --globoff -o "$TAR_FILE" "$PULL_PREBUILT_SERVER/$TAR_FILE" --compressed 2>>$ERROR_LOG; then
            TAR_SIZE=$(stat -c%s "$TAR_FILE" 2>/dev/null || echo 0)
            echo "[PREBUILT-FXMGR] Downloaded $TAR_FILE ($(format_size $TAR_SIZE))"
            echo "[PREBUILT-FXMGR] Extracting files..."
            tar -xzf "$TAR_FILE"
            EXTRACTED_FILES=$(tar -tzf "$TAR_FILE" 2>/dev/null | wc -l || echo 0)
            echo "[PREBUILT-FXMGR] Extracted $EXTRACTED_FILES files"
            
            # Update version header after extraction
            update_version_header
            
            # Cleanup
            rm -f "$LOCAL_CHECK_MD5_FILE" "$REMOTE_CHECK_MD5_FILE" "$TAR_FILE"

            print_elapsed $START_TIME
            echo "[PREBUILT-FXMGR] SUCCESS"
            echo ""
            exit 0
        else
            echo "[PREBUILT-FXMGR] Could not download $TAR_FILE"
            # Cleanup
            rm -f "$LOCAL_CHECK_MD5_FILE" "$REMOTE_CHECK_MD5_FILE"

            print_elapsed $START_TIME
            echo ""
            exit 1
        fi
    fi
fi
