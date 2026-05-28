#!/usr/bin/env python3
"""
Script to extract Unit Test targets from build/test logs.
Parses log files to identify test modules and their associated test targets.

Usage: python3 extract_ut_targets.py <log_file_path>
"""

import sys
import re
from collections import defaultdict


def parse_log_file(log_file_path):
    """
    Parse the log file to extract test modules and their targets.
    
    Returns:
        dict: Dictionary mapping module info to list of test targets
    """
    modules_tests = defaultdict(lambda: {'module_path': '', 'maven_coords': '', 'targets': []})
    
    try:
        with open(log_file_path, 'r', encoding='utf-8', errors='ignore') as f:
            lines = f.readlines()
    except FileNotFoundError:
        print(f"Error: File '{log_file_path}' not found.")
        sys.exit(1)
    except Exception as e:
        print(f"Error reading file: {e}")
        sys.exit(1)
    
    current_module = None
    current_module_path = None
    current_maven_coords = None
    in_tests_section = False
    
    for i, line in enumerate(lines):
        # Look for module declaration pattern: --------< com.cisco.nm.vms.xxx >---------
        module_match = re.search(r'--------<\s*(com\.cisco\.nm\.vms\.[\w.]+:[\w-]+)\s*>---------', line)
        if module_match:
            maven_coords = module_match.group(1)
            # Extract module path from maven coordinates
            # Format: com.cisco.nm.vms.athena.buildingblock:buildingblock
            # We want: athena/buildingblock
            parts = maven_coords.replace('com.cisco.nm.vms.', '').split(':')
            if len(parts) == 2:
                module_prefix = parts[0]  # e.g., athena.buildingblock
                artifact = parts[1]       # e.g., buildingblock
                module_path = module_prefix.replace('.', '/')
                
                current_module = maven_coords
                current_module_path = module_path
                current_maven_coords = maven_coords
                in_tests_section = False
                continue
        
        # Look for "T E S T S" section
        if re.search(r'\s+T\s+E\s+S\s+T\s+S\s*$', line):
            in_tests_section = True
            continue
        
        # If we're in a tests section and have a current module, look for test targets
        if in_tests_section and current_module:
            # Pattern: Running com.cisco.nm.vms.xxx.TestClassName
            test_match = re.search(r'Running\s+com\.cisco\.nm\.vms\.([\w.]+\.(\w+Test\w*))', line)
            if test_match:
                test_class_name = test_match.group(2)  # Just the test class name
                
                # Store the test target
                if current_module not in modules_tests:
                    modules_tests[current_module] = {
                        'module_path': current_module_path,
                        'maven_coords': current_maven_coords,
                        'targets': []
                    }
                
                if test_class_name not in modules_tests[current_module]['targets']:
                    modules_tests[current_module]['targets'].append(test_class_name)
    
    return modules_tests


def print_results(modules_tests):
    """
    Print the extracted test targets in a formatted manner.
    """
    if not modules_tests:
        print("No test targets found in the log file.")
        return
    
    print("=" * 80)
    print("UNIT TEST TARGETS SUMMARY")
    print("=" * 80)
    print()
    
    # Sort modules by path for consistent output
    sorted_modules = sorted(modules_tests.items(), 
                          key=lambda x: x[1]['module_path'])
    
    total_targets = 0
    
    for module, info in sorted_modules:
        module_path = info['module_path']
        maven_coords = info['maven_coords']
        targets = info['targets']
        target_count = len(targets)
        total_targets += target_count
        
        print(f"Module - {module_path} - {maven_coords} - <Target Count: {target_count}>")
        print("-" * 80)
        
        if targets:
            for idx, target in enumerate(sorted(targets), 1):
                print(f"  {idx}. {target}")
        else:
            print("  (No test targets found)")
        
        print()
    
    print("=" * 80)
    print(f"TOTAL MODULES: {len(modules_tests)}")
    print(f"TOTAL TEST TARGETS: {total_targets}")
    print("=" * 80)


def save_results_to_file(modules_tests, output_file):
    """
    Save the extracted test targets to a file.
    """
    try:
        with open(output_file, 'w') as f:
            f.write("=" * 80 + "\n")
            f.write("UNIT TEST TARGETS SUMMARY\n")
            f.write("=" * 80 + "\n\n")
            
            sorted_modules = sorted(modules_tests.items(), 
                                  key=lambda x: x[1]['module_path'])
            
            total_targets = 0
            
            for module, info in sorted_modules:
                module_path = info['module_path']
                maven_coords = info['maven_coords']
                targets = info['targets']
                target_count = len(targets)
                total_targets += target_count
                
                f.write(f"Module - {module_path} - {maven_coords} - <Target Count: {target_count}>\n")
                f.write("-" * 80 + "\n")
                
                if targets:
                    for idx, target in enumerate(sorted(targets), 1):
                        f.write(f"  {idx}. {target}\n")
                else:
                    f.write("  (No test targets found)\n")
                
                f.write("\n")
            
            f.write("=" * 80 + "\n")
            f.write(f"TOTAL MODULES: {len(modules_tests)}\n")
            f.write(f"TOTAL TEST TARGETS: {total_targets}\n")
            f.write("=" * 80 + "\n")
        
        print(f"\nResults saved to: {output_file}")
    except Exception as e:
        print(f"Error saving results to file: {e}")


def main():
    """
    Main function to parse arguments and execute the script.
    """
    if len(sys.argv) < 2:
        print("Usage: python3 extract_ut_targets.py <log_file_path> [output_file]")
        print("\nExample:")
        print("  python3 extract_ut_targets.py build.log")
        print("  python3 extract_ut_targets.py build.log ut_targets_summary.txt")
        sys.exit(1)
    
    log_file_path = sys.argv[1]
    output_file = sys.argv[2] if len(sys.argv) > 2 else None
    
    print(f"Parsing log file: {log_file_path}")
    print()
    
    modules_tests = parse_log_file(log_file_path)
    
    # Print results to console
    print_results(modules_tests)
    
    # Save to file if output file is specified
    if output_file:
        save_results_to_file(modules_tests, output_file)


if __name__ == "__main__":
    main()
