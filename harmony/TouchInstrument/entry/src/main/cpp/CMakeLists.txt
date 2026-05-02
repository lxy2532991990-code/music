cmake_minimum_required(VERSION 3.5.0)

project(touchinstrument_harmony_audio LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

add_library(entry SHARED
    audio_engine.cpp
    napi_bridge.cpp
)

target_include_directories(entry
    PRIVATE
        ${CMAKE_CURRENT_SOURCE_DIR}
        ${CMAKE_CURRENT_SOURCE_DIR}/third_party
)

target_link_libraries(entry
    PUBLIC
        libace_napi.z.so
        libohaudio.so
        libhilog_ndk.z.so
)

target_compile_options(entry PRIVATE
    -ffast-math
    -fvisibility=hidden
    -Wall
    -Wextra
    -Wno-null-pointer-subtraction
    -Wno-unused-parameter
)
