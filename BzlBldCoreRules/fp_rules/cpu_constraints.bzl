#------------------------------------------------------------------
# Copyright (c) 2026 by Cisco Systems, Inc.
# All rights reserved.
#------------------------------------------------------------------

"""Macro to generate CPU constraint values for all platforms and build types."""

# All CPU constraint name prefixes, in canonical order.
_CPUS = [
    "tpk_x86_64",
    "wa_x86_64",
    "wm_x86_64",
    "wpk_x86_64",
    "ssp_x86_64",
    "smp_x86_64",
    "arm_aarch64",
    "arm_virtual_aarch64",
    "arsenal_aarch64",
    "nineelms_aarch64",
]

_BUILD_TYPES = ["dbg", "release", "dev"]

def declare_cpu_constraints():
    """Generates constraint_value rules for every CPU × build-type combination."""
    for cpu in _CPUS:
        for bt in _BUILD_TYPES:
            native.constraint_value(
                name = cpu + "_" + bt,
                constraint_setting = ":fxos_cpu",
                visibility = ["//visibility:public"],
            )
