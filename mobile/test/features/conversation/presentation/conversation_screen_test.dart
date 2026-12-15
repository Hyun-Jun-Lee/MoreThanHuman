import 'dart:async';
import 'package:curitalk/app/theme/tokens/tokens.dart';
import 'package:curitalk/core/notifications/badge_sync_controller.dart';
import 'package:curitalk/core/notifications/ios_badge_bridge.dart';
import 'package:curitalk/core/storage/token_storage.dart';
import 'package:curitalk/app/router/app_router.dart';
import 'package:curitalk/app/theme/app_theme.dart';
import 'package:curitalk/features/conversation/conversation.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:go_router/go_router.dart';

void main() {
  testWidgets(
    'chat scrolls behind the full translucent header and opens with readable history',
    (tester) async {
      tester.view.padding = const FakeViewPadding(top: 24);
      tester.view.viewPadding = const FakeViewPadding(top: 24);
      addTearDown(tester.view.resetPadding);
      addTearDown(tester.view.resetViewPadding);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            conversationRepositoryProvider.overrideWithValue(
              _LongConversationRepository(),
            ),
          ],
          child: const MaterialApp(
            home: ConversationScreen(conversationId: 'conversation-id'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final list = find.byType(ListView);
      final header = tester.getRect(find.byType(AppBar));
      final blur = tester.getRect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.byType(BackdropFilter),
        ),
      );
      expect(blur, header);
      expect(tester.getTopLeft(list).dy, 0);
      expect(
        tester.widget<ListView>(list).padding,
        EdgeInsets.only(top: header.height),
      );
      final position = tester
          .state<ScrollableState>(
            find
                .descendant(of: list, matching: find.byType(Scrollable))
                .first,
          )
          .position;
      position.jumpTo(position.maxScrollExtent);
      await tester.pumpAndSettle();
      final oldest = find.text('Message 80');
      expect(
        tester.getTopLeft(oldest).dy,
        greaterThanOrEqualTo(header.bottom),
      );
      final distance = tester.getCenter(oldest).dy - blur.center.dy;
      position.jumpTo(position.pixels - distance);
      await tester.pumpAndSettle();
      expect(blur.contains(tester.getCenter(oldest)), isTrue);
    },
    variant: TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.iOS,
    }),
  );

  testWidgets('pending reply uses only loading and recovers automatically', (
    tester,
  ) async {
    final controller = _PendingReplyController('conversation-id');
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          conversationControllerProvider(
            'conversation-id',
          ).overrideWith(() => controller),
        ],
        child: const MaterialApp(
          home: ConversationScreen(conversationId: 'conversation-id'),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('답변 상태를 확인하고 있어요.'), findsNothing);
    expect(find.text('상태 확인'), findsNothing);
    expect(find.byType(TypingIndicator), findsOneWidget);
    final before = controller.recoveryChecks;
    await tester.pump(const Duration(seconds: 3));
    expect(controller.recoveryChecks, greaterThan(before));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    final pausedChecks = controller.recoveryChecks;
    await tester.pump(const Duration(seconds: 3));
    expect(controller.recoveryChecks, pausedChecks);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpWidget(const SizedBox());
    final disposedChecks = controller.recoveryChecks;
    await tester.pump(const Duration(seconds: 3));
    expect(controller.recoveryChecks, disposedChecks);
  });

  testWidgets(
    'only foreground published replies are read and a delayed read does not block sending',
    (tester) async {
      final repository = _ReadingRepository();
      final manager = BadgeSyncController(
        const IOSBadgeBridge(),
        _BadgeStorage(),
        () => repository,
      );
      manager.accountChanged('guest', false);
      final container = ProviderContainer(
        overrides: [
          conversationRepositoryProvider.overrideWithValue(repository),
          badgeSyncControllerProvider.overrideWithValue(manager),
        ],
      );
      addTearDown(container.dispose);
      addTearDown(manager.dispose);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.light,
            home: const ConversationScreen(conversationId: 'conversation-id'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(repository.readIds, isEmpty);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(repository.readIds, ['assistant-message-id']);
      // 읽음 HTTP 응답이 아직 없어도 다음 발화를 전송할 수 있어요.
      await container
          .read(conversationControllerProvider('conversation-id').notifier)
          .send('Next');
      expect(repository.sentTextTurns, ['Next']);
      repository.readResult.complete(0);
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'pending roleplay renders deltas and opens the saved conversation',
    (WidgetTester tester) async {
      final router = GoRouter(
        initialLocation: AppRoute.roleplayPendingPath('request-id'),
        routes: <RouteBase>[
          GoRoute(path: AppRoute.home, builder: (_, _) => const Text('Home')),
          GoRoute(
            path: '${AppRoute.roleplayPending}/:requestId',
            builder: (_, state) => PendingRoleplayScreen(
              requestId: state.pathParameters['requestId']!,
            ),
          ),
          GoRoute(
            path: '${AppRoute.conversation}/:conversationId',
            builder: (_, state) => ConversationScreen(
              conversationId: state.pathParameters['conversationId']!,
            ),
          ),
        ],
      );
      addTearDown(router.dispose);
      final container = ProviderContainer(
        overrides: [
          conversationRepositoryProvider.overrideWithValue(
            _FakeConversationRepository(),
          ),
        ],
      );
      addTearDown(container.dispose);
      container
          .read(startStreamPreviewProvider('request-id').notifier)
          .update(const StartStreamPreview(assistantText: 'Streaming welcome'));
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(
            theme: AppTheme.light,
            routerConfig: router,
          ),
        ),
      );
      await tester.pump();
      for (var tick = 0; tick < 30; tick++) {
        await tester.pump(const Duration(milliseconds: 24));
      }
      expect(find.text('Streaming welcome'), findsOneWidget);
      expect(
        tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
        AppPalette.blockLimeSoft,
      );
      expect(tester.widget<TextField>(find.byType(TextField)).enabled, isFalse);

      container
          .read(startStreamPreviewProvider('request-id').notifier)
          .update(
            const StartStreamPreview(
              assistantText: 'Streaming welcome',
              conversationId: 'conversation-id',
              isActive: false,
            ),
          );
      await tester.pumpAndSettle();
      expect(find.byType(ConversationScreen), findsOneWidget);
      expect(find.text('Streaming welcome'), findsNothing);
      expect(find.text('Hello!'), findsOneWidget);
    },
  );

  testWidgets('failed pending roleplay returns to its setup screen', (
    WidgetTester tester,
  ) async {
    final router = GoRouter(
      initialLocation: AppRoute.roleplaySetup,
      routes: <RouteBase>[
        GoRoute(
          path: AppRoute.roleplaySetup,
          builder: (_, _) => const Scaffold(body: Text('Roleplay setup')),
        ),
        GoRoute(
          path: '${AppRoute.roleplayPending}/:requestId',
          builder: (_, state) => PendingRoleplayScreen(
            requestId: state.pathParameters['requestId']!,
          ),
        ),
      ],
    );
    addTearDown(router.dispose);
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container
        .read(startStreamPreviewProvider('request-id').notifier)
        .update(const StartStreamPreview(assistantText: 'Incomplete welcome'));
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
      ),
    );
    router.push(AppRoute.roleplayPendingPath('request-id'));
    await tester.pump();
    for (var tick = 0; tick < 30; tick++) {
      await tester.pump(const Duration(milliseconds: 24));
    }
    expect(find.text('Incomplete welcome'), findsOneWidget);

    container
        .read(startStreamPreviewProvider('request-id').notifier)
        .update(const StartStreamPreview(isActive: false, hasFailed: true));
    await tester.pumpAndSettle();
    expect(find.text('Roleplay setup'), findsOneWidget);
    expect(find.text('Incomplete welcome'), findsNothing);
  });

  testWidgets('completed roleplay removes both preparation routes', (
    WidgetTester tester,
  ) async {
    final router = GoRouter(
      initialLocation: AppRoute.home,
      routes: <RouteBase>[
        GoRoute(path: AppRoute.home, builder: (_, _) => const Text('Home')),
        GoRoute(
          path: AppRoute.roleplaySetup,
          builder: (_, _) => const Scaffold(body: Text('Setup')),
        ),
        GoRoute(
          path: '${AppRoute.roleplayPending}/:requestId',
          builder: (_, state) => PendingRoleplayScreen(
            requestId: state.pathParameters['requestId']!,
          ),
        ),
        GoRoute(
          path: '${AppRoute.conversation}/:conversationId',
          builder: (_, _) => const Scaffold(body: Text('Conversation')),
        ),
      ],
    );
    addTearDown(router.dispose);
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container
        .read(startStreamPreviewProvider('request-id').notifier)
        .update(const StartStreamPreview(assistantText: 'Welcome.'));
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
      ),
    );
    router.push(AppRoute.roleplaySetup);
    await tester.pump();
    router.push(AppRoute.roleplayPendingPath('request-id'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    container
        .read(startStreamPreviewProvider('request-id').notifier)
        .update(
          const StartStreamPreview(
            assistantText: 'Welcome.',
            conversationId: 'conversation-id',
            isActive: false,
          ),
        );
    await tester.pumpAndSettle();
    expect(find.text('Conversation'), findsOneWidget);
    router.pop();
    await tester.pumpAndSettle();
    expect(find.text('Home'), findsOneWidget);
  });

  testWidgets('restored pending route without a session returns to setup', (
    WidgetTester tester,
  ) async {
    final router = GoRouter(
      initialLocation: AppRoute.roleplayPendingPath('missing-request'),
      routes: <RouteBase>[
        GoRoute(
          path: AppRoute.roleplaySetup,
          builder: (_, _) => const Scaffold(body: Text('Roleplay setup')),
        ),
        GoRoute(
          path: '${AppRoute.roleplayPending}/:requestId',
          builder: (_, state) => PendingRoleplayScreen(
            requestId: state.pathParameters['requestId']!,
          ),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Roleplay setup'), findsOneWidget);
  });

  testWidgets('start stream text is visible before saved assistant loads', (
    WidgetTester tester,
  ) async {
    final router = _router();
    addTearDown(router.dispose);
    final container = ProviderContainer(
      overrides: [
        conversationRepositoryProvider.overrideWithValue(
          _FakeConversationRepository(),
        ),
      ],
    );
    addTearDown(container.dispose);
    container
        .read(startStreamPreviewProvider('conversation-id').notifier)
        .update(
          const StartStreamPreview(
            userMessageId: 'new-user',
            userText: 'My question',
            assistantText: 'Streaming answer',
          ),
        );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
      ),
    );
    await tester.pump();
    for (var tick = 0; tick < 30; tick++) {
      await tester.pump(const Duration(milliseconds: 24));
    }
    expect(find.text('My question'), findsOneWidget);
    expect(find.text('Streaming answer'), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField)).enabled, isFalse);
  });

  testWidgets(
    'saved assistant stays hidden behind an unfinished start preview',
    (WidgetTester tester) async {
      final router = _router();
      addTearDown(router.dispose);
      final container = ProviderContainer(
        overrides: [
          conversationRepositoryProvider.overrideWithValue(
            _FakeConversationRepository(savedAssistantText: 'Hello. Again?'),
          ),
        ],
      );
      addTearDown(container.dispose);
      container
          .read(startStreamPreviewProvider('conversation-id').notifier)
          .update(const StartStreamPreview());
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(
            theme: AppTheme.light,
            routerConfig: router,
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 24));
      expect(find.text('Hello. Again?'), findsNothing);
      container
          .read(startStreamPreviewProvider('conversation-id').notifier)
          .update(
            const StartStreamPreview(
              assistantText: 'Hello.',
              fullAssistantText: 'Hello. Again?',
              isActive: false,
            ),
          );
      for (var tick = 0; tick < 15; tick++) {
        await tester.pump(const Duration(milliseconds: 24));
      }
      expect(find.text('Hello.'), findsOneWidget);
      expect(find.text('Hello. Again?'), findsNothing);
    },
  );

  testWidgets(
    'used credits keep messages readable and show a fixed recharge action',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final repository = _FakeConversationRepository();
      final router = _router();
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            conversationRepositoryProvider.overrideWithValue(repository),
            conversationTurnAccessProvider('conversation-id').overrideWith(
              (ref) async => const ConversationTurnAccess(
                enabled: true,
                userTurns: 15,
                turnLimit: 15,
                canSend: false,
              ),
            ),
          ],
          child: MaterialApp.router(
            theme: AppTheme.light,
            locale: const Locale('ko'),
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
            ],
            supportedLocales: const [Locale('ko'), Locale('en')],
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Hello!'), findsOneWidget);
      expect(find.text('대화권을 모두 사용했어요'), findsOneWidget);
      expect(
        find.text('이전 대화는 계속 볼 수 있어요. 이어서 대화하려면 충전해 주세요.'),
        findsOneWidget,
      );
      expect(find.widgetWithText(FilledButton, '대화권 충전하기'), findsOneWidget);
      expect(
        find.ancestor(
          of: find.text('대화권을 모두 사용했어요'),
          matching: find.byType(ListView),
        ),
        findsNothing,
      );
      expect(tester.widget<TextField>(find.byType(TextField)).enabled, isFalse);
      expect(repository.sentTextTurns, isEmpty);
      debugDefaultTargetPlatformOverride = null;
    },
  );

  testWidgets(
    'reentering a long conversation shows newest message without restoring old scroll',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final router = _router();
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            conversationRepositoryProvider.overrideWithValue(
              _LongConversationRepository(),
            ),
            conversationAudioRecorderProvider.overrideWithValue(
              _FakeConversationAudioRecorder(),
            ),
          ],
          child: MaterialApp.router(
            theme: AppTheme.light,
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final latest = find.text('Message 119');
      expect(latest.hitTestable(), findsOneWidget);
      expect(find.text('Message 80').hitTestable(), findsNothing);
      await tester.drag(find.byType(ListView), const Offset(0, 500));
      await tester.pumpAndSettle();
      final position = tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position;
      expect(position.pixels, greaterThan(0));
      final oldOffset = position.pixels;
      // 입력으로 다시 빌드돼도 과거 대화의 열람 위치를 유지해요.
      await tester.enterText(find.byType(TextField), 'Draft');
      await tester.pump();
      expect(position.pixels, oldOffset);
      position.jumpTo(0);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byTooltip('Show grammar feedback'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await Scrollable.ensureVisible(
        tester.element(find.byTooltip('Show grammar feedback')),
        alignment: 0.5,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Show grammar feedback'));
      await tester.pumpAndSettle();
      expect(position.pixels, greaterThan(0));
      expect(latest.hitTestable(), findsNothing);
      router.go(AppRoute.home);
      await tester.pumpAndSettle();
      router.push(AppRoute.conversationPath('conversation-id'));
      await tester.pumpAndSettle();
      expect(latest.hitTestable(), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Load earlier messages'),
        600,
        scrollable: find.byType(Scrollable).first,
        maxScrolls: 30,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Voice input'));
      await tester.pump();
      expect(find.byTooltip('Stop recording'), findsOneWidget);
      expect(
        tester
            .widget<TextButton>(
              find.widgetWithText(TextButton, 'Load earlier messages'),
            )
            .onPressed,
        isNull,
      );
      await tester.tap(find.byTooltip('Cancel recording'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Load earlier messages'));
      await tester.pumpAndSettle();
      expect(latest.hitTestable(), findsNothing);
      await tester.scrollUntilVisible(
        find.text('Message 40'),
        600,
        scrollable: find.byType(Scrollable).first,
        maxScrolls: 30,
      );
      expect(find.text('Message 40').hitTestable(), findsOneWidget);
    },
  );

  testWidgets('explicit back button returns to Home when stack is empty', (
    WidgetTester tester,
  ) async {
    final GoRouter router = GoRouter(
      initialLocation: AppRoute.conversationPath('conversation-id'),
      routes: <RouteBase>[
        GoRoute(path: AppRoute.home, builder: (_, _) => const Text('Home')),
        GoRoute(
          path: '${AppRoute.conversation}/:conversationId',
          builder: (_, GoRouterState state) {
            return ConversationScreen(
              conversationId: state.pathParameters['conversationId']!,
            );
          },
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          conversationRepositoryProvider.overrideWithValue(
            _FakeConversationRepository(),
          ),
        ],
        child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Hello!'), findsOneWidget);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();

    expect(find.text('Home'), findsOneWidget);
  });

  testWidgets('voice input records and sends audio turn', (
    WidgetTester tester,
  ) async {
    final _FakeConversationRepository repository =
        _FakeConversationRepository();
    final _FakeConversationAudioRecorder recorder =
        _FakeConversationAudioRecorder();
    final _FakeConversationAudioPlayer audioPlayer =
        _FakeConversationAudioPlayer();
    final GoRouter router = _router();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          conversationRepositoryProvider.overrideWithValue(repository),
          conversationAudioRecorderProvider.overrideWithValue(recorder),
          conversationAudioPlayerProvider.overrideWithValue(audioPlayer),
        ],
        child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Voice input'));
    await tester.pump();
    expect(recorder.startCount, 1);
    expect(find.byTooltip('Stop recording'), findsOneWidget);
    expect(find.text('Recording 0:00'), findsOneWidget);

    await tester.pump(const Duration(seconds: 2));
    expect(find.text('Recording 0:02'), findsOneWidget);

    await tester.tap(find.byTooltip('Stop recording'));
    await tester.pumpAndSettle();

    expect(recorder.stopCount, 1);
    expect(repository.sentAudioFilenames, <String>['recording.m4a']);
    expect(repository.sentAudioIncludeAudio, <bool>[true]);
    expect(find.text('Audio transcript'), findsOneWidget);
    expect(audioPlayer.playCount, 1);
    expect(find.byTooltip('Replay response'), findsOneWidget);
  });

  testWidgets('voice input can cancel recording without upload', (
    WidgetTester tester,
  ) async {
    final _FakeConversationRepository repository =
        _FakeConversationRepository();
    final _FakeConversationAudioRecorder recorder =
        _FakeConversationAudioRecorder();
    final GoRouter router = _router();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          conversationRepositoryProvider.overrideWithValue(repository),
          conversationAudioRecorderProvider.overrideWithValue(recorder),
        ],
        child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Voice input'));
    await tester.pump();
    await tester.tap(find.byTooltip('Cancel recording'));
    await tester.pumpAndSettle();

    expect(recorder.cancelCount, 1);
    expect(recorder.stopCount, 0);
    expect(repository.sentAudioFilenames, isEmpty);
    expect(find.byTooltip('Voice input'), findsOneWidget);
  });

  testWidgets('backgrounding cancels recording without uploading audio', (
    WidgetTester tester,
  ) async {
    final repository = _FakeConversationRepository();
    final recorder = _FakeConversationAudioRecorder();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          conversationRepositoryProvider.overrideWithValue(repository),
          conversationAudioRecorderProvider.overrideWithValue(recorder),
        ],
        child: MaterialApp.router(
          theme: AppTheme.light,
          routerConfig: _router(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Voice input'));
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(recorder.cancelCount, 1);
    expect(recorder.stopCount, 0);
    expect(repository.sentAudioFilenames, isEmpty);
    expect(find.byTooltip('Voice input'), findsOneWidget);
    expect(
      find.text(
        'Recording was cancelled when you left the app. Please record again.',
      ),
      findsOneWidget,
    );
  });

  testWidgets(
    'voice input shows permission denial without recording controls',
    (WidgetTester tester) async {
      final _FakeConversationAudioRecorder recorder =
          _FakeConversationAudioRecorder(
            startError: const ConversationAudioException(
              'Microphone permission is required.',
              reason: ConversationAudioExceptionReason.permissionDenied,
            ),
          );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            conversationRepositoryProvider.overrideWithValue(
              _FakeConversationRepository(),
            ),
            conversationAudioRecorderProvider.overrideWithValue(recorder),
          ],
          child: MaterialApp.router(
            theme: AppTheme.light,
            routerConfig: _router(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Voice input'));
      await tester.pumpAndSettle();

      expect(find.text('Microphone permission is required.'), findsOneWidget);
      expect(find.byTooltip('Stop recording'), findsNothing);
    },
  );

  testWidgets('empty voice recording does not upload audio', (
    WidgetTester tester,
  ) async {
    final _FakeConversationRepository repository =
        _FakeConversationRepository();
    final _FakeConversationAudioRecorder recorder =
        _FakeConversationAudioRecorder(
          audioFile: const ConversationAudioFile(
            bytes: <int>[],
            filename: 'empty.m4a',
            contentType: 'audio/m4a',
          ),
        );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          conversationRepositoryProvider.overrideWithValue(repository),
          conversationAudioRecorderProvider.overrideWithValue(recorder),
        ],
        child: MaterialApp.router(
          theme: AppTheme.light,
          routerConfig: _router(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Voice input'));
    await tester.pump();
    await tester.pump(minimumVoiceRecordingDuration);
    await tester.tap(find.byTooltip('Stop recording'));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'We could not hear enough audio. Try speaking a little longer.',
      ),
      findsOneWidget,
    );
    expect(repository.sentAudioFilenames, isEmpty);
  });

  testWidgets(
    'short voice recording shows recognition guidance without upload',
    (WidgetTester tester) async {
      final _FakeConversationRepository repository =
          _FakeConversationRepository();
      final _FakeConversationAudioRecorder recorder =
          _FakeConversationAudioRecorder();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            conversationRepositoryProvider.overrideWithValue(repository),
            conversationAudioRecorderProvider.overrideWithValue(recorder),
          ],
          child: MaterialApp.router(
            theme: AppTheme.light,
            routerConfig: _router(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Voice input'));
      await tester.pump();
      await tester.tap(find.byTooltip('Stop recording'));
      await tester.pumpAndSettle();

      expect(recorder.stopCount, 1);
      expect(
        find.text(
          'We could not hear enough audio. Try speaking a little longer.',
        ),
        findsOneWidget,
      );
      expect(repository.sentAudioFilenames, isEmpty);
    },
  );

  testWidgets('voice upload failure shows retry card without recorder error', (
    WidgetTester tester,
  ) async {
    final _FakeConversationRepository repository = _FakeConversationRepository(
      failAudioSend: true,
    );
    final _FakeConversationAudioRecorder recorder =
        _FakeConversationAudioRecorder();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          conversationRepositoryProvider.overrideWithValue(repository),
          conversationAudioRecorderProvider.overrideWithValue(recorder),
        ],
        child: MaterialApp.router(
          theme: AppTheme.light,
          routerConfig: _router(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Voice input'));
    await tester.pump();
    await tester.pump(minimumVoiceRecordingDuration);
    await tester.tap(find.byTooltip('Stop recording'));
    await tester.pumpAndSettle();

    expect(
      find.text('Your voice message could not be sent. Please try again.'),
      findsOneWidget,
    );
    expect(
      find.text(
        'We could not hear enough audio. Try speaking a little longer.',
      ),
      findsNothing,
    );
    expect(repository.sentAudioFilenames, <String>['recording.m4a']);

    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(repository.sentAudioFilenames, <String>[
      'recording.m4a',
      'recording.m4a',
    ]);
  });

  testWidgets(
    'typed composer stays above the keyboard and sends multiline text',
    (WidgetTester tester) async {
      const screenSize = Size(390, 844);
      const keyboardHeight = 300.0;
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = screenSize;
      addTearDown(tester.view.reset);
      final _FakeConversationRepository repository =
          _FakeConversationRepository();
      final _FakeConversationAudioPlayer audioPlayer =
          _FakeConversationAudioPlayer();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            conversationRepositoryProvider.overrideWithValue(repository),
            conversationAudioPlayerProvider.overrideWithValue(audioPlayer),
          ],
          child: MaterialApp.router(
            theme: AppTheme.light,
            routerConfig: _router(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final field = find.byType(TextField);
      final sendButton = find.byTooltip('Send message');
      final restingBottom = tester.getBottomLeft(field).dy;
      await tester.tap(field);
      tester.view.viewInsets = const FakeViewPadding(bottom: keyboardHeight);
      await tester.pumpAndSettle();

      const message = 'Hello!\nI need coffee.\nWith milk.\nThank you.';
      await tester.enterText(field, message);
      await tester.pump();
      final keyboardTop = screenSize.height - keyboardHeight;
      expect(tester.getBottomLeft(field).dy, lessThanOrEqualTo(keyboardTop));
      expect(
        tester.getBottomLeft(sendButton).dy,
        lessThanOrEqualTo(keyboardTop),
      );
      expect(
        tester.getBottomLeft(find.byType(ListView)).dy,
        lessThanOrEqualTo(tester.getTopLeft(field).dy),
      );
      await tester.tap(sendButton);
      await tester.pumpAndSettle();

      expect(repository.sentTextTurns, <String>[message]);
      expect(repository.sentTextIncludeAudio, <bool>[true]);
      expect(audioPlayer.playCount, 1);
      expect(find.byTooltip('Replay response'), findsOneWidget);

      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      expect(tester.getBottomLeft(field).dy, restingBottom);
    },
  );
}

GoRouter _router() {
  return GoRouter(
    initialLocation: AppRoute.conversationPath('conversation-id'),
    routes: <RouteBase>[
      GoRoute(path: AppRoute.home, builder: (_, _) => const Text('Home')),
      GoRoute(
        path: '${AppRoute.conversation}/:conversationId',
        builder: (_, GoRouterState state) {
          return ConversationScreen(
            conversationId: state.pathParameters['conversationId']!,
          );
        },
      ),
    ],
  );
}

class _FakeConversationRepository implements ConversationRepository {
  _FakeConversationRepository({
    this.failAudioSend = false,
    this.savedAssistantText = 'Hello!',
  });

  final bool failAudioSend;
  final String savedAssistantText;
  final List<String> sentAudioFilenames = <String>[];
  final List<String> sentTextTurns = <String>[];
  final List<bool> sentAudioIncludeAudio = <bool>[];
  final List<bool> sentTextIncludeAudio = <bool>[];

  @override
  Future<PaginatedMessages> listMessages(
    String conversationId, {
    int limit = 50,
    int offset = 0,
  }) async {
    return PaginatedMessages(
      results: <ConversationMessage>[
        ConversationMessage(
          id: 'assistant-message-id',
          conversationId: conversationId,
          role: ConversationMessageRole.assistant,
          content: savedAssistantText,
          createdAt: DateTime.utc(2026, 7, 11),
        ),
      ],
      pagination: Pagination(
        limit: limit,
        offset: offset,
        totalCount: 1,
        hasMore: false,
      ),
    );
  }

  @override
  Future<MessageResponse> sendMessage({
    required String conversationId,
    required String message,
  }) {
    throw UnimplementedError();
  }

  @override
  Future<MultimodalMessageResponse> sendTextTurn({
    required String conversationId,
    required String text,
    bool includeAudioResponse = true,
  }) async {
    sentTextTurns.add(text);
    sentTextIncludeAudio.add(includeAudioResponse);
    return MultimodalMessageResponse(
      messageId: 'user-text-id',
      response: 'AI response',
      turnCount: 2,
      inputMode: ConversationInputMode.text,
      transcript: text,
      audio: const VoiceAudioResponse(
        contentType: 'audio/mpeg',
        base64: 'AAA=',
        format: 'mp3',
      ),
    );
  }

  @override
  Future<MultimodalMessageResponse> sendAudioTurn({
    required String conversationId,
    required ConversationAudioFile audioFile,
    bool includeAudioResponse = true,
  }) async {
    sentAudioFilenames.add(audioFile.filename);
    sentAudioIncludeAudio.add(includeAudioResponse);
    if (failAudioSend) {
      throw StateError('Network failure');
    }
    return const MultimodalMessageResponse(
      messageId: 'user-audio-id',
      response: 'AI response',
      turnCount: 2,
      inputMode: ConversationInputMode.audio,
      transcript: 'Audio transcript',
      audio: VoiceAudioResponse(
        contentType: 'audio/mpeg',
        base64: 'AAA=',
        format: 'mp3',
      ),
    );
  }

  @override
  Future<MultimodalConversationResponse> startFreeChat({
    String ttsAccent = 'us',
    required String firstMessage,
    String? searchContext,
    String? topic,
    String? conversationDirection,
    String? selectedQuestion,
    bool includeAudioResponse = true,
  }) {
    throw UnimplementedError();
  }

  @override
  Future<MultimodalConversationResponse> startFreeChatWithAudio({
    String ttsAccent = 'us',
    required ConversationAudioFile audioFile,
    String? searchContext,
    String? topic,
    String? conversationDirection,
    String? selectedQuestion,
    bool includeAudioResponse = true,
  }) {
    throw UnimplementedError();
  }

  @override
  Future<MultimodalConversationResponse> startRoleplay({
    String ttsAccent = 'us',
    required String roleCharacter,
    String? searchContext,
    bool includeAudioResponse = true,
  }) {
    throw UnimplementedError();
  }
}

class _FakeConversationAudioRecorder implements ConversationAudioRecorder {
  _FakeConversationAudioRecorder({this.startError, this.audioFile});

  final ConversationAudioException? startError;
  final ConversationAudioFile? audioFile;
  int startCount = 0;
  int stopCount = 0;
  int cancelCount = 0;

  @override
  Future<void> start() async {
    startCount++;
    final ConversationAudioException? error = startError;
    if (error != null) {
      throw error;
    }
  }

  @override
  Future<ConversationAudioFile> stop() async {
    stopCount++;
    return audioFile ??
        const ConversationAudioFile(
          bytes: <int>[1, 2, 3],
          filename: 'recording.m4a',
          contentType: 'audio/m4a',
        );
  }

  @override
  Future<void> cancel() async {
    cancelCount++;
  }

  @override
  Future<void> dispose() async {}
}

class _FakeConversationAudioPlayer implements ConversationAudioPlayer {
  int playCount = 0;

  @override
  Future<void> play(VoiceAudioResponse audio) async {
    playCount++;
  }

  @override
  Future<void> stop() async {}

  @override
  Future<void> dispose() async {}
}

class _LongConversationRepository extends _FakeConversationRepository {
  @override
  Future<PaginatedMessages> listMessages(
    String conversationId, {
    int limit = 50,
    int offset = 0,
  }) async {
    return PaginatedMessages(
      results: List.generate(
        120,
        (i) => ConversationMessage(
          id: 'message-$i',
          conversationId: conversationId,
          role: i == 110
              ? ConversationMessageRole.user
              : ConversationMessageRole.assistant,
          grammarFeedback: i == 110
              ? GrammarFeedback(
                  id: 'feedback-110',
                  messageId: 'message-110',
                  originalText: 'Message 110',
                  correctedText:
                      'I was surprised by the result of the conversation yesterday.',
                  hasErrors: true,
                  errors: const [
                    GrammarError(
                      original: 'surprise',
                      corrected: 'surprised',
                      explanation:
                          'Use the adjective to describe how you felt about the result.',
                    ),
                  ],
                  createdAt: DateTime.utc(2026, 9, 22),
                )
              : null,
          content: 'Message $i',
          createdAt: DateTime.utc(2026, 9, 22, 0, i),
        ),
      ).skip(offset).take(limit).toList(),
      pagination: Pagination(
        limit: limit,
        offset: offset,
        totalCount: 120,
        hasMore: offset + limit < 120,
      ),
    );
  }
}

class _BadgeStorage implements SecureStorageBackend {
  @override
  Future<String?> read(String key) async => null;
  @override
  Future<void> write(String key, String value) async {}
  @override
  Future<void> delete(String key) async {}
}

class _ReadingRepository extends _FakeConversationRepository
    implements UnreadConversationRepository {
  final readIds = <String>[];
  final readResult = Completer<int>();
  @override
  Future<int> unreadReplyCount() async => 0;
  @override
  Future<int> markRepliesRead(String id, List<String> ids) {
    readIds.addAll(ids);
    return readResult.future;
  }
}

class _PendingReplyController extends ConversationController {
  _PendingReplyController(super.conversationId);
  int recoveryChecks = 0;

  @override
  Future<ConversationState> build() async =>
      const ConversationState(messages: [], pendingTurnId: 'pending-turn');

  @override
  Future<void> recoverUncertainTurn() async {
    recoveryChecks++;
  }
}
