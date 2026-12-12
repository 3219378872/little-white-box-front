import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_exceptions.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../sdk/data/gateway.dart';
import '../application/ad_commands.dart';

/// 证件和创意图共用选择与上传状态。离开页面或开始下一次上传后，旧请求不能更新表单。
abstract class AdAssetFormState<T extends ConsumerStatefulWidget>
    extends ConsumerState<T> {
  Object? _pending;

  bool get uploading => _pending != null;

  Future<void> pickAndUpload(
    AdAssetUpload command, {
    required String label,
    required void Function(AdAssetResp asset, String filename) onUploaded,
  }) async {
    final file = await command.pick();
    if (file == null || !mounted) return;
    final attempt = Object();
    bool current() => mounted && _pending == attempt;
    setState(() => _pending = attempt);
    try {
      final asset = await command.upload(file, isCurrent: current);
      if (current()) setState(() => onUploaded(asset, file.name));
    } catch (error) {
      if (mounted && _pending == attempt) {
        showAppError(context, '$label上传失败：${friendlyErrorMessage(error)}');
      }
    } finally {
      if (current()) setState(() => _pending = null);
    }
  }
}
