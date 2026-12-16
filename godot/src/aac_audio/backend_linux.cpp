#if defined(__linux__)

extern "C" {
#include <libavcodec/avcodec.h>
#include <libavformat/avformat.h>
#include <libavutil/channel_layout.h>
#include <libavutil/error.h>
#include <libavutil/mem.h>
#include <libswresample/swresample.h>
}

#include <algorithm>
#include <cstdint>
#include <cstring>
#include <string>
#include <vector>

#include "aac_decoder.h"

namespace {

struct MemoryBuffer {
    const uint8_t* data = nullptr;
    size_t size = 0;
    size_t pos = 0;
};

int memReadPacket(void* opaque, uint8_t* buf, int bufSize) {
    auto* mem = static_cast<MemoryBuffer*>(opaque);
    if (mem->pos >= mem->size) {
        return AVERROR_EOF;
    }
    const size_t remaining = mem->size - mem->pos;
    const size_t toRead = std::min<size_t>(static_cast<size_t>(bufSize), remaining);
    std::memcpy(buf, mem->data + mem->pos, toRead);
    mem->pos += toRead;
    return static_cast<int>(toRead);
}

int64_t memSeek(void* opaque, int64_t offset, int whence) {
    auto* mem = static_cast<MemoryBuffer*>(opaque);
    if (whence == AVSEEK_SIZE) {
        return static_cast<int64_t>(mem->size);
    }

    int64_t next = 0;
    switch (whence & ~AVSEEK_FORCE) {
        case SEEK_SET:
            next = offset;
            break;
        case SEEK_CUR:
            next = static_cast<int64_t>(mem->pos) + offset;
            break;
        case SEEK_END:
            next = static_cast<int64_t>(mem->size) + offset;
            break;
        default:
            return -1;
    }

    if (next < 0 || static_cast<size_t>(next) > mem->size) {
        return -1;
    }
    mem->pos = static_cast<size_t>(next);
    return next;
}

std::string ffErr(int code) {
    char buf[AV_ERROR_MAX_STRING_SIZE] = {};
    av_strerror(code, buf, sizeof(buf));
    return std::string(buf);
}

bool fail(std::string& error, const char* step, int code) {
    error = std::string(step) + " failed: " + ffErr(code);
    return false;
}

struct FfmpegResources {
    AVIOContext* avio = nullptr;
    AVFormatContext* fmt = nullptr;
    AVCodecContext* codec = nullptr;
    SwrContext* swr = nullptr;
    AVPacket* pkt = nullptr;
    AVFrame* frame = nullptr;
    AVChannelLayout outLayout{};
    bool hasOutLayout = false;

    ~FfmpegResources() {
        if (hasOutLayout) {
            av_channel_layout_uninit(&outLayout);
        }
        av_frame_free(&frame);
        av_packet_free(&pkt);
        swr_free(&swr);
        avcodec_free_context(&codec);
        if (fmt) {
            avformat_close_input(&fmt);
        }
        if (avio) {
            av_freep(&avio->buffer);
            avio_context_free(&avio);
        }
    }
};

constexpr size_t kAvioBufSize = 16384;

} // namespace

bool aac_decode_m4a_platform(const uint8_t* data, size_t size, AacPcm& out, std::string& error) {
    out.samples.clear();
    out.sample_rate = 0;
    out.channels = 0;

    FfmpegResources res;
    MemoryBuffer mem{data, size, 0};

    auto* avioBuf = static_cast<uint8_t*>(av_malloc(kAvioBufSize));
    if (!avioBuf) {
        error = "av_malloc failed for AVIO buffer";
        return false;
    }

    res.avio = avio_alloc_context(
        avioBuf, static_cast<int>(kAvioBufSize), 0, &mem, memReadPacket, nullptr, memSeek);
    if (!res.avio) {
        av_free(avioBuf);
        error = "avio_alloc_context failed";
        return false;
    }

    res.fmt = avformat_alloc_context();
    if (!res.fmt) {
        error = "avformat_alloc_context failed";
        return false;
    }
    res.fmt->pb = res.avio;
    res.fmt->flags |= AVFMT_FLAG_CUSTOM_IO;

    int err = avformat_open_input(&res.fmt, nullptr, nullptr, nullptr);
    if (err < 0) {
        return fail(error, "avformat_open_input", err);
    }

    err = avformat_find_stream_info(res.fmt, nullptr);
    if (err < 0) {
        return fail(error, "avformat_find_stream_info", err);
    }

    const AVCodec* decoder = nullptr;
    int streamIdx = av_find_best_stream(res.fmt, AVMEDIA_TYPE_AUDIO, -1, -1, &decoder, 0);
    if (streamIdx < 0 || !decoder) {
        return fail(error, "av_find_best_stream(audio)", streamIdx < 0 ? streamIdx : AVERROR_DECODER_NOT_FOUND);
    }

    res.codec = avcodec_alloc_context3(decoder);
    if (!res.codec) {
        error = "avcodec_alloc_context3 failed";
        return false;
    }

    err = avcodec_parameters_to_context(res.codec, res.fmt->streams[streamIdx]->codecpar);
    if (err < 0) {
        return fail(error, "avcodec_parameters_to_context", err);
    }

    err = avcodec_open2(res.codec, decoder, nullptr);
    if (err < 0) {
        return fail(error, "avcodec_open2", err);
    }

    const int channels = res.codec->ch_layout.nb_channels;
    const int sampleRate = res.codec->sample_rate;
    if (channels <= 0 || sampleRate <= 0) {
        error = "audio stream has invalid channels or sample rate";
        return false;
    }

    err = av_channel_layout_copy(&res.outLayout, &res.codec->ch_layout);
    if (err < 0) {
        return fail(error, "av_channel_layout_copy", err);
    }
    res.hasOutLayout = true;

    err = swr_alloc_set_opts2(
        &res.swr,
        &res.outLayout,
        AV_SAMPLE_FMT_S16,
        sampleRate,
        &res.codec->ch_layout,
        res.codec->sample_fmt,
        sampleRate,
        0,
        nullptr);
    if (err < 0 || !res.swr) {
        return fail(error, "swr_alloc_set_opts2", err);
    }

    err = swr_init(res.swr);
    if (err < 0) {
        return fail(error, "swr_init", err);
    }

    res.pkt = av_packet_alloc();
    res.frame = av_frame_alloc();
    if (!res.pkt || !res.frame) {
        error = "failed to allocate AVPacket/AVFrame";
        return false;
    }

    std::vector<int16_t> scratch;
    auto drainDecoder = [&]() -> bool {
        for (;;) {
            int r = avcodec_receive_frame(res.codec, res.frame);
            if (r == AVERROR(EAGAIN) || r == AVERROR_EOF) {
                return true;
            }
            if (r < 0) {
                out.samples.clear();
                return fail(error, "avcodec_receive_frame", r);
            }

            const int maxOut = swr_get_out_samples(res.swr, res.frame->nb_samples);
            if (maxOut < 0) {
                av_frame_unref(res.frame);
                out.samples.clear();
                return fail(error, "swr_get_out_samples", maxOut);
            }
            scratch.resize(static_cast<size_t>(maxOut) * static_cast<size_t>(channels));
            auto* outPtr = reinterpret_cast<uint8_t*>(scratch.data());
            const int converted = swr_convert(
                res.swr,
                &outPtr,
                maxOut,
                const_cast<const uint8_t**>(res.frame->extended_data),
                res.frame->nb_samples);
            av_frame_unref(res.frame);
            if (converted < 0) {
                out.samples.clear();
                return fail(error, "swr_convert", converted);
            }
            if (converted > 0) {
                const size_t count = static_cast<size_t>(converted) * static_cast<size_t>(channels);
                out.samples.insert(out.samples.end(), scratch.begin(), scratch.begin() + static_cast<std::ptrdiff_t>(count));
            }
        }
    };

    while (av_read_frame(res.fmt, res.pkt) >= 0) {
        if (res.pkt->stream_index == streamIdx) {
            err = avcodec_send_packet(res.codec, res.pkt);
            av_packet_unref(res.pkt);
            if (err < 0) {
                out.samples.clear();
                return fail(error, "avcodec_send_packet", err);
            }
            if (!drainDecoder()) {
                return false;
            }
        } else {
            av_packet_unref(res.pkt);
        }
    }

    err = avcodec_send_packet(res.codec, nullptr);
    if (err < 0) {
        out.samples.clear();
        return fail(error, "avcodec_send_packet(flush)", err);
    }
    if (!drainDecoder()) {
        return false;
    }

    // Flush any remaining buffered samples in swresample.
    for (;;) {
        const int delayed = swr_get_out_samples(res.swr, 0);
        if (delayed <= 0) {
            break;
        }
        scratch.resize(static_cast<size_t>(delayed) * static_cast<size_t>(channels));
        auto* outPtr = reinterpret_cast<uint8_t*>(scratch.data());
        const int converted = swr_convert(res.swr, &outPtr, delayed, nullptr, 0);
        if (converted < 0) {
            out.samples.clear();
            return fail(error, "swr_convert(flush)", converted);
        }
        if (converted == 0) {
            break;
        }
        const size_t count = static_cast<size_t>(converted) * static_cast<size_t>(channels);
        out.samples.insert(out.samples.end(), scratch.begin(), scratch.begin() + static_cast<std::ptrdiff_t>(count));
    }

    if (out.samples.empty()) {
        error = "decoded zero PCM samples";
        return false;
    }

    out.sample_rate = sampleRate;
    out.channels = channels;
    return true;
}

#endif // __linux__
