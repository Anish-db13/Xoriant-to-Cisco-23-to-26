#------------------------------------------------------------------
# Copyright (c) 2025-2026 by Cisco Systems, Inc.
# All rights reserved.
#------------------------------------------------------------------

load("//:fp_rules/compile.bzl", "CxxInfo", "collect_headers", "compile_sources", "cxx_link_relocatable")
load("//:fp_rules/common.bzl", "common_attrs")

def _cxx_relocatable_impl(ctx):
    hdrs = collect_headers(ctx)
    objs = compile_sources(ctx, hdrs, ctx.attr.zero_opt_srcs)
    deps = ctx.files.deps if hasattr(ctx.files, "deps") else []

    relocatable_obj = ctx.actions.declare_file(ctx.label.name)

    cxx_link_relocatable(
        ctx,
        objs = objs,
        out = relocatable_obj,
    )

    return [
        DefaultInfo(
            files = depset([relocatable_obj]),
        ),
        CxxInfo(
            hdrs = depset(ctx.files.hdrs, transitive = [dep[CxxInfo].hdrs for dep in ctx.attr.deps]),
            archives = depset([relocatable_obj], transitive = [dep[CxxInfo].archives for dep in ctx.attr.deps]),
        ),
    ]

attrs = common_attrs

cxx_relocatable = rule(
    _cxx_relocatable_impl,
    attrs = attrs,
    doc = "Builds a static library from C++ source code",
    executable = False,
    toolchains = ["//toolchain:relocatable_toolchain_type"],
    fragments = ["cpp"],
)