part of 'mock_router.dart';

// Agent 授权状态；种子用户默认已授权，未播种的用户视为未授权。
Map<String, dynamic> _consentOf(int userId) {
  return _copyMap(
    _agentConsent[userId] ??
        {
          'granted': false,
          'grantedAt': 0,
          'revokedAt': 0,
          'consentVersion': 0,
          'currentVersion': 2,
        },
  );
}

// 记忆列表，可按 target（memory 为 Agent 记忆、user 为用户画像）过滤，并附各分区容量。
Map<String, dynamic> _listMemory(int userId, String? target) {
  final items = [
    for (final item
        in _assistantMemories[userId] ?? const <Map<String, dynamic>>[])
      if (target == null || target.isEmpty || item['target'] == target)
        _copyMap(item),
  ];
  return {'items': items, 'capacities': _memoryCapacities(userId)};
}

// 各分区已用字符数与上限，供记忆页展示容量条。
List<Map<String, dynamic>> _memoryCapacities(int userId) {
  final items = _assistantMemories[userId] ?? const <Map<String, dynamic>>[];
  int used(String target) => items
      .where((item) => item['target'] == target)
      .fold<int>(0, (total, item) => total + '${item['content']}'.length);
  return [
    {'target': 'memory', 'used': used('memory'), 'limit': 2200},
    {'target': 'user', 'used': used('user'), 'limit': 1375},
  ];
}

// 新增记忆条目，并记录一条可撤销的变更。
Map<String, dynamic> _addMemory(int userId, Map<String, dynamic> body) {
  final target = body['target']?.toString() ?? '';
  final content = body['content']?.toString().trim() ?? '';
  if (target != 'memory' && target != 'user') {
    throw const _MockBiz(400, 2, '参数错误');
  }
  if (content.isEmpty) throw const _MockBiz(400, 2, '参数错误');
  final nowMs = DateTime.now().millisecondsSinceEpoch;
  final entry = {
    'id': _nextMemoryId++,
    'target': target,
    'content': content,
    'version': 1,
    'createdAtMs': nowMs,
    'updatedAtMs': nowMs,
  };
  _assistantMemories.putIfAbsent(userId, () => []).add(entry);
  return _recordMemoryChange(userId, after: entry);
}

// 修改与删除共享所有权和版本检查。删除优先读取 URL 中的版本，批量操作从请求体读取。
Map<String, dynamic> _editMemory(
  int userId,
  int id,
  Map<String, dynamic> body, {
  required bool remove,
  int? version,
}) {
  final items = _assistantMemories[userId];
  final index = items?.indexWhere((item) => item['id'] == id) ?? -1;
  if (items == null || index < 0) throw const _MockBiz(404, 4, '资源不存在');
  final current = items[index];
  final expected = version ?? (body['version'] as num?)?.toInt();
  if (expected != null && expected != current['version']) {
    throw const _MockBiz(409, 2008, '版本冲突');
  }
  if (remove) {
    return _recordMemoryChange(userId, before: items.removeAt(index));
  }
  items[index] = {
    ...current,
    'content': body['content']?.toString() ?? current['content'],
    'version': (current['version'] as num).toInt() + 1,
    'updatedAtMs': DateTime.now().millisecondsSinceEpoch,
  };
  return _recordMemoryChange(userId, before: current, after: items[index]);
}

// 批量操作与单条操作走同一条写入路径，保留失败前已提交的结果。
Map<String, dynamic> _batchMemory(int userId, Map<String, dynamic> body) {
  final ops = body['ops'];
  if (ops is! List || ops.isEmpty) throw const _MockBiz(400, 2, '参数错误');
  final entries = <Map<String, dynamic>>[];
  final changeIds = <int>[];
  for (final raw in ops.whereType<Map>()) {
    final op = Map<String, dynamic>.from(raw);
    final result = switch (op['op']) {
      'add' => _addMemory(userId, op),
      'replace' || 'remove' => _editMemory(
        userId,
        (op['id'] as num).toInt(),
        op,
        remove: op['op'] == 'remove',
      ),
      _ => throw const _MockBiz(400, 2, '参数错误'),
    };
    if (result['entry'] case final Map<String, dynamic> entry) {
      entries.add(entry);
    }
    changeIds.add(result['changeId'] as int);
  }
  return {'entries': entries, 'changeIds': changeIds};
}

typedef _MemoryChange = ({
  Map<String, dynamic>? before,
  Map<String, dynamic>? after,
});

// 写入总是替换整个条目。新增没有前值，删除没有后值。
Map<String, dynamic> _recordMemoryChange(
  int userId, {
  Map<String, dynamic>? before,
  Map<String, dynamic>? after,
}) {
  assert(before != null || after != null);
  final changeId = _nextChangeId++;
  _assistantMemoryChanges[(userId, changeId)] = (before: before, after: after);
  return {'changeId': changeId, if (after != null) 'entry': _copyMap(after)};
}

// 按用户和变更 ID 一次性取出快照，其他用户的撤销请求不会消耗该快照。
Map<String, dynamic> _undoMemory(int userId, int changeId) {
  final change = _assistantMemoryChanges.remove((userId, changeId));
  if (change == null) throw const _MockBiz(404, 4, '资源不存在');
  final items = _assistantMemories[userId]!;
  final (:before, :after) = change;
  if (after != null) items.removeWhere((item) => item['id'] == after['id']);
  if (before != null) items.add(before);
  return _copyMap(before ?? after!);
}
