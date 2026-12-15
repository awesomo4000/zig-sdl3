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
    if (!sdl.SDL_RenderPresent(renderer)) return failure();
}
