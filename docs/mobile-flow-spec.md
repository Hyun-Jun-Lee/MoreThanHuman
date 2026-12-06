# 모바일 화면별 UX Flow / Wireframe

> 기준일: 2026-06-11  
> 최종 갱신: 2026-12-06 · iOS 위젯 v3.15 대화·추천 시작 · 상점 슬롯 카드 수량별 대화권 10·30회 포함 표시 · FreeChat 추천 주제의 저장 카드 조회 반영 · FreeChat 억양 선택을 주제 입력으로 이동하고 제목 문구·스타일 갱신 · 홈 와이어프레임·조회 설명 갱신 · Freechat 추천 주제 6행·추천 요약 생략 · 필수 동의·홈 미확인 표시·프로필 즉시 배지 설정·상점 토마토 선택 UI 반영
> 대상: Flutter v1 모바일 앱  
> 범위: 화면 구조, 사용자 흐름, API 연결 지점, low-fi wireframe

## 1. v1 제품 방향

모바일 v1은 사용자가 원하는 주제나 상황으로 영어 대화를 시작하고, 대화 중 문법 피드백을 부담 없이 확인하는 경험에 집중해요.

확정된 방향:

- 온보딩 뒤 Supabase 익명 게스트로 Home에 진입하고 Google·iOS Apple로 회원 전환할 수 있어요.
- 게스트는 스낵·주간 추천·최근 대화를 보고 활성 대화 1개에서 계정 누적 5회 발화할 수 있어요.
- 온보딩은 앱 언어·학습 언어·관심사·주제 준비·피드백의 5장으로 구성해요.
- Home에는 최근 대화 목록과 `대화 시작` 단일 CTA를 보여줘요.
- `대화 시작`을 누르면 자유 대화와 롤플레이 중 선택해요.
- 자유 대화는 `주제 입력 → 주제 준비 카드 → 방향 선택 → 첫 질문 선택 → 사용자 답변 → 대화 시작` 흐름을 사용해요.
- 롤플레이는 `상황 카드 선택 → 대화 시작`을 기본으로 하고, 원하는 상황이 없으면 custom 입력을 제공해요.
- 문법 피드백은 메시지 바로 아래에 표시해요.

## 2. 전체 화면 목록

| 화면 | 역할 | 주요 API |
|------|------|----------|
| Splash | Supabase 세션 복구, 게스트 초기화 | `POST /api/auth/bootstrap` |
| Onboarding | 서비스 가치 소개 | 없음 |
| Login | Google·Apple 회원 전환, 게스트 삭제 | `/api/auth/bootstrap`, `/api/auth/guest-transfer/*`, `DELETE /api/auth/me` |
| Home | 스낵·주간 추천·시작 진입점·최근 대화 | `GET /api/conversations/`, `GET /api/conversation-topics/weekly/` |
| Conversation Start Sheet | 자유 대화/롤플레이 선택 | 없음 |
| Topic Input | 자유 대화 주제 입력 | 없음 |
| Topic Prep | 주제 준비 카드 확인 | `POST /api/search/topic-prep/` |
| Free Chat Start | 첫 질문 선택 후 답변 | `POST /api/conversations/start/free-chat/` |
| Roleplay Setup | 롤플레이 상황 선택 | 없음 |
| Conversation | 채팅, 문법 피드백 polling | `POST /api/conversations/{id}/message/`, `GET /api/grammar/message/{message_id}/` |
| Profile | 닉네임·계정 잔액·학습 언어·계정 관리 | `GET /api/auth/me`, `GET /api/billing/entitlement/`, `PUT /api/auth/me/nickname`, `PUT /api/auth/me/language-preferences` |
| Conversation Store | 대화창 슬롯 추가·대화권 충전 | `GET /api/billing/entitlement/`, `GET /api/conversations/access/`, `POST /api/billing/apple/verify/` |

## 3. 글로벌 UX Flow

```mermaid
flowchart TD
  A["App Launch"] --> B["Splash"]
  B --> C{"Has valid session?"}
  C -->|No| D{"Onboarding seen?"}
  D -->|No| E["Onboarding"]
  E --> F["Anonymous sign-in + bootstrap"]
  D -->|Yes| F
  F --> I["Guest Home"]
  C -->|Yes| I
  I --> J["Start Conversation Sheet"]
  J -->|Free Chat| K["Topic Input"]
  K --> L["Topic Prep"]
  L --> M["Free Chat Start"]
  M --> N["Conversation"]
  J -->|Roleplay| O["Roleplay Setup"]
  O --> N
  I --> Q["Recent Conversation"]
  Q --> N
  N --> R["Grammar Feedback Polling"]
  I --> S["Profile tab / guest limit CTA"]
  S --> T["Login"]
  T --> U["Link new identity or claim transfer receipt"]
  U --> I
```

## 4. 공통 네비게이션 원칙

- Splash 이후 저장된 회원·게스트 세션을 복원하고, 온보딩 완료 기기에 세션이 없으면 익명 게스트를 초기화해 Home으로 이동해요.
- 첫 방문자는 Onboarding을 마친 뒤 로그인 화면을 거치지 않고 Home으로 이동해요.
- Home은 앱의 기준 화면이에요.
- 게스트의 두 번째 탭도 `내 정보`이며 탭하면 Login을 push하고 뒤로가기는 Home 상태를 복원해요.
- Home의 `대화 시작` CTA는 자유 대화/롤플레이 선택 sheet를 열어요.
- 자유 대화와 롤플레이는 모두 Conversation 화면으로 합류해요.
- Conversation에서 뒤로 가면 Home으로 돌아가요.
- Profile은 Home의 `내 정보` 탭에서 접근해요.

## 5. 화면별 Wireframe

### 5.1 Splash

**목적**

- 저장된 token을 복구해 로그인 상태를 판단해요.
- access token이 만료되었으면 refresh를 시도해요.

**상태**

- `checking`
- `authenticated`
- `unauthenticated`
- `refreshFailed`

**Wireframe**

```text
┌─────────────────────────┐
│                         │
│        tomatalk         │
│   Speak about anything  │
│                         │
│        Loading...       │
│                         │
└─────────────────────────┘
```

**동작**

- Supabase SDK의 현재 세션을 확인하고 `POST /api/auth/bootstrap`으로 프로필을 복원해요.
- 온보딩 완료 상태인데 세션이 없으면 익명 로그인 뒤 같은 bootstrap을 호출해요.
- 네트워크 초기화 실패는 Login으로 보내지 않고 재시도 가능한 상태를 보여줘요.

### 5.2 Onboarding

**목적**

- 사용자가 앱의 핵심 가치를 빠르게 이해하게 해요.
- 영어 공부 앱처럼 딱딱하게 느껴지기보다 “관심사로 대화하는 앱”이라는 첫 인상을 줘요.

**페이지 구성**

- 앱 언어, 학습 언어, 관심사, 주제 준비, 피드백의 5장을 사용해요.
- 마지막 페이지 전까지 CTA는 `다음`, 마지막 페이지 CTA는 `시작`이에요.

**Wireframe**

```text
┌─────────────────────────┐
│              Skip       │
│                         │
│   [Illustration area]   │
│                         │
│ Talk about what you     │
│ actually care about.    │
│                         │
│ Practice English with   │
│ news, hobbies, sports,  │
│ travel, or anything.    │
│                         │
│      ● ○ ○ ○ ○          │
│        [ Next ]         │
└─────────────────────────┘
```

**페이지 역할**

1. 앱에서 사용할 한국어·영어를 선택해 나머지 온보딩에 즉시 적용해요.
2. 지원하는 학습 언어쌍을 선택해 첫 bootstrap 기본값으로 저장해요.
3. 관심사 기반 대화의 가치를 소개해요.
4. 주제 준비와 첫 질문 흐름을 소개해요.
5. 대화 중 피드백 경험을 소개해요.

**동작**

- `Skip` 또는 마지막 `시작`을 누르면 개인정보처리방침 링크와 AI 처리 선택을 보여줘요. 선택 언어를 pending으로 저장하고 익명 bootstrap·선택 기록 저장이 성공하면 Home으로 이동해요.
- onboarding 완료 여부는 local storage에 저장해요.

### 5.3 Login

**목적**

- 게스트를 Google 또는 iOS Apple 회원으로 전환하고, 게스트 데이터 삭제 진입점도 제공해요.

**Wireframe**

```text
┌─────────────────────────┐
│                         │
│  Talk about what you    │
│  actually care about.   │
│                         │
│  Practice English with  │
│  your own topics.       │
│                         │
│ [ Continue with Google ]│
│                         │
└─────────────────────────┘
```

**동작**

- 새 신원이면 Supabase 익명 사용자에 Google·Apple identity를 연결해 사용자 ID와 데이터를 유지해요.
- 이미 존재하는 신원이면 게스트 세션에서 일회용 이전 영수증을 발급한 뒤 회원 세션에서 claim해 대화·동의·사용 기록을 옮겨요.
- 게스트 상태의 뒤로가기와 `게스트로 계속`은 Home으로 돌아가요.
- 로그인 화면의 `게스트 정보 삭제`는 확인 뒤 공통 계정 삭제 API를 호출하고 완료 직후 새 익명 계정을 자동 생성하지 않아요.

**오류 처리**

- Google·Apple 취소: Login 화면 유지
- 회원 전환 실패: 원래 게스트 세션 또는 저장된 이전 영수증으로 복구하고 다시 시도 안내
- 서버 `400/401`: 다시 시도 안내

### 5.4 Home

**목적**

- 앱의 시작 허브예요.
- 최근 대화 재진입과 새 대화 시작을 제공해요.

**Wireframe**

```text
┌─────────────────────────┐
│ Toma Talk      ko → en │
│                         │
│ [언어 스낵]             │
│                         │
│ 오늘의 토마토           │
│ [추천 주제 카드 흐름]   │
│ [최근 대화 카드]        │
│                         │
│ [ + 새 대화 ]           │
└─────────────────────────┘
```

**상태**

- `loadingRecent`
- `recentLoaded`
- `recentEmpty`
- `recentError`

**동작**

- 진입 시 `/api/conversations/`의 모든 페이지와 `GET /api/conversation-topics/weekly/`를 조회해요. 대화 목록은 최신 상태를 확인한 뒤 최대 5개를 기본 표시해요.
- `대화 시작` 선택 시 Conversation Start Sheet를 열어요.
- 최근 대화 선택 시 Conversation으로 이동하고 메시지 목록을 불러와요.

홈 추천 주제 전체 표시 v2(2026-11-28): 강제 두 어절 줄바꿈·3줄 제한을 제거해 문장 전체를 보여줘요. 현재 추천 목록에서 가장 높은 문구에 맞춰 카드 높이를 통일하고 이동 영역도 함께 확장해요. 글자 크기는 유지하며 시스템 큰 글자·동작 줄이기의 정적 목록에도 같은 원칙을 적용해요.

신규 발행 추천 주제를 홈에서 바로 시작하면 저장된 9개 질문 중 하나가 무작위로 첫 AI 메시지가 돼요. 같은 시작 요청을 재시도할 때는 첫 질문이 바뀌지 않아요. 기존 발행 주제는 저장된 첫 질문을 사용해요.

### 5.5 Conversation Start Sheet

**목적**

- 새 대화 시작 시 자유 대화와 롤플레이를 명확히 분리해요.

**Wireframe**

```text
┌─────────────────────────┐
│                         │
│ Start a conversation    │
│                         │
│ ┌─────────────────────┐ │
│ │ Free Chat           │ │
│ │ Bring your own topic│ │
│ └─────────────────────┘ │
│ ┌─────────────────────┐ │
│ │ Roleplay            │ │
│ │ Practice a situation│ │
│ └─────────────────────┘ │
│                         │
│          Cancel         │
└─────────────────────────┘
```

**동작**

- Free Chat 선택 시 Topic Input으로 이동해요.
- Roleplay 선택 시 Roleplay Setup으로 이동해요.

### 5.6 Topic Input

- ‘빠르게 골라보세요’는 홈과 같은 추천 API·계정별 언어쌍 캐시를 사용해요. 화면 진입마다 전체 발행 주제에서 무작위 조회한 목록 중 최대 6개를 주제당 한 행으로 표시해요. 6개 미만이면 있는 만큼 표시하고, 조회 실패 시 캐시를 사용하며 캐시도 없으면 이 영역을 숨겨요. 선택한 추천 주제의 ID로 저장된 준비 카드를 조회하고, 직접 입력·추천 문구 수정은 기존 생성 경로를 사용해요.
- 처음에는 직접 입력란을 숨기고 `직접 입력하기`를 누르면 입력란을 펼쳐 포커스해요. 펼친 상태에서 추천 주제를 선택하면 입력란을 접고 추천 카드의 선택 상태를 보여줘요. 추천 주제는 입력란을 펼치지 않아도 선택해 대화하기로 진행할 수 있어요. 추천 주제 선택 뒤 직접 입력란에 포커스하면 추천 문구와 선택 상태를 지우고 새로 입력하게 해요. 사용자가 직접 작성한 내용은 다시 포커스해도 유지해요. 입력·선택 중에는 목록을 다시 섞지 않아요.
- 영어 학습자는 주제 입력 화면에서 미국·영국·호주 억양을 선택해요. 선택은 Topic Prep과 주제 재편집을 거쳐 대화 시작 요청에 전달해요. 한국어 학습자에게는 선택을 숨겨요.

**목적**

- 사용자가 자유 대화의 관심 주제를 입력해요.

**Wireframe**

```text
┌─────────────────────────┐
│ ← Free Chat             │
│                         │
│ 억양을 골라 보세요       │
│ [미국] [영국] [호주]     │
│                         │
│ What topic do you want  │
│ to talk about?          │
│                         │
│ [ 직접 입력하기 ]        │
│                         │
│ Examples                │
│ [추천 주제 1]           │
│ [추천 주제 2]           │
│ [추천 주제 3]           │
│ [추천 주제 4]           │
│ [추천 주제 5]           │
│ [추천 주제 6]           │
│                         │
│        [ Prepare ]      │
└─────────────────────────┘
```

`직접 입력하기`를 누르면 버튼 바로 아래에 주제 입력 카드가 나타나요.

**입력 규칙**

- 최소 2자 이상 입력해요.
- 사용자가 너무 넓은 주제를 입력해도 서버 quality gate가 retry guidance를 제공할 수 있어요.

**동작**

- Prepare 선택 시 Topic Prep으로 이동해요. 추천 주제를 그대로 선택했다면 `GET /api/conversation-topics/weekly/{topic_id}/prep/`로 저장된 카드를 조회해요. 직접 입력하거나 추천 문구를 수정했다면 `POST /api/search/topic-prep/` 흐름으로 생성해요.

### 5.7 Topic Prep

첫 질문 새로고침 v1.1(2026-11-28): ‘첫 질문 고르기’ 오른쪽에 방향 새로고침과 같은 14px 아이콘을 표시해요. `POST /api/search/topic-prep/questions/`로 선택한 추천 방향 또는 직접 입력 방향의 질문 3개와 번역만 바꾸고, 성공 시 첫 질문을 선택해요. 요약·출처·방향·작성한 답변은 유지해요. 생성 중 새로고침 아이콘은 그대로 두고 질문 카드를 숨긴 뒤 카드 영역 중앙에 로딩 토마토를 표시해요. 영역 높이를 유지해 화면이 움직이지 않게 하고 방향 변경·질문 선택·대화 시작·중복 새로고침을 막아요. 녹음·대화 시작·방향 생성 중에는 질문 새로고침을 비활성화해요. 실패하면 기존 질문과 선택을 복원하고 해당 영역에 재시도 안내를 표시해요.

**목적**

- 검색 컨텍스트를 바탕으로 대화 시작을 쉽게 만들어요.
- 사용자가 대화 방향과 첫 질문을 고르게 해요.

**Wireframe**

```text
┌─────────────────────────┐
│ ← Topic Prep            │
│                         │
│ Recent Lotte Giants game│
│ ┌─────────────────────┐ │
│ │ Summary             │ │
│ │ Lotte won/lost...   │ │
│ └─────────────────────┘ │
│ Sources                 │
│ [1] Sports News         │
│ [2] KBO                 │
│                         │
│ Choose direction        │
│ [Casual] [Debate]       │
│ [Interview] [Explain]   │
│                         │
│ Pick a first question   │
│ ○ What surprised you?   │
│ ○ Which player stood out│
│ ○ Do you follow KBO?    │
│                         │
│ [Start answering]       │
└─────────────────────────┘
```

**상태**

- `loading`
- `ready`
- `lowQuality`
- `error`

**동작**

- `ready=true`이면 대화 방향과 선택 방향의 첫 질문을 보여줘요. Freechat에서 추천 주제를 그대로 선택하면 준비 중·완료 후 모두 요약을 숨겨요. 직접 입력하거나 추천 문구를 수정한 주제에는 요약을 표시해요. 방향·질문 생성과 대화 시작에 쓰는 내부 요약 데이터는 유지해요. 출처 섹션은 표시하지 않아요.
- 사용자는 방향 1개와 질문 1개를 선택해요.
- `ready=false`이면 `failure_reason`과 `retry_guidance`에 따라 검색 결과 없음은 주제 수정을, 검색·카드 생성 오류와 카드 미완성은 같은 주제 재시도를 우선 제공해요. 예시 주제도 선택할 수 있어요.

### 5.8 Free Chat Start

**목적**

- 사용자가 선택한 첫 질문에 답하며 자연스럽게 대화를 시작해요.

**Wireframe**

```text
┌─────────────────────────┐
│ ← First Answer          │
│                         │
│ AI will ask:            │
│ “What surprised you     │
│  about the game?”       │
│                         │
│ Your answer             │
│ ┌─────────────────────┐ │
│ │ I was surprised by… │ │
│ │                     │ │
│ └─────────────────────┘ │
│                         │
│ [ Start Conversation ]  │
└─────────────────────────┘
```

**동작**

- `POST /api/conversations/start/free-chat/`로 대화를 생성해요.
- 요청에는 `first_message`, `search_context`, `topic`, `conversation_direction`, `selected_question`을 포함해요.
- 성공하면 Conversation 화면으로 이동해요.

### 5.9 Roleplay Setup

**목적**

- 사용자가 상황을 고른 뒤 롤플레이 대화를 시작해요.

**Wireframe**

```text
┌─────────────────────────┐
│ ← Roleplay              │
│                         │
│ 억양을 골라 보세요       │
│ [미국] [영국] [호주]     │
│                         │
│ Choose a situation      │
│ ┌─────────────────────┐ │
│ │ Cafe order          │ │
│ └─────────────────────┘ │
│ ┌─────────────────────┐ │
│ │ Travel check-in     │ │
│ └─────────────────────┘ │
│ ┌─────────────────────┐ │
│ │ Job interview       │ │
│ └─────────────────────┘ │
│                         │
│ 원하는 상황이 없나요?    │
│ [ 직접 입력하기 ]        │
│                         │
│ [ Start Roleplay ]      │
└─────────────────────────┘
```

**Custom 입력 Wireframe**

```text
┌─────────────────────────┐
│ ← Custom Roleplay       │
│                         │
│ Describe your situation │
│ ┌─────────────────────┐ │
│ │ 오사카 식당에서      │ │
│ │ 예약 확인하기        │ │
│ └─────────────────────┘ │
│ [ Start Roleplay ]      │
└─────────────────────────┘
```

**Preset 후보**

- Cafe order
- Hotel check-in
- Airport immigration
- Job interview
- Meeting small talk
- Friend conversation
- Meeting opinion

**동작**

- 상황 선택 제목 아래에 별도 안내 문구를 표시하지 않아요.
- preset을 선택하면 카드 배경색만 바꾸고 체크 아이콘이나 테두리 강조를 추가하지 않아요. 제목과 설명 위치는 유지해요.
- preset 또는 custom 상황을 `role_character`로 보내요.
- `POST /api/conversations/start/roleplay/` 성공 시 Conversation 화면으로 이동해요.

### 5.10 Conversation

대화 스타일 v1 (2026-12-02): 상단 헤더·메시지 영역·하단 입력 영역과 안전 영역 배경은 홈 대화 카드의 연두색(`blockLimeSoft`, `#E5F5D3`)을 사용해요. AI 메시지는 흰색 바탕·검정 글씨와 왼쪽 꼬리, 사용자 메시지는 검정 바탕·흰색 글씨와 오른쪽 꼬리의 둥근 말풍선으로 표시해요. 상단 중앙에는 대화 제목 대신 검정 TOMATALK 로고를 164 × 40 크기로 표시해요. 헤더는 블러(sigma 10)와 위쪽 90%·중간 65%·아래쪽 20% 불투명도의 연두색 그라데이션을 사용해요. 상태 표시줄의 가독성을 유지하면서 로고 아래로 스크롤되는 메시지 형태가 흐릿하게 비치도록 해요. 뒤로가기 화살표에는 배경색을 표시하지 않아요. AI 답변의 스피커 버튼은 말풍선 바깥 왼쪽 아래에 4px 간격으로 붙여 표시하고, 꼬리 끝에서 오른쪽으로 8px 이동해 말풍선 본체의 왼쪽 시작선에 맞춰요. 버튼은 배경색과 테두리 없이 스피커 아이콘만 표시해요. 목록 상단에 상태 표시줄·헤더 높이만큼 내부 여백을 두어 첫 메시지까지 완전히 읽을 수 있어요.

**목적**

- 영어 대화를 진행하고, 사용자 메시지 아래에서 문법 피드백을 확인해요.

**Wireframe**

```text
┌─────────────────────────┐
│ ← Conversation      ⋯   │
│                         │
│        AI message       │
│ ┌─────────────────────┐ │
│ │ What surprised you? │ │
│ └─────────────────────┘ │
│                         │
│ User message            │
│ ┌─────────────────────┐ │
│ │ I was surprise...   │ │
│ └─────────────────────┘ │
│   Grammar: checking...  │
│                         │
│        AI message       │
│ ┌─────────────────────┐ │
│ │ That makes sense... │ │
│ └─────────────────────┘ │
│                         │
│ ┌───────────────────┐ + │
│ │ Type in English   │   │
│ └───────────────────┘   │
└─────────────────────────┘
```

**문법 피드백 표시**

```text
No errors:
  ✅ Looks natural

Has errors:
  ✍️ Try: “I was surprised by the ending.”
  - surprise → surprised: use past participle

Pending:
  Grammar: checking...

Timeout:
  Grammar feedback is taking longer than usual.
```

**상태**

- `sendingMessage`
- `aiResponding`
- `grammarPending`
- `grammarCompleted`
- `grammarTimeout`
- `messageSendFailed`

**동작**

- 메시지 전송 시 `POST /api/conversations/{conversation_id}/message/`를 호출해요.
- 응답의 `message_id`는 사용자의 메시지 ID예요.
- 앱은 해당 `message_id`로 `GET /api/grammar/message/{message_id}/`를 polling해요.
- `200`이면 피드백을 메시지 아래에 표시해요.
- `404`이면 pending으로 처리하고 일정 시간 후 timeout으로 전환해요.

### 5.11 Profile

**목적**

- 회원에게 계정 설정·로그아웃을 제공하고, 게스트 탭 진입은 Login으로 연결해요.

**Wireframe**

```text
┌─────────────────────────┐
│ ← 내 정보               │
│                         │
│ [ 아바타  닉네임      > ] │
│                         │
│ [ 대화권 잔액         > ] │
│                         │
│ [ 학습 언어 선택       ] │
│                         │
│ [ 로그아웃             ] │
│ [ 계정 삭제           ] │
└─────────────────────────┘
```

**동작**

- 회원은 `GET /api/auth/me`로 사용자 정보를 보여줘요.
- 내 정보의 프로필·잔액·학습 언어·계정 관리 카드는 섹션 소제목 없이 간격으로 구분해요.
- 회원 로그아웃은 Supabase 세션과 회원 전용 로컬 상태를 정리한 뒤 새 익명 게스트를 초기화해 Home으로 이동해요.

### 5.12 Conversation Store — 일회성 대화 상점

- 일반 회원은 기본 대화창 슬롯 1개와 계정 최초 체험 대화권 10회를 받아요. 상단에는 제목 없이 `대화창 슬롯`과 `남은 대화권`을 좌우 2열로 배치하고 수량을 큰 글씨로 표시해요. 슬롯 수는 계정의 전체 한도예요.
- `대화창 슬롯 추가` 구역에는 `대화창 슬롯 +1개 (대화권 10회 포함)`·`대화창 슬롯 +3개 (대화권 30회 포함)`, `대화권 충전` 구역에는 `대화권 5회 충전`·`대화권 10회 충전`·`대화권 20회 충전` 카드와 App Store 가격을 표시해요. 상품은 한 번에 하나 선택하고 선택된 카드는 기존 그린(`subscriptionSelected`) 색상으로 표시해요. 화면 하단의 고정 구매 버튼으로 선택한 상품을 결제하며, 처음 입장하면 슬롯 +1개가 기본 선택돼요. 각 구역은 수량 오름차순(슬롯 1·3개, 대화권 5·10·20회)으로 정렬해요. 가격 통화는 앱 언어가 아닌 App Store 스토어프런트를 따라 실제 결제 가격을 표시해요. 같은 상품을 반복 구매할 수 있어요. 슬롯 +1개 상품은 대화권 10회, 슬롯 +3개 상품은 대화권 30회를 함께 지급해요.
- 슬롯 부족은 `purpose=buy_slots`, 대화권 부족은 `purpose=buy_turns`로 이동해 해당 구역으로 스크롤해요. 게스트는 로그인으로 안내하고, Android에서는 구매 버튼을 숨겨요.
- 회원 제한 활성화 시 슬롯 부족은 새 대화 생성을, 대화권 소진은 새 발화를 막아요. 기존 회원 대화는 잠그지 않으며 기록은 계속 열람할 수 있어요. 대화를 삭제하면 슬롯만 비워지고 사용한 대화권은 돌아오지 않아요.
- 구매 처리와 구매 검증 후 잔액 재조회 중에는 로딩 표시와 함께 중복 구매·뒤로가기를 막아요. 서버 terminal 결과를 확인한 뒤에만 StoreKit 거래를 완료하고, 구매·답변 완료·앱 복귀 때 잔액을 갱신해요.
- 별도 구매 복원 버튼은 제공하지 않아요. 같은 tomatalk 계정으로 로그인하면 서버 잔액을 조회해요. 계정 삭제 시 추가 대화창 슬롯·남은 대화권의 영구 소멸과 재가입 복원·다른 계정 이전 불가를 확인받아요.
- 이용약관·개인정보처리방침 링크는 고정 구매 버튼 아래 최하단에 배치해요. 상점의 사용 단위·계정·환불 설명 문단은 제거해요. 상세 정책은 [대화 이용 계약](../.agent/_contracts/CONVERSATION_ACCESS.md), 운영 검증은 [운영 가이드](OPERATIONS.md#대화-이용-권한-활성화)를 참고해요.

## 6. 핵심 상태 모델

| 상태 | 설명 |
|------|------|
| AuthState | splash checking, guest, member, unauthenticated |
| SessionState | Supabase session, guest transfer receipt, account-scoped local data |
| HomeState | recent conversations loading/loaded/empty/error |
| StartConversationState | idle, choosingType |
| TopicPrepState | input, loading, ready, lowQuality, error |
| RoleplaySetupState | presetSelected, customInput, difficultySelected |
| ConversationState | messages, sending, receiving, failed |
| GrammarFeedbackState | pending, completed, timeout, error |

## 7. API 연결 요약

| 사용자 행동 | API | 성공 후 |
|------------|-----|---------|
| 앱 첫 진입·재실행 | Supabase 익명 로그인, `POST /api/auth/bootstrap` | 게스트 또는 회원 Home 이동 |
| Google·Apple 회원 전환 | Supabase identity link 또는 `POST /api/auth/guest-transfer/*` | 데이터가 유지된 회원 Home 이동 |
| AI 안내·선택 | `GET /api/auth/ai-notice`, `GET/POST /api/auth/me/ai-consent` | 온보딩 종료·Skip → 선택 → 게스트 초기화 → 선택 저장 → 홈. 기존 계정은 홈에서 필요한 안내를 제공하고 첫 AI action의 동의 검사는 유지 |
| 최근 대화 보기 | `GET /api/conversations/` | Home 최근 목록 표시 |
| 대화 시작 선택 | 없음 | 자유 대화 또는 롤플레이로 분기 |
| 주제 준비 | `POST /api/search/topic-prep/` | Topic Prep 표시 |
| 자유 대화 시작 | `POST /api/conversations/start/free-chat/` | Conversation 이동 |
| 롤플레이 시작 | `POST /api/conversations/start/roleplay/` | Conversation 이동 |
| 메시지 전송 | `POST /api/conversations/{conversation_id}/message/` | 메시지 추가, grammar polling 시작 |
| 문법 피드백 확인 | `GET /api/grammar/message/{message_id}/` | 메시지 아래 피드백 표시 |
| 대화 상점 열기 | `GET /api/billing/entitlement/` | 대화창 슬롯 한도·남은 대화권 표시 |
| 일회성 상품 구매 | StoreKit, `POST /api/billing/apple/verify/` | terminal 확인 후 거래 완료·잔액 갱신 |
| 로그아웃 | Supabase sign-out, 익명 bootstrap | 게스트 Home 이동 |

## 8. v1에서 의도적으로 제외

- 학습 통계 전용 화면
- 친구/커뮤니티 기능
- push notification
- WebSocket/SSE 기반 실시간 피드백

## 9. 구현 순서

1. `Splash → Onboarding → 익명 게스트 Home` 시작 흐름과 Google·Apple 회원 전환을 연결해요.
2. Home의 Free Chat 시작을 Topic Input과 Topic Prep API에 연결해요.
3. Roleplay Setup을 연결해요.
4. Free Chat Start와 Conversation 생성 흐름을 연결해요.
5. Conversation 메시지와 grammar feedback polling을 연결해요.


### 개인정보 안내와 AI 처리 선택 v2 (2026-11-26)

- 신규 설치는 온보딩 마지막 버튼 또는 Skip에서 공개 고지 버전·링크를 조회하고 AI 처리 수락/나중에 선택을 제시해요. 개인정보처리방침 링크 자체는 수락 버튼이 아니에요.
- 선택 후 게스트 초기화와 서버 기록 저장이 모두 성공해야 온보딩 완료를 저장하고 홈으로 이동해요. 보류해도 홈을 사용할 수 있지만 AI 동의가 생기지는 않아요. 초기화·저장 실패 시 안내 화면에서 재시도하며 버전이 바뀌었으면 최신 안내를 다시 보여줘요.
- 기존 계정은 첫 홈 진입에서 필요한 안내만 받아요. 유효한 AI 동의와 현재 방침 안내 확인이 있으면 팝업을 생략해요. 방침만 변경됐으면 안내 확인만 받고 AI 동의를 다시 묻지 않아요. 같은 홈 세션에서 보류한 안내는 탭 전환마다 반복하지 않으며 기존 AI 사용 진입의 동의 검사는 유지해요.
- 개인정보 안내 후 회원의 필수 닉네임 팝업을 순서대로 표시해요. 프로필에서도 앱 언어에 맞는 처리방침 링크를 열 수 있어요.
- 이 단계는 개인정보·AI 선택만 제공해요. 회원 배지 선택, OS 권한, 읽음·아이콘 갱신은 후속 구현이며 어떤 배지 의사표시도 AI 처리 동의로 저장하지 않아요.


## 미확인 답변 배지 v4 (2026-12-05)

iOS 16 이상 회원은 홈의 개인정보 안내와 필수 닉네임 입력 뒤 미확인 AI 답변 배지를 독립적으로 선택해요. 미결정 OS 권한은 사용 선택 시에만 요청하며 건너뛰어도 앱을 이용할 수 있어요. 선택은 기기·회원별로 보존하고 내 정보의 `새 답변 배지`에서 변경해요. 게스트와 미지원 OS에는 선택·설정이 없어요. 배너·소리·푸시는 없어요.

정식 AI 답변 전체가 전경의 해당 대화 UI에 공개되면 스크롤 위치·노출 시간과 무관하게 읽음 처리해요. 음성 순서상 숨겨진 문장은 제외하고 마지막 문장 공개부터 읽음 요청을 시작해요. 마지막 음성 종료는 기다리지 않아요. 요청 실패는 다음 공개·복귀에 재시도하며 답변 표시·음성·다음 발화를 막지 않아요.

앱 실행·복귀·사용자 발화 저장·답변 완료·읽음·삭제·계정 변경에 단일 관리자가 서버의 미확인 AI 메시지 수로 아이콘 숫자를 맞춰요. 완료 이벤트를 놓친 요청만 상태 확인 후 메시지를 복구하고 일반 복귀에는 메시지를 다시 불러오지 않아요. 상세는 [배지 계약](../.agent/_contracts/IOS_UNREAD_BADGE.md)을 따라요.

## Snack Content Update

2026-11-26: 홈 스낵은 기존 세 유형에 상황에 맞는 말투·자연스러운 단어 조합·표현 속 숨은 뜻을 추가해요. 말투는 카드 위 상황 설명 없이 말투 배지와 표현 두 개, 조합은 카드 위 중심 단어 줄 없이 표현 두 개를 보여줘요. 관용 표현은 표현 하나와 실제 의미·예문·쓰임을 보여주고 직역 영역은 숨겨요. 상황·중심 단어·직역 필드는 payload에 유지해요. 번역이 없으면 숨기고 긴 본문은 팝업 안에서 스크롤해요. 바구니 터치·닫기·당일 진행 규칙은 유지해요. 필드는 [DSL](DSL.md#5-language-snack-모듈)을 기준으로 해요.


### 미확인 표시·동의 안내 UI v1.1 (2026-11-27)

- 미동의 AI 처리 항목에는 `[필수]`와 동의하지 않으면 AI 대화·음성 처리·학습 피드백을 이용할 수 없다는 강조 문구를 표시해요. 동의 전에 `주고받은 대화 → OpenRouter → Google`, `녹음한 음성 → OpenRouter → OpenAI`를 보여줘요. 개인정보 처리방침 안내와 배지 선택은 별개이며, 동의 전에도 홈·기존 대화 내역을 볼 수 있어요.
- 홈 대화 카드는 목록 API의 `has_unread_reply`가 참이면 숫자 없는 빨간 점을 둥근 우상단 테두리에 걸쳐 표시해요. 개수가 아닌 미확인 존재 표시이며 회원 소유의 AI 답변만 대상이에요. 앱 아이콘 권한·사용 선택과 독립적인 앱 내부 표시예요. 사용자 발화 저장·답변 완료·읽음·삭제·앱 복귀 시 목록을 갱신해요.
- 내 정보의 배지 설정은 학습 언어와 같은 카드·설명·분할 선택 UI로 `사용 안 함`/`사용`을 제공해요. 사용 선택은 추가 안내 팝업 없이 즉시 적용하고, 미결정 iOS 권한만 시스템 창으로 요청해요. 거부 상태에서는 설정 이동을 안내해요. 앱 복귀 시 OS 설정 변경을 반영해요.

- 상점 상품은 선택 시 앱 그린 컬러와 토마토 이미지로 표시하며 체크박스는 표시하지 않아요. 홈 미확인 답변 표시는 대화 카드 우상단 모서리에 배치해요. 내 정보의 개인정보 처리방침은 계정 관리 항목 아래 최하단에 배치해요.

- 2026-11-27: 스낵은 지역별 표현·쓰임 차이·여러 뜻·상황별 말투·단어 조합·관용 표현 순서로 두 번 순환해요. 각 유형의 콘텐츠는 무작위이며 앱 리셋·무제한 반복 시 새 묶음을 조회해요. 누락 유형·오프라인·기존 당일 캐시는 [스낵 계약](../.agent/_contracts/LANGUAGE_SNACKS.md)을 따라요.

- 2026-11-27: 위젯은 앱이 준비한 최대 30개 후보로 여섯 유형 순환·날짜 변경 재추첨을 적용하고, 앱에서 확인한 무제한 권한이 있으면 12번째 카드를 닫을 때 재추첨해요. 위젯의 새 묶음·소비 수는 앱 복귀 시 이어져요. 위젯은 직접 서버를 조회하지 않아요.

2026-11-27 스낵 읽기 UI: 팝업 상단에 카테고리명과 닫기를 고정하고 핵심 두 표현·설명을 먼저 배치해요. 예문과 번역은 서로 붙이고 관용 표현의 직역은 실제 의미·예문 뒤에 제공해요. 작은 화면과 큰 글자는 세로 배열·스크롤바로 대응해요. iOS 위젯은 가용 영역을 측정해 본문을 계속 페이지로 나누며 원문을 생략하지 않아요. 큰 스낵 위젯의 소비·리셋·반복 계약은 유지해요.

2026-11-29 스낵 팝업 글자·여백: 카테고리명은 18px 굵은 글씨로 좌상단에 표시하고 닫기 X 아이콘의 위끝과 높이를 맞춰요. 본문 아래·좌우에 24px, 카테고리와 본문 사이에 12px을 둬요. 닫기 X는 배경 없이 연한 회색(#6B7280)으로 팝업 우상단에 놓아요. 박스 안 메인 표현은 24px, 바로 아래 설명은 14px이며 한국어 설명을 어절 단위로 줄바꿈해요. 지역 표현 카드 위 설명은 14px, US·UK 같은 카드 안 라벨과 말투 카드 안 표현 라벨은 15px이에요. ‘이렇게 써요’ 위에는 20px, 아래에는 8px 간격을 두고 구분선은 없어요. ‘이렇게 써요’·‘언제 쓰나요?’ 소제목은 같은 15px 서체·굵기, 그 아래 본문은 같은 14px 서체·굵기로 표시해요. 예문·번역은 서로 4px 떨어져요. 예문에서는 표현을 별도 줄로 반복하지 않아요. 문장에 표현이 단어 경계까지 일치하면 해당 부분만 굵게 표시하고, 일치하지 않으면 문장 그대로 보여줘요.

## Conversation accent v2 (2026-11-29)

억양 선택 제목은 한국어에서 `억양을 골라 보세요`, 영어에서 `Choose an accent`예요. FreeChat 주제 입력과 Roleplay 상황 선택 화면에서는 `상황을 골라 보세요`와 같은 글꼴·크기·색상으로 중앙 정렬해요. 제목 영역 최소 높이 48px, 옵션까지 아래 간격 8px을 사용해요.

영어 학습 대화 생성 시 FreeChat 주제 입력 화면, Roleplay 상황 선택 화면, 주간 추천 확인창에서 억양을 고를 수 있어요. Topic Prep에서는 선택 UI를 다시 표시하지 않고 앞 화면의 선택을 사용해요. 각 옵션은 국기 아래 작은 영문 국가명 United States·United Kingdom·Australia를 표시해요. 선택한 옵션은 배경색과 테두리를 바꾸지 않고 국가명 아래 토마토 이미지로 표시해요. 모든 옵션에 표시 영역을 확보해 선택 전환 시 위치가 움직이지 않아요. 새 화면의 기본 선택은 미국이며 시작 중에는 선택 변경을 막아요. 한국어 학습에서는 선택을 숨기고 미국 기본값으로 생성해요. 앱 재진입·이어 말하기·재시도·다시 듣기의 억양은 서버의 대화 설정을 사용해요. 생성 후 수정 UI는 제공하지 않아요.

2026-12-02 로그인 버튼 서체: Google·Apple·게스트 버튼은 공통 버튼 스타일(Freesentation, 16px, 굵기 700)을 사용해요.

2026-12-02 로그인 로딩: Google·Apple·게스트 중 실제 선택한 버튼에만 토마토 로딩을 표시하고 처리 중 세 버튼을 비활성화해요. 취소·실패 시 로딩을 해제해 다시 선택할 수 있어요.

2026-12-02 스플래시 시안 반영: 아이보리 배경(`#F1EFE9`)에 화면 너비 80%의 로고 이미지 영역을 표시하고 아래 24px 간격으로 ‘하루에 토마토 하나, / 오늘의 토마톡!’을 두 줄로 표시해요. 문구 전체의 기존 16px 굵은 서체를 유지하고 부분 강조는 사용하지 않아요. 기존 650ms 축소·복귀 모션과 동작 줄이기 설정을 유지해요.

2026-12-02 대화 시작 UI v2: 접근 권한 확인·임시 롤플레이·정식 대화 화면은 같은 연두색 배경과 TOMATALK 헤더를 사용해요. ‘답변 상태를 확인하고 있어요’ 카드와 상태 확인 버튼은 제거하고 토마토 로딩만 표시해요. 미확정 요청은 전경의 현재 대화 화면에서 3초 간격으로 중복 없이 자동 조회하고 정상 시작 스트림 중에는 조회하지 않아요. 실패 상태가 확정되면 기존 재시도 UI를 표시해요.

2026-12-05 배지 v4 조건: 아직 확인하지 않은 AI 답변만 표시하고 읽음 저장 즉시 답장 없이 해제해요. 읽은 답변은 시간 경과·앱 복귀에도 다시 표시하지 않아요. 홈 카드는 숫자 없는 빨간 점, 앱 아이콘은 미확인 AI 메시지 합계를 표시하고 기존 대화에도 적용해요. 읽음 이력 저장·회원 선택·OS 권한 정책은 유지해요.


### iOS 중간 위젯 v3.15 — 2026-12-06

큰 iOS 위젯 스낵 UI v3.14(2026-12-06): 여섯 유형 모두 본문 가로폭을 가용 너비로 유지해요. 기본 24pt 표현·14pt 설명과 예문을 먼저 배치하고 높이가 부족하면 내부 여백·세로 간격을 80%, 60% 순으로 줄여요. 그래도 넘치면 서체 크기를 같은 비율로 줄여 고정 너비에서 다시 줄바꿈하고 높이를 측정해요. 본문 전체의 scaleEffect는 사용하지 않아요. 유형별 배경·Freesentation 서체·반투명 흰색 카드·예문 강조·회색 번역·내용 순서는 유지해요. 비교 카드는 실제 가용 너비 300pt 이상·두 표현 모두 18자 이하일 때 가로로 배치해요. 페이지 분할·내용 생략은 추가하지 않으며 매우 긴 콘텐츠는 글자가 작아질 수 있어요. 앱 실행 없이 위젯 안에서 읽고 닫는 동작은 유지해요.

회원의 최근 대화가 있으면 왼쪽 30%에는 연두색 TOMA TALK 스택 로고 하나를 두고 오른쪽에는 한 페이지에 최대 3개 제목을 표시해요. 로고를 조금 줄여 목록과 같은 영역에서 수직 중앙 정렬하고, 페이지 이동 버튼은 하단 별도 행에 둬요. 추천 주제·로그인 안내도 오른쪽 영역에 표시해요. 시작 버튼은 기존보다 약 10% 작게 표시해요. 대화 목록은 페이지당 3개를 유지해 상단 정렬하고 현재 페이지에 대화가 1개 또는 2개이면 세 번째 행에 고정한 ‘대화를 시작하세요’ 버튼으로 주제 입력 화면을 열어요. 긴 제목은 한 줄 끝을 `…`로 표시해요. 상단 ‘나의 대화’와 ‘전체 보기’는 표시하지 않아요. 화살표는 제목 바로 옆에 둬요. 홈과 같은 `has_unread_reply` 기준으로 잠기지 않은 대화 행 오른쪽에 10pt 빨간 점(#BA1A1A)을 표시해요. 숫자는 표시하지 않으며 앱 아이콘 배지 설정·OS 권한과 독립적이에요. 읽음 성공 후 목록 갱신으로 점을 해제하고 새 미확인 답변이 생기면 다시 표시해요. 대화가 3개 이상이면 이전·다음과 현재/전체 페이지 표시로 전체 대화를 넘겨요. 정확히 3개면 1/1로 양쪽 버튼이 비활성화돼요. 각 행은 앱의 해당 대화창으로 이동해요. 성공 조회 결과가 0개이면 현재 학습 언어쌍의 추천 주제 1개와 시작 버튼을 표시해요. 추천이 2개 이상이면 이전·다음으로 이번에 조회한 추천 묶음을 1개씩 넘겨요. 앱은 열리지 않으며 첫·끝 페이지에서 해당 방향 버튼은 비활성화돼요. 추천도 없으면 일반 시작 안내에서 주제 입력으로 연결해요. 미조회·로그아웃·조회 오류를 빈 목록과 구분해요.

추천 버튼 → 앱 초기화·인증 → 동의·이용 권한 검사 → 주제 확인·영어 억양 선택 → 기존 추천 시작 API → 대화창 순서예요. 취소는 홈으로, 삭제된 대화나 사용 불가 주제는 안내 후 홈으로 이동해요. 통신 실패는 재시도할 수 있어요. 큰 위젯은 기존 스낵을 유지해요. 저장·갱신·링크 검증의 기준은 [iOS 위젯 계약](../.agent/_contracts/IOS_SNACK_WIDGET.md)이에요.

2026-12-05 위젯 v3.13: 큰 위젯의 바구니·토마토 이미지를 기존 150pt에서 최대 200pt로 확대해요. 가용 너비와 제목 여유 공간을 제외한 높이에 맞춰 축소해 제목과 이미지가 겹치지 않아요.

2026-12-05 로그인 UI: 구글 로그인 버튼은 문자 G 대신 공식 다색 G 로고를 번들 이미지로 표시해요. 버튼의 접근성 이름과 로그인 동작은 유지해요. 출처: [Google 로그인 브랜딩 가이드](https://developers.google.com/identity/branding-guidelines).
