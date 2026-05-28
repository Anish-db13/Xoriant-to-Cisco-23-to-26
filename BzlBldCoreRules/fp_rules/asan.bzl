#------------------------------------------------------------------
# Copyright (c) 2026 by Cisco Systems, Inc.
# All rights reserved.
#------------------------------------------------------------------

load("//:fp_rules/macros.bzl", _base_cxx_binary = "cxx_binary")

# ASan/LSan and Valgrind compile-time flags for Bazel builds.
#
# Usage:
#   load("//:fp_rules/asan.bzl", "asan_sam_cflags", "asan_sam_ldflags")
#   load("//:fp_rules/asan.bzl", "asan_platform_cflags", "asan_platform_ldflags")

SANITIZER_CFLAGS = select({
    "//:asan_enabled": [
        "-fsanitize=address",
        "-fno-omit-frame-pointer",
        "-Wno-array-bounds",
        "-DENABLE_ASAN",
        "-pthread",
    ],
    "//conditions:default": [],
})

SANITIZER_LDFLAGS = select({
    "//:asan_enabled": [
        "-fsanitize=address",
        "-pthread",
    ],
    "//conditions:default": [],
})

# Valgrind on ARM disables SVE instructions. Appended after normal ARM
# flags so GCC last-flag-wins overrides the earlier -march/-mcpu.
VALGRIND_CPPFLAGS = select({
    "//:valgrind_enabled": [
        "-march=armv9-a+crypto+nosve",
        "-mcpu=neoverse-n2+nosve",
    ],
    "//conditions:default": [],
})

# Services instrumented with ASan (matches fxmgr/sam/src/build/Makefile.asan_map).
ASAN_SERVICES = [
    "dme",
    "appAG",
    "bladeAG",
    "dcosAG",
    "envAG",
    "eventAG",
    "licenseAG",
    "npuAG",
    "portAG",
    "serviceOrchAG",
    "sessionmgrAG",
    "statsAG",
    "svcmonAG",
]

# Platform dirs instrumented with ASan (matches platform/Makefile.asan_map).
ASAN_PLATFORM_DIRS = [
    "portmanager",
]

def _sam_service_from_target(target_name):
    prefix = "svc_sam_"
    if target_name.startswith(prefix):
        return target_name[len(prefix):]
    return None

def asan_service_cflags(service):
    if service in ASAN_SERVICES:
        return SANITIZER_CFLAGS
    return []

def asan_service_ldflags(service):
    if service in ASAN_SERVICES:
        return SANITIZER_LDFLAGS
    return []

def asan_sam_cflags(target_name):
    return asan_service_cflags(_sam_service_from_target(target_name))

def asan_sam_ldflags(target_name):
    return asan_service_ldflags(_sam_service_from_target(target_name))

def asan_platform_cflags(platform_dir):
    if platform_dir in ASAN_PLATFORM_DIRS:
        return SANITIZER_CFLAGS
    return []

def asan_platform_ldflags(platform_dir):
    if platform_dir in ASAN_PLATFORM_DIRS:
        return SANITIZER_LDFLAGS
    return []

def asan_sam_cxx_binary(name, copts = [], linkopts = [], **kwargs):
    _base_cxx_binary(
        name = name,
        copts = copts + asan_sam_cflags(name),
        linkopts = linkopts + asan_sam_ldflags(name),
        **kwargs
    )
