import '../../sdk/api/api.dart';

/// 由仓储自行校验响应字段的接口直接读取网关 data 对象。
class V2ApiClient {
  const V2ApiClient();

  Future<Map<String, dynamic>> get(
    String path, {
    Map<String, Object?> query = const {},
  }) => apiRequest('GET', path, _raw, query: _nonEmpty(query));

  /// 绑定发起时的会话版本，避免账号切换后以另一身份提交。
  Future<Map<String, dynamic>> post(
    String path,
    Map<String, dynamic> body, {
    int? expectedSessionRevision,
  }) => apiRequest(
    'POST',
    path,
    _raw,
    data: body,
    expectedSessionRevision: expectedSessionRevision,
  );

  Future<Map<String, dynamic>> patch(String path, Map<String, dynamic> body) =>
      apiRequest('PATCH', path, _raw, data: body);

  Future<Map<String, dynamic>> delete(
    String path, {
    Map<String, dynamic> body = const {},
    Map<String, Object?> query = const {},
  }) => apiRequest('DELETE', path, _raw, data: body, query: _nonEmpty(query));

  static Map<String, dynamic> _raw(Map<String, dynamic> data) => data;

  // V2 的可选筛选条件还要省略空串，其他接口可能用空串表示首页。
  static Map<String, Object?> _nonEmpty(Map<String, Object?> query) => {
    for (final entry in query.entries)
      if (entry.value?.toString().isNotEmpty ?? false) entry.key: entry.value,
  };
}
