#------------------------------------------------------------------
# Copyright (c) 2025-2026 by Cisco Systems, Inc.
# All rights reserved.
#------------------------------------------------------------------

# Load necessary configurations and tools
load("@fxos//toolchain:fxos_config.bzl", "cc_fxos_config")
load("@fxos//toolchain:host_config.bzl", "cc_host_config")
load("@fxos//toolchain:relocatable.bzl", "cc_relocatable_config")

# Define compatible compilers and host compilers
compatible_compilers = {
    "C": "@fxos//compiler:c",
}

host_compilers = {
    "HOST_C": "@fxos//host:host_c",
    "HOST_CPP": "@fxos//host:host_cpp",
}

# Define target platforms and build types
platforms = {
    "tpk": ["@fxos//cpu:tpk_x86_64"],
    "wa": ["@fxos//cpu:wa_x86_64"],
    "wm": ["@fxos//cpu:wm_x86_64"],
    "wpk": ["@fxos//cpu:wpk_x86_64"],
    "ssp": ["@fxos//cpu:ssp_x86_64"],
    "smp": ["@fxos//cpu:smp_x86_64"],
    "arm": ["@fxos//cpu:arm_aarch64"],
    "arm_virtual": ["@fxos//cpu:arm_virtual_aarch64"],
    "arsenal": ["@fxos//cpu:arsenal_aarch64"],
    "nineelms": ["@fxos//cpu:nineelms_aarch64"],
}

build_types = [
    "dbg",
    "release",
    "dev",
]

# Define the fxos_toolchain function
def fxos_toolchain(name, target_compatible_with = []):
    for platform, target_platforms in platforms.items():
        for build_type_suffix in build_types:
            # Configure the cc_fxos_config
            cc_fxos_config(
                name = "config_{}_{}_{}".format(platform, build_type_suffix, name),
                platform_name = "config_{}_{}_{}".format(platform, build_type_suffix, name),
            )

            # Define the native cc_toolchain
            native.cc_toolchain(
                name = "cc_toolchain_{}_{}_{}".format(platform, build_type_suffix, name),
                toolchain_config = ":config_{}_{}_{}".format(platform, build_type_suffix, name),
                toolchain_identifier = "fxos_{}_{}_{}".format(platform, build_type_suffix, name),
                all_files = ":empty",
                compiler_files = ":empty",
                dwp_files = ":empty",
                linker_files = ":empty",
                objcopy_files = ":empty",
                strip_files = ":empty",
                supports_param_files = 0,
            )

            # Extend the target_compatible_with list
            target_compatible_with.extend([target_platforms[0] + "_" + build_type_suffix])

            # Define the toolchain
            native.toolchain(
                name = "{}_{}_{}".format(platform, build_type_suffix, name),
                target_compatible_with = target_compatible_with,
                toolchain = ":cc_toolchain_{}_{}_{}".format(platform, build_type_suffix, name),
                toolchain_type = "@rules_cc//cc:toolchain_type",
            )

            # Remove the last platform and build type from target_compatible_with
            target_compatible_with = target_compatible_with[:-1]

# Define the host_toolchain function
def host_toolchain(name, target_compatible_with = []):
    cc_host_config(
        name = "config_{}".format(name),
        compiler_name = "config_{}".format(name),
    )

    native.cc_toolchain(
        name = "cc_toolchain_{}".format(name),
        toolchain_config = ":config_{}".format(name),
        toolchain_identifier = "fxos_{}".format(name),
        all_files = ":empty",
        compiler_files = ":empty",
        dwp_files = ":empty",
        linker_files = ":empty",
        objcopy_files = ":empty",
        strip_files = ":empty",
        supports_param_files = 0,
    )

    native.toolchain(
        name = "{}".format(name),
        target_compatible_with = target_compatible_with,
        toolchain = ":cc_toolchain_{}".format(name),
        toolchain_type = "@rules_cc//cc:toolchain_type",
    )

# Define the relocatable_toolchain function
def relocatable_toolchain():
    native.toolchain_type(
        name = "relocatable_toolchain_type",
        visibility = ["//visibility:public"],
    )

    for name, compiler in compatible_compilers.items():
        target_compatible_with = [
            compiler,
        ]

        for platform, target_platforms in platforms.items():
            for build_type_suffix in build_types:
                cc_relocatable_config(
                    name = "relocatable_config_{}_{}_{}".format(platform, build_type_suffix, name),
                    platform_name = "config_{}_{}_{}".format(platform, build_type_suffix, name),
                )

                # target_compatible_with.extend(target_platforms)
                target_compatible_with.extend([target_platforms[0] + "_" + build_type_suffix])

                native.toolchain(
                    name = "relocatable_{}_{}_{}".format(platform, build_type_suffix, name),
                    target_compatible_with = target_compatible_with,
                    toolchain = ":relocatable_config_{}_{}_{}".format(platform, build_type_suffix, name),
                    toolchain_type = ":relocatable_toolchain_type",
                )

                # Remove the last platform from target_compatible_with
                target_compatible_with = target_compatible_with[:-1]
