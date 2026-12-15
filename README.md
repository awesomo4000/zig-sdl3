# zig-sdl3

**Requires Zig 0.17.1.** Import `sdl` for the raw SDL 3.4.22 C API.
Zig downloads the pinned SDL source on first use and links it automatically.
You don't need system SDL, Python or CMake. SDL_image and SDL_ttf are separate.

## Add v0.1.1 to a Zig project

From your project's Git root, use a GitHub SSH key with read access to this private repo.

```sh
mise use zig@0.17.1
git submodule add git@github.com:awesomo4000/zig-sdl3.git vendor/zig-sdl3
git -C vendor/zig-sdl3 checkout --detach v0.1.1
git add .gitmodules vendor/zig-sdl3
```

Commit the submodule pointer with your build files. On fresh clones and in CI,
run `git submodule update --init` with the same read access.

Add this entry to `.dependencies` in `build.zig.zon`.

```zig
.zig_sdl3 = .{ .path = "vendor/zig-sdl3" },
```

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
    const dep = b.dependency("zig_sdl3", .{
        .target = target,
        .optimize = optimize,
        .linkage = linkage,
        .audio = b.option(bool, "audio", "Audio") orelse false,
        .input = b.option(bool, "input", "Controllers and haptics") orelse false,
        .gpu = b.option(bool, "gpu", "SDL GPU") orelse false,
        .camera = b.option(bool, "camera", "Camera capture") orelse false,
        .opengl = b.option(bool, "opengl", "OpenGL") orelse false,
        .vulkan = b.option(bool, "vulkan", "Vulkan") orelse false,
    });
    exe.root_module.addImport("sdl", dep.module("sdl"));
    if (linkage == .dynamic) b.installArtifact(dep.artifact("SDL3"));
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

## Build and ship

- `-Dlinkage=static` embeds SDL. With `-Dlinkage=dynamic`, ship `bin/SDL3.dll`
  beside the Windows executable (`lib/SDL3.lib` is for linking only). On macOS
  and Linux, ship `lib/` beside `bin/` with the versioned library and symlinks.
- `-Doptimize` applies to both SDL and the app. Choose `debug` (default),
  `safe`, `fast` or `small`. No separate SDL debug switch is needed.
- macOS needs the Apple SDK. Linux needs X11 headers, plus ALSA for audio
  and GL for OpenGL. See the [Ubuntu packages](.github/workflows/test.yml).
- `-Dtarget=x86_64-windows-gnu` uses Zig's bundled MinGW for cross-compilation.
  `-Dtarget=x86_64-windows-msvc` needs the Windows SDK and MSVC x64 headers
  and libraries from Visual Studio Build Tools (Desktop development with C++).

In this repo, run `mise install` and `mise run test` for a headless check.
See the [maintainer guide](tools/README.md) to update SDL or regenerate sources.
