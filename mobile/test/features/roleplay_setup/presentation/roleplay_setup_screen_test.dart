import 'dart:async';

import 'package:curitalk/app/theme/app_theme.dart';
import 'package:curitalk/app/theme/tokens/tokens.dart';
import 'package:curitalk/core/network/network.dart';
import 'package:curitalk/features/auth/auth.dart';
import 'package:curitalk/features/language/language.dart';
import 'package:curitalk/features/onboarding/data/onboarding_storage.dart';
import 'package:curitalk/features/roleplay_setup/roleplay_setup.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('shows preset scenarios and starts disabled', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(_app());

    expect(find.text('United States'), findsOneWidget);
    expect(find.text('United Kingdom'), findsOneWidget);
    expect(find.text('Choose a situation'), findsOneWidget);
    final accentHeading = tester.widget<Text>(find.text('Choose an accent'));
    final situationHeading = tester.widget<Text>(
      find.text('Choose a situation'),
    );
    expect(accentHeading.style, situationHeading.style);
    expect(accentHeading.textAlign, TextAlign.center);
    expect(
      find.text('Choose a situation to practice, or create your own.'),
      findsNothing,
    );
    expect(
      tester.widget<Text>(find.text('Choose a situation')).textAlign,
      TextAlign.center,
    );
    expect(find.text('Cafe order'), findsOneWidget);
    expect(find.text('Write your own'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Write your own')).dy,
      lessThan(tester.getTopLeft(find.text('Cafe order')).dy),
    );
    expect(_startButton(tester).enabled, isFalse);
    await tester.scrollUntilVisible(
      find.text('Hotel check-in'),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Hotel check-in'), findsOneWidget);
  });

  testWidgets('centers Korean heading without extra instruction', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(_app(locale: const Locale('ko')));

    expect(find.text('Role Playing'), findsOneWidget);
    expect(
      tester.widget<Text>(find.text('상황을 골라 보세요')).textAlign,
      TextAlign.center,
    );
    expect(find.text('연습하려는 상황을 선택하거나 직접 만들어요'), findsNothing);
    expect(find.text('직접 입력하기'), findsOneWidget);
  });

  testWidgets('shows Korean scenario descriptions to English learners', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _authApp(
        language: const LearningLanguageContext(
          nativeLanguage: LearningLanguageCode.ko,
          targetLanguage: LearningLanguageCode.en,
          feedbackLanguage: LearningLanguageCode.ko,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('음료를 주문하고, 메뉴를 물어보고, 자연스럽게 결제해요.'), findsOneWidget);
    expect(
      find.text('Order drinks, ask for options, and pay naturally.'),
      findsNothing,
    );
  });

  testWidgets('shows Korean-practice scenarios for Korean target', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(_app(targetLanguage: LearningLanguageCode.ko));

    expect(find.text('United States'), findsNothing);
    expect(find.text('United Kingdom'), findsNothing);
    expect(find.text('Polite cafe order'), findsOneWidget);
    expect(find.text('Front desk help'), findsOneWidget);
    expect(
      find.text('Order, ask for options, and close politely in Korean.'),
      findsOneWidget,
    );
  });

  testWidgets('uses authenticated target language for scenarios', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _authApp(
        language: const LearningLanguageContext(
          nativeLanguage: LearningLanguageCode.en,
          targetLanguage: LearningLanguageCode.ko,
          feedbackLanguage: LearningLanguageCode.en,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Polite cafe order'), findsOneWidget);
    expect(find.text('Cafe order'), findsNothing);
    expect(
      find.text('Order, ask for options, and close politely in Korean.'),
      findsOneWidget,
    );
  });

  testWidgets('selecting a preset enables start', (WidgetTester tester) async {
    await tester.pumpWidget(_app());

    final double titleX = tester.getTopLeft(find.text('Cafe order')).dx;
    final double descriptionX = tester
        .getTopLeft(find.text('음료를 주문하고, 메뉴를 물어보고, 자연스럽게 결제해요.'))
        .dx;
    await tester.tap(find.text('Cafe order'));
    await tester.pumpAndSettle();

    expect(_startButton(tester).enabled, isTrue);
    expect(tester.getTopLeft(find.text('Cafe order')).dx, titleX);
    expect(
      tester.getTopLeft(find.text('음료를 주문하고, 메뉴를 물어보고, 자연스럽게 결제해요.')).dx,
      descriptionX,
    );
    expect(find.byIcon(Icons.check_circle_rounded), findsNothing);
    final Finder card = find.byType(RoleplayScenarioCard).first;
    final Material material = tester.widget<Material>(
      find.descendant(of: card, matching: find.byType(Material)).first,
    );
    expect(material.color, AppPalette.blockCream);
    expect(
      (material.shape! as RoundedRectangleBorder).side.width,
      AppBorderWidth.hairline,
    );
    expect(
      find.bySemanticsLabel('Roleplay scenario: Cafe order'),
      findsOneWidget,
    );
    expect(
      tester
          .widgetList<Semantics>(
            find.descendant(of: card, matching: find.byType(Semantics)),
          )
          .any((widget) => widget.properties.selected == true),
      isTrue,
    );
  });

  testWidgets('does not show a manual difficulty selector', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(_app());

    expect(find.text('CHOOSE DIFFICULTY'), findsNothing);
    expect(find.text('EASY'), findsNothing);
    expect(find.text('NORMAL'), findsNothing);
    expect(find.text('CHALLENGE'), findsNothing);
  });

  testWidgets('custom input validates minimum length and enables start', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(_app());

    await tester.scrollUntilVisible(
      find.widgetWithText(OutlinedButton, 'Write your own'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    final Finder customButton = find.widgetWithText(
      OutlinedButton,
      'Write your own',
    );
    await Scrollable.ensureVisible(
      tester.element(customButton),
      alignment: 0.2,
    );
    await tester.pumpAndSettle();
    await tester.tap(customButton);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.bySemanticsLabel('Custom roleplay situation or your role'),
      'A',
    );
    await tester.pumpAndSettle();

    expect(find.text('Enter at least 2 characters.'), findsOneWidget);
    expect(_startButton(tester).enabled, isFalse);

    await tester.enterText(
      find.bySemanticsLabel('Custom roleplay situation or your role'),
      'I am checking in at a hotel front desk.',
    );
    await tester.pumpAndSettle();

    expect(find.text('Enter at least 2 characters.'), findsNothing);
    expect(_startButton(tester).enabled, isTrue);
  });
}

FilledButton _startButton(WidgetTester tester) {
  return tester.widget<FilledButton>(find.byType(FilledButton));
}

Widget _app({
  LearningLanguageCode targetLanguage = LearningLanguageCode.en,
  Locale? locale,
}) {
  return ProviderScope(
    overrides: [
      roleplayTargetLanguageProvider.overrideWithValue(targetLanguage),
      roleplayNativeLanguageProvider.overrideWithValue(
        targetLanguage == LearningLanguageCode.ko
            ? LearningLanguageCode.en
            : LearningLanguageCode.ko,
      ),
    ],
    child: MaterialApp(
      theme: AppTheme.light,
      locale: locale,
      supportedLocales: const <Locale>[Locale('en'), Locale('ko')],
      localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ],
      home: const RoleplaySetupScreen(),
    ),
  );
}

Widget _authApp({required LearningLanguageContext language}) {
  return ProviderScope(
    overrides: [
      authSessionCoordinatorProvider.overrideWithValue(
        AuthSessionCoordinator(),
      ),
      authRepositoryProvider.overrideWithValue(_FakeAuthRepository(language)),
      onboardingStorageProvider.overrideWithValue(_FakeOnboardingStorage()),
      languagePreferencesRepositoryProvider.overrideWithValue(
        _FakeLanguagePreferencesRepository(),
      ),
      supabaseAuthServiceProvider.overrideWithValue(
        _FakeSupabaseAuthService(hasSession: true),
      ),
      googleIdentityServiceProvider.overrideWithValue(
        _FakeGoogleIdentityService(),
      ),
    ],
    child: MaterialApp(
      theme: AppTheme.light,
      home: const RoleplaySetupScreen(),
    ),
  );
}

class _FakeAuthRepository implements AuthRepository {
  _FakeAuthRepository(this.language);

  final LearningLanguageContext language;

  @override
  Future<UserProfile> bootstrap(
    LearningLanguageContext? pendingLanguage,
    String? pendingAppLocale,
  ) => getCurrentUser();

  @override
  Future<UserProfile> getCurrentUser() async {
    return UserProfile(
      id: 'user-id',
      email: 'learner@example.com',
      name: 'Learner',
      isActive: true,
      oauthProvider: 'google',
      language: language,
      createdAt: DateTime.utc(2026, 7, 21),
      updatedAt: DateTime.utc(2026, 7, 21),
    );
  }
}

class _FakeOnboardingStorage implements OnboardingStorage {
  @override
  Future<void> clearPendingAppLocale() async {}

  @override
  Future<void> clearPendingLanguageContext() async {}

  @override
  Future<bool> isCompleted() async => true;

  @override
  Future<void> markCompleted() async {}

  @override
  Future<LearningLanguageContext?> readPendingLanguageContext() async => null;

  @override
  Future<String?> readPendingAppLocale() async => null;

  @override
  Future<void> writePendingAppLocale(String appLocale) async {}

  @override
  Future<void> writePendingLanguageContext(
    LearningLanguageContext context,
  ) async {}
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

class _FakeSupabaseAuthService implements SupabaseAuthService {
  _FakeSupabaseAuthService({required this.hasSession});

  final bool hasSession;
  final StreamController<SupabaseSessionChange> _controller =
      StreamController<SupabaseSessionChange>.broadcast();

  @override
  Stream<SupabaseSessionChange> get authStateChanges => _controller.stream;

  @override
  Future<void> expireSession() async {}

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
  }) async {}

  @override
  Future<void> signInWithAppleToken({
    required String idToken,
    required String rawNonce,
  }) async {}

  @override
  Future<void> signOut() async {}
}

class _FakeGoogleIdentityService implements GoogleIdentityService {
  @override
  Future<GoogleIdentityTokens?> signIn() async {
    return const GoogleIdentityTokens(
      idToken: 'google-id-token',
      accessToken: 'google-access-token',
    );
  }

  @override
  Future<void> signOut() async {}
}
