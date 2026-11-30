import 'dart:async';

import 'package:curitalk/app/router/app_router.dart';
import 'package:curitalk/app/theme/tokens/tokens.dart';
import 'package:curitalk/core/copy/copy.dart';
import 'package:curitalk/core/widgets/widgets.dart';
import 'package:curitalk/features/conversation/conversation.dart';
import 'package:curitalk/features/language/language.dart';
import 'package:curitalk/features/topic_prep/topic_prep.dart';
import 'package:curitalk/features/topic_prep/presentation/widgets/tomato_bite_loader.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

class TopicPrepScreen extends ConsumerStatefulWidget {
  const TopicPrepScreen({
    required this.initialTopic,
    this.isRecommendedTopic = false,
    this.recommendedTopicId,
    this.initialAccent = 'us',
    super.key,
  });

  final String initialTopic;
  final bool isRecommendedTopic;
  final String? recommendedTopicId;
  final String initialAccent;

  @override
  ConsumerState<TopicPrepScreen> createState() => _TopicPrepScreenState();
}

class _TopicPrepScreenState extends ConsumerState<TopicPrepScreen> {
  late String _ttsAccent;
  late String _topic;
  late bool _showSummary;
  String? _recommendedTopicId;
  late final TextEditingController _answerController;
  late final TextEditingController _customFocusController;
  late final ConversationAudioRecorder _recorder;
  Timer? _recordingTimer;
  TopicPrepDirectionType? _selectedDirection;
  int _selectedQuestionIndex = 0;
  String? _answerErrorText;
  String? _customFocusErrorText;
  String? _directionsErrorText;
  CustomFocusQuestions? _customFocusQuestions;
  bool _isCustomFocusSelected = false;
  TopicPrepDirections? _regeneratedDirections;
  bool _isPreparingCustomFocus = false;
  bool _isRegeneratingDirections = false;
  bool _isRegeneratingQuestions = false;
  String? _questionsErrorText;
  _PrepVoiceInputState _voiceInput = const _PrepVoiceInputState.idle();

  @override
  void initState() {
    super.initState();
    _topic = widget.initialTopic.trim();
    _ttsAccent = const {'us', 'gb', 'au'}.contains(widget.initialAccent)
        ? widget.initialAccent
        : 'us';
    _showSummary = !widget.isRecommendedTopic;
    _recommendedTopicId = widget.recommendedTopicId;
    _answerController = TextEditingController();
    _customFocusController = TextEditingController();
    _recorder = ref.read(conversationAudioRecorderProvider);
  }

  @override
  void dispose() {
    _recordingTimer?.cancel();
    if (_voiceInput.isRecordingActive) {
      unawaited(_recorder.cancel());
    }
    _answerController.dispose();
    _customFocusController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppCopy copy = AppCopy.of(context);
    final AsyncValue<TopicPrepResult> result = _recommendedTopicId == null
        ? ref.watch(topicPrepControllerProvider(_topic))
        : ref.watch(
            recommendedTopicPrepControllerProvider(_recommendedTopicId!),
          );
    final String? partialSummary = _recommendedTopicId == null
        ? ref.watch(topicPrepSummaryProvider(_topic))
        : null;
    final StartConversationState startState = ref.watch(
      startConversationControllerProvider,
    );

    return AppScaffold(
      appBar: AppBar(title: Text(copy.topicPrepTitle)),
      body: result.when(
        loading: () => _LoadingTopicPrepView(
          topic: _topic,
          summary: partialSummary,
          showSummary: _showSummary,
        ),
        error: (_, _) => AppAsyncStateView.error(
          title: copy.topicPrepFailedTitle,
          message: copy.connectionRetryMessage,
          onRetry: () {
            if (_recommendedTopicId case final String id) {
              ref
                  .read(recommendedTopicPrepControllerProvider(id).notifier)
                  .reload();
            } else {
              ref.read(topicPrepControllerProvider(_topic).notifier).reload();
            }
          },
        ),
        data: (TopicPrepResult result) {
          if (!result.ready || result.card == null) {
            return _LowQualityTopicPrepView(
              result: result,
              onEditTopic: () => _editTopic(context),
              onRetry: () => ref
                  .read(topicPrepControllerProvider(_topic).notifier)
                  .reload(),
              onExampleTopicSelected: _prepareAnotherTopic,
            );
          }
          return _ReadyTopicPrepView(
            showSummary: _showSummary,
            card: result.card!,
            directions:
                _regeneratedDirections?.directions ?? result.card!.directions,
            language: result.language,
            answerController: _answerController,
            selectedDirection: _selectedDirection,
            selectedQuestionIndex: _selectedQuestionIndex,
            answerErrorText: _answerErrorText,
            customFocusErrorText: _customFocusErrorText,
            directionsErrorText: _directionsErrorText,
            customFocusQuestions: _customFocusQuestions,
            isCustomFocusSelected: _isCustomFocusSelected,
            startErrorText: startState.failureReason == null
                ? null
                : copy.failureMessage(startState.failureReason!.name),
            isStarting: startState.isStarting,
            isPreparingCustomFocus: _isPreparingCustomFocus,
            isRegeneratingDirections: _isRegeneratingDirections,
            isRegeneratingQuestions: _isRegeneratingQuestions,
            questionsErrorText: _questionsErrorText,
            onRegenerateQuestions: () => _regenerateQuestions(result.card!),
            isRecording: _voiceInput.phase == _PrepVoiceInputPhase.recording,
            isVoiceBusy: _voiceInput.isBusy,
            recordingElapsedText:
                _voiceInput.phase == _PrepVoiceInputPhase.recording
                ? _formatElapsed(_voiceInput.elapsed)
                : null,
            voiceStatusLabel: _voiceInput.statusLabel(copy),
            voiceErrorText: _voiceInput.failureReason == null
                ? null
                : copy.failureMessage(_voiceInput.failureReason!.name),
            onDirectionSelected: (TopicPrepDirectionType direction) {
              setState(() {
                _selectedDirection = direction;
                _selectedQuestionIndex = 0;
                _isCustomFocusSelected = false;
                _questionsErrorText = null;
              });
            },
            onCustomFocusSelected: () {
              setState(() {
                _isCustomFocusSelected = true;
                _selectedQuestionIndex = 0;
                _questionsErrorText = null;
              });
            },
            onQuestionSelected: (int index) {
              setState(() => _selectedQuestionIndex = index);
            },
            onCustomFocusRequested: () => _showCustomFocusDialog(result.card!),
            onRegenerateDirections: () => _regenerateDirections(result.card!),
            onAnswerChanged: (_) {
              if (_answerErrorText != null) {
                setState(() => _answerErrorText = null);
              }
            },
            onStart: (String firstMessage) =>
                _startFreeChat(result.card!, firstMessage: firstMessage),
            onVoiceInput: () => _toggleVoiceInput(result.card!),
            onCancelVoiceInput: _voiceInput.isRecordingActive
                ? _cancelVoiceInput
                : null,
          );
        },
      ),
    );
  }

  void _prepareAnotherTopic(String topic) {
    setState(() {
      _topic = topic.trim();
      _recommendedTopicId = null;
      _showSummary = true;
      _selectedDirection = null;
      _selectedQuestionIndex = 0;
      _answerController.clear();
      _answerErrorText = null;
      _customFocusErrorText = null;
      _directionsErrorText = null;
      _questionsErrorText = null;
      _customFocusQuestions = null;
      _isCustomFocusSelected = false;
      _regeneratedDirections = null;
      _customFocusController.clear();
      _voiceInput = const _PrepVoiceInputState.idle();
    });
  }

  void _editTopic(BuildContext context) {
    context.go(
      Uri(
        path: AppRoute.topicInput,
        queryParameters: {'topic': _topic, 'accent': _ttsAccent},
      ).toString(),
    );
  }

  LearningLanguageContext? _preparedLanguage() {
    if (_recommendedTopicId case final String id) {
      return ref
          .read(recommendedTopicPrepControllerProvider(id))
          .value
          ?.language;
    }
    return ref.read(topicPrepControllerProvider(_topic)).value?.language;
  }

  Future<void> _startFreeChat(
    TopicPrepCard card, {
    required String firstMessage,
  }) async {
    if (_isRegeneratingQuestions) return;
    if (firstMessage.length < 2) {
      setState(
        () =>
            _answerErrorText = AppCopy.of(context).customRoleplayInputTooShort,
      );
      return;
    }

    final List<TopicPrepDirection> directions =
        _regeneratedDirections?.directions ?? card.directions;
    final TopicPrepDirection direction = _resolveSelectedDirection(directions);
    final CustomFocusQuestions? customFocus = _isCustomFocusSelected
        ? _customFocusQuestions
        : null;
    final List<String> questions =
        customFocus?.firstQuestions ?? direction.firstQuestions;
    final String? selectedQuestion =
        questions.isEmpty || _selectedQuestionIndex >= questions.length
        ? null
        : questions[_selectedQuestionIndex];
    final ConversationResponse? response = await ref
        .read(startConversationControllerProvider.notifier)
        .startFreeChat(
          ttsAccent:
              _preparedLanguage()?.targetLanguage == LearningLanguageCode.en
              ? _ttsAccent
              : 'us',
          firstMessage: firstMessage,
          searchContext: card.summary,
          topic: card.topic,
          conversationDirection: customFocus == null
              ? direction.direction.value
              : null,
          selectedQuestion: selectedQuestion,
          customFocus: customFocus?.customFocus,
        );
    if (!mounted || response == null) {
      return;
    }
    openStartedConversation(context, response.conversationId);
  }

  Future<void> _startFreeChatWithAudio(
    TopicPrepCard card,
    ConversationAudioFile audioFile,
  ) async {
    final List<TopicPrepDirection> directions =
        _regeneratedDirections?.directions ?? card.directions;
    final TopicPrepDirection direction = _resolveSelectedDirection(directions);
    final CustomFocusQuestions? customFocus = _isCustomFocusSelected
        ? _customFocusQuestions
        : null;
    final List<String> questions =
        customFocus?.firstQuestions ?? direction.firstQuestions;
    final String? selectedQuestion =
        questions.isEmpty || _selectedQuestionIndex >= questions.length
        ? null
        : questions[_selectedQuestionIndex];
    final ConversationResponse? response = await ref
        .read(startConversationControllerProvider.notifier)
        .startFreeChatWithAudio(
          ttsAccent:
              _preparedLanguage()?.targetLanguage == LearningLanguageCode.en
              ? _ttsAccent
              : 'us',
          audioFile: audioFile,
          searchContext: card.summary,
          topic: card.topic,
          conversationDirection: customFocus == null
              ? direction.direction.value
              : null,
          selectedQuestion: selectedQuestion,
          customFocus: customFocus?.customFocus,
        );
    if (!mounted || response == null) {
      return;
    }
    openStartedConversation(context, response.conversationId);
  }

  Future<void> _toggleVoiceInput(TopicPrepCard card) async {
    if (_voiceInput.phase == _PrepVoiceInputPhase.idle ||
        _voiceInput.phase == _PrepVoiceInputPhase.failed ||
        _voiceInput.phase == _PrepVoiceInputPhase.permissionDenied) {
      try {
        setState(() {
          _answerErrorText = null;
          _voiceInput = const _PrepVoiceInputState.starting();
        });
        await _recorder.start();
        if (!mounted) {
          return;
        }
        _startRecordingTimer();
        setState(() => _voiceInput = const _PrepVoiceInputState.recording());
      } on ConversationAudioException catch (error) {
        if (mounted) {
          _stopRecordingTimer();
          setState(
            () => _voiceInput =
                error.reason ==
                    ConversationAudioExceptionReason.permissionDenied
                ? const _PrepVoiceInputState.permissionDenied()
                : _PrepVoiceInputState.failed(error.reason),
          );
        }
      }
      return;
    }

    if (_voiceInput.phase != _PrepVoiceInputPhase.recording) {
      return;
    }

    try {
      final Duration recordingElapsed = _voiceInput.elapsed;
      _stopRecordingTimer();
      setState(() => _voiceInput = const _PrepVoiceInputState.stopping());
      final ConversationAudioFile audioFile = await _recorder.stop();
      if (!mounted) {
        return;
      }
      if (recordingElapsed < minimumVoiceRecordingDuration) {
        throw const ConversationAudioException(
          voiceNotRecognizedMessage,
          reason: ConversationAudioExceptionReason.emptyRecording,
        );
      }
      if (audioFile.bytes.isEmpty) {
        throw const ConversationAudioException(
          'Recording did not produce audio.',
          reason: ConversationAudioExceptionReason.emptyRecording,
        );
      }
      setState(() => _voiceInput = const _PrepVoiceInputState.sending());
      await _startFreeChatWithAudio(card, audioFile);
      if (mounted) {
        setState(() => _voiceInput = const _PrepVoiceInputState.idle());
      }
    } on ConversationAudioException catch (error) {
      if (mounted) {
        _stopRecordingTimer();
        setState(() => _voiceInput = _PrepVoiceInputState.failed(error.reason));
      }
    }
  }

  Future<void> _cancelVoiceInput() async {
    if (!_voiceInput.isRecordingActive) {
      return;
    }
    _stopRecordingTimer();
    try {
      await _recorder.cancel();
    } on Object {
      if (!mounted) {
        return;
      }
    }
    if (mounted) {
      setState(() => _voiceInput = const _PrepVoiceInputState.idle());
    }
  }

  void _startRecordingTimer() {
    _recordingTimer?.cancel();
    _recordingTimer = Timer.periodic(voiceRecordingTimerTick, (_) {
      if (!mounted) {
        return;
      }
      setState(() {
        _voiceInput = _voiceInput.copyWith(
          elapsed: _voiceInput.elapsed + voiceRecordingTimerTick,
        );
      });
    });
  }

  void _stopRecordingTimer() {
    _recordingTimer?.cancel();
    _recordingTimer = null;
  }

  String _formatElapsed(Duration elapsed) {
    final int minutes = elapsed.inMinutes;
    final int seconds = elapsed.inSeconds.remainder(60);
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }

  TopicPrepDirection _resolveSelectedDirection(
    List<TopicPrepDirection> directions,
  ) {
    final TopicPrepDirectionType preferred =
        _selectedDirection ?? TopicPrepDirectionType.casualChat;
    return directions.firstWhere(
      (TopicPrepDirection direction) => direction.direction == preferred,
      orElse: () => directions.first,
    );
  }

  Future<void> _showCustomFocusDialog(TopicPrepCard card) async {
    final AppCopy copy = AppCopy.of(context);
    final String previousText = _customFocusController.text;
    if (_customFocusErrorText != null) {
      setState(() => _customFocusErrorText = null);
    }
    final String? focus = await showDialog<String>(
      context: context,
      builder: (BuildContext dialogContext) {
        String? inputError;
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setDialogState) {
            void submit() {
              final String value = _customFocusController.text.trim();
              if (value.isEmpty) {
                setDialogState(() => inputError = copy.customFocusEmptyError);
                return;
              }
              Navigator.of(dialogContext).pop(value);
            }

            return AlertDialog(
              title: Text(copy.customFocusLabel),
              content: AppTextField(
                controller: _customFocusController,
                hintText: copy.customFocusPlaceholder,
                autofocus: true,
                maxLines: 1,
                textInputAction: TextInputAction.done,
                errorText: inputError,
                onChanged: (_) {
                  if (inputError != null) {
                    setDialogState(() => inputError = null);
                  }
                },
                onSubmitted: (_) => submit(),
                semanticLabel: copy.customFocusLabel,
              ),
              actions: <Widget>[
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: Text(copy.cancelLabel),
                ),
                FilledButton(
                  onPressed: submit,
                  child: Text(copy.customFocusSubmitLabel),
                ),
              ],
            );
          },
        );
      },
    );
    if (!mounted) return;
    if (focus == null) {
      _customFocusController.text = previousText;
      return;
    }
    await _prepareCustomFocusQuestions(card, focus);
  }

  Future<void> _prepareCustomFocusQuestions(
    TopicPrepCard card,
    String focus,
  ) async {
    setState(() {
      _isPreparingCustomFocus = true;
      _customFocusErrorText = null;
    });
    try {
      final TopicPrepRepository repository = ref.read(
        topicPrepRepositoryProvider,
      );
      if (repository is! TopicPrepCustomFocusRepository) {
        throw StateError('Custom focus is unavailable for this repository.');
      }
      final CustomFocusQuestions result =
          await (repository as TopicPrepCustomFocusRepository)
              .prepareCustomFocusQuestions(
                topic: card.topic,
                customFocus: focus,
              );
      if (!mounted) return;
      setState(() {
        if (result.ready) {
          _customFocusQuestions = result;
          _isCustomFocusSelected = true;
          _selectedQuestionIndex = 0;
          _questionsErrorText = null;
        }
        _customFocusErrorText = result.ready
            ? null
            : result.retryGuidance ??
                  AppCopy.of(context).customFocusQuestionsFailed;
      });
    } on Object {
      if (mounted) {
        setState(
          () => _customFocusErrorText = AppCopy.of(
            context,
          ).customFocusQuestionsFailed,
        );
      }
    } finally {
      if (mounted) setState(() => _isPreparingCustomFocus = false);
    }
  }

  Future<void> _regenerateQuestions(TopicPrepCard card) async {
    if (_isRegeneratingQuestions ||
        _isRegeneratingDirections ||
        _isPreparingCustomFocus ||
        _voiceInput.isBusy ||
        _voiceInput.isRecordingActive ||
        ref.read(startConversationControllerProvider).isStarting) {
      return;
    }
    final current = _regeneratedDirections?.directions ?? card.directions;
    final direction = _resolveSelectedDirection(current);
    final custom = _isCustomFocusSelected ? _customFocusQuestions : null;
    setState(() {
      _isRegeneratingQuestions = true;
      _questionsErrorText = null;
    });
    try {
      final repository = ref.read(topicPrepRepositoryProvider);
      if (repository is! TopicPrepQuestionsRepository) {
        throw StateError('Question regeneration is unavailable.');
      }
      final result = await (repository as TopicPrepQuestionsRepository)
          .regenerateQuestions(
            topic: card.topic,
            focus:
                custom?.customFocus ??
                '${direction.direction.value}: ${direction.title}: ${direction.description}',
            summary: card.summary,
            previousQuestions:
                custom?.firstQuestions ?? direction.firstQuestions,
          );
      if (!mounted) return;
      setState(() {
        if (custom != null) {
          _customFocusQuestions = CustomFocusQuestions(
            ready: true,
            customFocus: custom.customFocus,
            firstQuestions: result.firstQuestions,
            firstQuestionTranslations: result.firstQuestionTranslations,
          );
        } else {
          _regeneratedDirections = TopicPrepDirections([
            for (final option in current)
              if (option.direction == direction.direction)
                TopicPrepDirection(
                  direction: option.direction,
                  title: option.title,
                  description: option.description,
                  firstQuestions: result.firstQuestions,
                  firstQuestionTranslations: result.firstQuestionTranslations,
                )
              else
                option,
          ]);
        }
        _selectedQuestionIndex = 0;
      });
    } on Object {
      if (mounted) {
        setState(
          () => _questionsErrorText = AppCopy.of(
            context,
          ).regenerateQuestionsFailed,
        );
      }
    } finally {
      if (mounted) setState(() => _isRegeneratingQuestions = false);
    }
  }

  Future<void> _regenerateDirections(TopicPrepCard card) async {
    if (_isRegeneratingDirections) return;
    final List<TopicPrepDirection> current =
        _regeneratedDirections?.directions ?? card.directions;
    setState(() {
      _isRegeneratingDirections = true;
      _directionsErrorText = null;
    });
    try {
      final TopicPrepRepository repository = ref.read(
        topicPrepRepositoryProvider,
      );
      if (repository is! TopicPrepCustomFocusRepository) {
        throw StateError(
          'Direction regeneration is unavailable for this repository.',
        );
      }
      final TopicPrepDirections result =
          await (repository as TopicPrepCustomFocusRepository)
              .regenerateDirections(
                topic: card.topic,
                previousDirections: current
                    .map(
                      (TopicPrepDirection item) =>
                          '${item.title}: ${item.description}',
                    )
                    .toList(),
              );
      if (!mounted) return;
      setState(() {
        _regeneratedDirections = result;
        _selectedDirection = null;
        _selectedQuestionIndex = 0;
        _isCustomFocusSelected = false;
        _questionsErrorText = null;
      });
    } on Object {
      if (mounted) {
        setState(
          () => _directionsErrorText = AppCopy.of(
            context,
          ).regenerateDirectionsFailed,
        );
      }
    } finally {
      if (mounted) setState(() => _isRegeneratingDirections = false);
    }
  }
}

class _LoadingTopicPrepView extends StatelessWidget {
  const _LoadingTopicPrepView({
    required this.topic,
    required this.summary,
    required this.showSummary,
  });

  final String topic;
  final String? summary;
  final bool showSummary;

  @override
  Widget build(BuildContext context) {
    final AppCopy copy = AppCopy.of(context);
    return ListView(
      children: <Widget>[
        const SizedBox(height: AppSpacing.lg),
        Text(topic, style: AppTypography.headlineLg),
        if (showSummary) ...<Widget>[
          const SizedBox(height: AppSpacing.lg),
          AppColorBlockCard(
            color: AppPalette.blockCream,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                AppSectionLabel(copy.summaryLabel),
                SizedBox(
                  height: summary == null ? AppSpacing.xs : AppSpacing.md,
                ),
                if (summary == null)
                  Center(
                    child: TomatoBiteLoader(
                      semanticLabel:
                          '${copy.summaryLabel}, ${copy.defaultLoadingLabel}',
                    ),
                  )
                else
                  Text(summary!, style: AppTypography.body),
              ],
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.xl),
        AppSectionLabel(copy.chooseDirectionLabel),
        const SizedBox(height: AppSpacing.md),
        TomatoBiteLoader(
          semanticLabel:
              '${copy.chooseDirectionLabel}, ${copy.defaultLoadingLabel}',
        ),
        const SizedBox(height: AppSpacing.xl),
        AppSectionLabel(copy.pickFirstQuestionLabel),
        const SizedBox(height: AppSpacing.md),
        TomatoBiteLoader(
          semanticLabel:
              '${copy.pickFirstQuestionLabel}, ${copy.defaultLoadingLabel}',
        ),
      ],
    );
  }
}

class _ReadyTopicPrepView extends StatelessWidget {
  const _ReadyTopicPrepView({
    required this.showSummary,
    required this.card,
    required this.directions,
    required this.language,
    required this.answerController,
    required this.selectedQuestionIndex,
    required this.isCustomFocusSelected,
    required this.onDirectionSelected,
    required this.onCustomFocusSelected,
    required this.onQuestionSelected,
    required this.onCustomFocusRequested,
    required this.onRegenerateDirections,
    required this.onRegenerateQuestions,
    required this.onAnswerChanged,
    required this.onStart,
    required this.onVoiceInput,
    this.selectedDirection,
    this.answerErrorText,
    this.customFocusErrorText,
    this.directionsErrorText,
    this.questionsErrorText,
    this.customFocusQuestions,
    this.startErrorText,
    this.voiceErrorText,
    this.recordingElapsedText,
    this.voiceStatusLabel,
    this.onCancelVoiceInput,
    this.isStarting = false,
    this.isPreparingCustomFocus = false,
    this.isRegeneratingDirections = false,
    this.isRegeneratingQuestions = false,
    this.isRecording = false,
    this.isVoiceBusy = false,
  });

  final bool showSummary;
  final TopicPrepCard card;
  final List<TopicPrepDirection> directions;
  final LearningLanguageContext language;
  final TextEditingController answerController;
  final TopicPrepDirectionType? selectedDirection;
  final int selectedQuestionIndex;
  final String? answerErrorText;
  final String? customFocusErrorText;
  final String? directionsErrorText;
  final String? questionsErrorText;
  final CustomFocusQuestions? customFocusQuestions;
  final bool isCustomFocusSelected;
  final String? startErrorText;
  final String? voiceErrorText;
  final String? recordingElapsedText;
  final String? voiceStatusLabel;
  final bool isStarting;
  final bool isPreparingCustomFocus;
  final bool isRegeneratingDirections;
  final bool isRegeneratingQuestions;
  final bool isRecording;
  final bool isVoiceBusy;
  final ValueChanged<TopicPrepDirectionType> onDirectionSelected;
  final VoidCallback onCustomFocusSelected;
  final ValueChanged<int> onQuestionSelected;
  final VoidCallback onCustomFocusRequested;
  final VoidCallback onRegenerateDirections;
  final VoidCallback onRegenerateQuestions;
  final ValueChanged<String> onAnswerChanged;
  final ValueChanged<String> onStart;
  final VoidCallback onVoiceInput;
  final VoidCallback? onCancelVoiceInput;

  @override
  Widget build(BuildContext context) {
    final AppCopy copy = AppCopy.of(context);
    final TopicPrepDirection direction = _selectedDirection;
    final CustomFocusQuestions? selectedCustomFocus = isCustomFocusSelected
        ? customFocusQuestions
        : null;
    final List<String> questions =
        selectedCustomFocus?.firstQuestions ?? direction.firstQuestions;
    final List<String> translations =
        selectedCustomFocus?.firstQuestionTranslations ??
        direction.firstQuestionTranslations;
    final String localeCode = Localizations.localeOf(context).languageCode;

    return ListView(
      children: <Widget>[
        const SizedBox(height: AppSpacing.lg),
        Text(card.topic, style: AppTypography.headlineLg),
        if (showSummary) ...<Widget>[
          const SizedBox(height: AppSpacing.lg),
          AppColorBlockCard(
            color: AppPalette.blockCream,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                AppSectionLabel(copy.summaryLabel),
                const SizedBox(height: AppSpacing.md),
                Text(card.summary, style: AppTypography.body),
              ],
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.xl),
        Row(
          key: const ValueKey('topic-directions-heading'),
          children: <Widget>[
            Flexible(child: AppSectionLabel(copy.chooseDirectionLabel)),
            IconButton(
              key: const ValueKey('regenerate-directions'),
              style: IconButton.styleFrom(
                backgroundColor: Colors.transparent,
                disabledBackgroundColor: Colors.transparent,
                overlayColor: Colors.transparent,
              ),
              tooltip: isRegeneratingDirections
                  ? copy.preparingDirections
                  : copy.regenerateDirectionsLabel,
              onPressed: isRegeneratingDirections || isRegeneratingQuestions
                  ? null
                  : onRegenerateDirections,
              icon: isRegeneratingDirections
                  ? const AppLoadingIndicator(width: 44)
                  : Image.asset(
                      'assets/images/topic_prep/refresh_directions.png',
                      width: 14,
                      height: 14,
                    ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          key: const ValueKey('topic-directions-options'),
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: <Widget>[
            for (final TopicPrepDirection option in directions)
              AppSelectionChip(
                label: option.title,
                selected:
                    !isCustomFocusSelected &&
                    option.direction == direction.direction,
                onSelected: isRegeneratingQuestions
                    ? null
                    : (bool selected) {
                        if (selected) {
                          onDirectionSelected(option.direction);
                        }
                      },
              ),
            AppSelectionChip(
              key: const ValueKey('custom-focus-open'),
              label: isPreparingCustomFocus
                  ? copy.preparingCustomQuestions
                  : copy.directInputLabel,
              selected: false,
              onSelected: isPreparingCustomFocus || isRegeneratingQuestions
                  ? null
                  : (_) => onCustomFocusRequested(),
            ),
            if (customFocusQuestions != null)
              AppSelectionChip(
                key: const ValueKey('custom-focus-direction'),
                label: customFocusQuestions!.customFocus,
                uppercaseLabel: false,
                selected: isCustomFocusSelected,
                onSelected: isRegeneratingQuestions
                    ? null
                    : (bool selected) {
                        if (selected) onCustomFocusSelected();
                      },
              ),
          ],
        ),
        if (directionsErrorText != null) ...<Widget>[
          const SizedBox(height: AppSpacing.sm),
          Text(
            directionsErrorText!,
            style: AppTypography.bodySm.copyWith(
              color: Theme.of(context).colorScheme.error,
            ),
          ),
        ],
        if (customFocusErrorText != null) ...<Widget>[
          const SizedBox(height: AppSpacing.sm),
          Text(
            customFocusErrorText!,
            style: AppTypography.bodySm.copyWith(
              color: Theme.of(context).colorScheme.error,
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.xl),
        Row(
          children: <Widget>[
            Flexible(child: AppSectionLabel(copy.pickFirstQuestionLabel)),
            IconButton(
              key: const ValueKey('regenerate-questions'),
              style: IconButton.styleFrom(
                backgroundColor: Colors.transparent,
                disabledBackgroundColor: Colors.transparent,
                overlayColor: Colors.transparent,
              ),
              tooltip: isRegeneratingQuestions
                  ? copy.preparingCustomQuestions
                  : copy.regenerateQuestionsLabel,
              onPressed:
                  isRegeneratingQuestions ||
                      isRegeneratingDirections ||
                      isPreparingCustomFocus ||
                      isStarting ||
                      isVoiceBusy ||
                      isRecording
                  ? null
                  : onRegenerateQuestions,
              icon: Image.asset(
                'assets/images/topic_prep/refresh_directions.png',
                width: 14,
                height: 14,
              ),
            ),
          ],
        ),
        if (questionsErrorText != null) ...<Widget>[
          const SizedBox(height: AppSpacing.sm),
          Text(
            questionsErrorText!,
            style: AppTypography.bodySm.copyWith(
              color: Theme.of(context).colorScheme.error,
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.md),
        Stack(
          key: const ValueKey('first-question-cards'),
          alignment: Alignment.center,
          children: <Widget>[
            Visibility(
              visible: !isRegeneratingQuestions,
              maintainState: true,
              maintainAnimation: true,
              maintainSize: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  for (
                    int index = 0;
                    index < questions.length;
                    index++
                  ) ...<Widget>[
                    AppSelectionCard(
                      title: questions[index],
                      description: index < translations.length
                          ? translations[index]
                          : null,
                      descriptionStyle: AppTypography.caption,
                      selected: selectedQuestionIndex == index,
                      onTap: isRegeneratingQuestions
                          ? null
                          : () => onQuestionSelected(index),
                      semanticLabel: copy.firstQuestionSemanticLabel(
                        index + 1,
                        questions[index],
                        index < translations.length
                            ? translations[index]
                            : null,
                      ),
                    ),
                    if (index != questions.length - 1)
                      const SizedBox(height: AppSpacing.sm),
                  ],
                ],
              ),
            ),
            if (isRegeneratingQuestions)
              TomatoBiteLoader(semanticLabel: copy.preparingCustomQuestions),
          ],
        ),
        const SizedBox(height: AppSpacing.xl),
        AppSectionLabel(copy.answerToBeginLabel),
        const SizedBox(height: AppSpacing.md),
        ChatComposer(
          controller: answerController,
          hintText: language.firstAnswerHint(localeCode),
          enabled: !isStarting && !isRegeneratingQuestions,
          isSending: isStarting,
          isRecording: isRecording,
          isVoiceBusy: isVoiceBusy,
          recordingElapsedText: recordingElapsedText,
          voiceStatusLabel: voiceStatusLabel,
          onSend: onStart,
          onVoiceInput: onVoiceInput,
          onCancelVoiceInput: onCancelVoiceInput,
          semanticLabel: language.firstAnswerSemanticLabel(localeCode),
          onChanged: onAnswerChanged,
        ),
        if (answerErrorText != null ||
            startErrorText != null ||
            voiceErrorText != null) ...<Widget>[
          const SizedBox(height: AppSpacing.sm),
          Text(
            answerErrorText ?? startErrorText ?? voiceErrorText!,
            style: AppTypography.bodySm.copyWith(
              color: Theme.of(context).colorScheme.error,
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.xl),
      ],
    );
  }

  TopicPrepDirection get _selectedDirection {
    final TopicPrepDirectionType preferred =
        selectedDirection ?? TopicPrepDirectionType.casualChat;
    return directions.firstWhere(
      (TopicPrepDirection direction) => direction.direction == preferred,
      orElse: () => directions.first,
    );
  }
}

enum _PrepVoiceInputPhase {
  idle,
  starting,
  recording,
  stopping,
  sending,
  failed,
  permissionDenied,
}

class _PrepVoiceInputState {
  const _PrepVoiceInputState._({
    required this.phase,
    this.elapsed = Duration.zero,
    this.failureReason,
  });

  const _PrepVoiceInputState.idle() : this._(phase: _PrepVoiceInputPhase.idle);

  const _PrepVoiceInputState.starting()
    : this._(phase: _PrepVoiceInputPhase.starting);

  const _PrepVoiceInputState.recording({Duration elapsed = Duration.zero})
    : this._(phase: _PrepVoiceInputPhase.recording, elapsed: elapsed);

  const _PrepVoiceInputState.stopping()
    : this._(phase: _PrepVoiceInputPhase.stopping);

  const _PrepVoiceInputState.sending()
    : this._(phase: _PrepVoiceInputPhase.sending);

  const _PrepVoiceInputState.failed(ConversationAudioExceptionReason reason)
    : this._(phase: _PrepVoiceInputPhase.failed, failureReason: reason);

  const _PrepVoiceInputState.permissionDenied()
    : this._(
        phase: _PrepVoiceInputPhase.permissionDenied,
        failureReason: ConversationAudioExceptionReason.permissionDenied,
      );

  final _PrepVoiceInputPhase phase;
  final Duration elapsed;
  final ConversationAudioExceptionReason? failureReason;

  bool get isBusy =>
      phase == _PrepVoiceInputPhase.starting ||
      phase == _PrepVoiceInputPhase.stopping ||
      phase == _PrepVoiceInputPhase.sending;

  bool get isRecordingActive =>
      phase == _PrepVoiceInputPhase.recording ||
      phase == _PrepVoiceInputPhase.starting ||
      phase == _PrepVoiceInputPhase.stopping;

  String? statusLabel(AppCopy copy) => switch (phase) {
    _PrepVoiceInputPhase.starting => copy.voiceStatus('starting'),
    _PrepVoiceInputPhase.stopping => copy.voiceStatus('stopping'),
    _PrepVoiceInputPhase.sending => copy.voiceStatus('startingConversation'),
    _ => null,
  };

  _PrepVoiceInputState copyWith({Duration? elapsed}) {
    return _PrepVoiceInputState._(
      phase: phase,
      elapsed: elapsed ?? this.elapsed,
      failureReason: failureReason,
    );
  }
}

class _LowQualityTopicPrepView extends StatelessWidget {
  const _LowQualityTopicPrepView({
    required this.result,
    required this.onEditTopic,
    required this.onRetry,
    required this.onExampleTopicSelected,
  });

  final TopicPrepResult result;
  final VoidCallback onEditTopic;
  final VoidCallback onRetry;
  final ValueChanged<String> onExampleTopicSelected;

  @override
  Widget build(BuildContext context) {
    final String message =
        result.retryGuidance ??
        result.quality.retrySuggestion ??
        _TopicPrepFallbackCopy.forLanguage(
          result.language.feedbackLanguage,
        ).message;
    final _TopicPrepFallbackCopy copy = _TopicPrepFallbackCopy.forLanguage(
      result.language.feedbackLanguage,
    );
    final bool retrySameTopic = const <String>{
      'SEARCH_FAILED',
      'CARD_GENERATION_FAILED',
      'CARD_INCOMPLETE',
    }.contains(result.failureReason);
    final String retryLabel = switch (result.language.feedbackLanguage) {
      LearningLanguageCode.ko => '다시 시도',
      LearningLanguageCode.zh => '重试',
      LearningLanguageCode.en => 'Try again',
    };

    return ListView(
      children: <Widget>[
        const SizedBox(height: AppSpacing.xl),
        TopicRetryCard(
          title: result.failureReason != null
              ? AppCopy.of(context).topicPrepFailedTitle
              : copy.title,
          message: message,
          editTopicLabel: retrySameTopic ? retryLabel : copy.editTopicLabel,
          tryAnotherIdeaLabel: copy.tryAnotherIdeaLabel,
          onEditTopic: retrySameTopic ? onRetry : onEditTopic,
          onTryAnotherIdea: result.exampleTopics.isEmpty
              ? onEditTopic
              : () => onExampleTopicSelected(result.exampleTopics.first),
        ),
        if (result.exampleTopics.isNotEmpty) ...<Widget>[
          const SizedBox(height: AppSpacing.xl),
          AppSectionLabel(AppCopy.of(context).tryOneOfTheseLabel),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: <Widget>[
              for (final String topic in result.exampleTopics)
                ActionChip(
                  label: Text(topic),
                  onPressed: () => onExampleTopicSelected(topic),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _TopicPrepFallbackCopy {
  const _TopicPrepFallbackCopy({
    required this.title,
    required this.message,
    required this.editTopicLabel,
    required this.tryAnotherIdeaLabel,
  });

  final String title;
  final String message;
  final String editTopicLabel;
  final String tryAnotherIdeaLabel;

  static _TopicPrepFallbackCopy forLanguage(
    LearningLanguageCode feedbackLanguage,
  ) {
    return switch (feedbackLanguage) {
      LearningLanguageCode.ko => const _TopicPrepFallbackCopy(
        title: '주제를 조금 더 구체화해요',
        message: '사람, 장소, 사건, 날짜 중 하나를 넣어 다시 시도해보세요.',
        editTopicLabel: '주제 수정',
        tryAnotherIdeaLabel: '다른 예시로 시도',
      ),
      LearningLanguageCode.zh => const _TopicPrepFallbackCopy(
        title: '请把话题再具体一点',
        message: '加入人物、地点、事件或日期后再试。',
        editTopicLabel: '修改话题',
        tryAnotherIdeaLabel: '试试其他示例',
      ),
      LearningLanguageCode.en => const _TopicPrepFallbackCopy(
        title: 'We need a clearer topic',
        message:
            'Try a more specific topic with a person, place, event, or date.',
        editTopicLabel: 'Edit topic',
        tryAnotherIdeaLabel: 'Try another idea',
      ),
    };
  }
}
