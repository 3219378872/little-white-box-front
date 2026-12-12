import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

/// 只有一个确认按钮的提示框，用于无需用户抉择、只需知晓的阻断性说明（如发帖时图片上传失败）。
Future<void> showAppAlert({
  required BuildContext context,
  required String title,
  required String message,
  String actionLabel = '知道了',
}) async {
  await _showMessage(context, title, message, actionLabel);
}

/// 二次确认；返回 true 表示确认。
Future<bool> showAppConfirm({
  required BuildContext context,
  required String title,
  required String message,
  required String confirmLabel,
  String cancelLabel = '取消',
}) => _showMessage(
  context,
  title,
  message,
  confirmLabel,
  cancelLabel: cancelLabel,
);

// 仅主按钮返回 true。取消、点遮罩或使用返回键都视为未确认。
Future<bool> _showMessage(
  BuildContext context,
  String title,
  String message,
  String actionLabel, {
  String? cancelLabel,
}) async {
  final confirmed = await showFDialog<bool>(
    context: context,
    builder: (context, style, animation) => FDialog(
      style: style,
      animation: animation,
      semanticsLabel: title,
      builder: (context, style) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DefaultTextStyle.merge(
              style: style.titleTextStyle,
              child: Text(title),
            ),
            const SizedBox(height: 12),
            DefaultTextStyle.merge(
              style: style.bodyTextStyle,
              child: Text(message),
            ),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (cancelLabel != null) ...[
                  FButton(
                    key: const Key('app-confirm-cancel'),
                    size: .sm,
                    variant: .outline,
                    mainAxisSize: MainAxisSize.min,
                    onPress: () => Navigator.of(context).pop(),
                    child: Text(cancelLabel),
                  ),
                  const SizedBox(width: 8),
                ],
                FButton(
                  key: cancelLabel == null ? null : const Key('app-confirm-ok'),
                  size: .sm,
                  mainAxisSize: MainAxisSize.min,
                  onPress: () => Navigator.of(context).pop(true),
                  child: Text(actionLabel),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
  return confirmed == true;
}
