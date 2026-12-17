# zig-sdl3

**Requires Zig 0.17.1.** Import `sdl` for the raw SDL 3.4.22 C API.
Zig downloads the pinned SDL source on first use and links it automatically.
You don't need system SDL, Python or CMake. SDL_ttf is optional.

## Add v0.2.0 to a Zig project

Run these commands from your project root alongside `build.zig` and `build.zig.zon`.

```sh
mise use zig@0.17.1
zig fetch --save=zig_sdl3 https://github.com/awesomo4000/zig-sdl3/archive/refs/tags/v0.2.0.tar.gz
```

Zig saves the package URL and hash in `build.zig.zon`. Commit that file with your build changes.

Use this `build.zig` or copy the section starting at `const linkage` into your
existing build after creating `exe`. Install `exe` only once.

```zig
const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const exe = b.addExecutable(.{
        .name = "demo",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/main.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });
    const linkage = b.option(std.builtin.LinkMode, "linkage", "SDL linkage") orelse .static;
    const ttf = b.option(bool, "ttf", "SDL_ttf") orelse false;
    const dep = b.dependency("zig_sdl3", .{
        .target = target,
        .optimize = optimize,
        .linkage = linkage,
        .ttf = ttf,
        .harfbuzz = b.option(bool, "harfbuzz", "Text shaping") orelse true,
        .audio = b.option(bool, "audio", "Audio") orelse false,
        .input = b.option(bool, "input", "Controllers and haptics") orelse false,
        .gpu = b.option(bool, "gpu", "SDL GPU") orelse false,
        .camera = b.option(bool, "camera", "Camera capture") orelse false,
        .opengl = b.option(bool, "opengl", "OpenGL") orelse false,
        .vulkan = b.option(bool, "vulkan", "Vulkan") orelse false,
    });
    exe.root_module.addImport("sdl", dep.module("sdl"));
    if (linkage == .dynamic) {
        b.installArtifact(dep.artifact("SDL3"));
        if (ttf) b.installArtifact(dep.artifact("SDL3_ttf"));
    }
    b.installArtifact(exe);
}
```

Save this as `src/main.zig`, run `zig build`, then launch `./zig-out/bin/demo`
(`zig-out/bin/demo.exe` on Windows). Close the window to quit.

```zig
const sdl = @import("sdl");

pub fn main() !void {
    if (!sdl.SDL_Init(sdl.SDL_INIT_VIDEO)) return error.InitFailed;
    defer sdl.SDL_Quit();
    const window = sdl.SDL_CreateWindow("Hello", 640, 480, 0) orelse return error.WindowFailed;
    defer sdl.SDL_DestroyWindow(window);
    var event: sdl.SDL_Event = undefined;
    while (sdl.SDL_WaitEvent(&event)) {
        if (event.type == sdl.SDL_EVENT_QUIT) break;
    }
}
```

## Choose features

The default static build includes windows, events, keyboard, mouse, clipboard,
dummy video and software rendering, plus Metal on macOS and D3D11 on Windows.
Append `=true` to enable any switch below or `=false` to disable it (default).
To hardcode a feature, replace its line in `build.zig` with e.g. `.audio = true,`.

```sh
zig build -Daudio=true -Dinput=true -Dgpu=true
zig build -Daudio=false -Dcamera=true -Dopengl=true -Dvulkan=true
zig build -Dlinkage=dynamic -Doptimize=fast
```

| Switch | Enables | macOS | Linux | Windows |
| --- | --- | --- | --- | --- |
| `-Daudio` | Playback, recording, mixing and streams | Core Audio | ALSA | WASAPI |
| `-Dinput` | Physical and virtual joysticks, gamepads, rumble and haptics | IOKit, MFi, ForceFeedback | evdev, force feedback | XInput, DirectInput |
| `-Dgpu` | SDL GPU shaders, graphics and compute pipelines, GPU renderer | Metal | Vulkan | Vulkan |
| `-Dcamera` | Camera discovery and frame capture | Core Media | V4L2 | Media Foundation |
| `-Dopengl` | OpenGL contexts and 2D renderer | CGL | GLX | WGL |
| `-Dvulkan` | Vulkan windows, surfaces and 2D renderer | Vulkan loader | Vulkan loader | Vulkan loader |

`-Dgpu=true` enables its own Vulkan support on Linux and Windows. You only
need `-Dvulkan=true` there for the separate Vulkan renderer. Initialize the
subsystems you use at runtime, for example with `SDL_INIT_AUDIO`.

## Fonts

Build with `-Dttf=true` to add SDL_ttf 3.2.2 to the same `@import("sdl")`.
FreeType 2.15.0 rasterizes glyphs. HarfBuzz 15.2.0 shapes text for ligatures
and complex scripts. Use `-Dttf=true -Dharfbuzz=false` for basic text only.
Both libraries are compiled into SDL3_ttf. With TTF off, Zig skips all three.

After `SDL_Init`, open a font supplied by your app.

```zig
if (!sdl.TTF_Init()) return error.TextInitFailed;
defer sdl.TTF_Quit();
const font = sdl.TTF_OpenFont("font.ttf", 24) orelse return error.FontOpenFailed;
defer sdl.TTF_CloseFont(font);
```

## Build and ship

- `-Dlinkage=static` embeds SDL. With `-Dlinkage=dynamic`, ship `bin/SDL3.dll`
  beside the Windows executable (`lib/SDL3.lib` is for linking only). On macOS
  and Linux, ship `lib/` beside `bin/` with versioned libraries and symlinks.
  Include the SDL3_ttf shared library alongside SDL3 when text is enabled.
- `-Doptimize` applies to both SDL and the app. Choose `debug` (default),
  `safe`, `fast` or `small`. No separate SDL debug switch is needed.
- macOS needs the Apple SDK. Linux needs X11 headers, plus ALSA for audio
  and GL for OpenGL. See the [Ubuntu packages](.github/workflows/test.yml).
- `-Dtarget=x86_64-windows-gnu` uses Zig's bundled MinGW for cross-compilation.
  `-Dtarget=x86_64-windows-msvc` needs the Windows SDK and MSVC x64 headers
  and libraries from Visual Studio Build Tools (Desktop development with C++).

In this repo, run `mise install` and `mise run test` for a headless check.
See the [maintainer guide](tools/README.md) to update SDL or regenerate sources.
