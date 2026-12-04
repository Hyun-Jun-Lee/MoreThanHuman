import 'package:curitalk/core/widgets_sync/widget_launch_screen.dart';
import 'dart:async';
import 'package:curitalk/app/navigation/main_shell.dart';
import 'package:curitalk/features/profile/presentation/profile_screen.dart';
import 'package:curitalk/features/billing/paywall_screen.dart';
import 'package:curitalk/features/history/application/conversation_history_controller.dart';
import 'package:curitalk/features/auth/auth.dart';
import 'package:curitalk/features/conversation/conversation.dart';
import 'package:curitalk/features/history/history.dart';
import 'package:curitalk/features/home/home.dart';
import 'package:curitalk/features/onboarding/onboarding.dart';
import 'package:curitalk/features/roleplay_setup/roleplay_setup.dart';
import 'package:curitalk/features/topic_prep/topic_prep.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

abstract final class AppRoute {
  static const String splash = '/splash';
  static const String onboarding = '/onboarding';
  static const String login = '/login';
  static const String home = '/home';
  static const String history = '/history';
  static const String profile = '/profile';
  static const String paywall = '/paywall';
  static const String topicInput = '/topic-input';
  static const String topicPrep = '/topic-prep';
  static const String roleplaySetup = '/roleplay-setup';
  static const String roleplayPending = '/roleplay-start';
  static const String conversation = '/conversation';

  static String conversationPath(String conversationId) {
    return '$conversation/${Uri.encodeComponent(conversationId)}';
  }

  static String roleplayPendingPath(String requestId) =>
      '$roleplayPending/${Uri.encodeComponent(requestId)}';
}

final Provider<GoRouter> appRouterProvider = Provider<GoRouter>((Ref ref) {
  final _RouterRefreshNotifier refreshNotifier = _RouterRefreshNotifier(ref);
  String? pendingWidgetLocation;
  final GoRouter router = GoRouter(
    initialLocation: AppRoute.splash,
    refreshListenable: refreshNotifier,
    redirect: (context, state) {
      final AsyncValue<AuthSession> auth = ref.read(authControllerProvider);
      final AsyncValue<bool> onboarding = ref.read(
        onboardingControllerProvider,
      );
      final String location = state.matchedLocation;
      if (state.uri.path == '/widget') {
        pendingWidgetLocation = Uri(
          path: '/widget',
          queryParameters: state.uri.queryParameters,
        ).toString();
      }

      // 안내 선택 저장 중 인증이 바뀌어도 온보딩과 재시도 화면을 유지해요.
      if (location == AppRoute.onboarding && onboarding.value == false) {
        return null;
      }

      if (auth.isLoading || onboarding.isLoading) {
        final bool isLoginInProgress =
            location == AppRoute.login && onboarding.value == true;
        return isLoginInProgress || location == AppRoute.splash
            ? null
            : AppRoute.splash;
      }

      if (auth.hasError || onboarding.hasError) {
        return location == AppRoute.login || location == AppRoute.splash
            ? null
            : AppRoute.splash;
      }

      if (location == AppRoute.splash &&
          !ref.read(splashMotionCompletedProvider)) {
        return null;
      }

      if (onboarding.value != true) {
        return location == AppRoute.onboarding ? null : AppRoute.onboarding;
      }

      final bool isAuthenticated = auth.value?.isAuthenticated == true;
      if (!isAuthenticated) {
        return location == AppRoute.login ? null : AppRoute.login;
      }

      if (pendingWidgetLocation != null) {
        final destination = pendingWidgetLocation!;
        pendingWidgetLocation = null;
        if (state.uri.path != '/widget') return destination;
      }

      final bool isGuest = auth.value?.isGuest == true;
      if (isGuest &&
          (location == AppRoute.profile || location == AppRoute.paywall)) {
        return AppRoute.login;
      }

      final bool isBootstrapRoute =
          location == AppRoute.splash || location == AppRoute.onboarding;
      return isBootstrapRoute ? AppRoute.home : null;
    },
    routes: <RouteBase>[
      GoRoute(
        path: '/widget',
        builder: (_, state) => WidgetLaunchScreen(
          key: ValueKey(state.uri.toString()),
          uri: state.uri,
        ),
      ),
      GoRoute(
        path: AppRoute.splash,
        builder: (context, state) => const SplashScreen(),
      ),
      GoRoute(
        path: AppRoute.onboarding,
        builder: (context, state) => const OnboardingScreen(),
      ),
      GoRoute(
        path: AppRoute.login,
        pageBuilder: (context, state) =>
            const NoTransitionPage<void>(child: LoginScreen()),
      ),
      GoRoute(
        path: AppRoute.paywall,
        builder: (context, state) =>
            PaywallScreen(purpose: state.uri.queryParameters['purpose']),
      ),
      StatefulShellRoute.indexedStack(
        pageBuilder: (context, state, shell) =>
            NoTransitionPage<void>(child: MainShell(navigationShell: shell)),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoute.home,
                builder: (context, state) => HomeScreen(
                  onConversationSelected: (id) =>
                      context.push(AppRoute.conversationPath(id)),
                  onStartTypeSelected: (type) => _startFlow(context, type),
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoute.profile,
                builder: (_, _) => const ProfileScreen(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: AppRoute.history,
        builder: (context, state) => HistoryScreen(
          onBack: () =>
              context.canPop() ? context.pop() : context.go(AppRoute.home),
          onConversationSelected: (id) =>
              context.push(AppRoute.conversationPath(id)),
          onStartTypeSelected: (type) => _startFlow(context, type),
        ),
      ),
      GoRoute(
        path: AppRoute.topicInput,
        builder: (context, state) {
          return TopicInputScreen(
            initialTopic: state.uri.queryParameters['topic'],
            initialAccent: state.uri.queryParameters['accent'] ?? 'us',
          );
        },
      ),
      GoRoute(
        path: AppRoute.topicPrep,
        builder: (context, state) {
          final String? topic = state.uri.queryParameters['topic'];
          if (topic == null || topic.trim().isEmpty) {
            return TopicInputScreen(
              initialAccent: state.uri.queryParameters['accent'] ?? 'us',
            );
          }
          return TopicPrepScreen(
            initialTopic: topic,
            initialAccent: state.uri.queryParameters['accent'] ?? 'us',
            isRecommendedTopic:
                state.uri.queryParameters['recommended'] == 'true',
            recommendedTopicId: state.uri.queryParameters['recommended_id'],
          );
        },
      ),
      GoRoute(
        path: AppRoute.roleplaySetup,
        builder: (context, state) => const RoleplaySetupScreen(),
      ),
      GoRoute(
        path: '${AppRoute.roleplayPending}/:requestId',
        builder: (context, state) => PendingRoleplayScreen(
          requestId: state.pathParameters['requestId']!,
        ),
      ),
      GoRoute(
        path: '${AppRoute.conversation}/:conversationId',
        builder: (context, state) {
          final String? conversationId = state.pathParameters['conversationId'];
          if (conversationId == null || conversationId.trim().isEmpty) {
            return const HomeScreen();
          }
          return PopScope(
            onPopInvokedWithResult: (didPop, _) {
              if (didPop && ref.mounted) _refreshLists(ref);
            },
            child: ConversationEntryGate(conversationId: conversationId),
          );
        },
      ),
    ],
  );
  ref.onDispose(() {
    router.dispose();
    refreshNotifier.dispose();
  });
  return router;
});

class _RouterRefreshNotifier extends ChangeNotifier {
  _RouterRefreshNotifier(Ref ref) {
    ref.listen(authControllerProvider, (_, _) => notifyListeners());
    ref.listen(onboardingControllerProvider, (_, _) => notifyListeners());
    ref.listen(splashMotionCompletedProvider, (_, _) => notifyListeners());
  }
}

void _refreshLists(Ref ref) {
  ref.invalidate(recentConversationsControllerProvider);
  ref.invalidate(conversationHistoryControllerProvider);
}

Future<void> _startFlow(
  BuildContext context,
  ConversationStartType type,
) async {
  await context.push(
    type == ConversationStartType.freeChat
        ? AppRoute.topicInput
        : AppRoute.roleplaySetup,
  );
}

/// 완료된 준비 경로만 비우고 출발 탭 위에 대화를 올려요.
void openStartedConversation(BuildContext context, String conversationId) {
  final router = GoRouter.of(context);
  while (router.canPop()) {
    final path =
        router.routerDelegate.currentConfiguration.last.matchedLocation;
    if (!_isPreparationPath(path)) {
      break;
    }
    router.pop();
  }
  final location =
      router.routerDelegate.currentConfiguration.last.matchedLocation;
  if (_isPreparationPath(location)) {
    // 직접 준비 화면을 연 경우에도 돌아갈 목적지를 구성해요.
    router.go(AppRoute.home);
  }
  unawaited(router.push(AppRoute.conversationPath(conversationId)));
}

void openPendingRoleplay(BuildContext context, String requestId) {
  unawaited(context.push(AppRoute.roleplayPendingPath(requestId)));
}

bool _isPreparationPath(String path) =>
    path == AppRoute.topicInput ||
    path == AppRoute.topicPrep ||
    path == AppRoute.roleplaySetup ||
    path.startsWith('${AppRoute.roleplayPending}/');
