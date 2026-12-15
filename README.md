# zig-sdl3

A Zig 0.17.1 package for SDL 3.4.22 on macOS, Linux (X11) and Windows (MinGW or MSVC).
Import `sdl` to use the raw C API. The module links SDL3 automatically.
Static linking is the default. Zig fetches the pinned source release on first use.
Normal builds need neither CMake nor a system SDL installation.

## Use in a Zig project

### Install v0.1.1

This repository is private. Use a GitHub SSH key with read access.
Zig 0.17.1 does not support `git+ssh` URLs, so use Git to fetch the package
and Zig to build it. From the root of your Zig project's Git repository, run

```sh
git submodule add git@github.com:awesomo4000/zig-sdl3.git vendor/zig-sdl3
git -C vendor/zig-sdl3 checkout --detach v0.1.1
git add .gitmodules vendor/zig-sdl3
```

Add this entry inside `.dependencies` in your project's `build.zig.zon`.

```zig
.zig_sdl3 = .{ .path = "vendor/zig-sdl3" },
```

Commit the staged submodule pointer and `.gitmodules` along with your build
files. Git pins the exact package commit. The package pins the SDL source
archive by hash. On a fresh checkout, run `git submodule update --init`
before building. CI also needs read access to the private submodule.

To upgrade later, run `git -C vendor/zig-sdl3 fetch --tags`, check out the
new tag in the submodule, and commit the updated pointer in the parent project.
For local development with a sibling checkout, you can skip the submodule
and use `.path = "../zig-sdl3"` instead.

### Link SDL3

In `build.zig`, after creating `exe`, pass the app's target and optimization
mode to the dependency. This example uses static SDL with the default
features. See [the standalone consumer](test/consumer/build.zig) for a
complete build file.

```zig
const dep = b.dependency("zig_sdl3", .{
    .target = target,
    .optimize = optimize,
});
exe.root_module.addImport("sdl", dep.module("sdl"));
```

### Open a window

Use the module in `src/main.zig` and run `zig build` to build your app.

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

For a C consumer, link `dep.artifact("SDL3")` instead. It exports the SDL3 headers.

## Linkage and optimization

To switch linkage at the command line, replace the static build snippet
above with the following. This example also enables audio and gamepads.

```zig
const linkage = b.option(std.builtin.LinkMode, "sdl-linkage", "SDL linkage") orelse .static;
const dep = b.dependency("zig_sdl3", .{
    .target = target,
    .optimize = optimize,
    .linkage = linkage,
    .audio = true,
    .input = true,
});
exe.root_module.addImport("sdl", dep.module("sdl"));
if (linkage == .dynamic) b.installArtifact(dep.artifact("SDL3"));
```

Use `b.installArtifact(exe)` in your project for both modes. Run
`zig build -Dsdl-linkage=dynamic` to install the shared library with the app.
For an always-shared build, use `.linkage = .dynamic` and install the SDL3
artifact unconditionally.

| Platform | Static archive | Shared runtime relative to the install prefix |
| --- | --- | --- |
| macOS | `lib/libSDL3.a` | `lib/libSDL3.0.dylib` |
| Linux | `lib/libSDL3.a` | `lib/libSDL3.so.0` |
| Windows | `lib/SDL3.lib` | `bin/SDL3.dll` |

For dynamic builds, ship the executable and runtime together. On Unix keep
the versioned file and its symlinks in `lib/` next to `bin/`. The Zig module
uses `@loader_path/../lib` on macOS and `$ORIGIN/../lib` on Linux. Run the
installed executable for this layout. If you run directly from Zig's cache
with `b.addRunArtifact`, add the library directory to that run's environment
or use a test-only rpath as in this package's smoke test. Windows uses
`lib/SDL3.lib` as an import library for a dynamic build. Only the DLL is
needed at runtime. Use separate prefixes when keeping both Windows builds.

Use `const optimize = b.standardOptimizeOption(.{});` in the app and pass
`.optimize = optimize` to both the app and SDL. Zig 0.17.1 accepts `.debug`,
`.safe`, `.fast` and `.small`. Set `.optimize = .fast` on the dependency
to optimize SDL independently. Debug defines `_DEBUG` for SDL's C sources.
The three optimized modes define `NDEBUG`. SDL chooses its own assertion
level and Zig controls sanitizer defaults.

## Windows targets

Pass your application's `target` through to SDL as shown above. The target
selects the Windows ABI automatically for both static and dynamic builds.

| Target | Build requirements |
| --- | --- |
| `x86_64-windows-gnu` | Zig's bundled MinGW headers and libraries. Supports cross-compiling from macOS or Linux. |
| `x86_64-windows-msvc` | Windows SDK and MSVC x64 headers and libraries. Install the Desktop development with C++ workload in Visual Studio Build Tools. |

Zig compiles and links both variants. Use the same ABI for SDL and your app.
For example, to build the shared version on Windows with the linkage option above, run

```sh
zig build -Dtarget=x86_64-windows-msvc -Dsdl-linkage=dynamic
```

## Feature options

The default includes windows, events, keyboard, mouse, clipboard, software
rendering, dummy video, Metal rendering on macOS and D3D11 rendering on Windows.
All additional options default to false.

| Zig dependency option | macOS | Linux | Windows |
| --- | --- | --- | --- |
| `.audio` | Core Audio | ALSA | WASAPI |
| `.input` (joysticks, gamepads and haptics) | IOKit, MFi, ForceFeedback | Linux input and force feedback | XInput, DirectInput |
| `.gpu` (SDL GPU and GPU renderer) | Metal | Vulkan | Vulkan |
| `.camera` | Core Media | V4L2 | Media Foundation |
| `.opengl` | CGL | GLX | WGL |
| `.vulkan` (Vulkan video and renderer) | Vulkan loader | Vulkan loader | Vulkan loader |

Linux builds need X11 development headers, plus ALSA headers for audio and
GL headers for OpenGL. See the CI workflow for Ubuntu packages. macOS builds
need the Apple SDK. GPU and camera availability depends on drivers and hardware.
SDL_ttf and SDL_image are separate libraries outside this package.

## Build and test

```sh
mise install
mise run build
mise run test
mise run test:full
mise run test:shared
mise exec -- zig build -Dlinkage=dynamic -Doptimize=fast -Daudio=true
mise run window
mise exec -- zig build check -Dtarget=x86_64-windows-gnu -Daudio=true
```

`build` installs the selected library and headers into `zig-out`. The headless tests
clear a dummy window and read back a pixel. `window` uses the native video
driver and needs a display. `check` links the test without running it.

## Update SDL

Follow the [maintainer guide](tools/README.md) when upgrading SDL or changing
the baseline configuration. It covers the release pin, regeneration for all
three targets, optional drivers, and validation of installed libraries.
Only maintainers regenerating files need Python, CMake and Ninja. Changing
feature switches, linkage or optimization uses the checked-in files.
