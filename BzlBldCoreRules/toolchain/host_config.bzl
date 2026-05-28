#------------------------------------------------------------------
# Copyright (c) 2025 by Cisco Systems, Inc.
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
load("//:config.bzl", "HOST_CPP_TOOL_PATH", "HOST_C_TOOL_PATH")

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
    COMPILER = ctx.attr.compiler_name.split("_")[-1]

    if COMPILER == "C":
        TOOL_PATHS = HOST_C_TOOL_PATH
    else:
        TOOL_PATHS = HOST_CPP_TOOL_PATH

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
                                "-lopenosc",
                                "-isystem",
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
        cxx_builtin_include_directories = [
            "/usr/include/",
            "/usr/lib/gcc/x86_64-redhat-linux/8/include",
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

cc_host_config = rule(
    implementation = _impl,
    attrs = {
        "compiler_name": attr.string(default = ""),
    },
    provides = [CcToolchainConfigInfo],
)
