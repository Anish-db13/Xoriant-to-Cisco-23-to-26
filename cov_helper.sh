#!/bin/bash
#------------------------------------------------------------------
# Copyright (c) 2025 by Cisco Systems, Inc.
# All rights reserved.
#------------------------------------------------------------------
#
# Coverity Desktop Analysis Helper Script
# This script handles all Coverity-related operations for Bazel builds
#
# Usage:
#   cov_helper.sh <action> [options]
#
# Actions:
#   export_json    - Export emit database to JSON
#   push_json      - Push export.json to artifactory
#   pull_json      - Pull export.json from artifactory
#   fix_paths      - Fix paths in export.json for current workspace
#   import_json    - Import JSON to create intdir
#   run_desktop    - Run cov-run-desktop on Git Modified files
#   run_analyze      - Run cov-analyze on merged intdir
#   commit_defects   - Commit defects to Coverity Connect
#   gen_intdir     - Combined: export + push (for GEN_INTDIR=1)
#   desktop_analysis - Combined: pull + fix + import + analyze (for COV_BUILD=1)
#
# Required Environment Variables:
#   WORKSPACE          - Root workspace directory
#   PREBUILT_PLATFORM  - Platform name (FP3K, FP4K, ARM, etc.)
#   ARTIFACTORY_USER   - Artifactory username
#   ARTIFACTORY_TOKEN  - Artifactory token
#
#------------------------------------------------------------------

set -e

# Coverity paths and configuration
COV_PATH="/auto/stbu-tools/fxplatform/coverity/cov-analysis-linux64-2024.12.0"
COV_MANAGE_EMIT="${COV_PATH}/bin/cov-manage-emit"
COV_RUN_DESKTOP="${COV_PATH}/bin/cov-run-desktop"
COV_ANALYZE="${COV_PATH}/bin/cov-analyze"
COV_COMMIT="${COV_PATH}/bin/cov-commit-defects"
COV_PARSE_WARNINGS="${COV_PATH}/config/parse_warnings.conf"
COV_AUTH_KEY="/home/fpfxbld/coverity-auth-key/auth-key.txt"
COV_SERVER_URL="https://releng24.cisco.com:8082"

# Validate required environment variables
validate_env() {
    local missing=0
    if [ -z "$WORKSPACE" ]; then
        echo "INFO: WORKSPACE environment variable is not set"
        missing=1
    fi
    if [ -z "$PREBUILT_PLATFORM" ]; then
        echo "INFO: PREBUILT_PLATFORM environment variable is not set"
        missing=1
    fi
    if [ -z "$ARTIFACTORY_USER" ]; then
        echo "INFO: ARTIFACTORY_USER environment variable is not set"
        missing=1
    fi
    if [ -z "$ARTIFACTORY_TOKEN" ]; then
        echo "INFO: ARTIFACTORY_TOKEN environment variable is not set"
        missing=1
    fi
    if [ $missing -eq 1 ]; then
        exit 1
    fi
}

# Set derived variables
setup_vars() {
    COV_INTDIR="${WORKSPACE}/image/intdir"
    COV_EXPORT_JSON="${WORKSPACE}/image/export.json"
    COV_STREAM="fxplatform-uxbridge"
    BAZEL_GIT="bazel-Git"
    #COV_STREAM=$(cat "${WORKSPACE}/fxos/tools/coverity-project")
        
    # Append platform suffix based on PREBUILT_PLATFORM
    case "$PREBUILT_PLATFORM" in
        "smp")      COV_STREAM="${COV_STREAM}-smp-${BAZEL_GIT}" ;;
        "ssp")      COV_STREAM="${COV_STREAM}-ssp-${BAZEL_GIT}" ;;
        "FP1K")     COV_STREAM="${COV_STREAM}-wm-${BAZEL_GIT}" ;;
        "FP3K")     COV_STREAM="${COV_STREAM}-tpk-${BAZEL_GIT}" ;;
        "FP4K")     COV_STREAM="${COV_STREAM}-wa-${BAZEL_GIT}" ;;
        "ARM")      COV_STREAM="${COV_STREAM}-arm-${BAZEL_GIT}" ;;
        "ARMV")     COV_STREAM="${COV_STREAM}-armv-${BAZEL_GIT}" ;;
        "ARSENAL")  COV_STREAM="${COV_STREAM}-arsenal-${BAZEL_GIT}" ;;
        "NINEELMS")  COV_STREAM="${COV_STREAM}-nineelms-${BAZEL_GIT}" ;;
        "WPK")      COV_STREAM="${COV_STREAM}-wpk-${BAZEL_GIT}" ;;
        *)          echo "Warning: Unknown platform ${PREBUILT_PLATFORM}, using base stream: ${COV_STREAM}" ;;
    esac
    
    echo "Using COV_STREAM: ${COV_STREAM}"
    
    # Artifactory paths
    COV_CACHE_REPO="engci-maven-master.cisco.com/artifactory/bazel-cache-fxos-generic-local"
    COV_ARTIFACTORY_PATH="https://${ARTIFACTORY_USER}:${ARTIFACTORY_TOKEN}@${COV_CACHE_REPO}/fxplatform/uxbridge/prebuilt_cov/${PREBUILT_PLATFORM}"
    
    # Bazel hash detection for path fixing
    REPO_DIR=$(basename "$WORKSPACE")
    BAZEL_USER_DIR="${WORKSPACE}/_bazel/bazel/_bazel_${USER}"
    BAZEL_HASH=$(ls "$BAZEL_USER_DIR" 2>/dev/null | head -1)
    BAZEL_EXECROOT="${BAZEL_USER_DIR}/${BAZEL_HASH}/execroot/_main"
}

# Export emit database to JSON
export_json() {
    echo "=========================================="
    echo "Exporting Coverity emit database to JSON..."
    echo "=========================================="
    mkdir -p "${WORKSPACE}/image"
    ${COV_MANAGE_EMIT} --dir "${COV_INTDIR}" export-json-build --output-file "${COV_EXPORT_JSON}"
    echo "Export completed: ${COV_EXPORT_JSON}"
}

# Push export.json to artifactory
push_json() {
    echo "=========================================="
    echo "Pushing export.json to artifactory..."
    echo "=========================================="
    if curl -f -T "${COV_EXPORT_JSON}" "${COV_ARTIFACTORY_PATH}/export.json"; then
        echo "Successfully pushed export.json to artifactory"
    else
        echo "INFO: Failed to push export.json to artifactory"
    fi
}

# Pull export.json from artifactory
pull_json() {
    echo "=========================================="
    echo "Pulling export.json from artifactory..."
    echo "=========================================="
    mkdir -p "${WORKSPACE}/image"
    if curl -f -o "${COV_EXPORT_JSON}" "${COV_ARTIFACTORY_PATH}/export.json"; then
        echo "Successfully pulled export.json to ${COV_EXPORT_JSON}"
        return 0
    else
        echo "INFO: Failed to pull export.json from artifactory. Skipping Coverity Scan!"
        return 1
    fi
}

# Fix paths in export.json for current workspace
fix_paths() {
    echo "=========================================="
    echo "Fixing paths in export.json for current workspace..."
    echo "=========================================="
    if [ ! -f "${COV_EXPORT_JSON}" ]; then
        echo "INFO: export.json not found at ${COV_EXPORT_JSON}. Skipping Coverity Scan!"
        return 1
    fi
    echo "Current WORKSPACE: ${WORKSPACE}"
    echo "USER: ${USER}"
    echo "BAZEL_HASH: ${BAZEL_HASH}"
    
    # Extract the original workspace path from export.json
    # Pattern: <workspace>/_bazel/bazel/_bazel_<user>/<hash>/execroot/_main
    ORIG_WORKSPACE=$(grep -oP '[^"]*(?=/_bazel/bazel/_bazel_)' "${COV_EXPORT_JSON}" 2>/dev/null | head -1)
    
    if [ -z "$ORIG_WORKSPACE" ]; then
        echo "Warning: Could not detect original workspace path, trying alternative pattern..."
        # Alternative: look for path before /image/ or /fxos/
        ORIG_WORKSPACE=$(grep -oP '[^"]*(?=/fxos/)' "${COV_EXPORT_JSON}" 2>/dev/null | head -1)
    fi
    
    echo "Original WORKSPACE detected: ${ORIG_WORKSPACE}"
    
    if [ -n "$ORIG_WORKSPACE" ] && [ "$ORIG_WORKSPACE" != "$WORKSPACE" ]; then
        echo "Replacing workspace path: ${ORIG_WORKSPACE} -> ${WORKSPACE}"
        # Escape special characters for sed
        ORIG_ESCAPED=$(echo "$ORIG_WORKSPACE" | sed 's/[&/\]/\\&/g')
        WORKSPACE_ESCAPED=$(echo "$WORKSPACE" | sed 's/[&/\]/\\&/g')
        sed -i "s|${ORIG_ESCAPED}|${WORKSPACE_ESCAPED}|g" "${COV_EXPORT_JSON}"
    fi
    
    # Fix username in bazel path
    sed -i "s|_bazel_[a-zA-Z0-9_]*|_bazel_${USER}|g" "${COV_EXPORT_JSON}"
    
    # Fix bazel hash
    sed -i "s|/\([a-f0-9]\{32\}\)/execroot|/${BAZEL_HASH}/execroot|g" "${COV_EXPORT_JSON}"
    
    echo "Path fixing completed"
}

# Import JSON to create intdir
import_json() {
    echo "=========================================="
    echo "Importing export.json to create intdir..."
    echo "=========================================="
    mkdir -p "${COV_INTDIR}"
    time ${COV_MANAGE_EMIT} --dir "${COV_INTDIR}" import-json-build \
        --input-file "${COV_EXPORT_JSON}" \
        --compilation-log "${WORKSPACE}/image/compile-log.txt" \
        --parallel auto
    echo "Import completed"
}

# Run cov-analyze on the intdir
run_analyze() {
    echo "=========================================="
    echo "Running cov-analyze on intdir..."
    echo "=========================================="
    
    if [ ! -d "${COV_INTDIR}" ]; then
        echo "ERROR: Intdir not found at ${COV_INTDIR}"
        exit 1
    fi
    
    time ${COV_ANALYZE} \
        --dir "${COV_INTDIR}" \
        --jvm-max-mem 4096 \
        --strip-path "${WORKSPACE}" \
        --parse-warnings-config "${COV_PARSE_WARNINGS}" \
        --all \
        --disable=FB.DM_DEFAULT_ENCODING \
        --disable=FB.UMAC_UNCALLABLE_METHOD_OF_ANONYMOUS_CLASS \
        --enable=HARDCODED_CREDENTIALS \
        --enable=UNENCRYPTED_SENSITIVE_DATA \
        --enable=USER_POINTER \
        --enable=WEAK_GUARD \
        --enable=WEAK_PASSWORD_HASH
    
    echo "cov-analyze completed"
}

# Commit defects to Coverity Connect
commit_defects() {
    echo "=========================================="
    echo "Committing defects to Coverity Connect..."
    echo "=========================================="

    # Add bazel suffix for stream name
    COV_STREAM="${COV_STREAM}-bazel-Git"
    echo "Using COV_STREAM: ${COV_STREAM}"
    
    if [ ! -d "${COV_INTDIR}" ]; then
        echo "ERROR: Intdir not found at ${COV_INTDIR}"
        exit 1
    fi
    
    if [ ! -f "${COV_AUTH_KEY}" ]; then
        echo "WARNING: Auth key not found at ${COV_AUTH_KEY}, skipping commit"
        return 0
    fi
    
    ${COV_COMMIT} \
        --dir "${COV_INTDIR}" \
        --stream "${COV_STREAM}" \
        --url "${COV_SERVER_URL}" \
        --auth-key-file "${COV_AUTH_KEY}"
    
    echo "Defects committed to Coverity Connect"
}

# Get Git modified source files and run cov-run-desktop
run_desktop() {
    echo "=========================================="
    echo "Getting Git modified files and running Coverity desktop analysis..."
    echo "=========================================="

    echo "Using COV_STREAM: ${COV_STREAM}"
    
    # Get Git repository root
    GIT_ROOT=$(git -C "${WORKSPACE}" rev-parse --show-toplevel 2>/dev/null)
    if [ -z "$GIT_ROOT" ]; then
        echo "INFO: Unable to determine Git repository root"
        exit 1
    fi
    echo "GIT_ROOT: $GIT_ROOT"

    # Compare against target branch for PR builds
    TARGET_BRANCH="origin/uxbridge/FXOS_2_19_MAIN"
    echo "Comparing against target branch: $TARGET_BRANCH"
    
    # Get modified source files compared to target branch
    MERGE_BASE=$(cd "$GIT_ROOT" && git merge-base HEAD $TARGET_BRANCH 2>/dev/null)
    COV_FILES=$(cd "$GIT_ROOT" && git diff --name-only $MERGE_BASE HEAD 2>/dev/null | \
        grep -E '\.(c|cc|cpp|cxx|h|hpp)$' | while read -r f; do
            echo "${GIT_ROOT}/${f}"
        done)
    
    if [ -z "$COV_FILES" ]; then
        echo "No source files modified in Git for analysis"
        exit 0
    fi
    
    echo "Files to analyze:"
    echo "$COV_FILES"
    
    # Convert to bazel execroot paths
    BAZEL_FILES=""
    for f in $COV_FILES; do
        REL_PATH=$(echo "$f" | sed "s|$GIT_ROOT/||")
        BAZEL_PATH="${BAZEL_EXECROOT}/${REL_PATH}"
        if [ -f "$BAZEL_PATH" ]; then
            BAZEL_FILES="$BAZEL_FILES $BAZEL_PATH"
        else
            echo "Warning: Bazel path not found for $f"
        fi
    done
    
    if [ -z "$BAZEL_FILES" ]; then
        echo "No matching files found in Bazel execroot"
        exit 0
    fi
    
    echo "Running cov-run-desktop on:"
    echo "$BAZEL_FILES"
    
    time ${COV_RUN_DESKTOP} --stream "${COV_STREAM}" --dir "${COV_INTDIR}" \
        --reference-snapshot "latest" --set-new-defect-owner false \
        --exit1-if-defects false --present-in-reference=false \
        --scm git --scm-project-root "$GIT_ROOT" \
        $BAZEL_FILES | tee "${COV_INTDIR}/saOut.txt"
    
    echo "Desktop analysis completed"
    
    exit 0
}

# Combined: export + push (for GEN_INTDIR=1)
gen_intdir() {
    echo "=========================================="
    echo "Coverity intdir generation and export..."
    echo "=========================================="
    export_json
    push_json
    run_analyze
    commit_defects
    echo "Coverity intdir generation and export completed"
}

# Combined: pull + fix + import + analyze (for COV_BUILD=1)
desktop_analysis() {
    echo "=========================================="
    echo "Coverity desktop analysis..."
    echo "=========================================="
    if ! pull_json; then
        echo "INFO: export.json not available from artifactory. Skipping Coverity desktop analysis."
        exit 0
    fi
    if [ ! -f "${COV_EXPORT_JSON}" ]; then
        echo "INFO: export.json not found at ${COV_EXPORT_JSON}. Skipping Coverity desktop analysis."
        exit 0
    fi
    fix_paths
    import_json
    run_desktop
    echo "Coverity desktop analysis completed"
}

# Print usage
usage() {
    echo "Usage: $0 <action>"
    echo ""
    echo "Actions:"
    echo "  export_json      - Export emit database to JSON"
    echo "  push_json        - Push export.json to artifactory"
    echo "  pull_json        - Pull export.json from artifactory"
    echo "  fix_paths        - Fix paths in export.json for current workspace"
    echo "  import_json      - Import JSON to create intdir"
    echo "  run_analyze      - Run cov-analyze on merged intdir"
    echo "  commit_defects   - Commit defects to Coverity Connect"
    echo "  run_desktop      - Run cov-run-desktop on Git Modified files"
    echo "  gen_intdir       - Combined: merge + export + push + analyze + commit (for GEN_INTDIR=1)"
    echo "  desktop_analysis - Combined: pull + fix + import + analyze (for COV_BUILD=1)"
    echo ""
    echo "Required Environment Variables:"
    echo "  WORKSPACE          - Root workspace directory"
    echo "  PREBUILT_PLATFORM  - Platform name (FP3K, FP4K, ARM, etc.)"
    echo "  ARTIFACTORY_USER   - Artifactory username"
    echo "  ARTIFACTORY_TOKEN  - Artifactory token"
    exit 1
}

# Main
main() {
    if [ $# -lt 1 ]; then
        usage
    fi
    
    ACTION=$1
    
    validate_env
    setup_vars
    
    case "$ACTION" in
        export_json)
            export_json
            ;;
        push_json)
            push_json
            ;;
        pull_json)
            pull_json
            ;;
        fix_paths)
            fix_paths
            ;;
        import_json)
            import_json
            ;;
        run_analyze)
            run_analyze
            ;;
        commit_defects)
            commit_defects
            ;;
        run_desktop)
            run_desktop
            ;;
        gen_intdir)
            gen_intdir
            ;;
        desktop_analysis)
            desktop_analysis
            ;;
        *)
            echo "INFO: Unknown action: $ACTION"
            usage
            ;;
    esac
}

main "$@"
