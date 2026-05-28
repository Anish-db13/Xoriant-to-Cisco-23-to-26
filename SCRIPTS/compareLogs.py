import os
import re
import argparse
from collections import defaultdict
from datetime import datetime

# List of compiler options to ignore
ignored_flags = [item.lower().strip() for item in ["-MT", "-M", "-S","-a","-f", "-i", "rm -f","-MD", "-MF", "-MP", "make -c", "-source", "-target", "-isystem", "-cp", "-iquote"]]
ignore_startswith = ["-L", "-W", "--"]

# function to extract all the lines in the log file
def extract_lines_from_file(file_path):
    try:
        with open(file_path, "r", encoding="utf-8") as file:
            return [line.strip() for line in file if line.strip()]
    except Exception as e:
        print(f"An error occurred: {e}")
        return []
    
# function to extract compiler options from make log
def extract_make_options(lines, bazel_response, compiler):
    result = defaultdict(lambda: defaultdict(set))
    current_directory = None
    capture_data = False

    # Extract directories from the Bazel response
    bazel_directories = set(bazel_response.keys())
    found_match = False

    for line in lines:
        enter_match = re.search(r"Entering directory ['`](.+?)['`]", line)
        if enter_match:
            potential_directory = enter_match.group(1)

            for each_bazel_directories in bazel_directories:
                if each_bazel_directories+"'" in potential_directory+"'":
                    found_match = True
                    current_directory = each_bazel_directories.strip('/')
                    capture_data = True
            if not found_match:
                capture_data = False

        leave_match = re.search(r"Leaving directory", line)
        if leave_match:
            capture_data = False

        if capture_data and ( compiler in line ) and re.search(r"\.c(pp)?", line) and " -c " in line:
            source_match = re.search(r'([^/\s]+\.(c|cpp|cc))\b', line)
            if source_match:
                source_file = source_match.group(1)
                source_file = source_file.strip("'")
                # Process flags
                flags = set()
                for flag in line.split():
                    flag = flag.strip("'")  # Remove surrounding single quotes
                    flag = flag.replace("'","").replace('"','')

                    if any(flag.startswith(start) for start in ignore_startswith):
                        continue

                    if flag.lower().strip() in ignored_flags:
                        continue
                    
                    # Ignore paths (-I <path>, --sysroot=<path>)
                    if re.match(r"(-I\s*|--sysroot=).*", flag):
                        continue

                    # Ignore -Wp,-MD,<filename> patterns
                    if re.match(r"-Wp,-MD,.*\.d", flag):
                        continue

                    # Keep only valid compiler options
                    if flag.startswith('-'):
                        flags.add(flag.strip(")").strip("'"))

                result[current_directory][source_file].update(flags)
    
    return {k: dict(v) for k, v in result.items()}

# function to extract compiler options from bazel log
def extract_bazel_options(lines, compiler):
    bazel_result = {}
    directory = None
    source = None
    
    for i, line in enumerate(lines):
        match = re.search(r'SUBCOMMAND: # /([^:]+):', line)
        if match:
            directory = match.group(1).strip('/')
            if directory not in bazel_result:
                bazel_result[directory] = {}
                
        elif directory and (compiler in line ) and directory in line and re.search(r"\.c(pp)?", line):
            
            source_match = re.search(r'([^/\s]+\.(c|cpp|cc))\b', line)
            if source_match:
                source = source_match.group(1)
                source = source.strip("'")
                if directory not in bazel_result:
                    bazel_result[directory] = {}
                if source not in bazel_result[directory]:
                    bazel_result[directory][source] = []
                    
                
            # Process flags
            flags = set()
            for flag in line.split():
                flag = flag.strip("'")  # Remove surrounding single quotes
                flag = flag.replace("'","").replace('"','')
                if any(flag.startswith(start) for start in ignore_startswith):
                    continue

                if flag.lower().strip() in ignored_flags:
                    continue
                
                # Ignore paths (-I <path>, --sysroot=<path>)
                if re.match(r'(-I\s*|--sysroot=).*', flag):
                    continue
                
                # Ignore -Wp,-MD,<filename> patterns
                if re.match(r'-Wp,-MD,.*\.d', flag):
                    continue
                
                # Filter out paths, keeping only compiler options
                if flag.startswith('-') and not re.match(r'(-I\s*|--sysroot=).*', flag):
                    flags.add(flag.strip(")").strip("'"))
            
            if directory and source:
                if directory not in bazel_result:
                    bazel_result[directory] = {}
                if source not in bazel_result[directory]:
                    bazel_result[directory][source] = []
                bazel_result[directory][source].extend(sorted(flags))
    
    return bazel_result


# function to compare both make and bazel logs and extract missing_options, extra_options, missing_sources
def compare_options(make_result, bazel_result):
    missing_options = {}
    extra_options = {}
    missing_sources = {}

    for directory in sorted(make_result):
        for source in make_result[directory]:
            make_flags = make_result[directory][source]
            bazel_flags = set(bazel_result.get(directory, {}).get(source, []))  # Convert to set

            if not bazel_flags:
                missing_sources.setdefault(directory, {})[source] = sorted(make_flags)
            else:
                missing = make_flags - bazel_flags
                extra = bazel_flags - make_flags
                if missing:
                    missing_options.setdefault(directory, {})[source] = sorted(missing)
                if extra:
                    extra_options.setdefault(directory, {})[source] = sorted(extra)

    return missing_options, extra_options, missing_sources

# funtion to format the extracted result
def format_results(missing_options, extra_options, missing_sources, compiler):
    html = [f"""
    <html>
    <head>
        <style>
            body {{
                font-family: Arial, sans-serif;
                background-color: #f8f9fa;
                color: #333;
                margin: 20px;
                padding: 20px;
            }}
            h2 {{
                background-color: #007bff;
                color: white;
                padding: 10px;
                text-align: center;
                border-radius: 5px;
            }}
            h3 {{
                color: #d9534f;
                margin-top: 20px;
                border-bottom: 2px solid #d9534f;
                padding-bottom: 5px;
            }}

            h4 {{
                color: #5a5a5a;
                margin-top: 15px;
                font-weight: bold;
                background-color: #e9ecef;
                padding: 10px;
                border-radius: 5px;
            }}
            table {{
                width: 100%;
                border-collapse: collapse;
                margin-top: 10px;
                background-color: white;
                border-radius: 5px;
                overflow: hidden;
                box-shadow: 0px 4px 8px rgba(0, 0, 0, 0.1);
                table-layout: fixed;  
            }}
            th, td {{
                padding: 10px;
                text-align: left;
                border: 1px solid #ddd;
                white-space: normal;
                overflow-wrap: break-word;
                overflow: hidden;
            }}
            th {{
                background-color: #343a40;
                color: white;
            }}
            tr:nth-child(even) {{
                background-color: #f2f2f2;
            }}
            tr:hover {{
                background-color: #e9ecef;
            }}
            th:nth-child(1), td:nth-child(1) {{
                width: 30%;
                max-width: 30%;
            }}
            th:nth-child(2), td:nth-child(2) {{
                width: 35%;
                max-width: 35%;
            }}
            th:nth-child(3), td:nth-child(3) {{
                width: 35%;
                max-width: 35%;
            }}
        </style>
    </head>
    <body>
        <h2>{compiler.upper()} Compiler Options Comparison</h2>
    """]

    all_directories = sorted(set(missing_options.keys()) | set(extra_options.keys()))

    for directory in all_directories:
        html.append(f"<h4>Directory: {directory}</h4>")
        html.append("""
        <table>
            <tr>
                <th>Source File</th>
                <th>Missing Compiler Options</th>
                <th>Extra Compiler Options</th>
            </tr>
        """)

        all_sources = sorted(set(missing_options.get(directory, {}).keys()) | set(extra_options.get(directory, {}).keys()))

        for source in all_sources:
            missing_flags = " ".join(missing_options.get(directory, {}).get(source, [])) or "None"
            extra_flags = " ".join(extra_options.get(directory, {}).get(source, [])) or "None"

            html.append(f"""
                <tr>
                    <td>{source}</td>
                    <td>{missing_flags}</td>
                    <td>{extra_flags}</td>
                </tr>
            """)

        html.append("</table>")

    # Table for missing source files
    if missing_sources:
        for  directory in missing_sources:
            if directory:
            
                html.append(f"<h3>Missing Source Files</h3>")
                html.append(f"<h4>Directory: {directory}</h4>")
                html.append("""
                <table>
                    <tr>
                        <th>Source File</th>
                        <th>Expected Compiler Options</th>
                    </tr>
                """)

                for source, expected_flags in sorted(missing_sources[directory].items()):
                    expected_flags_str = " ".join(expected_flags) if expected_flags else "None"
                    
                    html.append(f"""
                        <tr>
                            <td>{source}</td>
                            <td>{expected_flags_str}</td>
                        </tr>
                    """)

                html.append("</table>")

    html.append("</body></html>")
    return "\n".join(html)


#function to remove empty dictionaries from extracted data
def remove_empty_top_level(d):
    return {k: v for k, v in d.items() if v}



parser = argparse.ArgumentParser(description="Compare compiler options between Make and Bazel.")
parser.add_argument("make_file", help="Path to Make output file")
parser.add_argument("bazel_file", help="Path to Bazel output file")

args = parser.parse_args()

make_file_path = args.make_file
bazel_file_path = args.bazel_file

print(f"Make Output File: {make_file_path}")
print(f"Bazel Output File: {bazel_file_path}")

make_lines = extract_lines_from_file(make_file_path)
bazel_lines = extract_lines_from_file(bazel_file_path)

bazel_gpp = remove_empty_top_level(extract_bazel_options(bazel_lines, "g++"))
bazel_gcc = remove_empty_top_level(extract_bazel_options(bazel_lines, "gcc"))

make_gpp = remove_empty_top_level(extract_make_options(make_lines, bazel_gpp, "g++"))
make_gcc = remove_empty_top_level(extract_make_options(make_lines, bazel_gcc, "gcc"))


missing_gpp, extra_gpp, missing_sources_gpp = compare_options(make_gpp, bazel_gpp)
missing_gcc, extra_gcc, missing_sources_gcc = compare_options(make_gcc, bazel_gcc)

report = "\n".join([
    format_results(missing_gpp, extra_gpp, missing_sources_gpp, "g++"),
    format_results(missing_gcc, extra_gcc, missing_sources_gcc, "gcc"),
])


folder_name = "compiler_options_diff_Folder/LOGS_10_03/"
os.makedirs(folder_name, exist_ok=True)

# Generate unique file path with date and time
filename = f"{make_file_path.split('/')[-1].split('.')[0]}_{bazel_file_path.split('/')[-1].split('.')[0]}_CO_diff_{datetime.now().strftime('%Y-%m-%d_%H-%M-%S')}.html"
filepath = os.path.join(folder_name, filename)

# Prepare the new entry with timestamp
timestamp = datetime.now().strftime('%Y-%m-%d %H:%M:%S')
entry = f"[{timestamp}]\n{report}\n"

# Write the data to a new file (not append)
with open(filepath, "w", encoding="utf-8") as f:  # "w" for write mode (creates a new file)
    f.write(entry)

print(f"Results saved to {filepath}")





































