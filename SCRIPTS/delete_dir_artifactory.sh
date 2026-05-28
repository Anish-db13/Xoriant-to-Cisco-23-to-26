#!/bin/bash
set -e

# Record start time
START_TIME=$(date '+%Y-%m-%d %H:%M:%S')
echo "Start Time - $START_TIME"

echo "Script to delete prebuilt folders from Artifactory"
echo "=================================================="

CRED="fp-build-deploy.gen:<YOUR_ARTIFACTORY_TOKEN>"

# List of platforms to delete
platforms=("FP1K" "FP3K")

# Base path
base_path="2_19_MAIN_GIT"
# Define repositories
repositories=(
    "https://engci-maven-master.cisco.com/artifactory/bazel-cache-generic-local/fxplatform"
    "https://engci-maven.cisco.com/artifactory/bazel-cache-generic/fxplatform"
    "https://engci-maven-master.cisco.com/artifactory/bazel-cache-generic/fxplatform"
)


# Define cache types globally
cache_types=("remote_cache" "rcache")

echo ""
echo "Folders to be deleted:"
for repo in "${repositories[@]}"; do
    echo "From repository: $repo"
    for platform in "${platforms[@]}"; do
        for cache_type in "${cache_types[@]}"; do
            _folder="${base_path}/${platform}/${cache_type}"
            echo "  - $_folder"
        done
    done
    echo ""
done

echo ""
read -p "Are you sure you want to delete these folders? (yes/no): " confirmation

if [[ "$confirmation" != "yes" ]]; then
    echo "Deletion cancelled."
    exit 0
fi

echo ""
echo "Starting deletion..."
echo "-------------------"

SUCCESS_COUNT=0
FAIL_COUNT=0

# Loop through all repositories and delete folders
for repo in "${repositories[@]}"; do
    echo "Processing repository: $repo"
    echo "-------------------"
    for platform in "${platforms[@]}"; do
        for cache_type in "${cache_types[@]}"; do
            _folder="${base_path}/${platform}/${cache_type}"
            delete_url="$repo/$_folder"
            
            echo "Deleting: $_folder from $repo"
            
            if curl -f -sS -u "$CRED" -X DELETE "$delete_url" 2>/dev/null; then
                echo "  ✓ Successfully deleted $platform/$cache_type"
                SUCCESS_COUNT=$((SUCCESS_COUNT + 1))
            else
                echo "  ✗ Failed to delete $platform/$cache_type (might not exist or permission denied)"
                FAIL_COUNT=$((FAIL_COUNT + 1))
            fi
            echo ""
        done
    done
    echo ""
done

echo "=================================================="
echo "Deletion Summary:"
echo "  Successful: $SUCCESS_COUNT"
echo "  Failed: $FAIL_COUNT"
TOTAL=$((${#platforms[@]} * ${#cache_types[@]} * ${#repositories[@]}))
echo "  Total attempts: $TOTAL"

# Record end time
END_TIME=$(date '+%Y-%m-%d %H:%M:%S')
echo ""
echo "End Time - $END_TIME"
