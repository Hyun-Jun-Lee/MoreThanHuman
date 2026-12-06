# Android Conversation Widget v1 — REVIEW

> 2026-12-06 · 최소 API 24 · Kotlin/Glance 1.1.1

Android 위젯 갤러리에 **tomatalk · 대화 목록**을 별도로 제공해요. 기존 [스낵 위젯](ANDROID_SNACK_WIDGET.md)의 식별자·진행 저장소는 유지해요. 대화 위젯의 최소 크기는 250×200dp이고 가로·세로 크기를 바꿀 수 있어요. 왼쪽 30%에는 iOS와 같은 TOMA TALK 로고, 오른쪽에는 대화·추천·로그인 안내를 표시해요.

## 표시와 동작

- 최근 수정순 전체 대화를 페이지당 3개씩 표시해요. 긴 제목은 한 줄로 줄이고 화살표와 미확인 빨간 점(10dp, #BA1A1A)을 표시해요. `hasUnreadReply`가 없으면 점을 숨겨요. 잠긴 대화의 점은 공통 Flutter 동기화에서 제외해요.
- 현재 페이지에 대화가 1개 또는 2개이면 세 번째 행에 새 대화 버튼을 표시해요. 여러 페이지인 경우에만 하단 이전·다음과 페이지 수를 표시해요. 첫·끝 페이지에는 불가능한 방향 버튼을 숨겨요. 페이지 이동은 앱을 열지 않아요.
- 성공 조회한 목록이 비어 있으면 추천을 1개씩 표시해요. 추천도 없으면 새 대화를 안내해요. 미조회 상태는 앱 열기, 회원이 아니면 로그인 안내를 표시해요. 조회 실패는 빈 목록으로 바꾸지 않아요.
- `tomatalk://app/widget`의 action·scope·id·text를 기존 Flutter `WidgetDestination`과 라우터에서 검증해요. cold start의 인증 초기화 뒤에도 목적지를 유지하고 계정·언어쌍이 다르면 홈으로 이동해요. 추천은 앱의 동의·권한·확인·억양 선택 흐름을 거쳐 시작해요. 삭제된 대화·추천은 기존 오류 안내를 사용해요.
- OS 아이콘 배지·알림 권한은 추가하지 않아요. 앱 내 읽음 처리와 목록 미확인 표시를 재사용해요.

## 저장·갱신 경계

`ConversationWidgetSync`가 Android와 iOS에서 같은 API·스냅샷을 사용해요. 회원 ID·native/target 언어쌍이 scope이며 앱 표시 언어는 locale이에요. 앱 복귀·최근 대화 provider 갱신 때 목록 전체를 조회하고 비었을 때만 추천을 조회해요. 위젯은 직접 서버에 접근하지 않으며 앱 종료 중 서버 변경 실시간 수신은 없어요.

MethodChannel `com.morethanhuman.curitalk/conversation_widget`은 `activate(scope 또는 null)`, `write(JSON 문자열)`을 제공해요. Android는 앱 전용 `conversation_widget_v1` SharedPreferences의 한 스냅샷을 같은 프로세스 잠금으로 읽고 갱신해요. 쓰기는 동기 commit 후 완료를 반환해요. 여러 위젯은 같은 페이지를 공유하고 저장 후 전체 인스턴스를 갱신해요. 앱 데이터 백업·기기 이전 제외 정책을 따르고 토큰·이메일은 저장하지 않아요.

scope 변경·로그아웃·삭제·게스트 전환은 목록과 페이지를 제거해요. Flutter 세대 검사와 직렬 native 쓰기, native scope 비교로 지연 응답을 버려요. 각 저장·페이지 이동은 새 revision을 만들고 페이지 명령의 scope·revision·fromPage를 검사해 중복·오래된 탭을 거절해요. 목록 ID·순서·종류가 같으면 페이지를 유지하며 읽음·제목 변경은 페이지를 초기화하지 않아요. 목록 변경은 첫 페이지로 돌아가요. 추천 조회만 실패하면 같은 scope의 마지막 추천을 보존해요.

## 검증

Kotlin 상태 테스트는 3개씩 페이지 이동, 경계·중복·오래된 명령, 계정·언어 변경, 읽음 후 점 해제와 페이지 유지, 추천 실패 캐시·확정 빈 목록, 잘못된 ID를 확인해요. Flutter는 Android/iOS 자동 동기화, 앱 복귀 구매 처리, 링크 인증 복원과 계정 검증을 확인해요.

Pixel/Samsung launcher의 추가·크기 변경·큰 글자·다중 인스턴스·cold/warm 링크·로그아웃 표시를 실기기에서 확인해야 해요. 자동 테스트·APK 컴파일은 실기기 시각 검증이나 Play 출시 승인을 대신하지 않아요.

2026-12-06 검증 기록: Kotlin 대화 상태 8개·기존 스낵 5개, Flutter 전체 536개·정적 분석, Android debug APK와 iOS 시뮬레이터 빌드를 통과했어요. 실제 launcher의 시각·상호작용 검증은 대기예요.
