# Media

Common media data structures and utilities used by most of the media-related libraries, in particular:

* Codec utilities:
  * H264: NAL unit iterator, SPS/PPS/slice header parsing, POC decoding, DPB management, AVC decoder configuration record.
  * VP8.
* Bit reader (Exp-Golomb, fixed-width fields).
* Packet, Video Frame and Stream definitions.
* Pixel formats.
* V4L2 ioctl bindings.
* Buffer pool allocator and broadcast (fan-out) channel.

## Supported Zig Version

Zig 0.17.1
