import 'dart:async';
import 'dart:convert';

import 'package:curitalk/core/network/network.dart';
import 'package:curitalk/features/auth/auth.dart';
import 'package:curitalk/features/home/application/recent_conversations_controller.dart';
import 'package:curitalk/features/home/data/api_weekly_topic_repository.dart';
import 'package:curitalk/features/home/domain/conversation_summary.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

String? conversationWidgetScope(AuthSession? session) {
  final user = session?.user;
  if (session?.isMember != true || user == null) return null;
  return '${user.id}|${user.language.nativeLanguage.code}|${user.language.targetLanguage.code}';
}

class ConversationWidgetBridge {
  const ConversationWidgetBridge();
  static const channel = MethodChannel(
    'com.morethanhuman.curitalk/conversation_widget',
  );
  Future<void> activate(String? scope) =>
      channel.invokeMethod('activate', scope);
  Future<void> write(Map<String, Object?> snapshot) =>
      channel.invokeMethod('write', jsonEncode(snapshot));
}

final conversationWidgetBridgeProvider = Provider(
  (ref) => const ConversationWidgetBridge(),
);

/// 위젯은 최근 3개만 조회해요. 계정 변경·중첩 요청의 지연 응답은 저장하지 않아요.
class ConversationWidgetSync {
  ConversationWidgetSync(this.ref);
  final Ref ref;
  int _generation = 0;
  bool _disposed = false;
  String? _scope;
  bool _initialized = false;
  Future<void> _writes = Future.value();

  void dispose() {
    _disposed = true;
    _generation++;
  }

  void accountChanged(AuthSession? session) {
    final scope = conversationWidgetScope(session);
    if (_initialized && scope == _scope) return;
    _initialized = true;
    _scope = scope;
    _generation++;
    _enqueue(() => ref.read(conversationWidgetBridgeProvider).activate(scope));
    if (scope != null) refresh();
  }

  void _enqueue(Future<void> Function() action) {
    _writes = _writes
        .then((_) async {
          if (!_disposed) await action();
        })
        .catchError((Object _) {
          /* 위젯 실패는 앱 사용을 막지 않아요. */
        });
  }

  void refresh() {
    if (_scope == null || _disposed) return;
    unawaited(_refresh(++_generation, _scope!));
  }

  Future<void> _refresh(int generation, String scope) async {
    try {
      final response = await ref
          .read(apiClientProvider)
          .get<List<ConversationSummary>>(
            'conversations/',
            diagnosticSource: 'conversation_widget',
            queryParameters: {'limit': 3, 'offset': 0},
            decodeData: (value) {
              if (value is! Map<String, dynamic> || value['results'] is! List) {
                throw const FormatException('Invalid widget conversations');
              }
              return (value['results'] as List)
                  .map(ConversationSummary.fromJson)
                  .toList();
            },
          );
      if (!_current(generation, scope)) return;
      Map<String, String>? topic;
      var topicsLoaded = false;
      if (response.data.isEmpty) {
        try {
          final topics = await ref.read(weeklyTopicRepositoryProvider).list();
          topicsLoaded = true;
          if (topics.topics.isNotEmpty) topic = topics.topics.first.toJson();
        } on Object {
          /* 추천 조회 실패에는 같은 범위의 저장된 추천을 유지해요. */
        }
      }
      if (!_current(generation, scope)) return;
      final user = ref.read(authControllerProvider).value?.user;
      final snapshot = <String, Object?>{
        'scope': scope,
        'locale': user?.appLocale ?? 'ko',
        'loaded': true,
        'updatedAt': DateTime.now().toUtc().toIso8601String(),
        'conversations': response.data
            .take(3)
            .map((c) => {'id': c.id, 'title': c.title})
            .toList(),
        'topic': topic,
        'topicsLoaded': topicsLoaded,
      };
      _enqueue(() async {
        if (_current(generation, scope)) {
          await ref.read(conversationWidgetBridgeProvider).write(snapshot);
        }
      });
    } on Object {
      /* 오류는 빈 목록이 아니에요. 마지막 성공 스냅샷을 유지해요. */
    }
  }

  bool _current(int generation, String scope) =>
      !_disposed && generation == _generation && scope == _scope;
}

final conversationWidgetSyncProvider = Provider<ConversationWidgetSync>((ref) {
  final sync = ConversationWidgetSync(ref);
  ref.onDispose(sync.dispose);
  if (defaultTargetPlatform != TargetPlatform.iOS) return sync;
  ref.listen(authControllerProvider, (_, next) {
    if (!next.isLoading && !next.hasError) sync.accountChanged(next.value);
  }, fireImmediately: true);
  ref.listen(recentConversationsControllerProvider, (_, next) {
    if (!next.isLoading && !next.hasError) sync.refresh();
  });
  return sync;
});
