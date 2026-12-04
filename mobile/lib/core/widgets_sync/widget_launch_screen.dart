import 'package:curitalk/features/conversation/conversation.dart';
import 'package:curitalk/app/router/app_router.dart';
import 'package:curitalk/core/widgets_sync/conversation_widget_sync.dart';
import 'package:curitalk/features/auth/auth.dart';
import 'package:curitalk/features/home/domain/weekly_topic.dart';
import 'package:curitalk/features/home/presentation/suggested_topic_flow.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// URL에는 인증 정보가 없어요. 계정·언어 범위와 허용된 동작만 받아요.
class WidgetDestination {
  const WidgetDestination(this.action, {this.id, this.text});
  final String action;
  final String? id;
  final String? text;

  static WidgetDestination parse(Uri uri, String? scope) {
    final query = uri.queryParameters;
    if (query['action'] == 'login') return const WidgetDestination('login');
    if (scope == null || query['scope'] != scope) {
      return const WidgetDestination('home');
    }
    final action = query['action'];
    if (['home', 'history', 'new'].contains(action)) {
      return WidgetDestination(action!);
    }
    final id = query['id'];
    if (id == null ||
        !RegExp(
          r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
        ).hasMatch(id)) {
      return const WidgetDestination('home');
    }
    if (action == 'conversation') {
      return WidgetDestination('conversation', id: id);
    }
    final text = query['text'];
    if (action == 'topic' &&
        text != null &&
        text.trim().isNotEmpty &&
        text.length <= 1000) {
      return WidgetDestination('topic', id: id, text: text);
    }
    return const WidgetDestination('home');
  }
}

class WidgetLaunchScreen extends ConsumerStatefulWidget {
  const WidgetLaunchScreen({required this.uri, super.key});
  final Uri uri;
  @override
  ConsumerState<WidgetLaunchScreen> createState() => _WidgetLaunchScreenState();
}

class _WidgetLaunchScreenState extends ConsumerState<WidgetLaunchScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _open());
  }

  Future<void> _open() async {
    if (!mounted) return;
    final session = ref.read(authControllerProvider).value;
    final initialScope = conversationWidgetScope(session);
    final destination = WidgetDestination.parse(widget.uri, initialScope);
    switch (destination.action) {
      case 'login':
        context.go(session?.isMember == true ? AppRoute.home : AppRoute.login);
      case 'conversation':
        context.go(AppRoute.conversationPath(destination.id!));
      case 'history':
        context.go(AppRoute.history);
      case 'new':
        if (await canStartConversation(context, ref) &&
            mounted &&
            initialScope ==
                conversationWidgetScope(
                  ref.read(authControllerProvider).value,
                )) {
          context.go(AppRoute.topicInput);
        } else if (mounted) {
          await _finish(AppRoute.home);
        }
      case 'topic':
        final id = await startSuggestedTopicFlow(
          context,
          ref,
          WeeklyTopic(id: destination.id!, text: destination.text!),
          retryDialog: true,
        );
        if (!mounted) return;
        await _finish(
          id == null ? AppRoute.home : AppRoute.conversationPath(id),
        );
      default:
        context.go(AppRoute.home);
    }
  }

  Future<void> _finish(String destination) async {
    // 권한 안내에서 사용자가 연 상점·로그인 화면을 홈 이동으로 덮지 않아요.
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    final router = GoRouter.of(context);
    final configuration = router.routerDelegate.currentConfiguration;
    final last = configuration.last;
    final current = last is ImperativeRouteMatch
        ? last.matches.uri
        : configuration.uri;
    if (current.path == AppRoute.paywall || current.path == AppRoute.login) {
      router.go(current.toString());
    } else if (current.path == '/widget') {
      router.go(destination);
    }
  }

  @override
  Widget build(BuildContext context) {
    final starting = ref.watch(startConversationControllerProvider).isStarting;
    return Scaffold(
      body: Center(
        child: starting
            ? const CircularProgressIndicator()
            : const Text('tomatalk'),
      ),
    );
  }
}
