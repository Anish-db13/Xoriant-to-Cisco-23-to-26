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
                        
                        # Validate MM:SS format
                        if ':' in time_str and len(time_str.split(':')) == 2:
                            try:
                                minutes, seconds = time_str.split(':')
                                int(minutes)  # Validate it's a number
                                int(seconds)  # Validate it's a number
                                timings[component] = time_str
                            except ValueError:
                                continue  # Skip invalid time formats
    except Exception as e:
        print(f"Error reading {file_path}: {e}")
    
    return timings

def calculate_total_time(timings):
    """Calculate total time from all components"""
    total_minutes = 0
    for time_str in timings.values():
        try:
            minutes, seconds = time_str.split(':')
            total_minutes += int(minutes)
            total_minutes += int(seconds) / 60.0
        except:
            continue
    
    minutes = int(total_minutes)
    seconds = int((total_minutes - minutes) * 60)
    return f"{minutes:02d}:{seconds:02d}"

def map_component_name(component):
    """Map technical component names to user-friendly names"""
    mapping = {
        'Bitbake Build': 'Bitbake Build',
        '//fxos:fxplatform_targets': 'Fxos Common Platform Targets',
        '//fxos:fxplatformScripts': 'Fxos Common Platform Installation',
        '//fxos:linux_rootfs': 'Linux Rootfs',
        'Java NGen Codegen': 'Java NGen Codegen',
        '//fxmgr/sam/src/external/third-party:fxmgr_samSrcExternal_third-party': 'FXMGR External Third-party',
        '//fxmgr/sam/src/external/cmpi:external_cmpi': 'FXMGR External CMPI',
        '//fxmgr:tar_untar_script': 'FXMGR Tar Untar Script',
        '//fxmgr:fxmgr_libs': 'FXMGR Libraries',
        '//fxmgr:fxmgr_bins': 'FXMGR Binaries',
        '//fxmgr/sam/src/sam_package:sam_package_script': 'FXMGR Sam Package Script',
        '//fxmgr:fxmgr_install_sh': 'FXMGR Install Script',
        '//fxmgr/sam/src/build/images-kp:install_kp_script': 'FXMGR Images KP Script',
        '//fxmgr:sam_install_script': 'FXMGR Sam Install Script',
        'FXMGR Signing': 'FXMGR Signing',
        '//fxmgr/sam/src:zip_mibs_script': 'FXMGR Zip MIBs Script',
        '//fxos:install_stardoc': 'FXOS Install Stardoc',
        'Platform Image Signing': 'Platform Image Signing'
    }
    return mapping.get(component, component)

def get_filename_for_header(file_path):
    """Convert filename to header format matching the example exactly"""
    # Get base filename without extension
    base_name = Path(file_path).stem
    
    # Remove '_time_profile' suffix if present
    if base_name.endswith('_time_profile'):
        base_name = base_name[:-13]
    
    # Convert to match the exact format from the example
    # Replace underscores with hyphens, keep original casing for specific patterns
    formatted_name = base_name.replace('_', '-')
    
    # Handle specific patterns to match example exactly
    if formatted_name.startswith('ARM-'):
        formatted_name = 'Arm'
    elif formatted_name.startswith('ARMV-'):
        formatted_name = 'Armv'
    elif formatted_name.startswith('ARSENAL-'):
        formatted_name = 'Arsenal'
    elif formatted_name.startswith('FP1K-'):
        formatted_name = 'Fp1K'
    elif formatted_name.startswith('FP3K-'):
        formatted_name = 'Fp3K'
    elif formatted_name.startswith('FP4K-'):
        formatted_name = 'Fp4K'
    elif formatted_name.startswith('WPK-'):
        formatted_name = 'Wpk'
    elif formatted_name.startswith('SMP-'):
        formatted_name = 'Smp'
    elif formatted_name.startswith('SSP-'):
        formatted_name = 'Ssp'

    # Capitalize 'Outfile' if present
    formatted_name = formatted_name.replace('OutFile', 'Outfile')
    formatted_name = formatted_name.replace('outfile', 'Outfile')
    
    # Add .Txt suffix to match the example format
    return f"{formatted_name}"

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
        
        # Calculate total time for this file
        total_time = calculate_total_time(timings)
        timings['Total Time'] = total_time
        
        all_timings[header] = timings
        file_headers.append(header)
        all_components.update(timings.keys())
    
    # Define the order of components based on user-friendly names
    component_order = [
        'Bitbake Build',
        'Fxos Common Platform Targets',
        'Fxos Common Platform Installation', 
        'Linux Rootfs',
        'Java NGen Codegen',
        'FXMGR External Third-party',
        'FXMGR External CMPI',
        'FXMGR Tar Untar Script',
        'FXMGR Libraries',
        'FXMGR Binaries',
        'FXMGR Sam Package Script',
        'FXMGR Install Script',
        'FXMGR Images KP Script',
        'FXMGR Sam Install Script',
        'FXMGR Signing',
        'FXMGR Zip MIBs Script',
        'FXOS Install Stardoc',
        'Platform Image Signing'
    ]
    
    # Add any additional components found in files that aren't in the predefined order
    for component in all_components:
        mapped_name = map_component_name(component)
        if mapped_name not in component_order and component != 'Total Time':
            component_order.append(mapped_name)
    
    # Add Total Time at the end
    component_order.append('Total Time')
    
    # Generate CSV
    output_file = os.path.join(directory_path, 'bazel_timing_comparison.csv')
    
    with open(output_file, 'w', newline='') as csvfile:
        writer = csv.writer(csvfile)
        
        # Write header row
        header_row = ['Build Component'] + file_headers
        writer.writerow(header_row)
        
        # Write data rows
        for component in component_order:
            row = [component]
            for header in file_headers:
                timing = '00:00'
                file_timings = all_timings[header]
                
                # Try direct lookup first (for components like 'Total Time')
                if component in file_timings:
                    timing = file_timings[component]
                else:
                    # Try reverse mapping for technical component names
                    for tech_name in file_timings.keys():
                        friendly_name = map_component_name(tech_name)
                        if friendly_name == component:
                            timing = file_timings[tech_name]
                            break
                
                row.append(timing)
            writer.writerow(row)
    
    print(f"\nCSV file generated: {output_file}")
    print(f"Processed {len(txt_files)} files")
    print(f"Components found: {len(all_components)}")

if __name__ == "__main__":
    main()
