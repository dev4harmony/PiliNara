import 'dart:convert';

import 'package:PiliPlus/build_config.dart';
import 'package:PiliPlus/common/constants.dart';
import 'package:PiliPlus/http/constants.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/sponsor_block_api.dart';
import 'package:PiliPlus/models/common/sponsor_block/post_segment_model.dart';
import 'package:PiliPlus/models/common/sponsor_block/segment_type.dart';
import 'package:PiliPlus/models_new/sponsor_block/segment_item.dart';
import 'package:PiliPlus/models_new/sponsor_block/user_info.dart';
import 'package:PiliPlus/utils/accounts/account.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kDebugMode;

class SponsorBlockServerNode {
  final String url;
  final String name;
  final String role;
  final String? region;
  final String? mode;

  const SponsorBlockServerNode({
    required this.url,
    required this.name,
    required this.role,
    this.region,
    this.mode,
  });

  String get displaySubtitle {
    final parts = <String>[
      role == 'primary' ? '主站' : '镜像',
      if (region != null && region!.isNotEmpty) region!,
      if (mode != null && mode!.isNotEmpty) mode!,
    ];
    return '${parts.join(' · ')}\n$url';
  }
}

/// BiliFlashDrop (https://github.com/BilibiliSponsorBlock/plugin)
/// Server API (https://github.com/BilibiliSponsorBlock/server)
abstract final class SponsorBlock {
  static String get blockServer => Pref.blockServer;

  static final options = Options(
    followRedirects: true,
    headers: kDebugMode
        ? null
        : {
            'origin': Constants.appName,
            'x-ext-version': BuildConfig.versionName,
          },
    extra: const {'account': NoAccount()},
    validateStatus: (status) => true,
  );

  static String? _cachedRawUserId;
  static String? _cachedPublicUserId;

  static String _normalizeServer(String server) =>
      server.trim().replaceFirst(RegExp(r'/+$'), '');

  static String _videoIdHashPrefix(String bvid) =>
      sha256.convert(utf8.encode(bvid)).toString().substring(0, 4);

  /// Matches BiliFlashDrop `getHash(userID, 5000)` to avoid sending raw userID in GET queries.
  static String _hashUserId(String userId) {
    if (_cachedRawUserId == userId && _cachedPublicUserId != null) {
      return _cachedPublicUserId!;
    }
    var hashHex = userId;
    for (var i = 0; i < 5000; i++) {
      hashHex = sha256.convert(utf8.encode(hashHex)).toString();
    }
    _cachedRawUserId = userId;
    _cachedPublicUserId = hashHex;
    return hashHex;
  }

  static Error getErrMsg(Response res) {
    String statusMessage = switch (res.statusCode) {
      200 => '意料之外的响应',
      400 => '参数错误',
      403 => '被自动审核机制拒绝',
      404 => '未找到数据',
      405 => '重复投票',
      409 => '重复提交',
      429 => '提交太快（触发速率控制）',
      500 => '服务器无法获取信息',
      -1 => res.data['message'].toString(), // DioException
      _ => res.statusMessage ?? res.statusCode.toString(),
    };
    if (res.statusCode != null && res.statusCode != -1) {
      final data = res.data;
      if (res.statusCode == 200 ||
          (data is String && data.isNotEmpty && data.length < 200)) {
        statusMessage = '$statusMessage：$data';
      }
    }
    return Error(statusMessage, code: res.statusCode);
  }

  static String _api(String url, {String? server}) =>
      '${_normalizeServer(server ?? blockServer)}/api/$url';

  static bool _isRetryableNodeFailure(Response res) {
    final code = res.statusCode;
    return code == null || code == -1 || code == 408 || code >= 500;
  }

  static List<String> _readServerCandidates() {
    final primary = _normalizeServer(blockServer);
    final candidates = <String>[
      if (primary.isNotEmpty) primary,
    ];
    for (final fallback in HttpString.sponsorBlockFallbackUrls) {
      final normalized = _normalizeServer(fallback);
      if (normalized.isNotEmpty && !candidates.contains(normalized)) {
        candidates.add(normalized);
      }
    }
    return candidates;
  }

  static Future<Response> _getWithFallback(
    String path, {
    Map<String, dynamic>? queryParameters,
  }) async {
    Response? lastRes;
    for (final server in _readServerCandidates()) {
      final res = await Request().get(
        _api(path, server: server),
        queryParameters: queryParameters,
        options: options,
      );
      lastRes = res;
      if (!_isRetryableNodeFailure(res)) {
        return res;
      }
    }
    return lastRes!;
  }

  static bool _matchesCid(dynamic rawCid, String targetCid) {
    if (rawCid == null) return true;
    final cidStr = rawCid.toString();
    return cidStr.isEmpty || cidStr == targetCid;
  }

  static Future<LoadingState<List<SegmentItemModel>>> getSkipSegments({
    required String bvid,
    required int cid,
  }) async {
    final hashPrefix = _videoIdHashPrefix(bvid);
    final res = await _getWithFallback(
      '${SponsorBlockApi.skipSegments}/$hashPrefix',
    );

    if (res.statusCode == 200) {
      if (res.data case final List list) {
        final cidStr = cid.toString();
        final matchedSegments = <SegmentItemModel>[];
        for (final entry in list) {
          if (entry is Map && entry['videoID'] == bvid) {
            final segments = entry['segments'];
            if (segments is List) {
              for (final seg in segments) {
                if (seg is Map<String, dynamic> &&
                    _matchesCid(seg['cid'], cidStr)) {
                  matchedSegments.add(SegmentItemModel.fromJson(seg));
                }
              }
            }
            break;
          }
        }
        if (matchedSegments.isNotEmpty) {
          return Success(matchedSegments);
        }
        return const Error('未找到数据', code: 404);
      }
    }
    return getErrMsg(res);
  }

  static Future<LoadingState<void>> voteOnSponsorTime({
    required String uuid,
    int? type,
    SegmentType? category,
  }) async {
    assert((type == null) != (category == null));
    final res = await Request().post(
      _api(SponsorBlockApi.voteOnSponsorTime),
      queryParameters: {
        'UUID': uuid,
        'type': ?type,
        'category': ?(category != null
            ? SegmentType.normalizeForSubmit(category)
            : null),
        'userID': Pref.blockUserID,
      },
      options: options,
    );
    return res.statusCode == 200 ? const Success(null) : getErrMsg(res);
  }

  static Future<LoadingState<void>> viewedVideoSponsorTime(String uuid) async {
    final res = await Request().post(
      _api(SponsorBlockApi.viewedVideoSponsorTime),
      queryParameters: {'UUID': uuid},
      options: options,
    );
    return res.statusCode == 200 ? const Success(null) : getErrMsg(res);
  }

  static Future<LoadingState<void>> uptimeStatus() async {
    final readyRes = await Request().get(
      _api(SponsorBlockApi.ready),
      options: options,
    );
    if (readyRes.statusCode == 200) {
      return const Success(null);
    }
    // Fallback to legacy /api/status/uptime if a custom server does not expose /api/ready.
    if (readyRes.statusCode == 404) {
      final res = await Request().get(
        _api(SponsorBlockApi.uptimeStatus),
        options: options,
      );
      if (res.statusCode == 200 &&
          ((res.data is String && Utils.isStringNumeric(res.data)) ||
              res.data is num)) {
        return const Success(null);
      }
      return getErrMsg(res);
    }
    return getErrMsg(readyRes);
  }

  static Future<LoadingState<UserInfo>> userInfo(
    List<String> query, {
    String? userId,
  }) async {
    final effectiveUserId = userId ?? Pref.blockUserID;
    final res = await _getWithFallback(
      SponsorBlockApi.userInfo,
      queryParameters: {
        'publicUserID': _hashUserId(effectiveUserId),
        'values': jsonEncode(query),
      },
    );
    if (res.statusCode == 200 && res.data is Map<String, dynamic>) {
      return Success(UserInfo.fromJson(res.data));
    }
    return getErrMsg(res);
  }

  static Future<LoadingState<List<SegmentItemModel>>> postSkipSegments({
    required String bvid,
    required int cid,
    required double videoDuration,
    required List<PostSegmentModel> segments,
  }) async {
    final res = await Request().post(
      _api(SponsorBlockApi.skipSegments),
      data: {
        'videoID': bvid,
        'cid': cid.toString(),
        'userID': Pref.blockUserID,
        'userAgent': kDebugMode
            ? Constants.userAgent
            : '${Constants.appName}/${BuildConfig.versionName}',
        'videoDuration': videoDuration,
        'segments': segments
            .map(
              (item) => {
                'segment': [item.segment.first, item.segment.second],
                'category': SegmentType.normalizeForSubmit(item.category),
                'actionType': item.actionType.name,
              },
            )
            .toList(),
      },
      options: options,
    );

    if (res.statusCode == 200) {
      if (res.data case final List list) {
        return Success(list.map((i) => SegmentItemModel.fromJson(i)).toList());
      }
    }
    return getErrMsg(res);
  }

  /// {
  ///   "bvID": string,     // B站视频BVID
  ///   "cid": string,      // 视频CID
  ///   "ytbID": string,    // YouTube视频ID
  ///   "UUID": string,     // 绑定记录的UUID（不是视频中片段的UUID，是绑定记录本身的UUID）
  ///   "votes": int,       // 绑定记录的投票数
  ///   "locked": bool/int, // 绑定记录是否锁定
  /// }
  static Future<LoadingState<String>> getPortVideo({
    required String bvid,
    required int cid,
  }) async {
    final hashPrefix = _videoIdHashPrefix(bvid);
    final res = await _getWithFallback(
      '${SponsorBlockApi.portVideo}/$hashPrefix',
    );

    if (res.statusCode == 200) {
      final cidStr = cid.toString();
      if (res.data case final List list) {
        for (final entry in list) {
          if (entry is Map &&
              entry['bvID'] == bvid &&
              _matchesCid(entry['cid'], cidStr)) {
            if (entry['ytbID'] case String ytbId when ytbId.isNotEmpty) {
              return Success(ytbId);
            }
          }
        }
        return const Error('未找到数据', code: 404);
      }
      if (res.data case final Map<String, dynamic> data) {
        if (data['ytbID'] case String ytbId when ytbId.isNotEmpty) {
          return Success(ytbId);
        }
      }
    }
    return getErrMsg(res);
  }

  static Future<LoadingState<String>> postPortVideo({
    required String bvid,
    required int cid,
    required String ytbId,
    required int videoDuration,
  }) async {
    final res = await Request().post(
      _api(SponsorBlockApi.portVideo),
      data: {
        'bvID': bvid,
        'cid': cid.toString(),
        'ytbID': ytbId,
        'userID': Pref.blockUserID,
        'biliDuration': videoDuration,
        'userAgent': kDebugMode
            ? Constants.userAgent
            : '${Constants.appName}/${BuildConfig.versionName}',
      },
      options: options,
    );

    if (res.statusCode == 200) {
      if (res.data case final Map<String, dynamic> data) {
        if (data['UUID'] case String uuid) {
          return Success(uuid);
        }
      }
    }
    return getErrMsg(res);
  }

  static Future<List<SponsorBlockServerNode>> getServerNodes() async {
    final nodes = <String, SponsorBlockServerNode>{};

    void addNode(SponsorBlockServerNode node) {
      final url = _normalizeServer(node.url);
      if (url.isEmpty) return;
      final existing = nodes[url];
      if (existing == null) {
        nodes[url] = SponsorBlockServerNode(
          url: url,
          name: node.name,
          role: node.role,
          region: node.region,
          mode: node.mode,
        );
      } else {
        nodes[url] = SponsorBlockServerNode(
          url: url,
          name: existing.name.isNotEmpty && existing.name != '主站'
              ? existing.name
              : node.name,
          role: existing.role == 'primary' || node.role == 'primary'
              ? 'primary'
              : node.role,
          region: existing.region ?? node.region,
          mode: existing.mode ?? node.mode,
        );
      }
    }

    try {
      final res = await Request().get(
        HttpString.sponsorBlockMirrorNodesUrl,
        options: options,
      );
      if (res.statusCode == 200 && res.data is Map) {
        final rawNodes = (res.data as Map)['nodes'];
        if (rawNodes is List) {
          for (final item in rawNodes) {
            if (item is! Map) continue;
            if (item['online'] == false || item['ready'] == false) continue;
            final url = item['url']?.toString() ?? '';
            if (url.isEmpty) continue;
            final role = (item['type'] ?? item['role']) == 'primary'
                ? 'primary'
                : 'mirror';
            final name = item['name']?.toString().trim() ?? '';
            addNode(
              SponsorBlockServerNode(
                url: url,
                name: name.isNotEmpty ? name : url,
                role: role,
              ),
            );
          }
        }
      }
    } catch (_) {}

    try {
      final res = await Request().get(
        HttpString.sponsorBlockServerCatalogUrl,
        options: options,
      );
      dynamic payload = res.data;
      if (payload is String) {
        payload = jsonDecode(payload);
      }
      if (res.statusCode == 200 && payload is Map) {
        final rawServers = payload['servers'];
        if (rawServers is List) {
          for (final item in rawServers) {
            if (item is! Map) continue;
            final url = item['url']?.toString() ?? '';
            if (url.isEmpty) continue;
            final role = item['role'] == 'primary' ? 'primary' : 'mirror';
            final region = item['region']?.toString().trim();
            final mode = item['mode']?.toString().trim();
            final provider = item['provider'] is Map
                ? (item['provider'] as Map)['name']?.toString().trim()
                : null;
            final owner = item['owner']?.toString().trim();
            final name = (provider != null && provider.isNotEmpty)
                ? provider
                : (owner != null && owner.isNotEmpty ? owner : url);
            addNode(
              SponsorBlockServerNode(
                url: url,
                name: name,
                role: role,
                region: region,
                mode: mode,
              ),
            );
          }
        }
      }
    } catch (_) {}

    for (final url in HttpString.sponsorBlockFallbackUrls) {
      addNode(
        SponsorBlockServerNode(
          url: url,
          name: '官方主站',
          role: 'primary',
        ),
      );
    }

    final result = nodes.values.toList()
      ..sort((a, b) {
        final aPrimary = a.role == 'primary';
        final bPrimary = b.role == 'primary';
        if (aPrimary != bPrimary) return aPrimary ? -1 : 1;
        return a.url.compareTo(b.url);
      });
    return result;
  }
}
