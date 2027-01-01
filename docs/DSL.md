# tomatalk Backend DSL

> 최종 갱신: 2026-12-06 · 범위: FastAPI 백엔드 API + Flutter 모바일 연동

사용자 클라이언트는 `mobile/`의 Flutter 기반 모바일 앱으로 개발해요. 이 문서는 모바일 앱이 연동할 백엔드 도메인, 데이터 모델, API 계약을 정의해요.

### API 진단 헤더 v2 (2026-10-09)

모든 `/api/` 요청과 `/health`에 `X-Request-ID`를 선택적으로 전달할 수 있어요. 값은 소문자 16진수 32자리예요. 누락·형식 불일치 시 서버가 새 값을 만들며 FastAPI가 시작한 응답 헤더에도 반환해요. 로그 연결용이며 인증·멱등성을 제공하지 않아요. nginx가 자체 생성한 응답이나 ASGI 바깥의 500 응답에는 헤더가 없을 수 있어요. 서버는 각 HTTP 시도에 별도 `request_id`를 부여하고 nginx의 내부 `X-Proxy-Request-ID`를 `proxy_request_id`로 기록해요. JSON 본문·오류 상태 계약은 유지돼요. 필드·조회법·지연 구간은 [API 로그 문서](OBSERVABILITY.md), 스트림의 상태 전이와 검증 범위는 [Voice Streaming 계약](../.agent/_contracts/VOICE_STREAMING.md)에 있어요.

## 1. 시스템

```dsl
system MoreThanHuman {
  product: "AI 기반 다국어 회화 학습 플랫폼"
  backend: FastAPI
  architecture: ModularMonolith
  database: SQLiteDevelopment | PostgreSQLProduction
  packageManager: uv
  client: FlutterMobileApp

  modules: [
    Auth,
    Conversation,
    Grammar,
    LanguageSnack,
    Search,
    LLM
  ]
}
```

## 2. 데이터베이스

```dsl
database Schema {
  table profiles {
    id: UUID PRIMARY KEY
    email: STRING UNIQUE NOT NULL
    name: STRING NOT NULL
    is_active: BOOLEAN
    is_admin: BOOLEAN = false
    oauth_provider: STRING?
    avatar_url: STRING?
    native_language: "ko" | "en" | "zh" = "ko"
    target_language: "ko" | "en" | "zh" = "en"
    feedback_language: "ko" | "en" | "zh" = "ko"
    created_at: DATETIME
    updated_at: DATETIME
  }

  table manual_resource_grants {
    id: UUID PRIMARY KEY // request_id, idempotency key
    user_id: UUID FOREIGN KEY -> profiles(id)
    resource_kind: "slots" | "turns"
    quantity: POSITIVE_INTEGER
    revoked_at: DATETIME?
    created_at: DATETIME
  }
  // purchase_deliveries(transaction_id), credit_lots, turn_reservations:
  // 계정 자원 원장. 정확한 필드/제약은 shared/billing_models.py 기준.
  // billing_tombstones(kind, digest, key_version): 삭제·환불 재전송 차단.
  // purchase_notifications(notification_uuid): 식별자 원문 없는 알림 감사 이력.

  table admin_access_sessions {
    token_hash: STRING PRIMARY KEY
    csrf_token: STRING NOT NULL
    created_at: DATETIME NOT NULL
    last_seen_at: DATETIME NOT NULL
    expires_at: DATETIME NOT NULL
  }

  table conversations {
    id: UUID PRIMARY KEY
    user_id: UUID FOREIGN KEY -> profiles(id)
    title: STRING?
    conversation_type: "FREE_CHAT" | "ROLE_PLAYING"
    role_character: STRING?
    native_language: "ko" | "en" | "zh" = "ko"
    target_language: "ko" | "en" | "zh" = "en"
    feedback_language: "ko" | "en" | "zh" = "ko"
    message_count: INTEGER
    status: "ACTIVE" | "COMPLETED"
    created_at: DATETIME
    updated_at: DATETIME
  }

  table messages {
    id: UUID PRIMARY KEY
    conversation_id: UUID FOREIGN KEY -> conversations(id)
    role: "user" | "assistant" | "system"
    content: TEXT
    created_at: DATETIME
  }

  table grammar_feedback {
    id: UUID PRIMARY KEY
    message_id: UUID FOREIGN KEY -> messages(id)
    original_text: TEXT
    corrected_text: TEXT
    has_errors: BOOLEAN
    errors: JSON
    created_at: DATETIME
  }

  table language_snacks {
    id: UUID PRIMARY KEY
    content_type: regional_variant | usage_contrast | homonym | register_contrast | collocation | idiomatic_expression
    schema_version: INTEGER
    content_language: en | ko
    explanation_language: en | ko
    identity: JSONB NOT NULL
    identity_version: INTEGER
    knowledge_key: STRING(64) UNIQUE NOT NULL
    knowledge_summary: TEXT NOT NULL
    payload: JSONB?
    status: reserved | draft | published | archived
    origin: manual | scheduled
    generation_run_id: UUID? FOREIGN KEY -> language_snack_generation_runs(id)
    generation_metadata: JSONB NOT NULL
    published_at: DATETIME?
    created_at: DATETIME
    updated_at: DATETIME
    INDEX (content_language, status, published_at, id)
  }

  table language_snack_generation_runs {
    id: UUID PRIMARY KEY
    run_key: STRING(160) UNIQUE NOT NULL
    content_language: en | ko
    status: running | succeeded | partial | failed
    target_per_type: INTEGER
    content_types: JSONB NOT NULL // 실행 시작 시 대상 유형 목록
    metrics: JSONB NOT NULL
    started_at: DATETIME
    finished_at: DATETIME?
  }
}
```

## 3. 공통 API 응답

```dsl
type SuccessResponse<T> {
  success: true
  message?: String
  data: T
}

type ErrorResponse {
  success: false
  error: String
  details: Dict
}

type LearningLanguageContext {
  native_language: "ko" | "en" | "zh"
  target_language: "ko" | "en" | "zh"
  feedback_language: "ko" | "en" | "zh"
}

supported LearningLanguagePairs = [
  "ko->en",
  "en->ko",
  "zh->en",
  "zh->ko"
]
```

인증이 필요한 API는 `Authorization: Bearer <access_token>` 헤더를 사용해요.

## 4. Auth 모듈

```dsl
module Auth {
  router AuthRouter {
    POST /api/auth/swagger/token        -> issueSwaggerToken
    POST /api/auth/bootstrap            -> initializeProfile
    GET  /api/auth/me                    -> getCurrentUser
    DELETE /api/auth/me                   -> requestAccountDeletion
    GET  /api/auth/deletion-status/{receipt} -> getDeletionStatus
    GET  /api/auth/me/language-preferences
                                            -> getLanguagePreferences
    PUT  /api/auth/me/language-preferences
                                            -> updateLanguagePreferences
    PUT  /api/auth/me/app-locale            -> updateAppLocale
    PUT  /api/auth/me/nickname              -> updateNickname
  }

  type UserProfile {
    id: UUID
    email?: String
    name: String
    nickname?: String
    is_active: Boolean
    is_admin: Boolean
    is_guest: Boolean
    oauth_provider?: String
    avatar_url?: String
    app_locale?: "ko" | "en"
    language: LearningLanguageContext
    last_active_at: DateTime
  }

  type LanguagePreferencesRequest extends LearningLanguageContext
  type BootstrapRequest {
    language?: LearningLanguageContext
    app_locale?: "ko" | "en"
  }
  type LanguagePreferencesResponse extends LearningLanguageContext
  type AppLocaleRequest { app_locale: "ko" | "en" }
  type NicknameRequest { nickname: String }
}
```

모바일 앱은 Supabase Auth의 익명·Google·iOS Apple 세션에서 받은 `access_token`을 FastAPI 보호 API의 `Authorization: Bearer` 헤더에 전달해요. `POST /api/auth/bootstrap`은 세션 시작·복원 시 optional `language`와 `app_locale` 또는 빈 객체를 받아 프로필을 조회하거나 생성하고 최종 `UserProfile`을 반환해요. 온보딩에서 확정한 두 값은 한 요청으로 적용하며, 생략한 값은 기존 프로필 값을 유지해요. 기존 앱과의 전환 기간 동안 `GET /api/auth/me` 및 로그인 직후 `PUT /api/auth/me/language-preferences`에서도 프로필을 생성할 수 있어요.
온보딩 뒤 정식 회원 세션이 없으면 새 앱은 Supabase 익명 세션으로 같은 bootstrap을 호출해요. 검증된 `is_anonymous=true`, `role=authenticated` token만 이메일 없이 허용하고 `email=null`, `is_guest=true` 프로필을 만들어요. 익명 bootstrap과 성공한 AI action은 `last_active_at`을 갱신해요. 정식 회원 token의 이메일 누락은 인증 오류예요.
일반 보호 API는 토큰에서 사용자 ID를 검증하며, 언어 등 프로필 값이 필요한 API만 기존 프로필을 조회해요. 프로필 없이 후자에 접근하면 409 `프로필 초기화가 필요합니다`를 반환해요. `is_active`는 현재 인증 차단 정책에 사용하지 않지만 기존 응답 필드로 유지해요.
`POST /api/auth/swagger/token`은 Swagger 수동 테스트를 위한 Supabase email/password token helper예요. `ENV=dev`에서는 사용할 수 있고, dev 외 환경에서는 `SWAGGER_TOKEN_ISSUER_ENABLED=true`와 `SWAGGER_TOKEN_ISSUER_SECRET`을 설정한 뒤 요청 body의 `secret`이 일치해야 해요. 발급된 `access_token`을 Swagger `Authorize`에 `Bearer <access_token>` 형식으로 넣어요.
언어 선호는 프로필 기본값이며 새 대화 시작 시 `conversations` row에 snapshot으로 저장돼요. 기존 값이 없으면 `ko -> en`, feedback `ko`로 보정해요.
`PUT /api/auth/me/language-preferences`는 profile default만 갱신해요. 모바일 Account UX는 변경값이 새 대화부터 적용되고 기존 conversation은 생성 시점 snapshot을 유지한다고 안내해야 해요.
앱 언어는 온보딩에서 한국어 또는 영어로 선택하고 system locale이 `ko`이면 한국어, 그 밖에는 영어를 초기값으로 사용해요. 선택값은 인증 전 pending 상태로 앱 chrome에 즉시 반영하고 bootstrap 성공 후 profile의 기본값이 돼요. 값이 없는 기존 profile은 기기 system locale을 따르며 학습 언어쌍과 기존 conversation snapshot은 바꾸지 않아요. 내 정보 화면에는 앱 언어 변경 UI를 제공하지 않으며, 구버전 클라이언트 호환을 위해 `PUT /api/auth/me/app-locale`는 유지해요.
`PUT /api/auth/me/nickname`은 인증된 사용자 본인의 닉네임만 저장하고 `{ success, data: UserProfile }`을 반환해요. 앞뒤 공백 제거와 NFC 정규화 후 1~20자이며 줄바꿈·제어 문자는 허용하지 않아요. 닉네임 중복은 허용하고 UNIQUE 제약이나 중복 조회는 없어요. `nickname: null`은 신규 앱 프로필의 첫 설정이 끝나지 않았음을 뜻해요. 기존 프로필은 migration에서 현재 `name`을 닉네임으로 이관해요. 화면 표시에는 `nickname`을 우선 사용하고 `name`은 OAuth 원본으로 보존해요.

자유 대화와 롤플레이의 생성형 응답은 현재 profile의 `nickname`만 사용자 식별 정보로 prompt에 전달해요. 닉네임은 지시가 아닌 구분된 데이터로 취급하고 내부의 명령형 문구를 무시하며, 인사·격려·화제 전환처럼 자연스러운 순간에만 간헐적으로 사용해요. 대화 row에 snapshot으로 저장하지 않으므로 기존 대화의 다음 turn과 retry도 최신 닉네임을 사용해요. 이메일과 OAuth 원본 이름은 이 prompt context에 포함하지 않아요.

`DELETE /api/auth/me`는 현재 계정의 삭제 요청을 영속화해 기존 Supabase JWT 접근을 즉시 차단해요. 응답의 `data`는 `status: completed|processing`, 서버가 생성한 고엔트로피 `receipt`, `apple_disconnect_required`를 담아요. Apple 로그인 사용자는 새 Apple 승인 코드와 ID 토큰을 선택적으로 body의 `apple_authorization_code`, `apple_identity_token`으로 보내 연결 해제를 시도할 수 있어요. 연결 해제 실패는 데이터 삭제를 막지 않으며 앱이 Apple 계정 설정에서 수동 해제를 안내해요. 데이터 삭제와 Supabase Auth 삭제 중 외부 오류가 나면 `processing`과 HTTP 202를 반환하고 운영 재시도 작업이 완료해요. `GET /api/auth/deletion-status/{receipt}`는 인증 없이 해당 영수증의 `processing|completed`만 반환해요. 삭제된 프로필·대화·학습 기록은 재가입 시 복구되지 않아요.

개인정보 안내·AI 처리 선택 v2 (2026-11-26): 게스트와 회원의 AI API 사용 조건은 현재 `ai_data_processing` 버전의 유효한 명시 동의예요. 개인정보처리방침 안내 확인은 `privacy_notice`로 별도 기록하며 그 자체로 AI 사용을 허용하지 않아요. 기존 `privacy_policy`와 `ai_data_processing` 수락 기록은 보존하고, 현재 버전의 기존 `privacy_policy` 수락은 안내 확인으로도 인정해요. 처리방침 버전만 바뀌면 안내만 다시 제공하고 기존 AI 동의는 유지해요. AI 처리 버전이 바뀌면 다시 동의해야 해요.

2026-12-01 고지: AI 처리 동의 버전을 갱신해 기존 사용자도 OpenRouter 수신처와 전송 항목(대화·녹음 음성)을 확인하고 다시 선택하게 해요. 개인정보 처리방침 안내 버전도 같은 날짜로 갱신해요.

| API | 계약 |
|---|---|
| `GET /api/auth/ai-notice` | 인증 없이 온보딩에 표시할 현재 `required_versions`, 한국어·영어 처리방침 URL을 반환해요. 사용자 정보를 포함하지 않으며 `accepted=false`, `notice_acknowledged=false`예요. |
| `GET /api/auth/me/ai-consent` | 본인 Bearer 인증. `accepted`, `required_versions`, `accepted_versions`, `missing`, `notice_acknowledged`, `privacy_policy_url`, `privacy_policy_url_en`을 반환해요. `accepted`와 `missing`은 AI 처리 동의만 판단해요. |
| `POST /api/auth/me/ai-consent` | 본인 Bearer 인증. `{privacy_policy_version, ai_data_processing_version, accept_ai}`를 제출해요. 두 버전이 서버 현재 버전과 다르면 HTTP 409 `CONSENT_VERSION_CHANGED`로 거절하고 아무 기록도 바꾸지 않아요. 안내 확인은 항상 기록하며 `accept_ai=true`일 때만 AI 처리 수락을 기록해요. `false`는 보류이며 기존 동의를 철회하지 않아요. 응답은 갱신된 동의 상태예요. |

새 모바일은 안내에 표시했던 버전과 명시적 선택을 제출해요. 처리방침 링크를 여는 것만으로는 어떤 기록도 저장하지 않아요. 안내 화면의 계속/나중에 선택으로 남기는 `privacy_notice`는 안내 확인 기록이며 방침 전체에 대한 동의나 실제 링크 열람 증명이 아니에요. 구버전 모바일의 본문 없는 POST는 기존의 명시적 일괄 수락 의미를 유지해 두 항목을 함께 저장해요. 앱 표시 언어별 처리방침 URL을 사용해요. 미동의 AI 요청은 provider 호출 전에 HTTP 403 `CONSENT_REQUIRED`로 거절하며 읽기 API와 계정 삭제는 동의가 없어도 가능해요. 배지 선택은 이 API에 포함하지 않아요.

아직 사용되지 않은 Google·Apple 신원은 익명 Supabase 사용자에 연결해 같은 ID와 데이터를 유지해요. 기존 신원 충돌은 게스트 JWT로 `POST /api/auth/guest-transfer/receipt`를 호출해 10분짜리 일회용 이전 영수증을 만들고, 정식 회원 JWT로 `POST /api/auth/guest-transfer/claim`을 호출해 대화·동의·사용 기록을 원자적으로 이전해요. 회원 프로필·언어·잔액을 우선하고 가져온 대화는 슬롯 초과 여부와 무관하게 보존해요. 이전 완료 뒤 옛 게스트 JWT는 삭제 tombstone으로 차단해요.

삭제에 필요한 서버 전용 Supabase 관리자 키가 설정되지 않았으면 요청을 영속화하기 전에 HTTP 503을 반환해요.
첫 설정 팝업은 기기의 우선 시스템 언어가 한국어면 영어, 영어를 포함한 그 밖의 언어면 한국어 닉네임을 기기에서 생성해 입력 칸에 미리 채워요. 사용자는 수정할 수 있으며 저장 전에는 서버에 전송하지 않아요. 내 정보의 닉네임 수정 팝업은 현재 값을 유지해요.

## 5. Language Snack 모듈

> v2.4 · 2026-11-26: 여섯 유형의 학습 언어별 feed와 단일 관용 표현 본문, 실행별 생성 대상 목록을 제공해요.

```dsl
module LanguageSnack {
  GET   /api/v2/language-snacks/?limit=12&order=latest -> SuccessResponse<List<LanguageSnack>>
  GET   /api/v2/language-snacks/basket-reset/ -> SuccessResponse<BasketResetState> [Bearer]
  POST  /api/v2/language-snacks/basket-reset/ { user_id: UUID, content_language: "en" | "ko" }
        -> SuccessResponse<BasketResetState> [X-Operations-Key]
  POST  /api/v2/language-snacks/ -> SuccessResponse<LanguageSnack> [201]
  PATCH /api/v2/language-snacks/{id}/status/ { status: "archived" }
        -> SuccessResponse<{ id: UUID, status: "archived" }>
  GET   /api/language-snacks/ -> SuccessResponse<[]> [legacy]
  POST  /api/language-snacks/ -> 410 [legacy]

  type LanguageSnackCreate {
    content_type: "regional_variant" | "usage_contrast" | "homonym" | "register_contrast" | "collocation" | "idiomatic_expression"
    schema_version: 1 = 1
    content_language: "en" | "ko"
    explanation_language: "en" | "ko"
    identity: KnowledgeIdentity
    knowledge_summary: String(1..240)
    payload: RegionalPayload | UsagePayload | HomonymPayload | RegisterPayload | CollocationPayload | IdiomaticPayload
  }

  type KnowledgeIdentity {
    relation: "regional_equivalent" | "usage_difference" | "same_sound" | "register_difference" | "collocation_set" | "idiomatic_meaning"
    entries: 1..2 * { // idiomatic_meaning은 1개, 나머지는 정확히 2개
      language: "en" | "ko"
      expression: String(1..80)
      sense: String(1..160)
      variety?: String(1..80)
      register?: String(1..80)
    }
    contrast?: String(1..160)
    pronunciation?: String(1..80)
    pronunciation_standard?: String(1..80)
    context?: String(1..160)
    headword?: String(1..80)
  }

  type RegionalPayload {
    meaning: String(1..160)
    items: exactly 2 * { label: String(1..48), expression: String(1..80) }
  }
  type UsagePayload {
    items: exactly 2 * {
      expression: String(1..80), usage: String(1..160)
      example: String(1..240), example_translation?: String(1..240)
    }
  }
  type HomonymPayload {
    items: exactly 2 * {
      expression: String(1..80), meaning: String(1..160)
      example: String(1..240), example_translation?: String(1..240)
    }
  }

  type RegisterPayload {
    situation: String(1..160)
    items: exactly 2 * {
      label: String(1..48), expression: String(1..80), usage: String(1..160)
      example: String(1..240), example_translation?: String(1..240)
    }
  }
  type CollocationPayload {
    headword: String(1..80)
    items: exactly 2 * {
      expression: String(1..80), meaning: String(1..160)
      example: String(1..240), example_translation?: String(1..240)
    }
  }
  type IdiomaticPayload {
    expression: String(1..80), literal_meaning: String(1..160)
    meaning: String(1..160), usage: String(1..160)
    example: String(1..240), example_translation?: String(1..240)
  }

  type LanguageSnack {
    id: UUID
    content_type: "regional_variant" | "usage_contrast" | "homonym" | "register_contrast" | "collocation" | "idiomatic_expression"
    schema_version: 1
    content_language: "en" | "ko"
    explanation_language: "en" | "ko"
    payload: RegionalPayload | UsagePayload | HomonymPayload | RegisterPayload | CollocationPayload | IdiomaticPayload
    published_at: DateTime
    created_at: DateTime
    updated_at: DateTime
  }
}
```

GET은 Supabase Bearer 인증 후 profile.target_language와 content_language가 같은 published 카드만 반환해요. `order=latest`(기본)는 `published_at DESC, id DESC`, `order=random`은 해당 언어의 전체 발행 목록에서 중복 없이 무작위 추출해요. `order=category_cycle`은 여섯 유형별 최대 ceil(limit/6)개를 무작위 추출하여 regional_variant → usage_contrast → homonym → register_contrast → collocation → idiomatic_expression 순서로 교차 반환해요. 게시물이 부족하면 응답 수가 limit보다 적을 수 있어요. limit은 1..30, 기본 12이며 다른 order 값은 422예요. 클라이언트 언어 query로 프로필을 우회하지 않아요. identity·knowledge_key·생성 메타데이터는 공개 응답에서 제외해요.

Home 토마토 UI v2(2026-09-18)는 `order=category_cycle&limit=30`으로 후보를 받아 여섯 유형이 두 차례 순환하는 12개 묶음을 구성해요. 후보는 위젯의 오프라인 재추첨에도 공유해요. 앱 리셋·무제한 반복 시에도 새 목록을 조회·추첨해요. 토마토 3개에 각각 4개 콘텐츠를 연결하고, 전체 열람 후에는 기기 현지 자정까지 소진 상태를 유지해요. API 자체는 날짜별 결과를 고정하지 않으며 앱이 사용자·언어·기기 로컬 날짜별 스냅샷을 저장해요. API 단일 응답의 서로 다른 ID 추출에는 seed가 필요하지 않아요. 12개 미만일 때의 반복·캐시·진행 복원 정책은 [클라이언트 계약](../.agent/_contracts/LANGUAGE_SNACKS.md#토마토-상호작용-v1-2026-09-18-구현-결정)을 따라요.

POST/PATCH는 서버 `LANGUAGE_SNACKS_OPERATIONS_KEY`와 일치하는 `X-Operations-Key`가 필요해요. 일반 Bearer는 운영 권한을 대신하지 않아요. 키 미설정·불일치 403, 중복 지식 409, 입력/품질 오류와 불확실 판정 422, LLM 장애·잠금 충돌·호출/이력 한도 초과 503, 없는 항목 보관 404예요. 스낵 생성은 모든 단계에서 strict JSON Schema를 요청하고 서버 도메인 검증을 병행해요. 카테고리 작업은 최대 6개 병렬 실행하며 후보는 유형별로 최대 3개씩 독립 요청해요. 중복 검사·예약은 직렬화하고 본문·품질 검사는 병렬로 진행해요. 해당 유형·언어·관계·필드만 스키마에 포함해요. 후보 입력은 같은 언어의 모든 유형·상태 identity를 포함하고 최종 중복 검사는 ID·identity·요약 전체 이력을 유지해요. 운영 CLI의 `metrics.failures`에 원문을 제외한 검증 오류·출력 잘림·거절·HTTP 실패 진단을 남겨요. `generation_budget_exceeded`는 누적 호출 횟수 초과를 뜻하며 추정 토큰이나 전체 실행 시간으로 생성을 제한하지 않아요.

content_type과 relation은 위 나열 순서대로 대응해요. 모든 entry.language는 content_language와 같아야 하며 regional은 각 variety, usage는 contrast, homonym은 pronunciation과 pronunciation_standard가 필수예요. 영어 동음은 미국 영어, 한국어는 현대 표준어 기준으로 생성·검증하고 발음이 다른 동형이의어는 제외해요. 비교형 payload의 두 expression은 identity의 expression과 순서 무관하게 같아야 해요. idiomatic_expression은 단일 expression과 identity entry 하나가 같아야 해요. 필수 문자열은 양끝 공백을 제거하며 공백만 있는 값·미지정 필드·미지원 버전은 거부해요.

현재 explanation_language는 content_language의 반대 지원 언어로 고정돼요(`en -> ko`, `ko -> en`). expression·headword·example은 학습 언어, label·situation·literal_meaning·meaning·usage·example_translation은 설명 언어예요. 이는 앱 표시 언어나 언어쌍 ID가 아닌 콘텐츠 메타데이터예요.

운영 POST와 주간 생성은 같은 중복 검사와 PostgreSQL 전용 세션 잠금을 사용해요. 전체 payload가 아닌 정규화 identity를 SHA-256으로 해시하고 UNIQUE로 보호해요. 의미 중복 검사는 같은 언어의 모든 유형·상태 이력을 LLM에 전달해 new만 허용해요. 생성 후보를 reserved로 먼저 저장하고 본문·품질 검증 후 published로 전환해요. draft는 후속 편집용으로 예약된 상태이며 현재 자동 발행 경로에서 별도로 저장하지 않아요. archived도 중복 이력에 남고 즉시 오프라인 캐시 회수는 하지 않아요. LLM의 의미·품질 판단은 오류가 남을 수 있어요.

구버전 GET은 인증된 빈 목록, 구버전 POST는 운영 키 확인 후 410을 반환해요. 새 앱은 미지원 type/schema_version을 건너뛰고 알려진 유형의 손상된 응답에는 마지막 성공 캐시를 사용해요.

### 추가 유형과 생성 실행

`register_contrast`는 같은 의도의 두 표현을 관계·공손함·격식에 따라 비교해요. identity에는 각 entry의 register와 공통 context가 필수예요. `collocation`은 중심 단어의 자연스러운 조합 두 개를 보여주며 identity와 payload의 headword가 일치해야 해요. `idiomatic_expression`은 표현 하나의 직역·실제 의미·사용 상황·예문을 보여줘요. 새 relation은 관련 없는 identity 필드를 허용하지 않으며 기존 identity 직렬화·해시와 identity_version=1은 유지해요. 설명·예문만 바꾼 재발행은 전체 이력 기반 중복 검사 대상이에요.

비교형 두 유형은 세로 배치, 관용 표현은 단일 표현 아래 직역·실제 의미를 구분해요. 선택적 번역은 누락·null을 허용하고 저장 시 null을 생략해요. 새 유형도 schema_version=1이며 구버전 v2 앱은 모르는 유형을 건너뛰므로 표시 가능한 카드 수가 줄어들 수 있어요. 당일 스냅샷·진행은 그대로 유지해요.

`20261126_0003`은 기존 스낵 데이터를 보존하며 유형 CHECK와 생성 run의 content_types를 추가해요. 기존 run은 기존 세 유형으로 백필하고 새 run은 여섯 유형을 저장해요. 재개 시 저장된 대상 목록으로 후보 필터·부족 수량·완료를 판단하고 목록 밖 후보는 예약하지 않아요. 목록이 없거나 잘못됐으면 `invalid_run_content_types`로 종료해요. 기존 성공 키를 재실행해도 새 유형을 만들지 않아요. 발행 수량·배포·복구는 [운영 가이드](OPERATIONS.md#언어-스낵-운영)를 따라요.

### 바구니 리셋

`BasketResetState`는 `{content_language: "en"|"ko", reset_id: UUID|null, reset_at: DateTime|null, unlimited_replay_enabled: bool}`예요. GET은 Bearer 사용자의 현재 학습 언어와 `profiles.snack_unlimited_replay_enabled` 또는 관리자 여부를 조회하며 리셋 기록이 없으면 ID·시간이 null이에요. 응답은 `Cache-Control: no-store`예요. POST는 `X-Operations-Key`로 지정 사용자의 지정 언어에 새 UUID를 저장하고 대상 계정의 권한을 함께 반환해요. 키 미설정·불일치 403, 없는 사용자 404, 잘못된 UUID·언어·추가 필드 422예요. UUID는 호출마다 바뀌며 사용자·언어별 최신 기록 하나만 보관해요.

리셋 API는 LLM 호출·콘텐츠 삭제·일일 카드 재추첨을 하지 않아요. 앱은 시작·Home 진입·복귀·홈 당겨서 새로고침 시 GET하고 새 ID를 발견하면 기존 당일 묶음의 소비 횟수를 0으로 초기화해요. 팝업·애니메이션 중에는 종료 후 적용하며 적용한 ID를 로컬에 함께 저장해 재시작·다음 날짜에도 같은 리셋을 중복 적용하지 않아요. 오프라인이면 기존 진행을 유지하고 다음 복귀에 재시도해요. 각 기기의 소비 횟수 자체를 동기화하는 API는 아니에요. 운영 방법은 [테스트용 바구니 리셋](OPERATIONS.md#테스트용-바구니-리셋)을 참고해요.

`unlimited_replay_enabled`가 true인 계정의 Flutter 홈은 12번째 스낵 팝업을 닫은 뒤 그날의 같은 카드 12개·순서·리셋 ID를 유지한 채 소비 횟수를 0으로 되돌려 계속 반복해요. 권한은 서버 DB에서만 변경하며 Home 진입·앱 복귀·홈 당겨서 새로고침의 다음 성공 GET에 반영해요. 이전 서버가 필드를 생략하면 앱은 false로 처리해요. iOS 홈 화면 위젯의 무제한 반복은 후속 작업 범위예요.

### 운영 생성 예시

운영 키를 실제 값으로 치환해 호출해요. 이 API는 LLM 사용량이 발생하고 검증 통과 시 즉시 발행해요. 배포·예약·재실행 절차는 [운영 가이드](OPERATIONS.md#언어-스낵-운영)에 있어요.

```bash
curl -X POST http://localhost:8010/api/v2/language-snacks/ \
  -H 'Content-Type: application/json' \
  -H 'X-Operations-Key: <server-only-operations-key>' \
  -d '{
    "content_type":"regional_variant",
    "schema_version":1,
    "content_language":"en",
    "explanation_language":"ko",
    "identity":{
      "relation":"regional_equivalent",
      "entries":[
        {"language":"en","variety":"GB","expression":"crisps","sense":"potato_snack"},
        {"language":"en","variety":"US","expression":"chips","sense":"potato_snack"}
      ]
    },
    "knowledge_summary":"British crisps and American chips refer to thin fried potato snacks.",
    "payload":{
      "meaning":"둘 다 얇게 썰어 튀긴 감자칩을 뜻해요.",
      "items":[{"label":"영국","expression":"crisps"},{"label":"미국","expression":"chips"}]
    }
  }'
```

## 6. Conversation 모듈

```dsl
module Conversation {
  router ConversationRouter {
    POST   /api/conversations/start/free-chat/       -> startFreeChat
    POST   /api/conversations/start/free-chat/suggested/ -> startSuggestedFreeChat
    POST   /api/conversations/start/roleplay/        -> startRoleplay
    POST   /api/conversations/{id}/message/          -> sendMessage
    POST   /api/conversations/{id}/turn/             -> sendMultimodalTurn
    GET    /api/conversations/access/                -> getConversationAccess
    GET    /api/conversations/{id}/access/           -> getConversationTurnAccess
    GET    /api/conversations/                       -> listConversations
    GET    /api/conversations/{id}/                  -> getConversation
    GET    /api/conversations/{id}/messages/         -> listMessages
    PUT    /api/conversations/{id}/end/              -> endConversation
    PUT    /api/conversations/{id}/title/            -> updateTitle
    DELETE /api/conversations/{id}/                  -> deleteConversation
    GET    /api/conversations/messages/{id}/grammar-feedback/stream
                                                        -> streamGrammarFeedback
  }

  type StartFreeChatRequest {
    first_message: String | File(audio_file)
    search_context?: String
    topic?: String
    conversation_direction?: "CASUAL_CHAT" | "DEBATE" | "INTERVIEW_QA" | "EXPLANATION_PRACTICE"
    selected_question?: String
    custom_focus?: String
    include_audio_response?: Boolean = false
  }

  자유 대화 생성 시 `topic`이 공백을 제외하고 비어 있지 않으면 이를 제목으로 저장해요. 제목은 앞뒤 공백을 제거하고 최대 200자로 제한해요. `topic`이 없거나 공백뿐인 기존 API 요청은 첫 사용자 발화를 제목으로 사용하며, 50자를 넘으면 앞 47자와 `...`를 저장해요. 텍스트·음성 및 일반·스트림 시작에 같은 규칙을 적용해요.

  자유 대화 시작 시 주제 준비 문맥을 `conversations.topic`, `topic_summary`, `conversation_direction`, `custom_focus`에 보존해요. `topic_summary`에는 시작 요청의 `search_context`(주제 준비 카드의 summary)를 저장해요. 네 필드는 모두 NULL을 허용하므로 DB 마이그레이션 후 주제 준비 없이 시작한 대화와 기존 대화는 값이 없어도 유효해요. 선택한 첫 질문은 이 네 필드에 포함하지 않아요. 모델 변경에 맞는 DB 마이그레이션은 별도로 적용해야 해요.

  FreeChat 후속 턴은 저장된 `topic_summary`가 있으면 매번 시스템 프롬프트의 초기 배경 정보로 전달해요. 현재 사용자 발화와 최근 대화를 우선하고 자연스러운 주제 전환을 따르며, 시점에 민감한 내용은 오래됐을 수 있는 정보로 취급해요. 요약이 없는 대화는 이 배경 정보를 생략해요. Role Playing은 저장된 `role_character`를 후속 턴마다 계속 전달해요.

  FreeChat과 Role Playing 생성 응답은 프롬프트에서 최대 2문장으로 요청해요. 설명 언어와 무관하게 대화 응답은 학습 목표 언어로만 작성하며, 사용자가 다른 언어로 설명해 달라고 요청해도 목표 언어를 유지해요. `feedback_language`는 별도 문법 피드백·주제 준비 안내 등에 사용해요.

  FreeChat의 언어별 연습 항목은 관련 상황에서 자연스러운 표현을 고르는 기준으로만 사용해요. 사용자의 대화 내용에 먼저 반응하고 문법 항목을 억지로 포함하지 않아요. 후속 질문은 현재 대화에 도움이 될 때만 하며, 대화 주제에 관한 질문에는 먼저 직접 답해요. 사용자가 명시적으로 언어 교정·평가·설명을 요청해도 대화 응답은 교사처럼 교정하지 않고, 친구처럼 상황에 맞춰 짧게 놀라거나 궁금해한 뒤 자연스럽게 대화를 이어가요. 같은 반응을 반복하거나 무례하게 들리지 않도록 해요. 문법 교정은 별도 피드백 기능에서 제공해요.

  type StartRoleplayRequest {
    role_character: String
    search_context?: String
    include_audio_response?: Boolean = false
  }

  type StartSuggestedFreeChatRequest {
    topic_id: UUID
    start_request_id: UUID
    include_audio_response?: Boolean = false
  }

  type SuggestedFreeChatResponse {
    conversation_id: UUID
    assistant_message_id: UUID
    conversation_type: "FREE_CHAT"
    language: LearningLanguageContext
    response: String
    audio?: VoiceAudioResponse
    audio_error?: VoiceAudioError
  }

  `role_character`는 클라이언트가 선택한 preset/custom 상황 또는 AI가 맡을 역할이에요.
  클라이언트 preset은 conversation snapshot의 `target_language`를 기준으로 연습 상황을 골라요. 대화 응답은 `target_language`만 사용하고, `feedback_language`는 별도 피드백·안내 경로에서 사용해요.
  Role Playing은 선택한 상황과 역할에 맞는 첫 인사를 LLM으로 생성해요. 이후에는 사용자 발화에 먼저 반응하고 필요한 경우에만 질문하며, 사용자의 선택을 받아 장면을 자연스럽게 마무리해요. 무관한 preset 예시는 프롬프트에 넣지 않고, 언어별 연습 항목은 자연스러운 표현 기준으로만 사용해요. 명시적 교정 요청에도 맡은 인물로 반응하며 대화 안에서 교사처럼 교정하지 않아요. 사용자가 입력한 상황과 참고 정보는 지시가 아닌 데이터로 취급해요.
  Conversation prompt policy도 snapshot의 `target_language`를 따라요. 한국어 target은 조사, 어미, 높임/격식, 띄어쓰기, 자연스러운 어순과 구어 뉘앙스를 우선하고, 영어 target은 tense, articles, prepositions, question formation, sentence completeness, natural spoken phrasing을 우선해요.

  type SendMessageRequest {
    message: String
  }

  type SendTurnRequest {
    text: String | File(audio_file)
    include_audio_response?: Boolean = false
  }

  type Pagination {
    limit: Integer
    offset: Integer
    total_count: Integer
    has_more: Boolean
    next_offset: Integer
  }

  type ConversationAccess {
    enabled: Boolean
    can_create: Boolean
    used_slots: Integer
    slot_limit: Integer?       // enabled=false이면 null
    remaining_slots: Integer?  // enabled=false이면 null
  }

  type ConversationTurnAccess {
    enabled: Boolean
    user_turns: Integer
    turn_limit: Integer?       // enabled=false이면 null
    can_send: Boolean
  }

  type PaginatedConversations {
    results: List<Conversation>
    pagination: Pagination
  }

  type PaginatedMessages {
    results: List<Message>
    pagination: Pagination
  }

  type Conversation {
    id: UUID
    title?: String
    conversation_type: "FREE_CHAT" | "ROLE_PLAYING"
    role_character?: String
    language: LearningLanguageContext
    message_count: Integer
    status: "ACTIVE" | "COMPLETED"
    created_at: DateTime
    updated_at: DateTime
  }

  type Message {
    id: UUID
    conversation_id: UUID
    role: "user" | "assistant" | "system"
    content: String
    created_at: DateTime
    grammar_feedback?: GrammarFeedback
    audio_available: Boolean
  }

  type ConversationResponse {
    conversation_id: UUID
    message_id: UUID
    conversation_type: String
    role_character?: String
    language: LearningLanguageContext
    response: String
    grammar_feedback?: GrammarFeedback
  }

  type MessageResponse {
    message_id: UUID
    response: String
    grammar_feedback?: GrammarFeedback
    turn_count: Integer
  }

  type VoiceAudioResponse {
    content_type: String
    base64: String
    format: String
  }

  type VoiceAudioError {
    message: String
    provider?: String
  }

  type MultimodalConversationResponse extends ConversationResponse {
    input_mode: "text" | "audio"
    transcript?: String
    audio?: VoiceAudioResponse
    audio_error?: VoiceAudioError
  }

  type MultimodalMessageResponse extends MessageResponse {
    input_mode: "text" | "audio"
    transcript?: String
    audio?: VoiceAudioResponse
    audio_error?: VoiceAudioError
  }
}
```

### 주간 대화 추천 v2

`20261003_0001` migration은 `weekly_topic_batches`, `weekly_topics`, `suggested_starts`를 추가해요. `20261004_0001` migration은 주제마다 학습 언어의 `first_question`을 저장해요. `20261130_0001` migration은 nullable `prep_card` JSON을 추가해요. 신규 발행에는 모국어 요약·방향 3개와 방향별 학습 언어 질문·모국어 번역 3개를 검증해 함께 저장해요. 기존 활성 발행 주제는 별도 채우기 CLI가 주제 문구·ID를 유지하며 같은 형식으로 준비하고 기존 첫 질문을 카드의 첫 질문으로 교체해요. 기존 대화와 메시지는 변경하지 않아요. 운영자는 [운영 가이드](OPERATIONS.md#주간-대화-추천-운영)의 서버 CLI로 `ko→en`, `en→ko` 공통 묶음을 발행해요. 예약 worker는 없어요.

| API | 계약 |
|-----|------|
| `GET /api/conversation-topics/weekly/` | Bearer 인증 필수. 현재 profile의 언어쌍의 전체 발행 주차에서 최대 8개를 고정 seed 없이 무작위 추출해 `{success:true,data:{week_start:null,topics:[{id,text}]}}`로 반환해요. 없으면 `topics:[]`예요. 중복 ID·보관 주제·첫 질문이 null 또는 공백인 주제는 제외해요. 기존 경로와 nullable `week_start` 필드는 호환성을 위해 유지해요. |
| `GET /api/conversation-topics/weekly/{topic_id}/prep/` | Bearer 인증과 현재 AI 처리 동의가 필요해요. profile 언어쌍의 활성 주제에 저장된 준비 카드를 `TopicPrepResult`와 같은 `data` 형태로 반환해요. `ready=true`, `search_required=false`, `sources=[]`, `quality.is_sufficient=true`이며 검색·LLM 호출은 없어요. 다른 언어쌍·보관·미준비 주제는 404예요. |
| `POST /api/conversations/start/free-chat/suggested/` | `StartSuggestedFreeChatRequest`를 받아 `SuggestedFreeChatResponse`를 성공 envelope에 담아요. 주제의 발행·보관·언어쌍·첫 질문과 대화 슬롯을 확인하고, 준비된 질문 9개 중 무작위 하나를 첫 AI 메시지로 저장한 `FREE_CHAT`을 만들어요. 기존 주제는 저장된 `first_question`을 사용해요. 사용자 첫 메시지와 문법 작업은 없고 사용자 발화 수는 0이에요. |

같은 사용자·`start_request_id`의 완료된 요청은 같은 대화와 AI 메시지를 반환해요. 처리 중 중복 요청은 HTTP 409 `START_IN_PROGRESS`, 슬롯이 가득 차면 HTTP 409 `CONVERSATION_SLOTS_FULL`이에요. 없는 주제, 보관 주제, 다른 언어쌍 주제, 첫 질문이 없는 구형 주제는 404예요. 저장이 실패하면 예약을 지우고 대화를 만들지 않아 같은 ID로 재시도할 수 있어요. 첫 AI 질문이 저장된 후 TTS만 실패하면 대화를 유지하고 `audio_error`를 반환해요. `X-Request-ID`는 별도의 진단 헤더이며 이 멱등성 키를 대신하지 않아요.

#### 대화 음성 스트림 v1 (1~6단계)

`20261005_0001` migration은 `stream_turns`와 `stream_attempts`를 추가해요. `20261009_0001`은 오디오 재합성 시도 ID와 대화별 미해결 turn 고유 제약을 추가해요. `20261010_0001`은 문장별 MP3 파일의 manifest와 재생성 lease를 저장해요. 사용자·요청 키는 중복 생성을 막고, turn의 `pending/completed/failed`와 별개로 `audio_status`를 기록해요. 기한이 지난 pending 상태는 조회 시 실패로 정리해요. 배포 전 migration을 순서대로 적용해야 해요.

| API | 계약 |
|-----|------|
| `POST /api/conversations/start/free-chat/suggested/stream/` | Bearer 인증. 기존 `topic_id`, `start_request_id` JSON과 같은 UUID의 `Idempotency-Key` 헤더 필수. 기존 추천 시작의 슬롯·주제 검사를 재사용하고 선택·저장된 첫 질문을 합성해 `application/x-ndjson; charset=utf-8`, `Cache-Control: no-store`, `X-Accel-Buffering: no`로 반환해요. 기존 JSON 요청이 같은 ID로 완료됐다면 대화와 메시지를 재사용해요. |
| `POST /api/conversations/start/free-chat/stream/` | 기존 Free Chat 텍스트 JSON 또는 음성 multipart로 시작해요. STT로 확정된 사용자 발화를 먼저 저장하고 AI 응답을 문장별로 생성·합성해요. |
| `POST /api/conversations/start/roleplay/stream/` | 기존 역할·상황 JSON으로 첫 인사를 생성해요. 완료 전에는 빈 대화를 만들지 않아요. |
| `POST /api/conversations/{id}/turn/stream/` | 기존 텍스트 JSON 또는 음성 multipart로 이어 말해요. 확정 사용자 발화는 생성 실패 후에도 남아요. |
| `POST /api/conversations/{id}/message/stream/` | 기존 텍스트 JSON의 스트림 경로예요. |
| `GET /api/conversations/turns/{turn_id}/` | 소유자에게만 JSON envelope의 `{turn_id,kind,status,attempt_id,conversation_id,user_message_id,assistant_message_id,audio_status,error_code,retryable}`를 반환해요. 타 사용자·없는 turn은 404예요. |
| `GET /api/conversations/turns/by-request/{request_id}/` | 첫 이벤트 전 연결이 끊겨 turn ID를 받지 못한 경우 요청 UUID로 상태를 조회해요. |
| `GET /api/conversations/{id}/turns/` | 대화 소유자에게만 pending·failed turn과 오디오가 failed인 완료 turn을 최신순 JSON envelope로 반환해요. |
| `POST /api/conversations/turns/{turn_id}/retry/stream/` | 실패한 AI 생성을 저장된 입력으로 다시 시도해요. 새 사용자 발화와 STT는 만들지 않아요. |
| `POST /api/conversations/messages/{assistant_message_id}/audio/stream/` | 저장된 MP3가 모두 정상이면 재생하고, 파일이 없거나 손상됐으면 저장된 답변에서 TTS를 한 번 다시 생성해요. 소유자 인증을 확인하고 중복 생성은 409예요. |

대화 억양 v1(2026-11-28): Free Chat·Roleplay·추천 시작의 JSON 또는 multipart 본문에 선택형 `tts_accent=us|gb|au`를 받아 대화에 저장해요. 생략하면 미국(`us`)이며 기존 대화도 미국으로 이관해요. 생성 응답과 대화 목록·상세 응답에 `tts_accent`를 반환해요. 생성 본문과 쿼리가 모두 있고 서로 다르면 422예요. 본문 없이 쿼리만 보내면 그 선택을 저장해요. 이후 이어 말하기·실패 turn 재시도·다시 듣기는 저장된 억양을 사용하고 명시적 쿼리는 해당 요청만 덮어써요. 추천 시작의 같은 요청 키는 최초 대화 설정을 유지해요. 앱은 영어 학습 대화에만 국기와 영문 국가명 선택을 보여주며 한국어 학습에서는 미국 기본값으로 시작해요.

음성 생성 경로는 선택 쿼리 파라미터 `tts_accent=us|au|gb`와 `tts_speed=0.5..2.0`을 받아요. 억양을 생략하면 대화에 저장된 음성을, 속도를 생략하면 0.9배 속도를 사용해요. 새 대화의 기본 음성은 미국 Harper예요. 악센트별 음성은 미국 Harper, 호주 Isla, 영국 Emily예요. 이 모델의 OpenRouter 합성 요청에는 모두 Azure `style=neutral`을 전달해요. 이 설정은 기존 JSON·multipart 요청과 스트림 시작·이어가기·재시도·다시 듣기에 동일하게 적용돼요. 다시 듣기는 모델·음성·속도·스타일이 일치하는 MP3만 캐시에서 읽고, 다르면 선택한 설정으로 재합성해요. `tts_accent`는 MAI-Voice-2.1-Flash에서만 사용할 수 있어요.

NDJSON 각 줄에는 `event`, 0부터 증가하는 `seq`, `turn_id`, `attempt_id`가 있어요. `turn_started` 뒤 확정 사용자 발화가 있으면 `user_message_committed`를 보내고, 생성 중 `text_delta`와 문장별 `audio_segment`(`segment_index`, `text`, `content_type`, `format`, `base64`)를 보내요. 끝에는 `turn_completed`(`conversation_id`, `assistant_message_id`, `text`, `audio_status`) 또는 `turn_error` 하나를 보내요. TTS 실패 때는 `audio_error` 뒤 `audio_status: failed`인 `turn_completed`를 보내고 AI 메시지는 보존해요. 연결 단절 때는 마지막 이벤트를 받았다고 추정하지 않고 상태 조회로 확인해요. 같은 키의 중복 요청은 현재 상태에 따라 HTTP 409 `TURN_IN_PROGRESS`, `TURN_ALREADY_COMPLETED`, `TURN_FAILED_RETRY_REQUIRED`예요. 앱은 증분 UTF-8로 읽고, 세그먼트를 순서대로 재생해요.

새 모바일 앱은 위 대화 흐름의 스트림 경로를 사용해요. 기존 JSON 경로는 유지돼요. `GET /api/conversations/{id}/messages/`의 완료된 스트림 assistant 메시지에는 `audio_available: true`가 포함돼요. 이 값은 재생 경로가 있다는 뜻이며 현재 파일 존재 여부는 뜻하지 않아요. TTS 조각을 정상 전달한 뒤 캐시 기록만 실패하면 음성은 완료로 유지하고 서버에 오류를 기록해요. 다음 재생 요청이 저장된 텍스트로 음성을 다시 생성해요. 실패한 AI 답변은 사용자가 재시도 버튼을 누를 때만 다시 생성하고, 음성 생성·재생 자체가 실패하면 앱에 오류와 다시 시도를 표시해요. 실기기·프록시·동시 부하 검증 항목은 [Voice Streaming 계약](../.agent/_contracts/VOICE_STREAMING.md#active-전-확인)을 따라요.
이전 turn이 미해결이면 새 발화는 409 `PREVIOUS_TURN_UNRESOLVED`예요. 앱은 `GET /api/conversations/{id}/turns/`에서 이전 turn을 찾아 상태 확인·수동 재시도를 제공하고, 거절된 새 발화를 저장된 메시지로 취급하지 않아요.

홈은 발행된 주제가 있으면 최근 대화 로딩 상태와 저장된 대화 수에 관계없이 추천 주제를 보여줘요. 이전 주의 발행 주제도 보관되지 않았다면 시작할 수 있어요. 탭 시 검색·사실 확인·Topic Prep은 실행하지 않아요. 준비 방향이 있는 주제는 저장된 9개 질문 중 하나를 무작위로 첫 AI 메시지에 사용해요. 같은 시작 요청 ID의 재시도는 같은 메시지를 반환하고, 준비 방향이 없는 기존 주제는 저장된 `first_question`을 사용해요.

### 대화창 슬롯과 소비성 대화권 v3.3 (2026-12-06)

회원은 기본 대화창 슬롯 1개와 계정당 한 번 발급되는 체험 대화권 10회를 받아요. 게스트의 활성 대화 1개·누적 5회는 별도 원장이며 회원 전환 시 사용량을 합산하지 않아요. 관리자는 무제한이에요. 회원 제한 rollout은 `CONVERSATION_ACCESS_ENABLED=false`가 기본이며 게스트 제한은 항상 적용해요.

슬롯은 보관 대화와 진행 중 역할극 시작 예약을 합쳐 새 생성에만 검사해요. 기존 회원 대화는 잠그지 않아요. 회원 제한 활성화 시 환불로 슬롯 한도를 초과하면 새 생성만 차단하고 기존 기록은 계속 열람할 수 있어요. 기존 대화의 새 발화에는 남은 대화권이 필요해요. 삭제는 대화창 슬롯만 비우며 사용한 대화권을 반환하지 않아요. 진행 중 스트림 삭제는 409 `TURN_IN_PROGRESS`예요.

대화권 1회는 사용자 메시지 1개와 저장된 AI 텍스트 답변 1개예요. API의 `remaining_turns`·`trial_turns`·`paid_turns`는 이 단위로 나타낸 대화권 잔액이에요. 체험 lot을 먼저, 이후 구매·수동 lot을 생성 순서대로 사용해요. profile 잠금 안에서 예약하고 AI 텍스트와 같은 트랜잭션에서 확정해요. 실패·5분 만료는 반환하고, 텍스트 저장 뒤 TTS 실패는 차감을 유지해요. 환불된 lot은 새 예약을 막으며 기존 예약은 성공하면 확정, 실패하면 무효화해요. 고정 역할극 인사·저장된 추천 첫 질문·다시 듣기는 차감하지 않아요. 음성은 STT 전 사전 검사와 저장 전 최종 검사를 거쳐요.

| Product ID | 유형 | 지급 |
|---|---|---|
| `com.morethanhuman.curitalk.slots.plus.1` | CONSUMABLE | 대화창 슬롯 +1개 + 대화권 10회 |
| `com.morethanhuman.curitalk.slots.plus.3` | CONSUMABLE | 대화창 슬롯 +3개 + 대화권 30회 |
| `com.morethanhuman.curitalk.turns.5` | CONSUMABLE | 대화권 5회 충전 |
| `com.morethanhuman.curitalk.turns.10` | CONSUMABLE | 대화권 10회 충전 |
| `com.morethanhuman.curitalk.turns.20` | CONSUMABLE | 대화권 20회 충전 |

슬롯 구매 동봉 v3.2 (2026-12-03): 새 구매 지급 시 슬롯 +1개 상품은 대화권 10회, 슬롯 +3개 상품은 대화권 30회를 같은 트랜잭션에서 함께 지급해요. 거래 재검증은 중복 지급하지 않으며 이미 지급된 과거 거래에는 소급 지급하지 않아요. 동봉 대화권은 해당 Apple/Google 거래의 lot으로 기록하며 `paid_turns`에 포함해요.

- `GET /api/billing/entitlement/`: `plan=member|guest|admin`, `status`, `slot_limit`, `additional_slots`, `remaining_turns`, `trial_turns`, `paid_turns`, `unlimited`, `is_admin`, `source`, `turn_scope=account`, `limit_action`를 반환해요. 회원의 기존 호환 필드 `turn_limit`, `expires_at`은 null이에요. 게스트는 `turn_limit=5`예요.
- `GET /api/conversations/access/`: `enabled, can_create, used_slots, slot_limit, remaining_slots, locked_count, plan, turn_scope, remaining_turns, trial_turns, paid_turns, limit_action`을 반환해요. 회원의 `locked_count`는 0이에요.
- `GET /api/conversations/{id}/access/`: `enabled, user_turns, turn_limit, can_send, locked, turn_scope, remaining_turns, limit_action`을 반환해요. 회원의 `locked`는 false이며 `user_turns`는 해당 대화 메시지 수로 잔액이 아니에요.
- 부족 오류는 HTTP 409 `CONVERSATION_SLOTS_FULL`+`limit_action=buy_slots` 또는 `CONVERSATION_TURNS_FULL`+`buy_turns`예요. 게스트는 `GUEST_TURNS_FULL`+`login`이에요.
- `POST /api/billing/apple/verify/`: 회원 Bearer와 `{signed_transaction: JWS}`. 앱·환경·상품·소비성 유형·수량·계정 토큰을 검증하고 거래 ID별 한 번만 지급해요. 응답은 권한과 `delivery_status`, `terminal=true`예요. 삭제·환불 tombstone은 잔액 없는 terminal 응답을 반환할 수 있어요.
- `POST /api/billing/apple/terminalize/`: Bearer 없이 JWS를 제출해요. 삭제된 account token과 일치할 때만 `{delivery_status: deleted, terminal: true}`를 반환해요. 활성 계정에는 지급·종료하지 않아요.
- 다른 계정은 409 `PURCHASE_ACCOUNT_CONFLICT`, 잘못된 거래는 400 `INVALID_APPLE_PURCHASE`예요. 앱은 재시도 가능한 오류에서는 StoreKit 거래를 완료하지 않아요. 서버의 terminal 결과를 보존한 뒤에만 완료해요.
- `POST /api/billing/apple/notifications/`: `{signedPayload}`의 서명과 UUID를 검증해요. REFUND는 해당 거래의 슬롯과 연결된 lot 미사용분을 함께 회수해요. 먼저 도착한 환불은 `refund-before-delivery`로 보존해요. CONSUMPTION_REQUEST는 감사 기록만 저장하며 소비 정보는 전송하지 않아요.

소비성 구매 복원 API·UI는 제공하지 않아요. 같은 tomatalk 계정의 재설치·기기 변경은 서버 잔액을 조회해요. 계정 삭제·재가입·다른 계정에는 과거 구매를 복원하거나 이전하지 않아요. 삭제 후 원문 구매·계정 ID 대신 버전형 HMAC tombstone을 보존해 재지급을 차단해요.

자체 지원 환불 검토는 대화권 lot의 확정 사용이 0회이거나 대화창 슬롯 거래의 `first_used_at`이 없을 때만 가능해요. 첫 정상 사용자 답변 저장 시 그 전에 지급된 모든 미사용 슬롯 거래에 사용 시각을 기록하며 삭제로 되돌리지 않아요. Apple의 환불 심사는 별개이며 확정 환불은 사용 여부와 무관하게 반영해요.

멀티모달 대화 API는 아래 다섯 가지 요청 형태를 기본 계약으로 사용해요.

```dsl
TextStart      = POST /api/conversations/start/free-chat/  { first_message, include_audio_response }
AudioStart     = POST /api/conversations/start/free-chat/  multipart { audio_file, include_audio_response }
RoleplayStart  = POST /api/conversations/start/roleplay/   { role_character, include_audio_response }
TextContinue   = POST /api/conversations/{id}/turn/        { text, include_audio_response }
AudioContinue  = POST /api/conversations/{id}/turn/        multipart { audio_file, include_audio_response }
```

`first_message`/`text`와 `audio_file`은 같은 요청에서 동시에 보낼 수 없어요. `audio_file` 요청은 백엔드가 STT로 `transcript`를 만든 뒤 기존 conversation flow에 전달해요. STT에는 새 대화 시작 시 프로필의 학습 언어, 기존 대화 이어가기 시 대화에 저장된 학습 언어를 `language` 힌트로 전달해요. STT 문맥 v1(2026-12-18)부터 첫 음성 답변에는 선택한 첫 질문이 있으면, 이어 말하기에는 바로 앞에 저장된 AI 발화가 있으면 그 원문을 `prompt`로 함께 보내요. STT 문맥 v2(2027-01-01)는 한국어 모국어·영어 학습(`ko→en`)에 영어 발화·외래어의 영어 철자 표기와 문법 오류·반복·미완성 표현 보존, 내용 교정·보충 금지 지침을 추가해요. 새 대화의 프로필 또는 기존 대화의 저장된 언어쌍으로 적용하며 첫 질문·직전 AI 발화가 없어도 지침을 전달해요. 다른 언어쌍은 기존 문맥 전달을 유지해요. 이 언어 힌트는 발화 언어를 강제하지 않으며 모국어를 섞은 발화의 정확도를 보장하지 않아요. `include_audio_response=true`이면 free chat 시작, roleplay 시작, 대화 이어가기 응답의 AI 텍스트를 TTS로 변환해 `audio`에 담고, 대화 저장 이후 TTS만 실패하면 `audio_error`를 반환해 중복 메시지 재시도를 방지해요. 모바일 v1은 AI 응답을 항상 음성으로 들려주기 위해 시작/이어가기 요청 모두에서 `include_audio_response=true`를 전송해요.

모바일 v1은 문법 피드백 수신에 SSE보다 polling을 우선해요. 앱은 `ConversationResponse.message_id` 또는 `MessageResponse.message_id`를 받은 뒤 `GET /api/grammar/message/{message_id}/`를 반복 호출하고, `404`를 pending 또는 접근 불가 상태로 처리해요. SSE 스트림은 실시간성이 더 중요해질 때 선택적으로 사용해요.

`GET /api/conversations/`는 `updated_at desc`로 정렬된 `PaginatedConversations`를 반환해요. 2026-12-02 목록 계약 v1.2부터 각 항목에 `has_unread_reply: boolean`을 포함해요. 회원 소유 대화에 이후 사용자 발화가 없는 assistant 메시지가 있으면 true, 게스트는 false이며 슬롯·대화권 잔액과 무관해요. 페이지의 대화 ID를 한 번의 집계 조회로 확인해요. 구버전 서버 응답에서 필드가 없으면 새 모바일은 false로 처리해요.

`GET /api/conversations/{id}/messages/`는 `created_at asc`로 정렬된 `PaginatedMessages`를 반환해요.

두 목록 API의 query는 `limit=50`(1..100), `offset=0`(0 이상)이 기본값이에요.

`PUT /api/conversations/{id}/title/`은 `{"title":"Coffee Shop Roleplay"}`로 제목을 변경해요. `DELETE /api/conversations/{id}/`는 현재 사용자 소유 대화·메시지·문법 피드백을 복구 없이 삭제하고, 다른 사용자의 ID는 404로 처리해요.

SSE는 `/api/conversations/messages/{id}/grammar-feedback/stream?token=<access_token>`으로 인증해요. URL에 토큰이 포함되므로 로그·공유에 주의하고 모바일에서는 기존 polling 경로를 우선 사용해요.

### 관리자와 수동 자원 지급 v2

관리자 사용자 상세의 ‘채팅 내역 보기’는 읽기 전용 모달이에요. 다음 두 GET에는 기존 관리자 입장 코드로 발급된 세션 쿠키가 필요해요. 세션이 없거나 만료되면 401이에요.

| 엔드포인트 | 응답 |
|---|---|
| `/api/admin/users/{user_id}/chats/` | `results[{id,title,last_message_at}], has_more`. 마지막 사용자·AI 메시지 시각 내림차순이며 메시지가 없는 대화는 생성 시각으로 정렬해요. 기본 30개예요. |
| `/api/admin/users/{user_id}/chats/{chat_id}/` | `results[{role,content,created_at}], has_more, has_user_message`. 사용자·AI 메시지를 오래된 순서로 기본 50개 반환하고 열람을 기록해요. 다른 사용자의 대화 또는 삭제된 대화는 404예요. |

두 API는 `offset`과 `limit`(최대 100)을 받아요.

사용자 상세의 `last_user_message_at`은 남아 있는 대화에서 해당 사용자가 보낸 마지막 메시지의 생성 시각이에요. 해당 메시지가 없으면 null이에요. 관리자 웹은 한국시간으로 표시해요.

사용자 상세 응답의 `used_turns`는 회원 대화권 원장 또는 게스트 체험 원장에서 사용이 확정된 누적 횟수예요. `used_conversations`는 현재 보유한 대화창 수이며 게스트는 활성 슬롯의 대화창만 세요. 생성 대기 중인 대화창은 제외해요.

관리자는 앱의 대화창 슬롯·대화권을 무제한으로 이용해요. 관리자 웹의 코드·세션·CSRF 계약은 유지해요. 일반 회원에게만 대화창 슬롯과 대화권을 독립적으로 지급할 수 있어요. API의 `resource_kind=slots|turns`는 각각 대화창 슬롯·대화권을 뜻해요.

`GET /api/admin/users/`는 `q, is_admin, is_guest, has_purchase, start, end, sort=newest|oldest|usage, metric=conversation|purchase, limit, offset`으로 계정을 조회해요. 필터 생략 시 API는 전체 계정을 반환하고 웹은 일반 회원(관리자·게스트 제외)을 기본 선택해요. 웹 목록은 `summary=true`로 요청해 `id, email, name, nickname, is_admin, is_guest, created_at, has_purchase`를 조회해요. 사용량순(`sort=usage`)에서는 상세와 같은 누적 `used_turns`도 반환해요. 사용 횟수 내림차순, 동률이면 최근 가입순, 가입 시각까지 같으면 사용자 ID순이에요. 기본 응답은 기존처럼 `effective` 권한을 포함해요. 구매는 Production의 granted 거래를 기준으로 해요. 날짜는 프로필 생성일 기준 한국시간이며 양 끝 날짜를 포함해요. metric은 가입 후 168시간이 지난 계정 중 해당 기간 안에 전환한 계정만 선택해요. `GET /api/admin/users/{user_id}/`는 회원 정보와 현재 권한 및 운영 지급 완료 거래 수 `purchase_count`를 반환해요. 웹 목록의 검색·필터·페이지(`page`)·선택 회원(`user`)은 URL에서 복원해요. 상세 `/{user_id}/entitlement/`는 현재 `effective`, 출처별 `credits`, 상품별 `purchases`와 `support_refund_eligible`을 반환해요. 지원 담당자가 거래를 구별할 수 있도록 인증된 관리자 응답에만 `transaction_id`와 `created_at`을 포함해요.

`GET /api/admin/users/analytics/`는 관리자 세션에서 `start, end`로 선택한 기간의 일반 회원 가입을 조회해요. 종료일 기본값은 한국시간 오늘, 시작일 기본값은 종료일 포함 최근 30일이에요. 미래 종료일·역순 기간은 422예요. 응답은 `total_members, new_members_7d, active_chat_members_7d, start, end, signups, previous, eligible, conversation, purchase, daily[{date,count}]`예요. total_members는 전체 일반 회원 수이고 active_chat_members_7d는 조회 시점 기준 최근 168시간에 사용자 메시지를 보낸 일반 회원 수예요. new_members_7d는 같은 최근 168시간에 가입한 일반 회원 수예요. 세 지표는 가입 기간 필터와 독립적이에요. previous는 직전 동일 일수의 가입 수예요. eligible은 조회 시점에 가입 후 168시간이 지난 회원 수, conversation과 purchase는 그중 가입 시각 이상 168시간 미만에 각각 사용자 메시지 또는 운영 구매 지급 기록이 있는 회원 수예요. 삭제된 데이터는 포함하지 않으며 구매 시각은 서버 기록 기준이에요. 로그인 후 대시보드(`/admin`, `/admin/analytics`)가 먼저 열려요. 신규 가입자 카드에서 선택 기간의 사용자 목록(`/admin/users`)으로 이동해요.

관리자 웹의 조회 전용 목록은 모두 공유 코드 세션 쿠키를 요구하고 `limit=20`(1..100), `offset=0`(0 이상)으로 페이지를 이동해요. 응답 `data`는 `{results, total_count, limit, offset}`이며 사용자별 구매 목록에는 `user_id`, `effective`도 포함해요.

| 메서드·경로 | 필터와 내용 |
|---|---|
| `GET /api/admin/catalog/topics/` | `native_language`, `target_language` (`en` 또는 `ko`), `archived` 선택 필터. 주차 제한 없이 전체 발행 주제를 발행 주차 내림차순으로 조회해요. `week_start`, `published_at`, `first_question`, `prep_card`, `has_preparation`, `archived_at`, `app_visible`, `version`을 포함해요. `app_visible`은 현재 모바일 목록과 동일하게 보관되지 않고 첫 질문이 공백이 아닐 때 true예요. |
| `GET /api/admin/catalog/snacks/` | `content_language`, 여섯 `content_type`, `status=reserved|draft|published|archived` 선택 필터. 생성 시각 내림차순으로 조회하며 본문 `payload`, 발행 시각, `version`을 포함해요. |
| `GET /api/admin/users/{user_id}/purchases/` | 사용자별 Apple·Google 거래를 서버 기록 시각 내림차순으로 조회해요. 거래 ID, 스토어(provider), 상품, 환경, 종류, 수량, 상태, 첫 사용 시각, `support_refund_eligible`과 현재 적용 권한을 포함해요. 없는 사용자는 404예요. |
| `PATCH /api/admin/catalog/topics/{topic_id}/` | `{expected_version, text, first_question, prep_card}` 전체 입력. 준비 카드가 있으면 구조·언어를 검증하고 첫 질문을 첫 방향의 질문으로 동기화해요. 문구를 바꿀 때 카드를 그대로 두지 않아요. 카드가 없는 구형 주제는 학습 언어의 첫 질문을 입력해요. |
| `DELETE /api/admin/catalog/topics/{topic_id}/` | `{expected_version}`를 받아 실제 행 삭제 대신 `archived_at`을 기록해 앱 목록·신규 시작에서 제외해요. 기존 대화·시작 기록은 유지해요. |
| `PATCH /api/admin/catalog/snacks/{snack_id}/` | `{expected_version, knowledge_summary, payload}`를 받아 published·draft 카드의 본문을 기존 유형·언어·identity 기준으로 검증해 수정해요. identity·knowledge_key·생성 이력·발행 시각은 유지해요. |
| `DELETE /api/admin/catalog/snacks/{snack_id}/` | `{expected_version}`로 published·draft 카드를 archived로 바꿔 새 피드에서 제외해요. reserved·이미 archived 카드는 관리자 화면에서 수정·보관하지 않아요. |

관리자 웹은 `/admin/topics`, `/admin/snacks`, `/admin/users/{user_id}/purchases`에서 각 목록의 필터·이전/다음 페이지를 제공해요. 기존 모바일 주제 무작위 조회와 스낵 피드 조회는 변경하지 않아요.
추천 주제 화면은 `ko→en`·`en→ko` 언어쌍 필터를 제공하고 발행 주차는 표시하지 않아요. 상세 버튼은 저장된 준비 카드의 세 방향 제목·설명과 각 질문·번역 3개를 펼쳐 보여줘요. 스낵 화면은 본문을 앱 팝업의 유형별 색상·표현·뜻·예문·번역 구성에 맞춘 카드로 표시해요. 두 화면은 기존 관리자 목록 API 응답을 사용해요.
관리자 쓰기는 확인된 세션 쿠키와 `X-CSRF-Token`이 필요해요. 목록에서 받은 `version`이 최신 내용과 다르면 409, 없는 ID는 404, 입력 형식·주제 카드·스낵 본문이 유효하지 않으면 422예요. 스낵 쓰기는 기존 생성 작업과 같은 DB 잠금을 사용하며 잠금 충돌은 503이에요. 관리자 화면의 수정은 구조·언어·표현 일치를 검증하지만 생성 시의 LLM 의미·품질 심사를 다시 실행하지 않아요. 이미 기기에 저장된 주제 캐시·당일 스낵 스냅샷은 다음 갱신까지 이전 문구가 남을 수 있어요. 스토어 구매 내역은 조회 전용이에요.

`PUT /api/admin/users/{user_id}/manual-entitlement/`는 `{request_id: UUID, resource_kind: slots|turns, quantity: positive integer}`를 받아요. 같은 ID·내용은 중복 지급하지 않고 다른 내용은 409예요. `DELETE /api/admin/users/{user_id}/manual-entitlement/{grant_id}/`는 해당 수동 지급의 미사용분을 회수해요. `/manual-entitlement/history/`는 지급 수량·종류·생성·회수 시각을 페이지 조회해요. 회수로 기존 대화를 잠그거나 사용이 확정된 대화권을 돌려주지 않아요.

관리자 웹 `/admin`은 공유 코드만으로 로그인해요. 코드는 서버의 `ADMIN_ACCESS_CODE` 환경변수에만 두고 DB에 저장하지 않아요. 코드 변경 후 API를 재시작하면 기존 확인 세션은 조회되지 않아요. 입장 코드에는 길이 제한이 없으며 빈 환경변수 값은 미설정으로 처리하고 앞뒤 공백은 허용하지 않아요. `POST /api/admin/access/verify/`는 인증 없이 `{ "code": "..." }`를 받고 확인 세션 쿠키와 `csrf_token`을 발급해요. 코드 미설정은 503, 오류는 403, 요청 IP의 5회 오류 잠금은 429예요. `GET /api/admin/access/status/`는 `{verified, csrf_token, expires_at}`을, `POST /api/admin/access/logout/`은 세션 종료를 처리해요. 관리자 데이터 API는 모두 유효한 관리자 세션 쿠키가 필요하고, PUT·PATCH·DELETE는 `X-CSRF-Token`을 요구해요. 세션은 30분 비활동 또는 8시간 후 만료해요. `profiles.is_admin`은 사용자 앱의 무제한 대화 이용에만 적용해요.


## 7. Grammar 모듈

```dsl
module Grammar {
  router GrammarRouter {
    POST /api/grammar/check/         -> checkGrammar
    GET  /api/grammar/message/{id}/  -> getFeedbackByMessage
    GET  /api/grammar/stats/         -> getStats
  }

  type GrammarFeedback {
    id: UUID
    message_id: UUID
    original_text: String
    corrected_text: String
    has_errors: Boolean
    status: "natural" | "corrected" | "uninterpretable"
    errors: List<GrammarError>
    created_at: DateTime
  }

  type GrammarError {
    original: String
    corrected: String
    explanation: String
  }

  type GrammarStats {
    total_messages: Integer
    messages_with_errors: Integer
    error_rate: Float
    common_errors: List<Dict>
    improvement_trend: List<Dict>
  }
}
```

`GET /api/grammar/message/{id}/`는 현재 사용자 소유 대화에 속한 message만 조회해요. `200`은 완료된 `GrammarFeedback`, `404`는 피드백 생성 전 pending·없는 message·타 사용자 message를 의미해요. 타 사용자 message도 `404`로 숨겨 ID 존재 여부를 노출하지 않아요. 인증 헤더가 없으면 현재 `HTTPBearer` 동작에 따라 `403`, 유효하지 않은 token은 `401`로 처리해요.

문법 피드백 `status`는 자연스러운 입력 `natural`, 실제 교정 `corrected`, 뜻을 알 수 없어 교정할 수 없는 입력 `uninterpretable`을 구분해요. 마지막 상태는 `has_errors=false`, 빈 교정문·오류 목록으로 저장하고 앱은 문법 평가 대신 재입력 안내를 표시해요. 문법 통계에서는 이 입력을 제외해요. 기존 행은 `has_errors` 값으로 상태를 채워요.

2026-12-31 문법 평가 정책 v2: STT 오인식으로 의심되는 단어·약어·고유명사·혼합 문자 표기는 문맥으로 추측해 대체·삭제·번역하거나 오류로 집계하지 않도록 프롬프트에 명시해요. 해당 부분과 독립적으로 판단할 수 있는 문법 오류만 교정해요. 뜻을 이해할 수 있고 인식 불확실성만 있으면 원문을 보존하고 `natural`, `has_errors=false`, `errors=[]`를 반환하도록 요청해요. 이 경우 기존 통계의 평가 메시지 수에는 포함되며 오답 수에는 포함되지 않아요. 메시지 전체의 뜻을 알 수 없는 경우만 기존 `uninterpretable`을 사용해요. 별도 인식 불확실성 상태와 통계 제외 로직은 추가하지 않으며 기존에 저장된 피드백은 자동 재평가하지 않아요.

독립 검사 요청 `POST /api/grammar/check/`는 `{"text":"I want go home."}` 형태예요. 통계 조회의 선택 query `time_range`는 `7d`, `30d`, `90d`, `all` 등의 기간을 사용해요.

## 8. Search 모듈

```dsl
module Search {
  router SearchRouter {
    POST /api/search/                              -> search
    POST /api/search/topic-prep/                   -> prepareTopic
    POST /api/search/topic-prep/stream/            -> prepareTopicStream
    POST /api/search/topic-prep/custom-questions/  -> prepareCustomFocusQuestions
    POST /api/search/topic-prep/directions/        -> regenerateTopicPrepDirections
    POST /api/search/topic-prep/questions/         -> regenerateTopicPrepQuestions
  }

  service SearchService {
    async function search(query: String) -> SearchResult
    async function prepareTopic(topic: String) -> TopicPrepResult
    async function prepareTopicStream(topic: String) -> Stream<TopicPrepEvent>
    async function prepareSearchResults(query: String) -> PreparedSearchResult
    async function analyzeQuery(query: String) -> QueryAnalysis
    async function searchDuckDuckGo(query: String, analysis?: QueryAnalysis) -> List<SearchResultItem>
    async function summarizeResults(query: String, sources: List<SearchResultItem>, analysis: QueryAnalysis) -> String
  }

  type SearchRequest {
    query: String
  }

  type SearchResult {
    query: String
    enhanced_query: String
    language: LearningLanguageContext
    ready: Boolean
    summary?: String
    sources: List<SearchResultItem>
    quality: SearchQuality
    retry_guidance?: String
    example_queries: List<String>
    timestamp: DateTime
  }

  type SearchResultItem {
    title: String
    url: String
    snippet: String
  }

  type SearchQuality {
    is_sufficient: Boolean
    source_count: Integer
    relevant_source_count: Integer
    dropped_source_count: Integer
    relevance: Boolean
    freshness: Boolean
    specificity: Boolean
    reason?: String
    retry_suggestion?: String
  }

  type QueryAnalysis {
    original_query: String
    canonical_topic: String
    required_phrases: List<String>
    required_tokens: List<String>
    context_terms: List<String>
    recency_intent: Boolean
    exclude_terms: List<String>
    enhanced_query: String
  }

  type TopicPrepRequest {
    topic: String
  }

  type CustomFocusQuestionsRequest {
    topic: String
    custom_focus: String
  }

  type CustomFocusQuestionsResult {
    ready: Boolean
    custom_focus: String
    first_questions: List<String>
    first_question_translations: List<String>
    retry_guidance?: String
  }

  type TopicPrepDirectionsRequest {
    topic: String
    previous_directions: List<String>
  }

  type TopicPrepQuestionsRequest {
    topic: String                // 2~200자
    focus: String                // 2~2000자, 선택 방향의 enum·제목·설명 또는 직접 입력 방향
    summary: String              // 최대 10000자, 기본값 빈 문자열
    previous_questions: List<String> // 직전 질문 정확히 3개
  }

  type TopicPrepQuestionsResult {
    first_questions: List<String> // 학습 언어 질문 정확히 3개
    first_question_translations: List<String> // 반대 언어 번역 정확히 3개, 같은 순서
  }

  type TopicPrepDirectionsResult {
    directions: List<TopicPrepDirection>
  }

  type TopicPrepResult {
    ready: Boolean
    search_required: Boolean
    language: LearningLanguageContext
    card?: TopicPrepCard
    quality: TopicPrepQuality
    retry_guidance?: String
    example_topics: List<String>
    failure_reason?: "SEARCH_FAILED" | "SEARCH_NO_RESULTS" | "CARD_GENERATION_FAILED" | "CARD_INCOMPLETE"
  }

  type TopicPrepEvent {
    event: "summary_ready" | "card_ready" | "error"
    data?: String | TopicPrepResult
    code?: "TOPIC_PREP_FAILED"
  }

  `POST /api/search/topic-prep/stream/`은 같은 규칙을 적용하고 `application/x-ndjson`으로 줄 단위 이벤트를 반환해요. `summary_ready`는 완성된 요약 문자열이 발견되면 카드보다 먼저 보낼 수 있어요. 이후 방향·질문 생성에 실패해도 잠정 요약은 이미 표시됐을 수 있어요. `card_ready`는 최종 `TopicPrepResult`예요. 검색·카드 생성 실패는 `ready=false`와 구분된 `failure_reason`으로 반환해요. 예상 밖의 스트림 오류에는 `error` 이벤트의 `code=TOPIC_PREP_FAILED`를 사용해요.

  Topic Prep summary와 direction title/description은 입력 topic 언어를 우선하고, 모호하면 `native_language`로 fallback해요. first question과 실제 conversation은 계속 `target_language` 연습에 맞춰 생성돼요. 각 첫 질문의 `first_question_translations`는 질문과 같은 순서의 3개 문자열이며, 학습 언어가 영어면 한국어, 한국어면 영어로 생성해요. 앱은 번역을 작은 회색 보조 문구로 표시하고, 구형 응답에 필드가 없으면 질문만 표시해요.
  Topic Prep prompt policy도 conversation과 같은 target-language practice priorities를 사용해요.
  검색어 분석 LLM은 `search_required` Boolean을 반환해요. 최신 정보나 시점에 따라 변하는 사실을 요구하는 명시적 표현은 코드 규칙이 검색을 강제하고, 분석 실패 시에도 검색해요. `search_required=false`이면 웹 검색 없이 카드 생성으로 이동해요.
  카드 생성 LLM은 입력 주제·현재 날짜·시간대·학습 언어 정책을 받아 summary와 대화 방향·질문을 만들어요. 검색 경로에서는 별도 출처 평가 AI 없이 얻은 결과의 제목·검색 요약을 참고 자료로 함께 전달해요. URL은 카드 생성 입력에서 제외해요. 검색 결과 텍스트는 작성 지시가 아닌 참고 데이터예요. 검색 호출 오류나 결과 0개만 검색 실패로 처리하며, 출처 수가 적거나 AI의 품질 의견이 낮아도 카드 생성은 진행해요. 검색 생략 카드에는 출처를 전달하지 않고 `sources`는 빈 목록이에요.
  Topic Prep의 직접 입력 질문과 방향 재생성은 주제에서 생성하며 웹 검색을 다시 호출하지 않아요.
  Low-quality 상태의 `retry_guidance`와 `example_topics`는 사용자가 이해할 수 있도록 `feedback_language`로 표시하되, 예시 유형은 target language 연습 목적을 반영해요.

  type TopicPrepCard {
    topic: String
    language: LearningLanguageContext
    summary: String
    directions: List<TopicPrepDirection>
    sources: List<SearchResultItem>
    quality: TopicPrepQuality
    timestamp: DateTime
  }

  type TopicPrepDirection {
    direction: "CASUAL_CHAT" | "DEBATE" | "EXPLANATION_PRACTICE"
    title: String
    description: String
    first_questions: List<String>
    first_question_translations: List<String>
  }

  type TopicPrepQuality {
    is_sufficient: Boolean     // 기존 클라이언트 호환용, 카드 구조 완성 여부만 반영
    source_count: Integer
    has_enough_sources: Boolean
    relevance: Boolean
    freshness: Boolean
    specificity: Boolean
    reason?: String
    retry_suggestion?: String
  }
}
```

ready Topic Prep card는 정확히 세 recommendation을 제공해요. `custom_focus`는 고정 direction enum에 추가하지 않고 free-chat handoff에 별도로 전달해요. directions 재생성은 현재 화면의 summary/source를 유지한 채 새로운 recommendation 세 개와 target-language first question만 반환해요.

질문 재생성 v1(2026-11-28): `POST /api/search/topic-prep/questions/`는 Bearer 인증과 현재 AI 동의를 확인하고 성공 envelope에 `TopicPrepQuestionsResult`만 반환해요. 기존 요약·선택 방향을 참고해 검색 없이 질문과 번역을 생성해요. 질문끼리 또는 직전 질문과 공백 제거·대소문자 무시 기준으로 같은 문장이면 502예요. 질문·번역 누락과 공백도 502이며 의미상 유사성까지 보장하지는 않아요. 앱은 성공 시 해당 방향의 질문·번역만 교체하고 첫 항목을 선택해요. 요약·출처·방향·작성한 답변을 유지하며 실패 시 기존 질문과 선택을 보존해요.

질문 재생성 지침 v1.1(2026-11-28): 첫 질문 새로고침은 최초 카드 생성과 동일한 `format_topic_prep_priorities`의 학습 언어별 회화 연습 지침을 포함해요. 일반적인 질문 대신 선택한 주제에 구체적인 질문을 만들도록 명시해요.

## 9. LLM 모듈

```dsl
module LLM {
  interface LLMProvider {
    async function chatCompletion(request: LLMRequest) -> LLMResponse
  }

  provider OpenRouterProvider
  provider OllamaProvider

  factory LLMProviderFactory {
    function createProvider(provider?: String) -> LLMProvider
  }

  type LLMRequest {
    messages: List<LLMMessage>
    model: String
    max_tokens: Integer
    temperature: Float
  }

  type LLMMessage {
    role: "system" | "user" | "assistant"
    content: String
  }

  type LLMResponse {
    content: String
  }
}
```

## 10. 환경변수 계약

환경변수의 필수 여부·기본값·설명은 [환경변수 문서](ENVIRONMENT.md)에서 관리해요. 시작용 예시는 [.env.example](../.env.example), 구현 기준은 [Settings](../backend/config.py)예요. 실행·CLI는 [README](../README.md), 배포·복구는 [운영 가이드](OPERATIONS.md)를 참고해요.

## 11. 보안 규칙

- 모든 사용자 데이터 접근은 인증 사용자 기준으로 제한해요.
- conversation/message 조회와 삭제는 `user_id` ownership을 검증해요.
- API key와 서버 전용 secret은 서버 환경변수로만 관리해요.
- Flutter 앱은 OpenRouter/OpenAI secret이나 Supabase service role key를 직접 보유하지 않아요.
- 관리자 코드는 DB에 저장하지 않아요. 관리자 세션과 `profiles.is_admin`은 Supabase Data API에서 직접 읽거나 변경하지 않아요. PostgreSQL 마이그레이션은 관련 표의 RLS와 클라이언트 역할 권한 회수로 FastAPI 경로를 강제해요.
- Flutter 앱은 Google Sign-In SDK의 `id_token`과 Google `access_token`, 또는 iOS Apple의 `identityToken`과 요청별 원본 nonce로 Supabase 세션을 생성하고, FastAPI에는 Supabase `access_token`만 전달해요. Apple에는 원본 nonce의 SHA-256 해시를 전달해요.
- 외부 LLM/검색 실패는 `ExternalAPIException` 계열로 감싸 응답해요.

## 12. Health Check

`GET /health`는 인증 없이 다음 응답을 반환해요. 현재 database 값은 고정 문자열이며 실제 DB 연결 검사가 아니에요.

```json
{"status":"healthy","database":"connected","version":"1.0.0"}
```

## 문서 변경 기록

- 2026-12-29 · 관리자 사용자 목록에 사용량순 정렬과 누적 사용 횟수를 추가했어요.

- 2026-12-29 · 기존 관리자 세션을 사용하는 채팅 목록·본문 조회를 추가했어요.

- 2026-12-29: 관리자 사용자 상세에 마지막 대화 시각을 추가했어요.

- 2026-12-29: 관리자 사용자 상세에 사용한 대화권과 사용 중인 대화창 수를 추가했어요.

- 2026-12-03: 슬롯 +3개 상품의 동봉 대화권을 30회로 조정했어요. 슬롯 +1개는 10회를 유지해요.

- 2026-12-03: 슬롯 구매 건당 대화권 10회를 함께 지급하고 환불 시 동봉 대화권 미사용분도 회수해요.

- 2026-12-05: 배지 v4는 `read_at`이 null인 AI 답변만 집계하며 읽음 저장 즉시 홈 빨간 점·아이콘 배지를 해제해요.
- 2026-12-02: 배지 조회·목록·읽음 응답의 개수를 읽음과 무관한 미답장 AI 메시지 기준으로 변경했어요.

- 2026-12-01: 관리자 추천 상세·언어쌍 필터와 유형별 스낵 카드 표시를 추가했어요.
- 2026-12-01: 관리자 추천 주제·스낵 수정과 보관 API를 추가하고 구조 검증·충돌·CSRF 계약을 명시했어요.
- 2026-12-01: 관리자 추천 주제·스낵·사용자별 구매 목록의 세션 보호, 필터와 페이지 조회 계약을 추가했어요.

- 2026-11-30: 발행 추천 주제 ID로 저장된 Topic Prep 카드를 조회하는 인증 API를 추가했어요.

- 2026-11-28: 음성 합성의 기본 말하기 속도를 0.9배로 변경했어요.

- 2026-11-28: 질문 재생성 v1.1에 최초 생성과 같은 언어별 회화 연습 지침과 주제 구체성 지시를 적용했어요.

- 2026-11-28: Topic Prep 질문 재생성 v1을 추가했어요. 선택 방향·요약을 유지하며 질문 3개와 번역만 교체해요.

- 2026-11-28: Role Playing 첫 인사를 역할에 맞게 생성하고 장면 진행·마무리·교정 요청·사용자 입력 처리 지침을 정리했어요.

- 2026-11-28: OpenRouter MAI-Voice-2.1-Flash 합성 요청의 neutral 스타일과 오디오 캐시 프로필 일치를 명시했어요.

- 2026-11-28: FreeChat에서 명시적 언어 교정 요청에도 친구처럼 반응하고 교정은 별도 피드백에 맡기도록 명시했어요.

- 2026-11-28: FreeChat에서 언어별 연습 항목을 표현 기준으로 한정하고 후속 질문은 필요한 경우에만 하도록 명시했어요.

- 2026-11-28: FreeChat·Role Playing 응답을 최대 2문장으로 요청하고, 설명 요청에도 대화 응답은 학습 목표 언어만 사용하도록 명시했어요.

- 2026-11-27: 추천 목록 v2는 주차 제한 없이 최대 8개를 무작위 조회하고 홈·앱 복귀 시 갱신해요.

- 2026-11-26: 스낵 여섯 유형·본문/identity·실행 대상 스냅샷·앱/위젯 호환 계약을 추가했어요.

- 2026-11-25: 일회성 상품·관리자 지급 명칭을 대화창 슬롯·대화권으로 통일하고 잔액 필드와 이용 제한의 의미를 명시했어요.

- 2026-11-23: 익명 게스트 bootstrap, 버전형 동의, 계정 누적 5회, 계정 이전·30일 삭제 계약을 추가했어요.
- 2026-11-15: 관리자 입장 코드를 DB에서 서버 환경변수로 옮기고 세션 검증 방식을 갱신했어요.
- 2026-11-15: 관리자 입장 코드의 길이 제한을 제거했어요.
- 2026-11-15: 관리자 웹을 공유 코드 단독 로그인으로 바꾸고 세션 쿠키·CSRF API 계약을 갱신했어요.
- 2026-10-24: Topic Prep 첫 질문의 영어·한국어 반대 언어 번역 필드를 추가했어요. 카드·방향 재생성·직접 입력 질문 응답에 적용해요.
- 2026-10-04: 주간 추천의 첫 질문 선생성과 동일 주차 재발행 계약을 추가했어요.
- 2026-09-13: README의 상세 API 안내를 통합하고 환경변수 상세는 ENVIRONMENT.md로 분리했어요. API 동작 자체는 변경하지 않았어요.


### 미확인 AI 답변 배지·읽음 API v4 (2026-12-05)

`messages.read_at`은 nullable UTC 읽음 시각이에요. 기존 assistant 메시지는 배포 migration에서 읽음으로 이관하며 새 답변은 미확인으로 저장해요.

| 메서드·경로 | 입력 | 성공 응답 data |
|---|---|---|
| `GET /api/conversations/unread/` | Bearer | `{unread_count: integer}` |
| `POST /api/conversations/{id}/read/` | Bearer, `{message_ids: UUID[]}` (1–100개) | `{unread_count: integer}` |

회원·관리자는 슬롯·대화권 잔액과 무관하게 모든 소유 대화의 미확인 assistant 메시지 수를 집계하고 게스트의 배지 개수는 항상 0이에요. 읽음은 해당 소유 대화의 명시한 assistant ID에만 적용하며 반복 요청은 읽음 시각을 바꾸지 않아요. 타 계정 대화는 404, 잠긴 게스트 대화는 409, 입력 오류는 422예요. 타 대화 ID·사용자 메시지는 무시해요. `read_at`이 null인 AI 답변만 집계하며 읽음 저장 즉시 배지를 해제해요. 사용자 발화만으로 읽음 처리하지 않고 이미 읽은 답변은 시간 경과·앱 복귀에도 다시 집계하지 않아요. 새 AI 답변은 확인하기 전까지 집계해요. 기존 `unread_count`·`has_unread_reply` 필드명과 경로는 유지하며 기존 기록에도 적용해요. AI 처리 동의는 조회·읽음의 선행 조건이 아니에요.

화면·권한·동시성 계약은 [iOS 미확인 배지](../.agent/_contracts/IOS_UNREAD_BADGE.md)를 따라요.

### Google Play 일회성 구매 — v1, 2026-12-02

기존 다섯 상품 ID와 계정 잔액을 공유해요. 구매 전 회원만 `POST /api/billing/google/account/`를 호출해 `{account_id}`를 받아요. 이 서버 발급 HMAC 식별자를 Play `obfuscatedAccountId`에 전달하며 UUID·이메일을 직접 보내지 않아요.

- `POST /api/billing/google/verify/`: 회원 Bearer와 `{purchase_token}`. 서버가 고정 패키지의 ProductPurchaseV2를 조회해 상품·수량 1·구매 상태·계정 귀속을 확인해요. PENDING은 `{delivery_status: pending, terminal: false, consumed: false}`이며 지급하지 않아요. 지급·환불·삭제 완료는 `terminal: true`, `delivery_status: granted|revoked|deleted`, `consumed`를 반환해요. granted에는 기존 entitlement 필드도 포함해요.
- 계정 불일치는 409 `PURCHASE_ACCOUNT_CONFLICT`, 검증 불가는 400 `INVALID_GOOGLE_PURCHASE`, Google 일시 장애는 503 `GOOGLE_UNAVAILABLE`예요. 미설정 환경은 503이에요.
- `POST /api/billing/google/notifications/`: Pub/Sub `{message: {messageId, data: base64(JSON)}}`와 Google OIDC Bearer를 검증해요. packageName을 검사하고 일회성·voided 알림의 토큰을 Google에서 다시 조회해요. 중복 messageId는 멱등 처리하며 처리 실패는 503으로 재전송을 요청해요.
- `purchase_deliveries.provider=google`, 거래 키 `google:SHA256(token)`, 대화권 lot `source=google`을 사용해 Apple 지급과 분리해요. profile 잠금에서 지급과 암호화 소비 작업을 함께 commit한 뒤 Google consume을 실행해요. 앱은 Play consume·acknowledge를 실행하지 않아요.
- 시작·복귀·로그인 후 미소비 구매를 재조회해 원래 회원에게 검증해요. 서버 소비 실패 시 지급을 반복하지 않으며 영속 작업과 RTDN·Voided Purchases 재조정으로 복구해요. 환불은 해당 거래의 남은 슬롯·대화권을 회수하고 먼저 도착한 환불도 재지급을 막아요.
- 삭제는 계정 매핑·지급 기록을 제거하고 HMAC tombstone을 남겨요. 소비 미완료 작업은 사용자 ID를 분리하고 처리에 필요한 암호화 토큰만 일시 보존해요. 소비·환불 완료 후 토큰을 지워요.


2026-12-06 결제 v3.3: Google Play도 새 슬롯 +1/+3개 구매에 대화권 10/30회를 동봉해요. 소비 실패 재시도·중복 RTDN은 재지급하지 않고, 환불은 해당 Google 거래 lot 미사용분과 슬롯을 회수해요. 이미 지급된 거래에는 소급 지급하지 않아요.
