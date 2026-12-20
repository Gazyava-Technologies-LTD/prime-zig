const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const wasm = b.addExecutable(.{
        .name = "prime",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/bindings.zig"),
            .target = b.resolveTargetQuery(.{ .cpu_arch = .wasm32, .os_tag = .freestanding }),
            .optimize = .small,
        }),
    });
    wasm.entry = .disabled;
    wasm.rdynamic = true;
    const web = b.step("wasm", "Build the freestanding module and ES wrapper");
    web.dependOn(&b.addInstallFile(wasm.getEmittedBin(), "wasm/prime.wasm").step);
    web.dependOn(&b.addInstallFile(b.path("web/prime.mjs"), "wasm/prime.mjs").step);

    const lib = b.addLibrary(.{
        .name = "prime",
        .linkage = .static,
        .use_llvm = true,
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/bindings.zig"),
            .link_libc = true,
            .target = target,
            .optimize = optimize,
        }),
    });
    lib.bundle_compiler_rt = true;
    const c_lib = b.step("c-lib", "Install the static C library and header");
    c_lib.dependOn(&b.addInstallArtifact(lib, .{}).step);
    c_lib.dependOn(&b.addInstallHeaderFile(b.path("include/prime.h"), "prime.h").step);
    const c_test = b.addExecutable(.{
        .name = "c-test",
        .root_module = b.createModule(.{ .target = target, .optimize = optimize, .link_libc = true }),
    });
    c_test.root_module.addIncludePath(b.path("include"));
    c_test.root_module.addCSourceFile(.{ .file = b.path("examples/test.c"), .flags = &.{ "-std=c11", "-UNDEBUG" } });
    c_test.root_module.linkLibrary(lib);
    b.step("test-c", "Check the C ABI").dependOn(&b.addRunArtifact(c_test).step);

    const primes = b.addModule("prime", .{
        .root_source_file = b.path("src/root.zig"),
        .target = target,
        .optimize = optimize,
    });

    const tests = b.addTest(.{ .root_module = primes });
    const run_tests = b.addRunArtifact(tests);
    const test_step = b.step("test", "Run library and demo tests");
    test_step.dependOn(&run_tests.step);

    const api = b.addObject(.{ .name = "prime", .root_module = primes });
    const docs = b.addInstallDirectory(.{
        .source_dir = api.getEmittedDocs(),
        .install_dir = .prefix,
        .install_subdir = "docs",
    });
    b.step("docs", "Generate the API reference in zig-out/docs").dependOn(&docs.step);

    const demo = b.addExecutable(.{
        .name = "prime-demo",
        .root_module = b.createModule(.{
            .root_source_file = b.path("examples/demo.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });
    demo.root_module.addImport("prime", primes);
    const run_demo = b.addRunArtifact(demo);
    run_demo.addPassthruArgs();
    b.step("demo", "Show primes, twins or an Ulam spiral").dependOn(&run_demo.step);
    const demo_tests = b.addTest(.{ .root_module = demo.root_module });
    test_step.dependOn(&b.addRunArtifact(demo_tests).step);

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

    const check = b.step("check", "Type-check the tests, demo and benchmarks");
    check.dependOn(&tests.step);
    check.dependOn(&demo.step);
    check.dependOn(&bench.step);
}
