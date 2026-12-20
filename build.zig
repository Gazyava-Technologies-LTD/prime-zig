const std = @import("std");

pub fn build(b: *std.Build) void {
    const primes = b.addModule("prime", .{
        .root_source_file = b.path("src/root.zig"),
        .target = b.standardTargetOptions(.{}),
        .optimize = b.standardOptimizeOption(.{}),
    });

    const tests = b.addTest(.{ .root_module = primes });
    const run_tests = b.addRunArtifact(tests);
    b.step("test", "Run the primality tests").dependOn(&run_tests.step);
}
