cmake_minimum_required(VERSION 3.22.1)

project(touchinstrument_audio LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

# Oboe is delivered via the prefab AAR (com.google.oboe:oboe). Enabling prefab in the
# Android Gradle plugin makes oboe::oboe importable here as a normal CMake target.
find_package(oboe REQUIRED CONFIG)

add_library(touchinstrument_audio SHARED
    audio_engine.cpp
    jni_bridge.cpp
)

target_include_directories(touchinstrument_audio
    PRIVATE
        ${CMAKE_CURRENT_SOURCE_DIR}/third_party
)

target_link_libraries(touchinstrument_audio
    PRIVATE
        oboe::oboe
        android
        log
)

# Speed > size for an interactive audio app — let the optimizer go wild and keep symbols
# stripped from the public ABI (only JNI exports stay visible).
target_compile_options(touchinstrument_audio PRIVATE
    -ffast-math
    -fvisibility=hidden
    -Wall
    -Wextra
    -Wno-unused-parameter
)
