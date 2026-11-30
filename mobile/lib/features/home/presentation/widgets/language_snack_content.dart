import 'package:curitalk/app/theme/tokens/tokens.dart';
import 'package:curitalk/features/home/domain/language_snack.dart';
import 'package:flutter/material.dart';
import 'package:text_ko/text_ko.dart';

String snackRegisterLabel(String label, bool korean) {
  if (!korean) return label;
  return switch (label.toLowerCase()) {
    'formal' => '격식 있는 표현',
    'informal' => '일상적인 표현',
    'polite' => '정중한 표현',
    'casual' => '편한 표현',
    _ => label,
  };
}

class LanguageSnackContent extends StatelessWidget {
  const LanguageSnackContent({required this.snack, super.key});
  final LanguageSnack snack;

  @override
  Widget build(BuildContext context) {
    final korean = snack.explanationLanguage == 'ko';
    final idiom = snack.payload is IdiomaticPayload;
    return LayoutBuilder(
      builder: (context, constraints) {
        final sideBySide =
            constraints.maxWidth >= 300 &&
            MediaQuery.textScalerOf(context).scale(16) <= 21 &&
            snack.items.every((item) => item.expression.runes.length <= 18);
        final cores = snack.items
            .map(
              (item) => _Core(
                item: item,
                labelFontSize:
                    snack.contentType == 'register_contrast' ||
                        snack.contentType == 'regional_variant'
                    ? 15
                    : 14,
                label: item.label == null
                    ? null
                    : snack.contentType == 'register_contrast'
                    ? snackRegisterLabel(item.label!, korean)
                    : item.label,
              ),
            )
            .toList();
        final examples = snack.items
            .where((item) => item.example != null)
            .toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (snack.meaning != null) ...[
              Text(
                snack.meaning!,
                style: AppTypography.bodySm.copyWith(fontSize: 14),
              ),
              const SizedBox(height: AppSpacing.md),
            ],
            if (cores.length == 2 && sideBySide)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: cores[0]),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(child: cores[1]),
                ],
              )
            else
              for (var index = 0; index < cores.length; index++) ...[
                if (index > 0) const SizedBox(height: AppSpacing.md),
                cores[index],
              ],
            if (examples.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.only(top: 20, bottom: AppSpacing.xs),
                child: Text(
                  korean ? '이렇게 써요' : 'In conversation',
                  style: AppTypography.label.copyWith(fontSize: 15),
                ),
              ),
              for (final (index, item) in examples.indexed) ...[
                if (index > 0) const SizedBox(height: AppSpacing.lg),
                _HighlightedExample(
                  example: item.example!,
                  expression: item.expression,
                ),
                if (item.exampleTranslation != null) ...[
                  const SizedBox(height: AppSpacing.xxs),
                  Text(
                    item.exampleTranslation!,
                    style: AppTypography.bodySm.copyWith(
                      fontSize: 14,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
              if (idiom) const SizedBox(height: AppSpacing.lg),
            ],
            if (snack.payload case IdiomaticPayload(:final item)) ...[
              Text(
                korean ? '언제 쓰나요?' : 'When to use it',
                style: AppTypography.label.copyWith(fontSize: 15),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                item.usage!,
                style: AppTypography.bodySm.copyWith(fontSize: 14),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _HighlightedExample extends StatelessWidget {
  const _HighlightedExample({required this.example, required this.expression});

  final String example;
  final String expression;

  @override
  Widget build(BuildContext context) {
    final matches = RegExp(
      RegExp.escape(expression),
      caseSensitive: false,
    ).allMatches(example);
    final wordCharacter = RegExp(r'[\p{L}\p{N}]', unicode: true);
    final spans = <TextSpan>[];
    var position = 0;
    for (final match in matches) {
      if (match.start > 0 &&
          wordCharacter.hasMatch(expression[0]) &&
          wordCharacter.hasMatch(example[match.start - 1])) {
        continue;
      }
      if (match.end < example.length &&
          wordCharacter.hasMatch(expression[expression.length - 1]) &&
          wordCharacter.hasMatch(example[match.end])) {
        continue;
      }
      if (match.start > position) {
        spans.add(TextSpan(text: example.substring(position, match.start)));
      }
      spans.add(
        TextSpan(
          text: example.substring(match.start, match.end),
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
      );
      position = match.end;
    }
    if (position < example.length) {
      spans.add(TextSpan(text: example.substring(position)));
    }
    return Text.rich(
      TextSpan(children: spans),
      style: AppTypography.bodySm.copyWith(fontSize: 14),
    );
  }
}

class _Core extends StatelessWidget {
  const _Core({required this.item, this.label, this.labelFontSize = 14});
  final SnackExpression item;
  final String? label;
  final double labelFontSize;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(AppSpacing.md),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: .55),
      borderRadius: BorderRadius.circular(AppRadius.sm),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (label != null) ...[
          Text(
            label!,
            style: AppTypography.label.copyWith(fontSize: labelFontSize),
          ),
          const SizedBox(height: AppSpacing.xs),
        ],
        Text(
          item.expression,
          style: AppTypography.headlineMd.copyWith(fontSize: 24),
        ),
        if (item.meaning ?? item.usage case final String detail) ...[
          const SizedBox(height: AppSpacing.sm),
          TextKo(
            detail,
            wordBreak: TextKoWordBreak.keepAll,
            softWrap: true,
            overflow: TextOverflow.visible,
            style: AppTypography.bodySm.copyWith(fontSize: 14),
          ),
        ],
      ],
    ),
  );
}
