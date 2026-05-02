#include "audio_engine.h"

#include <jni.h>

#include <cstdint>

using touchinstrument::AudioEngine;

namespace {

inline AudioEngine* fromHandle(jlong handle) {
    return reinterpret_cast<AudioEngine*>(handle);
}

}  // namespace

extern "C" {

JNIEXPORT jlong JNICALL
Java_com_lxy_touchinstrument_audio_OboeAudioEngine_nativeCreate(JNIEnv* /*env*/, jobject /*self*/) {
    auto* engine = new AudioEngine();
    if (!engine->start()) {
        delete engine;
        return 0;
    }
    return reinterpret_cast<jlong>(engine);
}

JNIEXPORT void JNICALL
Java_com_lxy_touchinstrument_audio_OboeAudioEngine_nativeRelease(JNIEnv* /*env*/,
                                                                  jobject /*self*/,
                                                                  jlong handle) {
    if (handle == 0) return;
    auto* engine = fromHandle(handle);
    engine->release();
    delete engine;
}

JNIEXPORT jboolean JNICALL
Java_com_lxy_touchinstrument_audio_OboeAudioEngine_nativeLoadSoundFont(JNIEnv* env,
                                                                       jobject /*self*/,
                                                                       jlong handle,
                                                                       jbyteArray data) {
    if (handle == 0 || data == nullptr) return JNI_FALSE;
    const jsize length = env->GetArrayLength(data);
    if (length <= 0) return JNI_FALSE;

    // GetByteArrayElements may copy or pin — we don't care which, we just need a stable
    // pointer for the duration of the load. TSF copies the parsed data into its own
    // structures so we can release immediately after.
    jbyte* bytes = env->GetByteArrayElements(data, nullptr);
    if (bytes == nullptr) return JNI_FALSE;

    const bool ok = fromHandle(handle)->loadSoundFont(
        reinterpret_cast<const uint8_t*>(bytes),
        static_cast<size_t>(length));

    env->ReleaseByteArrayElements(data, bytes, JNI_ABORT);
    return ok ? JNI_TRUE : JNI_FALSE;
}

JNIEXPORT void JNICALL
Java_com_lxy_touchinstrument_audio_OboeAudioEngine_nativeNoteOn(JNIEnv* /*env*/,
                                                                 jobject /*self*/,
                                                                 jlong handle,
                                                                 jint midiNote,
                                                                 jfloat velocity) {
    if (handle == 0) return;
    fromHandle(handle)->noteOn(midiNote, velocity);
}

JNIEXPORT void JNICALL
Java_com_lxy_touchinstrument_audio_OboeAudioEngine_nativeSetInstrument(JNIEnv* /*env*/,
                                                                        jobject /*self*/,
                                                                        jlong handle,
                                                                        jint bank,
                                                                        jint program) {
    if (handle == 0) return;
    fromHandle(handle)->setInstrument(bank, program);
}

JNIEXPORT void JNICALL
Java_com_lxy_touchinstrument_audio_OboeAudioEngine_nativeNoteOff(JNIEnv* /*env*/,
                                                                  jobject /*self*/,
                                                                  jlong handle,
                                                                  jint midiNote) {
    if (handle == 0) return;
    fromHandle(handle)->noteOff(midiNote);
}

JNIEXPORT void JNICALL
Java_com_lxy_touchinstrument_audio_OboeAudioEngine_nativeStopAll(JNIEnv* /*env*/,
                                                                  jobject /*self*/,
                                                                  jlong handle) {
    if (handle == 0) return;
    fromHandle(handle)->stopAll();
}

}  // extern "C"
