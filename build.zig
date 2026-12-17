const std = @import("std");
const sdl_sources_macos = @import("src/sdl_sources_macos.zig");
const sdl_sources_linux = @import("src/sdl_sources_linux.zig");
const sdl_sources_windows = @import("src/sdl_sources_windows.zig");

const Features = struct {
    audio: bool,
    input: bool,
    gpu: bool,
    camera: bool,
    opengl: bool,
    vulkan: bool,
};

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const linkage = b.option(std.builtin.LinkMode, "linkage", "SDL3 linkage (static or dynamic)") orelse .static;
    const ttf = b.option(bool, "ttf", "Enable SDL_ttf and FreeType") orelse false;
    const harfbuzz = b.option(bool, "harfbuzz", "Shape SDL_ttf text with HarfBuzz") orelse true;
    const features: Features = .{
        .audio = b.option(bool, "audio", "Enable audio") orelse false,
        .input = b.option(bool, "input", "Enable joysticks, gamepads and haptics") orelse false,
        .gpu = b.option(bool, "gpu", "Enable SDL GPU and GPU renderer") orelse false,
        .camera = b.option(bool, "camera", "Enable camera capture") orelse false,
        .opengl = b.option(bool, "opengl", "Enable OpenGL") orelse false,
        .vulkan = b.option(bool, "vulkan", "Enable Vulkan video and renderer") orelse false,
    };
    // Request every selected source in one pass before Zig retries the build.
    const core = b.lazyDependency("sdl", .{});
    const text = if (ttf) b.lazyDependency("ttf", .{}) else null;
    const ft = if (ttf) b.lazyDependency("freetype", .{}) else null;
    const hb = if (ttf and harfbuzz) b.lazyDependency("harfbuzz", .{}) else null;
    const dep = core orelse return;
    if (ttf and (text == null or ft == null or (harfbuzz and hb == null))) return;

    const lib = buildSdl(b, dep.path(""), target, optimize, linkage, features);
    lib.installHeadersDirectory(dep.path("include/SDL3"), "SDL3", .{});
    b.installArtifact(lib);
    const translate = b.addTranslateC(.{ .root_source_file = b.path(if (ttf) "src/sdl_ttf.h" else "src/sdl.h"), .target = target, .optimize = optimize });
    translate.addIncludePath(dep.path("include"));
    const font_lib = if (text) |src| blk: {
        translate.addIncludePath(src.path("include"));
        const fonts = @import("src/ttf.zig").buildFonts(b, lib, dep, src, ft.?, hb);
        b.installArtifact(fonts);
        break :blk fonts;
    } else null;
    const sdl = translate.addModule("sdl");
    // linkLibrary adds a cache-directory rpath on Unix. Installed apps should
    // load the copy next to bin/ even when run from the build directory.
    const shared_unix = linkage == .dynamic and target.result.os.tag != .windows;
    if (font_lib) |fonts| {
        if (shared_unix) sdl.addObjectFile(fonts.getEmittedBin()) else sdl.linkLibrary(fonts);
    }
    if (shared_unix) {
        sdl.addObjectFile(lib.getEmittedBin());
        sdl.addRPathSpecial(if (target.result.os.tag == .macos) "@loader_path/../lib" else "$ORIGIN/../lib");
    } else {
        sdl.linkLibrary(lib);
    }

    const options = b.addOptions();
    options.addOption(bool, "ttf", ttf);
    options.addOption(bool, "harfbuzz", hb != null);
    inline for (.{ "audio", "input", "gpu", "camera" }) |name| options.addOption(bool, name, @field(features, name));
    const smoke = b.addExecutable(.{ .name = "smoke", .root_module = b.createModule(.{
        .root_source_file = b.path("src/smoke.zig"),
        .target = target,
        .optimize = optimize,
        .imports = &.{.{ .name = "sdl", .module = sdl }},
    }) });
    // The uninstalled smoke binary runs directly from Zig's cache.
    if (shared_unix) {
        smoke.root_module.addRPath(lib.getEmittedBin().dirname());
        if (font_lib) |fonts| smoke.root_module.addRPath(fonts.getEmittedBin().dirname());
    }
    smoke.root_module.addOptions("features", options);
    b.step("check", "Compile and link the smoke test").dependOn(&smoke.step);
    const run = b.addRunArtifact(smoke);
    run.setEnvironmentVariable("SDL_VIDEO_DRIVER", "dummy");
    run.setEnvironmentVariable("SDL_AUDIO_DRIVER", "dummy");
    run.setEnvironmentVariable("SDL_RENDER_DRIVER", "software");
    b.step("test", "Run headless pixel readback").dependOn(&run.step);
    b.step("window", "Run pixel readback with native video").dependOn(&b.addRunArtifact(smoke).step);
}

/// Use the generated groups with their per-language flags and platform libraries.
fn buildSdl(b: *std.Build, root: std.Build.LazyPath, target: std.Build.ResolvedTarget, optimize: std.builtin.Optimize, linkage: std.builtin.LinkMode, features: Features) *std.Build.Step.Compile {
    const mod = b.createModule(.{ .target = target, .optimize = optimize, .link_libc = true });
    if (target.result.os.tag == .macos) {
        for (sdl_sources_macos.groups) |grp| addSdlGroup(b, mod, root, "vendor/sdl/macos", grp, linkage, features);
        for ([_][]const u8{ "Cocoa", "Metal", "QuartzCore", "CoreVideo", "IOKit", "Carbon", "CoreFoundation", "Foundation", "UniformTypeIdentifiers" }) |f|
            mod.linkFramework(f, .{});
        if (features.audio) for ([_][]const u8{ "CoreAudio", "AudioToolbox" }) |f| mod.linkFramework(f, .{});
        if (features.audio or features.camera) mod.linkFramework("AVFoundation", .{});
        if (features.camera) mod.linkFramework("CoreMedia", .{});
        if (features.input) for ([_][]const u8{ "ForceFeedback", "GameController", "CoreHaptics" }) |f| mod.linkFramework(f, .{});
        if (features.opengl) mod.linkFramework("OpenGL", .{});
    } else if (target.result.os.tag == .windows) {
        for (sdl_sources_windows.groups) |grp| addSdlGroup(b, mod, root, "vendor/sdl/windows", grp, linkage, features);
        if (features.input) mod.linkSystemLibrary("dinput8", .{});
        // Direct3D 11 and its friends are loaded at run time
        for ([_][]const u8{ "kernel32", "user32", "gdi32", "winmm", "imm32", "ole32", "oleaut32", "version", "uuid", "advapi32", "setupapi", "shell32" }) |l|
            mod.linkSystemLibrary(l, .{});
    } else if (target.result.os.tag == .linux) {
        for (sdl_sources_linux.groups) |grp| addSdlGroup(b, mod, root, "vendor/sdl/linux", grp, linkage, features);
        // X11 and its extensions are opened at run time (SDL_X11_SHARED)
        mod.linkSystemLibrary("pthread", .{});
        mod.linkSystemLibrary("dl", .{});
        mod.linkSystemLibrary("m", .{});
    } else @panic("SDL3 supports macOS, Linux and Windows");

    const lib = b.addLibrary(.{
        .name = "SDL3",
        .linkage = linkage,
        .root_module = mod,
        // SDL3 uses ABI major 0, independent of the SDL release major.
        .version = if (linkage == .dynamic and target.result.os.tag != .windows)
            .{ .major = 0, .minor = 4, .patch = 22 }
        else
            null,
    });
    if (linkage == .dynamic) switch (target.result.os.tag) {
        .macos => lib.install_name = "@rpath/libSDL3.0.dylib",
        .linux => lib.setVersionScript(root.path(b, "src/dynapi/SDL_dynapi.sym")),
        else => {},
    };
    return lib;
}

/// Compile each group directly into SDL3 so hidden symbols can resolve across groups.
fn addSdlGroup(b: *std.Build, mod: *std.Build.Module, root: std.Build.LazyPath, vendor: []const u8, grp: anytype, linkage: std.builtin.LinkMode, features: Features) void {
    const windows = mod.resolved_target.?.result.os.tag == .windows;
    if (linkage == .dynamic and !windows) mod.pic = true;
    mod.addIncludePath(b.path("src"));
    mod.addIncludePath(b.path(vendor));
    for (grp.includes) |inc| {
        if (std.mem.startsWith(u8, inc, "vendor:")) {
            mod.addIncludePath(b.path(b.pathJoin(&.{ vendor, inc["vendor:".len..] })));
        } else mod.addIncludePath(root.path(b, inc));
    }
    var flags: std.ArrayList([]const u8) = .empty;
    flags.appendSlice(b.allocator, grp.flags) catch @panic("OOM");
    flags.append(b.allocator, if (linkage == .static) "-DSDL_STATIC_LIB" else "-DDLL_EXPORT") catch @panic("OOM");
    if (linkage == .dynamic and !windows) flags.append(b.allocator, "-fvisibility=hidden") catch @panic("OOM");
    flags.append(b.allocator, if (mod.optimize.? == .debug) "-D_DEBUG" else "-DNDEBUG") catch @panic("OOM");
    inline for (comptime std.meta.fieldNames(Features)) |field| {
        if (@field(features, field)) {
            const name = std.ascii.allocUpperString(b.allocator, field) catch @panic("OOM");
            flags.append(b.allocator, b.fmt("-DZIG_SDL_{s}", .{name})) catch @panic("OOM");
        }
    }
    var files: std.ArrayList([]const u8) = .empty;
    const a = b.allocator;
    files.appendSlice(a, grp.files) catch @panic("OOM");
    const os = mod.resolved_target.?.result.os.tag;
    if (grp.lang == .c) {
        if (features.input) {
            files.append(a, "src/joystick/virtual/SDL_virtualjoystick.c") catch @panic("OOM");
            (switch (os) {
                .macos => files.appendSlice(a, &.{ "src/joystick/darwin/SDL_iokitjoystick.c", "src/haptic/darwin/SDL_syshaptic.c" }),
                .linux => files.appendSlice(a, &.{ "src/joystick/linux/SDL_sysjoystick.c", "src/haptic/linux/SDL_syshaptic.c" }),
                .windows => files.appendSlice(a, &.{
                    "src/joystick/windows/SDL_windowsjoystick.c",
                    "src/joystick/windows/SDL_xinputjoystick.c",
                    "src/joystick/windows/SDL_dinputjoystick.c",
                    "src/haptic/windows/SDL_windowshaptic.c",
                    "src/haptic/windows/SDL_dinputhaptic.c",
                }),
                else => unreachable,
            }) catch @panic("OOM");
        }
        if (os != .macos) {
            if (features.gpu) files.append(a, "src/gpu/vulkan/SDL_gpu_vulkan.c") catch @panic("OOM");
            if (features.audio) files.append(a, if (windows) "src/audio/wasapi/SDL_wasapi.c" else "src/audio/alsa/SDL_alsa_audio.c") catch @panic("OOM");
            if (features.camera) files.append(a, if (windows) "src/camera/mediafoundation/SDL_camera_mediafoundation.c" else "src/camera/v4l2/SDL_camera_v4l2.c") catch @panic("OOM");
        }
    } else if (grp.lang == .objc) {
        if (features.input) files.append(a, "src/joystick/apple/SDL_mfijoystick.m") catch @panic("OOM");
        if (features.audio) files.append(a, "src/audio/coreaudio/SDL_coreaudio.m") catch @panic("OOM");
        if (features.gpu) files.append(a, "src/gpu/metal/SDL_gpu_metal.m") catch @panic("OOM");
        if (features.camera) files.append(a, "src/camera/coremedia/SDL_camera_coremedia.m") catch @panic("OOM");
    }
    mod.addCSourceFiles(.{ .root = root, .files = files.items, .flags = flags.items, .language = switch (grp.lang) {
        .c => .c,
        .objc => .objective_c,
        .cpp => .cpp,
    } });
    // The Windows GameInput stubs need no C++ runtime. Zig's libc++abi
    // conflicts with MSVC's runtime headers when building a DLL.
    if (grp.lang == .cpp and mod.resolved_target.?.result.abi != .msvc) mod.link_libcpp = true;
}
