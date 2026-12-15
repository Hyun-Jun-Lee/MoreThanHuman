import 'package:curitalk/features/billing/store_purchase_service.dart';
import 'dart:async';
import 'package:curitalk/core/notifications/badge_sync_controller.dart';

import 'package:curitalk/app/router/app_router.dart';
import 'package:curitalk/app/theme/tokens/tokens.dart';
import 'package:curitalk/core/copy/copy.dart';
import 'package:curitalk/core/widgets/widgets.dart';
import 'package:curitalk/features/conversation/application/conversation_audio_services.dart';
import 'package:curitalk/features/conversation/application/conversation_controller.dart';
import 'package:curitalk/features/conversation/application/start_conversation_controller.dart';
import 'package:curitalk/features/conversation/data/conversation_access_repository.dart';
import 'package:curitalk/features/conversation/domain/conversation_models.dart';
import 'package:curitalk/features/conversation/domain/conversation_repository.dart';
import 'package:curitalk/features/conversation/presentation/widgets/widgets.dart';
import 'package:curitalk/features/conversation/presentation/widgets/conversation_app_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

class ConversationScreen extends ConsumerStatefulWidget {
  const ConversationScreen({required this.conversationId, super.key});

  final String conversationId;

  @override
  ConsumerState<ConversationScreen> createState() => _ConversationScreenState();
}

class _ConversationScreenState extends ConsumerState<ConversationScreen>
    with WidgetsBindingObserver {
  late final TextEditingController _composerController;
  late final ConversationAudioRecorder _recorder;
  late final StartConversationController _startController;
  late final StartStreamPreviewController _startPreviewController;
  ConversationController? _conversationController;
  Timer? _recordingTimer;
  Timer? _recoveryTimer;
  _VoiceInputState _voiceInput = const _VoiceInputState.idle();
  bool _recordingInterrupted = false;
  bool _cancellingVoice = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_conversationController?.recoverUncertainTurn());
    });
    _composerController = TextEditingController();
    _recorder = ref.read(conversationAudioRecorderProvider);
    _startController = ref.read(startConversationControllerProvider.notifier);
    _startPreviewController = ref.read(
      startStreamPreviewProvider(widget.conversationId).notifier,
    );
    _recoveryTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
      final lifecycle = WidgetsBinding.instance.lifecycleState;
      if (lifecycle != null && lifecycle != AppLifecycleState.resumed) return;
      final preview = ref.read(
        startStreamPreviewProvider(widget.conversationId),
      );
      if (preview?.isActive == true) return;
      unawaited(_conversationController?.recoverUncertainTurn());
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _recoveryTimer?.cancel();
    _recordingTimer?.cancel();
    if (_voiceInput.isRecordingActive) {
      unawaited(_recorder.cancel());
    }
    unawaited(_startController.cancelSuggestedStreamFor(widget.conversationId));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _startPreviewController.clear();
    });
    if (_conversationController case final controller?) {
      unawaited(controller.cancelActiveStream());
    }
    _composerController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed &&
        _voiceInput.phase == _VoiceInputPhase.recording) {
      _recordingInterrupted = true;
      unawaited(_cancelVoiceInput());
    }
    if (state == AppLifecycleState.resumed && mounted) {
      unawaited(_conversationController?.recoverUncertainTurn());
      if (_recordingInterrupted) {
        _recordingInterrupted = false;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppCopy.of(context).recordingInterrupted)),
        );
      }
      setState(() {});
    }
  }

  void _scheduleRead(StartStreamPreview? preview, bool locked) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          locked ||
          (WidgetsBinding.instance.lifecycleState != null &&
              WidgetsBinding.instance.lifecycleState !=
                  AppLifecycleState.resumed) ||
          ModalRoute.of(context)?.isCurrent != true) {
        return;
      }
      if (preview != null && !preview.isTextFullyDisplayed) return;
      final ids =
          _conversationController?.publishedReplyIds.toList() ?? <String>[];
      final manager = ref.read(badgeSyncControllerProvider);
      for (var offset = 0; offset < ids.length; offset += 100) {
        unawaited(
          manager.markRead(widget.conversationId, ids.skip(offset).take(100)),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<ConversationState> conversation = ref.watch(
      conversationControllerProvider(widget.conversationId),
    );
    _conversationController = ref.read(
      conversationControllerProvider(widget.conversationId).notifier,
    );
    final AppCopy copy = AppCopy.of(context);
    final StartStreamPreview? startPreview = ref.watch(
      startStreamPreviewProvider(widget.conversationId),
    );
    if (startPreview?.isTextFullyDisplayed == true &&
        conversation.value?.messages.any(
              (message) =>
                  message.role == ConversationMessageRole.assistant &&
                  message.content == startPreview!.fullAssistantText,
            ) ==
            true) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _startPreviewController.clear();
      });
    }
    final bool isSending =
        conversation.value?.isSending == true || startPreview?.isActive == true;
    final bool suggestedAudioFailed = ref.watch(
      suggestedAudioFailureProvider(widget.conversationId),
    );
    final access = ref
        .watch(conversationTurnAccessProvider(widget.conversationId))
        .value;
    final bool turnLimitReached = access?.canSend == false;
    _scheduleRead(startPreview, access?.locked == true);

    final headerHeight = MediaQuery.paddingOf(context).top + kToolbarHeight;
    final messageArea = conversation.when(
      loading: () => startPreview == null
          ? AppAsyncStateView.loading(message: copy.loadingMessages)
          : _ConversationMessageList(
              key: ValueKey(widget.conversationId),
              headerHeight: headerHeight,
              conversationId: widget.conversationId,
              state: _withStartPreview(
                const ConversationState.empty(),
                startPreview,
              ),
              voiceFailureReason: null,
              canLoadOlder: false,
              turnLimitReached: false,
              locked: false,
              limitAction: 'buy_turns',
              suggestedAudioFailed: false,
            ),
      error: (_, _) => AppAsyncStateView.error(
        title: copy.loadConversationFailedTitle,
        message: copy.connectionRetryMessage,
        onRetry: () => ref
            .read(
              conversationControllerProvider(widget.conversationId).notifier,
            )
            .reload(),
      ),
      data: (ConversationState state) => _ConversationMessageList(
        key: ValueKey(widget.conversationId),
        headerHeight: headerHeight,
        conversationId: widget.conversationId,
        state: _withStartPreview(state, startPreview),
        voiceFailureReason: _voiceInput.failureReason,
        canLoadOlder: !_voiceInput.isRecordingActive && !_voiceInput.isBusy,
        turnLimitReached: turnLimitReached,
        locked: access?.locked == true,
        limitAction: access?.limitAction ?? 'buy_turns',
        suggestedAudioFailed: suggestedAudioFailed,
      ),
    );

    return AppScaffold(
      backgroundColor: AppPalette.blockLimeSoft,
      extendBodyBehindAppBar: true,
      safeAreaTop: false,
      appBar: ConversationAppBar(onBack: _goBack),
      padding: EdgeInsets.zero,
      safeAreaBottom: false,
      body: Column(
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.screenPadding,
              ),
              child: messageArea,
            ),
          ),
          AppBottomActionBar(
            backgroundColor: AppPalette.blockLimeSoft,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (turnLimitReached &&
                    access?.limitAction == 'buy_turns' &&
                    access?.locked != true &&
                    conversation.hasValue) ...[
                  AppColorBlockCard(
                    color: AppPalette.blockCream,
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          copy.conversationCreditsEmptyTitle,
                          style: AppTypography.bodySm.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          copy.conversationCreditsEmptyDescription,
                          style: AppTypography.bodySm,
                        ),
                        if (supportsStorePurchases) ...[
                          const SizedBox(height: AppSpacing.md),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton(
                              onPressed: () => context.push(
                                '${AppRoute.paywall}?purpose=buy_turns',
                              ),
                              child: Text(
                                copy.conversationCreditsRechargeAction,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                ],
                ChatComposer(
                  controller: _composerController,
                  enabled:
                      conversation.hasValue &&
                      conversation.value?.isLoadingOlder != true &&
                      conversation.value?.failedTurnId == null &&
                      conversation.value?.pendingTurnId == null &&
                      conversation.value?.pendingRequestId == null &&
                      startPreview?.isActive != true &&
                      !turnLimitReached,
                  isSending: isSending,
                  isRecording: _voiceInput.phase == _VoiceInputPhase.recording,
                  isVoiceBusy: _voiceInput.isBusy,
                  recordingElapsedText:
                      _voiceInput.phase == _VoiceInputPhase.recording
                      ? _formatElapsed(_voiceInput.elapsed)
                      : null,
                  voiceStatusLabel: _voiceInput.statusLabel(copy),
                  onSend: _sendMessage,
                  onVoiceInput: _toggleVoiceInput,
                  onCancelVoiceInput: _voiceInput.isRecordingActive
                      ? _cancelVoiceInput
                      : null,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  ConversationState _withStartPreview(
    ConversationState state,
    StartStreamPreview? preview,
  ) {
    if (preview == null) return state;
    final messages = <ConversationMessage>[...state.messages];
    if (preview.userText != null &&
        !messages.any((message) => message.id == preview.userMessageId)) {
      messages.add(
        ConversationMessage(
          id: preview.userMessageId ?? 'start-user',
          conversationId: widget.conversationId,
          role: ConversationMessageRole.user,
          content: preview.userText!,
          createdAt: DateTime.now(),
          isLocalPending: true,
        ),
      );
    }
    messages.removeWhere(
      (message) => message.role == ConversationMessageRole.assistant,
    );
    if (preview.assistantText.isNotEmpty) {
      messages.add(
        ConversationMessage(
          id: 'start-assistant',
          conversationId: widget.conversationId,
          role: ConversationMessageRole.assistant,
          content: preview.assistantText,
          createdAt: DateTime.now(),
          isLocalPending: preview.isActive,
        ),
      );
    }
    return state.copyWith(
      messages: messages,
      isSending: preview.isActive || state.isSending,
      revealingAssistantId: preview.assistantText.isNotEmpty
          ? 'start-assistant'
          : null,
      minVisibleAssistantChars: preview.minVisibleAssistantChars,
    );
  }

  void _sendMessage(String message) {
    _composerController.clear();
    final controller = ref.read(
      conversationControllerProvider(widget.conversationId).notifier,
    );
    unawaited(() async {
      await _startController.cancelSuggestedStreamFor(widget.conversationId);
      if (!mounted) return;
      await controller.send(message);
      if (!mounted || _composerController.text.isNotEmpty) return;
      final current = ref
          .read(conversationControllerProvider(widget.conversationId))
          .value;
      if (current?.unconfirmedText == message) {
        _composerController.text = message;
      }
    }());
  }

  Future<void> _toggleVoiceInput() async {
    final ConversationController controller = ref.read(
      conversationControllerProvider(widget.conversationId).notifier,
    );
    if (_voiceInput.phase == _VoiceInputPhase.idle ||
        _voiceInput.phase == _VoiceInputPhase.failed ||
        _voiceInput.phase == _VoiceInputPhase.permissionDenied) {
      try {
        await _startController.cancelSuggestedStreamFor(widget.conversationId);
        if (!mounted) return;
        setState(() => _voiceInput = const _VoiceInputState.starting());
        await _recorder.start();
        if (!mounted) {
          await _recorder.cancel();
          return;
        }
        final lifecycle = WidgetsBinding.instance.lifecycleState;
        if (lifecycle != null && lifecycle != AppLifecycleState.resumed) {
          _recordingInterrupted = true;
          await _cancelVoiceInput();
          return;
        }
        _startRecordingTimer();
        setState(() {
          _voiceInput = const _VoiceInputState.recording();
        });
      } on ConversationAudioException catch (error) {
        if (mounted) {
          _stopRecordingTimer();
          setState(
            () => _voiceInput =
                error.reason ==
                    ConversationAudioExceptionReason.permissionDenied
                ? _VoiceInputState.permissionDenied(error.reason)
                : _VoiceInputState.failed(error.reason),
          );
        }
      }
      return;
    }

    if (_voiceInput.phase != _VoiceInputPhase.recording) {
      return;
    }

    try {
      final Duration recordingElapsed = _voiceInput.elapsed;
      _stopRecordingTimer();
      setState(() => _voiceInput = const _VoiceInputState.stopping());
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
      setState(() => _voiceInput = const _VoiceInputState.sending());
      await controller.sendAudio(audioFile);
      if (mounted) {
        setState(() => _voiceInput = const _VoiceInputState.idle());
      }
    } on ConversationAudioException catch (error) {
      if (mounted) {
        _stopRecordingTimer();
        setState(() {
          _voiceInput = _VoiceInputState.failed(error.reason);
        });
      }
    }
  }

  Future<void> _cancelVoiceInput() async {
    if (!_voiceInput.isRecordingActive || _cancellingVoice) {
      return;
    }
    _cancellingVoice = true;
    _stopRecordingTimer();
    setState(() => _voiceInput = const _VoiceInputState.stopping());
    try {
      await _recorder.cancel();
    } on Object {
      // The user intent is still to leave the recording state.
    }
    if (mounted) {
      setState(() => _voiceInput = const _VoiceInputState.idle());
    }
    _cancellingVoice = false;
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

  void _goBack() {
    final NavigatorState navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.pop();
      return;
    }
    context.go(AppRoute.home);
  }
}

enum _VoiceInputPhase {
  idle,
  starting,
  recording,
  stopping,
  sending,
  failed,
  permissionDenied,
}

class _VoiceInputState {
  const _VoiceInputState._({
    required this.phase,
    this.elapsed = Duration.zero,
    this.failureReason,
  });

  const _VoiceInputState.idle() : this._(phase: _VoiceInputPhase.idle);

  const _VoiceInputState.starting() : this._(phase: _VoiceInputPhase.starting);

  const _VoiceInputState.recording({Duration elapsed = Duration.zero})
    : this._(phase: _VoiceInputPhase.recording, elapsed: elapsed);

  const _VoiceInputState.stopping() : this._(phase: _VoiceInputPhase.stopping);

  const _VoiceInputState.sending() : this._(phase: _VoiceInputPhase.sending);

  const _VoiceInputState.failed(ConversationAudioExceptionReason reason)
    : this._(phase: _VoiceInputPhase.failed, failureReason: reason);

  const _VoiceInputState.permissionDenied(
    ConversationAudioExceptionReason reason,
  ) : this._(phase: _VoiceInputPhase.permissionDenied, failureReason: reason);

  final _VoiceInputPhase phase;
  final Duration elapsed;
  final ConversationAudioExceptionReason? failureReason;

  bool get isBusy =>
      phase == _VoiceInputPhase.starting ||
      phase == _VoiceInputPhase.stopping ||
      phase == _VoiceInputPhase.sending;

  bool get isRecordingActive =>
      phase == _VoiceInputPhase.starting ||
      phase == _VoiceInputPhase.recording ||
      phase == _VoiceInputPhase.stopping;

  String? statusLabel(AppCopy copy) {
    return switch (phase) {
      _VoiceInputPhase.starting => copy.voiceStatus('starting'),
      _VoiceInputPhase.recording => copy.voiceStatus('recording'),
      _VoiceInputPhase.stopping => copy.voiceStatus('stopping'),
      _VoiceInputPhase.sending => copy.voiceStatus('sending'),
      _ => null,
    };
  }

  _VoiceInputState copyWith({Duration? elapsed}) {
    return _VoiceInputState._(
      phase: phase,
      elapsed: elapsed ?? this.elapsed,
      failureReason: failureReason,
    );
  }
}

class _ConversationMessageList extends ConsumerStatefulWidget {
  const _ConversationMessageList({
    required this.headerHeight,
    required this.conversationId,
    required this.state,
    required this.canLoadOlder,
    required this.turnLimitReached,
    required this.locked,
    required this.limitAction,
    required this.suggestedAudioFailed,
    this.voiceFailureReason,
    super.key,
  });

  final String conversationId;
  final double headerHeight;
  final ConversationState state;
  final bool canLoadOlder;
  final bool turnLimitReached;
  final bool locked;
  final String limitAction;
  final bool suggestedAudioFailed;
  final ConversationAudioExceptionReason? voiceFailureReason;

  @override
  ConsumerState<_ConversationMessageList> createState() =>
      _ConversationMessageListState();
}

class _ConversationMessageListState
    extends ConsumerState<_ConversationMessageList> {
  final ScrollController _scrollController = ScrollController(
    keepScrollOffset: false,
  );

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ConversationState state = widget.state;
    final String conversationId = widget.conversationId;
    final ConversationAudioExceptionReason? voiceFailureReason =
        widget.voiceFailureReason;
    final AppCopy copy = AppCopy.of(context);
    if (state.messages.isEmpty &&
        state.failedMessage == null &&
        state.failedAudioFile == null &&
        state.failureReason == null &&
        state.pendingTurnId == null &&
        state.pendingRequestId == null &&
        !state.isSending) {
      final AppCopy copy = AppCopy.of(context);
      return AppAsyncStateView.empty(
        title: copy.noMessagesTitle,
        message: copy.noMessagesMessage,
      );
    }

    final List<Widget> children = <Widget>[
      const SizedBox(height: AppSpacing.lg),
      if (state.hasOlderMessages) ...<Widget>[
        if (state.olderMessagesFailed)
          Text(copy.loadOlderMessagesFailed, textAlign: TextAlign.center),
        TextButton(
          onPressed:
              state.isLoadingOlder || state.isSending || !widget.canLoadOlder
              ? null
              : () => ref
                    .read(
                      conversationControllerProvider(conversationId).notifier,
                    )
                    .loadOlderMessages(),
          child: Text(
            state.isLoadingOlder
                ? copy.loadingMessages
                : copy.loadOlderMessagesLabel,
          ),
        ),
        const SizedBox(height: AppSpacing.md),
      ],
      for (final ConversationMessage message in state.messages) ...<Widget>[
        ConversationMessageTile(
          key: message.id == state.revealingAssistantId
              ? const ValueKey('streaming-assistant')
              : ValueKey(message.id),
          message: message,
          revealText: message.id == state.revealingAssistantId,
          minVisibleChars: state.minVisibleAssistantChars,
          onVisibleChars: message.id == state.revealingAssistantId
              ? (count) {
                  if (message.id == 'start-assistant') {
                    ref
                        .read(startConversationControllerProvider.notifier)
                        .onConversationFrameReady(conversationId, count);
                  } else {
                    ref
                        .read(
                          conversationControllerProvider(
                            conversationId,
                          ).notifier,
                        )
                        .onAssistantTextFrameReady(message.id, count);
                  }
                }
              : null,
          autoPlayAudio: state.autoPlayAudioMessageIds.contains(message.id),
          onAutoPlayStarted: () => ref
              .read(conversationControllerProvider(conversationId).notifier)
              .consumeAutoPlayAudio(message.id),
          onReplayAudio: (messageId) => ref
              .read(conversationControllerProvider(conversationId).notifier)
              .playAssistantAudio(messageId),
          onStopAudio: (messageId) => ref
              .read(conversationControllerProvider(conversationId).notifier)
              .stopAssistantAudio(messageId),
        ),
        const SizedBox(height: AppSpacing.md),
      ],
      if (state.isSending ||
          state.pendingTurnId != null ||
          state.pendingRequestId != null) ...<Widget>[
        const TypingIndicator(),
        const SizedBox(height: AppSpacing.md),
      ],
      if ((state.failedMessage != null || state.failureReason != null) &&
          !(widget.turnLimitReached &&
              widget.limitAction == 'buy_turns' &&
              state.failureReason ==
                  ConversationSendFailureReason.turnLimitReached))
        _SendFailureCard(
          reason:
              state.failureReason ??
              ConversationSendFailureReason.textRequestFailed,
          onRetry:
              state.failureReason ==
                      ConversationSendFailureReason.turnLimitReached ||
                  state.failureReason ==
                      ConversationSendFailureReason.conversationLocked
              ? null
              : () {
                  final ConversationController controller = ref.read(
                    conversationControllerProvider(conversationId).notifier,
                  );
                  if (state.failedAudioFile != null) {
                    controller.retryFailedAudio();
                  } else {
                    controller.retryFailedMessage();
                  }
                },
        ),
      if (widget.turnLimitReached &&
          (widget.locked || widget.limitAction == 'login') &&
          state.failureReason !=
              ConversationSendFailureReason.turnLimitReached &&
          state.failureReason !=
              ConversationSendFailureReason.conversationLocked)
        AppColorBlockCard(
          color: AppPalette.blockCream,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.locked
                    ? copy.conversationLockedReadOnly
                    : widget.limitAction == 'login'
                    ? copy.guestTurnLimitReached
                    : copy.conversationTurnLimitReached,
                style: AppTypography.bodySm,
              ),
              if (widget.limitAction == 'login')
                TextButton(
                  onPressed: () => context.push(AppRoute.login),
                  child: Text(copy.signInToContinueLabel),
                )
              else if (supportsStorePurchases)
                TextButton(
                  onPressed: () =>
                      context.push('${AppRoute.paywall}?purpose=buy_turns'),
                  child: Text(copy.subscriptionTitle),
                ),
            ],
          ),
        ),
      if (state.assistantAudioStatus != null ||
          widget.suggestedAudioFailed) ...<Widget>[
        AppColorBlockCard(
          color: AppPalette.blockCream,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                AppCopy.of(context).failureMessage('assistantAudioUnavailable'),
                style: AppTypography.bodySm,
              ),
              if (state.audioRetryMessageId != null)
                OutlinedButton.icon(
                  onPressed: state.isSending
                      ? null
                      : () => ref
                            .read(
                              conversationControllerProvider(
                                conversationId,
                              ).notifier,
                            )
                            .retryAssistantAudio(),
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('음성 다시 듣기'),
                ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
      ],
      if (voiceFailureReason != null) ...<Widget>[
        AppColorBlockCard(
          color: AppPalette.blockPink,
          child: Text(
            AppCopy.of(context).failureMessage(voiceFailureReason.name),
            style: AppTypography.bodySm,
          ),
        ),
        const SizedBox(height: AppSpacing.md),
      ],
      const SizedBox(height: AppSpacing.xl),
    ];

    // 아래쪽을 스크롤 원점으로 삼아 높이 계산 후 점프 없이 최신 대화를 보여줘요.
    return ListView(
      controller: _scrollController,
      reverse: true,
      padding: EdgeInsets.only(top: widget.headerHeight),
      children: children.reversed.toList(growable: false),
    );
  }
}

class _SendFailureCard extends StatelessWidget {
  const _SendFailureCard({required this.reason, required this.onRetry});

  final ConversationSendFailureReason reason;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return AppColorBlockCard(
      color: AppPalette.blockPink,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            AppCopy.of(context).failureMessage(reason.name),
            style: AppTypography.bodySm,
          ),
          if (onRetry != null) ...[
            const SizedBox(height: AppSpacing.sm),
            OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: Text(AppCopy.of(context).retryLabel),
            ),
          ],
        ],
      ),
    );
  }
}
