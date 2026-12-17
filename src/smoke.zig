const std = @import("std");
const sdl = @import("sdl");
const features = @import("features");

fn failure() error{SdlFailure} {
    std.debug.print("SDL failed: {s}\n", .{sdl.SDL_GetError()});
    return error.SdlFailure;
}

pub fn main() !void {
    var flags: sdl.SDL_InitFlags = sdl.SDL_INIT_VIDEO;
    if (features.audio) flags |= sdl.SDL_INIT_AUDIO;
    if (features.input) flags |= sdl.SDL_INIT_GAMEPAD | sdl.SDL_INIT_HAPTIC;
    if (!sdl.SDL_Init(flags)) return failure();
    defer sdl.SDL_Quit();
    if (features.gpu and sdl.SDL_GetNumGPUDrivers() == 0) return error.NoGpuBackend;
    if (features.camera and sdl.SDL_GetNumCameraDrivers() == 0) return error.NoCameraBackend;
    const window = sdl.SDL_CreateWindow("SDL3 readback", 128, 128, 0) orelse return failure();
    defer sdl.SDL_DestroyWindow(window);
    const renderer = sdl.SDL_CreateRenderer(window, null) orelse return failure();
    defer sdl.SDL_DestroyRenderer(renderer);
    if (!sdl.SDL_SetRenderDrawColor(renderer, 20, 100, 200, 255) or !sdl.SDL_RenderClear(renderer)) return failure();
    const surface = sdl.SDL_RenderReadPixels(renderer, null) orelse return failure();
    defer sdl.SDL_DestroySurface(surface);
    var rgb: [3]u8 = undefined;
    if (!sdl.SDL_ReadSurfacePixel(surface, 1, 1, &rgb[0], &rgb[1], &rgb[2], null)) return failure();
    if (!std.mem.eql(u8, &rgb, &.{ 20, 100, 200 })) return error.PixelMismatch;
    if (features.ttf) try checkText(renderer);
    if (!sdl.SDL_RenderPresent(renderer)) return failure();
}

fn checkText(renderer: *sdl.SDL_Renderer) !void {
    if (!sdl.TTF_Init()) return failure();
    defer sdl.TTF_Quit();
    const data = @embedFile("smoke.ttf");
    const stream = sdl.SDL_IOFromConstMem(data.ptr, data.len) orelse return failure();
    const font = sdl.TTF_OpenFontIO(stream, true, 32) orelse return failure();
    defer sdl.TTF_CloseFont(font);

    // The fixture substitutes one five-cell ligature for two glyphs (six cells).
    var w: c_int = 0;
    var h: c_int = 0;
    if (!sdl.TTF_GetStringSize(font, "fi", 0, &w, &h)) return failure();
    if (w != (if (features.harfbuzz) @as(c_int, 20) else 24) or h <= 0) {
        std.debug.print("unexpected fi dimensions: {d}x{d}\n", .{ w, h });
        return error.ShapingFailed;
    }
    const glyphs = sdl.TTF_RenderText_Blended(font, "fi", 0, .{ .r = 255, .g = 255, .b = 255, .a = 255 }) orelse return failure();
    defer sdl.SDL_DestroySurface(glyphs);
    const texture = sdl.SDL_CreateTextureFromSurface(renderer, glyphs) orelse return failure();
    defer sdl.SDL_DestroyTexture(texture);
    const dst: sdl.SDL_FRect = .{ .x = 0, .y = 0, .w = @floatFromInt(w), .h = @floatFromInt(h) };
    if (!sdl.SDL_RenderTexture(renderer, texture, null, &dst)) return failure();
    const pixels = sdl.SDL_RenderReadPixels(renderer, null) orelse return failure();
    defer sdl.SDL_DestroySurface(pixels);
    var red: u8 = 0;
    // Inside the vertical stroke of the f, over the blue background.
    if (!sdl.SDL_ReadSurfacePixel(pixels, 6, 18, &red, null, null, null)) return failure();
    if (red != 255) return error.MissingText;
}
