import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:curitalk/features/home/presentation/widgets/language_snack_content.dart';
import 'package:curitalk/features/home/domain/language_snack.dart';
import 'package:text_ko/text_ko.dart';
import '../../snack_test_fixtures.dart';

void main() {
  testWidgets('regional explanation and labels use the requested sizes', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LanguageSnackContent(
            snack: testSnack(0, type: 'regional_variant'),
          ),
        ),
      ),
    );

    expect(
      tester.widget<Text>(find.text('같은 뜻을 가진 표현이에요.')).style?.fontSize,
      14,
    );
    expect(tester.widget<Text>(find.text('UK')).style?.fontSize, 15);
    expect(tester.widget<Text>(find.text('US')).style?.fontSize, 15);
  });

  testWidgets('card explanation wraps at Korean word boundaries', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: SizedBox(
              width: 190,
              child: LanguageSnackContent(
                snack: testSnack(0, type: 'usage_contrast', long: true),
              ),
            ),
          ),
        ),
      ),
    );

    final explanation = find.byType(TextKo).first;
    expect(
      tester.widget<TextKo>(explanation).wordBreak,
      TextKoWordBreak.keepAll,
    );
    expect(tester.getSize(explanation).height, greaterThan(40));
    expect(tester.takeException(), isNull);
  });

  for (final type in ['register_contrast', 'collocation']) {
    testWidgets('$type starts with expression cards', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: LanguageSnackContent(snack: testSnack(0, type: type)),
          ),
        ),
      );

      expect(find.text('도움을 요청할 때'), findsNothing);
      expect(find.textContaining('중심 단어'), findsNothing);
      expect(find.textContaining('Headword'), findsNothing);
      expect(find.text('word-0-0'), findsOneWidget);
      expect(find.text('word-0-1'), findsOneWidget);
      if (type == 'register_contrast') {
        expect(find.text('UK'), findsOneWidget);
        expect(find.text('US'), findsOneWidget);
        expect(tester.widget<Text>(find.text('UK')).style?.fontSize, 15);
        expect(tester.widget<Text>(find.text('US')).style?.fontSize, 15);
      }
      expect(
        tester
            .widget<Text>(
              find
                  .textContaining(
                    type == 'register_contrast'
                        ? '편하게 대화할 때'
                        : '다른 뜻을 가진 표현이에요.',
                  )
                  .first,
            )
            .style
            ?.fontSize,
        14,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'example bolds each expression occurrence without repeating its label',
    (tester) async {
      final data = testSnack(0, type: 'usage_contrast').toJson();
      final payload = Map<String, dynamic>.from(data['payload'] as Map);
      final items = (payload['items'] as List)
          .map((item) => Map<String, dynamic>.from(item as Map))
          .toList();
      items[0]['expression'] = 'break the ice';
      items[0]['example'] = 'We break the ice, then BREAK THE ICE again.';
      payload['items'] = items;
      data['payload'] = payload;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: LanguageSnackContent(snack: LanguageSnack.fromJson(data)),
            ),
          ),
        ),
      );

      expect(find.text('break the ice'), findsOneWidget);
      final example = tester.widget<Text>(
        find.text('We break the ice, then BREAK THE ICE again.'),
      );
      expect(example.style?.fontSize, 14);
      final bold = (example.textSpan! as TextSpan).children!
          .whereType<TextSpan>()
          .where((span) => span.style?.fontWeight == FontWeight.w700)
          .map((span) => span.text)
          .toList();
      expect(bold, ['break the ice', 'BREAK THE ICE']);

      items[0]['expression'] = 'ice';
      items[0]['example'] = 'A nice ice.';
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: LanguageSnackContent(
                snack: LanguageSnack.fromJson({...data, 'payload': payload}),
              ),
            ),
          ),
        ),
      );
      final boundaryExample = tester.widget<Text>(find.text('A nice ice.'));
      final boundaryBold = (boundaryExample.textSpan! as TextSpan).children!
          .whereType<TextSpan>()
          .where((span) => span.style?.fontWeight == FontWeight.w700)
          .map((span) => span.text)
          .toList();
      expect(boundaryBold, ['ice']);
      expect(boundaryExample.style?.fontSize, 14);
    },
  );

  testWidgets('both core expressions precede examples', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: LanguageSnackContent(
              snack: testSnack(0, type: 'usage_contrast'),
            ),
          ),
        ),
      ),
    );
    final first = find.text('word-0-0').first;
    final second = find.text('word-0-1').first;
    final examples = find.text('이렇게 써요');
    expect(
      tester.getTopLeft(first).dy,
      lessThan(tester.getTopLeft(examples).dy),
    );
    expect(
      tester.getTopLeft(second).dy,
      lessThan(tester.getTopLeft(examples).dy),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('idiom keeps meaning and example without literal explanation', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: LanguageSnackContent(
              snack: testSnack(0, type: 'idiomatic_expression'),
            ),
          ),
        ),
      ),
    );
    final meaning = tester.getTopLeft(find.text('어색함을 풀다')).dy;
    final example = tester
        .getTopLeft(find.text('We played a game to break the ice.'))
        .dy;
    expect(meaning, lessThan(example));
    expect(find.text('말 그대로 풀면'), findsNothing);
    expect(find.text('얼음을 깨다'), findsNothing);
    expect(find.text('처음 만났을 때 사용해요.'), findsOneWidget);
    expect(
      tester
          .widget<Text>(find.text('We played a game to break the ice.'))
          .style
          ?.fontSize,
      14,
    );
    final exampleHeading = tester.widget<Text>(find.text('이렇게 써요'));
    final usageHeading = tester.widget<Text>(find.text('언제 쓰나요?'));
    expect(exampleHeading.style?.fontSize, 15);
    expect(usageHeading.style, exampleHeading.style);
    final exampleText = tester.widget<Text>(
      find.text('We played a game to break the ice.'),
    );
    final usageText = tester.widget<Text>(find.text('처음 만났을 때 사용해요.'));
    expect(usageText.style?.fontSize, 14);
    expect(usageText.style, exampleText.style);
    expect(
      tester.getTopLeft(find.text('처음 만났을 때 사용해요.')).dy -
          tester.getBottomLeft(find.text('언제 쓰나요?')).dy,
      8,
    );
    expect(tester.takeException(), isNull);
  });

  test('known register labels follow explanation language', () {
    expect(snackRegisterLabel('Formal', true), '격식 있는 표현');
    expect(snackRegisterLabel('Informal', true), '일상적인 표현');
    expect(snackRegisterLabel('Formal', false), 'Formal');
    expect(snackRegisterLabel('친구 사이', true), '친구 사이');
  });
}
