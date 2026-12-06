// 缓存导出：把缓存的 m4s 片段解封装后重新封装成一个 mp4。
// 只做容器层搬运，不解码不重编码，所以画质无损、速度只受 I/O 限制。
#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>

#include <cstdint>
#include <string>
#include <vector>

#include <hilog/log.h>
#include <multimedia/player_framework/native_avbuffer.h>
#include <multimedia/player_framework/native_avcodec_base.h>
#include <multimedia/player_framework/native_avdemuxer.h>
#include <multimedia/player_framework/native_avformat.h>
#include <multimedia/player_framework/native_avmuxer.h>
#include <multimedia/player_framework/native_avsource.h>

#define REMUX_LOG(fmt, ...) OH_LOG_Print(LOG_APP, LOG_INFO, 0x0000, "avremux", fmt, ##__VA_ARGS__)

namespace {

// 轨道类型直接取 SDK 枚举：MEDIA_TYPE_AUD == 0、MEDIA_TYPE_VID == 1，
// 手写数字极易写反，写反的表现是「有音频没视频」。
constexpr int32_t kTypeAudio = MEDIA_TYPE_AUD;
constexpr int32_t kTypeVideo = MEDIA_TYPE_VID;

struct Track {
    int32_t index = -1;
    int32_t width = 0;
    int32_t height = 0;
    int32_t sampleRate = 0;
    int32_t channels = 0;
    std::string mime;
    std::vector<uint8_t> config;
};

struct Input {
    int32_t fd = -1;
    OH_AVSource *source = nullptr;
    bool hasVideo = false;
    bool hasAudio = false;
    Track video;
    Track audio;

    ~Input()
    {
        if (source != nullptr) {
            OH_AVSource_Destroy(source);
        }
        if (fd >= 0) {
            close(fd);
        }
    }
};

// 一条输出轨的搬运状态：自己的解封装器 + 待写 sample。
struct Stream {
    OH_AVDemuxer *demuxer = nullptr;
    OH_AVBuffer *buf = nullptr;
    int32_t srcTrack = -1;
    uint32_t outTrack = 0;
    bool pending = false;
    bool eos = false;
    OH_AVCodecBufferAttr attr {};
    int64_t basePts = -1;

    ~Stream()
    {
        if (buf != nullptr) {
            OH_AVBuffer_Destroy(buf);
        }
        if (demuxer != nullptr) {
            OH_AVDemuxer_Destroy(demuxer);
        }
    }
};

int64_t FileSize(const std::string &path)
{
    struct stat st {};
    return stat(path.c_str(), &st) == 0 ? static_cast<int64_t>(st.st_size) : -1;
}

bool ReadTrack(OH_AVSource *source, uint32_t index, int32_t wantType, Track &out)
{
    OH_AVFormat *fmt = OH_AVSource_GetTrackFormat(source, index);
    if (fmt == nullptr) {
        return false;
    }
    int32_t type = -1;
    if (!OH_AVFormat_GetIntValue(fmt, OH_MD_KEY_TRACK_TYPE, &type) || type != wantType) {
        OH_AVFormat_Destroy(fmt);
        return false;
    }
    out.index = static_cast<int32_t>(index);
    const char *mime = nullptr;
    if (OH_AVFormat_GetStringValue(fmt, OH_MD_KEY_CODEC_MIME, &mime) && mime != nullptr) {
        out.mime = mime;
    }
    OH_AVFormat_GetIntValue(fmt, OH_MD_KEY_WIDTH, &out.width);
    OH_AVFormat_GetIntValue(fmt, OH_MD_KEY_HEIGHT, &out.height);
    OH_AVFormat_GetIntValue(fmt, OH_MD_KEY_AUD_SAMPLE_RATE, &out.sampleRate);
    OH_AVFormat_GetIntValue(fmt, OH_MD_KEY_AUD_CHANNEL_COUNT, &out.channels);
    uint8_t *addr = nullptr;
    size_t len = 0;
    if (OH_AVFormat_GetBuffer(fmt, OH_MD_KEY_CODEC_CONFIG, &addr, &len) && addr != nullptr && len > 0) {
        out.config.assign(addr, addr + len);
    }
    OH_AVFormat_Destroy(fmt);
    return true;
}

bool OpenInput(const std::string &path, Input &in)
{
    in.fd = open(path.c_str(), O_RDONLY);
    if (in.fd < 0) {
        return false;
    }
    in.source = OH_AVSource_CreateWithFD(in.fd, 0, FileSize(path));
    if (in.source == nullptr) {
        return false;
    }
    OH_AVFormat *src = OH_AVSource_GetSourceFormat(in.source);
    int32_t count = 0;
    if (src == nullptr || !OH_AVFormat_GetIntValue(src, OH_MD_KEY_TRACK_COUNT, &count)) {
        if (src != nullptr) {
            OH_AVFormat_Destroy(src);
        }
        return false;
    }
    OH_AVFormat_Destroy(src);
    for (int32_t i = 0; i < count; ++i) {
        // 每条轨的实际类型都记一条：只看「没有视频轨」分不清是文件本身没有视频，
        // 还是 TRACK_TYPE 没取到（取不到时 type 保持 -1）。
        OH_AVFormat *tf = OH_AVSource_GetTrackFormat(in.source, static_cast<uint32_t>(i));
        if (tf != nullptr) {
            int32_t t = -1;
            const bool ok = OH_AVFormat_GetIntValue(tf, OH_MD_KEY_TRACK_TYPE, &t);
            const char *mime = nullptr;
            OH_AVFormat_GetStringValue(tf, OH_MD_KEY_CODEC_MIME, &mime);
            REMUX_LOG("source %{public}s track %{public}d type ok=%{public}d type=%{public}d mime=%{public}s",
                      path.c_str(), i, ok, t, mime == nullptr ? "?" : mime);
            OH_AVFormat_Destroy(tf);
        }
        if (!in.hasVideo && ReadTrack(in.source, static_cast<uint32_t>(i), kTypeVideo, in.video)) {
            in.hasVideo = true;
            continue;
        }
        if (!in.hasAudio && ReadTrack(in.source, static_cast<uint32_t>(i), kTypeAudio, in.audio)) {
            in.hasAudio = true;
        }
    }
    REMUX_LOG("source %{public}s tracks=%{public}d hasVideo=%{public}d hasAudio=%{public}d",
              path.c_str(), count, in.hasVideo, in.hasAudio);
    return in.hasVideo || in.hasAudio;
}

// 读下一个 sample 进 stream.buf；返回 false 表示该轨已到底。
bool Fill(Stream &s)
{
    if (s.eos) {
        return false;
    }
    while (true) {
        if (OH_AVDemuxer_ReadSampleBuffer(s.demuxer, static_cast<uint32_t>(s.srcTrack), s.buf) != AV_ERR_OK) {
            s.eos = true;
            return false;
        }
        if (OH_AVBuffer_GetBufferAttr(s.buf, &s.attr) != AV_ERR_OK) {
            s.eos = true;
            return false;
        }
        if ((s.attr.flags & AVCODEC_BUFFER_FLAGS_EOS) != 0) {
            s.eos = true;
            return false;
        }
        // 各条源轨各自从 0 起算，保证音视频共用一条从 0 开始的时间轴。
        if (s.basePts < 0) {
            s.basePts = s.attr.pts;
        }
        s.attr.pts -= s.basePts;
        s.pending = true;
        return true;
    }
}

OH_AVFormat *VideoFormat(const Track &t)
{
    OH_AVFormat *f = OH_AVFormat_CreateVideoFormat(t.mime.c_str(), t.width, t.height);
    if (f != nullptr && !t.config.empty()) {
        OH_AVFormat_SetBuffer(f, OH_MD_KEY_CODEC_CONFIG, t.config.data(), t.config.size());
    }
    return f;
}

OH_AVFormat *AudioFormat(const Track &t)
{
    OH_AVFormat *f = OH_AVFormat_CreateAudioFormat(t.mime.c_str(), t.sampleRate, t.channels);
    if (f != nullptr && !t.config.empty()) {
        OH_AVFormat_SetBuffer(f, OH_MD_KEY_CODEC_CONFIG, t.config.data(), t.config.size());
    }
    return f;
}

bool AttachStream(Input &in, const Track &track, Stream &s)
{
    s.srcTrack = track.index;
    s.demuxer = OH_AVDemuxer_CreateWithSource(in.source);
    if (s.demuxer == nullptr) {
        return false;
    }
    if (OH_AVDemuxer_SelectTrackByID(s.demuxer, static_cast<uint32_t>(track.index)) != AV_ERR_OK) {
        return false;
    }
    // 单 sample 上限：4K 关键帧留足余量。
    s.buf = OH_AVBuffer_Create(4 * 1024 * 1024);
    return s.buf != nullptr;
}

} // namespace

// 返回空串表示成功，否则为错误描述。
std::string RemuxFiles(const std::string &videoPath, const std::string &audioPath, const std::string &outPath)
{
    Input video;
    if (videoPath.empty() || !OpenInput(videoPath, video) || !video.hasVideo) {
        return "video source has no video track";
    }
    // audioPath 为空时，音轨可能就在视频文件里（单 mp4 缓存）。
    Input audio;
    const bool separateAudio = !audioPath.empty();
    if (separateAudio) {
        if (!OpenInput(audioPath, audio) || !audio.hasAudio) {
            return "audio source has no audio track";
        }
    }
    const Track *audioTrack = separateAudio ? &audio.audio : (video.hasAudio ? &video.audio : nullptr);

    const int32_t outFd = open(outPath.c_str(), O_CREAT | O_RDWR | O_TRUNC, S_IRUSR | S_IWUSR);
    if (outFd < 0) {
        return "cannot create output";
    }
    OH_AVMuxer *muxer = OH_AVMuxer_Create(outFd, AV_OUTPUT_FORMAT_MPEG_4);
    if (muxer == nullptr) {
        close(outFd);
        return "muxer create failed";
    }

    int32_t videoTrackId = -1;
    OH_AVFormat *vf = VideoFormat(video.video);
    const OH_AVErrCode vRet = vf == nullptr ? AV_ERR_INVALID_VAL : OH_AVMuxer_AddTrack(muxer, &videoTrackId, vf);
    if (vf != nullptr) {
        OH_AVFormat_Destroy(vf);
    }
    if (vRet != AV_ERR_OK || videoTrackId < 0) {
        OH_AVMuxer_Destroy(muxer);
        close(outFd);
        return "add video track failed";
    }

    int32_t audioTrackId = -1;
    if (audioTrack != nullptr) {
        OH_AVFormat *af = AudioFormat(*audioTrack);
        const OH_AVErrCode aRet = af == nullptr ? AV_ERR_INVALID_VAL : OH_AVMuxer_AddTrack(muxer, &audioTrackId, af);
        if (af != nullptr) {
            OH_AVFormat_Destroy(af);
        }
        if (aRet != AV_ERR_OK || audioTrackId < 0) {
            OH_AVMuxer_Destroy(muxer);
            close(outFd);
            return "add audio track failed";
        }
    }

    if (OH_AVMuxer_Start(muxer) != AV_ERR_OK) {
        OH_AVMuxer_Destroy(muxer);
        close(outFd);
        return "muxer start failed";
    }

    std::string error;
    Stream videoStream;
    Stream audioStream;
    if (!AttachStream(video, video.video, videoStream)) {
        error = "video demuxer init failed";
    } else if (audioTrack != nullptr) {
        Input &owner = separateAudio ? audio : video;
        if (!AttachStream(owner, *audioTrack, audioStream)) {
            error = "audio demuxer init failed";
        }
    }
    videoStream.outTrack = static_cast<uint32_t>(videoTrackId);
    audioStream.outTrack = static_cast<uint32_t>(audioTrackId);

    if (error.empty()) {
        Fill(videoStream);
        if (audioTrack != nullptr) {
            Fill(audioStream);
        }
        // 封装器要求按时间顺序写入，所以两条轨按 pts 交错取小者先写。
        while (videoStream.pending || audioStream.pending) {
            Stream *next = nullptr;
            if (videoStream.pending && audioStream.pending) {
                next = audioStream.attr.pts < videoStream.attr.pts ? &audioStream : &videoStream;
            } else {
                next = videoStream.pending ? &videoStream : &audioStream;
            }
            if (OH_AVBuffer_SetBufferAttr(next->buf, &next->attr) != AV_ERR_OK ||
                OH_AVMuxer_WriteSampleBuffer(muxer, next->outTrack, next->buf) != AV_ERR_OK) {
                error = "write sample failed";
                break;
            }
            next->pending = false;
            Fill(*next);
        }
    }

    const OH_AVErrCode stopRet = OH_AVMuxer_Stop(muxer);
    OH_AVMuxer_Destroy(muxer);
    close(outFd);
    if (error.empty() && stopRet != AV_ERR_OK) {
        error = "muxer stop failed";
    }
    // 失败时清掉半成品，避免留下一个不能播的 mp4。
    if (!error.empty()) {
        unlink(outPath.c_str());
    }
    return error;
}
