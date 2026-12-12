/// 首次加载、保留当前数据刷新和追加分页互斥。
enum PageLoad { initial, refresh, more }

/// 业务层决定是否还有下一页。有的接口单独返回 hasMore，无法从游标推断。
class CursorList<T> {
  final List<T> items;
  final String cursor;
  final bool hasMore;
  final PageLoad? loading;
  final String? error;

  const CursorList({
    this.items = const [],
    this.cursor = '',
    required this.hasMore,
    this.loading,
    this.error,
  });

  bool get isLoading => loading == PageLoad.initial;
  bool get isRefreshing => loading == PageLoad.refresh;
  bool get isLoadingMore => loading == PageLoad.more;
  bool get canLoadMore => hasMore && loading == null;

  /// 开始请求或失败时保留上一页快照，以便在同一游标重试。
  CursorList<T> withStatus({PageLoad? loading, String? error}) => CursorList(
    items: items,
    cursor: cursor,
    hasMore: hasMore,
    loading: loading,
    error: error,
  );
}
