#include "aac_decoder_class.h"

#include <cstring>

#include "aac_decoder.h"

using namespace godot;

void AacDecoder::_bind_methods() {
    ClassDB::bind_static_method("AacDecoder", D_METHOD("decode_m4a", "bytes"), &AacDecoder::decode_m4a);
}

Dictionary AacDecoder::decode_m4a(const PackedByteArray &p_bytes) {
    Dictionary result;
    result["ok"] = false;
    result["pcm"] = PackedByteArray();
    result["sample_rate"] = 0;
    result["channels"] = 0;

    if (p_bytes.is_empty()) {
        result["error"] = String("empty input");
        return result;
    }

    AacPcm pcm;
    std::string error;
    if (!aac_decode_m4a_platform(p_bytes.ptr(), static_cast<size_t>(p_bytes.size()), pcm, error)) {
        result["error"] = String(error.c_str());
        return result;
    }

    PackedByteArray out;
    out.resize(static_cast<int64_t>(pcm.samples.size() * sizeof(int16_t)));
    if (!pcm.samples.empty()) {
        std::memcpy(out.ptrw(), pcm.samples.data(), pcm.samples.size() * sizeof(int16_t));
    }

    result["ok"] = true;
    result["pcm"] = out;
    result["sample_rate"] = pcm.sample_rate;
    result["channels"] = pcm.channels;
    result["error"] = String();
    return result;
}
