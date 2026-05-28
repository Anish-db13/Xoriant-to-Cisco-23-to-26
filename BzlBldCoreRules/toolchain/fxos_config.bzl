#------------------------------------------------------------------
# Copyright (c) 2025-2026 by Cisco Systems, Inc.
# All rights reserved.
#------------------------------------------------------------------

load(
    "@bazel_tools//tools/build_defs/cc:action_names.bzl",
    "ACTION_NAMES",
)
load(
    "@platform_env//:env.bzl",
    "BUILD_ARM_VIRTUAL",
    "SWTARGET",
    "TOOLROOT_ARM64",
    "TOOLROOT_x86_64",
    "WORKSPACE",
)
load(
    "@bazel_tools//tools/cpp:cc_toolchain_config_lib.bzl",
    "feature",
    "flag_group",
    "flag_set",
    "tool_path",
)
load(
    "//:config.bzl",
    "ARM64_GCC_INCLUDE",
    "ARM64_GCC_INCLUDE_FIXED",
    "ARM_AUTO_GCC",
    "ARM_C_TOOL_PATH",
    "AUTO_GCC",
    "C_TOOL_PATH",
    "TARGET_GCC_VERSION",
    "X86_64_GCC_INCLUDE",
    "X86_64_GCC_INCLUDE_FIXED",
)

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
        WS_SYSROOT = "{}/linux/".format(WORKSPACE_ROOT) + platform + "{}/root".format(build_type_suffix)
    elif platform in Arm_Platforms:
        WS_SYSROOT = "{}/linux/arm{}/root".format(WORKSPACE_ROOT, build_type_suffix)
    else:
        WS_SYSROOT = "{}/linux/fxos{}/root".format(WORKSPACE_ROOT, build_type_suffix)

    WS_SYSROOT_LIB64 = WS_SYSROOT + "/usr/lib64"

    language = name.split("_")[3]

    if platform in Arm_Platforms:
        TOOL_PATHS = ARM_C_TOOL_PATH
        COMPILER = ARM_AUTO_GCC
    else:
        TOOL_PATHS = C_TOOL_PATH
        COMPILER = AUTO_GCC

    # Define features
    features = [
        feature(
            name = "default_linker_flags",
            enabled = True,
            flag_sets = [
                flag_set(
                    actions = all_link_actions,
                    flag_groups = [
                        flag_group(
                            flags = [
                                "-L" + WS_SYSROOT_LIB64,
                                "-lstdc++",
                            ],
                        ),
                    ],
                ),
            ],
        ),
    ]

    features = [
        feature(
            name = "default_compiler_flags",
            enabled = True,
            flag_sets = [
                flag_set(
                    actions = all_compile_actions,
                    flag_groups = ([
                        flag_group(
                            flags = [
                                WS_SYSROOT + "/usr/include",
                                "-lopenosc",
                                "-isystem",
                                "-I" + X86_64_GCC_INCLUDE,
                                "-I" + ARM64_GCC_INCLUDE,
                            ],
                        ),
                    ]),
                ),
            ],
        ),
    ]
    return cc_common.create_cc_toolchain_config_info(
        ctx = ctx,
        features = features,
        builtin_sysroot = WS_SYSROOT,
        cxx_builtin_include_directories = [
            WS_SYSROOT + "/usr/include",
            WS_SYSROOT + "/usr/include/c++/" + TARGET_GCC_VERSION,
            WS_SYSROOT_LIB64 + "/x86_64-wrs-linux/" + TARGET_GCC_VERSION + "/include",
            WS_SYSROOT_LIB64 + "/aarch64-wrs-linux/" + TARGET_GCC_VERSION + "/include",
            X86_64_GCC_INCLUDE,
            X86_64_GCC_INCLUDE_FIXED,
            ARM64_GCC_INCLUDE,
            ARM64_GCC_INCLUDE_FIXED,
        ],
        toolchain_identifier = "local",
        host_system_name = "local",
        target_system_name = "local",
        target_cpu = "x86_64",
        target_libc = "unknown",
        compiler = COMPILER,
        abi_version = "unknown",
        abi_libc_version = "unknown",
        tool_paths = TOOL_PATHS,
    )

cc_fxos_config = rule(
    implementation = _impl,
    attrs = {
        "platform_name": attr.string(default = ""),
    },
    provides = [CcToolchainConfigInfo],
)
