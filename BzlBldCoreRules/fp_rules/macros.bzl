#------------------------------------------------------------------
# Copyright (c) 2025-2026 by Cisco Systems, Inc.
# All rights reserved.
#------------------------------------------------------------------

load("@rules_pkg//pkg:tar.bzl", "pkg_tar")
load("@rules_pkg//pkg:mappings.bzl", "pkg_files")
load("@platform_env//:env.bzl", "SWTARGET")
load("//:fp_rules/binary.bzl", "Cxx_binary")
load("//:fp_rules/library.bzl", "Cxx_library")
load("//:fp_rules/relocatable.bzl", "cxx_relocatable")

#SETTING platform VARIBALE
platform = SWTARGET

# platform marvell/switch_driver versions
MTD_VERSION = "mtd_4_3_0"
MZD_VERSION = "mzd_2_3_0"
MCD_VERSION = "mcd_1_7"

################
# FXOS Macros  #
################
def fp_binary(
        *,
        name,
        copts = [],
        linkopts = [],
        local_defines = [],
        **kwargs):
    native.cc_binary(
        name = name,
        copts = copts,
        linkopts = linkopts,
        local_defines = local_defines,
        **kwargs
    )

def fp_library(
        *,
        name,
        copts = [],
        linkopts = [],
        local_defines = [],
        **kwargs):
    native.cc_library(
        name = name,
        copts = copts,
        linkopts = linkopts,
        local_defines = local_defines,
        **kwargs
    )

def fp_test(
        *,
        name,
        copts = [],
        linkopts = [],
        srcs = [],
        deps = [],
        **kwargs):
    native.cc_test(
        name = name,
        copts = copts,
        deps = deps,
        srcs = srcs,
        linkopts = linkopts,
        **kwargs
    )

def fp_relocatable_obj(
        *,
        name,
        srcs = [],
        copts = [],
        deps = [],
        **kwargs):
    cxx_relocatable(
        name = name,
        srcs = srcs,
        copts = copts,
        deps = deps,
        **kwargs
    )

def cxx_binary(
        *,
        name,
        srcs = [],
        copts = [],
        deps = [],
        linkopts = [],
        zero_opt_srcs = [],
        **kwargs):
    Cxx_binary(
        name = name,
        srcs = srcs,
        copts = copts,
        linkopts = linkopts,
        zero_opt_srcs = zero_opt_srcs,
        deps = deps,
        **kwargs
    )

def cxx_library(
        *,
        name,
        srcs = [],
        copts = [],
        deps = [],
        linkopts = [],
        zero_opt_srcs = [],
        **kwargs):
    Cxx_library(
        name = name,
        srcs = srcs,
        copts = copts,
        linkopts = linkopts,
        zero_opt_srcs = zero_opt_srcs,
        deps = deps,
        **kwargs
    )

def fp_pkg(
        *,
        name,
        prefix,
        srcs = [],
        **kwargs):
    pkg_files(
        name = name,
        prefix = prefix,
        srcs = srcs,
        **kwargs
    )

def fp_tar(
        *,
        name,
        package_dir,
        srcs = [],
        **kwargs):
    pkg_tar(
        name = name,
        package_dir = package_dir,
        srcs = srcs,
        **kwargs
    )
