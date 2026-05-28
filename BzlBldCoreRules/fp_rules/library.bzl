#------------------------------------------------------------------
# Copyright (c) 2025-2026 by Cisco Systems, Inc.
# All rights reserved.
#------------------------------------------------------------------

load("//:fp_rules/compile.bzl", "CxxInfo", "collect_headers", "compile_sources", "cxx_archive")
load("//:fp_rules/common.bzl", "common_attrs")

def _Cxx_library_impl(ctx):
    hdrs = collect_headers(ctx)
    objs = compile_sources(ctx, hdrs, ctx.attr.zero_opt_srcs)
    deps = ctx.files.deps if hasattr(ctx.files, "deps") else []

    static_library = ctx.actions.declare_file("lib" + ctx.label.name + ".a")

    cxx_archive(
        ctx,
        objs = objs,
        out = static_library,
    )

    whole_archives = depset(
      direct=[static_library] if ctx.attr.alwayslink else [],
      transitive=[dep[CxxInfo].archives for dep in ctx.attr.deps if hasattr(dep, "alwayslink") and dep.alwayslink]
    ) 

    return [
        DefaultInfo(
            files = depset([static_library]),
        ),
        CxxInfo(
            hdrs = depset(ctx.files.hdrs, transitive = [dep[CxxInfo].hdrs for dep in ctx.attr.deps]),
            archives = depset([static_library], transitive = [dep[CxxInfo].archives for dep in ctx.attr.deps]),
            wholeArchives = whole_archives
        ),
    ]

attrs = common_attrs

Cxx_library = rule(
    _Cxx_library_impl,
    attrs = attrs,
    doc = "Builds a static library from C++ source code",
    toolchains = ["//toolchain:relocatable_toolchain_type"],
    fragments = ["cpp"],
)