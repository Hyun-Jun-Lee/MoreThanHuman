import 'dart:ui' show ImageFilter;

import 'package:curitalk/app/theme/tokens/tokens.dart';
import 'package:curitalk/core/copy/copy.dart';
import 'package:flutter/material.dart';

/// 준비·권한 확인·대화 화면에서 같은 헤더를 사용해요.
class ConversationAppBar extends StatelessWidget
    implements PreferredSizeWidget {
  const ConversationAppBar({required this.onBack, super.key});

  final VoidCallback onBack;

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    final copy = AppCopy.of(context);
    return AppBar(
      backgroundColor: Colors.transparent,
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      flexibleSpace: ClipRect(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
          child: SizedBox.expand(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: const [0, 0.45, 1],
                  colors: [
                    AppPalette.blockLimeSoft.withValues(alpha: 0.9),
                    AppPalette.blockLimeSoft.withValues(alpha: 0.65),
                    AppPalette.blockLimeSoft.withValues(alpha: 0.2),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
      centerTitle: true,
      leading: IconButton(
        style: const ButtonStyle(
          backgroundColor: WidgetStatePropertyAll(Colors.transparent),
        ),
        tooltip: copy.backLabel,
        icon: const Icon(Icons.arrow_back_rounded),
        onPressed: onBack,
      ),
      title: ClipRect(
        child: Image.asset(
          'logo_img/KakaoTalk_Photo_2026-10-08-22-19-23 001.png',
          width: 164,
          height: 40,
          fit: BoxFit.cover,
          semanticLabel: 'Toma Talk',
        ),
      ),
    );
  }
}
