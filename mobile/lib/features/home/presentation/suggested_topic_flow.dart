import 'package:curitalk/core/widgets_sync/conversation_widget_sync.dart';
import 'package:curitalk/core/copy/copy.dart';
import 'package:curitalk/features/auth/auth.dart';
import 'package:curitalk/features/conversation/conversation.dart';
import 'package:curitalk/features/conversation/presentation/widgets/accent_selector.dart';
import 'package:curitalk/features/home/domain/weekly_topic.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

Future<bool> canStartConversation(
  BuildContext context,
  WidgetRef ref, {
  VoidCallback? onChecked,
}) async {
  bool isLocked;
  bool guestLimit = false;
  String purpose = 'buy_slots';
  try {
    if (!await ensureAIConsent(context, ref)) return false;
    final access = await ref.refresh(conversationAccessProvider.future);
    if (!context.mounted) return false;
    isLocked = access.isLocked;
    guestLimit = access.limitAction == 'login';
    purpose = access.limitAction;
  } on Object {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppCopy.of(context).homeConversationAccessLoadFailed),
        ),
      );
    }
    return false;
  } finally {
    onChecked?.call();
  }
  if (isLocked) {
    await showConversationAccessDialog(
      context,
      guestLimit: guestLimit,
      purpose: purpose,
    );
    return false;
  }
  return true;
}

Future<String?> startSuggestedTopicFlow(
  BuildContext context,
  WidgetRef ref,
  WeeklyTopic topic, {
  bool accessChecked = false,
  bool retryDialog = false,
}) async {
  final initialScope = conversationWidgetScope(
    ref.read(authControllerProvider).value,
  );
  if (ref.read(startConversationControllerProvider).isStarting) {
    return null;
  }
  if (!accessChecked && !await canStartConversation(context, ref)) return null;
  if (!context.mounted) return null;
  final copy = AppCopy.of(context);
  var ttsAccent = 'us';
  final showAccent =
      ref
          .read(authControllerProvider)
          .value
          ?.user
          ?.language
          .targetLanguage
          .code ==
      'en';
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        alignment: const Alignment(0, -0.45),
        title: Text(copy.confirmSuggestedConversationTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(topic.text),
            if (showAccent)
              AccentSelector(
                value: ttsAccent,
                onChanged: (value) => setDialogState(() => ttsAccent = value),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(copy.cancelLabel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(copy.startConversationLabel),
          ),
        ],
      ),
    ),
  );
  if (confirmed != true || !context.mounted) return null;
  if (initialScope !=
      conversationWidgetScope(ref.read(authControllerProvider).value)) {
    return null;
  }
  if (ref.read(startConversationControllerProvider).isStarting) return null;
  final conversationId = await ref
      .read(startConversationControllerProvider.notifier)
      .startSuggestedFreeChat(topic.id, ttsAccent: ttsAccent);
  if (!context.mounted) return null;
  if (initialScope !=
      conversationWidgetScope(ref.read(authControllerProvider).value)) {
    return null;
  }
  if (conversationId != null) {
    return conversationId;
  }
  final startState = ref.read(startConversationControllerProvider);
  final failure = startState.failureReason;
  final ko = Localizations.localeOf(context).languageCode == 'ko';
  if (startState.topicUnavailable) {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        content: Text(
          ko
              ? '이 주제는 더 이상 사용할 수 없어요. 홈에서 다른 주제를 선택해 주세요.'
              : 'This topic is no longer available. Choose another topic on Home.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(ko ? '확인' : 'OK'),
          ),
        ],
      ),
    );
    return null;
  }
  if (failure == StartConversationFailureReason.slotsFull ||
      failure == StartConversationFailureReason.creditsFull) {
    final access = ref.read(conversationAccessProvider).value;
    await showConversationAccessDialog(
      context,
      guestLimit: access?.limitAction == 'login',
      purpose: failure == StartConversationFailureReason.creditsFull
          ? 'buy_turns'
          : 'buy_slots',
    );
  } else if (!retryDialog) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(copy.failureMessage('freeChatRequestFailed'))),
    );
  } else {
    final retry = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        content: Text(
          AppCopy.of(context).failureMessage('freeChatRequestFailed'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(copy.cancelLabel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(copy.retryLabel),
          ),
        ],
      ),
    );
    if (retry == true &&
        context.mounted &&
        initialScope ==
            conversationWidgetScope(ref.read(authControllerProvider).value)) {
      return startSuggestedTopicFlow(context, ref, topic, retryDialog: true);
    }
  }
  return null;
}
