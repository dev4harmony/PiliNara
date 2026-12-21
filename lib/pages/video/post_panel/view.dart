import 'dart:async';
import 'dart:math';

import 'package:PiliPlus/common/widgets/button/icon_button.dart';
import 'package:PiliPlus/common/widgets/loading_widget/loading_widget.dart';
import 'package:PiliPlus/common/widgets/pair.dart';
import 'package:PiliPlus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliPlus/common/widgets/view_insets_safe_area.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/sponsor_block.dart';
import 'package:PiliPlus/models/common/sponsor_block/action_type.dart';
import 'package:PiliPlus/models/common/sponsor_block/post_segment_model.dart';
import 'package:PiliPlus/models/common/sponsor_block/segment_type.dart';
import 'package:PiliPlus/pages/common/slide/common_slide_page.dart';
import 'package:PiliPlus/pages/video/controller.dart';
import 'package:PiliPlus/pages/video/post_panel/popup_menu_text.dart';
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/utils/duration_utils.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';

class PostPanel extends CommonSlidePage {
  const PostPanel({
    super.key,
    super.enableSlide,
    required this.videoDetailController,
    required this.plPlayerController,
  });

  final VideoDetailController videoDetailController;
  final PlPlayerController plPlayerController;

  @override
  State<PostPanel> createState() => _PostPanelState();

  static void updateSegment({
    required bool isFirst,
    required PostSegmentModel item,
    required double value,
  }) {
    if (isFirst) {
      item.segment.first = value;
    } else {
      item.segment.second = value;
    }
    if (item.category == SegmentType.poi_highlight ||
        item.actionType == ActionType.full) {
      item.segment.second = value;
      if (item.category == SegmentType.poi_highlight &&
          item.savedRange != null &&
          value >= item.savedRange!.$2) {
        item.savedRange = null;
      }
    } else {
      item.savedRange = null;
    }
  }

  static void _syncSegmentForActionChange({
    required PostSegmentModel item,
    required ActionType previousAction,
    required ActionType nextAction,
    required double Function() currentPos,
  }) {
    if (previousAction == nextAction) return;

    final wasRanged =
        previousAction != ActionType.full && previousAction != ActionType.poi;
    final isRanged =
        nextAction != ActionType.full && nextAction != ActionType.poi;

    if (wasRanged && item.segment.second > item.segment.first) {
      item.savedRange = (item.segment.first, item.segment.second);
    } else if (previousAction == ActionType.poi &&
        nextAction == ActionType.full &&
        item.savedRange == null &&
        item.segment.first > 0) {
      item.savedRange = (item.segment.first, item.segment.first);
    }

    if (nextAction == ActionType.full) {
      updateSegment(isFirst: true, item: item, value: 0);
      return;
    }

    if (nextAction == ActionType.poi) {
      final point = previousAction == ActionType.full
          ? (item.savedRange?.$1 ?? currentPos())
          : item.segment.first;
      item.segment.first = point;
      item.segment.second = point;
      return;
    }

    if (isRanged) {
      final saved = item.savedRange;
      if (previousAction == ActionType.full && saved != null) {
        item.segment.first = saved.$1;
        item.segment.second = saved.$2;
      } else if (previousAction == ActionType.poi &&
          saved != null &&
          saved.$2 > item.segment.first) {
        item.segment.second = saved.$2;
      }
      if (item.segment.first == item.segment.second) {
        final pos = currentPos();
        if (pos > item.segment.first) {
          item.segment.second = pos;
        }
      }
    }
  }

  static Widget segmentWidget(
    ThemeData theme, {
    required PostSegmentModel item,
    required double Function() currentPos, // get real-time pos
    required double videoDuration,
  }) {
    Widget segment(bool isFirst) => Builder(
      builder: (context) {
        String value = DurationUtils.formatDuration(
          isFirst ? item.segment.first : item.segment.second,
        );
        return Row(
          spacing: 5,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '${isFirst ? '开始' : '结束'}: $value',
            ),
            iconButton(
              context: context,
              size: 26,
              tooltip: '设为当前',
              icon: const Icon(Icons.my_location),
              onPressed: () {
                updateSegment(
                  isFirst: isFirst,
                  item: item,
                  value: currentPos(),
                );
                (context as Element).markNeedsBuild();
              },
            ),
            iconButton(
              context: context,
              size: 26,
              tooltip: isFirst ? '视频开头' : '视频结尾',
              icon: isFirst
                  ? const Icon(Icons.first_page)
                  : const Icon(Icons.last_page),
              onPressed: () {
                updateSegment(
                  isFirst: isFirst,
                  item: item,
                  value: isFirst ? 0 : videoDuration,
                );
                (context as Element).markNeedsBuild();
              },
            ),
            iconButton(
              context: context,
              size: 26,
              tooltip: '编辑',
              icon: const Icon(Icons.edit),
              onPressed: () async {
                String initV = value;
                final String? res;
                final textField = TextFormField(
                  initialValue: value,
                  autofocus: true,
                  textInputAction: .done,
                  onChanged: (value) => initV = value,
                  decoration: PlatformUtils.isMobile
                      ? const InputDecoration(
                          border: .none,
                          isDense: true,
                          contentPadding: .zero,
                        )
                      : null,
                  onFieldSubmitted: (value) => Get.back(result: initV),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[\d:.]+')),
                  ],
                );
                if (PlatformUtils.isDesktop || (MediaQuery.sizeOf(context).shortestSide >= 600)) {
                  res = await showDialog<String>(
                    context: context,
                    builder: (context) => AlertDialog(
                      content: textField,
                      title: Text(
                        '${isFirst ? '开始' : '结束'}: ',
                        style: const TextStyle(fontSize: 16),
                      ),
                      contentPadding: const .fromLTRB(24, 6, 24, 16),
                      actions: [
                        TextButton(
                          onPressed: Get.back,
                          child: Text(
                            '取消',
                            style: TextStyle(color: theme.colorScheme.outline),
                          ),
                        ),
                        TextButton(
                          onPressed: () => Get.back(result: initV),
                          child: const Text('确定'),
                        ),
                      ],
                    ),
                  );
                } else {
                  res = await showModalBottomSheet<String>(
                    context: context,
                    useSafeArea: true,
                    isScrollControlled: true,
                    constraints: const BoxConstraints(maxWidth: 450),
                    builder: (context) {
                      final colorScheme = ColorScheme.of(context);
                      return Padding(
                        padding: const .symmetric(horizontal: 16, vertical: 10),
                        child: ViewInsetsSafeArea(
                          child: SafeArea(
                            bottom: true,
                            child: Row(
                              spacing: 10,
                              mainAxisSize: .min,
                              children: [
                                Text('${isFirst ? '开始' : '结束'}: '),
                                Expanded(child: textField),
                                iconButton(
                                  size: 34,
                                  iconSize: 19,
                                  tooltip: '取消',
                                  onPressed: Get.back,
                                  iconColor: colorScheme.outline,
                                  bgColor: colorScheme.onInverseSurface,
                                  icon: const Icon(Icons.clear),
                                ),
                                iconButton(
                                  size: 34,
                                  iconSize: 19,
                                  tooltip: '确定',
                                  onPressed: () => Get.back(result: initV),
                                  iconColor: colorScheme.onSecondaryContainer,
                                  bgColor: colorScheme.secondaryContainer,
                                  icon: const Icon(Icons.check),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  );
                }
                if (res != null) {
                  try {
                    List<num> split = res
                        .split(':')
                        .reversed
                        .map(num.parse)
                        .toList();
                    double duration = 0;
                    for (int i = 0; i < split.length; i++) {
                      duration += split[i] * pow(60, i);
                    }
                    if (duration <= videoDuration) {
                      updateSegment(
                        isFirst: isFirst,
                        item: item,
                        value: duration,
                      );
                      (context as Element).markNeedsBuild();
                    }
                  } catch (e) {
                    if (kDebugMode) debugPrint(e.toString());
                  }
                }
              },
            ),
          ],
        );
      },
    );

    if (item.category != SegmentType.poi_highlight) {
      return Wrap(
        runSpacing: 8,
        spacing: 16,
        children: [segment(true), segment(false)],
      );
    }
    return segment(true);
  }
}

class _PostPanelState extends State<PostPanel>
    with SingleTickerProviderStateMixin, CommonSlideMixin {
  late final VideoDetailController videoDetailController =
      widget.videoDetailController;
  late final PlPlayerController plPlayerController = widget.plPlayerController;
  late final List<PostSegmentModel> list = videoDetailController.postList;

  double get videoDuration => plPlayerController.durationInMilliseconds / 1000;

  double currentPos() => plPlayerController.positionInMilliseconds / 1000;

  late double bottom;

  @override
  Widget buildPage() {
    return SimpleScaffold(
      appBar: AppBar(
        primary: false,
        toolbarHeight: 45,
        automaticallyImplyLeading: false,
        titleSpacing: 16,
        title: const Text('提交片段'),
        actions: [
          iconButton(
            size: 32,
            context: context,
            tooltip: '添加片段',
            onPressed: () {
              setState(() {
                list.insert(
                  0,
                  PostSegmentModel(
                    segment: Pair(
                      first: 0,
                      second: currentPos(),
                    ),
                    category: SegmentType.sponsor,
                    actionType: ActionType.skip,
                  ),
                );
              });
            },
            icon: const Icon(Icons.add),
          ),
          const SizedBox(width: 10),
          iconButton(
            size: 32,
            context: context,
            tooltip: '关闭',
            onPressed: Get.back,
            icon: const Icon(Icons.close),
          ),
          const SizedBox(width: 16),
        ],
      ),
      body: enableSlide ? slideList() : buildList(),
      fab: list.isEmpty
          ? null
          : Padding(
              padding: .only(
                right: kFloatingActionButtonMargin,
                bottom: kFloatingActionButtonMargin + bottom,
              ),
              child: FloatingActionButton(
                tooltip: '提交',
                onPressed: () => showDialog(
                  context: context,
                  builder: (context) => AlertDialog(
                    title: const Text('确定无误再提交'),
                    actions: [
                      TextButton(
                        onPressed: Get.back,
                        child: Text(
                          '取消',
                          style: TextStyle(color: theme.colorScheme.outline),
                        ),
                      ),
                      TextButton(
                        onPressed: _onPost,
                        child: const Text('确定提交'),
                      ),
                    ],
                  ),
                ),
                child: const Icon(Icons.check),
              ),
            ),
    );
  }

  late Key _key;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final controller = PrimaryScrollController.of(context);
    _key = ValueKey(controller.hashCode);
    bottom = MediaQuery.viewPaddingOf(context).bottom;
  }

  @override
  Widget buildList() {
    if (list.isEmpty) {
      return scrollableError;
    }
    return ListView.builder(
      key: _key,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.only(bottom: 88 + bottom),
      itemCount: list.length,
      itemBuilder: (context, index) {
        return _buildItem(index, list[index]);
      },
    );
  }

  Future<void> _onPost() async {
    Get.back();
    final res = await SponsorBlock.postSkipSegments(
      bvid: videoDetailController.bvid,
      cid: videoDetailController.cid.value,
      videoDuration: videoDuration,
      segments: list,
    );

    if (res case Success(:final response)) {
      Get.back();
      SmartDialog.showToast('提交成功');
      list.clear();
      videoDetailController.handleSBData(response);
      if (videoDetailController.blockListener == null) {
        videoDetailController.initSkip();
      }
    } else {
      SmartDialog.showToast('提交失败: $res');
    }
  }

  Widget _buildItem(int index, PostSegmentModel item) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          width: double.infinity,
          margin: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 5,
          ),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: theme.colorScheme.onInverseSurface,
            borderRadius: const BorderRadius.all(Radius.circular(12)),
          ),
          child: Builder(
            builder: (context) => Column(
              spacing: 8,
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (item.actionType != ActionType.full)
                  PostPanel.segmentWidget(
                    theme,
                    item: item,
                    currentPos: currentPos,
                    videoDuration: videoDuration,
                  ),
                Wrap(
                  runSpacing: 8,
                  spacing: 16,
                  children: [
                    PopupMenuText(
                      title: '分类',
                      value: () => item.category,
                      onSelected: (e) {
                        bool flag = false;
                        final previousAction = item.actionType;
                        if (item.category == SegmentType.exclusive_access ||
                            item.category == SegmentType.aigc ||
                            item.category == SegmentType.poi_highlight ||
                            e == SegmentType.exclusive_access ||
                            e == SegmentType.aigc ||
                            e == SegmentType.poi_highlight) {
                          flag = true;
                        }
                        item.category = e;
                        List<ActionType> constraintList = e.toActionType;
                        if (!constraintList.contains(item.actionType)) {
                          item.actionType = constraintList.first;
                          flag = true;
                        }
                        PostPanel._syncSegmentForActionChange(
                          item: item,
                          previousAction: previousAction,
                          nextAction: item.actionType,
                          currentPos: currentPos,
                        );
                        if (flag) {
                          (context as Element).markNeedsBuild();
                        }
                        return flag;
                      },
                      itemBuilder: (context) => SegmentType.values
                          .map(
                            (e) =>
                                PopupMenuItem(value: e, child: Text(e.title)),
                          )
                          .toList(),
                      getSelectTitle: (category) => category.title,
                    ),
                    PopupMenuText(
                      title: '行为类别',
                      value: () => item.actionType,
                      onSelected: (e) {
                        final previousAction = item.actionType;
                        final flag =
                            previousAction == ActionType.full ||
                            e == ActionType.full ||
                            previousAction == ActionType.poi ||
                            e == ActionType.poi;
                        item.actionType = e;
                        PostPanel._syncSegmentForActionChange(
                          item: item,
                          previousAction: previousAction,
                          nextAction: e,
                          currentPos: currentPos,
                        );
                        if (flag) {
                          (context as Element).markNeedsBuild();
                        }
                        return flag;
                      },
                      itemBuilder: (context) => ActionType.values
                          .map(
                            (e) => PopupMenuItem(
                              enabled: item.category.toActionType.contains(e),
                              value: e,
                              child: Text(e.title),
                            ),
                          )
                          .toList(),
                      getSelectTitle: (i) => i.title,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        Positioned(
          top: 0,
          right: 4,
          child: iconButton(
            context: context,
            size: 26,
            tooltip: '移除',
            icon: const Icon(Icons.clear),
            onPressed: () {
              setState(() {
                list.removeAt(index);
              });
            },
          ),
        ),
        Positioned(
          top: 0,
          left: 4,
          child: iconButton(
            context: context,
            size: 26,
            tooltip: '预览',
            icon: const Icon(Icons.preview_outlined),
            onPressed: () async {
              final player = plPlayerController.videoPlayerController;
              if (player != null) {
                final start = (item.segment.first * 1000).round();
                Future<void> seekTo() => plPlayerController.seekTo(
                  Duration(milliseconds: (item.segment.second * 1000).round()),
                );
                if (start <= 0) {
                  seekTo();
                  if (!player.state.playing) {
                    await plPlayerController.play();
                  }
                  return;
                }
                final seek = max(0, start - 2000);
                await plPlayerController.seekTo(Duration(milliseconds: seek));
                if (!player.state.playing) {
                  await plPlayerController.play();
                }
                if (start > seek) {
                  final posSub = player.stream.position.listen(
                    null,
                    cancelOnError: true,
                  );
                  final timer = Timer(
                    const Duration(seconds: 10),
                    posSub.cancel,
                  );
                  final duration = Duration(milliseconds: start);
                  posSub.onData((pos) {
                    if (pos >= duration) {
                      seekTo();
                      timer.cancel();
                      posSub.cancel();
                    }
                  });
                } else {
                  seekTo();
                }
              }
            },
          ),
        ),
      ],
    );
  }
}
