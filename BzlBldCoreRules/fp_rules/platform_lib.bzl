#------------------------------------------------------------------
# Copyright (c) 2026 by Cisco Systems, Inc.
# All rights reserved.
#------------------------------------------------------------------

"""Helper macro for platform-aware library filegroups."""

def platform_lib_filegroup(name, lib):
    """Creates a filegroup that selects the correct library variant per platform.

    Args:
        name: The filegroup target name.
        lib: The library filename (e.g. "libssl.a").
    """
    native.filegroup(
        name = name,
        srcs = select({
            "//:aarch64_group": native.glob(["**/arm/**/" + lib]),
            "//:aarch64_dev_group": native.glob(["**/arm-dev/**/" + lib]),
            "//:fxos_dev_group": native.glob(["**/fxos-dev/**/" + lib]),
            "//conditions:default": native.glob(["**/fxos/**/" + lib]),
        }),
    )
