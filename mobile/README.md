# tomatalk Mobile

> 문서 갱신: 2026-12-06 · Android parity v1.1 · Play 동봉 지급·대화 위젯·릴리스 빌드

관심사 기반 AI 다국어 회화 앱 tomatalk의 Flutter iOS·Android 클라이언트예요.

## 확인

```bash
flutter pub get
flutter analyze
flutter test
```

## 플랫폼 설정

- Android application ID: `com.morethanhuman.curitalk`
- iOS bundle ID: `com.morethanhuman.curitalk`
- Android minimum SDK: 24 (Android 7.0)
- 실제 실행 전 Android SDK 또는 Xcode/CocoaPods 설정이 필요해요.

## 기반 패키지

| 패키지 | 역할 |
|--------|------|
| `flutter_riverpod` | 앱 상태와 비동기 상태 관리 |
| `go_router` | 화면 라우팅과 인증 redirect |
| `dio` | FastAPI HTTP client와 interceptor |
| `flutter_secure_storage` | installation ID와 온보딩 상태 보관 |
| `google_sign_in` | Google 모바일 로그인 |
| `sign_in_with_apple` | iOS 네이티브 Apple 로그인 |
| `crypto` | Apple 로그인 nonce의 SHA-256 해시 |
| `supabase_flutter` | Supabase Auth 세션 생성·복원·refresh |
| `record` | 대화 화면의 음성 입력 녹음 |
| `path_provider` | 녹음 파일을 저장할 임시 디렉터리 조회 |
| `audioplayers` | AI 음성 응답 base64 재생 |
| `in_app_purchase`, `in_app_purchase_storekit` | iOS StoreKit 2 Consumable 구매와 거래 JWS 수신 |
| `url_launcher` | 이용약관·개인정보처리방침 열기 |

## 현재 구조

```text
lib/
├── main.dart
├── app/
│   ├── app.dart
│   ├── router/
│   │   └── app_router.dart
│   └── theme/
│       ├── app_color_scheme.dart
│       ├── app_component_themes.dart
│       ├── app_semantic_colors.dart
│       ├── app_theme.dart
│       └── tokens/          # 기본 디자인 토큰
├── core/
│   ├── config/              # dart-define 기반 앱 설정
│   ├── network/             # Dio client, 응답 envelope, 오류 매핑
│   ├── storage/             # installation ID와 secure local state 저장
│   └── widgets/             # 화면 공통 레이아웃과 상호작용 위젯
└── features/
    ├── auth/                # 인증 API, 세션 모델, Riverpod controller
    ├── billing/             # 대화 상점, StoreKit 일회성 구매, 서버 잔액 조회
    ├── language/            # 언어쌍 모델, preference API, selector UI
    ├── onboarding/          # 완료 상태, pending 앱·학습 언어, 5장 onboarding 화면
    ├── conversation/
    │   ├── application/      # 메시지 목록·전송·grammar polling 상태
    │   ├── data/             # conversation, grammar API repository
    │   ├── domain/           # 대화·메시지·문법 피드백 모델
    │   └── presentation/     # Conversation 화면과 widgets
    ├── home/
    │   ├── application/      # 최근 대화와 언어 스낵의 독립 상태
    │   ├── data/             # Home, language snack API·캐시 repository
    │   ├── domain/           # 최근 대화와 language snack 모델
    │   └── presentation/     # Home 화면과 widgets
    ├── roleplay_setup/
    │   ├── application/      # roleplay 상황 선택 상태
    │   ├── domain/           # preset, role_character helper
    │   └── presentation/     # Roleplay Setup 화면과 widgets
    └── topic_prep/
        ├── application/      # topic prep API 상태
        ├── data/             # topic prep API repository
        ├── domain/           # 준비 카드 응답 모델
        └── presentation/     # Topic Input, Topic Prep 화면과 widgets

assets/
├── fonts/                   # Freesentation Light, Regular, Medium, Bold
└── licenses/                # 번들 font 라이선스
```

화면과 상태는 `features/` 아래에 feature-first로 배치하고, 여러 기능에서 재사용하는 UI만 `core/widgets/`에 둬요.

## 디자인 토큰

`lib/app/theme/tokens/tokens.dart`를 통해 아래 기본 토큰을 가져와요.

| 토큰 | 역할 |
|------|------|
| `AppPalette` | monochrome core, pastel block, 상태 색상 |
| `AppTypography` | Freesentation 4종 굵기 기반 TextStyle |
| `AppSpacing` | 8px 기반 간격과 화면 padding |
| `AppRadius` | 입력창, 카드, pill radius |
| `AppBorderWidth` | 기본·focus 테두리 굵기 |
| `AppSize` | 접근 가능한 touch target과 component 크기 |
| `AppMotion` | 버튼·상태 변화에 사용하는 애니메이션 시간 |

`AppColorScheme`은 공통 Material 3 색상 역할을, `AppSemanticColors`는 대화·문법 피드백·검색 상태처럼 tomatalk 전용 역할을 제공해요. `AppComponentThemes`는 버튼·입력창·Chip·카드·Bottom sheet·Bottom navigation의 상태별 스타일을 정의해요. `AppTheme.light`가 세 계층을 등록하며 앱 루트에서 사용해요.

토큰 원본은 `docs/design/DESIGN_SYSTEM.md`이며 화면 코드에는 raw Hex나 임의 수치를 직접 작성하지 않아요.

## 1차 공통 컴포넌트

화면에서는 `lib/core/widgets/widgets.dart` 하나를 import해 아래 위젯을 사용해요.

| 컴포넌트 | 역할 |
|----------|------|
| `AppScaffold` | Safe area와 화면 기본 여백이 적용된 페이지 골격 |
| `AppPrimaryButton` | loading·disabled 상태를 포함한 핵심 CTA |
| `AppBottomActionBar` | 화면 하단 CTA의 여백과 Safe area 처리 |
| `AppSectionLabel` | uppercase mono 스타일의 섹션 레이블 |
| `AppColorBlockCard` | 파스텔 color block 기반 콘텐츠 카드 |
| `AppAsyncStateView` | loading·error·empty 공통 상태 표현 |
| `AppLoadingIndicator` | 가로형 토마토 5단계 공통 로딩 표시. 화면·버튼 크기와 동작 줄이기 설정에 대응 |
| `AppPageIndicator` | 온보딩 등에 사용하는 현재 페이지 표시 |
| `AppModalSheet` | 키보드와 Safe area를 고려한 공통 bottom sheet |
| `MainNavigationBar` | 홈·내 정보 2탭 내비게이션 |

## 2차 도메인 컴포넌트

선택 UI처럼 여러 기능이 공유하는 요소는 `core/widgets/`, 대화와 Home 전용 요소는 각 feature의 `presentation/widgets/`에서 제공해요.

| 컴포넌트 | 역할 |
|----------|------|
| `AppSelectionChip` | 대화 방향 등의 단일 선택 chip |
| `AppSelectionCard` | 대화 방식·롤플레이 상황 등의 선택 카드 |
| `RecentConversationCard` | 왼쪽 제목·오른쪽 `freechat`/`roleplaying` 배지가 있는 pastel 카드(한국어·영어 동일). 왼쪽 스와이프 또는 길게 누르면 삭제 버튼을 표시하고 확인 후 삭제 |
| `SnackTomatoBasket` | 바구니와 3개 토마토의 4입 단계·팝업·당일 소진 상태 |
| `LanguageSnackContent` | 지역별 표현·용법 차이·동음이의어의 공통 표시 본문 |
| `ChatBubble` | 사용자·AI 역할별 정렬과 semantic color, 문단-aware 텍스트가 적용된 말풍선 |
| `GrammarFeedbackCard` | 사용자 메시지 아래의 교정 문장과 설명 전체 표시 |
| `TypingIndicator` | Reduce Motion 설정을 따르는 AI 응답 대기 표시 |

## 3차 입력·상태 컴포넌트

입력과 상태 전환처럼 화면 구현 시 오류가 생기기 쉬운 상호작용을 공통 컴포넌트로 제공해요.

| 컴포넌트 | 역할 |
|----------|------|
| `AppTextField` | 오류·제출·접근성 레이블을 지원하는 기본 입력창 |
| `SourceLinkTile` | 검색 출처의 제목·host와 열기 동작을 표시하는 행 |
| `TopicRetryCard` | 검색 품질 부족 안내와 두 가지 복구 동작 제공 |
| `ChatComposer` | 빈 메시지 차단, 전송·음성·sending 상태를 처리하는 입력창 |
| `NaturalFeedbackBadge` | 자연스러운 사용자 문장에 표시하는 접근 가능한 상태 chip |

## API와 보안 저장소

`ApiClient`는 백엔드의 `{ success, data, message }` envelope를 `ApiResponse<T>`로 변환하고, FastAPI·네트워크·timeout 오류를 `ApiException`으로 통일해요. 인증 요청에는 Supabase SDK의 현재 access token을 `Authorization: Bearer` 헤더로 자동 추가하며 공개 요청은 `requiresAuth: false`로 제외할 수 있어요.

`SupabaseAuthService`는 `supabase_flutter`를 감싸 익명 로그인, Google·Apple token sign-in과 익명 사용자 신원 연결, 현재 session 확인, access token 조회, session refresh, sign-out을 제공해요. iOS Apple 로그인은 매 요청마다 원본 nonce를 만들고 SHA-256 해시를 Apple에 전달한 뒤, Apple identity token과 원본 nonce를 Supabase에 전달해요. Runner의 Debug·Profile·Release 서명 설정에 Sign in with Apple entitlement가 필요해요. Supabase Apple provider의 Client IDs에는 iOS bundle ID `com.morethanhuman.curitalk`가 포함돼야 해요. `SecureTokenStorage`는 더 이상 FastAPI token pair의 source of truth가 아니며 installation ID, 온보딩, 기존 계정 충돌 시 일회용 게스트 이전 영수증 같은 로컬 상태 보관에 사용해요.

`authControllerProvider`는 앱 시작 시 Supabase current session을 확인하고, 온보딩이 끝났지만 세션이 없으면 익명 세션을 만든 뒤 `POST /auth/bootstrap`으로 프로필을 준비해 `guest`, `member` 또는 `unauthenticated` 상태를 제공해요. Google SDK에서 받은 `idToken`과 `accessToken`은 익명 사용자의 Google 신원 연결 또는 정식 로그인에, Apple identity token과 원본 nonce는 Apple 신원 연결 또는 로그인에 사용해요. 이미 다른 계정에 연결된 신원이면 로그인 전에 받은 이전 영수증을 회원 세션에서 claim해 게스트 데이터를 합쳐요. 로그아웃은 Supabase sign-out과 Google sign-out을 best-effort로 처리한 뒤 새 익명 세션을 준비해요. 온보딩에서 선택한 앱 언어와 학습 언어는 secure storage에 pending 상태로 저장하고 첫 bootstrap 요청에 함께 보내며, 성공한 뒤 두 pending 값을 지워요.

인증 API가 `401`을 반환하면 `TokenRefreshInterceptor`가 Supabase SDK의 `refreshSession()` 결과를 사용해 원 요청을 한 번 재시도해요. 동시 `401`은 하나의 refresh 작업을 공유해요. refresh 후에도 세션이 없거나 재시도가 다시 `401`이면 Riverpod 상태를 `unauthenticated`로 전환해요.

## 앱 시작 흐름

`go_router`는 onboarding 완료 상태와 `authControllerProvider`를 관찰해 아래 순서로 이동해요.

```text
Splash → Onboarding(최초 1회) → 익명 게스트 Home
```

- Splash: 제공된 Toma Talk 이미지와 제목을 화면 중앙보다 위쪽에 함께 놓고, 진입 시 한 번 살짝 눌렀다 놓는 650ms 모션으로 표시해요. 저장된 세션과 onboarding 완료 여부를 확인하며, 확인이 먼저 끝나도 모션이 완료된 뒤 이동해요. 동작 줄이기 설정에서는 모션을 생략하고, 확인 오류 시 하단 재시도 아이콘을 표시해요.
- Onboarding: system locale이 `ko`이면 한국어, 그 밖에는 영어 앱 언어를 먼저 제안하고 선택 즉시 chrome에 반영해요. 이어서 기기 locale 기반 학습 언어 기본값을 보여주며 5장 소개 후 완료 상태와 두 pending 값을 secure storage에 저장해요.
- Login: Home의 `내 정보` 탭이나 누적 5회 뒤 CTA에서 진입하고, Google 또는 Apple 신원을 현재 게스트에 연결하거나 기존 회원으로 로그인한 뒤 게스트 데이터를 이전해요. Google·Apple·게스트 계속 액션은 같은 전체 너비·48pt 높이·pill 형태의 검정 버튼으로 표시하고 Apple은 공식 로고·텍스트 규칙을 유지해요. 뒤로가기는 Home으로 돌아가요.
- AI 동의: 게스트와 회원 모두 첫 AI 동작 전에 현재 개인정보처리방침과 AI 데이터 처리 고지를 함께 수락해요.
- 게스트 대화: 활성 대화 1개, 계정 전체 누적 사용자 발화 5회예요. 추천 주제도 로그인 없이 시작할 수 있고 한도 뒤에는 읽기만 유지해요.
- Home: 사용자 이름, 활성 언어쌍, 학습 언어별 스낵, 대화와 시작 제안을 표시해요. 전체 대화를 페이지별로 조회한 뒤 활성 대화를 먼저 정렬해 처음 5개를 보여주고, `더 보기`를 누르면 나머지를 펼쳐요. 스낵은 바구니에서 꺼낸 토마토 3개를 각각 4입 먹으며 팝업으로 읽어요. 5초 자동 전환은 사용하지 않아요.
- 스낵 v2 (2026-09-12): target_language 변경 시 즉시 재조회하고 이전 응답을 버려요. API 실패 시 `curitalk.language_snacks.v2.{target_language}.{explanation_language}`의 마지막 성공 목록을 사용하며 캐시가 없으면 영역만 숨겨요. Home 재진입·앱 복귀 시 5분 기준으로 갱신해요.
- 토마토 스낵 v2.1 (2026-09-19): `order=random&limit=12`로 전체 발행 콘텐츠에서 무작위 추출해요. 당일 묶음·순서·진행은 사용자와 학습 언어별 기기 저장소에 유지하며, 4입마다 팝업을 닫으면 2·1·0개가 남은 바구니로 돌아가요. 다음 토마토는 바구니를 눌러 꺼내고, 12개를 모두 보면 빈 바구니를 현지 자정까지 유지해요. 자정 또는 앱 복귀 시 새 묶음을 구성하고, 열린 팝업·애니메이션이 있으면 종료 후 갱신해요. 12개 미만이면 있는 목록을 반복해요. 기기 간 진행 동기화나 서버 이용 제한은 없어요. 원본 `snack_content_tomato/`의 PNG 9장은 `mobile/assets/images/snack_tomato/`에 복사해 번들링했으며 원본 변경 시 앱 에셋도 함께 갱신해야 해요.
- 바구니 리셋 v1 (2026-09-19): Home 진입·앱 복귀 시 `GET /api/v2/language-snacks/basket-reset/`을 확인해 새 리셋 ID에만 같은 카드 묶음의 진행을 0으로 돌려요. 팝업·애니메이션 중에는 종료 후 적용하고 오프라인에서는 유지해요. 운영 POST와 마이그레이션은 [테스트용 바구니 리셋](../docs/OPERATIONS.md#테스트용-바구니-리셋)을 참고해요. "오늘의 언어"와 하단 점·체크는 표시하지 않아요.
- 테스트용 로컬 리셋 v1 (2026-09-20): 기본 `flutter run` 디버그 빌드에서는 열람 수 왼쪽의 restart 아이콘으로 같은 카드 묶음을 유지한 채 토마토 3개·0/12로 초기화해요. 서버 호출·운영 키 없이 기기에 저장되며 다른 기기에는 영향을 주지 않아요. 팝업·모션 중에는 비활성화하고 `--release`/`--profile` 빌드에서는 표시하지 않아요.
- 설명은 영어 학습자에게 한국어, 한국어 학습자에게 영어로 제공하며 앱 chrome locale과 분리해요. 미지원 유형·버전은 건너뛰고 알려진 유형의 손상된 응답은 캐시로 복원해요. 운영 키나 생성 기능은 앱에 포함하지 않아요.
- Home Navigation v2 (2026-09-22, 2026-11-10 갱신): 홈은 언어 스낵 → `오늘의 토마토` 제목과 대화 카드(기본 5개, 더 보기·접기)를 스크롤해요. `＋ 새 대화` 버튼은 하단 탭 위 중앙에 너비 240px로 고정하고 마지막 대화가 버튼에 가리지 않도록 아래 여백을 둬요. 제목은 16px 글자 크기·좌우 8px 여백을 사용하고 가운데 정렬해요.
- 대화 권한 v3 (2026-11-25): 회원은 기본 대화창 슬롯 1개·계정 최초 체험 대화권 10회를 받아요. 일회성 상점에서 `대화창 슬롯 +1개`·`대화창 슬롯 +3개`와 `대화권 5회 충전`·`대화권 10회 충전`·`대화권 20회 충전`을 반복 구매해요. 서버 terminal 이후에만 StoreKit 거래를 완료해요. 부족 종류에 따라 해당 상품 구역에 스크롤·포커스를 이동하고, 구매·답변 완료·앱 복귀 때 잔액을 갱신해요. 회원 제한 활성화 시 슬롯 부족은 새 생성, 대화권 소진은 새 발화를 막으며 기존 대화 열람은 유지해요. 같은 계정 재로그인으로 서버 잔액을 조회하고 별도 구매 복원 버튼은 제공하지 않아요. 계정 삭제 시 추가 대화창 슬롯과 남은 대화권은 영구 소멸하며 복원·이전할 수 없어요. Android는 Google Play에서 같은 상품을 구매하며 지급 뒤 서버가 consume해요. 실기기 검증은 [운영 체크리스트](../docs/OPERATIONS.md#수동-검증-체크리스트--아직-실행하지-않음)를 참고해요.
- Account (2026-12-18 UI 갱신): 하단 `내 정보` 탭은 중립 배경 위에 프로필·대화 상점·학습 언어·계정 그룹을 카드로 구분해요. 프로필 행에서 닉네임을 관리하고, iOS·Android의 `대화 상점` 카드에는 남은 대화권과 전체 대화창 슬롯 수가 표시돼요. 카드 전체를 눌러 상품을 볼 수 있어요. 앱 언어 설정은 온보딩으로 이동해 내 정보에 표시하지 않아요. 학습 언어는 최소 44pt 버튼에 한국어 UI 기준 `한국어로 영어 공부하기`, `영어로 한국어 공부하기`를 표시하고 언어 이름만 굵게 강조해요. 언어쌍 변경은 새 대화부터 적용되고 기존 대화는 시작 시점 언어쌍을 유지해요. 저장 후 현재 탭을 유지하며 profile과 Home의 활성 언어쌍을 갱신해요. 회원 로그아웃은 Supabase·Google sign-out과 계정별 로컬 상태 정리를 best-effort로 처리한 뒤 새 익명 게스트를 준비해요.
- Free Chat: 홈·전체 대화 화면의 공통 시작 sheet에서 Topic Input → Topic Prep으로 이동한 뒤 첫 답변으로 대화를 시작
- Roleplay: 홈·전체 대화 화면의 공통 시작 sheet에서 Roleplay Setup으로 이동한 뒤 상황을 골라 롤플레이 대화를 시작
- Conversations: 홈에서는 활성 대화 우선·그룹별 최신 순으로 첫 5개를 표시하고 `더 보기`로 나머지를 펼쳐 기존 대화 카드에서 다시 진입
- Conversation: 최근 대화, Free Chat 시작, Roleplay 시작이 모두 `/conversation/:conversationId`로 합류

## 앱 UI 언어와 학습 언어

첫 온보딩의 앱 언어는 system locale이 `ko`일 때 한국어, 영어와 그 밖의 locale은 영어를 초기값으로 사용해요. 사용자가 한국어 또는 영어를 선택하면 남은 온보딩과 로그인 chrome에 즉시 적용하고, 인증 bootstrap 성공 후 profile `app_locale`을 기본값으로 사용해요. 이미 온보딩을 마친 profile의 값이 null이면 기존처럼 system locale fallback을 유지해요.

앱 UI 언어는 profile의 학습 언어와 별개예요. `LearningLanguageContext`는 native/target/feedback language와 기존 conversation snapshot을 계속 소유하므로, 앱 언어가 바뀌어도 대화·문법 피드백·역할극·Topic Prep의 원문 콘텐츠와 서버 요청은 바뀌지 않아요. Topic Input의 정적 예시 검색어만 사용자의 native language로 선택하고, 누른 문구를 그대로 검색 요청에 사용해요. 레거시 `zh` 학습 프로필은 유지해요.

클라이언트 전송·녹음·재생·문법 조회 실패는 controller가 locale-neutral reason으로 전달하고 presentation이 `AppCopy`의 낮은 압박의 재시도 문구로 표시해요. 서버·provider의 원본 오류 detail은 사용자 화면에 노출하지 않아요.

## Home Navigation 흐름

하단 바는 `StatefulShellRoute.indexedStack` 공통 shell에서 한 번만 표시해요. 두 목적지는 같은 너비이며 라벨을 항상 표시하고, 탭 전환에는 슬라이드 애니메이션을 넣지 않아요.

| 탭 | 경로와 동작 |
|----|------|
| 홈 / Home | `/home`: 언어 스낵, 최근 2개 카드, 그 아래 `＋ 새 대화` |
| 내 정보 / Profile | `/profile`: 계정, 학습 언어, 로그아웃 |

탭 전환은 각 화면과 스크롤을 보존하고, 같은 탭 재선택은 맨 위로 이동해요. 전체 대화 경로 `/history`로 직접 진입하면 shell 위에 열려 하단 바를 숨겨요. 전체 대화 화면의 상단 `＋`와 홈의 새 대화 버튼은 같은 선택 시트를 열고, 선택지 제목은 앱 표시 언어와 관계없이 `Free Chat`·`Roleplay`로 보여줘요. 준비·대화 화면도 shell 위에 열며, 대화 생성 성공 후 완료한 준비 단계는 제거해요. 뒤로가기는 출발 화면으로 복귀하고, 직접 진입한 기존 대화는 홈으로 돌아와요.

전체 목록은 전용 `ConversationHistoryRepository`와 controller가 기존 `GET /api/conversations/`의 limit/offset을 사용해 20개씩 조회해요. 추가 조회 실패는 기존 행을 유지하고 재시도를 제공해요. 중복 ID·동시 조회·계정 변경 뒤 지연 응답을 차단하며, 대화 복귀·삭제 시 최근 목록과 전체 목록을 갱신해요. 이미 읽은 목록 범위는 새 offset 기준으로 다시 조회해 복귀 위치를 유지해요. API 변경은 없어요.

## Topic Prep 흐름

홈의 `＋ 새 대화`에서 Free Chat을 선택하면 Topic Input 화면으로 이동해요. Topic Input은 2자 미만 입력을 클라이언트에서 막고, 예시 topic chip으로 빠르게 주제를 채울 수 있게 해요.

Topic Prep 화면은 전달받은 topic으로 `POST /api/search/topic-prep/stream/`을 호출해요. 주제와 준비 중인 각 영역에는 앱 공통 가로형 토마토 로딩 표시를 보여줘요. 축소 동작 설정에서는 첫 프레임을 정지 상태로 표시해요. `summary_ready`에서 요약 영역의 로딩을 끝내고 요약을, `card_ready`에서 나머지 로딩을 끝내고 완성된 방향·첫 질문을 보여줘요. 스트림 오류는 전체 오류 상태로 표시하며 부분 재시도는 아직 없어요. 응답의 `language`는 첫 답변 입력 안내처럼 사용자가 직접 작성해야 하는 copy에 사용하고, 서버가 내려준 retry guidance가 있으면 그 문구를 우선 표시해요.

첫 질문 카드에는 AI가 같은 응답에서 생성한 반대 언어 번역을 회색 12px 보조 글씨로 표시해요. 방향 재생성·직접 입력 방향에도 같은 규칙을 적용하며, 번역이 없는 구형 응답은 원문 질문만 표시해요. 대화 시작에는 원문 질문만 전달해요.

추천 대화 방향 3개 옆의 `직접 입력` 버튼을 누르면 `어떤 이야기를 나눌까요?` 팝업의 한 줄 입력칸에서 원하는 방향을 입력해 첫 질문 3개를 생성해요. 입력 안내는 `나누고 싶은 내용을 적어 주세요`예요. 생성에 성공하면 입력한 방향이 추가 선택 버튼으로 표시되고 새 질문과 반대 언어 번역이 함께 나타나요. 다른 방향을 눌렀다가 직접 입력 방향을 다시 선택할 수 있으며, 다시 입력하면 해당 버튼과 질문을 최신 결과로 교체해요. 본문에는 별도의 직접 입력 폼을 두지 않아요. 제목 옆 14px 검은색 새로고침 이미지 버튼은 배경 없이 기존 추천 방향만 다시 생성해요.

| 상태 | 표시 |
|------|------|
| `loading` | 준비 중 안내 |
| `ready=true` | summary, direction 4개, 선택 direction의 첫 질문 3개 |
| `ready=false` | retry guidance, example topic chip, edit topic 복귀 |
| `error` | 재시도 가능한 오류 상태 |

기본 선택은 `CASUAL_CHAT`과 첫 번째 질문이에요. 사용자는 선택한 첫 질문에 대한 답변을 활성 target language로 입력하고, 앱은 `POST /api/conversations/start/free-chat/stream/`에 `first_message`, `search_context`, `topic`, `conversation_direction`, `selected_question`을 보내 Conversation 화면으로 이동해요. 첫 답변은 2자 미만이면 클라이언트에서 막아요.

요약을 기다리는 동안 토마토 로딩 표시는 카드 안 가로 가운데에 두고 요약 제목 가까이 배치해요. 요약 문구가 나타나면 기존 제목 간격을 사용해요. 서버 응답의 출처 정보는 화면에 표시하지 않아요.

## Roleplay Setup 흐름

홈의 `＋ 새 대화`에서 Roleplay를 선택하면 Roleplay Setup 화면으로 이동해요. 사용자는 preset 상황 카드 7개 중 하나를 고르거나, custom 입력으로 원하는 상황을 직접 작성할 수 있어요. Preset 상황은 활성 언어쌍의 target language를 기준으로 골라요. 한국어 연습은 존댓말, 자기소개, 직장 인사, 서비스 요청처럼 한국어 사용 맥락을 우선하고, 영어 연습은 기존 cafe/travel/interview/meeting 같은 broad conversation 상황을 유지해요.

| 선택 | 동작 |
|------|------|
| preset 상황 | 선택 즉시 Start Roleplay CTA 활성화 |
| custom 상황 | 2자 이상 입력 시 Start Roleplay CTA 활성화 |

Start Roleplay를 누르면 선택 결과를 백엔드 계약에 맞는 `role_character` 문자열로 합성하고 `POST /api/conversations/start/roleplay/stream/`를 호출해요. `turn_started`에서 임시 대화 화면으로 이동해 AI 첫 인사를 생성 중에 표시하고, 완료되면 영속 Conversation 화면으로 전환해요. Custom 입력은 사용자의 상황이나 사용자 역할을 설명하는 값으로 보고, AI는 그 상황의 상대역을 맡도록 prompt를 합성해요. 서버는 conversation snapshot의 target language로 roleplay scenario examples를 고르고, feedback language는 필요한 설명에만 사용해요. Roleplay 첫 인사의 `assistant_message_id`는 사용자 문법 피드백 polling 대상이 아니에요.

## Conversation 흐름

대화 재진입 v1.1 (2026-09-22): 메시지는 시간순으로 유지하면서 목록을 아래쪽 기준으로 배치해 진입할 때 최신 메시지가 보여요. 최초 조회의 전체 개수가 40개를 넘으면 기존 offset API로 마지막 40개를 추가 조회한 뒤 표시하고, 상단의 이전 메시지 불러오기로 앞선 구간을 40개씩 이어서 읽어요. 이전 구간 로딩 중에는 중복 조회와 전송을 잠깐 막고, 실패 시 현재 메시지를 유지한 채 재시도할 수 있어요. 화면 재진입 시 스크롤 위치는 복원하지 않으며 화면 안에서 과거 내용을 읽거나 교정 카드를 펼칠 때 강제로 최신 위치로 이동하지 않아요. 기존 대화 상태·음성 캐시는 유지하며 다른 기기의 변경을 재진입 때 자동 동기화하는 기능은 포함하지 않아요.

Conversation 화면은 Free Chat 시작, Roleplay 시작, Home 최근 대화 진입이 합류하는 대화 화면이에요. 상단에는 명시적인 뒤로가기 버튼을 두고, navigation stack이 없을 때는 홈으로 이동해요.

모든 대화 생성 경로는 문장별 음성 NDJSON을 받아요. 주간 추천 시작은 `POST /api/conversations/start/free-chat/suggested/stream/`에 주제·요청 UUID를 보내고 `turn_started`의 대화 ID로 화면을 열어요. Free Chat은 확정된 사용자 발화에서 대화 화면에 들어가고, Roleplay는 `turn_started`에서 요청 ID 기반 임시 대화 화면에 들어가 첫 인사 델타를 보여줘요. 임시 화면은 텍스트 첫 프레임 뒤 음성을 재생하고, `turn_completed`에서 영속 대화 ID로 바꿔요. `audio_segment`는 증분 UTF-8 decoder와 단일 재생 큐로 순서대로 재생해요. 확정 사용자 발화는 남기고 미완성 AI 답변은 실패 안내와 재시도 버튼으로 바꿔요. 연결이 끊기면 상태만 조회하고 사용자가 버튼을 눌렀을 때 다시 생성해요. TTS 또는 재생 실패에는 저장된 답변의 음성 다시 듣기 버튼을 보여줘요. 화면 이탈 때 스트림과 큐를 취소해요.

이전 turn 때문에 새 텍스트 전송이 409로 거절되면 앱은 그 대화의 미해결 turn을 다시 조회해 이전 답변의 상태 확인·재시도 버튼을 보여줘요. 거절된 텍스트는 서버 메시지로 표시하지 않고 입력창에 복원해요.

| 동작 | API |
|------|-----|
| 주간 추천 시작 | `POST /api/conversations/start/free-chat/suggested/stream/` NDJSON |
| Free Chat 시작 | `POST /api/conversations/start/free-chat/stream/` NDJSON |
| Roleplay 시작 | `POST /api/conversations/start/roleplay/stream/` NDJSON |
| 기존 메시지 로드 | `GET /api/conversations/{conversation_id}/messages/?limit=40&offset=0` |
| 텍스트 turn 전송 | `POST /api/conversations/{conversation_id}/turn/stream/` NDJSON |
| 음성 turn 전송 | `POST /api/conversations/{conversation_id}/turn/stream/` multipart·NDJSON |
| 상태 조회·수동 재시도 | `GET /api/conversations/turns/{turn_id}/`, `GET /api/conversations/turns/by-request/{request_id}/`, `POST /api/conversations/turns/{turn_id}/retry/stream/` |
| 음성 다시 듣기 | `POST /api/conversations/messages/{assistant_message_id}/audio/stream/` NDJSON |
| 문법 피드백 조회 | `GET /api/grammar/message/{message_id}/` |

메시지는 서버의 시간순 목록을 기준으로 표시해요. 텍스트 전송 중에는 사용자 메시지를 즉시 보여주고 AI 텍스트를 증분 표시한 뒤, 성공하면 canonical 메시지 목록을 다시 불러와요. 생성 실패 시 임시 AI 텍스트를 지우고 저장된 사용자 발화 아래 재시도 버튼을 표시해요. AI 응답은 서버 원문을 바꾸지 않고 화면 표시 단계에서 문장 단위 줄바꿈과 누락된 공백을 보정해 읽기 쉽게 보여줘요.

새 채팅 composer는 `/turn/stream/` API를 사용해요. 텍스트 입력은 JSON body의 `text`를 보내고, 음성 입력은 iOS에서 `.wav`/`audio/wav`, Android에서 `.m4a`/`audio/m4a`를 녹음한 뒤 multipart `audio_file`로 보내요. 1KiB 미만 녹음은 업로드하지 않고 재녹음을 안내해요. `user_message_committed`의 전사 텍스트를 사용자 말풍선으로 표시하고, `audio_error`는 생성 실패와 분리된 비차단 안내로 표시해요.

음성 입력은 `Voice input → Stop recording` 흐름으로 동작하며, 녹음 중에는 타이머와 cancel 버튼을 보여주고 텍스트 입력·전송을 잠가 한 turn에 text와 audio가 섞이지 않게 해요. cancel은 업로드 없이 녹음을 폐기하고, 권한 거부·빈 녹음·녹음 실패는 대화 전송 실패와 분리된 안내로 표시해요. 녹음 임시 파일은 성공적으로 읽은 뒤와 cancel/dispose 시 best-effort로 정리해요. assistant audio 재생은 메시지 단위 loading/playing/error 상태를 가지며, 중복 재생 탭을 막고 playback failure를 send retry와 분리해요.

사용자 메시지의 문법 피드백은 2초 간격으로 최대 30초 polling해요. `404`는 pending으로 보고 계속 기다리며, `200`이면 `has_errors=false`는 `NaturalFeedbackBadge`, `has_errors=true`는 `GrammarFeedbackCard`로 표시해요. 문법 피드백의 교정 문장과 설명도 서버 원문은 유지하고 화면 표시 단계에서 문장 단위 줄바꿈과 누락된 공백을 보정해요. 빈 줄로 나뉜 텍스트는 문단 간격을 두고 표시하며, 피드백 아이콘을 누르면 교정 문장과 설명 전체를 바로 보여줘요. 설명 텍스트는 gray 계열을 유지하고 피드백 카드는 일반 AI 말풍선과 다른 semantic color를 사용해요. 30초 동안 준비되지 않으면 timeout 안내를 표시해요.

SSE 기반 실시간 피드백과 waveform 표시는 후속 작업으로 남겨요. 메시지는 최신 40개부터 조회하며 이전 구간을 40개씩 추가 조회할 수 있어요. 실제 기기 QA에서는 microphone permission denied, 녹음 cancel, stop/upload, assistant audio playback, playback failure를 확인해요.

## 실행 설정

### iOS 홈 화면 위젯

2026-12-04 v3.12: iOS 17 이상에서 중간 크기는 최근 대화, 큰 크기는 오늘의 토마토 스낵을 제공해요. 갤러리 표시 이름은 **tomatalk**이며 기존 위젯 식별자는 유지해요.

큰 iOS 위젯 스낵 UI v3.12(2026-12-04): 홈 스낵 팝업과 같은 유형별 배경·Freesentation 서체·반투명 흰색 표현 카드·24pt 표현·14pt 설명·예문 강조·회색 번역을 적용해요. 6개 유형 각각을 홈과 같은 카드·예문·번역·쓰임 구성과 간격으로 배치하고, 전체 콘텐츠를 한 화면에 비율 축소해 표시해요. 스낵의 페이지 이동 버튼은 제거해요. 말투·연어 카테고리는 카드 안쪽 여백을 16pt에서 10pt로, 세로 간격을 60%로 줄이고 가용 너비·높이에서 글자가 가장 크게 보이는 줄바꿈 너비를 선택해요. 내용과 순서는 유지해요. 앱 실행 없이 위젯 안에서 읽고 닫는 동작은 유지해요.

회원의 중간 위젯에는 최근 수정순으로 대화가 3개씩 표시돼요. 대화가 3개 이상이면 이전·다음 버튼과 페이지 번호가 나타나 전체 대화를 넘겨볼 수 있어요. 정확히 3개면 1/1로 양쪽 버튼이 비활성화돼요. 상단 제목·전체 보기 링크 없이 왼쪽 30%에 연두색 TOMA TALK 스택 로고 하나를 표시하고 나머지 오른쪽 영역에 대화 목록·추천 주제를 배치하며, 로고는 목록과 같은 영역에서 수직 중앙 정렬하고 페이지 이동 버튼은 하단 별도 행에 둬요. 행을 누르면 해당 대화창이 열려요. 시작 버튼은 기존보다 약 10% 작게 표시해요. 대화 목록은 페이지당 3개를 유지해 상단 정렬하고 현재 페이지에 대화가 1개 또는 2개이면 세 번째 행에 고정한 ‘대화를 시작하세요’ 버튼으로 주제 입력 화면을 열어요. 긴 제목은 한 줄 끝을 `…`로 줄이며 화살표를 제목 옆에 표시해요. 위젯에는 미답변 배지를 표시하지 않아요. 대화가 없으면 추천 주제 1개와 시작 버튼을 표시하고 앱의 확인창에서 억양을 고른 뒤 대화를 시작해요. 추천이 2개 이상이면 이전·다음으로 조회된 추천 주제를 1개씩 넘겨볼 수 있어요. 첫·끝 페이지에서는 해당 방향 버튼이 비활성화되며 페이지 이동은 앱을 열지 않아요. 추천이 없으면 주제 입력 화면으로 안내해요. 목록 조회 실패에는 저장된 목록을 유지하며 앱 복귀·대화 목록 갱신 때 업데이트해요. 로그아웃·게스트는 로그인 안내를 표시해요.

큰 위젯은 바구니에서 토마토를 꺼내 한입씩 스낵을 읽는 기존 동작을 유지해요. 실제 영역에 맞춰 본문을 페이지로 나누고 앱과 소비 진행을 공유해요. 두 크기의 데이터는 별도 키로 저장하며, 위젯 자체는 서버를 조회하지 않아요.

Simulator에서는 iOS 17 이상 기기에 앱을 설치한 뒤 홈 화면을 길게 눌러 위젯을 추가해요. Xcode에서 `SnackWidget` target을 실행하면 위젯만 디버깅할 수도 있어요. 실기기 배포 전에는 Apple Developer의 앱 ID와 위젯 extension ID에 `group.com.morethanhuman.curitalk` App Group을 등록하고, 양쪽 provisioning profile에 반영해야 해요. 구현 계약은 [iOS 대화·스낵 위젯](../.agent/_contracts/IOS_SNACK_WIDGET.md)을 참고해요.

TestFlight 아카이브에서는 Runner와 SnackWidget의 Release·Profile 구성을 각각 App Group이 포함된 App Store Connect 배포 프로파일로 수동 서명해요. 두 프로파일은 같은 Apple Distribution 인증서를 포함해야 해요. IPA 내보내기에도 `ios/ExportOptions.plist`로 같은 두 프로파일과 인증서를 지정해요. 프로파일 재발급이나 인증서 교체 시 Xcode 프로젝트와 내보내기 옵션의 UUID·지문을 함께 갱신해요. `build_testflight_ipa.sh`는 IPA 포장 시 Xcode가 macOS 기본 `rsync`를 사용하도록 PATH를 설정해요.

로컬 Simulator용 수정 빌드는 `mobile/`에서 `flutter build ios --simulator --debug --dart-define-from-file=.env.local.json`으로 만들어요. 기존 중간 크기 위젯은 유지할 수 있고, 큰 크기를 원하면 위젯 갤러리에서 추가해요.

### 앱 실행

로컬 개발은 공개 설정을 `mobile/.env.local.json`에 저장하고 다음처럼 실행해요. 이 파일은 커밋하지 않아요.

```bash
flutter run --dart-define-from-file=.env.local.json
```

로컬 파일은 다음 공개 설정을 담아요.

```json
{
  "API_BASE_URL": "http://localhost:8010/api/",
  "SUPABASE_URL": "<supabase-project-url>",
  "SUPABASE_PUBLISHABLE_KEY": "<supabase-publishable-key>",
  "GOOGLE_CLIENT_ID": "<ios-oauth-client-id>",
  "GOOGLE_SERVER_CLIENT_ID": "<web-oauth-client-id>"
}
```

iOS 앱의 개인정보처리방침은 한국어 `https://www.curitalk.app/privacy`, 영어 `https://www.curitalk.app/en/privacy`를 기본값으로 사용해요. 배포별로 바꿀 때는 `--dart-define=PRIVACY_POLICY_URL=...`와 `--dart-define=PRIVACY_POLICY_URL_EN=...`을 함께 전달해요. 별도 이용약관을 사용하면 `--dart-define=TERMS_OF_USE_URL=https://...`도 전달해요. 기본 이용약관 링크는 Apple 표준 EULA예요. 앱은 제품 가격을 각 플랫폼 스토어에서 직접 조회하므로 가격용 `dart-define`은 없어요.

Android에서 `google-services.json`을 사용하지 않으면 `GOOGLE_SERVER_CLIENT_ID`가 필요해요. iOS는 `GOOGLE_CLIENT_ID`와 별개로 OAuth 설정의 `REVERSED_CLIENT_ID` URL scheme을 `Info.plist`에 등록해야 실제 로그인이 동작해요. `GOOGLE_SERVER_CLIENT_ID`는 Supabase Google Provider에 등록한 Web OAuth client ID와 같아야 해요.

기본 API 주소는 `http://localhost:8010/api/`예요. `.env.local.json`의 `API_BASE_URL`을 실행 환경에 맞게 변경해요.

```bash
# iOS simulator / macOS
flutter run --dart-define-from-file=.env.local.json

# Android emulator
flutter run --dart-define-from-file=.env.local.json
```

2026-12-05 위젯 v3.13: 큰 위젯의 바구니·토마토 이미지를 기존 150pt에서 최대 200pt로 확대해요. 가용 너비와 제목 여유 공간을 제외한 높이에 맞춰 축소해 제목과 이미지가 겹치지 않아요.


### Android 빌드 기반

2026-12-02: Android 앱 아이콘·시작 화면에 tomatalk 리소스를 적용했어요. 앱 데이터의 클라우드 백업·기기 이전은 제외하고, 로컬 HTTP는 debug에서만 허용해요. 녹음 중 앱을 벗어나면 업로드 없이 취소하고 복귀 후 다시 녹음하도록 안내해요.

릴리스는 `android/key.properties`의 업로드 키가 있어야 빌드돼요. `android/key.properties.example`을 참고하고 실제 파일·키는 커밋하지 않아요. `API_BASE_URL`, `SUPABASE_URL`의 HTTPS 주소와 `SUPABASE_PUBLISHABLE_KEY`, `GOOGLE_SERVER_CLIENT_ID`를 공개 설정 파일에 명시해야 해요. Android 이용약관을 게시한 경우에만 `TERMS_OF_USE_URL`에 해당 HTTPS 주소를 지정해요. 생략하면 상점에 개인정보처리방침 링크만 표시돼요.

```bash
# mobile/ 디렉터리에서 실행해요.
bash scripts/build_android_bundle.sh 1.0.0 1 .env.android.prod.json
```

서명·외부 설정·실기기 확인은 [Android 출시 운영 절차](../docs/OPERATIONS.md#android-릴리스-빌드)를 따라요. Play 결제·Glance 위젯 코드를 포함하며 실제 콘솔·launcher 검증은 남아 있어요.



### Android 홈 위젯 v1.1 — 2026-12-06

홈 화면의 위젯 갤러리에서 **tomatalk · 대화 목록**과 **tomatalk · 오늘의 토마토**를 각각 추가할 수 있어요. 대화 목록은 회원의 최근 대화 3개씩·미확인 점·추천 시작을 제공하고 앱 복귀·목록 갱신 때 동기화해요. 스낵은 기존 소비·페이지 읽기를 유지하며 이미지가 최대 200dp로 커져요. 구현 경계와 실기기 확인은 [대화 위젯 계약](../.agent/_contracts/ANDROID_CONVERSATION_WIDGET.md)과 [스낵 위젯 계약](../.agent/_contracts/ANDROID_SNACK_WIDGET.md)을 참고해요.

Android/iOS 공통 UI와 Play 슬롯 동봉 대화권(슬롯 +1/+3개에 10/30회), 앱 복귀 구매 재처리를 통합했어요. 실제 Play 구매·서명 AAB·launcher 검증은 별도 출시 단계예요.
