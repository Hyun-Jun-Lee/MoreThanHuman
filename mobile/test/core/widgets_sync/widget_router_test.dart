import 'package:curitalk/core/widgets_sync/widget_launch_screen.dart';
import 'package:go_router/go_router.dart';
import 'dart:async';
import 'package:curitalk/app/router/app_router.dart';
import 'package:curitalk/features/auth/auth.dart';
import 'package:curitalk/features/conversation/conversation.dart';
import 'package:curitalk/features/onboarding/onboarding.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('widget access dialog preserves the requested store navigation', (
    tester,
  ) async {
    final user = UserProfile(
      id: 'member',
      email: null,
      name: 'Member',
      isActive: true,
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    );
    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(
          () => _Auth(Future.value(AuthSession.member(user))),
        ),
        aiConsentControllerProvider.overrideWith(_Consent.new),
        conversationAccessRepositoryProvider.overrideWithValue(_FullAccess()),
      ],
    );
    addTearDown(container.dispose);
    await container.read(authControllerProvider.future);
    final initial = Uri(
      path: '/widget',
      queryParameters: {'action': 'new', 'scope': 'member|ko|en'},
    ).toString();
    final router = GoRouter(
      initialLocation: initial,
      routes: [
        GoRoute(
          path: '/widget',
          builder: (_, state) => WidgetLaunchScreen(uri: state.uri),
        ),
        GoRoute(
          path: '/home',
          builder: (_, _) => const Scaffold(body: Text('Home destination')),
        ),
        GoRoute(
          path: '/paywall',
          builder: (_, _) => const Scaffold(body: Text('Store destination')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          theme: ThemeData(platform: TargetPlatform.iOS),
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open store'));
    await tester.pumpAndSettle();
    expect(find.text('Store destination'), findsOneWidget);
    expect(router.routeInformationProvider.value.uri.path, '/paywall');
    expect(router.canPop(), false);
  });

  testWidgets(
    'cold widget link survives auth initialization; warm link replaces conversation',
    (tester) async {
      final auth = Completer<AuthSession>();
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(() => _Auth(auth.future)),
          onboardingControllerProvider.overrideWith(_Onboarding.new),
          conversationAccessRepositoryProvider.overrideWithValue(_Access()),
          aiConsentGateProvider.overrideWithValue((context, ref) async => true),
        ],
      );
      addTearDown(container.dispose);
      container.read(splashMotionCompletedProvider.notifier).complete();
      final router = container.read(appRouterProvider);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      String link(String id) => Uri(
        scheme: 'tomatalk',
        host: '',
        path: '/widget',
        queryParameters: {
          'action': 'conversation',
          'scope': 'member|ko|en',
          'id': id,
        },
      ).toString();
      const first = '550e8400-e29b-41d4-a716-446655440000';
      const second = '550e8400-e29b-41d4-a716-446655440001';
      router.go(link(first));
      await tester.pump();
      expect(router.routeInformationProvider.value.uri.path, '/splash');
      auth.complete(
        AuthSession.member(
          UserProfile(
            id: 'member',
            email: null,
            name: 'Member',
            isActive: true,
            createdAt: DateTime.utc(2026),
            updatedAt: DateTime.utc(2026),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        router.routeInformationProvider.value.uri.path,
        '/conversation/$first',
      );
      expect(find.text('Locked conversation'), findsOneWidget);
      router.go(link(second));
      await tester.pumpAndSettle();
      expect(
        router.routeInformationProvider.value.uri.path,
        '/conversation/$second',
      );
    },
  );
}

class _Auth extends AuthController {
  _Auth(this.result);
  final Future<AuthSession> result;
  @override
  Future<AuthSession> build() => result;
}

class _Onboarding extends OnboardingController {
  @override
  Future<bool> build() async => true;
}

class _Access implements ConversationAccessRepository {
  @override
  Future<ConversationTurnAccess> getTurnAccess(String id) async =>
      const ConversationTurnAccess(
        enabled: true,
        userTurns: 0,
        canSend: false,
        locked: true,
      );
  @override
  Future<ConversationAccess> getAccess() async =>
      const ConversationAccess.disabled();
}

class _Consent extends AIConsentController {
  @override
  Future<AIConsentStatus> load() async => const AIConsentStatus(
    accepted: true,
    noticeAcknowledged: true,
    requiredVersions: {},
    acceptedVersions: {},
    missing: [],
    privacyPolicyUrl: '',
    privacyPolicyUrlEn: '',
  );
}

class _FullAccess extends _Access {
  @override
  Future<ConversationAccess> getAccess() async => const ConversationAccess(
    enabled: true,
    canCreate: false,
    usedSlots: 1,
    slotLimit: 1,
    remainingSlots: 0,
  );
}
