#------------------------------------------------------------------
# Copyright (c) 2025-2026 by Cisco Systems, Inc.
# All rights reserved.
#------------------------------------------------------------------

load("//:fp_rules/compile.bzl", "CxxInfo", "collect_headers", "compile_sources", "cxx_link")
load("//:fp_rules/common.bzl", "common_attrs")

def _Cxx_binary_impl(ctx):
    hdrs = collect_headers(ctx)
    objs = compile_sources(ctx, hdrs, ctx.attr.zero_opt_srcs)
    deps = ctx.files.deps if hasattr(ctx.files, "deps") else []
    deps = [dep for dep in deps if not dep.basename.endswith(".so")]

    if ctx.attr.linkshared:
        output_shared = ctx.actions.declare_file("lib" + ctx.label.name + ".so")
    else:
        output_shared = ctx.actions.declare_file(ctx.label.name)

    cxx_link(
        ctx,
        objs = objs + deps,
        out = output_shared,
    )

    return [
        DefaultInfo(
            files = depset([output_shared]),
            executable = output_shared,
        ),
        CxxInfo(
            hdrs = depset(ctx.files.hdrs, transitive = [dep[CxxInfo].hdrs for dep in ctx.attr.deps]),
            archives = depset([output_shared], transitive = [dep[CxxInfo].archives for dep in ctx.attr.deps]),
        ),
    ]

attrs = common_attrs

Cxx_binary = rule(
    _Cxx_binary_impl,
    attrs = attrs,
    doc = "Builds an executable program from C++ source code",
    executable = True,
    toolchains = ["//toolchain:relocatable_toolchain_type"],
    fragments = ["cpp"],
)