import 'package:material_ui/material_ui.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';

/// 鸿蒙缓存导出的加载动画。
///
/// 与 Android 的导出弹窗分开的原因：Android 的进度来自 `exportEntry` 的字节级
/// 回调，进度条真实推进；鸿蒙是一次原生调用（合成与入相册都在原生），Dart 侧
/// 拿不到中间进度，只能用不确定进度条，否则会一直停在 0% 像卡死。

const _tag = 'download-export';

/// 弹出导出加载动画。批量时额外显示「第几条 / 共几条」。
void showCacheExportLoading({
  required String title,
  int? current,
  int? total,
}) {
  SmartDialog.show(
    tag: _tag,
    clickMaskDismiss: false,
    builder: (_) => _CacheExportLoadingDialog(
      title: title,
      current: current,
      total: total,
    ),
    maskColor: Colors.black.withValues(alpha: 0.35),
  );
}

/// 关闭加载动画。必须先关再提示结果，否则 toast 会被弹窗遮住。
Future<void> dismissCacheExportLoading() => SmartDialog.dismiss(tag: _tag);

class _CacheExportLoadingDialog extends StatelessWidget {
  const _CacheExportLoadingDialog({
    required this.title,
    this.current,
    this.total,
  });

  final String title;
  final int? current;
  final int? total;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Material(
        color: theme.colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(28),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                total == null ? '正在导出' : '正在导出 ($current/$total)',
                style: TextStyle(
                  fontSize: 14,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 16,
                  color: theme.colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 16),
              // 原生合成期间没有可上报的进度，用不确定态表达「正在进行」。
              LinearProgressIndicator(
                year2023: true,
                value: null,
                minHeight: 4,
                borderRadius: BorderRadius.circular(2),
                color: theme.colorScheme.primary,
                backgroundColor: theme.colorScheme.surfaceContainerHighest,
              ),
              const SizedBox(height: 6),
              Text(
                '合成中',
                style: TextStyle(
                  fontSize: 12,
                  color: theme.colorScheme.outline,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
