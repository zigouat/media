const std = @import("std");

pub fn build(b: *std.Build) !void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const vulkan_option = b.option(bool, "vulkan", "Enable Vulkan support") orelse false;
    const options = b.addOptions();
    options.addOption(bool, "vulkan", vulkan_option);

    const mod = b.addModule("media", .{
        .root_source_file = b.path("src/media.zig"),
        .target = target,
        .optimize = optimize,
    });

    mod.addOptions("build_options", options);

    if (vulkan_option) {
        const vk_headers = try b.dependencyLazy("vulkan_headers", .{ .target = target, .optimize = optimize });
        const vk = try b.dependencyLazy("vulkan", .{
            .registry = vk_headers.path("registry/vk.xml"),
            .video = vk_headers.path("registry/video.xml"),
        });

        mod.addImport("vulkan", vk.module("vulkan-zig"));
    }

    {
        const test_filter = b.option(
            []const []const u8,
            "test-filter",
            "Skip tests that do not match any filter",
        ) orelse &[0][]const u8{};

        const media_tests = b.addTest(.{
            .root_module = mod,
            .filters = test_filter,
        });
        const run_media_tests = b.addRunArtifact(media_tests);
        const test_step = b.step("test", "Run tests");
        test_step.dependOn(&run_media_tests.step);
    }

    if (b.isRoot()) {
        const zbench_dep = try b.dependencyLazy("zbench", .{
            .target = target,
            .optimize = .ReleaseFast,
        });
        const zbench_mod = zbench_dep.module("zbench");
        const bench_media_mod = b.createModule(.{
            .root_source_file = b.path("src/media.zig"),
            .target = target,
            .optimize = .ReleaseFast,
        });
        bench_media_mod.addOptions("build_options", options);

        const bench_step = b.step("bench", "Run all benchmarks");

        const benches = .{
            .{ .name = "h264_sps", .src = "bench/h264_sps.zig" },
            .{ .name = "h264_pps", .src = "bench/h264_pps.zig" },
            .{ .name = "h264_slice", .src = "bench/h264_slice.zig" },
            .{ .name = "exp_golomb", .src = "bench/exp_golomb.zig" },
            .{ .name = "packet_alloc", .src = "bench/packet_alloc.zig" },
            .{ .name = "broadcast_channel", .src = "bench/broadcast_channel.zig" },
            .{ .name = "nal_iterator", .src = "bench/nal_iterator.zig" },
        };

        inline for (benches) |bench| {
            const bench_exe = b.addExecutable(.{
                .name = bench.name,
                .root_module = b.createModule(.{
                    .root_source_file = b.path(bench.src),
                    .target = target,
                    .optimize = .ReleaseFast,
                    .imports = &.{
                        .{ .name = "media", .module = bench_media_mod },
                        .{ .name = "zbench", .module = zbench_mod },
                    },
                }),
            });

            const run = b.addRunArtifact(bench_exe);
            run.addPassthruArgs();
            const single_step = b.step("bench-" ++ bench.name, "Run " ++ bench.name ++ " benchmark");
            single_step.dependOn(&run.step);
            bench_step.dependOn(&run.step);
        }
    }

    {
        const exe = b.addExecutable(.{
            .name = "media",
            .root_module = b.createModule(.{
                .root_source_file = b.path("src/main.zig"),
                .target = target,
                .optimize = optimize,
                .imports = &.{
                    .{ .name = "media", .module = mod },
                },
            }),
        });

        b.installArtifact(exe);

        const run_step = b.step("run", "Run the app");

        const run_cmd = b.addRunArtifact(exe);
        run_step.dependOn(&run_cmd.step);

        run_cmd.step.dependOn(b.getInstallStep());
        run_cmd.addPassthruArgs();
    }
}
