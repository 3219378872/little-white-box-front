import 'package:flutter_riverpod/legacy.dart';

import '../../../core/api/json_int64.dart';
import '../../../core/collections/unique_by.dart';
import '../../../core/state/pagination.dart';
import '../../../sdk/data/gateway.dart';
import '../../auth/application/auth_notifier.dart';
import '../data/user_repository.dart';
import 'profile_dependencies.dart';

/// 个人页列表类型：用户发布的帖子或用户的收藏。
enum UserPostsListType { posts, favorites }

/// 分页 provider 的 family 键；按 int64 规范化后的用户 ID 比较，
/// 避免同一用户以数字与字符串两种形式出现时生成两个列表实例。
class UserPostsKey {
  final Object userId;
  final UserPostsListType type;
  const UserPostsKey({required this.userId, required this.type});

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is UserPostsKey &&
          jsonInt64Id(other.userId) == jsonInt64Id(userId) &&
          other.type == type);

  @override
  int get hashCode => Object.hash(jsonInt64Id(userId), type);
}

typedef UserPostsState = CursorList<PostItem>;

/// 单个用户帖子或收藏列表的游标分页状态机：首屏、续翻与保留条目的刷新。
///
/// 首屏与刷新都会递增 `_generation`，旧请求的结果在落地前被丢弃。
class UserPostsNotifier extends StateNotifier<UserPostsState> {
  final UserPostsRepository repo;
  final UserPostsKey key;
  final int pageSize;
  int _generation = 0;
  // 连续遇到被滤空的页时最多向后翻的次数，防止异常游标导致无限请求。
  static const _emptyPageAdvanceLimit = 8;

  UserPostsNotifier({required this.repo, required this.key, this.pageSize = 20})
    : super(const UserPostsState(hasMore: true));

  Future<GetPostListResp> _fetch(String cursor) => switch (key.type) {
    UserPostsListType.posts => repo.fetchUserPosts(
      userId: key.userId,
      cursor: cursor,
      pageSize: pageSize,
    ),
    UserPostsListType.favorites => repo.fetchUserFavorites(
      userId: key.userId,
      cursor: cursor,
      pageSize: pageSize,
    ),
  };

  /// 收藏会在分页之后丢掉未发布帖子。空页但还有游标时继续向后翻，
  /// 避免把「这一页被滤空」画成没有收藏或列表结束。
  Future<GetPostListResp> _fetchVisible(String cursor) async {
    var next = cursor;
    late GetPostListResp resp;
    for (var attempt = 0; attempt < _emptyPageAdvanceLimit; attempt++) {
      resp = await _fetch(next);
      if (resp.list.isNotEmpty || resp.nextCursor.isEmpty) return resp;
      // 游标没有前进时停止，避免原地反复请求同一页。
      if (resp.nextCursor == next) return resp;
      next = resp.nextCursor;
    }
    return resp;
  }

  /// 首屏与错误重试：从第一页重建列表，新一代请求使进行中的翻页与刷新失效。
  Future<void> loadInitial() => _load(PageLoad.initial);
  Future<void> refresh() => _load(PageLoad.refresh);
  Future<void> loadMore() => _load(PageLoad.more);

  Future<void> _load(PageLoad mode) async {
    final more = mode == PageLoad.more;
    final previous = state;
    if (more && !previous.canLoadMore) return;
    final generation = more ? _generation : ++_generation;
    state = previous.withStatus(loading: mode);
    try {
      final page = await _fetchVisible(more ? previous.cursor : '');
      if (!mounted || generation != _generation) return;
      state = UserPostsState(
        items: uniqueBy(
          more ? [...previous.items, ...page.list] : page.list,
          (item) => jsonInt64Id(item.id),
        ),
        cursor: page.nextCursor,
        hasMore: page.nextCursor.isNotEmpty,
      );
    } catch (error) {
      if (!mounted || generation != _generation) return;
      state = previous.withStatus(error: error.toString());
    }
  }
}

final userPostsProvider = StateNotifierProvider.autoDispose
    .family<UserPostsNotifier, UserPostsState, UserPostsKey>((ref, key) {
      ref.watch(authSessionIdentityProvider);
      final notifier = UserPostsNotifier(
        repo: ref.read(userPostsRepositoryProvider),
        key: key,
      );
      notifier.loadInitial();
      return notifier;
    });
