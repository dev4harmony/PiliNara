import 'dart:async' show unawaited;
import 'dart:io' show File, Platform;
import 'dart:ui' show PlatformDispatcher;

import 'package:PiliPlus/common/constants.dart';
import 'package:PiliPlus/grpc/bilibili/app/listener/v1.pb.dart' show DetailItem;
import 'package:PiliPlus/models_new/download/bili_download_entry_info.dart';
import 'package:PiliPlus/models_new/live/live_room_info_h5/data.dart';
import 'package:PiliPlus/models_new/pgc/pgc_info_model/episode.dart';
import 'package:PiliPlus/models_new/video/video_detail/data.dart';
import 'package:PiliPlus/models_new/video/video_detail/page.dart';
import 'package:PiliPlus/pages/audio/controller.dart';
import 'package:PiliPlus/pages/common/common_intro_controller.dart';
import 'package:PiliPlus/pages/live_room/controller.dart';
import 'package:PiliPlus/pages/video/introduction/local/controller.dart';
import 'package:PiliPlus/pages/video/introduction/pgc/controller.dart';
import 'package:PiliPlus/pages/video/introduction/ugc/controller.dart';
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/plugin/pl_player/models/play_repeat.dart';
import 'package:PiliPlus/plugin/pl_player/models/play_status.dart';
import 'package:PiliPlus/utils/android/bindings.g.dart';
import 'package:PiliPlus/utils/cache_manager.dart';
import 'package:PiliPlus/utils/image_utils.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:audio_service/audio_service.dart';
import 'package:audio_service_mpris/audio_service_mpris.dart';
import 'package:collection/collection.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:device_info_plus/device_info_plus.dart';
import 'package:get/get.dart';
import 'package:path/path.dart' as path;

Future<VideoPlayerServiceHandler> initAudioService() {
  if (Platform.isLinux) {
    AudioServiceMpris.init(
      dBusName: 'com.example.pilinara.audio',
      identity: Constants.appName,
      desktopEntry: 'com.example.pilinara',
      canGoNext: true,
      canGoPrevious: true,
      canPlay: true,
      canPause: true,
      canControl: true,
    );
  }
  return AudioService.init(
    builder: VideoPlayerServiceHandler.new,
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'com.example.pilinara.audio',
      androidNotificationChannelName: 'Audio Service ${Constants.appName}',
      androidNotificationOngoing: true,
      androidStopForegroundOnPause: true,
      fastForwardInterval: Duration(seconds: 10),
      rewindInterval: Duration(seconds: 10),
      androidNotificationChannelDescription: 'Media notification channel',
      androidNotificationIcon: 'drawable/ic_notification_icon',
    ),
  );
}

typedef _StatusConfig = (
  PlayerStatus status,
  bool isBuffering,
  bool isLive,
  double speed,
);

const _skipToPrevious = MediaControl(
  androidIcon: 'drawable/ic_player_skip_previous',
  label: 'Previous',
  action: .skipToPrevious,
);

const _skipToNext = MediaControl(
  androidIcon: 'drawable/ic_player_skip_next',
  label: 'Next',
  action: .skipToNext,
);

class VideoPlayerServiceHandler extends BaseAudioHandler with SeekHandler {
  VideoPlayerServiceHandler({bool? enableBackgroundPlay})
    : enableBackgroundPlay = enableBackgroundPlay ?? Pref.enableBackgroundPlay {
    // Android 14 dispatches volume keys from the activity straight to the
    // session without checking canHandleVolumeKey(), so a FIXED remote
    // session swallows them there. Only verified to fall back on Android 16.
    //
    // 上游用 AndroidHelper.manufacturer() / DeviceUtils.sdkInt（jnigen 绑定，
    // 依赖 jni）；鸿蒙分支摘掉了 jni，替身里 manufacturer() 不存在、sdkInt()
    // 恒为 0，改由 device_info_plus 取同一组字段（见 AGENT.md §6.3）。
    if (Platform.isAndroid) {
      unawaited(() async {
        try {
          final info = await DeviceInfoPlugin().androidInfo;
          if (info.version.sdkInt >= 36 &&
              info.manufacturer.toLowerCase() == 'vivo') {
            androidPlaybackInfo.add(
              RemoteAndroidPlaybackInfo(
                volumeControlType: .fixed,
                maxVolume: 100,
                volume: 50,
              ),
            );
          }
        } catch (_) {}
      }());
    }
  }

  factory VideoPlayerServiceHandler.local() =>
      VideoPlayerServiceHandler(enableBackgroundPlay: false);

  static final List<MediaItem> _item = [];
  bool enableBackgroundPlay;

  /// 当前循环模式（同步给系统播控中心/实况窗显示与切换）
  AudioServiceRepeatMode repeatMode = AudioServiceRepeatMode.none;

  /// 实况窗/播控中心切换循环模式时回调给当前播放页
  Future<void> Function(PlayRepeat repeat)? onRepeatModeChanged;

  bool Function()? isPlaying;
  Future<void>? Function()? onPlay;
  Future<void>? Function()? onPause;
  Future<void>? Function(Duration position)? onSeek;
  Future<bool>? Function()? onSkipToNext;
  Future<bool>? Function()? onSkipToPrevious;
  bool Function()? hasEpisodes;
  String? currentHeroTag;

  void _clearCallbacks() {
    isPlaying = null;
    onPlay = null;
    onPause = null;
    onSeek = null;
    onSkipToNext = null;
    onSkipToPrevious = null;
    hasEpisodes = null;
  }

  void _emitIdleState() {
    if (playbackState.value.processingState == AudioProcessingState.idle) {
      playbackState.add(
        PlaybackState(processingState: .completed, playing: false),
      );
    }
    playbackState.add(PlaybackState(processingState: .idle, playing: false));
  }

  void _clearCurrentSession({bool clearItems = true}) {
    if (!mediaItem.isClosed) {
      mediaItem.add(null);
    }
    if (clearItems) {
      _item.clear();
    }
    currentHeroTag = null;
    _lastPos = null;
    _lastConfig = null;
    _clearCallbacks();
    _emitIdleState();
  }

  @override
  Future<void> play() {
    return onPlay?.call() ??
        PlPlayerController.playIfExists() ??
        Future.syncValue(null);
  }

  @override
  Future<void> pause() {
    return onPause?.call() ??
        PlPlayerController.pauseIfExists() ??
        Future.syncValue(null);
  }

  @override
  Future<void> seek(Duration position) {
    return onSeek?.call(position) ??
        PlPlayerController.seekToIfExists(position) ??
        Future.syncValue(null);
  }

  @override
  Future<void> skipToNext() async {
    final playOwner = PlPlayerController.playOwner;
    if (playOwner != null && playOwner.type == null) {
      return;
    }
    if (onSkipToNext != null) {
      onSkipToNext?.call();
      return;
    }
    // currentHeroTag 未设时退回上游的 playOwner 派发（两者都由视频页写入）
    if (currentHeroTag == null) {
      _findIntroController()?.nextPlay();
      return;
    }
    // 优先匹配 AudioController（听视频模式）
    try {
      final ctr = Get.find<AudioController>(tag: currentHeroTag!);
      if (ctr.playNext()) return;
    } catch (_) {}
    // 直接尝试 find，不检查 isRegistered
    try {
      final ctr = Get.find<UgcIntroController>(tag: currentHeroTag!);
      if (ctr.nextPlay()) return;
    } catch (_) {}
    try {
      final ctr = Get.find<PgcIntroController>(tag: currentHeroTag!);
      if (ctr.nextPlay()) return;
    } catch (_) {}
    try {
      final ctr = Get.find<LocalIntroController>(tag: currentHeroTag!);
      if (ctr.nextPlay()) return;
    } catch (_) {}
  }

  @override
  Future<void> skipToPrevious() async {
    final playOwner = PlPlayerController.playOwner;
    if (playOwner != null && playOwner.type == null) {
      return;
    }
    if (onSkipToPrevious != null) {
      onSkipToPrevious?.call();
      return;
    }
    if (currentHeroTag == null) {
      _findIntroController()?.prevPlay();
      return;
    }
    // 优先匹配 AudioController（听视频模式）
    try {
      final ctr = Get.find<AudioController>(tag: currentHeroTag!);
      if (ctr.playPrev()) return;
    } catch (_) {}
    // 直接尝试 find，不检查 isRegistered
    try {
      final ctr = Get.find<UgcIntroController>(tag: currentHeroTag!);
      if (ctr.prevPlay()) return;
    } catch (_) {}
    try {
      final ctr = Get.find<PgcIntroController>(tag: currentHeroTag!);
      if (ctr.prevPlay()) return;
    } catch (_) {}
    try {
      final ctr = Get.find<LocalIntroController>(tag: currentHeroTag!);
      if (ctr.prevPlay()) return;
    } catch (_) {}
  }

  CommonIntroController? _findIntroController() {
    final playOwner = PlPlayerController.playOwner;
    if (playOwner == null) {
      return null;
    }

    final type = playOwner.type;
    if (type == null) {
      return null;
    }

    final tag = playOwner.tag;
    try {
      return switch (type) {
        UgcIntroController => Get.find<UgcIntroController>(tag: tag),
        PgcIntroController => Get.find<PgcIntroController>(tag: tag),
        LocalIntroController => Get.find<LocalIntroController>(tag: tag),
        _ => throw UnimplementedError(type.toString()),
      };
    } catch (_) {
      if (kDebugMode) rethrow;
    }
    return null;
  }


  @override
  Future<dynamic> customAction(String name, [Map<String, dynamic>? extras]) {
    try {
      switch (name) {
        case 'ACTION_DM':
          final tag = PlPlayerController.playOwner!.tag;
          Get.find<LiveRoomController>(tag: tag).toggleDanmaku();
        case 'ACTION_REFRESH':
          final tag = PlPlayerController.playOwner!.tag;
          Get.find<LiveRoomController>(tag: tag).queryLiveUrl();
        default:
      }
    } catch (_) {}
    return Future.syncValue(null);
  }

  void setMediaItem(MediaItem newMediaItem) {
    if (!enableBackgroundPlay) return;
    // if (kDebugMode) {
    //   debugPrint("此时调用栈为：");
    //   debugPrint(newMediaItem);
    //   debugPrint(newMediaItem.title);
    //   debugPrint(StackTrace.current.toString());
    // }
    if (!mediaItem.isClosed) mediaItem.add(newMediaItem);
  }

  bool _hasEpisodesByHeroTag() {
    if (currentHeroTag == null) return false;
    // 优先匹配 AudioController（听视频模式）
    try {
      final ctr = Get.find<AudioController>(tag: currentHeroTag!);
      return ctr.playlist != null && ctr.playlist!.length > 1;
    } catch (_) {}
    try {
      final ctr = Get.find<UgcIntroController>(tag: currentHeroTag!);
      return ctr.hasEpisodes;
    } catch (_) {}
    try {
      final ctr = Get.find<PgcIntroController>(tag: currentHeroTag!);
      return ctr.hasEpisodes;
    } catch (_) {}
    try {
      final ctr = Get.find<LocalIntroController>(tag: currentHeroTag!);
      return ctr.hasEpisodes;
    } catch (_) {}
    return false;
  }

  Duration? _lastPos;
  _StatusConfig? _lastConfig;
  void onUpdateState(
    PlayerStatus status,
    bool isBuffering,
    bool isLive, {
    required Duration position,
    required double speed,
    String? debugLabel,
  }) {
    if (!enableBackgroundPlay || _item.isEmpty) {
      return;
    }

    if (onPlay != null && debugLabel == 'onVideoPaused') return;

    final newConfig = (status, isBuffering, isLive, speed);
    if (_lastConfig == newConfig) {
      if (_lastPos != null) {
        final pos = position.inSeconds;
        final lastPos = _lastPos!.inSeconds;
        _lastPos = position;
        if (pos == lastPos && pos != 0) return;
      }
    }
    _lastConfig = newConfig;

    final AudioProcessingState processingState;
    final bool playing;
    switch (status) {
      case .completed:
        playing = false;
        processingState = .completed;
      case .playing:
        playing = true;
        processingState = isBuffering ? .buffering : .ready;
      case .paused:
        playing = isBuffering;
        processingState = isBuffering ? .buffering : .ready;
    }
    _updateState(
      processingState,
      playing,
      isLive,
      position: position,
      speed: speed,
    );
  }

  bool get _hasEpisodes {
    return hasEpisodes?.call() ??
        _findIntroController()?.hasEpisodes ??
        _hasEpisodesByHeroTag();
  }

  void _updateState(
    AudioProcessingState state,
    bool playing,
    bool isLive, {
    required Duration position,
    required double speed,
  }) {
    final hasEpisodes = !isLive && _hasEpisodes;

    final controls = <MediaControl>[
      if (isLive) _refresh,
      if (hasEpisodes) _skipToPrevious,
      if (!isLive) _rewind,
      if (playing) _pause else _play,
      if (!isLive) _fastForward,
      if (hasEpisodes) _skipToNext,
      if (isLive) _dm,
    ];

    int playPauseIndex = controls.indexWhere(
      (c) => c.action == MediaAction.play || c.action == MediaAction.pause,
    );
    List<int> compactIndices;
    if (controls.length >= 3) {
      if (playPauseIndex > 0 && playPauseIndex < controls.length - 1) {
        compactIndices = [
          playPauseIndex - 1,
          playPauseIndex,
          playPauseIndex + 1,
        ];
      } else {
        compactIndices = [0, 1, 2];
      }
    } else {
      compactIndices = List.generate(controls.length, (i) => i);
    }
    playbackState.add(
      playbackState.value.copyWith(
        processingState: state,
        updatePosition: position,
        speed: speed,
        controls: controls,
        androidCompactActionIndices: compactIndices,
        repeatMode: repeatMode,
        playing: playing,
        systemActions: {
          MediaAction.seek,
          if (!isLive && hasEpisodes) MediaAction.skipToPrevious,
          if (!isLive) MediaAction.rewind,
          if (!isLive) MediaAction.fastForward,
          if (!isLive && hasEpisodes) MediaAction.skipToNext,
        },
      ),
    );
    if (Platform.isAndroid &&
        (AndroidHelper.isPipMode ||
            PlPlayerController.instance?.isAutoEnterPip == true)) {
      AndroidHelper.updatePipActions(
        PlatformDispatcher.instance.engineId!,
        isLive,
        playing,
      );
    }
  }

  /// 应用侧循环模式变化时同步给播控中心
  void updateRepeatMode(PlayRepeat repeat) {
    final mode = switch (repeat) {
      PlayRepeat.singleCycle => AudioServiceRepeatMode.one,
      PlayRepeat.listCycle => AudioServiceRepeatMode.all,
      _ => AudioServiceRepeatMode.none,
    };
    if (mode == repeatMode) return;
    repeatMode = mode;
    playbackState.add(playbackState.value.copyWith(repeatMode: mode));
  }

  @override
  Future<void> setRepeatMode(AudioServiceRepeatMode repeatMode) async {
    this.repeatMode = repeatMode;
    playbackState.add(playbackState.value.copyWith(repeatMode: repeatMode));
    final repeat = switch (repeatMode) {
      AudioServiceRepeatMode.one => PlayRepeat.singleCycle,
      AudioServiceRepeatMode.all => PlayRepeat.listCycle,
      _ => PlayRepeat.listOrder,
    };
    await onRepeatModeChanged?.call(repeat);
  }

  void onVideoDetailChange(
    dynamic data,
    int cid,
    String herotag, {
    String? artist,
    String? cover,
  }) {
    if (!enableBackgroundPlay) return;
    currentHeroTag = herotag;
    // if (kDebugMode) {
    //   debugPrint('当前调用栈为：');
    //   debugPrint(StackTrace.current);
    // }
    if (data == null) return;
    unawaited(
      _handleVideoDetailChange(
        data,
        cid,
        herotag,
        artist: artist,
        cover: cover,
      ),
    );
  }

  /// 优先复用项目图片缓存（cached_network_image_ce）中的封面文件并返回
  /// file:// 本地 URI：audio_service 对 file:// 的 artUri 会直接使用本地
  /// 文件，不会再走其内置的 flutter_cache_manager（DefaultCacheManager）
  /// 重新下载并写入 libCachedImageData。仅当该封面从未被加载过时才经
  /// CE 缓存管理器下载一次，之后均命中缓存。
  ///
  /// 使用与详情页播放器封面相同的压缩率（硬编码为60）
  /// 生成 URL：两者一致才能命中同一缓存 key，复用详情页已缓存的封面文件。
  Future<Uri> _artUriFromCache(String? cover) async {
    var url = ImageUtils.thumbnailUrl(cover, 60);
    if (url.isEmpty) return Uri();
    // Windows SMTC 弹窗由 shell 进程渲染，仅支持系统内置解码器，WebP 会静默不显示，
    // 将图床处理参数的 .webp 后缀换为 .jpg（由图床转码），其他平台维持原状
    if (Platform.isWindows && url.contains('@') && url.endsWith('.webp')) {
      url = '${url.substring(0, url.length - '.webp'.length)}.jpg';
    }
    try {
      final file = await CacheManager.manager.getSingleFile(url);
      return file.absolute.uri;
    } catch (_) {
      return Uri.parse(url);
    }
  }

  Future<void> _handleVideoDetailChange(
    dynamic data,
    int cid,
    String herotag, {
    String? artist,
    String? cover,
  }) async {
    late final id = '$cid$herotag';
    final MediaItem mediaItem;
    switch (data) {
      case VideoDetailData(:final pages):
        if (pages != null && pages.length > 1) {
          final current = pages.firstWhereOrNull((e) => e.cid == cid);
          mediaItem = MediaItem(
            id: id,
            title: current?.part ?? '',
            artist: data.owner?.name,
            duration: Duration(seconds: current?.duration ?? 0),
            artUri: await _artUriFromCache(data.pic),
          );
        } else {
          mediaItem = MediaItem(
            id: id,
            title: data.title ?? '',
            artist: data.owner?.name,
            duration: Duration(seconds: data.duration ?? 0),
            artUri: await _artUriFromCache(data.pic),
          );
        }
      case EpisodeItem():
        mediaItem = MediaItem(
          id: id,
          title: data.showTitle ?? data.longTitle ?? data.title ?? '',
          artist: artist,
          duration: data.from == 'pugv'
              ? Duration(seconds: data.duration ?? 0)
              : Duration(milliseconds: data.duration ?? 0),
          artUri: await _artUriFromCache(data.cover),
        );
      case RoomInfoH5Data():
        mediaItem = MediaItem(
          id: id,
          title: data.roomInfo?.title ?? '',
          artist: data.anchorInfo?.baseInfo?.uname,
          artUri: await _artUriFromCache(data.roomInfo?.cover),
          isLive: true,
          // 设置直播间时长为0，解决鸿蒙因时长为null而不显示媒体组件
          duration: Duration.zero,
        );
      case Part():
        mediaItem = MediaItem(
          id: id,
          title: data.part ?? '',
          artist: artist,
          duration: Duration(seconds: data.duration ?? 0),
          artUri: await _artUriFromCache(cover),
        );
      case DetailItem(:final arc):
        mediaItem = MediaItem(
          id: id,
          title: arc.title,
          artist: data.owner.name,
          duration: Duration(seconds: arc.duration.toInt()),
          artUri: await _artUriFromCache(arc.cover),
        );
      case BiliDownloadEntryInfo():
        final coverFile = File(
          path.join(data.entryDirPath, PathUtils.coverName),
        );
        final artUri = coverFile.existsSync()
            ? coverFile.absolute.uri
            : await _artUriFromCache(data.cover);
        mediaItem = MediaItem(
          id: id,
          title: data.showTitle,
          artist: data.ownerName,
          duration: Duration(milliseconds: data.totalTimeMilli),
          artUri: artUri,
        );
      default:
        return;
    }
    _item
      ..removeWhere((item) => item.id == id || item.id.endsWith(herotag))
      ..add(mediaItem);
    setMediaItem(mediaItem);
  }

  void onVideoDetailDispose(String herotag) {
    if (!enableBackgroundPlay) return;

    if (_item.isNotEmpty) {
      _item.removeWhere((item) => item.id.endsWith(herotag));
    }
    if (currentHeroTag != herotag) {
      // 鸿蒙后台播放：仍有其他播放页的媒体项时回退到最近的一项
      if (_item.isNotEmpty) {
        setMediaItem(_item.last);
        playbackState.add(
          playbackState.value.copyWith(processingState: .ready, playing: false),
        );
      }
      return;
    }
    _clearCurrentSession(clearItems: false);
  }

  void clearIfNeeded() {
    if (!enableBackgroundPlay) return;
    if (_item.isEmpty) clear();
  }

  void clear() {
    if (!enableBackgroundPlay) return;
    _lastPos = null;
    _lastConfig = null;
    _clearCurrentSession();
  }
}

const _refresh = MediaControl(
  androidIcon: 'drawable/ic_player_refresh',
  label: 'Refresh',
  action: .custom,
  customAction: CustomMediaAction(name: 'ACTION_REFRESH'),
);

const _dm = MediaControl(
  androidIcon: 'drawable/ic_state_danmaku',
  label: 'Danmaku',
  action: .custom,
  customAction: CustomMediaAction(name: 'ACTION_DM'),
);

const _play = MediaControl(
  androidIcon: 'drawable/ic_player_play',
  label: 'Play',
  action: .play,
);

const _pause = MediaControl(
  androidIcon: 'drawable/ic_player_pause',
  label: 'Pause',
  action: .pause,
);

const _rewind = MediaControl(
  androidIcon: 'drawable/ic_player_rewind_10s',
  label: 'Rewind',
  action: .rewind,
);

const _fastForward = MediaControl(
  androidIcon: 'drawable/ic_player_fast_forward_10s',
  label: 'Fast Forward',
  action: .fastForward,
);
