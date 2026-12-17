const std = @import("std");
const Dependency = std.Build.Dependency;

// Compile the text stack into one artifact. Only SDL_ttf exports DLL symbols.
pub fn buildFonts(
    b: *std.Build,
    sdl: *std.Build.Step.Compile,
    core: *Dependency,
    ttf: *Dependency,
    ft: *Dependency,
    hb: ?*Dependency,
) *std.Build.Step.Compile {
    const target = sdl.root_module.resolved_target.?;
    const os = target.result.os.tag;
    const shared = sdl.linkage == .dynamic;
    const mod = b.createModule(.{
        .target = target,
        .optimize = sdl.root_module.optimize,
        .link_libc = true,
        // The MSVC SDK provides C++ headers. Zig libc++abi clashes with vcruntime.
        .link_libcpp = if (hb != null and target.result.abi != .msvc) true else null,
        .pic = if (shared and os != .windows) true else null,
    });
    const lib = b.addLibrary(.{
        .name = "SDL3_ttf",
        .root_module = mod,
        .linkage = sdl.linkage.?,
        .version = if (shared and os != .windows) .{ .major = 0, .minor = 2, .patch = 2 } else null,
    });
    lib.installHeadersDirectory(ttf.path("include/SDL3_ttf"), "SDL3_ttf", .{});
    mod.addIncludePath(core.path("include"));
    mod.addIncludePath(ttf.path("include"));
    mod.addIncludePath(ft.path("include"));
    if (shared) {
        if (os == .windows) {
            mod.linkLibrary(sdl);
        } else {
            mod.addObjectFile(sdl.getEmittedBin());
            mod.addRPathSpecial(if (os == .macos) "@loader_path" else "$ORIGIN");
            if (os == .macos) lib.install_name = "@rpath/libSDL3_ttf.0.dylib";
            if (os == .linux) lib.setVersionScript(ttf.path("src/SDL_ttf.sym"));
        }
    }
    mod.addCSourceFiles(.{
        .root = ttf.path("src"),
        .files = &.{
            "SDL_ttf.c",
            "SDL_hashtable.c",
            "SDL_hashtable_ttf.c",
            "SDL_gpu_textengine.c",
            "SDL_renderer_textengine.c",
            "SDL_surface_textengine.c",
        },
        .flags = &.{
            if (shared) "-DDLL_EXPORT" else "-DSDL_STATIC_LIB",
            if (hb != null) "-DTTF_USE_HARFBUZZ=1" else "-DTTF_USE_HARFBUZZ=0",
            "-fvisibility=hidden",
        },
    });
    mod.addCSourceFiles(.{
        .root = ft.path(""),
        .files = &freetype_sources,
        .flags = &.{ "-DFT2_BUILD_LIBRARY", "-fvisibility=hidden" },
    });
    if (hb) |shaper| {
        mod.addIncludePath(shaper.path("src"));
        mod.addCSourceFile(.{
            .file = shaper.path("src/harfbuzz.cc"),
            .flags = &.{ "-std=c++17", "-DHAVE_FREETYPE", "-fno-exceptions", "-fno-rtti", "-fvisibility=hidden" },
        });
    }
    return lib;
}

// FreeType CMake BASE_SRCS with portable I/O and diagnostics on every target.
const freetype_sources = [_][]const u8{
    "src/autofit/autofit.c",
    "src/base/ftbase.c",
    "src/base/ftbbox.c",
    "src/base/ftbdf.c",
    "src/base/ftbitmap.c",
    "src/base/ftcid.c",
    "src/base/ftfstype.c",
    "src/base/ftgasp.c",
    "src/base/ftglyph.c",
    "src/base/ftgxval.c",
    "src/base/ftinit.c",
    "src/base/ftmm.c",
    "src/base/ftotval.c",
    "src/base/ftpatent.c",
    "src/base/ftpfr.c",
    "src/base/ftstroke.c",
    "src/base/ftsynth.c",
    "src/base/fttype1.c",
    "src/base/ftwinfnt.c",
    "src/bdf/bdf.c",
    "src/bzip2/ftbzip2.c",
    "src/cache/ftcache.c",
    "src/cff/cff.c",
    "src/cid/type1cid.c",
    "src/gzip/ftgzip.c",
    "src/hvf/hvf.c",
    "src/lzw/ftlzw.c",
    "src/pcf/pcf.c",
    "src/pfr/pfr.c",
    "src/psaux/psaux.c",
    "src/pshinter/pshinter.c",
    "src/psnames/psnames.c",
    "src/raster/raster.c",
    "src/sdf/sdf.c",
    "src/sfnt/sfnt.c",
    "src/smooth/smooth.c",
    "src/svg/svg.c",
    "src/truetype/truetype.c",
    "src/type1/type1.c",
    "src/type42/type42.c",
    "src/winfonts/winfnt.c",
    "src/base/ftsystem.c",
    "src/base/ftdebug.c",
};
