import 'dart:async';

import 'package:xiaobaihe_app/core/state/app_provider_scope.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xiaobaihe_app/features/auth/application/auth_notifier.dart';
import 'package:xiaobaihe_app/features/message/application/conversation_list_notifier.dart';
import 'package:xiaobaihe_app/features/message/application/message_dependencies.dart';
import 'package:xiaobaihe_app/features/message/application/message_providers.dart';
import 'package:xiaobaihe_app/features/message/application/message_thread_notifier.dart';
import 'package:xiaobaihe_app/features/message/application/unread_summary_notifier.dart';
import 'package:xiaobaihe_app/features/message/data/message_models.dart';
import 'package:xiaobaihe_app/features/message/data/message_repository.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('a failed send retries with the same idempotency key', () async {
    final repository = _RetryMessageSource();
    var keyIndex = 0;
    final notifier = MessageThreadNotifier(
      repository: repository,
      conversationId: 8,
      targetUserId: 7,
      currentUserId: 1,
      createKey: () => 'key-${++keyIndex}',
      loadImmediately: false,
    );

    expect(await notifier.send('hello'), isFalse);
    expect(await notifier.retryFailed(), isTrue);
    expect(repository.commands.map((item) => item.idempotencyKey), [
      'key-1',
      'key-1',
    ]);
    expect(notifier.state.messages.single.id, 101);

    expect(await notifier.send('next'), isTrue);
    expect(repository.commands.last.idempotencyKey, 'key-2');
  });

  test(
    'loads older messages before the current page without duplicates',
    () async {
      final repository = _PagedMessageSource();
      final notifier = MessageThreadNotifier(
        repository: repository,
        conversationId: 8,
        targetUserId: 7,
        currentUserId: 1,
        loadImmediately: false,
      );

      await notifier.loadInitial();
      await notifier.loadOlder();

      expect(notifier.state.messages.map((item) => item.id), [1, 2, 3]);
      expect(repository.lastIds, [0, 2]);
      expect(repository.markReadCalls, 1);
      expect(notifier.state.hasMore, isFalse);
    },
  );

  test('loads the unread summary and exposes both counters', () async {
    final notifier = UnreadSummaryNotifier(
      repository: _UnreadMessageSource(),
      loadImmediately: false,
    );

    await notifier.refresh();

    expect(notifier.state.summary.messageUnread, 5);
    expect(notifier.state.summary.notificationUnread, 2);
    expect(notifier.state.error, isNull);
  });

  test(
    'sending during initial load preserves history, cursor and read receipt',
    () async {
      final repository = _SendDuringLoadSource();
      final notifier = MessageThreadNotifier(
        repository: repository,
        conversationId: 8,
        targetUserId: 7,
        currentUserId: 1,
        loadImmediately: false,
      );

      final load = notifier.loadInitial();
      await pumpEventQueue();
      expect(await notifier.send('new message'), isTrue);

      repository.pendingLoad.complete(
        MessagePage(messages: [message(1)], hasMore: true),
      );
      await load;

      expect(notifier.state.messages.map((m) => m.id), [1, 99]);
      expect(notifier.state.messages.last.content, 'new message');
      expect(
        notifier.state.messages.last.createdAt,
        greaterThan(1000000000000),
      );
      expect(notifier.state.hasMore, isTrue);
      expect(notifier.state.isLoading, isFalse);
      expect(repository.markReadCalls, 1);
    },
  );

  test(
    'history owns metadata when it contains the newly sent message',
    () async {
      final repository = _SendDuringLoadSource();
      final notifier = MessageThreadNotifier(
        repository: repository,
        conversationId: 8,
        targetUserId: 7,
        currentUserId: 1,
        loadImmediately: false,
      );
      addTearDown(notifier.dispose);
      final load = notifier.loadInitial();
      await notifier.send('new message');
      repository.pendingLoad.complete(
        MessagePage(messages: [message(1), message(99)], hasMore: false),
      );
      await load;
      expect(notifier.state.messages.map((m) => m.id), [1, 99]);
      expect(notifier.state.messages.last.createdAt, 99);
    },
  );

  test('翻页期间标记已读，迟到的重复会话不会还原未读数', () async {
    final first = Completer<ConversationPage>();
    final second = Completer<ConversationPage>();
    final repo = _DelayedConversationSource([first, second]);
    final notifier = ConversationListNotifier(
      repository: repo,
      loadImmediately: false,
    );
    addTearDown(notifier.dispose);
    final initial = notifier.loadInitial();
    final previous = _conversationPage(1).conversations;
    first.complete(ConversationPage(conversations: previous, total: 2));
    await initial;

    final next = notifier.loadMore();
    notifier.markConversationRead('1');
    await notifier.loadMore();
    expect(repo.calls, 2);
    second.complete(
      ConversationPage(
        conversations: [...previous, ..._conversationPage(2).conversations],
        total: 2,
      ),
    );
    await next;
    expect(notifier.state.conversations.map((c) => (c.id, c.unreadCount)), [
      (1, 0),
      (2, 2),
    ]);
    expect(notifier.state.hasMore, isFalse);
  });

  test(
    'account switch replaces conversations and ignores the old response',
    () async {
      final first = Completer<ConversationPage>();
      final second = Completer<ConversationPage>();
      final repository = _DelayedConversationSource([first, second]);
      final container = createAppProviderContainer(
        overrides: [messageRepositoryProvider.overrideWithValue(repository)],
      );
      addTearDown(container.dispose);
      final auth = container.read(authNotifierProvider.notifier);
      await auth.onLoginSuccess(1, 'access-a', refreshToken: 'refresh-a');
      final subscription = container.listen(
        conversationListProvider,
        (_, _) {},
        fireImmediately: true,
      );
      addTearDown(subscription.close);
      await pumpEventQueue();
      expect(repository.calls, 1);

      await auth.onLoginSuccess(2, 'access-b', refreshToken: 'refresh-b');
      await pumpEventQueue();
      expect(repository.calls, 2);

      second.complete(_conversationPage(2));
      await pumpEventQueue();
      expect(
        container.read(conversationListProvider).conversations.single.id,
        2,
      );

      first.complete(_conversationPage(1));
      await pumpEventQueue();
      expect(
        container.read(conversationListProvider).conversations.single.id,
        2,
      );
    },
  );
}

ConversationPage _conversationPage(int id) => ConversationPage(
  conversations: [
    ConversationSummary(
      id: id,
      targetUserId: id + 10,
      targetUserName: 'user $id',
      targetUserAvatar: '',
      lastMessage: 'message $id',
      lastMessageTime: id,
      unreadCount: id,
    ),
  ],
  total: 1,
);

DirectMessage message(int id) => DirectMessage(
  id: id,
  conversationId: 8,
  senderId: id.isEven ? 1 : 7,
  receiverId: id.isEven ? 7 : 1,
  content: 'message $id',
  msgType: 1,
  status: 0,
  createdAt: id,
);

class _RetryMessageSource implements MessageDataSource {
  final List<SendMessageCommand> commands = [];

  @override
  Future<Object> sendMessage(SendMessageCommand command) async {
    commands.add(command);
    if (commands.length == 1) throw Exception('offline');
    return 99 + commands.length;
  }

  @override
  Future<ConversationPage> getConversations({
    int page = 1,
    int pageSize = 20,
  }) => throw UnimplementedError();

  @override
  Future<MessagePage> getMessages({
    required Object conversationId,
    Object lastId = 0,
    int pageSize = 20,
  }) => throw UnimplementedError();

  @override
  Future<void> markConversationRead(Object conversationId) async {}

  @override
  Future<UnreadSummary> getUnreadSummary() => throw UnimplementedError();
}

class _PagedMessageSource implements MessageDataSource {
  final List<Object> lastIds = [];
  int markReadCalls = 0;

  @override
  Future<MessagePage> getMessages({
    required Object conversationId,
    Object lastId = 0,
    int pageSize = 20,
  }) async {
    lastIds.add(lastId);
    return lastId == 0
        ? MessagePage(messages: [message(3), message(2)], hasMore: true)
        : MessagePage(messages: [message(2), message(1)], hasMore: false);
  }

  @override
  Future<ConversationPage> getConversations({
    int page = 1,
    int pageSize = 20,
  }) => throw UnimplementedError();

  @override
  Future<Object> sendMessage(SendMessageCommand command) =>
      throw UnimplementedError();

  @override
  Future<void> markConversationRead(Object conversationId) async {
    markReadCalls++;
  }

  @override
  Future<UnreadSummary> getUnreadSummary() => throw UnimplementedError();
}

class _UnreadMessageSource implements MessageDataSource {
  @override
  Future<UnreadSummary> getUnreadSummary() async {
    return const UnreadSummary(messageUnread: 5, notificationUnread: 2);
  }

  @override
  Future<ConversationPage> getConversations({
    int page = 1,
    int pageSize = 20,
  }) => throw UnimplementedError();

  @override
  Future<MessagePage> getMessages({
    required Object conversationId,
    Object lastId = 0,
    int pageSize = 20,
  }) => throw UnimplementedError();

  @override
  Future<void> markConversationRead(Object conversationId) =>
      throw UnimplementedError();

  @override
  Future<Object> sendMessage(SendMessageCommand command) =>
      throw UnimplementedError();
}

class _SendDuringLoadSource implements MessageDataSource {
  final pendingLoad = Completer<MessagePage>();
  int markReadCalls = 0;

  @override
  Future<MessagePage> getMessages({
    required Object conversationId,
    Object lastId = 0,
    int pageSize = 20,
  }) => pendingLoad.future;

  @override
  Future<Object> sendMessage(SendMessageCommand command) async => 99;

  @override
  Future<void> markConversationRead(Object conversationId) async {
    markReadCalls++;
  }

  @override
  Future<ConversationPage> getConversations({
    int page = 1,
    int pageSize = 20,
  }) => throw UnimplementedError();

  @override
  Future<UnreadSummary> getUnreadSummary() => throw UnimplementedError();
}

class _DelayedConversationSource implements MessageDataSource {
  final List<Completer<ConversationPage>> responses;
  int calls = 0;

  _DelayedConversationSource(this.responses);

  @override
  Future<ConversationPage> getConversations({int page = 1, int pageSize = 20}) {
    calls++;
    return responses.removeAt(0).future;
  }

  @override
  Future<MessagePage> getMessages({
    required Object conversationId,
    Object lastId = 0,
    int pageSize = 20,
  }) => throw UnimplementedError();

  @override
  Future<void> markConversationRead(Object conversationId) =>
      throw UnimplementedError();

  @override
  Future<Object> sendMessage(SendMessageCommand command) =>
      throw UnimplementedError();

  @override
  Future<UnreadSummary> getUnreadSummary() => throw UnimplementedError();
}
