#------------------------------------------------------------------
# Copyright (c) 2025-2026 by Cisco Systems, Inc.
# All rights reserved.
#------------------------------------------------------------------

load("//:fp_rules/compile.bzl", "CxxInfo")

HDRS_ALLOW_FILES = [".h", ".map", ".inc", ".c", ".cc", ".cpp", ".hpp", ".ipp", ".json", "aaah", "aaac", ".sm"]
SRCS_ALLOW_FILES = [".cpp", ".c", ".h", ".a", ".cc", ".so", ".hpp"]

common_attrs = {
    "srcs": attr.label_list(
        allow_files = SRCS_ALLOW_FILES,
        doc = "Source files to compile for this binary",
    ),
    "hdrs": attr.label_list(
        allow_files = HDRS_ALLOW_FILES,
        doc = "Header files to be used in this binary",
    ),
    "deps": attr.label_list(
        providers = [CxxInfo],
    ),
    "copts": attr.string_list(
        doc = "Compiler options for this binary",
    ),
    "linkopts": attr.string_list(
        doc = "Linker options for this binary",
    ),
    "zero_opt_srcs": attr.string_list(
        doc = "List of files for which -O0 option is required",
    ),
    "linkshared": attr.bool(
        default = False,
        doc = "Whether to link as a shared library (.so file)",
    ),
    "sys_lib": attr.label_list(
        doc = "Linkopts to be picked from sysroot path",
    ),
    "module_lib": attr.label_list(
        doc = "Linkopts which are from module",
    ),
    "trans_deps": attr.label_list(
        doc = "Files from this list will be used in linkopts as part of rpath",
    ),
    "ext_deps": attr.label_list(
        doc = "Foreign rule dependencies",
    ),
    "UseHostCppCompiler": attr.bool(
        doc = "Set this attribute to true if a module need to use host g++ complier",
    ),
    "UseHostGccCompiler": attr.bool(
        doc = "Set this attribute to true if a module need to use host gcc complier",
    ),
    "UseCppCompiler": attr.bool(
        doc = "Set this attribute to true if a module need to use auto g++ compiler",
    ),
    "use_gcc_linker": attr.bool(
        default = False,
        doc = "Set linker to gcc (for .so file)",
    ),
    "alwayslink": attr.bool(
        doc = "Set this attribute to make a library to fully link to a binary",
    ),
    "version_script": attr.label(
        doc = "Add --versions-script linker switch that points to the specified file",
        allow_single_file = True,
    ),
    "_sysroot_headers": attr.label(
        doc = "Target that contains the built linux /usr/include",
        default = "//linux:linux_headers",
    ),
    "_sysroot_libs": attr.label(
        doc = "Target that contains the built linux /usr/lib64",
        default = "//linux:linux_libs",
    ),
}
