#!/bin/bash

if [ $# -ne 1 ]; then
    echo "Usage: $0 <build_log_file>"
    exit 1
fi

logfile="$1"
temp_out="timing_summary.txt"
> "$temp_out"

declare -A time_map
declare -A order_map
declare -a label_order
declare -a lines

mapfile -t lines < "$logfile"
last_desc="Command Line Script"
label_index=0

for ((i = 0; i < ${#lines[@]}; i++)); do
    line="${lines[$i]}"

    if [[ "$line" =~ ^real[[:space:]]+([0-9]+)m([0-9.]+)s ]]; then
        min="${BASH_REMATCH[1]}"
        sec="${BASH_REMATCH[2]}"

        # Find the nearest description
        for ((j = i-1; j >= 0; j--)); do
            prev="${lines[$j]}"
            if [[ "$prev" =~ ^Target[[:space:]]+//.* ]]; then
                last_desc=$(echo "$prev" | awk '{print $2}')
                break
            elif [[ "$prev" =~ ^NOTE:.*do_build ]]; then
                last_desc="Bitbake Build"
                break
            elif [[ "$prev" == *fxos-k9* ]]; then
                last_desc="FXMGR Signing"
                break
            elif [[ "$prev" == *fxos-k8* ]]; then
                last_desc="Platform Image Signing"
                break
            elif [[ "$prev" == *"Java NGen code"* || "$prev" == *NGen.jar* ]]; then
                last_desc="Java NGen Codegen"
                break
            fi
        done

        # Use awk for accurate floating-point math
        total_sec=$(awk -v m="$min" -v s="$sec" 'BEGIN { printf "%.3f", (m * 60) + s }')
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
    read h m s <<< $(awk -v t="$total_sec" 'BEGIN {
        h = int(t / 3600);
        m = int((t % 3600) / 60);
        s = t - (h * 3600 + m * 60);
        printf "%02d %02d %.3f", h, m, s
    }')

    printf "%02d Hrs %02d Mins %06.3f Secs  %s\n" "$h" "$m" "$s" "$label" >> "$temp_out" 2>/dev/null
done

echo "Timing summary written to $temp_out"
