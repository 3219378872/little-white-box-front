import 'dart:async';

import 'package:flutter_riverpod/legacy.dart';

import '../../../core/api/api_exceptions.dart';
import '../../../core/api/json_int64.dart';
import '../../../core/collections/unique_by.dart';
import '../../../core/state/pagination.dart';
import '../data/message_models.dart';
import '../data/message_repository.dart';

/// 会话列表页的分页快照；[hasMore] 由已加载条数与服务端总数推导。
class ConversationListState {
  final List<ConversationSummary> conversations;
  final PageLoad? loading;
  bool get isLoading => loading == PageLoad.initial;
  bool get isLoadingMore => loading == PageLoad.more;

  /// 已加载到的页码，翻页时据此请求下一页。
  final int page;

  /// 服务端返回的会话总数。
  final int total;

  /// 最近一次加载失败的提示；列表为空时页面整体显示错误态。
  final String? error;

  const ConversationListState({
    this.conversations = const [],
    this.loading,
    this.page = 0,
    this.total = 0,
    this.error,
  });

  bool get hasMore => conversations.length < total;

  ConversationListState _withStatus({PageLoad? loading, String? error}) {
    return ConversationListState(
      conversations: conversations,
      page: page,
      total: total,
      loading: loading,
      error: error,
    );
  }
}

/// 私信会话列表：首屏/刷新与翻页共用一代计数，刷新会让在途翻页结果作废。
class ConversationListNotifier extends StateNotifier<ConversationListState> {
  final MessageDataSource _repository;
  final int pageSize;
  int _generation = 0;

  ConversationListNotifier({
    required MessageDataSource repository,
    this.pageSize = 20,
    bool loadImmediately = true,
  }) : _repository = repository,
       super(const ConversationListState()) {
    if (loadImmediately) unawaited(loadInitial());
  }

  Future<void> loadInitial() => _load(more: false);
  Future<void> loadMore() => _load(more: true);

  Future<void> _load({required bool more}) async {
    if (more && (!state.hasMore || state.loading != null)) return;
    final generation = more ? _generation : ++_generation;
    final page = more ? state.page + 1 : 1;
    state = state._withStatus(loading: more ? PageLoad.more : PageLoad.initial);
    try {
      final result = await _repository.getConversations(
        page: page,
        pageSize: pageSize,
      );
      if (!mounted || generation != _generation) return;
      // 等待翻页时可能有会话已读，合并到当前列表以保留最新的未读数。
      state = ConversationListState(
        conversations: uniqueBy(
          more
              ? [...state.conversations, ...result.conversations]
              : result.conversations,
          (item) => jsonInt64Id(item.id),
        ),
        page: page,
        total: result.total,
      );
    } catch (error) {
      if (!mounted || generation != _generation) return;
      state = state._withStatus(error: friendlyErrorMessage(error));
    }
  }

  void markConversationRead(Object conversationId) {
    final id = jsonInt64Id(conversationId);
    state = ConversationListState(
      page: state.page,
      total: state.total,
      loading: state.loading,
      error: state.error,
      conversations: [
        for (final conversation in state.conversations)
          if (jsonInt64Id(conversation.id) == id)
            ConversationSummary(
              id: conversation.id,
              targetUserId: conversation.targetUserId,
              targetUserName: conversation.targetUserName,
              targetUserAvatar: conversation.targetUserAvatar,
              lastMessage: conversation.lastMessage,
              lastMessageTime: conversation.lastMessageTime,
              unreadCount: 0,
            )
          else
            conversation,
      ],
    );
  }
}
