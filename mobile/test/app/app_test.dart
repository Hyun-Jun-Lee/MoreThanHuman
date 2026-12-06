import 'package:curitalk/core/storage/snack_widget_bridge.dart';
import '../support/no_snack_widget_bridge.dart';
import 'package:curitalk/features/billing/billing_controller.dart';
import '../support/no_billing_controller.dart';
import 'dart:async';
import 'package:curitalk/core/widgets/app_primary_button.dart';
import 'package:curitalk/app/router/app_router.dart';
import 'package:curitalk/features/history/data/conversation_history_repository.dart';

import 'package:curitalk/app/app.dart';
import 'package:curitalk/core/storage/storage.dart';
import 'package:curitalk/features/auth/auth.dart';
import 'package:curitalk/features/conversation/conversation.dart';
import 'package:curitalk/features/auth/data/account_local_data.dart';
import 'package:curitalk/features/home/home.dart';
import 'package:curitalk/features/language/language.dart';
import 'package:curitalk/features/onboarding/onboarding.dart';
import 'package:curitalk/features/profile/presentation/nickname_dialog.dart';
import 'package:curitalk/features/topic_prep/topic_prep.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets('$platform starts billing and retries purchases on resume', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = platform;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final billing = _CountingBillingController();
      await tester.pumpWidget(
        _appScope(
          tokenStorage: _MemoryTokenStorage(),
          onboardingStorage: _MemoryOnboardingStorage(false),
          authRepository: _FakeAuthRepository(),
          billingController: () => billing,
        ),
      );
      await tester.pumpAndSettle();
      expect(billing.buildCount, 1);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(billing.retryCount, 1);
        debugDefaultTargetPlatformOverride = null;
    });
  }
  for (final failInitialization in [false, true]) {
    testWidgets(
      'onboarding retries ${failInitialization ? 'guest initialization' : 'consent storage'} before completing',
      (tester) async {
        final storage = _MemoryOnboardingStorage(false);
        final repository = _FakeAuthRepository()
          ..failConsentSave = !failInitialization;
        final auth = _FakeSupabaseAuthService()
          ..failAnonymousSignIn = failInitialization;
        await tester.pumpWidget(
          _appScope(
            tokenStorage: _MemoryTokenStorage(),
            onboardingStorage: storage,
            authRepository: repository,
            supabaseAuth: auth,
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('SKIP'));
        await tester.pumpAndSettle();
        expect(find.text('Privacy policy'), findsOneWidget);
        expect(auth.anonymousSignInCount, 0);
        await tester.tap(find.text('Agree and continue'));
        await tester.pumpAndSettle();
        expect(storage.completed, isFalse);
        expect(repository.consentChoices, isEmpty);
        expect(find.text('Start a conversation'), findsNothing);
        expect(find.text('Retry'), findsOneWidget);
        auth.failAnonymousSignIn = false;
        repository.failConsentSave = false;
        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Decide later'));
        await tester.pumpAndSettle();
        expect(storage.completed, isTrue);
        expect(repository.consentChoices, [false]);
        expect(find.text('Start a conversation'), findsOneWidget);
        expect(find.byType(AlertDialog), findsNothing);
      },
    );
  }

  testWidgets(
    'existing account sees missing AI consent at Home and can defer',
    (tester) async {
      final repository = _FakeAuthRepository()..consentAccepted = false;
      await tester.pumpWidget(
        _appScope(
          tokenStorage: _MemoryTokenStorage(),
          onboardingStorage: _MemoryOnboardingStorage(true),
          authRepository: repository,
          supabaseAuth: _FakeSupabaseAuthService(hasSession: true),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Consent for AI conversations'), findsOneWidget);
      await tester.tap(find.text('Decide later'));
      await tester.pumpAndSettle();
      expect(repository.consentChoices, [false]);
      expect(find.text('Start a conversation'), findsOneWidget);
      await tester.tap(find.text('Profile'));
      await tester.pumpAndSettle();
      expect(find.text('Privacy policy'), findsOneWidget);
      await tester.tap(find.text('Home'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
    },
  );

  testWidgets('new account must save a nickname after session restore', (
    WidgetTester tester,
  ) async {
    tester.platformDispatcher.localesTestValue = const <Locale>[Locale('en')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    final repository = _FakeAuthRepository()
      ..user = UserProfile(
        id: 'new-user',
        email: 'new@example.com',
        name: 'OAuth Name',
        appLocale: 'en',
        isActive: true,
        createdAt: DateTime.utc(2026, 10, 18),
        updatedAt: DateTime.utc(2026, 10, 18),
      );
    await tester.pumpWidget(
      _appScope(
        tokenStorage: _MemoryTokenStorage(),
        onboardingStorage: _MemoryOnboardingStorage(true),
        authRepository: repository,
        supabaseAuth: _FakeSupabaseAuthService(hasSession: true),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Choose a nickname'), findsOneWidget);
    final suggestedNickname = tester
        .widget<TextField>(find.byKey(const ValueKey('nickname-input')))
        .controller!
        .text;
    expect(suggestedNickname, matches(RegExp(r'^[가-힣]{1,20}$')));
    expect(repository.user.nickname, isNull);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Choose a nickname'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('nickname-input')), '');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a nickname of 1–20 characters.'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('nickname-input')),
      'Tomato',
    );
    repository.failNicknameUpdate = true;
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(
      find.text('Could not save your nickname. Please try again.'),
      findsOneWidget,
    );
    expect(find.text('Tomato'), findsOneWidget);
    repository.failNicknameUpdate = false;
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('Choose a nickname'), findsNothing);
    expect(repository.user.nickname, 'Tomato');
    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    expect(find.text('Tomato'), findsOneWidget);
    await tester.tap(find.byTooltip('Edit nickname'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('nickname-input')))
          .controller!
          .text,
      'Tomato',
    );
    await tester.enterText(
      find.byKey(const ValueKey('nickname-input')),
      'Fresh Name',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(repository.user.nickname, 'Fresh Name');
    expect(find.text('Fresh Name'), findsOneWidget);
  });

  testWidgets('notice load failure does not bypass required nickname setup', (
    tester,
  ) async {
    final repository = _FakeAuthRepository()
      ..failConsentLoad = true
      ..user = UserProfile(
        id: 'new-user',
        email: 'new@example.com',
        name: 'New user',
        appLocale: 'en',
        isActive: true,
        createdAt: DateTime.utc(2026),
        updatedAt: DateTime.utc(2026),
      );
    await tester.pumpWidget(
      _appScope(
        tokenStorage: _MemoryTokenStorage(),
        onboardingStorage: _MemoryOnboardingStorage(true),
        authRepository: repository,
        supabaseAuth: _FakeSupabaseAuthService(hasSession: true),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Choose a nickname'), findsOneWidget);
    expect(repository.consentChoices, isEmpty);
  });

  testWidgets('Korean system locale suggests an English nickname', (
    WidgetTester tester,
  ) async {
    tester.platformDispatcher.localesTestValue = const <Locale>[Locale('ko')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          locale: Locale('en'),
          home: Scaffold(body: NicknameDialog(requiredSetup: true)),
        ),
      ),
    );

    final suggestedNickname = tester
        .widget<TextField>(find.byKey(const ValueKey('nickname-input')))
        .controller!
        .text;
    expect(suggestedNickname, matches(RegExp(r'^[A-Za-z]{1,20}$')));
  });

  testWidgets('other system locales suggest a Korean nickname', (
    WidgetTester tester,
  ) async {
    tester.platformDispatcher.localesTestValue = const <Locale>[
      Locale('fr'),
      Locale('ko'),
    ];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          locale: Locale('ko'),
          home: Scaffold(body: NicknameDialog(requiredSetup: true)),
        ),
      ),
    );

    final suggestedNickname = tester
        .widget<TextField>(find.byKey(const ValueKey('nickname-input')))
        .controller!
        .text;
    expect(suggestedNickname, matches(RegExp(r'^[가-힣]{1,20}$')));
  });

  for (final method in ['google', 'apple']) {
    testWidgets('$method login shows loading only on the clicked button', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      try {
        final google = Completer<GoogleIdentityTokens?>();
        final apple = Completer<AppleIdentityTokens?>();
        await tester.pumpWidget(
          _appScope(
            tokenStorage: _MemoryTokenStorage(),
            onboardingStorage: _MemoryOnboardingStorage(true),
            authRepository: _FakeAuthRepository(),
            supabaseAuth: _FakeSupabaseAuthService(),
            googleIdentityService: _FakeGoogleIdentityService(pending: google),
            appleIdentityService: _FakeAppleIdentityService(pending: apple),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Profile'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(ValueKey('$method-login-button')));
        await tester.pump();
        for (final buttonMethod in ['google', 'apple', 'guest']) {
          final button = tester.widget<AppPrimaryButton>(
            find.byKey(ValueKey('$buttonMethod-login-button')),
          );
          expect(button.isLoading, buttonMethod == method);
          expect(button.onPressed, isNull);
        }
        if (method == 'google') {
          google.complete(null);
        } else {
          apple.complete(null);
        }
        await tester.pumpAndSettle();
        for (final buttonMethod in ['google', 'apple', 'guest']) {
          final button = tester.widget<AppPrimaryButton>(
            find.byKey(ValueKey('$buttonMethod-login-button')),
          );
          expect(button.isLoading, isFalse);
          expect(button.onPressed, isNotNull);
        }
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  }

  testWidgets('iOS Apple login creates a Supabase session and opens Home', (
    WidgetTester tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    try {
      final _FakeSupabaseAuthService supabaseAuth = _FakeSupabaseAuthService();

      await tester.pumpWidget(
        _appScope(
          tokenStorage: _MemoryTokenStorage(),
          onboardingStorage: _MemoryOnboardingStorage(true),
          authRepository: _FakeAuthRepository(),
          supabaseAuth: supabaseAuth,
          appleIdentityService: const _FakeAppleIdentityService(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Start a conversation'), findsOneWidget);
      await tester.tap(find.text('Profile'));
      await tester.pumpAndSettle();

      final googleButton = find.byKey(
        const ValueKey<String>('google-login-button'),
      );
      final appleButton = find.byKey(
        const ValueKey<String>('apple-login-button'),
      );
      final guestButton = find.byKey(
        const ValueKey<String>('guest-login-button'),
      );
      expect(googleButton, findsOneWidget);
      expect(appleButton, findsOneWidget);
      expect(guestButton, findsOneWidget);
      expect(tester.getSize(googleButton), tester.getSize(appleButton));
      expect(tester.getSize(googleButton), tester.getSize(guestButton));
      expect(tester.getSize(googleButton).height, 48);

      await tester.tap(find.text('CONTINUE WITH APPLE'));
      await tester.pumpAndSettle();

      expect(find.text('Start a conversation'), findsOneWidget);
      expect(supabaseAuth.lastAppleIdToken, 'apple-id-token');
      expect(supabaseAuth.lastRawNonce, 'raw-nonce');
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('first launch flows through onboarding and Google login to Home', (
    WidgetTester tester,
  ) async {
    final _MemoryTokenStorage tokenStorage = _MemoryTokenStorage();
    final _MemoryOnboardingStorage onboardingStorage = _MemoryOnboardingStorage(
      false,
    );
    final _FakeAuthRepository authRepository = _FakeAuthRepository();
    final _FakeSupabaseAuthService supabaseAuth = _FakeSupabaseAuthService();

    await tester.pumpWidget(
      _appScope(
        tokenStorage: tokenStorage,
        onboardingStorage: onboardingStorage,
        authRepository: authRepository,
        supabaseAuth: supabaseAuth,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Choose your app language.'), findsOneWidget);

    await tester.tap(find.text('CONTINUE'));
    await tester.pumpAndSettle();
    expect(find.text('What do you want\nto practice?'), findsOneWidget);

    await tester.tap(find.text('CONTINUE'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('CONTINUE'));
    await tester.pumpAndSettle();

    expect(
      find.text('Pick a topic,\nand questions are ready to get you talking.'),
      findsOneWidget,
    );
    expect(
      find.text(
        'Choose what you want to talk about, and get questions you can answer right away.',
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('CONTINUE'));
    await tester.pumpAndSettle();

    expect(
      find.text("You don't have to be perfect.\nLearn naturally as you chat."),
      findsOneWidget,
    );
    expect(
      find.text('Enjoy the conversation and let learning happen naturally.'),
      findsOneWidget,
    );

    await tester.tap(find.text('GET STARTED'));
    await tester.pumpAndSettle();
    expect(find.text('Privacy policy'), findsOneWidget);
    expect(supabaseAuth.anonymousSignInCount, 0);
    await tester.tap(find.text('Agree and continue'));
    await tester.pumpAndSettle();
    expect(authRepository.consentChoices, [true]);

    expect(find.text('Start a conversation'), findsOneWidget);
    expect(supabaseAuth.anonymousSignInCount, 1);
    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('CONTINUE WITH GOOGLE'));
    await tester.pumpAndSettle();

    expect(find.text('Hi, Learner'), findsNothing);
    expect(find.text('Start a conversation'), findsOneWidget);
    expect(onboardingStorage.completed, isTrue);
    expect(onboardingStorage.pendingAppLocale, isNull);
    expect(authRepository.bootstrapAppLocales.first, 'en');
    expect(supabaseAuth.hasSession, isTrue);
    expect(supabaseAuth.lastIdToken, 'google-id-token');

    await tester.ensureVisible(find.text('Start a conversation'));
    await tester.tap(find.text('Start a conversation'));
    await tester.pump(const Duration(seconds: 1));
    await tester.ensureVisible(find.text('FreeChat'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('FreeChat'));
    await tester.pumpAndSettle();

    expect(
      find.text('What would you like to talk about today?'),
      findsOneWidget,
    );
  });

  testWidgets('onboarding and login copy follows Korean system locale', (
    WidgetTester tester,
  ) async {
    tester.binding.platformDispatcher.localesTestValue = const <Locale>[
      Locale('ko'),
    ];
    addTearDown(tester.binding.platformDispatcher.clearLocalesTestValue);

    await tester.pumpWidget(
      _appScope(
        tokenStorage: _MemoryTokenStorage(),
        onboardingStorage: _MemoryOnboardingStorage(false),
        authRepository: _FakeAuthRepository(),
        supabaseAuth: _FakeSupabaseAuthService(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('앱 언어를 선택하세요.'), findsOneWidget);
    expect(find.text('건너뛰기'), findsOneWidget);
    expect(find.text('계속'), findsOneWidget);
    expect(find.text('你想练习什么？'), findsNothing);

    await tester.tap(find.text('계속'));
    await tester.pumpAndSettle();
    expect(find.text('무엇을 연습할까요?'), findsOneWidget);
    await tester.tap(find.text('계속'));
    await tester.pumpAndSettle();

    expect(find.text('진짜 관심사를\n이야기해요.'), findsOneWidget);
    await tester.tap(find.text('계속'));
    await tester.pumpAndSettle();
    expect(find.text('주제만 정하면,\n바로 이야기할 수 있는 질문이 준비돼요.'), findsOneWidget);
    expect(
      find.text('대화하고 싶은 주제를 고르면, 바로 이야기할 수 있는 질문을 받아볼 수 있어요.'),
      findsOneWidget,
    );

    await tester.tap(find.text('계속'));
    await tester.pumpAndSettle();

    expect(find.text('완벽하지 않아도 괜찮아요.\n대화하며 자연스럽게 배워요.'), findsOneWidget);
    expect(find.text('재미있게 대화하고 자연스레 학습해요.'), findsOneWidget);

    await tester.tap(find.text('건너뛰기'));
    await tester.pumpAndSettle();
    expect(find.text('개인정보 처리방침'), findsOneWidget);
    await tester.tap(find.text('나중에 선택'));
    await tester.pumpAndSettle();

    expect(find.text('대화를 시작하세요'), findsOneWidget);
    await tester.tap(find.text('내 정보'));
    await tester.pumpAndSettle();

    expect(find.text('내가 고른 주제로\n대화해요.'), findsOneWidget);
    expect(
      find.text('나에게 중요한 이야기를 나누며 회화를 연습해요.\n관심사가 대화를 이끌어요.'),
      findsOneWidget,
    );
    expect(find.text('Google로 계속하기'), findsOneWidget);
    final Finder loginLogo = find.byKey(
      const ValueKey<String>('login-brand-logo'),
    );
    expect(loginLogo, findsOneWidget);
    expect(
      (tester.widget<Image>(loginLogo).image as AssetImage).assetName,
      'logo_img/KakaoTalk_Photo_2026-10-08-22-20-21 002.png',
    );
    expect(find.text('tomatalk'), findsNothing);
    expect(find.text('나의 주제'), findsNothing);
    expect(find.text('글로벌 뉴스'), findsNothing);
    expect(find.text('GLOBAL NEWS'), findsNothing);
  });

  testWidgets(
    'onboarding app language updates the remaining chrome immediately',
    (WidgetTester tester) async {
      tester.binding.platformDispatcher.localesTestValue = const <Locale>[
        Locale('en'),
      ];
      addTearDown(tester.binding.platformDispatcher.clearLocalesTestValue);

      await tester.pumpWidget(
        _appScope(
          tokenStorage: _MemoryTokenStorage(),
          onboardingStorage: _MemoryOnboardingStorage(false),
          authRepository: _FakeAuthRepository(),
          supabaseAuth: _FakeSupabaseAuthService(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Choose your app language.'), findsOneWidget);
      await tester.tap(find.text('한국어'));
      await tester.pumpAndSettle();

      expect(find.text('앱 언어를 선택하세요.'), findsOneWidget);
      expect(find.text('계속'), findsOneWidget);
      await tester.tap(find.text('계속'));
      await tester.pumpAndSettle();
      expect(find.text('무엇을 연습할까요?'), findsOneWidget);
    },
  );

  testWidgets('returning authenticated user moves from Splash to Home', (
    WidgetTester tester,
  ) async {
    final _MemoryTokenStorage tokenStorage = _MemoryTokenStorage(
      tokens: _tokens,
      deviceId: _deviceId,
    );

    await tester.pumpWidget(
      _appScope(
        tokenStorage: tokenStorage,
        onboardingStorage: _MemoryOnboardingStorage(true),
        authRepository: _FakeAuthRepository(),
        supabaseAuth: _FakeSupabaseAuthService(hasSession: true),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Hi, Learner'), findsNothing);
    expect(
      find.text('Practice conversation with your own topics.'),
      findsNothing,
    );
  });

  testWidgets('authenticated user can open Roleplay Setup from Home', (
    WidgetTester tester,
  ) async {
    final _MemoryTokenStorage tokenStorage = _MemoryTokenStorage(
      tokens: _tokens,
      deviceId: _deviceId,
    );

    await tester.pumpWidget(
      _appScope(
        tokenStorage: tokenStorage,
        onboardingStorage: _MemoryOnboardingStorage(true),
        authRepository: _FakeAuthRepository(),
        supabaseAuth: _FakeSupabaseAuthService(hasSession: true),
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Start a conversation'));
    await tester.tap(find.text('Start a conversation'));
    await tester.pump(const Duration(seconds: 1));
    await tester.ensureVisible(find.text('Role Playing'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Role Playing'));
    await tester.pumpAndSettle();

    expect(find.text('Choose a situation'), findsOneWidget);
    expect(find.text('Cafe order'), findsOneWidget);
  });

  testWidgets('authenticated user can open the direct History route', (
    WidgetTester tester,
  ) async {
    final _MemoryTokenStorage tokenStorage = _MemoryTokenStorage(
      tokens: _tokens,
      deviceId: _deviceId,
    );

    await tester.pumpWidget(
      _appScope(
        tokenStorage: tokenStorage,
        onboardingStorage: _MemoryOnboardingStorage(true),
        authRepository: _FakeAuthRepository(),
        supabaseAuth: _FakeSupabaseAuthService(hasSession: true),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('View all'), findsNothing);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(CuritalkApp)),
    );
    container.read(appRouterProvider).go(AppRoute.history);
    await tester.pumpAndSettle();

    expect(find.text('No conversations yet.'), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('Home'), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);
  });

  testWidgets('authenticated user can log out from Profile tab', (
    WidgetTester tester,
  ) async {
    final _MemoryTokenStorage tokenStorage = _MemoryTokenStorage(
      tokens: _tokens,
      deviceId: _deviceId,
    );
    final _FakeSupabaseAuthService supabaseAuth = _FakeSupabaseAuthService(
      hasSession: true,
    );

    await tester.pumpWidget(
      _appScope(
        tokenStorage: tokenStorage,
        onboardingStorage: _MemoryOnboardingStorage(true),
        authRepository: _FakeAuthRepository(),
        supabaseAuth: supabaseAuth,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Log out'));
    await tester.tap(find.text('Log out'));
    await tester.pumpAndSettle();

    expect(supabaseAuth.hasSession, isTrue);
    expect(supabaseAuth.anonymousSignInCount, 1);
    expect(
      find.text('Practice conversation with your own topics.'),
      findsOneWidget,
    );
    await tester.tap(find.text('CONTINUE AS GUEST'));
    await tester.pumpAndSettle();
    expect(find.text('Start a conversation'), findsOneWidget);
  });

  testWidgets('Profile tab stays open after refresh', (tester) async {
    await tester.pumpWidget(
      _appScope(
        tokenStorage: _MemoryTokenStorage(tokens: _tokens, deviceId: _deviceId),
        onboardingStorage: _MemoryOnboardingStorage(true),
        authRepository: _FakeAuthRepository(),
        supabaseAuth: _FakeSupabaseAuthService(hasSession: true),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(CircleAvatar), findsNothing);
    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(CuritalkApp)),
    );
    expect(
      container.read(appRouterProvider).routeInformationProvider.value.uri.path,
      AppRoute.profile,
    );
    await container.read(authControllerProvider.notifier).refreshProfile();
    await tester.pumpAndSettle();
    expect(
      container.read(appRouterProvider).routeInformationProvider.value.uri.path,
      AppRoute.profile,
    );
    expect(
      container.read(appRouterProvider).routeInformationProvider.value.uri.path,
      AppRoute.profile,
    );
  });

  testWidgets('login unexpected error copy follows Korean system locale', (
    WidgetTester tester,
  ) async {
    tester.binding.platformDispatcher.localesTestValue = const <Locale>[
      Locale('ko'),
    ];
    addTearDown(tester.binding.platformDispatcher.clearLocalesTestValue);

    await tester.pumpWidget(
      _appScope(
        tokenStorage: _MemoryTokenStorage(),
        onboardingStorage: _MemoryOnboardingStorage(true),
        authRepository: _FakeAuthRepository(),
        googleIdentityService: _FakeGoogleIdentityService(
          signInError: StateError('unexpected'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('내 정보'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Google로 계속하기'));
    await tester.pumpAndSettle();

    expect(find.text('로그인을 완료할 수 없어요. 다시 시도해 주세요.'), findsOneWidget);
    expect(
      find.text('Sign-in could not be completed. Please try again.'),
      findsNothing,
    );
  });
}

const String _deviceId = '550e8400-e29b-41d4-a716-446655440000';
const AuthTokens _tokens = AuthTokens(
  accessToken: 'access-token',
  refreshToken: 'refresh-token',
);
final UserProfile _user = UserProfile(
  id: 'user-id',
  email: 'learner@example.com',
  name: 'Learner Kim',
  nickname: 'Learner Kim',
  isActive: true,
  oauthProvider: 'google',
  createdAt: DateTime.utc(2026, 6, 24),
  updatedAt: DateTime.utc(2026, 6, 24),
);
final UserProfile _guest = UserProfile(
  id: 'guest-id',
  email: null,
  name: 'Guest',
  isActive: true,
  isGuest: true,
  createdAt: DateTime.utc(2026, 11, 23),
  updatedAt: DateTime.utc(2026, 11, 23),
);

ProviderScope _appScope({
  required _MemoryTokenStorage tokenStorage,
  required _MemoryOnboardingStorage onboardingStorage,
  required _FakeAuthRepository authRepository,
  _FakeSupabaseAuthService? supabaseAuth,
  _FakeGoogleIdentityService googleIdentityService =
      const _FakeGoogleIdentityService(),
  AppleIdentityService appleIdentityService = const _FakeAppleIdentityService(),
  BillingController Function()? billingController,
}) {
  final auth = supabaseAuth ?? _FakeSupabaseAuthService();
  auth.onAnonymousSignIn = () => authRepository.user = _guest;
  auth.onMemberSignIn = () => authRepository.user = _user.copyWith(
    appLocale: authRepository.user.appLocale,
  );
  final accountStorage = _MemorySecureStorage();
  return ProviderScope(
    overrides: [
      snackWidgetBridgeProvider.overrideWithValue(NoSnackWidgetBridge()),
      billingControllerProvider.overrideWith(
        billingController ?? NoBillingController.new,
      ),
      tokenStorageProvider.overrideWithValue(tokenStorage),
      installationIdServiceProvider.overrideWithValue(
        InstallationIdService(tokenStorage, generateId: () => _deviceId),
      ),
      onboardingStorageProvider.overrideWithValue(onboardingStorage),
      accountLocalDataProvider.overrideWithValue(
        AccountLocalData(accountStorage),
      ),
      googleIdentityServiceProvider.overrideWithValue(googleIdentityService),
      appleIdentityServiceProvider.overrideWithValue(appleIdentityService),
      authRepositoryProvider.overrideWithValue(authRepository),
      languagePreferencesRepositoryProvider.overrideWithValue(
        _FakeLanguagePreferencesRepository(),
      ),
      supabaseAuthServiceProvider.overrideWithValue(auth),
      conversationHistoryRepositoryProvider.overrideWithValue(
        const _FakeHistoryRepository(),
      ),
      conversationAccessRepositoryProvider.overrideWithValue(
        const _FakeConversationAccessRepository(),
      ),
      homeRepositoryProvider.overrideWithValue(const _FakeHomeRepository()),
      topicPrepRepositoryProvider.overrideWithValue(
        const _FakeTopicPrepRepository(),
      ),
    ],
    child: const CuritalkApp(),
  );
}

class _CountingBillingController extends NoBillingController {
  int buildCount = 0;
  int retryCount = 0;
  @override
  BillingUiState build() {
    buildCount++;
    return super.build();
  }

  @override
  Future<void> retryPendingPurchases() async {
    retryCount++;
  }
}

class _FakeAppleIdentityService implements AppleIdentityService {
  const _FakeAppleIdentityService({this.pending});

  final Completer<AppleIdentityTokens?>? pending;

  @override
  Future<AppleIdentityTokens?> signIn() async => pending != null
      ? await pending!.future
      : const AppleIdentityTokens(
          idToken: 'apple-id-token',
          rawNonce: 'raw-nonce',
        );
}

class _FakeGoogleIdentityService implements GoogleIdentityService {
  const _FakeGoogleIdentityService({this.signInError, this.pending});

  final Completer<GoogleIdentityTokens?>? pending;

  final Object? signInError;

  @override
  Future<GoogleIdentityTokens?> signIn() async {
    if (pending != null) return pending!.future;
    final Object? error = signInError;
    if (error != null) {
      throw error;
    }
    return const GoogleIdentityTokens(
      idToken: 'google-id-token',
      accessToken: 'google-access-token',
    );
  }

  @override
  Future<void> signOut() async {}
}

class _FakeAuthRepository
    implements AuthRepository, NicknameRepository, AIConsentRepository {
  UserProfile user = _user;
  bool failNicknameUpdate = false;
  bool consentAccepted = true;
  bool failConsentSave = false;
  bool failConsentLoad = false;
  final List<bool> consentChoices = [];

  AIConsentStatus _consentStatus(bool accepted) => AIConsentStatus(
    accepted: accepted,
    noticeAcknowledged: accepted,
    requiredVersions: const {
      'privacy_policy': 'privacy-v1',
      'ai_data_processing': 'ai-v1',
    },
    acceptedVersions: const {},
    missing: accepted ? const [] : const ['ai_data_processing'],
    privacyPolicyUrl: 'https://example.com/privacy',
    privacyPolicyUrlEn: 'https://example.com/en/privacy',
  );
  @override
  Future<AIConsentStatus> getAINotice() async => _consentStatus(false);
  @override
  Future<AIConsentStatus> getAIConsentStatus() async {
    if (failConsentLoad) throw StateError('offline');
    return _consentStatus(consentAccepted);
  }

  @override
  Future<AIConsentStatus> recordAIConsentChoice(
    AIConsentStatus notice, {
    required bool acceptAI,
  }) async {
    if (failConsentSave) throw StateError('offline');
    consentChoices.add(acceptAI);
    consentAccepted = acceptAI;
    return _consentStatus(consentAccepted);
  }

  String? lastBootstrapAppLocale;
  final List<String?> bootstrapAppLocales = <String?>[];
  @override
  Future<UserProfile> bootstrap(
    LearningLanguageContext? pendingLanguage,
    String? pendingAppLocale,
  ) async {
    lastBootstrapAppLocale = pendingAppLocale;
    bootstrapAppLocales.add(pendingAppLocale);
    user = UserProfile(
      id: user.id,
      email: user.email,
      name: user.name,
      nickname: user.nickname,
      isActive: user.isActive,
      isAdmin: user.isAdmin,
      isGuest: user.isGuest,
      oauthProvider: user.oauthProvider,
      language: pendingLanguage ?? user.language,
      appLocale: pendingAppLocale ?? user.appLocale,
      createdAt: user.createdAt,
      updatedAt: user.updatedAt,
      lastActiveAt: user.lastActiveAt,
    );
    return user;
  }

  @override
  Future<UserProfile> getCurrentUser() async => user;
  @override
  Future<UserProfile> updateNickname(String nickname) async {
    if (failNicknameUpdate) throw StateError('offline');
    return user = user.copyWith(nickname: nickname);
  }
}

class _FakeSupabaseAuthService
    implements SupabaseAuthService, AnonymousAuthService {
  _FakeSupabaseAuthService({this.hasSession = false});

  bool hasSession;
  String? lastIdToken;
  String? lastAppleIdToken;
  String? lastRawNonce;
  int anonymousSignInCount = 0;
  bool failAnonymousSignIn = false;
  void Function()? onAnonymousSignIn;
  void Function()? onMemberSignIn;

  @override
  Stream<SupabaseSessionChange> get authStateChanges =>
      const Stream<SupabaseSessionChange>.empty();

  @override
  Future<void> expireSession() => signOut();

  @override
  Future<bool> hasCurrentSession() async => hasSession;

  @override
  Future<void> signInAnonymously() async {
    anonymousSignInCount += 1;
    if (failAnonymousSignIn) throw StateError("offline");
    hasSession = true;
    onAnonymousSignIn?.call();
  }

  @override
  Future<String?> readAccessToken() async =>
      hasSession ? 'supabase-access-token' : null;

  @override
  Future<String?> refreshAccessToken({
    required String? previousAccessToken,
  }) async {
    return hasSession ? 'supabase-refreshed-token' : null;
  }

  @override
  Future<void> signInWithGoogleTokens({
    required String idToken,
    required String accessToken,
  }) async {
    lastIdToken = idToken;
    hasSession = true;
    onMemberSignIn?.call();
  }

  @override
  Future<void> signInWithAppleToken({
    required String idToken,
    required String rawNonce,
  }) async {
    lastAppleIdToken = idToken;
    lastRawNonce = rawNonce;
    hasSession = true;
    onMemberSignIn?.call();
  }

  @override
  Future<void> signOut() async {
    hasSession = false;
  }
}

class _FakeConversationAccessRepository
    implements ConversationAccessRepository {
  const _FakeConversationAccessRepository();

  @override
  Future<ConversationAccess> getAccess() async =>
      const ConversationAccess.disabled();

  @override
  Future<ConversationTurnAccess> getTurnAccess(String conversationId) async =>
      const ConversationTurnAccess.disabled();
}

class _MemorySecureStorage implements SecureStorageBackend {
  final Map<String, String> values = <String, String>{};

  @override
  Future<void> delete(String key) async => values.remove(key);

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;
}

class _FakeHomeRepository implements HomeRepository {
  const _FakeHomeRepository();

  @override
  Future<List<ConversationSummary>> listRecentConversations({
    int limit = 5,
  }) async {
    return const <ConversationSummary>[];
  }
}

class _FakeTopicPrepRepository implements TopicPrepRepository {
  const _FakeTopicPrepRepository();

  @override
  Future<TopicPrepResult> prepareTopic(String topic) {
    throw UnimplementedError('Topic prep is not exercised in app flow tests.');
  }
}

class _MemoryOnboardingStorage implements OnboardingStorage {
  _MemoryOnboardingStorage(this.completed);

  bool completed;
  LearningLanguageContext? pendingLanguage;
  String? pendingAppLocale;

  @override
  Future<void> clearPendingAppLocale() async {
    pendingAppLocale = null;
  }

  @override
  Future<void> clearPendingLanguageContext() async {
    pendingLanguage = null;
  }

  @override
  Future<bool> isCompleted() async => completed;

  @override
  Future<void> markCompleted() async {
    completed = true;
  }

  @override
  Future<LearningLanguageContext?> readPendingLanguageContext() async {
    return pendingLanguage;
  }

  @override
  Future<String?> readPendingAppLocale() async => pendingAppLocale;

  @override
  Future<void> writePendingAppLocale(String appLocale) async {
    pendingAppLocale = appLocale;
  }

  @override
  Future<void> writePendingLanguageContext(
    LearningLanguageContext context,
  ) async {
    pendingLanguage = context;
  }
}

class _FakeLanguagePreferencesRepository
    implements LanguagePreferencesRepository {
  @override
  Future<LearningLanguageContext> getLanguagePreferences() async {
    return LearningLanguageContext.defaultContext;
  }

  @override
  Future<LearningLanguageContext> updateLanguagePreferences(
    LearningLanguageContext context,
  ) async {
    return context;
  }
}

class _MemoryTokenStorage implements TokenStorage {
  _MemoryTokenStorage({this.tokens, this.deviceId});

  AuthTokens? tokens;
  String? deviceId;

  @override
  Future<void> clearTokens() async {
    tokens = null;
  }

  @override
  Future<String?> readAccessToken() async => tokens?.accessToken;

  @override
  Future<String?> readDeviceId() async => deviceId;

  @override
  Future<AuthTokens?> readTokens() async => tokens;

  @override
  Future<void> writeDeviceId(String deviceId) async {
    this.deviceId = deviceId;
  }

  @override
  Future<void> writeTokens(AuthTokens tokens) async {
    this.tokens = tokens;
  }
}

class _FakeHistoryRepository implements ConversationHistoryRepository {
  const _FakeHistoryRepository();
  @override
  Future<ConversationPage> list({int offset = 0, int limit = 20}) async =>
      const ConversationPage(items: [], nextOffset: 0, hasMore: false);
}
