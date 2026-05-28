#------------------------------------------------------------------
# Copyright (c) 2025-2026 by Cisco Systems, Inc.
# All rights reserved.
#------------------------------------------------------------------

load("@bazel_tools//tools/build_defs/cc:action_names.bzl", "ACTION_NAMES")
load(
    "@bazel_tools//tools/cpp:cc_toolchain_config_lib.bzl",
    "feature",
    "flag_group",
    "flag_set",
    "tool_path",
)
load("//:config.bzl", "ARM_AUTO_AR", "ARM_AUTO_CPP", "ARM_AUTO_GCC", "ARM_AUTO_LD", "ARM_AUTO_NM", "ARM_AUTO_OBJCOPY", "ARM_AUTO_STRIP", "AUTO_AR", "AUTO_CPP", "AUTO_GCC", "AUTO_LD", "AUTO_NM", "AUTO_OBJCOPY", "AUTO_STRIP", "HOST_AR", "HOST_CPP", "HOST_GCC", "HOST_LD")
load("@platform_env//:env.bzl", "BUILD_ARM_VIRTUAL", "SWTARGET", "WORKSPACE")

# Define a list of link actions
all_link_actions = [
    ACTION_NAMES.cpp_link_executable,
    ACTION_NAMES.cpp_link_dynamic_library,
    ACTION_NAMES.cpp_link_nodeps_dynamic_library,
]
all_compile_actions = [
    ACTION_NAMES.c_compile,
    ACTION_NAMES.cpp_compile,
    ACTION_NAMES.linkstamp_compile,
    ACTION_NAMES.assemble,
    ACTION_NAMES.preprocess_assemble,
    ACTION_NAMES.cpp_header_parsing,
    ACTION_NAMES.cpp_module_compile,
    ACTION_NAMES.cpp_module_codegen,
    ACTION_NAMES.clif_match,
    ACTION_NAMES.lto_backend,
]

def _impl(ctx):
    # Use the host GCC compiler
    WORKSPACE_ROOT = WORKSPACE
    name = ctx.attr.platform_name

    platform = name.split("_")[1]
    build_type = name.split("_")[2]

    Arm_Platforms = ["arm", "arm_virtual", "arsenal", "nineelms"]

    if build_type == "dev":
        build_type_suffix = "-dev"
    else:
        build_type_suffix = ""  # debug Release

    if platform == "ssp" or platform == "smp":
        WS_SYSROOT = "linux/{}{}/root".format(platform, build_type_suffix)
    elif platform in Arm_Platforms:
        WS_SYSROOT = "linux/arm{}/root".format(build_type_suffix)
    else:
        WS_SYSROOT = "linux/fxos{}/root".format(build_type_suffix)

    WS_SYSROOT_LIB64 = WS_SYSROOT + "/usr/lib64"

    language = name.split("_")[3]

    if platform in Arm_Platforms:
        ARCHIVER = ARM_AUTO_AR
        LD = ARM_AUTO_LD
        COMPILER = ARM_AUTO_GCC
        COMPILER_CPP = ARM_AUTO_CPP
        OBJCOPY = ARM_AUTO_OBJCOPY
        STRIP = ARM_AUTO_STRIP
        NM = ARM_AUTO_NM
    else:
        ARCHIVER = AUTO_AR
        LD = AUTO_LD
        COMPILER = AUTO_GCC
        COMPILER_CPP = AUTO_CPP
        OBJCOPY = AUTO_OBJCOPY
        STRIP = AUTO_STRIP
        NM = AUTO_NM

    return [
        platform_common.ToolchainInfo(
            ctx = ctx,
            builtin_sysroot = WS_SYSROOT,
            host_compiler = HOST_GCC,
            host_compiler_cpp = HOST_CPP,
            host_linker = HOST_LD,
            host_archiver = HOST_AR,
            compiler = COMPILER,
            archiver = ARCHIVER,
            ld = LD,
            nm = NM,
            objcopy = AUTO_OBJCOPY,
            strip = AUTO_STRIP,
            platform = platform,
            compiler_cpp = COMPILER_CPP,
            ws_sysroot_lib64 = WS_SYSROOT_LIB64,
            workspace = WORKSPACE_ROOT,
        ),
    ]

cc_relocatable_config = rule(
    implementation = _impl,
    attrs = {
        "platform_name": attr.string(default = ""),
    },
)
