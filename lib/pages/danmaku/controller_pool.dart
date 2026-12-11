import 'dart:async' show Timer;

import 'package:PiliPlus/pages/danmaku/controller.dart';
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:flutter/foundation.dart';

/// 弹幕控制器保活池（按 cid + 播放器实例隔离）。
///
/// 为什么需要它：`PlDanmakuController` 持有合并 isolate、已下载的段缓存和
/// 合并结果，但它的生命周期一直绑在 `PlDanmaku` 这个 State 上。而"进入应用内
/// 小窗"必然会让页面弹幕层从树上摘除：
///
/// * pop 进小窗 → 页面 dispose；
/// * didPushNext 进小窗 → `videoState = false` 使父级 Obx 返回
///   `SizedBox.shrink()`，弹幕层同样整棵卸载。
///
/// State 一销毁就 `dispose()` 控制器，于是合并 worker 的在飞任务被
/// `completeError`（`Danmaku merge worker disposed before task completion`），
/// 段缓存一并丢弃；小窗侧再新建一个空控制器，必须重新下载、重新 spawn
/// isolate、重新解析拼音字典，这段空窗期屏上无弹幕。
///
/// 保活池把交接做成引用计数：
/// * [acquire] 取用（首次取用即创建），计数 +1；
/// * [release] 归还，计数 -1；仍有持有者时**不销毁**，控制器连同 worker 与
///   段缓存继续存活，交给下一个挂载点（小窗或恢复后的页面）直接接管；
/// * 计数归零才安排退役：留一个宽限期吸收"卸载→重挂"的间隙（小窗收起动画
///   300ms 期间弹幕层尚未挂载），宽限期内重新 [acquire] 则取消退役。
///
/// 按 cid 隔离：切换视频/分P 时不会串台；旧 cid 的条目在其持有者全部归还后
/// 自行退役。
class DanmakuControllerPool {
  DanmakuControllerPool._();

  /// 卸载到重挂之间的宽限期。小窗收起动画为 300ms
  /// （`PipTransitionCoordinator.animDuration`），期间弹幕层尚未挂载，宽限期
  /// 必须覆盖它，否则保活池会在动画中途把控制器退役掉，白白重走一次冷启动。
  static const Duration _retireGrace = Duration(seconds: 2);

  static final Map<_PoolKey, _PoolEntry> _entries = <_PoolKey, _PoolEntry>{};

  /// 取用 [cid] 对应的控制器，不存在则创建。
  ///
  /// 返回的控制器可能已经带着完整的段缓存与已启动的合并 isolate —— 这正是
  /// 跨页面/小窗交接的意义所在。
  static PlDanmakuController acquire({
    required int cid,
    required PlPlayerController playerController,
    required bool isFileSource,
  }) {
    final key = _PoolKey(
      cid: cid,
      player: identityHashCode(playerController),
    );
    var entry = _entries[key];
    if (entry == null) {
      final controller = PlDanmakuController(
        cid,
        playerController,
        isFileSource,
      );
      entry = _PoolEntry(controller);
      _entries[key] = entry;
      if (kDebugMode) {
        debugPrint(
          '[DanmakuPool] create cid=$cid entry=${identityHashCode(entry)} '
          'controller=${identityHashCode(controller)}',
        );
      }
    } else {
      entry.retireTimer?.cancel();
      entry.retireTimer = null;
      if (kDebugMode) {
        debugPrint(
          '[DanmakuPool] reuse cid=$cid entry=${identityHashCode(entry)} '
          'controller=${identityHashCode(entry.controller)} '
          'merged=${entry.controller.debugMergedCount}',
        );
      }
    }
    entry.holders++;
    return entry.controller;
  }

  /// 归还控制器。
  ///
  /// 只有最后一个持有者归还、且宽限期内无人重新取用时才会真正销毁。
  static void release(PlDanmakuController controller) {
    _PoolKey? matchedKey;
    _PoolEntry? matchedEntry;
    for (final e in _entries.entries) {
      if (identical(e.value.controller, controller)) {
        matchedKey = e.key;
        matchedEntry = e.value;
        break;
      }
    }
    if (matchedKey == null || matchedEntry == null) {
      // 不在池里（理论不可达）：按老语义立即销毁，避免泄漏。
      controller.dispose();
      return;
    }
    final key = matchedKey;
    final entry = matchedEntry;
    if (entry.holders > 0) {
      entry.holders--;
    }
    if (entry.holders > 0) {
      return;
    }
    if (kDebugMode) {
      debugPrint(
        '[DanmakuPool] release cid=${key.cid} entry=${identityHashCode(entry)} '
        'grace=${_retireGrace.inMilliseconds}ms',
      );
    }
    entry.retireTimer?.cancel();
    entry.retireTimer = Timer(_retireGrace, () {
      // 宽限期内又被取用则取消退役；这里已是过期回调，二次确认计数。
      if (entry.holders > 0) {
        return;
      }
      if (identical(_entries[key], entry)) {
        _entries.remove(key);
      }
      if (kDebugMode) {
        debugPrint(
          '[DanmakuPool] retire cid=${key.cid} '
          'controller=${identityHashCode(entry.controller)}',
        );
      }
      entry.controller.dispose();
    });
  }

  @visibleForTesting
  static int get debugEntryCount => _entries.length;
}

class _PoolKey {
  const _PoolKey({required this.cid, required this.player});

  final int cid;
  final int player;

  @override
  bool operator ==(Object other) =>
      other is _PoolKey && other.cid == cid && other.player == player;

  @override
  int get hashCode => Object.hash(cid, player);
}

class _PoolEntry {
  _PoolEntry(this.controller);

  final PlDanmakuController controller;
  int holders = 0;
  Timer? retireTimer;
}
