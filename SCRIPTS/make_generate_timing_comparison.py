#!/usr/bin/env python3
import os
import sys
import csv
import re
from pathlib import Path

def parse_time_to_minutes(time_str):
    """Convert MM:SS format to total minutes as float"""
    try:
        parts = time_str.split(':')
        minutes = int(parts[0])
        seconds = int(parts[1])
        return minutes + (seconds / 60.0)
    except:
        return 0.0

def format_time_from_minutes(total_minutes):
    """Convert total minutes back to MM:SS format"""
    minutes = int(total_minutes)
    seconds = int((total_minutes - minutes) * 60)
    return f"{minutes:02d}:{seconds:02d}"

def parse_timing_file(file_path):
    """Parse a timing profile file and return a dictionary of component timings"""
    timings = {}
    
    try:
        with open(file_path, 'r') as f:
            for line in f:
                line = line.strip()
                if ' - ' in line:
                    # Split on ' - ' to get time and component
                    parts = line.split(' - ', 1)
                    if len(parts) == 2:
                        time_str = parts[0].strip()
                        component = parts[1].strip()
                        timings[component] = time_str
    except Exception as e:
        print(f"Error reading {file_path}: {e}")
    
    return timings

def get_filename_for_header(file_path):
    """Convert filename to header format (capitalize and format)"""
    # Get base filename without extension
    base_name = Path(file_path).stem
    
    # Remove '_time_profile' suffix if present
    if base_name.endswith('_time_profile'):
        base_name = base_name[:-13]
    
    # Replace underscores and hyphens with spaces, then title case
    formatted_name = base_name.replace('_', ' ').replace('-', ' ')
    formatted_name = ' '.join(word.capitalize() for word in formatted_name.split())
    
    return f"{formatted_name} Timing Summary"

def main():
    if len(sys.argv) != 2:
        print("Usage: python3 generate_timing_comparison.py <directory_path>")
        sys.exit(1)
    
    directory_path = sys.argv[1]
    
    if not os.path.isdir(directory_path):
        print(f"Error: Directory '{directory_path}' not found")
        sys.exit(1)
    
    # Find all .txt files in the directory
    txt_files = []
    for file in os.listdir(directory_path):
        if file.endswith('.txt') and 'time_profile' in file:
            txt_files.append(os.path.join(directory_path, file))
    
    if not txt_files:
        print("No timing profile .txt files found in the directory")
        sys.exit(1)
    
    # Sort files for consistent ordering
    txt_files.sort()
    
    # Parse all files and collect data
    all_timings = {}
    file_headers = []
    all_components = set()
    
    for file_path in txt_files:
        print(f"Processing: {file_path}")
        timings = parse_timing_file(file_path)
        header = get_filename_for_header(file_path)
        
        all_timings[header] = timings
        file_headers.append(header)
        all_components.update(timings.keys())
    
    # Define the order of components (based on your example)
    component_order = [
        'Bitbake Build',
        'FXOS, Common, Platform Build',
        'Java Code Generation',
        'FXMGR SAM Build',
        'MIB Generation',
        'Final Image Signing',
        'Total Build Time'
    ]
    
    # Add any additional components found in files that aren't in the predefined order
    for component in all_components:
        if component not in component_order:
            component_order.append(component)
    
    # Generate CSV
    output_file = os.path.join(directory_path, 'make_timing_comparison.csv')
    
    with open(output_file, 'w', newline='') as csvfile:
        writer = csv.writer(csvfile)
        
        # Write header row
        header_row = ['Build Component'] + file_headers
        writer.writerow(header_row)
        
        # Write data rows
        for component in component_order:
            if component in all_components:
                row = [component]
                for header in file_headers:
                    timing = all_timings[header].get(component, '00:00')
                    row.append(timing)
                writer.writerow(row)
    
    print(f"\nCSV file generated: {output_file}")
    print(f"Processed {len(txt_files)} files")
    print(f"Components found: {len(all_components)}")

if __name__ == "__main__":
    main()
