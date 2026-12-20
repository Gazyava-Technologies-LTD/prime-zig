const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const primes = b.addModule("prime", .{
        .root_source_file = b.path("src/root.zig"),
        .target = target,
        .optimize = b.standardOptimizeOption(.{}),
    });

    const tests = b.addTest(.{ .root_module = primes });
    const run_tests = b.addRunArtifact(tests);
    b.step("test", "Run the primality tests").dependOn(&run_tests.step);

    // Let this private copy inherit fast mode from the benchmark.
    const bench = b.addExecutable(.{
        .name = "prime-bench",
        .root_module = b.createModule(.{
            .root_source_file = b.path("examples/bench.zig"),
            .target = target,
            .optimize = .fast,
        }),
    });
    bench.root_module.addImport("prime", b.createModule(.{
        .root_source_file = b.path("src/root.zig"),
    }));
    b.step("bench", "Benchmark prime queries in fast mode").dependOn(&b.addRunArtifact(bench).step);
}
