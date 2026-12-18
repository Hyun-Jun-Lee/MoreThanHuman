import '../../../support/no_snack_widget_bridge.dart';
import 'package:curitalk/core/storage/snack_widget_bridge.dart';
import 'package:curitalk/core/notifications/ios_badge_bridge.dart';
import 'package:curitalk/core/notifications/badge_sync_controller.dart';
import 'dart:async';
import 'package:curitalk/app/router/app_router.dart';
import 'package:go_router/go_router.dart';
import 'dart:convert';
import 'package:curitalk/features/profile/presentation/profile_screen.dart';

import 'package:curitalk/app/theme/app_theme.dart';
import 'package:curitalk/app/theme/tokens/tokens.dart';
import 'package:curitalk/core/storage/storage.dart';
import 'package:curitalk/core/widgets/app_color_block_card.dart';
import 'package:curitalk/features/auth/auth.dart';
import 'package:curitalk/features/billing/billing_repository.dart';
import 'package:curitalk/features/conversation/conversation.dart';
import 'package:curitalk/features/home/home.dart';
import 'package:curitalk/features/home/application/daily_snack_basket_controller.dart';
import 'package:curitalk/features/home/application/weekly_topics_controller.dart';
import 'package:curitalk/features/home/domain/daily_snack_basket.dart';
import 'package:curitalk/features/home/domain/weekly_topic.dart';
import 'package:curitalk/features/home/presentation/widgets/weekly_topic_loop.dart';
import 'package:curitalk/features/language/language.dart';
import 'package:curitalk/features/onboarding/onboarding.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import '../snack_test_fixtures.dart';
import 'package:curitalk/features/home/data/snack_basket_reset_repository.dart';

void main() {
  testWidgets(
    'profile badge settings use the language card layout and disable persists',
    (tester) async {
      final storage = MemorySnackStorage();
      await storage.write('badge.choice.user-id', 'enabled');
      await tester.pumpWidget(
        _homeApp(
          profile: true,
          billingPlan: 'member',
          snackStorage: storage,
          badgeBridge: _AllowedBadgeBridge(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('profile-badge-settings-card')),
        250,
      );
      final languageCard = find.byKey(
        const ValueKey('profile-language-settings-card'),
      );
      final badgeCard = find.byKey(
        const ValueKey('profile-badge-settings-card'),
      );
      expect(
        tester.getSize(badgeCard).width,
        tester.getSize(languageCard).width,
      );
      expect(find.text('On'), findsOneWidget);
      expect(find.text('Off'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('profile-badge-false')));
      await tester.pumpAndSettle();
      expect(await storage.read('badge.choice.user-id'), 'disabled');
      await tester.tap(find.byKey(const ValueKey('profile-badge-true')));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(await storage.read('badge.choice.user-id'), 'enabled');
      await tester.scrollUntilVisible(find.text('Privacy policy'), 250);
      expect(
        tester.getTopLeft(find.text('Privacy policy')).dy,
        greaterThan(
          tester
              .getBottomLeft(find.byKey(const ValueKey('profile-account-card')))
              .dy,
        ),
      );
    },
  );

  testWidgets('home refreshes unread marker after a reply change', (
    tester,
  ) async {
    final repository = _FakeHomeRepository(
      conversations: [
        ConversationSummary(
          id: 'unread',
          title: 'Unread conversation',
          kind: ConversationKind.freeChat,
          messageCount: 2,
          isActive: true,
          hasUnreadReply: true,
          updatedAt: DateTime(2026),
        ),
      ],
    );
    await tester.pumpWidget(_homeApp(homeRepository: repository));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('unread-reply-badge')), findsOneWidget);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(HomeScreen)),
    );
    repository.conversations
      ..clear()
      ..add(
        ConversationSummary(
          id: 'unread',
          title: 'Unread conversation',
          kind: ConversationKind.freeChat,
          messageCount: 2,
          isActive: true,
          updatedAt: DateTime(2026),
        ),
      );
    container.read(badgeSyncControllerProvider).refresh();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('unread-reply-badge')), findsNothing);
  });

  testWidgets(
    'profile store shows both balances and opens from the values',
    (tester) async {
      tester.view.physicalSize = const Size(320, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final router = GoRouter(
        routes: [
          GoRoute(path: '/', builder: (_, _) => const ProfileScreen()),
          GoRoute(
            path: AppRoute.paywall,
            builder: (_, _) => const Scaffold(body: Text('Store destination')),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        _homeApp(
          profileRouter: router,
          locale: const Locale('ko'),
          billingPlan: 'member',
        ),
      );
      await tester.pumpAndSettle();
      final credits = find.text('남은 대화권');
      final slots = find.text('대화창 슬롯');
      expect(find.text('대화 상점'), findsOneWidget);
      expect(find.text('10회'), findsOneWidget);
      expect(find.text('총 1개'), findsOneWidget);
      expect(tester.getTopLeft(credits).dy, tester.getTopLeft(slots).dy);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(slots).dy,
        greaterThan(tester.getBottomLeft(find.text('10회')).dy),
      );
      await tester.tap(find.text('총 1개'));
      await tester.pumpAndSettle();
      expect(find.text('Store destination'), findsOneWidget);
    },
    variant: TargetPlatformVariant({
      TargetPlatform.iOS,
      TargetPlatform.android,
    }),
  );

  testWidgets('English profile uses sentence learning-language actions', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _homeApp(
        profile: true,
        platform: TargetPlatform.iOS,
        billingPlan: 'free',
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('10'), findsOneWidget);
    expect(find.text('1 total'), findsOneWidget);
    expect(find.text('Credits remaining'), findsOneWidget);
    expect(find.text('Conversation slots'), findsOneWidget);
    expect(find.text('Conversation store'), findsOneWidget);
    expect(find.text('Learn English in Korean'), findsOneWidget);
    expect(find.text('Learn Korean in English'), findsOneWidget);
    expect(find.text('SHOW MORE'), findsNothing);
    expect(find.text('App language'), findsNothing);
  });

  testWidgets('profile waits for a confirmed plan before showing Free', (
    WidgetTester tester,
  ) async {
    final entitlement = Completer<BillingEntitlement>();
    await tester.pumpWidget(
      _homeApp(
        profile: true,
        platform: TargetPlatform.iOS,
        billingGetter: () => entitlement.future,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Checking your balance.'), findsOneWidget);
    final loadingImage = tester.widget<Image>(
      find.byKey(const ValueKey('profile-subscription-loading')),
    );
    expect(
      (loadingImage.image as AssetImage).assetName,
      'assets/images/loading/profile_subscription_tomato.gif',
    );
    expect(find.text('Please wait a moment.'), findsOneWidget);
    expect(find.text('10'), findsNothing);
    expect(find.text('1 total'), findsNothing);

    entitlement.complete(
      const BillingEntitlement(
        plan: 'member',
        status: 'active',
        remainingTurns: 15,
        slotLimit: 2,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('2 total'), findsOneWidget);
    expect(find.text('Checking your balance.'), findsNothing);
    expect(
      find.byKey(const ValueKey('profile-subscription-loading')),
      findsNothing,
    );
  });

  testWidgets('profile reports subscription lookup failure without Free', (
    WidgetTester tester,
  ) async {
    final retry = Completer<BillingEntitlement>();
    var reads = 0;
    await tester.pumpWidget(
      _homeApp(
        profile: true,
        platform: TargetPlatform.iOS,
        billingGetter: () {
          reads += 1;
          return reads == 1
              ? Future<BillingEntitlement>.error(
                  StateError('Subscription unavailable'),
                )
              : retry.future;
        },
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Could not check your balance.'), findsOneWidget);
    expect(find.text('Pull down to try again.'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('profile-subscription-loading')),
      findsNothing,
    );
    expect(find.text('10'), findsNothing);
    expect(find.text('1 total'), findsNothing);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(ProfileScreen)),
      listen: false,
    );
    container.invalidate(billingEntitlementProvider);
    await tester.pump();
    await tester.pump();
    expect(find.text('Checking your balance.'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('profile-subscription-loading')),
      findsOneWidget,
    );

    retry.complete(
      const BillingEntitlement(
        plan: 'member',
        status: 'active',
        remainingTurns: 10,
        slotLimit: 1,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('1 total'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('profile-subscription-loading')),
      findsNothing,
    );
  });

  testWidgets('profile hides stale balances during a failed recheck', (
    WidgetTester tester,
  ) async {
    final nextEntitlement = Completer<BillingEntitlement>();
    var reads = 0;
    await tester.pumpWidget(
      _homeApp(
        profile: true,
        platform: TargetPlatform.iOS,
        billingGetter: () {
          reads += 1;
          return reads == 1
              ? const BillingEntitlement(
                  plan: 'member',
                  status: 'active',
                  remainingTurns: 10,
                  slotLimit: 1,
                )
              : nextEntitlement.future;
        },
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('1 total'), findsOneWidget);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(ProfileScreen)),
      listen: false,
    );
    container.invalidate(billingEntitlementProvider);
    await tester.pump();
    await tester.pump();
    expect(reads, 2);
    expect(container.read(billingEntitlementProvider).isLoading, isTrue);
    expect(find.text('Checking your balance.'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('profile-subscription-loading')),
      findsOneWidget,
    );
    expect(find.text('1 total'), findsNothing);

    nextEntitlement.completeError(StateError('Subscription unavailable'));
    await tester.pumpAndSettle();
    expect(find.text('Could not check your balance.'), findsOneWidget);
    expect(find.text('1 total'), findsNothing);
    expect(
      find.byKey(const ValueKey('profile-subscription-loading')),
      findsNothing,
    );
  });

  testWidgets('pulling down profile reloads account and subscription', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(400, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final authRepository = _FakeAuthRepository();
    var plan = 'free';
    var entitlementReads = 0;
    await tester.pumpWidget(
      _homeApp(
        profile: true,
        platform: TargetPlatform.iOS,
        authRepository: authRepository,
        billingGetter: () {
          entitlementReads += 1;
          return BillingEntitlement(
            plan: 'member',
            status: 'active',
            remainingTurns: plan == 'free' ? 10 : 15,
            slotLimit: plan == 'free' ? 1 : 2,
          );
        },
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Learner Kim'), findsOneWidget);
    expect(find.text('1 total'), findsOneWidget);

    authRepository.nickname = 'Updated Learner';
    plan = 'advance';
    await tester.drag(find.byType(SingleChildScrollView), const Offset(0, 350));
    await tester.pumpAndSettle();

    expect(authRepository.currentUserReads, 1);
    expect(authRepository.bootstrapReads, 1);
    expect(entitlementReads, 2);
    expect(find.text('Updated Learner'), findsOneWidget);
    expect(find.text('2 total'), findsOneWidget);
  });

  testWidgets('home delegates navigation to the shared shell', (tester) async {
    await tester.pumpWidget(
      _homeApp(conversations: _recentConversations(count: 5)),
    );
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsNothing);
    expect(find.byType(FloatingActionButton), findsNothing);
    expect(find.byType(CircleAvatar), findsNothing);
    expect(find.text('KR → EN'), findsOneWidget);
    final logo = find.byKey(const ValueKey('home-brand-logo'));
    expect(logo, findsOneWidget);
    expect(find.text('tomatalk'), findsNothing);
    expect(tester.getSize(logo), const Size(164, 40));
    expect(
      (tester.widget<Image>(logo).image as AssetImage).assetName,
      'logo_img/KakaoTalk_Photo_2026-10-08-22-20-21 002.png',
    );
    expect(tester.getTopLeft(logo).dx, AppSpacing.screenPadding - 8);
    expect(
      tester.getTopRight(find.text('KR → EN')).dx,
      greaterThan(tester.getTopRight(logo).dx),
    );
    expect(find.text('Conversation 3'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('home-conversations-expand')),
      findsNothing,
    );
    expect(
      find.widgetWithText(FilledButton, 'Start a conversation'),
      findsOneWidget,
    );
  });

  testWidgets(
    'full slot keeps the real recent conversation and blocks creation',
    (tester) async {
      await tester.pumpWidget(
        _homeApp(
          platform: TargetPlatform.iOS,
          conversations: _recentConversations(count: 1),
          access: const ConversationAccess(
            enabled: true,
            canCreate: false,
            usedSlots: 1,
            slotLimit: 1,
            remainingSlots: 0,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Conversation 1'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('locked-additional-conversation-home')),
        findsNothing,
      );
      await tester.tap(
        find.widgetWithText(FilledButton, 'Start a conversation'),
      );
      await tester.pumpAndSettle();
      expect(
        find.text(
          'All conversation slots are in use. Delete a conversation or add slots. Deleting does not return used conversation credits.',
        ),
        findsWidgets,
      );
      expect(find.widgetWithText(FilledButton, 'Open store'), findsOneWidget);
      expect(find.text('Subscription'), findsNothing);
      expect(find.text('FreeChat'), findsNothing);
    },
  );

  testWidgets('profile displays account and language settings', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(320, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_homeApp(profile: true));
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.menu_rounded), findsNothing);

    expect(find.text('Account'), findsNothing);
    expect(find.text('CANCEL'), findsNothing);
    expect(find.text('Learner Kim'), findsOneWidget);
    expect(find.text('Profile and nickname'), findsNothing);
    expect(find.text('learner@example.com'), findsNothing);
    final accountName = tester.widget<Text>(find.text('Learner Kim'));
    expect(accountName.style?.fontSize, AppTypography.body.fontSize);
    expect(accountName.maxLines, 1);
    expect(accountName.overflow, TextOverflow.ellipsis);
    expect(find.text('Log out'), findsOneWidget);
    expect(find.text('Delete account'), findsOneWidget);
    expect(find.text('Language settings'), findsNothing);
    expect(find.text('App language'), findsNothing);
    expect(find.text('Language used for menus and guidance'), findsNothing);
    expect(find.text('Applies to new conversations.'), findsOneWidget);
    expect(
      tester
          .getSize(
            find.byKey(const ValueKey('profile-learning-language-ko-en')),
          )
          .height,
      greaterThanOrEqualTo(44),
    );
    expect(
      tester.widget<Text>(find.text('Delete account')).style?.color,
      Theme.of(tester.element(find.text('Delete account'))).colorScheme.error,
    );
    expect(find.text('LEARNING LANGUAGE'), findsNothing);
    expect(find.bySemanticsLabel('Learn English in Korean'), findsOneWidget);
    expect(find.textContaining('CHINESE'), findsNothing);
    expect(
      tester.getTopLeft(find.text('Learn English in Korean')).dy,
      tester.getTopLeft(find.text('Learn Korean in English')).dy,
    );
    expect(
      tester.getTopLeft(find.text('Log out')).dy,
      greaterThan(tester.getTopLeft(find.text('Learning language')).dy),
    );
    expect(find.byKey(const ValueKey('profile-account-card')), findsOneWidget);
  });

  testWidgets('profile shows only two Korean language pair chips', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(320, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _homeApp(profile: true, locale: const Locale('ko')),
    );
    await tester.pumpAndSettle();

    expect(find.text('한국어로 영어 공부하기'), findsOneWidget);
    expect(find.text('영어로 한국어 공부하기'), findsOneWidget);
    expect(find.text('로그아웃'), findsOneWidget);
    expect(find.text('언어 설정'), findsNothing);
    expect(find.text('계정'), findsNothing);
    expect(find.text('앱 언어'), findsNothing);
    expect(find.text('메뉴와 안내에 사용하는 언어'), findsNothing);
    expect(find.text('새로 시작하는 대화에 적용돼요.'), findsOneWidget);
    expect(find.textContaining('중국어'), findsNothing);
    expect(
      tester.getTopLeft(find.text('한국어로 영어 공부하기')).dy,
      tester.getTopLeft(find.text('영어로 한국어 공부하기')).dy,
    );

    final Text koreanToEnglish = tester.widget<Text>(find.text('한국어로 영어 공부하기'));
    final List<InlineSpan> spans =
        (koreanToEnglish.textSpan as TextSpan).children!;
    expect((spans[0] as TextSpan).style?.fontWeight, FontWeight.w700);
    expect((spans[1] as TextSpan).style?.fontWeight, isNot(FontWeight.w700));
    expect((spans[2] as TextSpan).style?.fontWeight, FontWeight.w700);
    expect((spans[3] as TextSpan).style?.fontWeight, isNot(FontWeight.w700));
    expect(find.bySemanticsLabel('한국어로 영어 공부하기'), findsOneWidget);
  });

  testWidgets('language pair confirmation keeps Profile open', (
    WidgetTester tester,
  ) async {
    final _FakeLanguagePreferencesRepository languageRepository =
        _FakeLanguagePreferencesRepository();
    final _FakeAuthRepository authRepository = _FakeAuthRepository(
      languageProvider: () => languageRepository.currentLanguage,
    );

    await tester.pumpWidget(
      _homeApp(
        profile: true,
        authRepository: authRepository,
        languagePreferencesRepository: languageRepository,
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Learn Korean in English'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Learn Korean in English'));
    await tester.pumpAndSettle();
    expect(find.text('Save this change?'), findsOneWidget);
    await tester.tap(find.text('CHANGE'));
    await tester.pumpAndSettle();

    expect(find.text('Profile'), findsOneWidget);
    expect(
      languageRepository.currentLanguage.targetLanguage,
      LearningLanguageCode.ko,
    );
  });

  testWidgets('language pair confirmation failure omits policy note', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _homeApp(
        profile: true,
        languagePreferencesRepository: _FakeLanguagePreferencesRepository(
          throwOnUpdate: true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Learn Korean in English'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Learn Korean in English'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('CHANGE'));
    await tester.pumpAndSettle();

    expect(find.text('Language pair could not be saved.'), findsOneWidget);
    expect(
      find.text(
        'Applies to new conversations. Existing conversations keep the language pair they started with.',
      ),
      findsNothing,
    );
  });

  testWidgets('canceling a language pair change keeps the current setting', (
    WidgetTester tester,
  ) async {
    final _FakeLanguagePreferencesRepository languageRepository =
        _FakeLanguagePreferencesRepository();
    await tester.pumpWidget(
      _homeApp(
        profile: true,
        languagePreferencesRepository: languageRepository,
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Learn Korean in English'));
    await tester.tap(find.text('Learn Korean in English'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('CANCEL'));
    await tester.pumpAndSettle();

    expect(
      languageRepository.currentLanguage,
      LearningLanguageContext.defaultContext,
    );
    expect(find.text('ACCOUNT'), findsNothing);
  });

  testWidgets('Home add button opens start conversation sheet', (
    WidgetTester tester,
  ) async {
    ConversationStartType? selectedType;

    await tester.pumpWidget(
      _homeApp(
        onStartTypeSelected: (ConversationStartType type) {
          selectedType = type;
        },
      ),
    );
    await tester.pumpAndSettle();

    final Finder addButton = find.widgetWithText(
      FilledButton,
      'Start a conversation',
    );
    await tester.tap(addButton);
    await tester.pumpAndSettle();

    expect(find.text('FreeChat'), findsOneWidget);

    await tester.tap(find.text('FreeChat'));
    await tester.pumpAndSettle();

    expect(selectedType, ConversationStartType.freeChat);
  });

  testWidgets('Home empty state shows a single start conversation CTA', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(_homeApp());
    await tester.pumpAndSettle();

    expect(
      find.widgetWithText(FilledButton, 'Start a conversation'),
      findsOneWidget,
    );
    expect(find.text('Start a conversation'), findsOneWidget);
  });

  testWidgets('Today tomatoes title is centered with its existing style', (
    tester,
  ) async {
    await tester.pumpWidget(_homeApp());
    await tester.pumpAndSettle();

    final title = find.text("Today's Tomatoes");
    expect(title, findsOneWidget);
    expect(find.text('View all'), findsNothing);
    expect(find.text('Recent'), findsNothing);
    expect(tester.widget<Text>(title).textAlign, TextAlign.center);
    expect(
      tester.widget<Text>(title).style?.fontSize,
      AppTypography.button.fontSize,
    );
    expect(
      tester.getTopLeft(title).dx,
      AppSpacing.screenPadding + AppSpacing.sm,
    );
  });

  testWidgets('weekly topics remain visible beside recent conversations', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _homeApp(
        conversations: _recentConversations(count: 1),
        weeklyTopics: const WeeklyTopics(
          weekStart: '2026-09-28',
          topics: [WeeklyTopic(id: 'topic-1', text: '오늘의 취미 이야기')],
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));

    expect(find.text('Conversation 1'), findsOneWidget);
    expect(find.byType(WeeklyTopicLoop), findsOneWidget);
    expect(
      tester.getBottomLeft(find.text("Today's Tomatoes")).dy,
      lessThan(tester.getTopLeft(find.byType(WeeklyTopicLoop)).dy),
    );
    expect(
      tester.getBottomLeft(find.byType(WeeklyTopicLoop)).dy,
      lessThan(tester.getTopLeft(find.text('Conversation 1')).dy),
    );
    expect(find.text('Suggested starting points'), findsNothing);
    expect(
      find.ancestor(
        of: find.byType(WeeklyTopicLoop),
        matching: find.byType(AppColorBlockCard),
      ),
      findsNothing,
    );
    expect(find.text('Start a conversation'), findsOneWidget);
  });

  testWidgets('canceling a suggested topic leaves conversations unchanged', (
    WidgetTester tester,
  ) async {
    final repository = _DeferredSuggestedConversationRepository();
    await tester.pumpWidget(
      _homeApp(
        weeklyTopics: _publishedTopics,
        conversationRepository: repository,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));

    await tester.tap(find.byKey(const ValueKey('weekly-topic-topic-1-1')));
    await tester.pump();
    expect(
      tester
          .widget<Material>(
            find.byKey(const ValueKey('weekly-topic-card-topic-1-1')),
          )
          .color,
      AppPalette.topicSelectedSurface,
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Start a conversation?'), findsOneWidget);
    expect(find.text('오늘의 취미 이야기'), findsWidgets);
    expect(repository.startCalls, 0);

    await tester.tap(find.text('CANCEL'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(repository.startCalls, 0);
    expect(
      tester
          .widget<Material>(
            find.byKey(const ValueKey('weekly-topic-card-topic-1-1')),
          )
          .color,
      AppPalette.topicSurface,
    );
    expect(
      find.byKey(const ValueKey('suggested-conversation-loading')),
      findsNothing,
    );
  });

  testWidgets('suggested topic rechecks access after selection', (
    WidgetTester tester,
  ) async {
    final repository = _DeferredSuggestedConversationRepository();
    var accessReads = 0;
    await tester.pumpWidget(
      _homeApp(
        weeklyTopics: _publishedTopics,
        conversationRepository: repository,
        accessGetter: () {
          accessReads += 1;
          return const ConversationAccess(
            enabled: true,
            canCreate: false,
            usedSlots: 1,
            slotLimit: 1,
            remainingSlots: 0,
          );
        },
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    expect(accessReads, 1);

    await tester.tap(find.byKey(const ValueKey('weekly-topic-topic-1-1')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(accessReads, 2);
    expect(repository.startCalls, 0);
    expect(find.text('Start a conversation?'), findsNothing);
    expect(
      find.text(
        'All conversation slots are in use. Delete a conversation or add slots. Deleting does not return used conversation credits.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('confirmed topic shows loading until the chat is ready', (
    WidgetTester tester,
  ) async {
    final repository = _DeferredSuggestedConversationRepository();
    String? openedConversation;
    await tester.pumpWidget(
      _homeApp(
        weeklyTopics: _publishedTopics,
        conversationRepository: repository,
        onConversationSelected: (id) => openedConversation = id,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));

    await tester.tap(find.byKey(const ValueKey('weekly-topic-topic-1-1')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('START CONVERSATION'));
    await tester.pump();

    expect(repository.startCalls, 1);
    expect(
      find.byKey(const ValueKey('suggested-conversation-loading')),
      findsOneWidget,
    );
    expect(find.text('Getting your conversation ready...'), findsOneWidget);
    expect(find.byType(WeeklyTopicLoop), findsNothing);

    repository.completeStart();
    await tester.pump();
    expect(openedConversation, 'suggested-conversation');
    expect(
      find.byKey(const ValueKey('suggested-conversation-loading')),
      findsNothing,
    );
  });

  testWidgets('failed topic start restores choices and shows feedback', (
    WidgetTester tester,
  ) async {
    final repository = _DeferredSuggestedConversationRepository();
    await tester.pumpWidget(
      _homeApp(
        weeklyTopics: _publishedTopics,
        conversationRepository: repository,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));

    await tester.tap(find.byKey(const ValueKey('weekly-topic-topic-1-1')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('START CONVERSATION'));
    await tester.pump();
    expect(
      find.byKey(const ValueKey('suggested-conversation-loading')),
      findsOneWidget,
    );

    repository.failStart();
    await tester.pump();
    expect(
      find.byKey(const ValueKey('suggested-conversation-loading')),
      findsNothing,
    );
    expect(find.byType(WeeklyTopicLoop), findsOneWidget);
    expect(
      tester
          .widget<Material>(
            find.byKey(const ValueKey('weekly-topic-card-topic-1-1')),
          )
          .color,
      AppPalette.topicSurface,
    );
    expect(
      find.text('The conversation could not be started. Please try again.'),
      findsOneWidget,
    );
  });

  testWidgets('language snacks stay above recent conversations', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _homeApp(
        conversations: _recentConversations(count: 1),
        languageSnackRepository: _FakeLanguageSnackRepository(
          snacks: <LanguageSnack>[_languageSnack],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('snack-tomato-touch')), findsOneWidget);
    expect(find.text('Conversation 1'), findsOneWidget);
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('snack-tomato-touch'))).dy,
      lessThan(tester.getTopLeft(find.text('Conversation 1')).dy),
    );
  });

  testWidgets('language snacks do not replace the empty start CTA', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _homeApp(
        languageSnackRepository: _FakeLanguageSnackRepository(
          snacks: <LanguageSnack>[_languageSnack],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('snack-tomato-touch')), findsOneWidget);
    expect(
      find.widgetWithText(FilledButton, 'Start a conversation'),
      findsOneWidget,
    );
  });

  testWidgets('home shows five conversations and expands the rest on demand', (
    tester,
  ) async {
    await tester.pumpWidget(
      _homeApp(conversations: _recentConversations(count: 6)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Conversation 1'), findsOneWidget);
    expect(find.text('Conversation 2'), findsOneWidget);
    expect(find.text('freechat'), findsNWidgets(5));
    expect(find.text('Conversation 3'), findsOneWidget);
    expect(find.text('Conversation 6'), findsNothing);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('home-conversations-expand')),
      300,
    );
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(find.text('Show 1 more conversation'), findsOneWidget);
    expect(
      tester.getCenter(find.text('Show 1 more conversation')).dy,
      lessThan(
        tester
            .getTopLeft(
              find.widgetWithText(FilledButton, 'Start a conversation'),
            )
            .dy,
      ),
    );
    await tester.tap(find.text('Show 1 more conversation'));
    await tester.pumpAndSettle();
    expect(find.text('Conversation 6'), findsOneWidget);
    expect(find.text('freechat'), findsNWidgets(6));
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -300));
    await tester.pumpAndSettle();
    await tester.tap(find.text('SHOW LESS'));
    await tester.pumpAndSettle();
    expect(find.text('Conversation 6'), findsNothing);
    expect(find.textContaining('messages'), findsNothing);
    expect(find.text('Continue speaking'), findsNothing);
    expect(find.byIcon(Icons.close_rounded), findsNothing);
    expect(
      find.widgetWithText(FilledButton, 'Start a conversation'),
      findsOneWidget,
    );
  });

  testWidgets('active conversation appears before newer locked conversations', (
    WidgetTester tester,
  ) async {
    String? selectedConversationId;
    await tester.pumpWidget(
      _homeApp(
        conversations: _recentConversations(
          count: 3,
          lockedIds: {'conversation-1', 'conversation-2'},
        ),
        onConversationSelected: (id) => selectedConversationId = id,
      ),
    );
    await tester.pumpAndSettle();

    final active = find.byKey(const ValueKey('conversation-3'));
    final firstLocked = find.byKey(const ValueKey('conversation-1'));
    final secondLocked = find.byKey(const ValueKey('conversation-2'));
    expect(
      tester.getTopLeft(active).dy,
      lessThan(tester.getTopLeft(firstLocked).dy),
    );
    expect(
      tester.getTopLeft(firstLocked).dy,
      lessThan(tester.getTopLeft(secondLocked).dy),
    );
    expect(
      find.descendant(
        of: active,
        matching: find.byKey(const ValueKey('locked-conversation-overlay')),
      ),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('locked-conversation-overlay')),
      findsNWidgets(2),
    );
    await tester.tapAt(tester.getCenter(firstLocked));
    expect(selectedConversationId, isNull);
    await tester.tapAt(tester.getCenter(active));
    expect(selectedConversationId, 'conversation-3');
  });

  testWidgets('new conversation button stays fixed while the list scrolls', (
    tester,
  ) async {
    await tester.pumpWidget(
      _homeApp(conversations: _recentConversations(count: 6)),
    );
    await tester.pumpAndSettle();

    final button = find.widgetWithText(FilledButton, 'Start a conversation');
    expect(button, findsOneWidget);
    final before = tester.getTopLeft(button);
    expect(tester.getSize(button).width, lessThan(270));

    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('home-conversations-expand')),
      300,
    );
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -300));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Show 1 more conversation'));
    await tester.pumpAndSettle();

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -400));
    await tester.pumpAndSettle();

    expect(tester.getTopLeft(button).dy, closeTo(before.dy, 1));
    expect(tester.getTopLeft(button).dx, closeTo(before.dx, 1));

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -2000));
    await tester.pumpAndSettle();
    expect(
      tester.getBottomLeft(find.byKey(const ValueKey('conversation-6'))).dy,
      lessThan(tester.getTopLeft(button).dy),
    );
  });

  testWidgets('home reconciles access before initial and refreshed lists', (
    WidgetTester tester,
  ) async {
    final events = <String>[];
    final homeRepository = _TrackedHomeRepository(events);
    homeRepository.lockedIds = {'conversation-2'};
    await tester.pumpWidget(
      _homeApp(
        homeRepository: homeRepository,
        accessGetter: () {
          events.add('access');
          homeRepository.lockedIds.clear();
          return const ConversationAccess.disabled();
        },
      ),
    );
    await tester.pumpAndSettle();
    expect(events, ['access', 'list']);
    expect(
      find.byKey(const ValueKey('locked-conversation-overlay')),
      findsNothing,
    );

    homeRepository.lockedIds = {'conversation-2'};
    events.clear();
    await tester.drag(find.byType(CustomScrollView), const Offset(0, 350));
    await tester.pumpAndSettle();

    expect(events, ['access', 'list']);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('conversation-1')),
        matching: find.byKey(const ValueKey('locked-conversation-overlay')),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('conversation-2')),
        matching: find.byKey(const ValueKey('locked-conversation-overlay')),
      ),
      findsNothing,
    );
    expect(find.text('Read-only'), findsNothing);
  });

  testWidgets('home still lists conversations when access lookup fails', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _homeApp(
        conversations: _recentConversations(count: 1),
        accessGetter: () => throw StateError('Access unavailable'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Conversation 1'), findsOneWidget);
  });

  testWidgets('checks access before requesting the conversation list', (
    WidgetTester tester,
  ) async {
    final homeRepository = _DelayedHomeRepository();
    var accessReads = 0;
    await tester.pumpWidget(
      _homeApp(
        homeRepository: homeRepository,
        accessGetter: () {
          accessReads += 1;
          return const ConversationAccess.disabled();
        },
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(homeRepository.reads, 1);
    expect(accessReads, 1);
    homeRepository.complete(_recentConversations(count: 2));
    await tester.pumpAndSettle();
    expect(accessReads, 1);
    expect(find.byKey(const ValueKey('conversation-1')), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Start a conversation'),
          )
          .onPressed,
      isNotNull,
    );
  });

  testWidgets('shows access error on button tap and allows retry', (
    WidgetTester tester,
  ) async {
    var accessReads = 0;
    await tester.pumpWidget(
      _homeApp(
        conversations: _recentConversations(count: 1),
        accessGetter: () {
          accessReads += 1;
          if (accessReads <= 2) throw StateError('Access unavailable');
          return const ConversationAccess.disabled();
        },
      ),
    );
    await tester.pumpAndSettle();

    expect(accessReads, 1);
    expect(find.byKey(const ValueKey('conversation-1')), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Start a conversation'));
    await tester.pumpAndSettle();
    expect(accessReads, 2);
    expect(
      find.text('Could not check your conversation access.'),
      findsOneWidget,
    );
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Start a conversation'),
          )
          .onPressed,
      isNotNull,
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Start a conversation'));
    await tester.pumpAndSettle();
    expect(accessReads, 3);
    expect(find.byKey(const ValueKey('conversation-1')), findsOneWidget);
    expect(find.text('FreeChat'), findsOneWidget);
  });

  testWidgets('keeps cards visible while button checks access', (
    WidgetTester tester,
  ) async {
    final accessResponse = Completer<ConversationAccess>();
    var accessReads = 0;
    await tester.pumpWidget(
      _homeApp(
        conversations: _recentConversations(count: 2),
        accessGetter: () {
          accessReads += 1;
          return accessReads == 1
              ? const ConversationAccess.disabled()
              : accessResponse.future;
        },
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('conversation-2')), findsOneWidget);
    expect(accessReads, 1);

    await tester.tap(find.widgetWithText(FilledButton, 'Start a conversation'));
    await tester.pump();
    expect(accessReads, 2);
    expect(find.byKey(const ValueKey('conversation-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('conversation-2')), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Start a conversation'),
          )
          .onPressed,
      isNull,
    );

    accessResponse.complete(const ConversationAccess.disabled());
    await tester.pumpAndSettle();
    expect(find.text('FreeChat'), findsOneWidget);
  });

  testWidgets('pull refresh applies newly granted snack replay permission', (
    WidgetTester tester,
  ) async {
    final resets = MemoryBasketResetRepository();
    final storage = MemorySnackStorage();
    final now = DateTime(2026, 9, 19);
    storage.values['curitalk.snack_basket.v1.user-id.en'] = jsonEncode(
      DailySnackBasket(
        day: DailySnackBasket.dayOf(now),
        snacks: List.generate(12, testSnack),
        consumed: 12,
      ).toJson(),
    );
    await tester.pumpWidget(
      _homeApp(
        snackStorage: storage,
        languageSnackRepository: _FakeLanguageSnackRepository(
          snacks: List.generate(12, testSnack),
        ),
        basketResetRepository: resets,
        snackClock: () => now,
      ),
    );
    await tester.pumpAndSettle();
    final basketContainer = ProviderScope.containerOf(
      tester.element(find.byKey(const ValueKey('snack-tomato-touch'))),
    );
    expect(basketContainer.read(dailySnackBasketProvider).value!.consumed, 12);
    expect(find.text('12 / 12'), findsNothing);

    final initialReads = resets.calls;
    resets.value = const SnackBasketReset(
      language: 'en',
      unlimitedReplayEnabled: true,
    );
    await tester.drag(find.byType(CustomScrollView), const Offset(0, 350));
    await tester.pumpAndSettle();

    expect(resets.calls, greaterThan(initialReads));
    expect(basketContainer.read(dailySnackBasketProvider).value!.consumed, 0);
    expect(find.text('0 / 12'), findsNothing);
  });

  testWidgets('Recent conversations hide stale cards while refreshing', (
    WidgetTester tester,
  ) async {
    final _RefreshableHomeRepository homeRepository =
        _RefreshableHomeRepository();

    await tester.pumpWidget(_homeApp(homeRepository: homeRepository));
    await tester.pumpAndSettle();

    expect(find.text('Conversation 1'), findsOneWidget);

    final ProviderContainer container = ProviderScope.containerOf(
      tester.element(find.byType(HomeScreen)),
      listen: false,
    );
    container
        .read(recentConversationsRefreshingProvider.notifier)
        .setRefreshing(true);
    container.invalidate(recentConversationsControllerProvider);
    await tester.pump();
    await tester.pump();

    expect(find.text('Conversation 1'), findsNothing);
    expect(find.text('Loading recent conversations...'), findsOneWidget);

    homeRepository.completeRefresh();
    await tester.pumpAndSettle();

    expect(find.text('Updated conversation'), findsOneWidget);
  });

  testWidgets(
    'shows loading immediately after confirming conversation deletion',
    (WidgetTester tester) async {
      final _DeferredDeletionConversationRepository conversationRepository =
          _DeferredDeletionConversationRepository();
      await tester.pumpWidget(
        _homeApp(
          homeRepository: _DeletionHomeRepository(),
          conversationRepository: conversationRepository,
        ),
      );
      await tester.pumpAndSettle();

      await tester.drag(find.text('Conversation 1'), const Offset(-120, 0));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Delete'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pump();

      expect(conversationRepository.deleteStarted, isTrue);
      expect(find.text('Loading recent conversations...'), findsOneWidget);
      expect(find.text('Conversation 1'), findsNothing);

      conversationRepository.completeDeletion();
      await tester.pumpAndSettle();

      expect(find.text('Start a conversation'), findsOneWidget);
    },
  );

  testWidgets('profile logout clears session', (WidgetTester tester) async {
    final _MemoryTokenStorage tokenStorage = _MemoryTokenStorage(
      tokens: _tokens,
      deviceId: _deviceId,
    );
    final _FakeAuthRepository authRepository = _FakeAuthRepository();
    final _FakeGoogleIdentityService googleIdentityService =
        _FakeGoogleIdentityService();
    final _FakeSupabaseAuthService supabaseAuth = _FakeSupabaseAuthService(
      hasSession: true,
    );

    await tester.pumpWidget(
      _homeApp(
        profile: true,
        tokenStorage: tokenStorage,
        authRepository: authRepository,
        googleIdentityService: googleIdentityService,
        supabaseAuth: supabaseAuth,
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Log out'));
    await tester.tap(find.text('Log out'));
    await tester.pumpAndSettle();

    expect(supabaseAuth.hasSession, isFalse);
    expect(googleIdentityService.signOutCount, 1);
  });

  testWidgets('Google sign out failure does not block app logout', (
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
      _homeApp(
        profile: true,
        tokenStorage: tokenStorage,
        supabaseAuth: supabaseAuth,
        googleIdentityService: _FakeGoogleIdentityService(throwOnSignOut: true),
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Log out'));
    await tester.tap(find.text('Log out'));
    await tester.pumpAndSettle();

    expect(supabaseAuth.hasSession, isFalse);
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
  isActive: true,
  oauthProvider: 'google',
  createdAt: DateTime.utc(2026, 6, 24),
  updatedAt: DateTime.utc(2026, 6, 24),
);
const WeeklyTopics _publishedTopics = WeeklyTopics(
  weekStart: '2026-09-28',
  topics: [WeeklyTopic(id: 'topic-1', text: '오늘의 취미 이야기')],
);
Widget _homeApp({
  bool profile = false,
  GoRouter? profileRouter,
  IOSBadgeBridge? badgeBridge,
  Locale locale = const Locale('en'),
  TargetPlatform? platform,
  String? billingPlan,
  FutureOr<BillingEntitlement> Function()? billingGetter,
  _MemoryTokenStorage? tokenStorage,
  _FakeAuthRepository? authRepository,
  _FakeLanguagePreferencesRepository? languagePreferencesRepository,
  _FakeGoogleIdentityService? googleIdentityService,
  _FakeSupabaseAuthService? supabaseAuth,
  ValueChanged<ConversationStartType>? onStartTypeSelected,
  ValueChanged<String>? onConversationSelected,
  List<ConversationSummary> conversations = const <ConversationSummary>[],
  HomeRepository? homeRepository,
  LanguageSnackRepository? languageSnackRepository,
  LanguageSnackCache? languageSnackCache,
  MemorySnackStorage? snackStorage,
  MemoryBasketResetRepository? basketResetRepository,
  DateTime Function()? snackClock,
  ConversationRepository? conversationRepository,
  ConversationAccess access = const ConversationAccess.disabled(),
  FutureOr<ConversationAccess> Function()? accessGetter,
  WeeklyTopics weeklyTopics = const WeeklyTopics(weekStart: null, topics: []),
}) {
  final _MemoryTokenStorage effectiveTokenStorage =
      tokenStorage ?? _MemoryTokenStorage(tokens: _tokens, deviceId: _deviceId);
  return ProviderScope(
    overrides: [
      snackWidgetBridgeProvider.overrideWithValue(NoSnackWidgetBridge()),
      if (badgeBridge != null)
        iosBadgeBridgeProvider.overrideWithValue(badgeBridge),
      if (snackClock != null) snackClockProvider.overrideWithValue(snackClock),
      snackBasketResetRepositoryProvider.overrideWithValue(
        basketResetRepository ?? MemoryBasketResetRepository(),
      ),
      secureStorageBackendProvider.overrideWithValue(
        snackStorage ?? MemorySnackStorage(),
      ),
      tokenStorageProvider.overrideWithValue(effectiveTokenStorage),
      installationIdServiceProvider.overrideWithValue(
        InstallationIdService(
          effectiveTokenStorage,
          generateId: () => _deviceId,
        ),
      ),
      authRepositoryProvider.overrideWithValue(
        authRepository ?? _FakeAuthRepository(),
      ),
      onboardingStorageProvider.overrideWithValue(_FakeOnboardingStorage()),
      languagePreferencesRepositoryProvider.overrideWithValue(
        languagePreferencesRepository ?? _FakeLanguagePreferencesRepository(),
      ),
      googleIdentityServiceProvider.overrideWithValue(
        googleIdentityService ?? _FakeGoogleIdentityService(),
      ),
      supabaseAuthServiceProvider.overrideWithValue(
        supabaseAuth ?? _FakeSupabaseAuthService(hasSession: true),
      ),
      homeRepositoryProvider.overrideWithValue(
        homeRepository ?? _FakeHomeRepository(conversations: conversations),
      ),
      languageSnackRepositoryProvider.overrideWithValue(
        languageSnackRepository ?? _FakeLanguageSnackRepository(),
      ),
      languageSnackCacheProvider.overrideWithValue(
        languageSnackCache ?? _FakeLanguageSnackCache(),
      ),
      if (conversationRepository != null)
        conversationRepositoryProvider.overrideWithValue(
          conversationRepository,
        ),
      conversationAccessRepositoryProvider.overrideWithValue(
        _FakeConversationAccessRepository(access),
      ),
      conversationAccessProvider.overrideWith(
        (ref) async => await (accessGetter?.call() ?? access),
      ),
      if (billingPlan != null || billingGetter != null)
        billingEntitlementProvider.overrideWith(
          (ref) async =>
              billingGetter?.call() ??
              BillingEntitlement(
                plan: 'member',
                status: 'active',
                remainingTurns: 10,
                slotLimit: 1,
              ),
        ),
      weeklyTopicsControllerProvider.overrideWith(
        () => _FixedWeeklyTopicsController(weeklyTopics),
      ),
    ],
    child: MaterialApp(
      theme: AppTheme.light.copyWith(platform: platform),
      locale: locale,
      supportedLocales: const <Locale>[Locale('ko'), Locale('en')],
      localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ],
      home: profileRouter != null
          ? Router.withConfig(config: profileRouter)
          : profile
          ? const ProfileScreen()
          : HomeScreen(
              onConversationSelected: onConversationSelected,
              onStartTypeSelected: onStartTypeSelected,
            ),
    ),
  );
}

class _FixedWeeklyTopicsController extends WeeklyTopicsController {
  _FixedWeeklyTopicsController(this.topics);

  final WeeklyTopics topics;

  @override
  Future<WeeklyTopics> build() async => topics;

  @override
  void refresh() {}
}

class _FakeConversationAccessRepository
    implements ConversationAccessRepository {
  const _FakeConversationAccessRepository(this.access);

  final ConversationAccess access;

  @override
  Future<ConversationAccess> getAccess() async => access;

  @override
  Future<ConversationTurnAccess> getTurnAccess(String conversationId) async =>
      const ConversationTurnAccess.disabled();
}

class _FakeGoogleIdentityService implements GoogleIdentityService {
  _FakeGoogleIdentityService({this.throwOnSignOut = false});

  final bool throwOnSignOut;
  int signOutCount = 0;

  @override
  Future<GoogleIdentityTokens?> signIn() async {
    return const GoogleIdentityTokens(
      idToken: 'google-id-token',
      accessToken: 'google-access-token',
    );
  }

  @override
  Future<void> signOut() async {
    signOutCount += 1;
    if (throwOnSignOut) {
      throw StateError('google unavailable');
    }
  }
}

class _FakeAuthRepository implements AuthRepository {
  _FakeAuthRepository({this.languageProvider});

  final LearningLanguageContext Function()? languageProvider;
  String? nickname;
  int bootstrapReads = 0;
  int currentUserReads = 0;

  @override
  Future<UserProfile> bootstrap(
    LearningLanguageContext? pendingLanguage,
    String? pendingAppLocale,
  ) async {
    bootstrapReads += 1;
    return _profile();
  }

  @override
  Future<UserProfile> getCurrentUser() async {
    currentUserReads += 1;
    return _profile();
  }

  UserProfile _profile() {
    return _userWithLanguage(
      languageProvider?.call() ?? LearningLanguageContext.defaultContext,
    ).copyWith(nickname: nickname);
  }
}

class _FakeOnboardingStorage implements OnboardingStorage {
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
  Future<bool> isCompleted() async => true;

  @override
  Future<void> markCompleted() async {}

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
  _FakeLanguagePreferencesRepository({this.throwOnUpdate = false});

  final bool throwOnUpdate;
  LearningLanguageContext currentLanguage =
      LearningLanguageContext.defaultContext;

  @override
  Future<LearningLanguageContext> getLanguagePreferences() async {
    return currentLanguage;
  }

  @override
  Future<LearningLanguageContext> updateLanguagePreferences(
    LearningLanguageContext context,
  ) async {
    if (throwOnUpdate) {
      throw StateError('language unavailable');
    }
    currentLanguage = context;
    return context;
  }
}

UserProfile _userWithLanguage(LearningLanguageContext language) {
  return UserProfile(
    id: _user.id,
    email: _user.email,
    name: _user.name,
    isActive: _user.isActive,
    oauthProvider: _user.oauthProvider,
    language: language,
    createdAt: _user.createdAt,
    updatedAt: _user.updatedAt,
  );
}

class _FakeSupabaseAuthService implements SupabaseAuthService {
  _FakeSupabaseAuthService({this.hasSession = false});

  bool hasSession;

  @override
  Stream<SupabaseSessionChange> get authStateChanges =>
      const Stream<SupabaseSessionChange>.empty();

  @override
  Future<void> expireSession() => signOut();

  @override
  Future<bool> hasCurrentSession() async => hasSession;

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
    hasSession = true;
  }

  @override
  Future<void> signInWithAppleToken({
    required String idToken,
    required String rawNonce,
  }) async {
    hasSession = true;
  }

  @override
  Future<void> signOut() async {
    hasSession = false;
  }
}

class _FakeHomeRepository implements HomeRepository {
  const _FakeHomeRepository({
    this.conversations = const <ConversationSummary>[],
  });

  final List<ConversationSummary> conversations;

  @override
  Future<List<ConversationSummary>> listRecentConversations({
    int limit = 5,
  }) async {
    return conversations;
  }
}

class _TrackedHomeRepository implements HomeRepository {
  _TrackedHomeRepository(this.events);

  final List<String> events;
  Set<String> lockedIds = {};

  @override
  Future<List<ConversationSummary>> listRecentConversations({
    int limit = 5,
  }) async {
    events.add('list');
    return _recentConversations(count: 2, lockedIds: lockedIds);
  }
}

class _DelayedHomeRepository implements HomeRepository {
  final _response = Completer<List<ConversationSummary>>();
  int reads = 0;

  @override
  Future<List<ConversationSummary>> listRecentConversations({int limit = 5}) {
    reads += 1;
    return _response.future;
  }

  void complete(List<ConversationSummary> conversations) {
    _response.complete(conversations);
  }
}

class _FakeLanguageSnackRepository implements LanguageSnackRepository {
  const _FakeLanguageSnackRepository({this.snacks = const <LanguageSnack>[]});

  final List<LanguageSnack> snacks;

  @override
  Future<List<LanguageSnack>> listPublished() async => snacks;
}

class _FakeLanguageSnackCache implements LanguageSnackCache {
  const _FakeLanguageSnackCache();

  @override
  Future<List<LanguageSnack>?> read() async => null;

  @override
  Future<void> write(List<LanguageSnack> snacks) async {}
}

class _RefreshableHomeRepository implements HomeRepository {
  Completer<List<ConversationSummary>>? _refreshCompleter;
  int _callCount = 0;

  @override
  Future<List<ConversationSummary>> listRecentConversations({int limit = 5}) {
    _callCount += 1;
    if (_callCount == 1) {
      return Future<List<ConversationSummary>>.value(
        _recentConversations(count: 1),
      );
    }

    _refreshCompleter ??= Completer<List<ConversationSummary>>();
    return _refreshCompleter!.future;
  }

  void completeRefresh() {
    _refreshCompleter?.complete(<ConversationSummary>[
      ConversationSummary(
        id: 'updated-conversation',
        title: 'Updated conversation',
        kind: ConversationKind.roleplay,
        messageCount: 1,
        isActive: true,
        updatedAt: DateTime.utc(2026, 8, 14),
      ),
    ]);
  }
}

class _DeletionHomeRepository implements HomeRepository {
  int _callCount = 0;

  @override
  Future<List<ConversationSummary>> listRecentConversations({
    int limit = 5,
  }) async {
    _callCount += 1;
    return _callCount == 1
        ? _recentConversations(count: 1)
        : const <ConversationSummary>[];
  }
}

class _DeferredDeletionConversationRepository
    implements ConversationRepository, ConversationDeletionRepository {
  final Completer<void> _deleteCompleter = Completer<void>();
  bool deleteStarted = false;

  @override
  Future<void> deleteConversation(String conversationId) {
    deleteStarted = true;
    return _deleteCompleter.future;
  }

  void completeDeletion() {
    _deleteCompleter.complete();
  }

  @override
  Future<PaginatedMessages> listMessages(
    String conversationId, {
    int limit = 50,
    int offset = 0,
  }) => throw UnimplementedError();

  @override
  Future<MessageResponse> sendMessage({
    required String conversationId,
    required String message,
  }) => throw UnimplementedError();

  @override
  Future<MultimodalMessageResponse> sendAudioTurn({
    required String conversationId,
    required ConversationAudioFile audioFile,
    bool includeAudioResponse = true,
  }) => throw UnimplementedError();

  @override
  Future<MultimodalMessageResponse> sendTextTurn({
    required String conversationId,
    required String text,
    bool includeAudioResponse = true,
  }) => throw UnimplementedError();

  @override
  Future<MultimodalConversationResponse> startFreeChat({
    String ttsAccent = 'us',
    required String firstMessage,
    String? searchContext,
    String? topic,
    String? conversationDirection,
    String? selectedQuestion,
    bool includeAudioResponse = true,
  }) => throw UnimplementedError();

  @override
  Future<MultimodalConversationResponse> startFreeChatWithAudio({
    String ttsAccent = 'us',
    required ConversationAudioFile audioFile,
    String? searchContext,
    String? topic,
    String? conversationDirection,
    String? selectedQuestion,
    bool includeAudioResponse = true,
  }) => throw UnimplementedError();

  @override
  Future<MultimodalConversationResponse> startRoleplay({
    String ttsAccent = 'us',
    required String roleCharacter,
    String? searchContext,
    bool includeAudioResponse = true,
  }) => throw UnimplementedError();
}

class _DeferredSuggestedConversationRepository
    extends _DeferredDeletionConversationRepository
    implements SuggestedConversationRepository {
  final Completer<SuggestedConversationResponse> _startCompleter =
      Completer<SuggestedConversationResponse>();
  int startCalls = 0;

  @override
  Future<SuggestedConversationResponse> startSuggestedFreeChat({
    String ttsAccent = 'us',
    required String topicId,
    required String startRequestId,
    bool includeAudioResponse = true,
  }) {
    startCalls += 1;
    return _startCompleter.future;
  }

  void completeStart() {
    _startCompleter.complete(
      const SuggestedConversationResponse(
        conversationId: 'suggested-conversation',
        assistantMessageId: 'assistant-message',
        response: 'What do you enjoy?',
      ),
    );
  }

  void failStart() {
    _startCompleter.completeError(StateError('start failed'));
  }
}

List<ConversationSummary> _recentConversations({
  required int count,
  Set<String> lockedIds = const {},
}) {
  return List<ConversationSummary>.generate(count, (int index) {
    final int number = index + 1;
    return ConversationSummary(
      id: 'conversation-$number',
      title: 'Conversation $number',
      kind: ConversationKind.freeChat,
      messageCount: number,
      isActive: true,
      locked: lockedIds.contains('conversation-$number'),
      updatedAt: DateTime.utc(2026, 8, number),
    );
  });
}

final LanguageSnack _languageSnack = LanguageSnack.fromJson(<String, dynamic>{
  'id': '550e8400-e29b-41d4-a716-446655440000',
  'content_type': 'regional_variant',
  'schema_version': 1,
  'content_language': 'en',
  'explanation_language': 'ko',
  'payload': {
    'meaning': '둘 다 감자칩을 뜻해요.',
    'items': [
      {'label': 'British English', 'expression': 'crisps'},
      {'label': 'American English', 'expression': 'chips'},
    ],
  },
  'published_at': '2026-09-06T12:00:00Z',
  'created_at': '2026-09-06T12:00:00Z',
  'updated_at': '2026-09-06T12:00:00Z',
});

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

class _AllowedBadgeBridge extends IOSBadgeBridge {
  @override
  Future<BadgePermission> permission({bool request = false}) async =>
      BadgePermission.allowed;
  @override
  Future<void> setCount(int count) async {}
}
