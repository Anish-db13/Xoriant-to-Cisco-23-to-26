#------------------------------------------------------------------
# Copyright (c) 2026 by Cisco Systems, Inc.
# All rights reserved.
#------------------------------------------------------------------

"""Macro to generate config_setting_group rules for all platforms."""

load("@bazel_skylib//lib:selects.bzl", "selects")

# Maps platform name → CPU constraint name prefix.
# This must stay in sync with fp_rules/cpu_constraints.bzl and fp_rules/platforms.bzl.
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

# CPU build-type suffix → group name infix mapping.
_BT_TO_GROUP = {
    "dbg": "debug",
    "release": "release",
    "dev": "debug-dev",
}

_BUILD_TYPES = ["dbg", "release", "dev"]

def declare_config_groups():
    """Generates per-platform and per-platform-per-build-type config_setting_group rules.

    For each platform this creates:
      - {plat}_group            — matches any build type for that platform
      - {plat}_debug_group      — matches only the dbg build type
      - {plat}_release_group    — matches only the release build type
      - {plat}_debug-dev_group  — matches only the dev build type
    """

    # Per-platform groups (match any build type)
    for plat, cpu in _PLATFORM_CPUS.items():
        selects.config_setting_group(
            name = plat + "_group",
            match_any = ["@fxos//cpu:" + cpu + "_" + bt for bt in _BUILD_TYPES],
        )

    # Per-platform per-build-type groups
    for plat, cpu in _PLATFORM_CPUS.items():
        for bt in _BUILD_TYPES:
            selects.config_setting_group(
                name = plat + "_" + _BT_TO_GROUP[bt] + "_group",
                match_any = ["@fxos//cpu:" + cpu + "_" + bt],
            )
