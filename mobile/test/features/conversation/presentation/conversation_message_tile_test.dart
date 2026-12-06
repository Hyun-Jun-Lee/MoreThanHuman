import 'dart:async';

import 'package:curitalk/app/theme/app_theme.dart';
import 'package:curitalk/app/theme/tokens/tokens.dart';
import 'package:curitalk/features/conversation/conversation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('uninterpretable input shows no natural grammar badge', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _app(
        ConversationMessage(
          id: 'message-id',
          conversationId: 'conversation-id',
          role: ConversationMessageRole.user,
          content: 'ㅁㅇㄴㄹ',
          createdAt: DateTime.utc(2026, 7, 2),
          grammarFeedback: GrammarFeedback(
            id: 'feedback-id',
            messageId: 'message-id',
            originalText: 'ㅁㅇㄴㄹ',
            correctedText: '',
            hasErrors: false,
            status: 'uninterpretable',
            errors: const <GrammarError>[],
            createdAt: DateTime.utc(2026, 7, 2),
          ),
        ),
      ),
    );
    expect(find.textContaining('could not check its grammar'), findsOneWidget);
    expect(find.byType(NaturalFeedbackBadge), findsNothing);
  });
  testWidgets('reopened assistant message offers replay and stop', (
    WidgetTester tester,
  ) async {
    final replayCompleter = Completer<void>();
    final requests = <String>[];
    final stops = <String>[];
    await tester.pumpWidget(
      _app(
        ConversationMessage(
          id: 'assistant-message-id',
          conversationId: 'conversation-id',
          role: ConversationMessageRole.assistant,
          content: 'Welcome back.',
          createdAt: DateTime.utc(2026, 7, 2),
          audioAvailable: true,
        ),
        onReplayAudio: (id) {
          requests.add(id);
          return replayCompleter.future;
        },
        onStopAudio: (id) async {
          stops.add(id);
          replayCompleter.complete();
        },
      ),
    );

    expect(find.byTooltip('Replay response'), findsOneWidget);
    await tester.tap(find.byTooltip('Replay response'));
    await tester.pump();
    expect(requests, <String>['assistant-message-id']);
    expect(find.byTooltip('Stop audio response'), findsOneWidget);

    await tester.tap(find.byTooltip('Stop audio response'));
    await tester.pump();
    expect(stops, <String>['assistant-message-id']);
    expect(find.byTooltip('Replay response'), findsOneWidget);
  });

  testWidgets('replay failure keeps speaker available for retry', (
    WidgetTester tester,
  ) async {
    var requests = 0;
    await tester.pumpWidget(
      _app(
        ConversationMessage(
          id: 'assistant-message-id',
          conversationId: 'conversation-id',
          role: ConversationMessageRole.assistant,
          content: 'Welcome back.',
          createdAt: DateTime.utc(2026, 7, 2),
          audioAvailable: true,
        ),
        onReplayAudio: (_) async {
          requests++;
          throw StateError('Replay failed');
        },
      ),
    );

    await tester.tap(find.byTooltip('Replay response'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Replay response'), findsOneWidget);
    expect(
      find.textContaining('Audio for this response is unavailable.'),
      findsWidgets,
    );
    await tester.tap(find.byTooltip('Replay response'));
    await tester.pumpAndSettle();
    expect(requests, 2);
  });

  testWidgets('disposing a replaying tile cancels its audio request', (
    WidgetTester tester,
  ) async {
    final replayCompleter = Completer<void>();
    final stops = <String>[];
    await tester.pumpWidget(
      _app(
        ConversationMessage(
          id: 'assistant-message-id',
          conversationId: 'conversation-id',
          role: ConversationMessageRole.assistant,
          content: 'Welcome back.',
          createdAt: DateTime.utc(2026, 7, 2),
          audioAvailable: true,
        ),
        onReplayAudio: (_) => replayCompleter.future,
        onStopAudio: (id) async {
          stops.add(id);
          replayCompleter.complete();
        },
      ),
    );
    await tester.tap(find.byTooltip('Replay response'));
    await tester.pump();

    await tester.pumpWidget(const SizedBox.shrink());

    expect(stops, <String>['assistant-message-id']);
  });

  testWidgets('shows completed no-error feedback as green icon only', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _app(
        ConversationMessage(
          id: 'message-id',
          conversationId: 'conversation-id',
          role: ConversationMessageRole.user,
          content: 'That was fun.',
          createdAt: DateTime.utc(2026, 7, 2),
          grammarFeedback: _feedback(hasErrors: false),
        ),
      ),
    );

    expect(find.text('That was fun.'), findsOneWidget);
    expect(find.text('LOOKS NATURAL'), findsNothing);
    final Icon icon = tester.widget<Icon>(
      find.byIcon(Icons.check_circle_rounded),
    );
    expect(icon.color, AppPalette.semanticSuccess);
  });

  testWidgets('shows completed error feedback behind a red icon', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _app(
        ConversationMessage(
          id: 'message-id',
          conversationId: 'conversation-id',
          role: ConversationMessageRole.user,
          content: 'I was surprise.',
          createdAt: DateTime.utc(2026, 7, 2),
          grammarFeedback: _feedback(hasErrors: true),
        ),
      ),
    );

    final Icon collapsedIcon = tester.widget<Icon>(
      find.byIcon(Icons.error_outline_rounded),
    );
    expect(collapsedIcon.color, AppPalette.semanticError);
    expect(find.byType(IconButton), findsNothing);
    expect(find.textContaining('I was surprised.'), findsNothing);
    expect(find.text('Use the past participle after was.'), findsNothing);

    await tester.tap(find.byTooltip('Show grammar feedback'));
    await tester.pump();

    expect(find.textContaining('I was surprised.'), findsOneWidget);
    expect(find.text('Use the past participle after was.'), findsOneWidget);
    expect(find.text('SHOW MORE'), findsNothing);
    expect(find.text('SHOW LESS'), findsNothing);
    expect(find.byTooltip('Hide grammar feedback'), findsOneWidget);

    await tester.tap(find.byTooltip('Hide grammar feedback'));
    await tester.pump();

    expect(find.textContaining('I was surprised.'), findsNothing);
    expect(find.text('Use the past participle after was.'), findsNothing);
  });

  testWidgets('shows and plays assistant audio response', (
    WidgetTester tester,
  ) async {
    final _FakeConversationAudioPlayer player = _FakeConversationAudioPlayer();
    await tester.pumpWidget(
      _app(
        ConversationMessage(
          id: 'assistant-message-id',
          conversationId: 'conversation-id',
          role: ConversationMessageRole.assistant,
          content: 'Sure. What size would you like?',
          createdAt: DateTime.utc(2026, 7, 2),
          audio: const VoiceAudioResponse(
            contentType: 'audio/mpeg',
            base64: 'AAA=',
            format: 'mp3',
          ),
        ),
        audioPlayer: player,
      ),
    );

    expect(find.byIcon(Icons.volume_up_rounded), findsOneWidget);
    final Finder audioIconFinder = find.byTooltip('Replay response');
    final Finder bubbleFinder = find.descendant(
      of: find.byType(ConversationMessageTile),
      matching: find.byType(DecoratedBox),
    );
    final Rect audioIconRect = tester.getRect(audioIconFinder);
    final Rect bubbleRect = tester.getRect(bubbleFinder);
    expect(audioIconRect.left, closeTo(bubbleRect.left + AppSpacing.xs, 0.1));
    expect(audioIconRect.top, closeTo(bubbleRect.bottom + AppSpacing.xxs, 0.1));

    await tester.tap(find.byTooltip('Replay response'));
    await tester.pump();

    expect(player.playedAudio?.format, 'mp3');
  });

  testWidgets('auto plays assistant audio once when requested', (
    WidgetTester tester,
  ) async {
    final _FakeConversationAudioPlayer player = _FakeConversationAudioPlayer();
    int autoPlayStartedCount = 0;
    await tester.pumpWidget(
      _app(
        ConversationMessage(
          id: 'assistant-message-id',
          conversationId: 'conversation-id',
          role: ConversationMessageRole.assistant,
          content: 'Sure. What size would you like?',
          createdAt: DateTime.utc(2026, 7, 2),
          audio: const VoiceAudioResponse(
            contentType: 'audio/mpeg',
            base64: 'AAA=',
            format: 'mp3',
          ),
        ),
        audioPlayer: player,
        autoPlayAudio: true,
        onAutoPlayStarted: () => autoPlayStartedCount++,
      ),
    );

    await tester.pump();
    await tester.pump();

    expect(player.playCount, 1);
    expect(autoPlayStartedCount, 1);
    expect(find.byTooltip('Replay response'), findsOneWidget);

    await tester.pump();
    expect(player.playCount, 1);
    expect(autoPlayStartedCount, 1);
  });

  testWidgets('stops assistant audio playback from the speaker button', (
    WidgetTester tester,
  ) async {
    final Completer<void> playCompleter = Completer<void>();
    final _FakeConversationAudioPlayer player = _FakeConversationAudioPlayer(
      playCompleter: playCompleter,
    );
    await tester.pumpWidget(
      _app(
        ConversationMessage(
          id: 'assistant-message-id',
          conversationId: 'conversation-id',
          role: ConversationMessageRole.assistant,
          content: 'Sure.',
          createdAt: DateTime.utc(2026, 7, 2),
          audio: const VoiceAudioResponse(
            contentType: 'audio/mpeg',
            base64: 'AAA=',
            format: 'mp3',
          ),
        ),
        audioPlayer: player,
      ),
    );

    await tester.tap(find.byTooltip('Replay response'));
    await tester.pump();
    expect(find.byTooltip('Stop audio response'), findsOneWidget);

    await tester.tap(find.byTooltip('Stop audio response'));
    await tester.pump();
    expect(player.playCount, 1);
    expect(player.stopCount, 1);

    await tester.tap(find.byTooltip('Replay response'));
    await tester.pump();
    expect(player.playCount, 2);
  });

  testWidgets('shows assistant playback failure without send retry', (
    WidgetTester tester,
  ) async {
    final _FakeConversationAudioPlayer player = _FakeConversationAudioPlayer(
      error: const ConversationAudioException(
        'Could not play audio response.',
        reason: ConversationAudioExceptionReason.playbackFailed,
      ),
    );
    await tester.pumpWidget(
      _app(
        ConversationMessage(
          id: 'assistant-message-id',
          conversationId: 'conversation-id',
          role: ConversationMessageRole.assistant,
          content: 'Sure.',
          createdAt: DateTime.utc(2026, 7, 2),
          audio: const VoiceAudioResponse(
            contentType: 'audio/mpeg',
            base64: 'AAA=',
            format: 'mp3',
          ),
        ),
        audioPlayer: player,
      ),
    );

    await tester.tap(find.byTooltip('Replay response'));
    await tester.pumpAndSettle();

    expect(
      find.text('Audio could not be played. Please try again.'),
      findsWidgets,
    );
    expect(find.text('Retry'), findsNothing);
  });

  testWidgets('shows assistant audio error as non-blocking text', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _app(
        ConversationMessage(
          id: 'assistant-message-id',
          conversationId: 'conversation-id',
          role: ConversationMessageRole.assistant,
          content: 'Sure. What size would you like?',
          createdAt: DateTime.utc(2026, 7, 2),
          audioError: const VoiceAudioError(message: 'TTS unavailable.'),
        ),
      ),
    );

    expect(find.textContaining('Sure.'), findsOneWidget);
    expect(
      find.text(
        'Audio for this response is unavailable. You can keep chatting with the text.',
      ),
      findsOneWidget,
    );
    expect(find.text('Retry'), findsNothing);
  });
}

Widget _app(
  ConversationMessage message, {
  ConversationAudioPlayer? audioPlayer,
  bool autoPlayAudio = false,
  VoidCallback? onAutoPlayStarted,
  Future<void> Function(String)? onReplayAudio,
  Future<void> Function(String)? onStopAudio,
}) {
  return ProviderScope(
    overrides: [
      if (audioPlayer != null)
        conversationAudioPlayerProvider.overrideWithValue(audioPlayer),
    ],
    child: MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: ConversationMessageTile(
          message: message,
          autoPlayAudio: autoPlayAudio,
          onAutoPlayStarted: onAutoPlayStarted,
          onReplayAudio: onReplayAudio,
          onStopAudio: onStopAudio,
        ),
      ),
    ),
  );
}

class _FakeConversationAudioPlayer implements ConversationAudioPlayer {
  _FakeConversationAudioPlayer({this.playCompleter, this.error});

  final Completer<void>? playCompleter;
  final ConversationAudioException? error;
  VoiceAudioResponse? playedAudio;
  int playCount = 0;
  int stopCount = 0;

  @override
  Future<void> play(VoiceAudioResponse audio) async {
    playCount++;
    playedAudio = audio;
    final ConversationAudioException? playbackError = error;
    if (playbackError != null) {
      throw playbackError;
    }
    final Completer<void>? completer = playCompleter;
    if (completer != null) {
      await completer.future;
    }
  }

  @override
  Future<void> dispose() async {}

  @override
  Future<void> stop() async {
    stopCount++;
    final Completer<void>? completer = playCompleter;
    if (completer != null && !completer.isCompleted) {
      completer.complete();
    }
  }
}

GrammarFeedback _feedback({required bool hasErrors}) {
  return GrammarFeedback(
    id: 'feedback-id',
    messageId: 'message-id',
    originalText: hasErrors ? 'I was surprise.' : 'That was fun.',
    correctedText: hasErrors ? 'I was surprised.' : 'That was fun.',
    hasErrors: hasErrors,
    errors: hasErrors
        ? const <GrammarError>[
            GrammarError(
              original: 'surprise',
              corrected: 'surprised',
              explanation: 'Use the past participle after was.',
            ),
          ]
        : const <GrammarError>[],
    createdAt: DateTime.utc(2026, 7, 2),
  );
}
