#------------------------------------------------------------------
# Copyright (c) 2025-2026 by Cisco Systems, Inc.
# All rights reserved.
#------------------------------------------------------------------

load("@bazel_tools//tools/cpp:cc_toolchain_config_lib.bzl", "tool_path")
load("@platform_env//:env.bzl", "BUILD_ARM_VIRTUAL", "TOOLROOT_ARM64", "TOOLROOT_x86_64")

# SUDO remove PLATFORM variable.
PLATFORM = "fxos"
AUTO_PATH = TOOLROOT_x86_64 + "/usr/bin/x86_64-wrs-linux/"
GCC = "x86_64-wrs-linux-gcc"
LD = "x86_64-wrs-linux-ld"
AR = "x86_64-wrs-linux-ar"
CPP = "x86_64-wrs-linux-g++"
GCOV = "x86_64-wrs-linux-gcov"
AS = "x86_64-wrs-linux-as"
NM = "x86_64-wrs-linux-nm"
OBJDUMP = "x86_64-wrs-linux-objdump"
STRIP = "x86_64-wrs-linux-strip"
RANLIB = "x86_64-wrs-linux-ranlib"
OBJCOPY = "x86_64-wrs-linux-objcopy"

AUTO_GCC = AUTO_PATH + GCC
AUTO_GCOV = AUTO_PATH + GCOV
AUTO_LD = AUTO_PATH + LD
AUTO_AR = AUTO_PATH + AR
AUTO_CPP = AUTO_PATH + CPP
AUTO_AS = AUTO_PATH + AS
AUTO_NM = AUTO_PATH + NM
AUTO_OBJDUMP = AUTO_PATH + OBJDUMP
AUTO_STRIP = AUTO_PATH + STRIP
AUTO_RANLIB = AUTO_PATH + RANLIB
AUTO_OBJCOPY = AUTO_PATH + OBJCOPY

PLATFORMS = ["fxos", "ssp", "smp", "tpk", "wa", "wm"]

#-------------ARM PLATFORM-----------------------

ARM_AUTO_PATH = TOOLROOT_ARM64 + "/usr/bin/aarch64-wrs-linux/"

ARM_GCC = "aarch64-wrs-linux-gcc"
ARM_LD = "aarch64-wrs-linux-ld"
ARM_AR = "aarch64-wrs-linux-ar"
ARM_CPP = "aarch64-wrs-linux-g++"
ARM_GCOV = "aarch64-wrs-linux-gcov"
ARM_AS = "aarch64-wrs-linux-as"
ARM_NM = "aarch64-wrs-linux-nm"
ARM_OBJDUMP = "aarch64-wrs-linux-objdump"
ARM_STRIP = "aarch64-wrs-linux-strip"
ARM_RANLIB = "aarch-wrs-linux-ranlib"
ARM_OBJCOPY = "aarch64-wrs-linux-objcopy"

ARM_AUTO_GCC = ARM_AUTO_PATH + ARM_GCC
ARM_AUTO_GCOV = ARM_AUTO_PATH + ARM_GCOV
ARM_AUTO_LD = ARM_AUTO_PATH + ARM_LD
ARM_AUTO_AR = ARM_AUTO_PATH + ARM_AR
ARM_AUTO_CPP = ARM_AUTO_PATH + ARM_CPP
ARM_AUTO_AS = ARM_AUTO_PATH + ARM_AS
ARM_AUTO_NM = ARM_AUTO_PATH + ARM_NM
ARM_AUTO_OBJDUMP = ARM_AUTO_PATH + ARM_OBJDUMP
ARM_AUTO_STRIP = ARM_AUTO_PATH + ARM_STRIP
ARM_AUTO_RANLIB = ARM_AUTO_PATH + ARM_RANLIB
ARM_AUTO_OBJCOPY = AUTO_PATH + ARM_OBJCOPY

#-------------------------------------------------

BUILD_TYPES = [
    "debug",
    "debug-dev",
    "release",
]

#---------------TOOLCHAIN CONFIGURATION---------

TARGET_GCC_VERSION = "13.3.0"

LIB_BASE_PATH = "/sysroots/x86_64-wrlinuxsdk-linux/usr/lib"

X86_64_GCC_BASE = LIB_BASE_PATH + "/x86_64-wrs-linux/gcc/x86_64-wrs-linux/"
ARM64_GCC_BASE = LIB_BASE_PATH + "/aarch64-wrs-linux/gcc/aarch64-wrs-linux/"

X86_64_GCC_INCLUDE = TOOLROOT_x86_64 + X86_64_GCC_BASE + TARGET_GCC_VERSION + "/include"
X86_64_GCC_INCLUDE_FIXED = TOOLROOT_x86_64 + X86_64_GCC_BASE + TARGET_GCC_VERSION + "/include-fixed"

ARM64_GCC_INCLUDE = TOOLROOT_ARM64 + ARM64_GCC_BASE + TARGET_GCC_VERSION + "/include"

ARM64_GCC_INCLUDE_FIXED = TOOLROOT_ARM64 + ARM64_GCC_BASE + TARGET_GCC_VERSION + "/include-fixed"

#------------------TOOL PATH HELPER------------------

def _make_tool_paths(path, gcc, cpp, ld, ar, nm, strip_tool, objdump, as_tool, ranlib = None):
    """Builds C and C++ tool_path lists from a path prefix and tool binary names."""
    base = [
        tool_path(name = "cpp", path = path + cpp),
        tool_path(name = "ld", path = path + ld),
        tool_path(name = "ar", path = path + ar),
        tool_path(name = "nm", path = path + nm),
        tool_path(name = "strip", path = path + strip_tool),
        tool_path(name = "objdump", path = path + objdump),
        tool_path(name = "as", path = path + as_tool),
    ]
    if ranlib:
        base.append(tool_path(name = "ranlib", path = path + ranlib))
    return (
        [tool_path(name = "gcc", path = path + gcc)] + base,
        [tool_path(name = "gcc", path = path + cpp)] + base,
    )

#------------------ARM TOOL PATH------------------

ARM_C_TOOL_PATH, ARM_CPP_TOOL_PATH = _make_tool_paths(
    ARM_AUTO_PATH,
    ARM_GCC,
    ARM_CPP,
    ARM_LD,
    ARM_AR,
    ARM_NM,
    ARM_STRIP,
    ARM_OBJDUMP,
    ARM_AS,
    ARM_RANLIB,
)

#-----------FXOS TOOL PATH------------

C_TOOL_PATH, CPP_TOOL_PATH = _make_tool_paths(
    AUTO_PATH,
    GCC,
    CPP,
    LD,
    AR,
    NM,
    STRIP,
    OBJDUMP,
    AS,
    RANLIB,
)

#-----------------HOST TOOLPATHS------------------

HOST_C_TOOL_PATH, HOST_CPP_TOOL_PATH = _make_tool_paths(
    "/usr/bin/",
    "gcc",
    "g++",
    "ld",
    "ar",
    "nm",
    "strip",
    "objdump",
    "as",
)

HOST_GCC = "/usr/bin/gcc"
HOST_CPP = "/usr/bin/g++"
HOST_AR = "/usr/bin/ar"
HOST_LD = "/usr/bin/ld"
