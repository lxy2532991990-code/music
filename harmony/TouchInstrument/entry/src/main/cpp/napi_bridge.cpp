#include "audio_engine.h"

#include <napi/native_api.h>
#include <napi/native_node_api.h>

#include <cstdint>

using touchinstrument::AudioEngine;

namespace {

AudioEngine* engineFromValue(napi_env env, napi_value value) {
    uint64_t raw = 0;
    bool lossless = false;
    napi_status status = napi_get_value_bigint_uint64(env, value, &raw, &lossless);
    if (status != napi_ok || raw == 0) {
        return nullptr;
    }
    return reinterpret_cast<AudioEngine*>(raw);
}

napi_value makeBoolean(napi_env env, bool value) {
    napi_value result = nullptr;
    napi_get_boolean(env, value, &result);
    return result;
}

napi_value makeUndefined(napi_env env) {
    napi_value result = nullptr;
    napi_get_undefined(env, &result);
    return result;
}

bool readBytes(napi_env env, napi_value value, const uint8_t** data, size_t* length) {
    bool isTypedArray = false;
    napi_is_typedarray(env, value, &isTypedArray);
    if (isTypedArray) {
        napi_typedarray_type type;
        size_t elementCount = 0;
        void* rawData = nullptr;
        napi_value arrayBuffer = nullptr;
        size_t byteOffset = 0;
        if (napi_get_typedarray_info(
                env, value, &type, &elementCount, &rawData, &arrayBuffer, &byteOffset) != napi_ok) {
            return false;
        }
        if (type != napi_uint8_array && type != napi_uint8_clamped_array) {
            return false;
        }
        *data = static_cast<const uint8_t*>(rawData);
        *length = elementCount;
        return rawData != nullptr && elementCount > 0;
    }

    bool isArrayBuffer = false;
    napi_is_arraybuffer(env, value, &isArrayBuffer);
    if (isArrayBuffer) {
        void* rawData = nullptr;
        size_t byteLength = 0;
        if (napi_get_arraybuffer_info(env, value, &rawData, &byteLength) != napi_ok) {
            return false;
        }
        *data = static_cast<const uint8_t*>(rawData);
        *length = byteLength;
        return rawData != nullptr && byteLength > 0;
    }

    return false;
}

napi_value Create(napi_env env, napi_callback_info info) {
    auto* engine = new AudioEngine();
    if (!engine->start()) {
        delete engine;
        engine = nullptr;
    }

    napi_value result = nullptr;
    napi_create_bigint_uint64(env, reinterpret_cast<uint64_t>(engine), &result);
    return result;
}

napi_value Release(napi_env env, napi_callback_info info) {
    size_t argc = 1;
    napi_value argv[1] = {nullptr};
    napi_get_cb_info(env, info, &argc, argv, nullptr, nullptr);

    AudioEngine* engine = argc > 0 ? engineFromValue(env, argv[0]) : nullptr;
    if (engine) {
        engine->release();
        delete engine;
    }
    return makeUndefined(env);
}

napi_value LoadSoundFont(napi_env env, napi_callback_info info) {
    size_t argc = 2;
    napi_value argv[2] = {nullptr, nullptr};
    napi_get_cb_info(env, info, &argc, argv, nullptr, nullptr);
    if (argc < 2) {
        return makeBoolean(env, false);
    }

    AudioEngine* engine = engineFromValue(env, argv[0]);
    const uint8_t* data = nullptr;
    size_t length = 0;
    if (!engine || !readBytes(env, argv[1], &data, &length)) {
        return makeBoolean(env, false);
    }

    return makeBoolean(env, engine->loadSoundFont(data, length));
}

napi_value NoteOn(napi_env env, napi_callback_info info) {
    size_t argc = 3;
    napi_value argv[3] = {nullptr, nullptr, nullptr};
    napi_get_cb_info(env, info, &argc, argv, nullptr, nullptr);
    if (argc < 3) {
        return makeUndefined(env);
    }

    AudioEngine* engine = engineFromValue(env, argv[0]);
    int32_t midiNote = 0;
    double velocity = 0.0;
    napi_get_value_int32(env, argv[1], &midiNote);
    napi_get_value_double(env, argv[2], &velocity);
    if (engine) {
        engine->noteOn(midiNote, static_cast<float>(velocity));
    }
    return makeUndefined(env);
}

napi_value NoteOff(napi_env env, napi_callback_info info) {
    size_t argc = 2;
    napi_value argv[2] = {nullptr, nullptr};
    napi_get_cb_info(env, info, &argc, argv, nullptr, nullptr);
    if (argc < 2) {
        return makeUndefined(env);
    }

    AudioEngine* engine = engineFromValue(env, argv[0]);
    int32_t midiNote = 0;
    napi_get_value_int32(env, argv[1], &midiNote);
    if (engine) {
        engine->noteOff(midiNote);
    }
    return makeUndefined(env);
}

napi_value SetInstrument(napi_env env, napi_callback_info info) {
    size_t argc = 3;
    napi_value argv[3] = {nullptr, nullptr, nullptr};
    napi_get_cb_info(env, info, &argc, argv, nullptr, nullptr);
    if (argc < 3) {
        return makeUndefined(env);
    }

    AudioEngine* engine = engineFromValue(env, argv[0]);
    int32_t bank = 0;
    int32_t program = 0;
    napi_get_value_int32(env, argv[1], &bank);
    napi_get_value_int32(env, argv[2], &program);
    if (engine) {
        engine->setInstrument(bank, program);
    }
    return makeUndefined(env);
}

napi_value StopAll(napi_env env, napi_callback_info info) {
    size_t argc = 1;
    napi_value argv[1] = {nullptr};
    napi_get_cb_info(env, info, &argc, argv, nullptr, nullptr);

    AudioEngine* engine = argc > 0 ? engineFromValue(env, argv[0]) : nullptr;
    if (engine) {
        engine->stopAll();
    }
    return makeUndefined(env);
}

#define DECLARE_NAPI_FUNCTION(name, func) \
    { (name), nullptr, (func), nullptr, nullptr, nullptr, napi_default, nullptr }

napi_value Init(napi_env env, napi_value exports) {
    napi_property_descriptor desc[] = {
        DECLARE_NAPI_FUNCTION("create", Create),
        DECLARE_NAPI_FUNCTION("release", Release),
        DECLARE_NAPI_FUNCTION("loadSoundFont", LoadSoundFont),
        DECLARE_NAPI_FUNCTION("noteOn", NoteOn),
        DECLARE_NAPI_FUNCTION("noteOff", NoteOff),
        DECLARE_NAPI_FUNCTION("setInstrument", SetInstrument),
        DECLARE_NAPI_FUNCTION("stopAll", StopAll),
    };

    napi_define_properties(env, exports, sizeof(desc) / sizeof(desc[0]), desc);
    return exports;
}

}  // namespace

static napi_module g_module = {
    1,
    0,
    nullptr,
    Init,
    "entry",
    nullptr,
    {nullptr},
};

extern "C" __attribute__((constructor)) void RegisterEntryModule() {
    napi_module_register(&g_module);
}
