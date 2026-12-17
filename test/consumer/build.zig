const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const linkage = b.option(std.builtin.LinkMode, "linkage", "SDL linkage") orelse .static;
    const dep = b.dependency("zig_sdl3", .{
        .target = target,
        .optimize = optimize,
        .linkage = linkage,
        .audio = true,
        .ttf = true,
    });
    const exe = b.addExecutable(.{
        .name = "consumer",
        .root_module = b.createModule(.{
            .root_source_file = b.path("main.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });
    exe.root_module.addImport("sdl", dep.module("sdl"));
    if (linkage == .dynamic) {
        b.installArtifact(dep.artifact("SDL3"));
        b.installArtifact(dep.artifact("SDL3_ttf"));
    }
    b.installArtifact(exe);
}
