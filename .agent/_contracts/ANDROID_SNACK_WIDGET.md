# Android Snack Widget v1.1 — REVIEW

> 2026-12-06 · Kotlin/Glance 1.1.1 · 최소 API 24 · launcher 실검증 대기

Android 앱과 여러 위젯은 `SnackWidgetStore`의 앱 전용 SharedPreferences 한 스냅샷을 공유해요. read·날짜 보정·명령·동기 commit 전체를 같은 프로세스 잠금으로 직렬화해요. Flutter secure storage는 복귀용 mirror이며 소비의 기준은 네이티브 응답이에요. iOS의 기존 read/write/clear 경로는 유지해요.

MethodChannel `com.morethanhuman.curitalk/snack_widget`의 Android API는 read, command(JSON 문자열), clear예요. command는 `type`, `generation`, `revision`, `command_id`와 필요한 필드를 받아 적용된 스냅샷을 반환해요. scope 전환·날짜·reset·반복 재추첨은 generation을 바꿔요. 오래된 revision과 재전송은 다시 소비하지 않아요. clear는 계정·카드 데이터를 지우고 새 generation만 남겨 지연 seed를 거절해요.

seed는 회원의 `user_id, language, basket, unlimited_replay_enabled`를 받아요. 같은 scope의 seed는 진행을 덮지 않아요. permissions는 반복 권한, reset은 reset_id, open은 꺼내기, bite는 소비·본문 열기, resume은 이미 열린 본문, page는 본문 페이지, close는 닫기, restart는 허용된 완료 묶음의 재추첨이에요. open은 소비하지 않고 12번째 본문을 닫은 뒤 권한이 있으면 새 묶음을 만들어요.

후보는 총 30개, 유형별 5개까지 사용하며 여섯 유형을 순환해 12개를 구성해요. 누락 유형은 건너뛰고 부족한 후보는 반복해요. 날짜 변경은 로컬 날짜 기준이며 read·사용자 명령·날짜/시간대/부팅 방송과 30분 갱신에서 확인해요. Android 절전 상태에서는 정확한 자정 화면 갱신을 보장하지 않으며 다음 실행 때 반드시 날짜를 보정해요.

회원만 seed해요. 로그아웃·탈퇴·게스트 전환은 clear하고 계정/언어가 바뀐 작업의 늦은 응답은 앱에 적용하지 않아요. 위젯에는 인증 토큰·이메일·결제 자격 증명을 넣지 않아요. 백업과 기기 이전에서 앱 저장소를 제외해요.

Glance는 크기에 맞춰 표현·의미·용법·예문·번역 전체를 페이지로 나눠요. 최소 250×180dp이며 글자 크기와 가용 너비·높이로 페이지를 계산해요. 크기 변경 시 페이지를 유효 범위로 보정해요. Pixel/Samsung 실제 launcher, 큰 글자, 절전, 두 위젯 동시 탭의 시각·상호작용 검증은 출시 조건이에요.

2026-12-06 v1.1: 바구니·토마토 이미지를 고정 72dp에서 가용 너비·높이에 맞춘 최대 200dp로 확대해요. 버튼 영역 104dp를 남기며 본문 페이지·소비 규칙은 유지해요. [대화 목록 위젯](ANDROID_CONVERSATION_WIDGET.md)은 별도 provider·저장소로 제공해요.
