#------------------------------------------------------------------
# Copyright (c) 2026 by Cisco Systems, Inc.
# All rights reserved.
#------------------------------------------------------------------

"""Macro to generate platform definitions for all platforms and build types."""

# Maps platform name → CPU constraint name prefix.
_PLATFORM_CPUS = {
    "tpk": "tpk_x86_64",
    "wa": "wa_x86_64",
    "wm": "wm_x86_64",
    "wpk": "wpk_x86_64",
    "ssp": "ssp_x86_64",
    "smp": "smp_x86_64",
    "arm": "arm_aarch64",
    "arm_virtual": "arm_virtual_aarch64",
    "arsenal": "arsenal_aarch64",
    "nineelms": "nineelms_aarch64",
}

_BUILD_TYPES = ["dbg", "release", "dev"]

def declare_platforms():
    """Generates platform rules for all platform/build-type combinations plus host platforms."""
    for plat, cpu in _PLATFORM_CPUS.items():
        for bt in _BUILD_TYPES:
            native.platform(
                name = plat + "_" + bt,
                constraint_values = [
                    "@platforms//os:linux",
                    "@fxos//compiler:c",
                    "@fxos//cpu:" + cpu + "_" + bt,
                ],
            )

    native.platform(
        name = "host_x86_64",
        constraint_values = [
            "@fxos//host:host_c",
        ],
    )

    native.platform(
        name = "host_cpp_x86_64",
        constraint_values = [
            "@fxos//host:host_cpp",
        ],
    )
