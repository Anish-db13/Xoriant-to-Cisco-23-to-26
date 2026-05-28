#!/bin/bash

if [ $# -ne 1 ]; then
    echo "Usage: $0 <build_log_file>"
    exit 1
fi

logfile="$1"

# Extract filename without extension and create output filename
base_name=$(basename "$logfile")

# Check if the extension is numeric (like .1, .2, etc.)
# If so, keep it as part of the filename
if [[ "$base_name" =~ \.([0-9]+)$ ]]; then
    # Numeric extension - keep it
    file_name_no_ext="$base_name"
else
    # Regular extension - remove it
    file_name_no_ext="${base_name%.*}"
fi

# Remove unwanted words and replace dots with underscores
clean_name="$file_name_no_ext"
clean_name="${clean_name//logs/}"    # Remove "logs"
clean_name="${clean_name//log/}"     # Remove "log"
clean_name="${clean_name//txt/}"     # Remove "txt"

# Replace dots with underscores, but handle numeric suffixes properly
# First replace all dots with underscores
clean_name="${clean_name//./_}"
temp_out="${clean_name}_time_profile.txt"
> "$temp_out"

declare -A time_map
declare -A order_map
declare -a label_order
declare -a lines

mapfile -t lines < "$logfile"
last_desc=""
label_index=0

# Find the line number where Bitbake build starts (Entering directory */linux)
# Look for the MAIN linux build, not fxos/linux
bitbake_start_line=-1
for ((i = 0; i < ${#lines[@]}; i++)); do
    line="${lines[$i]}"
    clean_line="${line#*\] }"
    if [[ "$clean_line" == "$line" ]]; then
        clean_line="$line"
    fi
    # Match "Entering directory */linux" but NOT "*/fxos/linux"
    if [[ "$clean_line" =~ Entering\ directory.*\'/.*\/linux\'$ ]] && [[ ! "$clean_line" =~ fxos/linux ]]; then
        bitbake_start_line=$i
        break
    fi
done

# NEW APPROACH: Scan through lines looking for target descriptions,
# then look FORWARD for timing
for ((i = 0; i < ${#lines[@]}; i++)); do
    line="${lines[$i]}"
    
    # Remove Jenkins timestamp prefix if present [YYYY-MM-DDTHH:MM:SS.MMMZ]
    clean_line="${line#*\] }"
    # If no timestamp was present, use original line
    if [[ "$clean_line" == "$line" ]]; then
        clean_line="$line"
    fi

    # Check for "Total Duration: MM:SS" pattern for Bitbake Build
    if [[ "$clean_line" =~ Total[[:space:]]Duration:[[:space:]]+([0-9]+):([0-9]+) ]]; then
        duration_min="${BASH_REMATCH[1]}"
        duration_sec="${BASH_REMATCH[2]}"
        
        # Convert to seconds
        duration_total_sec=$(awk -v m="$duration_min" -v s="$duration_sec" 'BEGIN { printf "%.3f", (m * 60) + s }')
        
        # Add to Bitbake Build time
        prev_total="${time_map[Bitbake Build]:-0}"
        time_map["Bitbake Build"]=$(awk -v a="$prev_total" -v b="$duration_total_sec" 'BEGIN { printf "%.3f", a + b }')
        
        # Track order if first occurrence
        if [[ -z "${order_map[Bitbake Build]}" ]]; then
            order_map["Bitbake Build"]=$label_index
            label_order+=("Bitbake Build")
            ((label_index++))
        fi
    fi

    if [[ "$clean_line" =~ ^real[[:space:]]+([0-9]+)m([0-9.]+)s ]]; then
        # Skip all "real" times that appear BEFORE the Bitbake build starts
        if [[ $bitbake_start_line -gt 0 ]] && [[ $i -lt $bitbake_start_line ]]; then
            continue
        fi
        
        min="${BASH_REMATCH[1]}"
        sec="${BASH_REMATCH[2]}"

        # Check if this timing comes after "Leaving directory" with fxos/linux or /linux
        # Look back a few lines to find the "Leaving directory" pattern
        bitbake_timing=false
        for ((k = i-1; k >= i-5 && k >= 0; k--)); do
            check_line="${lines[$k]}"
            check_clean="${check_line#*\] }"
            if [[ "$check_clean" == "$check_line" ]]; then
                check_clean="$check_line"
            fi
            if [[ "$check_clean" == *"Leaving directory"*"/fxos/linux"* ]] || [[ "$check_clean" == *"Leaving directory"*"/linux"* ]]; then
                last_desc="Bitbake Build"
                bitbake_timing=true
                break
            fi
        done

        # If not bitbake timing, find the nearest description by looking BACKWARD
        if [[ "$bitbake_timing" == false ]]; then
            found_desc=false
            for ((j = i-1; j >= 0 && j > i-3000; j--)); do
                prev="${lines[$j]}"
                prev_clean="${prev#*\] }"
                if [[ "$prev_clean" == "$prev" ]]; then
                    prev_clean="$prev"
                fi
                
                # PRIORITY 1: Look for "Target //... up-to-date:" lines (final bazel output)
                if [[ "$prev_clean" =~ ^Target[[:space:]]+([^[:space:]]+)[[:space:]]+up-to-date: ]]; then
                    last_desc="${BASH_REMATCH[1]}"
                    found_desc=true
                    break
                # PRIORITY 2: Look for older style "Target //..." lines
                elif [[ "$prev_clean" =~ ^Target[[:space:]]+//.* ]]; then
                    last_desc=$(echo "$prev_clean" | awk '{print $2}')
                    found_desc=true
                    break
                elif [[ "$prev_clean" == *fxos-k9* ]]; then
                    last_desc="FXMGR Signing"
                    found_desc=true
                    break
                elif [[ "$prev_clean" == *fxos-k8* ]]; then
                    last_desc="Platform Image Signing"
                    found_desc=true
                    break
                elif [[ "$prev_clean" == *"Java NGen code"* || "$prev_clean" == *NGen.jar* ]]; then
                    last_desc="Java NGen Codegen"
                    found_desc=true
                    break
                fi
            done
            
            # If still not found by looking backward, try looking FORWARD (for Jenkins logs where timing comes before target)
            if [[ "$found_desc" == false ]]; then
                for ((j = i+1; j < ${#lines[@]} && j < i+3000; j++)); do
                    next="${lines[$j]}"
                    next_clean="${next#*\] }"
                    if [[ "$next_clean" == "$next" ]]; then
                        next_clean="$next"
                    fi
                    
                    # Look for "Target //... up-to-date:" in forward direction
                    if [[ "$next_clean" =~ ^Target[[:space:]]+([^[:space:]]+)[[:space:]]+up-to-date: ]]; then
                        last_desc="${BASH_REMATCH[1]}"
                        found_desc=true
                        break
                    # Also check for INFO: Analyzed target (fallback)
                    elif [[ "$next_clean" =~ ^INFO:[[:space:]]*Analyzed[[:space:]]target[[:space:]]+([^[:space:]]+) ]]; then
                        last_desc="${BASH_REMATCH[1]}"
                        found_desc=true
                        break
                    fi
                done
            fi
            
            # Skip this timing if no description found
            if [[ "$found_desc" == false ]]; then
                continue
            fi
        fi

        # Use awk for accurate floating-point math
        total_sec=$(awk -v m="$min" -v s="$sec" 'BEGIN { printf "%.3f", (m * 60) + s }')
        
        # Accumulate the timing
        prev_total="${time_map[$last_desc]:-0}"
        time_map["$last_desc"]=$(awk -v a="$prev_total" -v b="$total_sec" 'BEGIN { printf "%.3f", a + b }')

        # Track order of appearance
        if [[ -z "${order_map[$last_desc]}" ]]; then
            order_map["$last_desc"]=$label_index
            label_order+=("$last_desc")
            ((label_index++))
        fi
    fi
done

# Write output in first-seen order
for label in "${label_order[@]}"; do
    total_sec=${time_map[$label]}
    # Convert to MM:SS format properly
    total_minutes=$(awk -v t="$total_sec" 'BEGIN { printf "%.0f", int(t / 60) }')
    remaining_seconds=$(awk -v t="$total_sec" -v m="$total_minutes" 'BEGIN { printf "%.0f", int(t - (m * 60)) }')
    
    printf "%02d:%02d - %s\n" "$total_minutes" "$remaining_seconds" "$label" >> "$temp_out" 2>/dev/null
done

echo "Timing summary written to $temp_out"
