const sdl = @import("sdl");

pub fn main() !void {
    if (sdl.SDL_GetVersion() != sdl.SDL_VERSION) return error.WrongSdlVersion;
    if (!sdl.SDL_SetHint(sdl.SDL_HINT_AUDIO_DRIVER, "dummy")) return error.HintFailed;
    if (!sdl.SDL_Init(sdl.SDL_INIT_AUDIO)) return error.AudioInitFailed;
    defer sdl.SDL_Quit();
    if (!sdl.TTF_Init()) return error.TextInitFailed;
    defer sdl.TTF_Quit();
    if (sdl.TTF_Version() != sdl.SDL_TTF_VERSION) return error.WrongTtfVersion;
}
