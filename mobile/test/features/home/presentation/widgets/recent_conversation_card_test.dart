import 'package:curitalk/app/theme/app_theme.dart';
import 'package:curitalk/app/theme/tokens/tokens.dart';
import 'package:curitalk/features/home/presentation/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

const _displayTitle = 'Osaka food\ntrip';

void main() {
  testWidgets('pending reply shows a dot which disappears when cleared', (
    tester,
  ) async {
    Widget card(bool unread) => MaterialApp(
      home: Scaffold(
        body: RecentConversationCard(
          category: 'FreeChat',
          title: 'Conversation',
          color: Colors.white,
          hasUnreadReply: unread,
          onTap: () {},
          onDelete: () {},
        ),
      ),
    );
    await tester.pumpWidget(card(true));
    expect(find.byKey(const ValueKey('unread-reply-badge')), findsOneWidget);
    expect(find.text('1'), findsNothing);
    expect(
      find.ancestor(
        of: find.byKey(const ValueKey('unread-reply-badge')),
        matching: find.byType(ClipRRect),
      ),
      findsNothing,
    );
    final badgeRect = tester.getRect(
      find.byKey(const ValueKey('unread-reply-badge')),
    );
    final cardRect = tester.getRect(find.byType(RecentConversationCard));
    expect(badgeRect.size, const Size(10, 10));
    expect(badgeRect.top, cardRect.top + 2);
    expect(badgeRect.right, cardRect.right - 2);
    await tester.pumpWidget(card(false));
    expect(find.byKey(const ValueKey('unread-reply-badge')), findsNothing);
  });

  testWidgets('RecentConversationCard presents conversation metadata', (
    WidgetTester tester,
  ) async {
    int tapCount = 0;
    await tester.pumpWidget(
      _themedApp(
        RecentConversationCard(
          category: 'freechat',
          title: 'Osaka food trip',
          color: AppPalette.blockLimeSoft,
          onTap: () => tapCount += 1,
        ),
      ),
    );

    final badge = find.text('freechat');
    expect(badge, findsOneWidget);
    expect(find.text(_displayTitle), findsOneWidget);
    expect(find.textContaining('messages'), findsNothing);
    expect(find.text('Continue speaking'), findsNothing);
    final Semantics semantics = tester
        .widgetList<Semantics>(
          find.descendant(
            of: find.byType(RecentConversationCard),
            matching: find.byType(Semantics),
          ),
        )
        .firstWhere(
          (Semantics item) =>
              item.properties.label == 'freechat conversation: Osaka food trip',
        );
    expect(
      semantics.properties.label,
      'freechat conversation: Osaka food trip',
    );
    expect(
      tester.getRect(badge).left,
      greaterThan(tester.getRect(find.text(_displayTitle)).right),
    );

    final Material card = tester
        .widgetList<Material>(
          find.descendant(
            of: find.byType(RecentConversationCard),
            matching: find.byType(Material),
          ),
        )
        .firstWhere(
          (Material material) => material.color == AppPalette.blockLimeSoft,
        );
    expect(card.color, AppPalette.blockLimeSoft);

    await tester.tap(find.text(_displayTitle));
    expect(tapCount, 1);
  });

  testWidgets('Korean title wraps in pairs but keeps its original semantics', (
    WidgetTester tester,
  ) async {
    const title = '내가 배우고 싶은 새로운 기술';
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _themedApp(
        const RecentConversationCard(
          category: 'freechat',
          title: title,
          color: AppPalette.blockLimeSoft,
          onTap: null,
        ),
      ),
    );

    final titleFinder = find.byWidgetPredicate(
      (widget) => widget is Text && widget.semanticsLabel == title,
    );
    final text = tester.widget<Text>(titleFinder);
    expect(text.data?.replaceAll('\u2060', ''), '내가 배우고\n싶은 새로운\n기술');
    expect(text.semanticsLabel, title);
    expect(text.maxLines, 2);
    expect(text.overflow, TextOverflow.ellipsis);
    final richText = find.descendant(
      of: titleFinder,
      matching: find.byType(RichText),
    );
    final paragraph = tester.renderObject<RenderParagraph>(richText);
    final rendered = paragraph.text.toPlainText();
    final visibleWord = rendered.indexOf('새\u2060로\u2060운');
    expect(visibleWord, isNonNegative);
    expect(
      paragraph.getBoxesForSelection(
        TextSelection(baseOffset: visibleWord, extentOffset: visibleWord + 1),
      ),
      isNotEmpty,
    );
    expect(paragraph.didExceedMaxLines, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'locked card is greyed out with a centered lock and cannot open',
    (WidgetTester tester) async {
      var tapCount = 0;
      await tester.pumpWidget(
        _themedApp(
          RecentConversationCard(
            category: 'freechat',
            title: 'Osaka food trip',
            color: AppPalette.blockLimeSoft,
            locked: true,
            onTap: () => tapCount += 1,
          ),
        ),
      );

      final overlay = find.byKey(const ValueKey('locked-conversation-overlay'));
      final lock = find.byIcon(Icons.lock_rounded);
      expect(overlay, findsOneWidget);
      expect(lock, findsOneWidget);
      expect(find.text('Locked conversation'), findsNothing);
      expect(tester.getCenter(lock), tester.getCenter(overlay));
      expect(tester.widget<ColoredBox>(overlay).color, const Color(0xCCB0B0B0));
      expect(
        tester
            .widgetList<Semantics>(find.byType(Semantics))
            .any(
              (item) =>
                  item.properties.label?.contains('Locked conversation') ==
                  true,
            ),
        isTrue,
      );

      await tester.tapAt(tester.getCenter(lock));
      expect(tapCount, 0);
    },
  );

  testWidgets(
    'swiping left reveals Delete and preserves confirmation callback',
    (WidgetTester tester) async {
      int deleteCount = 0;
      int tapCount = 0;
      await tester.pumpWidget(
        _themedApp(
          RecentConversationCard(
            category: 'roleplaying',
            title: 'Osaka food trip',
            color: AppPalette.blockLimeSoft,
            onTap: () => tapCount += 1,
            onDelete: () => deleteCount += 1,
          ),
        ),
      );

      expect(find.byIcon(Icons.close_rounded), findsNothing);
      expect(find.text('roleplaying'), findsOneWidget);
      expect(
        tester
            .widget<TextButton>(find.widgetWithText(TextButton, 'Delete'))
            .onPressed,
        isNull,
      );
      await tester.drag(find.text(_displayTitle), const Offset(-120, 0));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextButton>(find.widgetWithText(TextButton, 'Delete'))
            .onPressed,
        isNotNull,
      );
      await tester.drag(find.text(_displayTitle), const Offset(120, 0));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextButton>(find.widgetWithText(TextButton, 'Delete'))
            .onPressed,
        isNull,
      );
      await tester.drag(find.text(_displayTitle), const Offset(-120, 0));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Delete'));
      await tester.pumpAndSettle();
      expect(deleteCount, 1);
      expect(tapCount, 0);
      expect(
        tester
            .widget<TextButton>(find.widgetWithText(TextButton, 'Delete'))
            .onPressed,
        isNull,
      );

      await tester.tap(find.text(_displayTitle));
      expect(tapCount, 1);
    },
  );

  testWidgets('long press reveals the same Delete button', (
    WidgetTester tester,
  ) async {
    int deleteCount = 0;
    int tapCount = 0;
    await tester.pumpWidget(
      _themedApp(
        RecentConversationCard(
          category: 'freechat',
          title: 'Osaka food trip',
          color: AppPalette.blockLimeSoft,
          onTap: () => tapCount += 1,
          onDelete: () => deleteCount += 1,
        ),
      ),
    );

    await tester.longPress(find.text(_displayTitle));
    await tester.pumpAndSettle();

    expect(tapCount, 0);
    expect(deleteCount, 0);
    expect(
      tester
          .widget<TextButton>(find.widgetWithText(TextButton, 'Delete'))
          .onPressed,
      isNotNull,
    );

    await tester.tap(find.widgetWithText(TextButton, 'Delete'));
    await tester.pumpAndSettle();

    expect(deleteCount, 1);
    expect(tapCount, 0);
    expect(
      tester
          .widget<TextButton>(find.widgetWithText(TextButton, 'Delete'))
          .onPressed,
      isNull,
    );
  });
}

Widget _themedApp(Widget child) {
  return MaterialApp(
    theme: AppTheme.light,
    home: Scaffold(
      body: Padding(padding: const EdgeInsets.all(AppSpacing.lg), child: child),
    ),
  );
}
