cmake_minimum_required(VERSION 3.5.0)
project(avremux)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

add_library(avremux SHARED
    napi_init.cpp
    remux.cpp)

target_link_libraries(avremux PUBLIC
    libace_napi.z.so
    libnative_media_codecbase.so
    libnative_media_core.so
    libnative_media_avmuxer.so
    libnative_media_avdemuxer.so
    libnative_media_avsource.so
    libhilog_ndk.z.so)
