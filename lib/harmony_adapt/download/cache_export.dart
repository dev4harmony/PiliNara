import 'dart:io' show Platform;

import 'package:PiliPlus/harmony_adapt/download/cache_export_dialog.dart';
import 'package:PiliPlus/harmony_adapt/harmony_channel.dart';
import 'package:PiliPlus/models_new/download/bili_download_entry_info.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:os_type/os_type.dart';

/// 缓存导出在鸿蒙上的实现。
///
/// 与 Android 的差异：Android 是把缓存目录整份拷到公共 Download 目录，鸿蒙
/// 则把缓存的音视频轨合成单个 mp4 并存入系统相册。合成与落盘全在原生
/// （AVCodec Kit 解封装 + 封装，见 ohos/entry/src/main/ets/media/CacheExport.ets），
/// Dart 侧只负责挑出选中的缓存目录、驱动加载动画、按结果提示。

/// 鸿蒙是否接管导出。Android 保持既有的「拷贝到 Download」行为。
bool get isHarmonyExport => OS.isHarmony && !Platform.isAndroid;

/// 导出选中的缓存：弹加载动画 → 等原生 → 关动画 → 按结果 toast。
Future<void> exportCacheOnHarmony(
  Iterable<BiliDownloadEntryInfo> entries,
) async {
  final items = entries.toList(growable: false);
  if (items.isEmpty) return;

  final dirs = [
    for (final entry in items)
      if (entry.entryDirPath.isNotEmpty) entry.entryDirPath,
  ];
  if (dirs.isEmpty) {
    SmartDialog.showToast('选中的缓存不可用');
    return;
  }

  final total = dirs.length;
  showCacheExportLoading(
    title: items.first.showTitle,
    current: total > 1 ? 1 : null,
    total: total > 1 ? total : null,
  );

  String? error;
  try {
    await HarmonyChannel.exportCacheToAlbum(dirs);
  } catch (e) {
    // 原生把失败原因放在 PlatformException.message（result.error 的第二个参数），
    // 直接透出比套一层 Dart 异常更接近真实原因。
    error = e is PlatformException ? e.message ?? e.code : '$e';
  } finally {
    await dismissCacheExportLoading();
  }

  if (error != null) {
    SmartDialog.showToast('导出失败：$error');
  } else {
    SmartDialog.showToast(total > 1 ? '已导出 $total 个视频到相册' : '已导出到相册');
  }
}
