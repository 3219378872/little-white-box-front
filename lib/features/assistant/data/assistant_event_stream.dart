import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../../core/api/api_exceptions.dart';
import '../../../core/api/json_int64.dart';
import '../../../sdk/api/api.dart' as sdk_api;
import '../../../sdk/api/gateway.dart' as gw;
import '../../../sdk/vars/kv.dart';
import '../../../sdk/vars/vars.dart';
import 'assistant_models.dart';

/// Assistant 事件流的连接/协议错误；[retryable] 告诉连接层能否原地续订。
class AssistantStreamException extends ApiException {
  final bool retryable;

  const AssistantStreamException(
    super.message, {
    this.retryable = true,
    super.code,
    super.detail,
  });

  @override
  String toString() => message;
}

/// Assistant run 的 SSE 客户端：负责鉴权握手、一次会话刷新重试与事件帧解码，
/// 供 [AssistantRepository.runEvents] 委托；续传游标与去重留给上层连接。
class AssistantEventStreamClient {
  final http.Client? _client;
  final String _baseUrl;
  final Future<String?> Function() _loadAccessToken;
  // 未注入 token 加载器时走 SDK 会话存储，才能做会话版本校验与刷新。
  final bool _usesStoredAccessToken;

  AssistantEventStreamClient({
    http.Client? client,
    String baseUrl = serverHost,
    Future<String?> Function()? loadAccessToken,
  }) : _client = client,
       _baseUrl = baseUrl,
       _loadAccessToken = loadAccessToken ?? _defaultAccessToken,
       _usesStoredAccessToken = loadAccessToken == null;

  // 每次发送时再取 SDK 客户端，测试或登录切换替换后立即生效。
  http.Client get _httpClient => _client ?? sdk_api.apiClient;

  /// 订阅 [runId] 在 [afterSeq] 之后的事件；流在终止事件或待答问题处正常结束，
  /// 其余提前断开都以 [AssistantStreamException] 报告。
  Stream<AssistantRunEvent> runEvents({
    required Object runId,
    Object afterSeq = 0,
  }) async* {
    if (!jsonInt64IsPositive(runId)) {
      throw const ApiException('Assistant run 标识无效');
    }
    // 握手：首个会话版本贯穿重试，期间会话被替换则放弃而不是串号。
    late http.StreamedResponse response;
    final initialContext = _usesStoredAccessToken
        ? await getTokenSessionContext()
        : null;
    for (var attempt = 1; ; attempt++) {
      final requestContext = await _buildEventsRequest(
        runId: runId,
        afterSeq: afterSeq,
        expectedSessionRevision: initialContext?.revision,
      );
      final request = requestContext.$1;
      final session = requestContext.$2;
      try {
        response = await _httpClient.send(request);
      } catch (error) {
        // 网络异常的英文原文只留在 detail，提示按类别给中文。
        final cause = ApiException.fromClientError(error);
        throw AssistantStreamException(
          '无法连接 Assistant：${cause.message}',
          detail: cause.detail,
        );
      }
      if (response.statusCode >= 200 && response.statusCode < 300) break;

      // 鉴权失败只在首轮尝试刷新一次；刷新成功后用新 token 重发。
      final body = await response.stream.bytesToString();
      final exception = _httpError(response.statusCode, body);
      if (session != null &&
          (exception.isAuthError || response.statusCode == 401)) {
        if (await sdk_api.retryAfterAuthFailure(
          session,
          canRetry: attempt == 1,
        )) {
          continue;
        }
      }
      // 服务端过载可重试；其余 4xx 是确定性失败，禁止自动重连。
      if (response.statusCode >= 500 || response.statusCode == 429) {
        throw const AssistantStreamException('Assistant 服务暂时不可用');
      }
      throw AssistantStreamException(
        exception.message,
        code: exception.code,
        retryable: false,
        detail: exception.detail,
      );
    }

    // 直接委托给变换后的响应流。取消订阅不必等服务器再发送一帧。
    yield* _events(response.stream);
  }

  // 组装带续传游标与鉴权头的 GET；同时返回所用会话快照供失败时刷新。
  Future<(http.Request, SessionTokenSnapshot?)> _buildEventsRequest({
    required Object runId,
    required Object afterSeq,
    int? expectedSessionRevision,
  }) async {
    final seq = _asInt(afterSeq);
    final path = gw.assistantRunEventsPath(jsonInt64Id(runId));
    final uri = apiUri(seq > 0 ? '$path?afterSeq=$seq' : path, host: _baseUrl);
    final request = http.Request('GET', uri);
    request.headers.addAll({
      'Accept': 'text/event-stream',
      'Cache-Control': 'no-cache',
    });
    if (seq > 0) {
      request.headers['Last-Event-ID'] = '$seq';
    }
    final context = _usesStoredAccessToken
        ? await getTokenSessionContext()
        : null;
    if (context != null && context.revision != expectedSessionRevision) {
      throw const ApiException('请求会话已变化，请重试');
    }
    final session = context?.snapshot;
    final token =
        (_usesStoredAccessToken
                ? session?.tokens.accessToken
                : await _loadAccessToken())
            ?.trim() ??
        '';
    if (token.isNotEmpty) {
      request.headers['Authorization'] = sdk_api.bearerAuthorization(token);
    }
    return (request, session);
  }

  // 每条连接持有自己的分帧状态。终止事件立即关闭，流尾仍交付最后一帧。
  static Stream<AssistantRunEvent> _events(Stream<List<int>> bytes) {
    final data = <String>[];
    final settled = <String>{};
    var id = '';
    var waiting = false;

    void fail(
      Object error,
      StackTrace trace,
      EventSink<AssistantRunEvent> sink,
    ) {
      final failure = switch (error) {
        AssistantStreamException e => e,
        FormatException() || JsonUnsupportedObjectError() =>
          const AssistantStreamException('Assistant 返回了无效事件', retryable: false),
        _ => AssistantStreamException(
          'Assistant 连接中断，请重试',
          detail: error.toString(),
        ),
      };
      sink
        ..addError(failure, trace)
        ..close();
    }

    // 返回 true 表示已终止。迟到的 pending 副本不能覆盖另一个待答问题。
    bool flush(EventSink<AssistantRunEvent> sink) {
      if (data.isEmpty) return false;
      try {
        final event = _parseEvent(id, data.join('\n'));
        data.clear();
        id = '';
        if (event == null) return false;
        final question = event.questionRequest;
        if (event.type == AssistantEventType.questionsRequired &&
            !settled.contains(question?.id)) {
          waiting = question?.isPending == true;
        }
        if (event.type == AssistantEventType.questionsResolved) waiting = false;
        if ((event.type == AssistantEventType.questionsRequired ||
                event.type == AssistantEventType.questionsResolved) &&
            question != null &&
            !question.isPending) {
          settled.add(question.id);
        }
        sink.add(event);
        if (!event.isTerminal) return false;
        sink.close();
      } catch (error, trace) {
        fail(error, trace, sink);
      }
      return true;
    }

    return bytes
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .transform(
          StreamTransformer.fromHandlers(
            handleData: (line, sink) {
              if (line.isEmpty) {
                flush(sink);
              } else if (line.startsWith('id:')) {
                id = line.substring(3).trim();
              } else if (line.startsWith('data:')) {
                data.add(line.substring(line.startsWith('data: ') ? 6 : 5));
              }
            },
            handleError: fail,
            handleDone: (sink) {
              if (flush(sink)) return;
              if (!waiting) {
                sink.addError(
                  const AssistantStreamException('Assistant 连接意外中断'),
                );
              }
              sink.close();
            },
          ),
        );
  }

  static AssistantRunEvent? _parseEvent(String id, String data) {
    if (data.trim().isEmpty) return null;
    final json = decodeApiJson(data);
    if (json is! Map<String, dynamic>) {
      throw const FormatException('assistant event is not an object');
    }
    // 连接失败不推进 seq，也不把 run 判为失败。
    if (json['type'] == 'transport_error') {
      final error = json['error'];
      if (error is! Map ||
          error['message'] is! String ||
          json['retryable'] is! bool) {
        throw const FormatException('invalid assistant transport error');
      }
      throw AssistantStreamException(
        error['message'] as String,
        retryable: json['retryable'] as bool,
      );
    }
    if (id.isNotEmpty) json['seq'] ??= int.tryParse(id) ?? 0;
    final event = AssistantRunEvent.fromJson(json);
    return event.type == AssistantEventType.unknown ? null : event;
  }

  // 把握手失败的响应体转成 ApiException：无业务码的英文文本（代理错误页等）由
  // ApiException.http 换成中文，原文截断后只留在 detail。
  static ApiException _httpError(int statusCode, String body) {
    try {
      final decoded = decodeApiJson(body);
      if (decoded is Map) {
        final codeValue = decoded['code'];
        final message =
            decoded['message'] ??
            decoded['msg'] ??
            decoded['error'] ??
            'Assistant 请求失败';
        return ApiException.http(
          message.toString(),
          code: codeValue is int ? codeValue : null,
        );
      }
    } catch (_) {
      // 解析失败时落到下方的有界纯文本错误。
    }
    final normalized = body.trim();
    if (normalized.isEmpty) {
      return ApiException('Assistant 请求失败 (HTTP $statusCode)');
    }
    return ApiException.http(
      normalized.substring(0, normalized.length.clamp(0, 200)),
    );
  }

  // 续传游标可能是 int 或字符串编码的 int64，统一解析为 int。
  static int _asInt(Object? value) {
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  // 未注入加载器时的默认 token 来源：SDK 持久化的会话。
  static Future<String?> _defaultAccessToken() async {
    return (await getTokens())?.accessToken;
  }
}
