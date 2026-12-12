import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

import '../../sdk/vars/kv.dart';
import '../../sdk/vars/vars.dart';
import '../../sdk/api/api.dart' as sdk_api;
import 'api_exceptions.dart';
import 'json_int64.dart';

/// Multipart POST 上传，用于文件上传场景。
///
/// [contentType] 为该 part 的 MIME，如 `image/jpeg`；服务端常对此做白名单校验。
/// 认证失败时尝试换发令牌并恰好重试一次，与传输层行为一致。
///
/// 文件来源二选一：小文件直接给 [bytes]，大文件给 [openRead] 与 [length] 流式发送
/// （每次重试都会重新打开流）。[isCurrent] 由调用方提供，返回 false 时放弃本次上传
/// 且不交付结果；[decodeData] 把网关信封中的 `data` 解成业务类型，缺字段时抛带中文
/// 文案的 [ApiException]，其余解码异常统一按「无法识别的数据」处理。
Future<T> apiPostMultipart<T>({
  required String path,
  required String fieldName,
  required String filename,
  List<int>? bytes,
  Stream<List<int>> Function()? openRead,
  int? length,
  Map<String, String> fields = const {},
  bool Function()? isCurrent,
  required T Function(Map<String, dynamic>) decodeData,
  String contentType = 'application/octet-stream',
  Duration timeout = const Duration(seconds: 60),
}) async {
  if (bytes == null && (openRead == null || length == null)) {
    throw const ApiException('缺少上传文件');
  }
  try {
    // 以发起时的会话 revision 为准：期间登出或换号都中止，不把文件传到别的账号下。
    final initialContext = await getTokenSessionContext();
    for (var attempt = 1; ; attempt++) {
      if (isCurrent != null && !isCurrent()) {
        throw const ApiException('上传已取消');
      }
      final context = attempt == 1
          ? initialContext
          : await getTokenSessionContext();
      if (context.revision != initialContext.revision) {
        throw const ApiException('请求会话已变化，请重试');
      }
      final session = context.snapshot;
      final tokens = session?.tokens;
      // 超时时通过 abortTrigger 真正中断底层连接，而不只是丢弃 Future。
      final abort = Completer<void>();
      final req = http.AbortableMultipartRequest(
        'POST',
        apiUri(path),
        abortTrigger: abort.future,
      );
      if (tokens != null && tokens.accessToken.trim().isNotEmpty) {
        req.headers['Authorization'] = sdk_api.bearerAuthorization(
          tokens.accessToken,
        );
      }
      req.fields.addAll(fields);
      req.files.add(
        bytes != null
            ? http.MultipartFile.fromBytes(
                fieldName,
                bytes,
                filename: filename,
                contentType: MediaType.parse(contentType),
              )
            : http.MultipartFile(
                fieldName,
                openRead!(),
                length!,
                filename: filename,
                contentType: MediaType.parse(contentType),
              ),
      );

      final rp = await sdk_api.apiClient
          .send(req)
          .then(http.Response.fromStream)
          .timeout(
            timeout,
            onTimeout: () {
              if (!abort.isCompleted) abort.complete();
              throw TimeoutException('upload deadline exceeded');
            },
          );
      final respBody = utf8.decode(rp.bodyBytes);

      final decoded = tryDecodeApiJson(respBody);

      if (rp.statusCode < 200 || rp.statusCode >= 300) {
        // 依次兼容网关与中间层常见的错误消息字段。
        int? code;
        String msg = 'http ${rp.statusCode}';
        if (decoded is Map<String, dynamic>) {
          code = decoded['code'] as int?;
          final errMsg =
              decoded['message'] ??
              decoded['msg'] ??
              decoded['desc'] ??
              decoded['error'];
          if (errMsg != null) msg = errMsg.toString();
        }

        final ex = ApiException.http(msg, code: code);
        if (session != null &&
            (ex.isAuthError || (code == null && rp.statusCode == 401))) {
          if (await sdk_api.retryAfterAuthFailure(
            session,
            canRetry: attempt == 1,
          )) {
            continue;
          }
        }
        throw ex;
      }
      // 成功响应也要复核会话与调用方是否仍有效，过期结果按失败处理不交付。
      final latest = await getTokenSessionContext();
      if (latest.revision != initialContext.revision ||
          (isCurrent != null && !isCurrent())) {
        throw const ApiException('请求会话已变化，请重试');
      }
      final data = sdk_api.apiResponseData(decoded);
      return decodeData(data);
    }
  } on TimeoutException {
    throw const ApiException('请求超时，请重试');
  } on ApiException {
    rethrow;
  } catch (e) {
    // 网络异常与响应解码错误按类别转成中文文案，英文原文只留在 detail。
    throw ApiException.fromClientError(e);
  }
}
