#------------------------------------------------------------------
# Copyright (c) 2025-2026 by Cisco Systems, Inc.
# All rights reserved.
#------------------------------------------------------------------

load("@platform_env//:env.bzl", "BUILD_ARM_VIRTUAL", "SWTARGET")
load("//:config.bzl", "ARM_AUTO_CPP", "AUTO_CPP")

CxxInfo = provider(
    fields = {
        "hdrs": "depset of header files",
        "archives": "depset of archives",
        "wholeArchives": "depset of wholeArchives",
    },
)

def convert_to_comma_separated(input_list):
    output_list = []
    for item in input_list:
        words = item.split(" ")  # Split the string by spaces
        output_list.extend(words)  # Extend the output list with individual words
    return output_list

def _collect_options(c1):
    final_copts = []
    final_copts = convert_to_comma_separated(c1)
    return final_copts

def _is_host_compiler_set(ctx):
    if not (ctx.attr.UseHostCppCompiler or ctx.attr.UseHostGccCompiler):
        return False
    return True

def _get_compiler(ctx, file_type):
    toolchain = ctx.toolchains["//toolchain:relocatable_toolchain_type"]

    if ctx.attr.UseHostCppCompiler:
        return toolchain.host_compiler_cpp

    elif ctx.attr.UseHostGccCompiler:
        return toolchain.host_compiler

    elif file_type == "cpp" or file_type == "cc" or ctx.attr.UseCppCompiler:
        return toolchain.compiler_cpp

    else:
        return toolchain.compiler

def _check_optimization(src, copts, zero_opt_srcs):
    for i in zero_opt_srcs:
        if src.basename == i or src.basename == "Svc.cc" and src.dirname == "fxmgr/sam/src/app/sam/dme/def":
            copts += ["-O0"]

def _select_compiler_options(ctx, compiler):
    copts = []
    if not _is_host_compiler_set(ctx):
        if SWTARGET == "arm" or SWTARGET == "arm-dev":
            if BUILD_ARM_VIRTUAL == "1":
                copts = _collect_options(ctx.attr.copts)
            else:
                copts = _collect_options(ctx.attr.copts)
        elif SWTARGET == "ssp" or SWTARGET == "ssp-dev":
            copts = _collect_options(ctx.attr.copts)
        else:
            copts = _collect_options(ctx.attr.copts)
    else:
        copts = _collect_options(ctx.attr.copts)
    if "--coverage" in ctx.fragments.cpp.copts:
        copts += ["-DGCOV_ENABLED"]
        copts += ["-DGPROF_PROFILE_GENERATE"]
    return copts

def _cxx_compile(ctx, src, hdrs, out, Compiler, zero_opt_srcs, gcno_obj = None):
    toolchain = ctx.toolchains["//toolchain:relocatable_toolchain_type"]
    args = ctx.actions.args()
    sysroot_deps = []
    if not _is_host_compiler_set(ctx):
        args.add("--sysroot=" + toolchain.builtin_sysroot)
        sysroot_deps = ctx.files._sysroot_headers
    args.add("-c")
    args.add("-o", out)
    args.add(src)

    return_objs = []
    return_objs.append(out)
    if gcno_obj:
        return_objs.append(gcno_obj)

    compiler = Compiler

    copts = _select_compiler_options(ctx, Compiler)

    copts += ctx.fragments.cpp.copts

    if len(zero_opt_srcs) != 0:
        _check_optimization(src, copts, zero_opt_srcs)

    args.add_all(copts)

    ext_deps = getattr(ctx.files, "ext_deps", [])

    ctx.actions.run(
        executable = compiler,
        outputs = return_objs,
        inputs = [src] + hdrs + ext_deps + sysroot_deps,
        arguments = [args],
        mnemonic = "CxxCompile",
        use_default_shell_env = True,
    )

def cxx_archive(ctx, objs, out):
    toolchain = ctx.toolchains["//toolchain:relocatable_toolchain_type"]
    args = ctx.actions.args()
    args.add("crs", out)
    args.add_all(objs)

    if _is_host_compiler_set(ctx):
        Archiver = toolchain.host_archiver
    else:
        Archiver = toolchain.archiver

    ctx.actions.run(
        executable = Archiver,
        outputs = [out],
        inputs = objs,
        arguments = [args],
        mnemonic = "CxxArchive",
        use_default_shell_env = True,
    )

def _is_relocatable_object(file):
    relocatable_extensions = [".so", ".a"]
    for ext in relocatable_extensions:
        if file.path.endswith(ext):
            return False
    return True

def remove_prefix(text, prefix):
    if text.startswith(prefix):
        return text[len(prefix):]
    return text

def _copy_link_files(ctx, module_name):
    linked_flags = []
    whole_archive_paths = {}  # Store wholeArchive file paths

    # Collect files from wholeArchives
    for dep in ctx.attr.deps:
        if CxxInfo in dep and hasattr(dep[CxxInfo], "wholeArchives"):
            whole_archives = dep[CxxInfo].wholeArchives
            for f in whole_archives.to_list():
                whole_archive_paths[f.path] = True  # Store file path as key
                linked_flags.append("-Wl,-whole-archive")
                linked_flags.append(f.path)
                linked_flags.append("-Wl,-no-whole-archive")

    # Process normal files, but skip ones already in wholeArchives
    for f in ctx.files.deps:
        if f.path not in whole_archive_paths and not _is_relocatable_object(f):
            dl_flag = remove_prefix(f.basename, "lib").replace(".so", "").replace(".a", "")
            linked_flags.append("-L" + f.dirname)
            linked_flags.append("-l" + dl_flag)

    return linked_flags

def get_dirname(dir_path, level = -1):
    return dir_path.split("/")[level]

def get_sys_linkopts(ctx):
    toolchain = ctx.toolchains["//toolchain:relocatable_toolchain_type"]
    sys_linkopts = []
    sys_files = ctx.files.sys_lib if hasattr(ctx.attr, "sys_lib") else []
    if len(sys_files) > 0:
        for f in sys_files:
            if f not in sys_linkopts:
                sys_linkopts.append(toolchain.workspace + "/" + f.path)

    return sys_linkopts

def get_module_linkopts(ctx):
    module_linkopts = []
    module_files = ctx.files.module_lib if hasattr(ctx.attr, "module_lib") else []
    if len(module_files) > 0:
        for f in module_files:
            if f not in module_linkopts:
                module_linkopts.append(f.path)

    return module_linkopts

def _link_trans_deps(ctx):
    t_linkopts = []
    if len(ctx.files.trans_deps) > 0:
        for f in ctx.files.trans_deps:
            if not _is_relocatable_object(f):
                dl_flag = remove_prefix(f.basename, "lib").replace(".so", "").replace(".a", "")
                t_linkopts.append("-Wl,-rpath-link," + f.dirname)
    return t_linkopts

def cxx_link(ctx, objs, out):
    toolchain = ctx.toolchains["//toolchain:relocatable_toolchain_type"]
    args = ctx.actions.args()

    sysroot_deps = depset()
    if _is_host_compiler_set(ctx):
        Compiler = toolchain.host_compiler_cpp
    else:
        args.add("--sysroot=" + toolchain.builtin_sysroot)
        args.add("-L" + toolchain.ws_sysroot_lib64)
        if ctx.attr.use_gcc_linker:
            Compiler = toolchain.compiler
        else:
            Compiler = toolchain.compiler_cpp
        sysroot_deps = ctx.attr._sysroot_libs.files

    # To debug link failures, enable these:
    #args.add("-v")
    #args.add("-t")
    args.add("-o", out)
    args.add_all(objs)

    module_name = get_dirname(ctx.label.package)
    linked_flags = _copy_link_files(ctx, module_name)

    linkopts = _resolve_bin_dir(ctx, _collect_options(ctx.attr.linkopts))
    linkopts += ctx.fragments.cpp.linkopts
    args.add_all(linkopts)

    trans_link_opts = _link_trans_deps(ctx)
    args.add_all(trans_link_opts)

    args.add_all(linked_flags)

    if ctx.file.version_script:
        opt = "-Wl,--version-script={}".format(ctx.file.version_script.path)
        args.add(opt)

    if ctx.attr.linkshared:
        args.add("-shared")

    if ctx.attr.sys_lib:
        sys_opts = get_sys_linkopts(ctx)
        args.add_all(sys_opts)

    if ctx.attr.module_lib:
        module_opts = get_module_linkopts(ctx)
        args.add_all(module_opts)

    module_libs = getattr(ctx.files, "module_lib", [])
    trans_deps = getattr(ctx.files, "trans_deps", [])

    version_script = [ctx.file.version_script] if ctx.file.version_script else []
    inputs = depset(
        direct = objs + ctx.files.deps + version_script + module_libs + trans_deps,
        transitive = [sysroot_deps],
    )

    ctx.actions.run(
        executable = Compiler,
        outputs = [out],
        inputs = inputs,
        arguments = [args],
        mnemonic = "CxxLink",
        use_default_shell_env = True,
    )

def cxx_link_relocatable(ctx, objs, out):
    toolchain = ctx.toolchains["//toolchain:relocatable_toolchain_type"]
    sysroot_deps = depset()

    args = ctx.actions.args()
    if _is_host_compiler_set(ctx):
        Linker = toolchain.host_linker
    else:
        args.add("--sysroot=" + toolchain.builtin_sysroot)
        args.add("-L" + toolchain.ws_sysroot_lib64)
        Linker = toolchain.ld
        sysroot_deps = ctx.attr._sysroot_libs.files

    linkopts = _collect_options(ctx.attr.linkopts)

    args.add_all(linkopts)
    args.add("-r")
    args.add("-o", out)
    args.add_all(objs)

    inputs = depset(
        direct = objs,
        transitive = [sysroot_deps],
    )

    ctx.actions.run(
        executable = Linker,
        outputs = [out],
        inputs = inputs,
        arguments = [args],
        mnemonic = "CxxReloctable",
        use_default_shell_env = True,
    )

def collect_headers(ctx):
    # Collect all directly specified headers as well as public headers from dependencies.
    hdrs = depset(
        direct = ctx.files.hdrs if hasattr(ctx.files, "hdrs") else [],
        transitive = [dep[CxxInfo].hdrs for dep in ctx.attr.deps],
    ).to_list()

    for src in ctx.files.srcs:
        if src.extension in ("h", "hpp", "inc", "ipp"):
            hdrs.append(src)

    return hdrs

def _initialize_list(srcs, file_counter):
    for src in srcs:
        file_counter[src.basename] = 0

def _populate_list(srcs, src, file_counter):
    file_counter[src] += 1
    return file_counter[src]

def compile_sources(ctx, hdrs, zero_opt_srcs):
    # Compile every source file, providing all collected headers.
    objs = []
    gcno_obj = None
    file_counter = {}
    count = 0
    _initialize_list(ctx.files.srcs, file_counter)

    for src in ctx.files.srcs:
        count = _populate_list(ctx.files.srcs, src.basename, file_counter)

        if src.basename.endswith(".cpp"):
            compiler = _get_compiler(ctx, "cpp")
            if count > 1:
                suff = str(count - 2)
                obj_base_name = "_objs/" + ctx.label.name + "/" + suff + "/" + src.basename.removesuffix(".cpp")
            else:
                obj_base_name = "_objs/" + ctx.label.name + "/" + src.basename.removesuffix(".cpp")
            obj = ctx.actions.declare_file(obj_base_name + ".o")
            if "--coverage" in ctx.fragments.cpp.copts:
                gcno_obj = ctx.actions.declare_file(obj_base_name + ".gcno")

            _cxx_compile(
                ctx,
                src = src,
                hdrs = hdrs,
                out = obj,
                Compiler = compiler,
                zero_opt_srcs = zero_opt_srcs,
                gcno_obj = gcno_obj,
            )
            objs.append(obj)

        if src.basename.endswith(".c"):
            compiler = _get_compiler(ctx, "c")
            if count > 1:
                suff = str(count - 2)
                obj_base_name = "_objs/" + ctx.label.name + "/" + suff + "/" + src.basename.removesuffix(".c")
            else:
                obj_base_name = "_objs/" + ctx.label.name + "/" + src.basename.removesuffix(".c")
            obj = ctx.actions.declare_file(obj_base_name + ".o")
            if "--coverage" in ctx.fragments.cpp.copts:
                gcno_obj = ctx.actions.declare_file(obj_base_name + ".gcno")

            _cxx_compile(
                ctx,
                src = src,
                hdrs = hdrs,
                out = obj,
                Compiler = compiler,
                zero_opt_srcs = zero_opt_srcs,
                gcno_obj = gcno_obj,
            )
            objs.append(obj)

        if src.basename.endswith(".cc"):
            compiler = _get_compiler(ctx, "cc")
            if count > 1:
                suff = str(count - 2)
                obj_base_name = "_objs/" + ctx.label.name + "/" + suff + "/" + src.basename.removesuffix(".cc")
            else:
                obj_base_name = "_objs/" + ctx.label.name + "/" + src.basename.removesuffix(".cc")
            obj = ctx.actions.declare_file(obj_base_name + ".o")
            if "--coverage" in ctx.fragments.cpp.copts:
                gcno_obj = ctx.actions.declare_file(obj_base_name + ".gcno")

            _cxx_compile(
                ctx,
                src = src,
                hdrs = hdrs,
                out = obj,
                Compiler = compiler,
                zero_opt_srcs = zero_opt_srcs,
                gcno_obj = gcno_obj,
            )
            objs.append(obj)

        if src.basename.endswith(".a"):
            objs.append(src)

    return objs

def _resolve_bin_dir(ctx, opts):
    return [opt.replace("$(bindir)", ctx.bin_dir.path) for opt in opts]