// Start with the generated minimal configuration for the target.
#pragma once
#include <build_config/SDL_build_config.h>

// The Windows baseline is generated with MinGW. With the MSVC ABI, use
// SDL's fallbacks for missing CRT APIs and the optional WinRT header.
#if defined(SDL_PLATFORM_WINDOWS) && defined(_MSC_VER)
#undef HAVE_STRINGS_H
#undef HAVE_STRTOK_R
#undef HAVE_FOPEN64
#undef HAVE_FSEEKO
#undef HAVE_FSEEKO64
#undef HAVE_ITOA
#undef HAVE_ROAPI_H
#endif

#ifdef ZIG_SDL_AUDIO
#undef SDL_AUDIO_DISABLED
#if defined(SDL_PLATFORM_MACOS)
#define SDL_AUDIO_DRIVER_COREAUDIO 1
#elif defined(SDL_PLATFORM_WINDOWS)
#define SDL_AUDIO_DRIVER_WASAPI 1
#else
#define SDL_AUDIO_DRIVER_ALSA 1
#define SDL_AUDIO_DRIVER_ALSA_DYNAMIC "libasound.so.2"
#endif
#endif

#ifdef ZIG_SDL_INPUT
#undef SDL_HAPTIC_DISABLED
#undef SDL_HAPTIC_DUMMY
#undef SDL_JOYSTICK_DISABLED
#undef SDL_JOYSTICK_DUMMY
#define SDL_JOYSTICK_VIRTUAL 1
#if defined(SDL_PLATFORM_MACOS)
#define SDL_HAPTIC_IOKIT 1
#define SDL_JOYSTICK_IOKIT 1
#define SDL_JOYSTICK_MFI 1
#elif defined(SDL_PLATFORM_WINDOWS)
#define HAVE_XINPUT_H 1
#define SDL_HAPTIC_DINPUT 1
#define SDL_JOYSTICK_DINPUT 1
#define SDL_JOYSTICK_XINPUT 1
#else
#define SDL_HAPTIC_LINUX 1
#define SDL_JOYSTICK_LINUX 1
#endif
#endif

#ifdef ZIG_SDL_CAMERA
#undef SDL_CAMERA_DISABLED
#if defined(SDL_PLATFORM_MACOS)
#define SDL_CAMERA_DRIVER_COREMEDIA 1
#elif defined(SDL_PLATFORM_WINDOWS)
#define SDL_CAMERA_DRIVER_MEDIAFOUNDATION 1
#else
#define SDL_CAMERA_DRIVER_V4L2 1
#endif
#endif

#ifdef ZIG_SDL_GPU
#undef SDL_GPU_DISABLED
#define SDL_VIDEO_RENDER_GPU 1
#if defined(SDL_PLATFORM_MACOS)
#define SDL_GPU_METAL 1
#else
#define SDL_GPU_VULKAN 1
#define SDL_VIDEO_VULKAN 1
#endif
#endif

#ifdef ZIG_SDL_VULKAN
#define SDL_VIDEO_VULKAN 1
#define SDL_VIDEO_RENDER_VULKAN 1
#endif

#ifdef ZIG_SDL_OPENGL
#define SDL_VIDEO_OPENGL 1
#define SDL_VIDEO_RENDER_OGL 1
#if defined(SDL_PLATFORM_MACOS)
#define SDL_VIDEO_OPENGL_CGL 1
#elif defined(SDL_PLATFORM_WINDOWS)
#define SDL_VIDEO_OPENGL_WGL 1
#else
#define SDL_VIDEO_OPENGL_GLX 1
#endif
#endif
