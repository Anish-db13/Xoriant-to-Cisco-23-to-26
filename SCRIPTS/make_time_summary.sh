#!/bin/bash
# filepath: analyze_build_times.sh

if [ $# -ne 1 ]; then
    echo "Usage: $0 <log_file>"
    exit 1
fi

LOG_FILE="$1"

if [ ! -f "$LOG_FILE" ]; then
    echo "Error: Log file '$LOG_FILE' not found"
    exit 1
fi

# Extract filename without extension and create output filename
BASE_NAME=$(basename "$LOG_FILE")

# Check if the extension is numeric (like .1, .2, etc.)
# If so, keep it as part of the filename
if [[ "$BASE_NAME" =~ \.([0-9]+)$ ]]; then
    # Numeric extension - keep it
    file_name_no_ext="$BASE_NAME"
else
    # Regular extension - remove it
    file_name_no_ext="${BASE_NAME%.*}"
fi

# Remove unwanted words and replace dots with underscores
clean_name="$file_name_no_ext"
clean_name="${clean_name//logs/}"    # Remove "logs"
clean_name="${clean_name//log/}"     # Remove "log"
clean_name="${clean_name//txt/}"     # Remove "txt"

# Replace dots with underscores, but handle numeric suffixes properly
# First replace all dots with underscores
clean_name="${clean_name//./_}"
OUTPUT_FILE="${clean_name}_time_profile.txt"

# Function to convert timestamp to seconds since epoch
timestamp_to_seconds() {
    date -d "$1" +%s 2>/dev/null
}

# Function to calculate duration in MM:SS format
calculate_duration() {
    local start_time="$1"
    local end_time="$2"
    
    local start_seconds=$(timestamp_to_seconds "$start_time")
    local end_seconds=$(timestamp_to_seconds "$end_time")
    
    if [ -z "$start_seconds" ] || [ -z "$end_seconds" ]; then
        echo "00:00"
        return
    fi
    
    local duration=$((end_seconds - start_seconds))
    local minutes=$((duration / 60))
    local seconds=$((duration % 60))
    
    printf "%02d:%02d" $minutes $seconds
}

# Extract timestamps from log file
declare -A timestamps

while IFS= read -r line; do
    if [[ $line =~ BUILD_TIME ]]; then
        # Extract timestamp (everything before " - BUILD_TIME")
        timestamp=$(echo "$line" | sed 's/ - BUILD_TIME.*//')
        
        # Extract the build stage
        stage=$(echo "$line" | sed 's/.*BUILD_TIME - //')
        
        # Store timestamp for each stage
        case "$stage" in
            "Full Build Start")
                timestamps[full_build_start]="$timestamp"
                ;;
            "Full Build End")
                timestamps[full_build_end]="$timestamp"
                ;;
            "FXOS Start")
                timestamps[fxos_start]="$timestamp"
                ;;
            "FXOS End")
                timestamps[fxos_end]="$timestamp"
                ;;
            "Bitbake Start")
                timestamps[bitbake_start]="$timestamp"
                ;;
            "Bitbake End")
                timestamps[bitbake_end]="$timestamp"
                ;;
            "Common Start")
                timestamps[common_start]="$timestamp"
                ;;
            "Common End")
                timestamps[common_end]="$timestamp"
                ;;
            "Platform Start")
                timestamps[platform_start]="$timestamp"
                ;;
            "Platform End")
                timestamps[platform_end]="$timestamp"
                ;;
            "Fxmgr Start")
                timestamps[fxmgr_start]="$timestamp"
                ;;
            "Fxmgr End")
                timestamps[fxmgr_end]="$timestamp"
                ;;
            "Common fxmgr Start")
                timestamps[common_fxmgr_start]="$timestamp"
                ;;
            "Common fxmgr End")
                timestamps[common_fxmgr_end]="$timestamp"
                ;;
            "Java Start")
                timestamps[java_start]="$timestamp"
                ;;
            "Java End")
                timestamps[java_end]="$timestamp"
                ;;
            "fxmgr/sam/src/ Start")
                timestamps[sam_start]="$timestamp"
                ;;
            "fxmgr/sam/src/ End")
                timestamps[sam_end]="$timestamp"
                ;;
            "Zip_Mibs Start")
                timestamps[mibs_start]="$timestamp"
                ;;
            "Zip_Mibs End")
                timestamps[mibs_end]="$timestamp"
                ;;
            "Image Signing Start")
                timestamps[image_signing_start]="$timestamp"
                ;;
            "Image Signing End")
                timestamps[image_signing_end]="$timestamp"
                ;;
        esac
    fi
done < "$LOG_FILE"

# Calculate durations
bitbake_duration=$(calculate_duration "${timestamps[bitbake_start]}" "${timestamps[bitbake_end]}")

# FXOS = FXOS total - Bitbake time
fxos_total_seconds=$(($(timestamp_to_seconds "${timestamps[fxos_end]}") - $(timestamp_to_seconds "${timestamps[fxos_start]}")))
bitbake_seconds=$(($(timestamp_to_seconds "${timestamps[bitbake_end]}") - $(timestamp_to_seconds "${timestamps[bitbake_start]}")))
fxos_adjusted_seconds=$((fxos_total_seconds - bitbake_seconds))

# Common = Common + Common fxmgr
common_seconds=$(($(timestamp_to_seconds "${timestamps[common_end]}") - $(timestamp_to_seconds "${timestamps[common_start]}")))
common_fxmgr_seconds=$(($(timestamp_to_seconds "${timestamps[common_fxmgr_end]}") - $(timestamp_to_seconds "${timestamps[common_fxmgr_start]}")))
total_common_seconds=$((common_seconds + common_fxmgr_seconds))

# Platform
platform_seconds=$(($(timestamp_to_seconds "${timestamps[platform_end]}") - $(timestamp_to_seconds "${timestamps[platform_start]}")))

# Combined FXOS, Common, Platform
combined_seconds=$((fxos_adjusted_seconds + total_common_seconds + platform_seconds))
combined_minutes=$((combined_seconds / 60))
combined_seconds_rem=$((combined_seconds % 60))
combined_duration=$(printf "%02d:%02d" $combined_minutes $combined_seconds_rem)

# Java
java_duration=$(calculate_duration "${timestamps[java_start]}" "${timestamps[java_end]}")

# FXMGR SAM
sam_duration=$(calculate_duration "${timestamps[sam_start]}" "${timestamps[sam_end]}")

# MIB
mibs_duration=$(calculate_duration "${timestamps[mibs_start]}" "${timestamps[mibs_end]}")

# Final Image (Image Signing Start to End)
final_image_duration=$(calculate_duration "${timestamps[image_signing_start]}" "${timestamps[image_signing_end]}")

# Total time
total_duration=$(calculate_duration "${timestamps[full_build_start]}" "${timestamps[full_build_end]}")

# Output results in aligned format to file
{
printf "%s - %s\n" "$bitbake_duration" "Bitbake Build"
printf "%s - %s\n" "$combined_duration" "FXOS, Common, Platform Build"
printf "%s - %s\n" "$java_duration" "Java Code Generation"
printf "%s - %s\n" "$sam_duration" "FXMGR SAM Build"
printf "%s - %s\n" "$mibs_duration" "MIB Generation"
printf "%s - %s\n" "$final_image_duration" "Final Image Signing"
printf "%s - %s\n" "$total_duration" "Total Build Time"
} > "$OUTPUT_FILE"

echo "Time profile saved to: $OUTPUT_FILE"
