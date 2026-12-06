cmake_minimum_required(VERSION 3.5.0)
project(pilinara_ohos_native)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

# ------------------------------------------------------------------------------
# libmpv_compat.so —— libmpv 缺失符号的兜底层。
#
# 背景：新版 libmpv.so（HelloZeroNick/libmpv-ohos-build 20261205）以
#   -Wl,-z,now 链接，未定义符号里含 API 20 才引入的
#   OH_AudioStreamBuilder_SetRendererInterruptCallback / ...ErrorCallback
# 以及 musl 较新的 fchmodat / renameat / mkdirat。BIND_NOW 意味着加载期就要
# 解析全部符号：设备系统库只要缺其中任意一个，dlopen("libmpv.so") 整体失败
# （errno=2），media_kit 抛异常，main() 在 runApp 之前中断 —— 启动全白屏。
#
# 本库不是"空实现"，而是把调用转发到系统真实实现（见 mpv_compat.cpp）：
#   * 正常设备：转发命中 libohaudio.so / libc.so，行为与不装本库一致；
#     且不会把自己提升到全局符号作用域，对全局符号表零影响
#   * 缺符号设备：返回"能力不支持" / -1+ENOSYS，mpv 走降级路径；
#     视频解码与渲染完全不经过这些符号，播放能力不受影响
#
# dlopen/dlsym/dladdr 由 libc 提供（sysroot 里 libdl.a 是空归档），无需额外链接。
# ------------------------------------------------------------------------------

add_library(mpvcompat SHARED
    mpv_compat.cpp)

target_link_libraries(mpvcompat PUBLIC
    libace_napi.z.so)

# ------------------------------------------------------------------------------
# libavremux.so —— 缓存导出用的转封装模块。
#
# ArkTS 侧没有封装/解封装 API，OH_AVSource/OH_AVDemuxer/OH_AVMuxer 只有 C 接口，
# 所以「把缓存的音视频轨合成一个 mp4」必须落在这里（见 remux.cpp）。
# ------------------------------------------------------------------------------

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
