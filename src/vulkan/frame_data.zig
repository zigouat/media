//! A video image owned by a codec's image pool, with a timeline semaphore that orders its GPU uses.
//!
//! Every user of a frame, the codec included, follows this contract:
//! - wait on `semaphoreWaitInfo` with the stages of your first access to the image;
//! - start the barrier before that access from the same stages, with no source access, and
//!   `layout` as the old layout;
//! - signal `semaphoreSignalInfo` with the stages of every access you made (`.all_commands` if unsure);
//! - call `markSubmitted` right after the submit;
//! - if the frame is shared between threads, hold `lock` from reading `layout` until `markSubmitted`.
//!   It covers the frame only: access to a `VkQueue` is still synchronized by the caller.
//!
//! A frame can then be released before your GPU work on it has finished.

const std = @import("std");
const vk = @import("vulkan");
const media = @import("../media.zig");

const FrameData = @This();

image: vk.Image,
format: vk.Format,
extent: vk.Extent2D,
layout: vk.ImageLayout,
sem: vk.Semaphore,
sem_value: u64,
mutex: std.Io.Mutex,

pub const unset: FrameData = .{
    .image = .null,
    .format = .undefined,
    .extent = .{ .width = 0, .height = 0 },
    .layout = .undefined,
    .sem = .null,
    .sem_value = 0,
    .mutex = .init,
};

pub fn lock(frame: *FrameData, io: std.Io) std.Io.Cancelable!void {
    return frame.mutex.lock(io);
}

pub fn unlock(frame: *FrameData, io: std.Io) void {
    frame.mutex.unlock(io);
}

pub fn semaphoreWaitInfo(frame: *const FrameData, stage_mask: vk.PipelineStageFlags2) vk.SemaphoreSubmitInfo {
    return .{
        .semaphore = frame.sem,
        .value = frame.sem_value,
        .stage_mask = stage_mask,
        .device_index = 0,
    };
}

pub fn semaphoreSignalInfo(frame: *const FrameData, stage_mask: vk.PipelineStageFlags2) vk.SemaphoreSubmitInfo {
    return .{
        .semaphore = frame.sem,
        .value = frame.sem_value + 1,
        .stage_mask = stage_mask,
        .device_index = 0,
    };
}

pub fn markSubmitted(frame: *FrameData, layout: vk.ImageLayout) void {
    frame.sem_value += 1;
    frame.layout = layout;
}
