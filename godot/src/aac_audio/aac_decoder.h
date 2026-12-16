#pragma once

#include <cstddef>
#include <cstdint>
#include <string>
#include <vector>

// Platform-neutral result of decoding an AAC-in-M4A buffer to PCM.
struct AacPcm {
    std::vector<int16_t> samples; // interleaved, signed 16-bit little-endian
    int sample_rate = 0;
    int channels = 0;
};

// Implemented per platform in backend_apple.cpp / backend_windows.cpp.
// Input is an in-memory .m4a (MP4 container with AAC). No temporary files.
// Returns true on success; on failure fills `error` with a human-readable reason.
bool aac_decode_m4a_platform(const uint8_t* data, size_t size, AacPcm& out, std::string& error);
