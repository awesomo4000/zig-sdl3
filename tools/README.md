# Updating SDL3

Use this procedure when the pinned SDL release or the baseline options in
[gen_sdl_sources.py](gen_sdl_sources.py) change. A normal Zig build reads the
checked-in files. Consumers can change features, linkage and optimization
without running the generator.

The script has two jobs. First it prints CMake options for the minimal SDL
configuration. After CMake configures SDL, the script reads
`compile_commands.json` to group C, C++ and Objective-C files by compiler flags
and include paths. It also copies SDL's generated headers. Zig's
`addTranslateC` produces the bindings separately during the build.

## 1. Prepare the release

Start from a clean checkout. Run the commands from the repository root in
Bash. Use `mise install` and `mise exec -- bash` to get the pinned Zig on PATH.
You also need Python 3 (standard library only), CMake and Ninja.

Use the **SDL3 source tarball** attached to the [upstream release](https://github.com/libsdl-org/SDL/releases).
Substitute the new version below. The current version also works for a rehearsal.

```bash
version=3.4.22
url="https://github.com/libsdl-org/SDL/releases/download/release-$version/SDL3-$version.tar.gz"
hash=$(zig fetch "$url") && printf '%s\n%s\n' "$url" "$hash"
```

- In [build.zig.zon](../build.zig.zon), replace only `.dependencies.sdl.url` and
  `.hash` with the printed values. Keep `.lazy = true`. Zig's package hash
  differs from the archive SHA-256. The top-level version belongs to zig-sdl3.
- Run `zig build --fetch=all` to unpack the new tree under `zig-pkg/<hash>/`.
- Check `SDL_SO_VERSION` and `SDL_SO_VERSION_MAJOR` in the new SDL
  `CMakeLists.txt`. Update the shared-library version in
  [build.zig](../build.zig) accordingly. For SDL 3.4.22 this package uses
  `0.4.22`. If the ABI major changes, review the macOS install name and the
  runtime filenames in the package README too.

## 2. Regenerate one target at a time

Use a fresh staging directory per target. The platform argument selects
options and output paths. **The compiler determines which platform CMake
actually probes.** Use the same SDL pin on every machine.

| Target | Where to configure | Prerequisites |
| --- | --- | --- |
| `macos` | macOS | Apple Clang and macOS SDK |
| `linux` | Linux x86_64 | GCC, pkg-config and X11 headers. See the [CI packages](../.github/workflows/test.yml) for Ubuntu or Mint, including ALSA and GL for full tests. |
| `windows` | macOS with Bash | Zig targeting x86_64-windows-gnu. The block below creates temporary compiler wrappers. |

On a second machine, copy the updated manifest and generator into the same
checkout revision and run `zig build --fetch=all` there. Set `os` below and
run this block in Bash. It stages the script because the generator replaces
header directories relative to its own location before parsing all flags.

```bash
set -e
os=macos  # macos, linux or windows
hash=$(sed -n 's/^[[:space:]]*\.hash = "\([^"]*\)",/\1/p' build.zig.zon)
sdl="$(pwd -P)/zig-pkg/$hash"
test -f "$sdl/CMakeLists.txt"
work=$(mktemp -d /tmp/zig-sdl3-update.XXXXXXXX)
work=$(cd "$work" && pwd -P)
echo "$work"
mkdir "$work/tools"
cp tools/gen_sdl_sources.py "$work/tools/"
gen="$work/tools/gen_sdl_sources.py"
build="$work/build-$os"
extra=()
if [[ "$os" == windows ]]; then
  for tool in cc c++ ar ranlib rc; do
    case "$tool" in
      cc|c++) args="$tool -target x86_64-windows-gnu" ;;
      *) args="$tool" ;;
    esac
    printf '#!/bin/sh\nexec zig %s "$@"\n' "$args" > "$work/zig-$tool"
    chmod +x "$work/zig-$tool"
  done
  extra=(-DCMAKE_SYSTEM_NAME=Windows -DCMAKE_SYSTEM_PROCESSOR=x86_64
         -DCMAKE_C_COMPILER="$work/zig-cc" -DCMAKE_CXX_COMPILER="$work/zig-c++"
         -DCMAKE_AR="$work/zig-ar" -DCMAKE_RANLIB="$work/zig-ranlib"
         -DCMAKE_RC_COMPILER="$work/zig-rc")
fi
options=$(python3 "$gen" "$os" --cmake-options)
cmake -S "$sdl" -B "$build" -G Ninja -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_EXPORT_COMPILE_COMMANDS=ON $options "${extra[@]}"
python3 "$gen" "$os" "$sdl" "$build" > "$work/$os.zig"
zig fmt "$work/$os.zig"
grep -q '\.files = ' "$work/$os.zig"
```

The Windows baseline is shared between MinGW and MSVC. Keep the MSVC
header overrides in `src/SDL_build_config.h` and the C++ runtime choice in
`build.zig` under review when SDL changes its Windows drivers. Run the
[CI matrix](../.github/workflows/test.yml) for both Windows targets.

CMake only needs to configure. Release mode selects the header directory
the script reads. The generated groups omit linkage and debug macros so
`build.zig` can set them per consumer.

## 3. Review and copy the results

In the same shell, compare the staged files. A diff exit status of 1 means
there are changes to review.

```bash
diff -u "src/sdl_sources_$os.zig" "$work/$os.zig" || test $? -eq 1
diff -ru "vendor/sdl/$os" "$work/vendor/sdl/$os" || test $? -eq 1
```

Check the source paths, release macros, revision string, and platform
capabilities. Investigate unexpected changes in detected headers or drivers.
If a flag or include is unrecognized, inspect the corresponding command in
`$build/compile_commands.json`. Update the parser if needed and stage a new
copy. Keep machine-specific paths out of the generated files.

After review, copy the outputs for that target.

```bash
cp "$work/$os.zig" "src/sdl_sources_$os.zig"
cp -R "$work/vendor/sdl/$os/." "vendor/sdl/$os/"
git status --short
```

Review any obsolete files separately because copying preserves old files.
Bring back both the Zig list and the matching vendor directory from each
other machine. Repeat for all three targets when updating SDL.

## 4. Check the optional drivers and test

The generator covers the minimal build. Compare upstream's driver choices
and library dependencies against [src/SDL_build_config.h](../src/SDL_build_config.h)
and the extra sources, frameworks and libraries in `build.zig`. Pay special
attention to renamed files and new dependencies of optional features.

Run these checks on each platform. Use `xvfb-run -a zig build window` for a
virtual X11 display on Linux. The consumer commands use Bash or Git Bash.

```bash
zig fmt --check build.zig build.zig.zon src
mise run test
mise run test:full
mise run test:shared
mise run window
(
  cd test/consumer
  for linkage in static dynamic; do
    zig build --pkg-dir ../../zig-pkg -Dlinkage="$linkage" --prefix "zig-out/$linkage"
    ./zig-out/"$linkage"/bin/consumer
  done
)
```

The smoke tests check initialization and pixel readback. The installed
consumer checks that the linked SDL version matches the headers and that
optional audio and SDL_ttf initialize. Keep the static and dynamic install prefixes
separate because Windows uses `SDL3.lib` for both kinds of library.

Commit the pin, ABI version, generated files for all targets and any
generator or driver adjustments together. Leave the downloaded sources,
CMake output and temporary wrappers out of the commit.

## Updating the optional text libraries

Keep SDL_ttf, FreeType and HarfBuzz as separate lazy pins in `build.zig.zon`.
Use `zig fetch <archive-url>` to compute each new hash. The SDL_ttf source
archive omits the FreeType and HarfBuzz submodules. Zig builds those sources
directly into SDL3_ttf, using the same SDL headers as the app.

Check `src/ttf.zig` against SDL_ttf's CMake source list and shared library
version, FreeType's `BASE_SRCS` and HarfBuzz's `src/harfbuzz.cc`. FreeType uses
its portable file and debug implementations. No SDL source regeneration is
needed for text-only updates. Keep `src/sdl_ttf.h` as a single translation
unit so SDL and TTF functions share the same Zig types.

Run both full tests above and `zig build test -Dttf=true -Dharfbuzz=false`.
The fixture `src/smoke.ttf` is an original four-glyph font. At 32 pixels
per em the string `fi` advances 20 pixels with ligatures and 24 without.
The test checks both the width and a rendered stroke. To change the fixture,
edit `tools/gen_test_font.py` and run it with Python and fontTools 4.69.1.
Normal builds and tests use the checked-in font.
