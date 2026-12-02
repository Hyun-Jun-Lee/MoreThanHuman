---
title: "Android 출시 준비와 기능 동등성 확보 - Plan"
type: feat
date: 2026-11-25
updated: 2026-12-02
artifact_contract: ce-unified-plan/v1
artifact_readiness: implementation-ready
product_contract_source: ce-plan-bootstrap
execution: code
---

# Android 출시 준비와 기능 동등성 확보 - Plan

> 2026-12-02 갱신 · 저장소 `9367b79`의 `mobile/` 정적 검토 기준이에요. 최신 공통 UI와 Android 전용 미구현 영역을 구분했으며, 실기기 출시 검증 완료를 뜻하지 않아요. 이후 구현·로컬 검증 결과는 문서 마지막 절에 기록했어요.

## Goal Capsule

- **목표:** Android 사용자가 tomatalk에 가입하거나 기존 계정으로 로그인하고, 대화·음성·결제·홈 화면 스낵 위젯을 사용할 수 있는 출시 후보를 만들어요.
- **접근:** 현재 iOS에서 사용하는 공통 Flutter UI를 Android에서도 기준으로 삼고, 화면·입력·뒤로가기 검증을 먼저 수행해요. 이어서 Android 배포 설정, 스토어 결제, Google 로그인, 네이티브 위젯을 보완해요.
- **사용자 지시:** Android는 아직 미배포 상태이므로 기존 Android 설치본과의 호환성을 위한 우회 코드나 데이터 이관을 만들 필요가 없어요. 개발용 설치 데이터 초기화가 필요한 변경도 허용되는 전제예요.
- **권한 범위:** 이 문서는 구현 계획이에요. 현재 요청은 문서 작성이며 앱 구현, 운영 DB 변경, 외부 콘솔 설정 변경, 스토어 공개는 실행하지 않아요.
- **기준:** 사용자 지시 → `AGENTS.md`·`.agent/rules.md` → 활성 계약 → 본 계획 순서로 적용해요. 여기서 제안하는 계약 변경은 해당 구현과 같은 작업 단위에서 반영해요.
- **검증 경계:** 공통 코드·백엔드 변경은 기존 iOS 계정과 구매 원장을 보존해야 해요. Android 미배포는 공통 운영 데이터 초기화 권한을 뜻하지 않아요.
- **외부 의존:** Play Console·Google Cloud·Supabase 설정과 실기기 검증은 해당 단계의 완료 조건이에요. 접근할 수 없으면 준비된 코드와 미검증 항목을 구분하며 출시 완료로 처리하지 않아요.

---

## Product Contract

### Summary

Android를 개발용 runner에서 최신 iOS UI와 기능을 갖춘 배포 가능한 앱으로 정리해요. `MaterialApp.router`·Material 3·Freesentation·공통 토큰으로 구현된 화면을 재사용해요. 홈 추천 모션, 주제 준비, 억양 선택, 여섯 유형 스낵, 앱 내부 미확인 표시까지 검증 범위에 넣고, iOS 전용인 구매·홈 화면 위젯의 Android 경로를 추가해요.

### Problem Frame

현재 Android에는 릴리스 디버그 서명과 Flutter 기본 아이콘이 남아 있어요. 구매 처리와 서버 검증은 Apple 중심이고, Android에서는 상점 진입과 충전 버튼을 숨겨요. 회원 이용 제한을 활성화하면 Android 사용자가 체험 소진 뒤 충전할 수 없어요. Apple만 연결한 기존 회원의 Android 로그인 경로와 Android 홈 화면 위젯도 없어요.

반면 Android용 AAC/M4A 녹음·마이크 권한 요청과 공통 Flutter 화면은 이미 있어요. 작업량은 화면 전체 재개발보다 외부 서비스 연동, 네이티브 기능, 릴리스 검증에 집중돼요.

### Baseline

| 영역 | 저장소에서 확인한 상태 | 계획상 처리 |
|---|---|---|
| 서명 | `mobile/android/app/build.gradle.kts`의 release가 debug 서명을 사용해요 | 업로드 키 기반 배포 설정으로 변경해요 |
| 브랜딩 | Android `ic_launcher.png`는 Flutter 기본 로고예요 | tomatalk 아이콘·시작 화면을 적용해요 |
| 빌드 | AGP 9.0.1, Gradle 9.1.0, Kotlin 2.3.20 설정이에요 | 오래됐다고 가정해 일괄 업그레이드하지 않고 호환 빌드를 먼저 확인해요 |
| 네트워크 | 메인 manifest에 INTERNET이 없지만 고정된 Google 로그인 플러그인이 선언해요 | 현재 통신 불가로 분류하지 않고 앱 소유 권한으로 명시해요 |
| 저장소 | `FlutterSecureStorage`를 쓰며 Android 백업 제외 정책이 없어요 | 백업·기기 이전 경계를 정해요 |
| 인증 | Google 공통 구현, iOS Apple 네이티브 구현이 있어요 | Google 배포 설정을 검증해요. Apple 로그인은 iOS 전용이에요 |
| 결제 | iOS StoreKit 2와 `/billing/apple/*`만 구현돼 있어요 | Play 어댑터와 공통 원장 연동을 추가해요 |
| 음성 | Android AAC/M4A 분기와 단위 테스트가 있어요 | 실제 권한·인코딩·재생·생명주기를 확인해요 |
| 위젯 | `IosSnackWidgetBridge`는 iOS에서만 동작해요 | Android 위젯과 동기화 저장소를 구현해요 |

앱 표시 이름은 이미 `tomatalk`이에요. 아이콘은 이번에도 이미지로 Flutter 로고를 확인했어요. 시작 화면 XML은 기본 배경이고 적응형·단색 아이콘, Android 12 전용 시작 화면 리소스는 없어요. `MainActivity`는 빈 `FlutterActivity`이며 위젯 receiver·OAuth App Link도 아직 없어요. 최소·대상·컴파일 SDK는 Gradle에서 Flutter 값에 위임하므로 `mobile/README.md`의 최소 API 23을 최종 빌드의 확정값으로 취급하지 않아요. INTERNET의 플러그인 선언은 이전 조사 근거이며 현재 release merged manifest 검증은 U1에 남겨요.

2026-12-02 환경에서는 Flutter·Dart가 `/opt/homebrew/bin/`에 있고 `adb`는 PATH에서 찾지 못했어요. SDK·JDK 정상 구성, 빌드·설치·외부 콘솔 상태는 이번 문서 갱신에서 검증하지 않았어요. 기존 문서의 “Flutter·Dart 도구 없음”은 현재 환경에 적용하지 않아요.

### 최신 UI 기준과 Android 작업 구분

아래 경로는 `mobile/lib/` 기준이에요. **공통 구현 있음**은 Android 실기기에서 확인했다는 의미가 아니에요. 화면을 별도로 복제하지 않고 Android에서 확인한 차이를 해당 공통 위젯 또는 플랫폼 경계에서 수정해요.

| 화면·흐름 | 현재 구현과 근거 | Android 작업·완료 기준 |
|---|---|---|
| 공통 레이아웃·하단 탭 | `app/theme/app_theme.dart`, `core/widgets/app_scaffold.dart`, `app/navigation/main_shell.dart`: 밝은 Material 3 테마, 공통 폰트, 홈·내 정보 2개 탭, 탭별 스크롤 보존 | U2: 시스템 바·키보드와 겹치지 않고 탭 재선택·직접 진입·복귀 동작을 유지해요 |
| 시작·동의·회원 안내 | `features/onboarding/`, `features/auth/presentation/ai_consent_dialog.dart`, `main_shell.dart`: 공개 고지 후 게스트 초기화·선택 저장, 홈 안내 → 회원 필수 닉네임 → 지원 플랫폼 배지 선택 | U2: AI 처리 필수 안내·수신자 고지·저장 실패 재시도를 유지해요. Android에 iOS 배지 권한 선택을 띄우지 않아요 |
| 홈·대화 카드 | `features/home/presentation/home_screen.dart`, `widgets/weekly_topic_loop.dart`, `widgets/recent_conversation_card.dart`: 곡선 위 추천 카드 이동·드래그·선택 강조, 최근 대화 5개와 펼침, 스와이프 삭제, 미확인 빨간 1 | U2: 세로 스크롤·가로 드래그·시스템 뒤로가기 제스처 충돌, 축소 동작·큰 글자 정적 목록, 삭제·읽음 후 갱신을 검증해요 |
| Freechat 입력·준비 | `features/topic_prep/presentation/`, `data/api_topic_prep_repository.dart`: 추천 주제 선택, 저장된 준비 카드 조회, 직접 입력·수정 시 생성, 추천 원문 선택 시 요약 생략 | U2: 추천/직접 입력 분기, 준비 방향·질문·번역, 로딩·실패·재시도와 키보드 가림을 확인해요 |
| 억양·롤플레이 | `features/conversation/presentation/widgets/accent_selector.dart`, `features/roleplay_setup/presentation/roleplay_setup_screen.dart`: 미국·영국·호주 국기 이미지 선택, 영어 학습 시 표시, 추천 확인창·주제 입력/준비와 연결 | U2: 작은 화면·큰 글자에서도 국기·국가명·선택 표시와 CTA에 접근하고 선택값이 시작·재시도에 보존돼요. 한국어 학습에는 선택 UI를 숨겨요 |
| 대화·음성·읽음 | `features/conversation/presentation/conversation_screen.dart`, `application/conversation_audio_services.dart`, `core/notifications/badge_sync_controller.dart`: Android AAC/M4A 녹음, 문장별 텍스트·음성, 다시 듣기, 전체 공개 후 읽음 처리 | U2: 마이크·오디오 중단/복귀·입력기·문법 카드·과거 메시지 조회와 읽음을 검증해요. iOS 아이콘 배지와 공통 읽음 처리를 분리해 유지해요 |
| 인앱 스낵 | `features/home/presentation/widgets/language_snack_content.dart`, `application/daily_snack_basket_controller.dart`: 여섯 유형, 의미 우선 카드, 유형 순환·리셋 재추첨, 권한 있는 계정의 무제한 반복 | U2: 긴 한영 본문·예문·번역 스크롤과 닫기, 4·8·12입·재추첨·계정/언어/날짜 전환을 확인해요 |
| 내 정보·상점 | `features/profile/presentation/profile_screen.dart`, `features/billing/paywall_screen.dart`: 공통 프로필·학습 언어·닉네임, iOS 전용 잔액/상점 진입, 토마토 상품 선택과 하단 구매 버튼 | U5: 기존 상품 선택 UI를 Play 가격·상태에 연결하고 잔액·부족 CTA까지 열어요. 버튼 표시만 바꾸지 않아요 |
| 홈 화면 위젯 | `core/storage/snack_widget_bridge.dart`: iOS만 read/write/clear, 당일 묶음·후보·무제한 권한 공유 | U7: Android 네이티브 저장소·위젯은 신규 구현이에요. 최신 스낵 규칙과 본문 페이지 분할까지 포함해요 |

현재 U1–U8 중 Android 완료 증거가 확보된 단위는 없어요. U2의 공통 UI·음성 로직은 구현돼 있고 Android 적합성 검증과 발견된 차이 수정이 남아 있어요. 이 절의 Play·위젯 현황은 구현 시작 전 기준이에요. Android Apple 로그인(U3)은 이후 사용자 결정으로 제외했어요.

### Requirements

**출시 기반**

- R1. 배포용 서명으로 APK/AAB를 생성하고 Play 내부 테스트 설치본에서 앱을 실행할 수 있어야 해요.
- R2. 앱 아이콘·OS 시작 화면·앱 표시 이름을 tomatalk으로 통일해요. 서비스 비밀과 업로드 키는 앱·저장소에 포함하지 않아요.
- R3. 백업 복원이나 기기 이전으로 사용할 수 없는 암호화 데이터가 돌아오지 않도록 해요. 서버 계정 데이터는 재로그인으로 복구하고 일일 스낵 진행은 기존처럼 기기 단위로 유지해요.

**인증과 공통 기능**

- R4. Google 로그인·게스트 회원 전환·로그아웃·재로그인이 Android 릴리스 설치본에서 동작해야 해요.
- R5. Android는 Google 로그인과 게스트 이용을 제공해요. Apple 로그인은 iOS에만 유지하고 Android 계정 이동은 이번 범위에서 제외해요.
- R6. 위 최신 UI 기준의 공통 화면·상태·문구·에셋과 대화·추천·문법 피드백·스낵·음성 녹음·문장별 재생이 Android에서 동작해야 해요. 권한 거절, 시스템 뒤로가기, 키보드, 앱 중단·복귀에서도 사용자가 복구할 수 있어야 해요. 홈 미확인 표시·공통 읽음, 영어 억양 선택, 스낵 재추첨·권한별 반복도 포함해요.

**결제와 계정 원장**

- R7. 회원이 Google Play에서 기존과 같은 슬롯·대화권 다섯 상품을 반복 구매할 수 있어야 해요. 가격은 현재 스토어 조회 결과를 표시해요.
- R8. 검증된 구매에만 정확히 한 번 지급하고, 계정 변경·중복 요청·앱 종료·서버 재시작으로 중복 지급하거나 지급을 잃지 않아요. pending·취소 상태에서는 지급하지 않아요.
- R9. Play 환불·취소·계정 삭제 후 지연 요청이 원장에 일관되게 반영돼야 해요. 기존 Apple 원장·tombstone·환불 처리는 유지해요.
- R10. Android에서도 잔액과 상점 진입점을 제공해요. 회원 제한을 켠 상태에서 소진 안내부터 충전·대화 재개까지 검증해요.

**홈 화면 위젯**

- R11. 회원 전용 Android 스낵 위젯에서 토마토 꺼내기·한입 소비·카드 페이지 이동·닫기를 제공해요. 기본 하루 12개, 토마토 3개 × 4입과 여섯 유형 순환을 유지해요. 앱에서 확인한 무제한 반복 권한이 있으면 12번째 카드를 닫은 뒤 공유 후보로 새 묶음을 추첨해요. 긴 본문·예문·번역을 잘라 버리지 않아요.
- R12. 앱·여러 위젯의 진행이 동일 기기에서 일치해야 해요. 계정·학습 언어·현지 날짜·운영 reset 변경 뒤 오래된 쓰기가 새 상태를 덮지 않아야 해요.

### Scope Boundaries

- 포함: R1–R12, 관련 문서·API 계약·테스트·출시 운영 절차예요.
- 제외: 구독 상품, 웹 결제, 푸시 알림, Android 미확인 답변 배지, 여러 기기 간 실시간 대화·스낵 진행 동기화, 전면 UI 재설계예요.
- [iOS 미확인 배지 계약](../../.agent/_contracts/IOS_UNREAD_BADGE.md)의 **OS 아이콘 배지·권한·설정만 제외**해요. 이미 공통 구현에 포함된 홈 대화 카드의 미확인 표시와 전경 답변 읽음 처리는 R6에 포함해요. `BadgeSyncController`를 Android에서 통째로 비활성화하지 않아요. `IOSBadgeBridge.permission()`의 unsupported 경계와 대화 표시·오디오를 차단하지 않는 읽음 처리를 유지해요.
- 기존 Android 테스트 설치 데이터의 마이그레이션은 제외하지만, 공통 서버와 iOS 데이터의 하위 호환은 유지해요.

---

## Planning Contract

### Assumptions

- 전체 업데이트 완료 범위에는 Play 결제·위젯을 포함해요. 먼저 내부 테스트 가능한 앱을 만들고 기능을 순서대로 추가해요. 공개 출시 범위를 임의로 줄이지 않아요.
- Android application ID는 우선 `com.morethanhuman.curitalk`을 유지해요. 미배포라 변경은 가능하지만 내부 식별자를 바꾸는 일은 사용자 기능 개선과 무관하고 OAuth·상품 설정 변경을 늘려요. 변경 요청이 생기면 최초 Play 등록 전에 일괄 반영해요.
- Android 최소 버전은 현재 문서의 API 23을 기준으로 시작해요. 선택한 Flutter·플러그인·Glance의 요구가 이를 높여야 한다면 지원 기기 범위 변경으로 기록하고 확정한 뒤 반영해요.
- 상용 배포용 계정·상품·가격·인증서·콜백 도메인의 실제 값은 문서에 만들거나 추측하지 않아요. 아래 설계는 이 값 없이 진행할 수 있고 외부 통합 검증 전에 운영자가 제공해야 해요.

### Key Technical Decisions

- KTD1. **Android 배포 설정을 명시해요.** R1–R3에 따라 개발·운영 공개 설정을 분리하고 release에서 debug 서명으로 되돌아가는 fallback을 제거해요. Flutter SDK와 Java/Gradle 조합은 실제 성공한 버전을 운영 문서에 고정해요. SDK 상향은 필요한 호환 변경만 수행해요.
- KTD2. **비밀 저장소와 기기 전용 상태를 백업에서 제외해요.** R3에 따라 cloud backup과 device-to-device transfer를 모두 다뤄요. 초기 정책은 앱 데이터 백업 비활성화와 해당 Android 버전의 추출 제외 규칙을 함께 적용하는 것이에요. 복원 시 서버 데이터와 로컬 진행의 차이를 안내해요. [사용 중인 보안 저장소의 안내](https://pub.dev/packages/flutter_secure_storage/versions/10.3.1)를 기준으로 검증해요.
- KTD3. **Android Apple 로그인은 제외해요.** 2026-12-02 사용자 결정이에요. Android OAuth·Services ID·App Link를 추가하지 않으며 iOS 네이티브 로그인은 유지해요.
- KTD4. **스토어 검증과 자원 지급을 분리해요.** R7–R9에 따라 Apple/Play 검증 결과를 공통 입력으로 정규화하고 기존 `CreditLedger`의 잠금·지급 로직을 재사용해요. 새로운 결제 중계 SaaS는 도입하지 않아요. 상품 매핑을 Apple 모듈 밖으로 옮기고 스토어 상품 ID와 지급 자원을 분리해요.
- KTD5. **Play 소비 처리는 서버 한 곳이 소유해요.** R8에 따라 클라이언트 자동 소비를 끄고 서버 검증·원장 지급 commit 뒤 Play consume을 수행해요. 지급과 소비 사이 실패를 복구할 영속 작업을 함께 저장해요. Android에서 iOS `completePurchase` 흐름을 그대로 재사용하거나 양쪽이 중복 소비하지 않아요. [Play의 서버 검증·소비 권고](https://developer.android.com/google/play/billing/security)에 맞춰요.
- KTD6. **구매 식별자와 삭제 차단 기록을 스토어별로 구분해요.** R9에 따라 기존 Apple 거래를 보존하는 추가 migration을 사용해요. Play token을 기존 128자 transaction ID 칼럼에 넣지 않아요. `provider`와 검증 식별자의 충돌 없는 키를 정의하고 기존 Apple tombstone 조회도 계속 지원해요. 원본 token은 서버 재조회·소비에 필요한 동안만 접근이 제한된 저장소에 보관해요.
- KTD7. **Play 알림은 상태 재조회의 계기로 사용해요.** R8–R9에 따라 인증된 Pub/Sub 전달을 받아 Google API로 상태를 재확인해요. 구매 완료 알림이 앱 검증 요청보다 먼저 도착해도 검증된 귀속 계정으로 같은 멱등 지급 경로를 실행해요. 원장 반영·재시도 예약이 영속화되기 전에 성공 응답하지 않아요. RTDN 누락을 복구하는 Voided Purchases 재조회와 소비 재시도 작업을 운영해요. 알림 본문만으로 지급하거나 회수하지 않아요.
- KTD8. **Android 위젯은 Kotlin·Jetpack Glance로 구현해요.** R11–R12에 따라 Flutter MethodChannel로 앱과 연결하고 앱 전용 저장소에서 위젯 상태를 원자적으로 갱신해요. iOS App Group 구현은 유지해요. 단순 화면 링크가 아니라 위젯 안에서 학습하는 동작을 제공해요. [Glance 상태 관리](https://developer.android.com/develop/ui/compose/glance/glance-app-widget)를 따르되 앱 도메인의 상태 규칙은 계약으로 별도 정의해요.
- KTD9. **Android에서는 네이티브 저장소가 위젯과 앱의 당일 진행 변경을 직렬화해요.** R12에 따라 초기 콘텐츠 seed 이후 앱도 소비·닫기·reset을 명령으로 전달하고 적용된 스냅샷을 받아요. Flutter의 전체 스냅샷 덮어쓰기로 두 쓰기 주체를 만들지 않아요. 명령은 scope generation·revision·재전송 식별자로 중복과 오래된 이벤트를 구분해요.

### High-Level Technical Design

**결제 경계와 처리 순서**

```mermaid
sequenceDiagram
    participant App as Flutter Android
    participant Play as Google Play
    participant API as Billing API
    participant DB as Common Ledger
    participant Worker as Recovery Worker
    App->>Play: 회원 식별자를 연결한 구매
    Play-->>App: 구매 상태와 token
    App->>API: 본인 Bearer와 token 검증 요청
    API->>Play: 구매 상태와 귀속 계정 검증
    API->>DB: 한 번 지급하고 소비 재시도 작업 저장
    API->>Play: 소비 처리
    API-->>App: 지급 상태와 서버 잔액
    Worker->>DB: 미완료 소비 작업 조회
    Worker->>Play: 재조회 후 안전한 재시도
    Play->>API: 인증된 RTDN
    API->>Play: 최신 상태 조회
    API->>DB: 중복 없이 환불 또는 상태 반영
```

**Play 구매 상태**

```mermaid
stateDiagram-v2
    [*] --> Pending
    Pending --> Cancelled: 결제 취소
    Pending --> Verified: 구매 완료와 서버 검증
    Verified --> Delivered: 원장 지급 commit
    Verified --> Suppressed: 삭제 또는 선행 환불 기록
    Delivered --> ConsumeRetry: 소비 실패
    ConsumeRetry --> Consumed: 재시도 성공
    Delivered --> Consumed: 소비 성공
    Delivered --> Refunded: 환불 확인
    ConsumeRetry --> Refunded: 환불 확인
    Consumed --> Refunded: 환불 확인
```

`Suppressed`는 검증된 거래를 지급 없이 종료한 결과예요. 삭제·환불 상태별 스토어 처리 여부는 U6에서 확정한 규칙을 따르며, 소유권을 검증하지 못한 token은 소비하지 않아요. 소비 재시도 실패가 이미 지급한 잔액을 다시 지급하는 이유가 되지 않아요.

**위젯 상태 소유권**

```mermaid
flowchart TB
    Flutter[Flutter 스낵 컨트롤러] -->|seed 또는 상태 명령| Bridge[Android MethodChannel]
    Widget[여러 Glance 위젯] -->|상태 명령| Store[원자적 네이티브 상태 저장소]
    Bridge --> Store
    Store -->|적용된 revision| Flutter
    Store -->|전체 인스턴스 갱신| Widget
```

위젯 저장소에는 인증 토큰을 넣지 않아요. scope는 계정·학습 언어·현지 날짜·reset·재추첨 묶음 세대를 포함해요. 로그아웃은 세대를 먼저 폐기하고 데이터를 지워 지연 명령을 거절해요. 날짜 rollover는 다음 갱신·사용자 동작에서도 검사하며, OS가 자정 작업을 정확한 시각에 실행한다고 가정하지 않아요.

### Sequencing

1. U1로 빌드·설치 기반을 확보하고 U2에서 최신 공통 UI의 Android 화면·동작 차이를 먼저 확인·수정해요. U2 결과를 화면별 캡처·시나리오로 남겨 UI 업데이트를 검토할 수 있게 해요. 결제·위젯 전체 완료까지 UI 검증을 미루지 않아요.
2. U4 결제 원장, U7 위젯은 U1 기반에서 각각 진행할 수 있어요. 공통 auth·home·app 파일 변경은 순서를 정해 충돌을 피해야 해요.
3. U4 이후 U5 클라이언트와 U6 복구·환불을 연결해요. U5만 완료한 상태를 결제 출시 준비 완료로 보지 않아요.
4. U8에서 모든 흐름과 iOS 회귀를 검증해요. 공개 배포는 별도 실행 지시를 받아 수행해요.

---

## Implementation Units

### U1. Android release foundation

**목표·요구사항:** 배포용 빌드와 브랜드·저장소 설정을 확보해요. R1–R3, KTD1–KTD2를 구현해요. 선행 의존성은 없어요.

**대상 파일:** `mobile/android/app/build.gradle.kts`, `mobile/android/settings.gradle.kts`, `mobile/android/gradle.properties`, `mobile/android/gradle/wrapper/gradle-wrapper.properties`, `mobile/android/app/src/main/AndroidManifest.xml`, `mobile/android/app/src/debug/AndroidManifest.xml`, `mobile/android/app/src/main/res/`, `mobile/.gitignore`, `mobile/lib/core/config/app_config.dart`, 새 `mobile/scripts/build_android_bundle.ps1`, `mobile/README.md`, `docs/OPERATIONS.md`예요.

**접근:**

1. 현재 의존성으로 debug와 release 빌드를 먼저 확인하고 호환 문제가 입증된 도구만 조정해요. Kotlin 플러그인 명시 여부만으로 빌드 오류를 단정하지 않아요.
2. 업로드 키와 Play App Signing을 구분해 운영 절차를 만들어요. 필수 서명·운영 공개 설정 누락은 빌드 실패로 처리해요. 버전명과 versionCode를 명시적으로 전달하도록 해요.
3. 메인 INTERNET·RECORD_AUDIO 권한과 최소 SDK를 확인해요. 로컬 HTTP 예외가 필요하면 debug 범위에만 두고 release는 HTTPS를 사용해요.
4. 기존 iOS 원본을 이용해 Android 레거시·적응형·단색 아이콘을 만들고 Android 12 이상 시작 화면과 이전 버전의 배경을 맞춰요. Flutter 스플래시와 겹쳐 보이는 과정도 확인해요.
5. 백업·추출 규칙을 Android 버전별로 적용하고 release에서 사용되는 약관·개인정보 URL을 확인해요. Android에 Apple EULA를 기본 약관으로 노출하지 않도록 배포 설정을 분리해요.

**검증:** 설정을 그대로 복제하는 단위 테스트는 추가하지 않아요. 서명된 설치본의 인증서·패키지명·권한·SDK·네이티브 라이브러리를 확인하고 아이콘·시작 화면을 실제 launcher에서 확인해요. 재설치·백업 복원·기기 이전에서 로컬 암호화 상태가 잘못 복원되지 않는지 확인해요. 배포 시점의 Play target API·Billing Library·16KB 페이지 크기 요구는 공식 문서와 최종 AAB로 확인해요.

### U2. Current UI parity, Google authentication and Android flows

**목표·요구사항:** 최신 공통 UI와 Google 로그인·회화 기능의 Android 릴리스 동작을 확보해요. R4·R6을 구현해요. **의존성:** U1. 위 최신 UI 표를 화면별 체크리스트로 사용해요.

**대상 파일:** `mobile/lib/features/auth/data/google_identity_service.dart`, `mobile/lib/features/auth/application/auth_controller.dart`, `mobile/lib/features/conversation/application/conversation_audio_services.dart`, `mobile/lib/features/conversation/presentation/conversation_screen.dart`, `mobile/lib/app/router/app_router.dart`, `mobile/lib/app/app.dart`, `mobile/lib/core/widgets/`, `mobile/README.md`예요. 테스트는 기존 `mobile/test/features/auth/application/auth_controller_test.dart`, `mobile/test/features/conversation/application/conversation_audio_services_test.dart`, `mobile/test/features/conversation/presentation/conversation_screen_test.dart`와 새 `mobile/integration_test/android_core_flows_test.dart`에 배치해요.

UI 검토·필요시 수정 대상에는 `mobile/lib/app/navigation/main_shell.dart`, `mobile/lib/app/theme/`, `mobile/lib/features/home/presentation/`, `mobile/lib/features/topic_prep/presentation/`, `mobile/lib/features/roleplay_setup/presentation/`, `mobile/lib/features/profile/presentation/`, `mobile/lib/core/notifications/badge_sync_controller.dart`도 포함해요. 기존 `mobile/test/app/navigation/main_shell_test.dart`, `mobile/test/features/home/presentation/`, `mobile/test/features/topic_prep/presentation/`, `mobile/test/features/roleplay_setup/presentation/`, `mobile/test/core/notifications/`의 시나리오를 확장해요. 현재 `integration_test` 의존성과 디렉터리는 없으므로 새 기기 테스트를 도입하는 단위에서 `mobile/pubspec.yaml`·`pubspec.lock`과 실행 환경을 함께 준비해요.

**접근:** Google Cloud에 패키지명과 debug·업로드 키·Play 앱 서명의 필요한 SHA를 구분해 등록해요. Web OAuth ID와 Supabase 설정을 일치시키고 `google-services.json` 도입을 필수로 만들지 않아요. 기존 Android AAC/M4A 경로는 유지해 실제 문제를 재현한 부분만 수정해요. 녹음 중 앱이 비활성화되면 녹음을 취소하고 복귀 후 재입력을 안내하는 정책으로 정리해요. 재생·전송의 중단은 기존 서버 상태 조회와 재시도 흐름을 사용해요.

화면 비교는 같은 데이터·언어·글자 배율에서 수행해요. 공통 토큰·카드·폰트·에셋은 유지하고 Android 시스템 바, edge-to-edge, IME, 시스템 뒤로가기에서 발생하는 차이를 고쳐요. 현재 `AppScaffold`는 SafeArea와 키보드 resize를 제공하지만 개별 `Scaffold`·dialog·bottom sheet까지 모두 보호된 것으로 가정하지 않아요. `PopScope`가 일부 경로에 있다는 이유만으로 시스템 뒤로가기나 predictive back이 검증됐다고 표시하지 않아요. `ThemeData.platform`을 iOS로 강제해 동등성을 맞추지 않아요.

**테스트 시나리오:**

1. 첫 설치 → 온보딩 → 게스트 대화 → Google 회원 전환에서 게스트 기록을 보존해요.
2. 로그인 취소·네트워크 오류·기존 회원 충돌 이후 재시도로 정상 진입해요.
3. 마이크 최초 허용·거절·반복 거절·설정에서 허용을 각각 처리하고 잘못된 빈 파일을 전송하지 않아요.
4. 녹음 → STT → 문장별 TTS → 다시 듣기가 이어지고 화면 이탈 후 녹음·재생 자원이 정리돼요.
5. 시스템 뒤로가기·제스처·키보드 열기·닫기·큰 글꼴·화면 회전에서 입력과 하단 버튼에 접근할 수 있어요.
6. 앱 중단·네트워크 단절·프로세스 종료 후 이미 확정된 대화를 중복 전송하지 않고 서버 상태로 복구해요.

7. 홈 추천 모션·가로 드래그·선택 확인과 로딩 중 중복 시작 차단, 탭 복귀·당겨서 새로고침, 최근 대화 펼침·스와이프 삭제가 동작해요. 모션 감소·큰 글자에서는 정적 추천 목록과 접근성을 확인해요.
8. 추천 주제를 그대로 선택하면 저장된 준비 카드를 읽고 요약 UI를 생략해요. 문구를 수정하면 생성 경로·요약을 사용해요. 주제 입력·준비·롤플레이·추천 확인의 억양 선택과 실패 재시도 보존을 확인해요.
9. 여섯 유형 스낵의 의미 우선 구성·긴 본문·예문/번역·닫기가 작은 화면과 큰 글자에서도 접근 가능해요. 권한 없는 12회 소진과 권한 있는 반복, 운영 리셋·언어 변경·자정·오프라인 재진입을 구분해 확인해요.
10. 회원의 홈 미확인 표시는 답변 전체 공개 후 읽음·목록 갱신으로 사라져요. 백그라운드·가려진 화면·부분 공개는 읽음으로 처리하지 않고 읽음 실패가 대화·음성을 막지 않아요. Android에서는 OS 배지 선택·설정과 native 호출을 실행하지 않아요.
11. 동의 안내의 필수 표시·수신자 고지·링크 열람·저장 재시도와 회원 닉네임 순서를 확인해요. 한국어·영어 UI, 게스트·회원·소진 상태에서 팝업의 뒤로가기와 키보드 닫기가 사용자 선택을 잘못 완료하지 않아요.

**완료 증거:** Play 내부 테스트 설치본의 Google 로그인과 두 종류 이상의 Android 실기기에서 UI·음성·내비게이션 시나리오 결과를 남겨요. 홈·준비·롤플레이·대화·스낵·내 정보의 같은 상태에 대한 iOS/Android 캡처와 발견한 차이의 수정 결과를 연결해요. mock 단위 테스트 통과만으로 완료하지 않아요.

### U3. Android Apple 로그인 — 범위 제외

2026-12-02 사용자 결정으로 Android Apple 로그인은 구현·출시 범위에서 제외해요. Android는 Google과 게스트만 제공하고 iOS Apple 네이티브 로그인은 유지해요. Android OAuth 코드·콜백 페이지·App Link·관련 설정과 테스트를 제거했어요. Apple만 연결한 회원의 Android 계정 이동은 제공하지 않으며 이메일 자동 병합을 추가하지 않아요.

### U4. Store-neutral ledger and Google Play verification

**목표·요구사항:** Play 구매를 안전하게 검증하고 기존 원장에 한 번 지급해요. R7–R9, KTD4–KTD6을 구현해요. **의존성:** U1의 패키지명 확정.

**대상 파일:** `backend/domains/billing/service.py`, `router.py`, `schemas.py`, `apple.py`, 새 `google_play.py`·`products.py`, `backend/shared/billing_models.py`, `credit_ledger.py`, `billing_tombstones.py`, `backend/config.py`, 새 `backend/alembic/versions/*_google_play_billing.py`예요. 테스트는 기존 `backend/tests/domains/billing/`와 새 `test_google_play_gateway.py`, `backend/tests/alembic/test_google_play_billing_migration.py`에 배치해요.

**접근:**

1. provider별 거래·알림·tombstone 식별 규칙을 계약에 먼저 정의해요. 기존 Apple 데이터에는 Apple provider를 채우고 잔액·FK·중복 방지 효력을 보존해요. `credit_lots.source`에 Play 출처를 추가해요.
2. 회원 Bearer로 구매 귀속 식별자를 발급하고 Play의 obfuscated account 식별자에 연결해요. 앱 구매 시작 전에 서버에 식별자·키 버전과 회원의 매핑을 보관해 RTDN만으로도 귀속 계정을 찾을 수 있게 해요. 앱 요청이 있으면 그 회원과도 비교하며 raw user ID를 스토어에 보내지 않아요. 키 회전 후 기존 매핑을 유지하고 삭제 때는 회원 연결을 제거한 뒤 재지급 방지용 HMAC 기록만 남겨요.
3. 제안 API `POST /api/billing/google/verify/`는 token을 받아 서버 자격 증명으로 Google 구매 상태를 조회해요. 앱 패키지·상품·구매 상태·수량·귀속 계정을 확인하고 클라이언트 가격·상품 주장만으로 지급하지 않아요. 초기 Play 상품은 다중 수량 구매를 끄고 허용 수량을 서버에서도 검증해요.
4. 기존 profile 잠금과 원장 트랜잭션 안에서 중복 확인·지급·소비 작업 저장을 수행해요. 외부 API 호출은 DB 잠금을 잡은 채 기다리지 않아요. 조회 이후 상태 변화는 U6의 환불 경로로 정정해요.
5. 서버 consume 성공 여부와 지급 여부를 별도 상태로 반환해요. 지급이 완료됐다면 소비 재시도 중에도 같은 구매를 다시 지급하지 않아요. Apple API 응답 계약은 유지해요.

**테스트 시나리오:**

1. 다섯 상품이 각각 정확한 슬롯·대화권을 지급해요.
2. 같은 token의 동시 요청·재시도·서로 다른 API 요청 ID에서 한 번만 지급돼요.
3. 게스트·다른 회원·잘못된 패키지·상품·수량·pending·취소 구매는 지급하지 않아요.
4. Google 조회 실패·DB rollback·응답 유실에서 원장과 소비 작업이 모순되지 않아요.
5. 기존 Apple 데이터가 있는 DB의 migration 전후 잔액·거래·환불 방지 효력이 같아요. Apple/Play 외부 식별자가 같아도 충돌하지 않아요.
6. PostgreSQL에서 구매·발화·계정 삭제 경쟁을 검증해요. SQLite 테스트로 잠금 검증을 대체하지 않아요.

**완료 증거:** 기존 Apple 회귀 테스트와 Play 어댑터·migration 테스트가 통과하고 Play 테스트 구매를 서버에서 검증할 수 있어요.

### U5. Android store UI and purchase recovery

**목표·요구사항:** Android에서 구매부터 충전 후 대화 재개까지 연결해요. R7·R8·R10, KTD4–KTD5를 구현해요. **의존성:** U2·U4.

**대상 파일:** `mobile/lib/features/billing/billing_controller.dart`, `billing_repository.dart`, `paywall_screen.dart`, 새 `store_purchase_service.dart`, `mobile/lib/features/profile/presentation/profile_screen.dart`, `mobile/lib/features/conversation/presentation/conversation_access_dialog.dart`, `conversation_screen.dart`, `mobile/lib/app/app.dart`, `mobile/pubspec.yaml`·`pubspec.lock`예요. 테스트는 새 `mobile/test/features/billing/billing_controller_test.dart`·`store_purchase_service_test.dart`와 기존 `paywall_screen_test.dart`에 배치해요.

**접근:** 플랫폼 조건을 제거하는 대신 StoreKit/Play 구매 어댑터를 분리해요. 현재 `in_app_purchase`를 유지하고 직접 사용하는 Android API 패키지는 명시적 의존성으로 선언해요. 앱 시작·복귀에 미처리 Play 구매를 조회하고 서버 결과로 잔액을 갱신해요. 구매 시작 계정과 현재 세션을 구분하며 서버가 귀속을 최종 판단해요. Android 상점·잔액·한도 초과 CTA를 활성화하고 스토어를 사용할 수 없는 기기에는 구매 불가 이유와 재시도를 보여줘요.

현재 iOS 조건은 `app.dart`의 구매 구독·복귀 재시도, `billing_controller.dart`의 초기화·구매, `paywall_screen.dart`의 구매 가능 여부, `profile_screen.dart`의 잔액/상점 카드, `conversation_access_dialog.dart`와 `conversation_screen.dart`의 충전 진입에 나뉘어 있어요. 모든 진입점을 같은 스토어 지원 상태에 연결해요. 최신 상점의 토마토 상품 선택·선택 표시·하단 고정 구매 CTA·구매 중 뒤로가기 차단·목적별 스크롤은 재사용하고 Android 시스템 하단 영역과 큰 글자에서 검증해요.

**테스트 시나리오:**

1. 슬롯 부족·대화권 소진에서 해당 상품으로 이동하고 구매 후 바로 대화를 재개해요.
2. pending·사용자 취소·상품 조회 실패·Play 미지원 기기에서 지급 완료로 표시하지 않아요.
3. 결제 승인 직후 종료·서버 지급 직후 응답 유실·소비 재시도 후 복귀에도 잔액이 한 번만 늘어요.
4. 구매 중 로그아웃하거나 다른 회원으로 바꾸면 그 회원에게 지급·성공 알림을 전달하지 않아요.
5. 같은 소비성 상품을 두 번 정상 구매하면 두 거래를 각각 지급해요. 소비가 끝난 상품의 재설치 복구는 스토어 재지급이 아니라 서버 잔액 조회예요.
6. iOS에서 기존 StoreKit 미완료 거래 처리와 terminal 이후 완료 규칙이 그대로 동작해요.

**완료 증거:** Play 내부 테스트 트랙에서 다섯 상품과 장애 복구를 검증해요. U6까지 완료하기 전에는 유료 출시 준비 완료로 처리하지 않아요.

### U6. Play notifications, refunds and deletion

**목표·요구사항:** 앱 실행 여부와 무관하게 결제 수명주기를 복구해요. R8–R9, KTD5–KTD7을 구현해요. **의존성:** U4.

**대상 파일:** `backend/domains/billing/google_play.py`, `service.py`, `router.py`, `backend/domains/auth/deletion.py`, 공통 결제 모델·tombstone, 새 `backend/scripts/reconcile_google_play_purchases.py`, 운영 실행 스크립트예요. 테스트는 새 `backend/tests/domains/billing/test_google_play_notifications.py`, `backend/tests/scripts/test_reconcile_google_play_purchases.py`, 기존 billing concurrency·account deletion 테스트를 사용해요.

**접근:**

1. 제안 RTDN 경로 `/api/billing/google/notifications/`에서 Pub/Sub OIDC의 서명·issuer·audience·허용 서비스 계정을 검증해요. 반복·역순 알림은 provider별 식별자로 처리해요.
2. 구매 완료 RTDN은 검증된 귀속 매핑으로 U4의 공통 지급 경로를 실행해 앱 미재실행 상태에서도 처리해요. 귀속을 찾지 못하면 추측해 지급·소비하지 않고 보류해요. 환불은 해당 거래의 슬롯 전체와 대화권 lot의 미사용분을 회수해요. 슬롯 초과는 새 생성만 제한하고 기존 대화의 열람과 잔여 대화권을 이용한 발화는 유지해요. 지급 전 환불은 차단 기록을 남겨 이후 앱 검증이 지급하지 않도록 해요.
3. 미완료 소비 작업과 Voided Purchases 조회를 주기 작업으로 복구해요. 성공한 조회 범위만 cursor를 전진시키고 중첩 조회·중복 제거로 재시작을 처리해요. 마지막 성공 시각·재시도 횟수·장기 미완료 작업을 관측해요.
4. 삭제 전에 provider별 구매·계정 차단 기록을 남겨요. 삭제 뒤 원본 계정/token을 영구 보관하지 않아요. 진행 중 스토어 종료에 필요한 최소 자료는 삭제 작업과 수명주기를 연결해 제한적으로 보관하고 종료 후 제거해요. 삭제 후에도 이미 받은 token으로 새 계정에 지급하지 않아요.
5. 타 계정 token을 임의로 소비하는 공개 API를 만들지 않아요. 삭제된 거래의 지급 없는 종료도 Google 검증과 기존 귀속·삭제 기록이 일치할 때만 처리해요.

**테스트 시나리오:**

1. 위조·잘못된 audience의 알림은 거절하고 정상 중복 알림은 한 번만 반영해요.
2. 환불이 지급 전·지급 후·소비 재시도 중 도착해도 최종 잔액과 회수량이 일치해요.
3. 소비 실패 뒤 서버 재시작·작업 중복 실행으로 추가 지급하지 않아요.
4. 알림 누락·Google API 장애 뒤 재조회가 빠진 환불을 복구해요.
5. 삭제와 구매 검증이 동시에 실행되거나 HMAC 키가 회전해도 재지급하지 않아요.
6. 삭제 후 지연 요청에서 다른 계정 정보를 노출하지 않고 최소 감사 기록만 남겨요.
7. 구매 승인 직후 앱이 종료돼 검증 요청이 없더라도 구매 완료 RTDN으로 한 번 지급·소비해요. 뒤늦은 앱 요청은 같은 결과를 반환해요.

**완료 증거:** 테스트 구매의 소비·환불과 작업 재시작을 실제 테스트 환경에서 확인해요. 재시도 주기·경보·수동 복구 절차를 `docs/OPERATIONS.md`에 기록해요.

### U7. Android snack widget

2026-12-02 연동 기준: [스낵 계약](../../.agent/_contracts/LANGUAGE_SNACKS.md)의 여섯 유형과 단일 관용 표현 payload, 유형 순환·후보 재추첨·무제한 반복을 지원해야 해요. 모든 카드가 items 두 개라는 가정을 두지 않아요. [iOS 위젯 v2.18](../../.agent/_contracts/IOS_SNACK_WIDGET.md)의 의미 우선·예문/번역 결합·본문을 보존하는 페이지 분할을 Android 크기에 맞춰 제공해요.

**목표·요구사항:** 앱과 같은 하루 진행을 사용하는 Android 홈 화면 위젯을 제공해요. R11–R12, KTD8–KTD9를 구현해요. **의존성:** U1·U2. 결제 구현과 독립적이에요.

**대상 파일:** `mobile/lib/core/storage/snack_widget_bridge.dart`, `mobile/lib/features/home/application/daily_snack_basket_controller.dart`, `mobile/lib/features/auth/data/account_local_data.dart`, `mobile/android/app/src/main/kotlin/com/morethanhuman/curitalk/MainActivity.kt`, 새 `.../snackwidget/`의 Glance 위젯·receiver·store, Android manifest·위젯 리소스·Gradle 설정, 새 `.agent/_contracts/ANDROID_SNACK_WIDGET.md`예요. 테스트는 기존 `mobile/test/features/home/application/daily_snack_basket_controller_test.dart`, 새 `mobile/test/core/storage/snack_widget_bridge_test.dart`, `mobile/android/app/src/test/kotlin/com/morethanhuman/curitalk/snackwidget/SnackWidgetStoreTest.kt`, `mobile/android/app/src/androidTest/kotlin/com/morethanhuman/curitalk/snackwidget/SnackWidgetIntegrationTest.kt`를 사용해요.

**접근:**

1. iOS 스낵 위젯 계약의 콘텐츠·회원 경계를 재사용하되 Android 크기와 갱신 제한을 새 계약에 명시해요. 중간·큰 크기에 대응하는 반응형 레이아웃을 제공하고 launcher별 최소 크기를 검증해요. 후보·반복·새 묶음 동기화는 기존 `mobile/lib/features/home/domain/daily_snack_basket.dart`, `mobile/lib/features/home/data/snack_basket_reset_repository.dart`도 함께 검토해요.
2. 앱과 위젯의 모든 진행 명령을 같은 네이티브 저장소에서 원자적으로 적용해요. 여러 위젯이 한 스냅샷을 공유하며 화면의 오래된 revision에서 온 탭은 재적용하지 않고 최신 화면으로 갱신해요. Flutter 저장은 복귀·재시작용 mirror로만 사용해요. 현재 bridge의 read/write/clear와 Flutter 선저장 흐름은 KTD9의 명령 저장소가 아니에요. Android용 명령·반환 스냅샷 인터페이스를 정의하고 iOS 저장 경로는 유지해요. 같은 날짜·reset ID 안의 반복 재추첨도 별도 묶음 세대로 구분해요.
3. 콘텐츠 seed는 동일 scope의 진행을 덮지 않아요. 날짜·계정·언어 전환은 새 세대를 만들고 운영 reset ID가 바뀌면 명시적으로 진행을 초기화해요. 단순한 소비 수 최댓값 병합은 사용하지 않아요.
4. 앱이 전달한 `basket.candidates`의 유형별 최대 5개·총 30개 후보에서 여섯 유형을 두 번 순환하는 12개 묶음을 추첨해요. 날짜 변경과 `unlimited_replay_enabled`가 true인 12번째 카드 닫기 때 재추첨하며, 후보가 없으면 기존 12개를 사용해요. 누락 유형·한 개뿐인 유형은 공통 스낵 계약대로 처리해요. 앱이 이미 당일 묶음을 준비했다면 유지하고 위젯에서 만든 새 묶음·순서·소비 수는 앱 복귀 시 함께 반영해요. 위젯은 서버를 직접 조회하지 않으며 권한 필드가 없는 스냅샷은 반복을 허용하지 않아요. 로그아웃·삭제·게스트 전환은 모든 위젯을 비활성화하고 지연 쓰기를 폐기해요.
5. 자정·기기 재시작·시간대 변경과 사용자 탭에서 날짜를 재확인해요. 위젯 전용 이미지 크기를 제한하고 iOS 모션을 프레임 단위로 복제하지 않아요.
6. 유형별 불투명 카드에 핵심 표현·의미를 먼저 표시하고 예문과 번역을 묶어요. 실제 가용 영역에 맞게 계속 페이지를 만들어 긴 본문을 말줄임으로 버리지 않아요. 크기 변경 후 페이지 번호를 보정하고 첫 화면의 불필요한 진행 수·설명을 다시 추가하지 않아요.

**테스트 시나리오:**

1. 최초 로그인 전·게스트·회원 상태에서 각각 비활성·비활성·활성 경계를 지켜요.
2. 꺼내기에는 소비가 늘지 않고 4·8·12입과 닫기 이후 바구니가 올바르게 바뀌어요.
3. 두 위젯 연속 탭·앱 동시 소비·동일 명령 재전송에서 중복 소비나 진행 rollback이 없어요.
4. 앱 미실행 자정·시간대 변경·프로세스 종료 후에도 계약에 맞는 당일 상태로 복원돼요.
5. 로그아웃·계정/언어 변경·운영 reset 직전의 지연 명령이 새 상태를 오염시키지 않아요.
6. 위젯 렌더링·갱신 실패는 앱 소비를 막지 않아요. 공통 상태 저장소 적용이 실패하면 마지막 정상 상태를 표시하고 소비 재시도를 제공해요. Flutter가 별도로 소비를 확정하지 않으며 오류 복구 뒤 같은 명령을 중복 적용하지 않아요. iOS 기존 bridge 테스트도 통과해요.

7. 권한 없는 12회 종료는 빈 바구니, 권한 있는 종료는 새 묶음으로 이어져요. 앱 미실행 날짜 변경·후보 부족·반복 권한 갱신·동일 날짜 재추첨 후 오래된 탭에서 묶음과 진행이 일치해요.
8. 여섯 유형의 긴 한국어·영어 본문, 선택적 번역, 단일 관용 표현을 두 크기에서 끝까지 읽고 닫을 수 있어요. 크기 조절 뒤 유효한 페이지로 보정돼요.

**완료 증거:** Pixel 계열과 Samsung 계열 launcher에서 크기 변경·다중 인스턴스·앱 복귀·자정 경계를 확인해요. Android와 iOS의 화면이 동일할 필요는 없지만 소비 규칙과 계정 경계는 같아야 해요.

### U8. Release validation and documentation

**목표·요구사항:** R1–R12의 검증 결과와 운영 절차를 갖춘 출시 후보를 만들어요. **의존성:** U1–U7.

**대상 파일:** `mobile/integration_test/`, `mobile/README.md`, `README.md`, `docs/OPERATIONS.md`, `docs/ENVIRONMENT.md`, `docs/DSL.md`, `docs/mobile-flow-spec.md`, `.agent/architecture.md`, 관련 `_contracts/`와 빌드·운영 스크립트예요. 새 회귀 테스트는 발견한 결함을 소유하는 기존 test 경로에 배치해요.

**접근:**

1. 서명된 내부 테스트 AAB를 설치해 신규 사용자와 기존 iOS 회원의 전체 흐름을 검증해요. 회원 제한을 켠 격리 테스트 환경에서 결제·소진·충전·대화 재개를 연결해요.
2. release의 축소·난독화 조건에서도 플러그인과 callback이 동작하는지 확인해요. Play 사전 출시 보고서·SDK 요구·페이지 크기 호환·지원 기기 목록을 확인해요.
3. iOS 로그인·StoreKit·위젯과 서버 원장 회귀를 검증해요. 서버 migration은 기존 데이터 복사본으로 검증하고 Android 구매 유입 뒤 단순 스키마 downgrade로 되돌리지 않아요.
4. API·환경변수·운영 변경의 문서와 changelog/version을 해당 기능 단위에서 함께 갱신해요. U8까지 문서 갱신을 미루지 않아요. README에는 실행에 필요한 요약과 상세 문서 링크만 남겨요.
5. 출시 담당자가 실제 지원 URL·약관·개인정보·계정 삭제 안내·스토어 정보를 확인해요. Play 등록·정책 요구의 실제 충족 여부는 배포 시점에 재확인해요.

**완료 증거:** 아래 검증 표의 환경·빌드 번호·결과·미해결 항목을 운영 문서나 출시 기록에 남겨요. 운영 설정 변경과 공개 배포는 이 계획 작성으로 실행되지 않아요.

---

## Verification Contract

| 검증 영역 | 실행 시점과 방법 | 통과 기준 |
|---|---|---|
| Flutter 정적 검사 | `mobile/`의 `flutter analyze` | 수정 영역의 오류가 없어요 |
| Flutter 회귀 | 각 U의 명시된 `mobile/test/` 파일, 최종 후보에서 `flutter test` | iOS 조건과 Android 조건을 모두 검증해요 |
| Android 패키징 | debug 설치와 서명된 release APK/AAB, Play 내부 트랙 설치 | debug 키·개발 URL이 release에 섞이지 않아요 |
| 네이티브 위젯 | Kotlin store 테스트·Android 계측 테스트·두 launcher 실기기 | scope·revision·중복·reset 경계가 유지돼요 |
| 결제 서버 | `backend/`의 `uv run pytest`로 billing·auth 삭제·새 migration·복구 스크립트 테스트 | 지급·소비·환불·삭제가 재시작 가능하고 중복 지급이 없어요 |
| DB 경쟁 | 격리 PostgreSQL에서 billing concurrency와 신규 경쟁 테스트 | Apple/Play·삭제·발화 경쟁에도 잔액 불변식을 지켜요 |
| 외부 인증 | Play 설치본 Google 로그인·게스트 전환 | 같은 회원 ID와 기록·잔액을 유지해요 |
| 외부 결제 | Play 테스트 계정과 다섯 상품, pending·종료·재시도·환불 | 로컬 mock 결과와 실제 스토어 처리가 일치해요 |
| 기기 UX | API 23 또는 확정된 최저 버전, 최신 지원 버전, Pixel·Samsung 실기기 | 음성·뒤로가기·키보드·큰 글꼴·재시작 흐름이 가능해요 |
| iOS 회귀 | macOS/Xcode 환경에서 기존 앱·위젯과 Apple Sandbox | Android 추가 때문에 기존 기능이 깨지지 않아요 |

현재 문서 작성에서는 위 검사를 실행하지 않았어요. 테스트 계정·서명·실기기·SDK가 없으면 해당 행은 미검증으로 남기고, 수동 검증을 자동 테스트 통과로 대체하지 않아요.

### Risks and Release Gates

**UI 검증 매트릭스:** U2에서 공통 화면을, U5·U7 완료 후 같은 조건으로 상점·위젯을 검증해요. 각 결과에는 기기·OS·앱 버전·계정 상태·화면 캡처와 통과/실패를 남겨요.

| 축 | 필수 확인 범위 |
|---|---|
| 화면·시스템 영역 | 폭 360dp급 소형 화면과 일반 대형 화면, 세로·가로, 제스처·3버튼 내비게이션, 상태 바·하단 바·키보드 열린 상태 |
| 글자·접근성 | 한국어·영어 UI, 기본·큰 글자(1.3배·2배), TalkBack의 버튼·선택 상태·읽기 순서, 모션 감소 |
| OS·설치 | 실제 확정한 최소 SDK와 출시 시점 대상 API 기기, debug와 서명된 release, Pixel·Samsung 실기기. OS 시작 화면은 Android 12 이상도 별도로 확인해요 |
| 계정·상태 | 게스트·회원·소진 회원·무제한 권한 회원, 동의 미완료·닉네임 미설정, 로딩·빈 결과·오류·오프라인 |
| 생명주기 | 키보드 뒤로가기·화면 뒤로가기, 권한 창·외부 로그인 복귀, 홈/탭 전환, 녹음·재생 중 중단, 프로세스 종료, 날짜·언어·계정 전환 |

- **스토어와 인증 설정:** 앱 서명 SHA, Google/Supabase 인증 설정, Play 상품·서비스 계정·Pub/Sub·실제 가격은 외부 설정이에요. U2·U5·U6의 실제 검증 전에 준비해요.
- **공통 원장:** Android 미배포를 이유로 Apple 원장을 초기화하지 않아요. migration 전후 잔액 비교와 삭제 차단 기록 회귀가 U4의 필수 조건이에요.
- **지급 후 consume 장애:** 앱이 종료돼도 서버 작업이 복구해야 해요. 소비 완료 기한과 재시도 운영을 검증하고, 미처리 작업이 쌓이면 신규 Play 구매 진입을 중단하되 재처리·환불 수신은 유지해요.
- **제한 활성화:** 공통 `CONVERSATION_ACCESS_ENABLED`를 Android 편의를 위해 운영 전체에서 임의 변경하지 않아요. Android 회원의 소진 후 복구 경로가 준비된 뒤 출시 설정을 결정해요.
- **롤백:** 신규 Play 구매 진입과 상품 노출을 중단할 수 있어야 해요. 이미 받은 거래의 지급·소비 재시도·환불 처리와 Apple 기능은 계속 유지해요. 새 거래가 생긴 뒤 원장 migration을 되돌리는 방식은 사용하지 않아요.
- **도구 요구:** Flutter SDK, Android SDK/JDK, Play 테스트 기기, iOS 회귀용 macOS가 필요해요. 새 Glance 의존성을 추가할 때 빌드 호환·최소 SDK를 다시 확인해요.

### Documentation Ownership

| 변경 | 같은 작업 단위에서 갱신할 기준 문서 |
|---|---|
| 공통 UI·내비게이션·읽음 | `docs/mobile-flow-spec.md`, `.agent/_contracts/MOBILE_NAVIGATION.md`, `.agent/_contracts/IOS_UNREAD_BADGE.md`의 공통 Flutter 부분. 토큰을 변경할 때만 `docs/design/DESIGN_SYSTEM.md`도 갱신해요 |
| 새 결제 API·원장·상품 매핑 | `docs/DSL.md`, `.agent/_contracts/CONVERSATION_ACCESS.md`, `.agent/architecture.md` |
| Google 로그인·게스트 이전·삭제 | `.agent/_contracts/SUPABASE_AUTH.md`, `.agent/_contracts/AUTH_BOOTSTRAP.md`, `.agent/_contracts/ACCOUNT_DELETION.md`, `docs/mobile-flow-spec.md`, `docs/WEBSITE.md` |
| Android 위젯 | 새 `.agent/_contracts/ANDROID_SNACK_WIDGET.md`, `mobile/README.md`, `.agent/architecture.md` |
| 새 환경변수 | `.env.example`, `docs/ENVIRONMENT.md`, `backend/config.py` |
| 빌드·배포·재처리 작업 | `README.md`의 요약, `mobile/README.md`, `docs/OPERATIONS.md`, 관련 스크립트 |

공유 파일은 `AGENTS.md`에 따라 편집 전 claim해요. 계획 전용 인덱스는 현재 없으므로 이번 계획을 위해 별도 인덱스나 README 중복 목록을 만들지 않아요. 구현 완료 후 결정과 검증 결과를 기준 문서·테스트에 흡수하고 프로젝트의 임시 문서 정리 규칙에 따라 이 계획을 제거해요.

---

## Definition of Done

- U1–U8의 완료 증거가 있고 검증되지 않은 핵심 외부 흐름을 완료로 표시하지 않아요.
- 최신 UI 기준 표의 모든 화면이 Android 검증 매트릭스를 통과하고, 공통 화면의 시각적 차이·키보드 가림·시스템 뒤로가기 결함에 대한 조치가 기록돼요. 앱 내부 미확인·읽음과 스낵 순환·권한별 반복을 빠뜨리지 않아요.
- Android에서 Google 회원 전환, 음성 회화, Play 반복 구매, 소진 후 충전, 스낵 위젯 소비가 실제 설치본으로 확인돼요.
- Play 구매의 중복·종료·환불·삭제 경계와 기존 Apple 데이터 보존이 검증돼요.
- Android 새 기능 때문에 iOS 로그인·결제·위젯 계약이 깨지지 않아요.
- 구현과 기준 문서·버전·변경 이력이 함께 갱신되고 폐기한 실험 코드·임시 설정·테스트 키가 남지 않아요.
- 출시 후보 생성과 스토어 공개를 구분하고, 공개 배포 여부는 실제 실행 지시와 출시 검증 결과에 따라 결정해요.

---

## Appendix

### Sources

저장소 재검토 기준일은 2026-12-02이고 기준 커밋은 `9367b79`예요. 아래 외부 링크는 2026-11-25 계획의 조사 자료를 유지한 것이며 이번에는 정책·패키지 최신성을 재검증하지 않았어요. 외부 문서는 구현 착수와 공개 출시 시 다시 확인해요.

- 추가 검토 근거: `.agent/_contracts/MOBILE_NAVIGATION.md`, `.agent/_contracts/LANGUAGE_SNACKS.md`, `.agent/_contracts/IOS_UNREAD_BADGE.md`, `.agent/_contracts/VOICE_STREAMING.md`, `docs/mobile-flow-spec.md`, 위 최신 UI 표의 Dart 파일·해당 `mobile/test/` 테스트, Android runner·리소스·Gradle 설정이에요.

- 저장소 기준: `AGENTS.md`, `.agent/rules.md`, `.agent/architecture.md`, `mobile/README.md`, `docs/DSL.md`, `docs/OPERATIONS.md`, `.agent/_contracts/CONVERSATION_ACCESS.md`, `.agent/_contracts/IOS_SNACK_WIDGET.md`, `.agent/_contracts/ACCOUNT_DELETION.md`예요.
- [Flutter Android 배포](https://docs.flutter.dev/deployment/android): 서명·빌드 설정의 기준이에요.
- [Google 로그인 Android 7.2.13](https://pub.dev/packages/google_sign_in_android/versions/7.2.13): 현재 고정 버전의 패키지·서명·serverClientId 설정 기준이에요.
- [동일 버전 INTERNET 선언](https://raw.githubusercontent.com/flutter/packages/google_sign_in_android-v7.2.13/packages/google_sign_in/google_sign_in_android/android/src/main/AndroidManifest.xml): 권한 누락을 확정 장애로 분류하지 않은 근거예요.
- [Flutter Secure Storage 10.3.1](https://pub.dev/packages/flutter_secure_storage/versions/10.3.1): 백업 제외 정책의 근거예요.
- [Play 일회성 구매 수명주기](https://developer.android.com/google/play/billing/lifecycle/one-time), [서버 검증](https://developer.android.com/google/play/billing/security), [RTDN](https://developer.android.com/google/play/billing/rtdn-reference), [Voided Purchases](https://developer.android.com/google/play/developer-api#voided-purchases-api): 검증·소비·복구·환불 설계의 기준이에요.
- [Glance](https://developer.android.com/develop/ui/compose/glance), [위젯 상태 갱신](https://developer.android.com/develop/ui/compose/glance/glance-app-widget): Android 위젯 구현 방식의 기준이에요.

관련 Android 과거 해결책은 `.agent/_lessons/`와 `docs/solutions/`에서 발견하지 못했어요. 따라서 실제 Android 배포 경험이 이미 축적돼 있다고 가정하지 않아요.

### 변경 기록

- 2026-12-02: 최신 공통 UI 현황·Android 작업 구분을 추가하고 U2에 화면별 검증을 구체화했어요. U5의 iOS 분기 위치와 기존 상품 UI, U7의 후보 재추첨·무제한 반복·본문 페이지 분할을 반영했어요. 공통 읽음과 OS 배지 범위를 구분하고 도구 가용성·SDK 확정 여부를 정정했어요. 문서·연결 경로·diff만 검증했으며 앱 빌드·테스트·실기기 실행은 하지 않았어요.

## 2026-12-02 로컬 구현 결과

`mobile/and`에서 코드 구현과 로컬 검증을 진행했어요. 위의 미구현 현황은 구현 시작 전 기준이며 아래가 현재 결과예요. 사용자가 릴리스 키·공개 설정이 아직 없으므로 코드와 로컬 검증을 먼저 진행하도록 지정했어요.

- Android 최소 API 24, 명시적 release 서명·공개 HTTPS 설정 검사, 백업/기기 이전 제외, 아이콘·시작 화면을 반영했어요. Kotlin 플러그인 누락도 보완해 MainActivity와 widget receiver가 APK에 포함됨을 확인했어요.
- Android 상점 진입, 녹음 중단 취소, 작은 화면 프로필 overflow를 수정했어요. 서버 검증·계정 귀속·멱등 지급·암호화 consume 작업·RTDN·Voided Purchases와 앱 구매 복구를 구현했어요.
- Android Apple 로그인은 이후 사용자 결정으로 제외했어요. 추가했던 OAuth·PKCE·App Link 코드와 설정을 제거했어요.
- Glance 위젯과 generation/revision 기반 네이티브 명령 저장소를 연결했어요. 앱 소비·다중 위젯·새 날짜·반복 재추첨의 진행은 이 저장소를 기준으로 해요. 구현 계약은 [Android 위젯](../../.agent/_contracts/ANDROID_SNACK_WIDGET.md)에 있어요.
- 검증: Flutter analyze 통과, Flutter 전체 520개 통과, 백엔드 전체 559개 통과·11개 환경 의존 테스트 생략, Kotlin 상태 전이 5개 통과, debug APK 빌드 성공, 웹 빌드 성공. APK minSdk 24·targetSdk 36·ARM64 LOAD 16KB 정렬을 확인했어요. 릴리스 keystore 누락 시 빌드가 거부됨을 확인했어요.

남은 출시 조건은 서명 AAB·공개 Android 약관·Google/Supabase/Play 설정·내부 트랙 실제 구매와 Google 로그인·PostgreSQL 동시성·Pixel/Samsung launcher와 실기기 음성/권한/뒤로가기·iOS 실기기 회귀예요. `adb devices`에 연결 기기가 없어 Android 화면 실행·스크린샷·위젯 실기기 통합 검증은 수행하지 못했어요. U8 출시 검증은 완료되지 않았으므로 계획을 삭제하지 않아요. 운영 배포·커밋·푸시는 하지 않았어요.

### 로그인 범위 정정 — 2026-12-02

사용자가 Android Apple 로그인을 제외하도록 결정했어요. U3·R5·KTD3과 실행 코드·외부 설정 문서를 함께 수정했어요. 기존 검증 수치는 제외 전 실행 기록이며 제거 후 재검증 결과는 작업 완료 기록을 따라요.
