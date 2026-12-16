#if defined(__APPLE__)

#include <AudioToolbox/AudioToolbox.h>

#include <algorithm>
#include <string>
#include <vector>

#include "aac_decoder.h"

namespace {

// Memory cursor handed to the AudioFile callbacks: the .m4a never touches disk.
struct MemoryFile {
    const uint8_t* data;
    size_t size;
};

OSStatus memoryRead(void* clientData, SInt64 position, UInt32 requestCount, void* buffer, UInt32* actualCount) {
    const MemoryFile* file = static_cast<const MemoryFile*>(clientData);
    if (position < 0 || static_cast<size_t>(position) >= file->size) {
        *actualCount = 0;
        return noErr;
    }
    size_t available = file->size - static_cast<size_t>(position);
    size_t count = std::min<size_t>(requestCount, available);
    std::copy_n(file->data + position, count, static_cast<uint8_t*>(buffer));
    *actualCount = static_cast<UInt32>(count);
    return noErr;
}

SInt64 memoryGetSize(void* clientData) {
    return static_cast<SInt64>(static_cast<const MemoryFile*>(clientData)->size);
}

bool fail(std::string& error, const char* step, OSStatus status) {
    error = std::string(step) + " failed (OSStatus " + std::to_string(static_cast<long>(status)) + ")";
    return false;
}

constexpr UInt32 kFramesPerChunk = 4096;

} // namespace

bool aac_decode_m4a_platform(const uint8_t* data, size_t size, AacPcm& out, std::string& error) {
    out.samples.clear();
    out.sample_rate = 0;
    out.channels = 0;

    MemoryFile file{data, size};
    AudioFileID audioFile = nullptr;
    OSStatus status = AudioFileOpenWithCallbacks(&file, memoryRead, nullptr, memoryGetSize, nullptr,
                                                 kAudioFileM4AType, &audioFile);
    if (status != noErr) {
        return fail(error, "AudioFileOpenWithCallbacks (not a readable M4A/AAC container?)", status);
    }

    ExtAudioFileRef extFile = nullptr;
    status = ExtAudioFileWrapAudioFileID(audioFile, false, &extFile);
    if (status != noErr) {
        AudioFileClose(audioFile);
        return fail(error, "ExtAudioFileWrapAudioFileID", status);
    }

    auto cleanup = [&]() {
        ExtAudioFileDispose(extFile);
        AudioFileClose(audioFile);
    };

    AudioStreamBasicDescription source{};
    UInt32 propertySize = sizeof(source);
    status = ExtAudioFileGetProperty(extFile, kExtAudioFileProperty_FileDataFormat, &propertySize, &source);
    if (status != noErr) {
        cleanup();
        return fail(error, "ExtAudioFileGetProperty(FileDataFormat)", status);
    }
    if (source.mChannelsPerFrame == 0 || source.mSampleRate <= 0) {
        cleanup();
        error = "source has no audio channels or sample rate";
        return false;
    }

    // Ask the OS codec for interleaved signed 16-bit PCM at the source rate and channel count.
    const UInt32 channels = source.mChannelsPerFrame;
    AudioStreamBasicDescription client{};
    client.mSampleRate = source.mSampleRate;
    client.mFormatID = kAudioFormatLinearPCM;
    client.mFormatFlags = kAudioFormatFlagIsSignedInteger | kAudioFormatFlagIsPacked;
    client.mChannelsPerFrame = channels;
    client.mBitsPerChannel = 16;
    client.mBytesPerFrame = channels * sizeof(int16_t);
    client.mFramesPerPacket = 1;
    client.mBytesPerPacket = client.mBytesPerFrame;

    status = ExtAudioFileSetProperty(extFile, kExtAudioFileProperty_ClientDataFormat, sizeof(client), &client);
    if (status != noErr) {
        cleanup();
        return fail(error, "ExtAudioFileSetProperty(ClientDataFormat)", status);
    }

    std::vector<int16_t> chunk(static_cast<size_t>(kFramesPerChunk) * channels);
    for (;;) {
        UInt32 frames = kFramesPerChunk;
        AudioBufferList buffers{};
        buffers.mNumberBuffers = 1;
        buffers.mBuffers[0].mNumberChannels = channels;
        buffers.mBuffers[0].mDataByteSize = static_cast<UInt32>(chunk.size() * sizeof(int16_t));
        buffers.mBuffers[0].mData = chunk.data();

        status = ExtAudioFileRead(extFile, &frames, &buffers);
        if (status != noErr) {
            cleanup();
            out.samples.clear();
            return fail(error, "ExtAudioFileRead", status);
        }
        if (frames == 0) {
            break;
        }
        const size_t count = static_cast<size_t>(frames) * channels;
        out.samples.insert(out.samples.end(), chunk.begin(), chunk.begin() + static_cast<std::ptrdiff_t>(count));
    }

    cleanup();

    if (out.samples.empty()) {
        error = "decoded zero audio frames";
        return false;
    }

    out.sample_rate = static_cast<int>(source.mSampleRate);
    out.channels = static_cast<int>(channels);
    return true;
}

#endif // defined(__APPLE__)
