#pragma once

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_byte_array.hpp>
#include <godot_cpp/variant/string.hpp>

// Stateless AAC decoder exposed to GDScript.
// decode_m4a() returns {"ok": bool, "pcm": PackedByteArray (s16le interleaved),
//                       "sample_rate": int, "channels": int, "error": String}
class AacDecoder : public godot::RefCounted {
    GDCLASS(AacDecoder, godot::RefCounted)

protected:
    static void _bind_methods();

public:
    static godot::Dictionary decode_m4a(const godot::PackedByteArray &p_bytes);
};
