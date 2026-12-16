#if defined(_WIN32)

#include "aac_decoder.h"

#define WIN32_LEAN_AND_MEAN
#ifndef NOMINMAX
#define NOMINMAX
#endif

#include <windows.h>
#include <objbase.h>
#include <shlwapi.h>
#include <mfapi.h>
#include <mferror.h>
#include <mfidl.h>
#include <mfreadwrite.h>

#if defined(__MINGW32__)
// mingw-w64 ships no <mfplat.h>: MFCreateMFByteStreamOnStream is exported by
// mfplat.dll (linked with -lmfplat) but never declared. The Windows SDK header
// <mfidl.h> covers the MSVC builds.
extern "C" HRESULT WINAPI MFCreateMFByteStreamOnStream(IStream *pStream, IMFByteStream **ppByteStream);
#endif

#include <climits>
#include <cstdio>
#include <cstring>

namespace {

// Hard ceiling on the decoded PCM buffer: card previews are ~30 s (≈5 MB), while
// a 32 MB input could expand to hundreds of megabytes. godot-cpp compiles with
// -fno-exceptions, so a failed allocation would abort the game outright —
// rejecting a hostile input with an error keeps that case unreachable.
constexpr size_t kMaxPcmBytes = 64u * 1024u * 1024u;

// Minimal COM smart pointer: releases on destruction, never AddRefs on adoption.
template <typename T>
class ComPtr {
public:
    ComPtr() = default;
    ~ComPtr() { reset(); }
    ComPtr(const ComPtr&) = delete;
    ComPtr& operator=(const ComPtr&) = delete;

    T* get() const { return ptr_; }
    T* operator->() const { return ptr_; }

    // Output-parameter form: receives a new reference owned by this ComPtr.
    T** put() {
        reset();
        return &ptr_;
    }

    // Takes ownership of an already-referenced pointer.
    void attach(T* p) {
        reset();
        ptr_ = p;
    }

    void reset() {
        if (ptr_) {
            ptr_->Release();
            ptr_ = nullptr;
        }
    }

private:
    T* ptr_ = nullptr;
};

// Balances CoInitializeEx only when this call actually incremented the COM
// apartment count. RPC_E_CHANGED_MODE means the thread is already initialised
// in another mode (e.g. Godot's STA main thread); COM is usable then, so we
// must not uninitialise it.
struct CoScope {
    bool owned = false;
    ~CoScope() {
        if (owned) {
            CoUninitialize();
        }
    }
};

// Balances MFStartup with MFShutdown.
struct MfScope {
    bool owned = false;
    ~MfScope() {
        if (owned) {
            MFShutdown();
        }
    }
};

bool failWith(std::string& error, const char* what, HRESULT hr) {
    char buf[192];
    std::snprintf(buf, sizeof(buf), "%s (HRESULT 0x%08lX)", what, static_cast<unsigned long>(hr));
    error = buf;
    return false;
}

// Reads the current output format of the first audio stream.
bool readCurrentFormat(IMFSourceReader* reader, int& sampleRate, int& channels, std::string& error) {
    ComPtr<IMFMediaType> type;
    HRESULT hr = reader->GetCurrentMediaType(MF_SOURCE_READER_FIRST_AUDIO_STREAM, type.put());
    if (FAILED(hr)) {
        return failWith(error, "GetCurrentMediaType failed", hr);
    }

    UINT32 rate = 0;
    UINT32 channelCount = 0;
    UINT32 bits = 0;
    hr = type->GetUINT32(MF_MT_AUDIO_SAMPLES_PER_SECOND, &rate);
    if (FAILED(hr)) {
        return failWith(error, "missing audio sample rate", hr);
    }
    hr = type->GetUINT32(MF_MT_AUDIO_NUM_CHANNELS, &channelCount);
    if (FAILED(hr)) {
        return failWith(error, "missing audio channel count", hr);
    }
    hr = type->GetUINT32(MF_MT_AUDIO_BITS_PER_SAMPLE, &bits);
    if (FAILED(hr) || bits != 16) {
        error = "decoder did not produce 16-bit PCM";
        return false;
    }
    if (rate == 0 || channelCount == 0) {
        error = "decoder reported an empty audio format";
        return false;
    }

    sampleRate = static_cast<int>(rate);
    channels = static_cast<int>(channelCount);
    return true;
}

// Appends one decoded buffer, refusing anything that would push the PCM past
// the ceiling. Returns false when the input is rejected.
bool appendInt16(std::vector<int16_t>& dst, const BYTE* bytes, size_t byteCount) {
    const size_t count = byteCount / sizeof(int16_t);
    const size_t oldSize = dst.size();
    const size_t newSize = oldSize + count;
    if (newSize < oldSize || newSize * sizeof(int16_t) > kMaxPcmBytes) {
        return false;
    }
    dst.resize(newSize);
    std::memcpy(dst.data() + oldSize, bytes, count * sizeof(int16_t));
    return true;
}

bool decodeWithSourceReader(const uint8_t* data, size_t size, AacPcm& out, std::string& error) {
    if (size > static_cast<size_t>(UINT_MAX)) {
        error = "input is too large for an in-memory stream";
        return false;
    }

    // SHCreateMemStream copies the buffer, so the caller's memory is not
    // referenced after this function returns.
    ComPtr<IStream> stream;
    stream.attach(SHCreateMemStream(data, static_cast<UINT>(size)));
    if (!stream.get()) {
        error = "SHCreateMemStream failed";
        return false;
    }

    ComPtr<IMFByteStream> byteStream;
    HRESULT hr = MFCreateMFByteStreamOnStream(stream.get(), byteStream.put());
    if (FAILED(hr)) {
        return failWith(error, "MFCreateMFByteStreamOnStream failed", hr);
    }

    // Passing no attributes keeps the reader defaults, including
    // MF_SOURCE_READER_ENABLE_ADVANCED_VIDEO_PROCESSING = FALSE.
    ComPtr<IMFSourceReader> reader;
    hr = MFCreateSourceReaderFromByteStream(byteStream.get(), nullptr, reader.put());
    if (FAILED(hr)) {
        return failWith(error, "input is not a readable MP4/M4A container", hr);
    }

    hr = reader->SetStreamSelection(MF_SOURCE_READER_ALL_STREAMS, FALSE);
    if (SUCCEEDED(hr)) {
        hr = reader->SetStreamSelection(MF_SOURCE_READER_FIRST_AUDIO_STREAM, TRUE);
    }
    if (FAILED(hr)) {
        return failWith(error, "no audio stream found in input", hr);
    }

    // The reader inserts the AAC decoder MFT automatically when the requested
    // output is uncompressed PCM.
    ComPtr<IMFMediaType> pcmType;
    hr = MFCreateMediaType(pcmType.put());
    if (FAILED(hr)) {
        return failWith(error, "MFCreateMediaType failed", hr);
    }
    hr = pcmType->SetGUID(MF_MT_MAJOR_TYPE, MFMediaType_Audio);
    if (SUCCEEDED(hr)) {
        hr = pcmType->SetGUID(MF_MT_SUBTYPE, MFAudioFormat_PCM);
    }
    if (SUCCEEDED(hr)) {
        hr = pcmType->SetUINT32(MF_MT_AUDIO_BITS_PER_SAMPLE, 16);
    }
    if (SUCCEEDED(hr)) {
        hr = reader->SetCurrentMediaType(MF_SOURCE_READER_FIRST_AUDIO_STREAM, nullptr, pcmType.get());
    }
    if (FAILED(hr)) {
        return failWith(error, "AAC decoder does not accept this stream", hr);
    }

    if (!readCurrentFormat(reader.get(), out.sample_rate, out.channels, error)) {
        return false;
    }

    for (;;) {
        DWORD flags = 0;
        ComPtr<IMFSample> sample;
        hr = reader->ReadSample(MF_SOURCE_READER_FIRST_AUDIO_STREAM, 0, nullptr, &flags, nullptr, sample.put());
        if (FAILED(hr)) {
            return failWith(error, "ReadSample failed", hr);
        }
        if (flags & MF_SOURCE_READERF_ERROR) {
            error = "AAC decoder reported a read error";
            return false;
        }
        if (flags & MF_SOURCE_READERF_CURRENTMEDIATYPECHANGED) {
            // Only a format change would make the flat PCM buffer ambiguous.
            int rate = 0;
            int channelCount = 0;
            if (!readCurrentFormat(reader.get(), rate, channelCount, error)) {
                return false;
            }
            if (rate != out.sample_rate || channelCount != out.channels) {
                error = "audio format changed mid-stream (unsupported)";
                return false;
            }
        }

        if (sample.get()) {
            ComPtr<IMFMediaBuffer> buffer;
            hr = sample->ConvertToContiguousBuffer(buffer.put());
            if (FAILED(hr)) {
                return failWith(error, "ConvertToContiguousBuffer failed", hr);
            }

            BYTE* bytes = nullptr;
            DWORD length = 0;
            hr = buffer->Lock(&bytes, nullptr, &length);
            if (FAILED(hr)) {
                return failWith(error, "IMFMediaBuffer::Lock failed", hr);
            }
            const bool appended = appendInt16(out.samples, bytes, length);
            buffer->Unlock();
            if (!appended) {
                error = "decoded audio exceeds the size limit";
                return false;
            }
        }

        if (flags & MF_SOURCE_READERF_ENDOFSTREAM) {
            break;
        }
    }

    if (out.samples.empty()) {
        error = "input decoded to zero audio samples";
        return false;
    }
    return true;
}

} // namespace

bool aac_decode_m4a_platform(const uint8_t* data, size_t size, AacPcm& out, std::string& error) {
    out.samples.clear();
    out.sample_rate = 0;
    out.channels = 0;

    if (!data || size == 0) {
        error = "empty input";
        return false;
    }

    // Declared before any MF/COM object so they are destroyed last.
    CoScope com;
    const HRESULT comHr = CoInitializeEx(nullptr, COINIT_MULTITHREADED);
    if (comHr == RPC_E_CHANGED_MODE) {
        com.owned = false;
    } else if (SUCCEEDED(comHr)) {
        com.owned = true;
    } else {
        return failWith(error, "CoInitializeEx failed", comHr);
    }

    MfScope mf;
    const HRESULT mfHr = MFStartup(MF_VERSION, MFSTARTUP_FULL);
    if (FAILED(mfHr)) {
        return failWith(error, "MFStartup failed", mfHr);
    }
    mf.owned = true;

    // No try/catch here on purpose: godot-cpp builds this extension with
    // -fno-exceptions, like Godot itself. decodeWithSourceReader reports every
    // failure through `error` and bounds its allocations with kMaxPcmBytes.
    if (!decodeWithSourceReader(data, size, out, error)) {
        out.samples.clear();
        out.sample_rate = 0;
        out.channels = 0;
        return false;
    }
    return true;
}

#endif // defined(_WIN32)
