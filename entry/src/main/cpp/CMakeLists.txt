cmake_minimum_required(VERSION 3.5.0)
project(starfinding_sky_renderer)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

add_library(sky_renderer SHARED
    sky_renderer_napi.cpp
    sky_renderer_engine.cpp
    sky_egl_context.cpp
    sky_shader_program.cpp
    sky_catalog_buffers.cpp
    sky_texture_loader.cpp)

target_include_directories(sky_renderer PRIVATE ${CMAKE_CURRENT_SOURCE_DIR})

target_link_libraries(sky_renderer PUBLIC
    libace_napi.z.so
    libace_ndk.z.so
    libEGL.so
    libGLESv3.so
    libhilog_ndk.z.so
    libimage_source.so
    libpixelmap.so)
