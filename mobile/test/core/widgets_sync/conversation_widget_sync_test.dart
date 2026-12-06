import 'dart:async';
import 'dart:convert';
import 'package:curitalk/core/network/network.dart';
import 'package:curitalk/core/widgets_sync/conversation_widget_sync.dart';
import 'package:curitalk/core/widgets_sync/widget_launch_screen.dart';
import 'package:curitalk/features/auth/auth.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

final user = UserProfile(
  id: 'user-a',
  email: null,
  name: 'Learner',
  isActive: true,
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
);
final member = AuthSession.member(user);
const id = '550e8400-e29b-41d4-a716-446655440000';

Future<void> flush() async {
  for (var i = 0; i < 15; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Adapter adapter;
  late _Bridge bridge;
  late ProviderContainer container;
  late ConversationWidgetSync sync;
  setUp(() async {
    adapter = _Adapter();
    bridge = _Bridge();
    container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(_Auth.new),
        conversationWidgetBridgeProvider.overrideWithValue(bridge),
        apiClientProvider.overrideWithValue(
          ApiClient(
            Dio(BaseOptions(baseUrl: 'https://example.com/api/'))
              ..httpClientAdapter = adapter,
          ),
        ),
      ],
    );
    await container.read(authControllerProvider.future);
    sync = container.read(Provider((ref) => ConversationWidgetSync(ref)));
  });
  tearDown(() {
    sync.dispose();
    container.dispose();
  });

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    test('$platform registers member widget sync automatically', () async {
      debugDefaultTargetPlatformOverride = platform;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      container.read(conversationWidgetSyncProvider);
      await flush();
      expect(bridge.scopes, ['user-a|ko|en']);
      expect(bridge.snapshots, isNotEmpty);
      expect(bridge.snapshots.last['scope'], 'user-a|ko|en');
    });
  }

  test('shares conversations without fetching recommendations', () async {
    sync.accountChanged(member);
    await flush();
    expect(adapter.paths, ['conversations/']);
    expect(bridge.scopes, ['user-a|ko|en']);
    expect(bridge.snapshots.single['conversations'], [
      {'id': id, 'title': 'My topic', 'hasUnreadReply': false},
    ]);
  });
  test('shares unread replies and clears them after reading', () async {
    adapter.unread = true;
    sync.accountChanged(member);
    await flush();
    expect(
      (bridge.snapshots.last['conversations'] as List).single['hasUnreadReply'],
      true,
    );
    adapter.unread = false;
    sync.refresh();
    await flush();
    expect(
      (bridge.snapshots.last['conversations'] as List).single['hasUnreadReply'],
      false,
    );
    adapter.unread = true;
    sync.refresh();
    await flush();
    expect(
      (bridge.snapshots.last['conversations'] as List).single['hasUnreadReply'],
      true,
    );
  });

  test('locked conversations hide the badge like home', () async {
    adapter.unread = true;
    adapter.locked = true;
    sync.accountChanged(member);
    await flush();
    expect(
      (bridge.snapshots.single['conversations'] as List)
          .single['hasUnreadReply'],
      false,
    );
  });

  test('confirmed empty list includes a recommended topic', () async {
    adapter.empty = true;
    sync.accountChanged(member);
    await flush();
    expect(adapter.paths, ['conversations/', 'conversation-topics/weekly/']);
    expect(bridge.snapshots.single['topic'], {
      'id': id,
      'text': 'Weekend plans',
    });
    expect(bridge.snapshots.single['topicsLoaded'], true);
    expect(bridge.snapshots.single['topics'], hasLength(2));
  });
  test('shares every fetched page for native pagination', () async {
    adapter.multiplePages = true;
    sync.accountChanged(member);
    await flush();
    expect(adapter.paths, ['conversations/', 'conversations/']);
    expect(bridge.snapshots.single['conversations'], hasLength(2));
  });

  test(
    'partial list failure does not replace the last complete snapshot',
    () async {
      sync.accountChanged(member);
      await flush();
      adapter.multiplePages = true;
      adapter.failSecondPage = true;
      sync.refresh();
      await flush();
      expect(bridge.snapshots, hasLength(1));
    },
  );

  test('failed list fetch never writes an empty list', () async {
    sync.accountChanged(member);
    await flush();
    adapter.fail = true;
    sync.refresh();
    await flush();
    expect(bridge.snapshots, hasLength(1));
  });
  test(
    'failed recommendations preserve native cached recommendation',
    () async {
      adapter.empty = true;
      adapter.failTopics = true;
      sync.accountChanged(member);
      await flush();
      expect(bridge.snapshots.single['topicsLoaded'], false);
      expect(bridge.snapshots.single['loaded'], true);
    },
  );
  test('logout drops a late list response and clears scope', () async {
    adapter.pending = Completer<void>();
    sync.accountChanged(member);
    await flush();
    sync.accountChanged(const AuthSession.unauthenticated());
    adapter.pending!.complete();
    await flush();
    expect(bridge.scopes, ['user-a|ko|en', null]);
    expect(bridge.snapshots, isEmpty);
  });
  test(
    'initial guest clears previous installation snapshot without fetching',
    () async {
      sync.accountChanged(AuthSession.guest(user));
      await flush();
      expect(bridge.scopes, [null]);
      expect(adapter.paths, isEmpty);
    },
  );
  test('widget URLs reject wrong account, language and malformed IDs', () {
    Uri link(String scope, String value) => Uri(
      path: '/widget',
      queryParameters: {'action': 'conversation', 'scope': scope, 'id': value},
    );
    expect(
      WidgetDestination.parse(link('user-a|ko|en', id), 'user-a|ko|en').action,
      'conversation',
    );
    expect(
      WidgetDestination.parse(link('user-b|ko|en', id), 'user-a|ko|en').action,
      'home',
    );
    expect(
      WidgetDestination.parse(link('user-a|en|ko', id), 'user-a|ko|en').action,
      'home',
    );
    expect(
      WidgetDestination.parse(
        link('user-a|ko|en', '../other'),
        'user-a|ko|en',
      ).action,
      'home',
    );
    expect(
      WidgetDestination.parse(link('user-a|ko|en', id), null).action,
      'home',
    );
  });
}

class _Auth extends AuthController {
  @override
  Future<AuthSession> build() async => member;
}

class _Bridge extends ConversationWidgetBridge {
  final scopes = <String?>[];
  final snapshots = <Map<String, Object?>>[];
  @override
  Future<void> activate(String? scope) async {
    scopes.add(scope);
  }

  @override
  Future<void> write(Map<String, Object?> snapshot) async {
    snapshots.add(snapshot);
  }
}

class _Adapter implements HttpClientAdapter {
  bool empty = false, fail = false, failTopics = false;
  bool multiplePages = false, failSecondPage = false;
  bool? unread;
  bool locked = false;
  Completer<void>? pending;
  final paths = <String>[];
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    paths.add(options.path);
    if (pending != null) await pending!.future;
    final topics = options.path == 'conversation-topics/weekly/';
    if (!topics) {
      expect(options.queryParameters, {
        'limit': 100,
        'offset': options.queryParameters['offset'],
      });
    }
    if (fail ||
        topics && failTopics ||
        failSecondPage && options.queryParameters['offset'] == 1) {
      return ResponseBody.fromString('{}', 500);
    }
    return ResponseBody.fromString(
      jsonEncode({
        'success': true,
        'data': topics
            ? {
                'topics': [
                  {'id': id, 'text': 'Weekend plans'},
                  {
                    'id': '${id.substring(0, id.length - 1)}1',
                    'text': 'Favorite food',
                  },
                ],
              }
            : {
                'pagination': {
                  'has_more':
                      multiplePages && options.queryParameters['offset'] == 0,
                },
                'results': empty
                    ? []
                    : [
                        {
                          'id': options.queryParameters['offset'] == 0
                              ? id
                              : '${id.substring(0, id.length - 1)}1',
                          'title': 'My topic',
                          if (unread != null) 'has_unread_reply': unread,
                          'locked': locked,
                          'conversation_type': 'FREE_CHAT',
                          'message_count': 1,
                          'status': 'ACTIVE',
                          'updated_at': '2026-12-04T00:00:00Z',
                        },
                      ],
              },
      }),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}
