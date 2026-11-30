# Topic Prep 검색 결정 계약

> Status: ACTIVE · Updated: 2026-11-28 · 질문 재생성 v1.1

## 판정

- `POST /api/search/topic-prep/`는 기존 검색어 분석 LLM 응답의 `search_required: bool`을 사용해요.
- 명시적인 최신성, 결과, 일정, 가격, 맛집 요청은 코드 규칙이 검색을 강제해요.
- LLM 응답이 없거나 `search_required`가 JSON Boolean이 아니면 검색해요.
- 일반 검색 API `POST /api/search/`는 항상 검색해요.

## Topic Prep 응답

- `data.search_required=true`: 웹 검색 결과를 출처 평가 AI 없이 카드 생성에 참고 자료로 전달해요. 검색 호출 오류 또는 결과가 0개면 `ready=false`예요. 출처 수·관련성·AI의 품질 평가는 진행을 막지 않아요.
- `data.search_required=false`: 웹 검색 없이 주제로 카드를 생성해요. `card.sources=[]`, `quality.source_count=0`이어도 완전한 카드이면 `ready=true`예요.
- 카드 생성 호출 오류 또는 요약·방향 세 개·각 방향의 질문과 번역 세 개가 완전하지 않으면 두 경로 모두 `ready=false`예요. 카드 생성 AI의 `is_sufficient` 판정은 요청하지 않아요. 응답의 `quality.is_sufficient`는 기존 클라이언트 호환을 위해 구조 완성 결과로만 계산해요.
- 실패 응답의 `failure_reason`은 `SEARCH_FAILED`, `SEARCH_NO_RESULTS`, `CARD_GENERATION_FAILED`, `CARD_INCOMPLETE` 중 하나예요. 성공에는 null이에요.
- 직접 입력 질문과 방향 재생성은 주제만 사용하고 검색을 다시 호출하지 않아요.
- `POST /api/search/topic-prep/questions/`는 기존 요약·선택 방향·직전 질문을 받아 질문 3개와 번역만 반환해요. 추천 방향과 직접 입력 방향 모두 지원하며 웹 검색·DB 변경은 없어요. 인증·AI 동의 확인을 적용하고 불완전하거나 직전 질문과 동일한 결과는 502로 거절해요. 요청·응답 필드는 [DSL](../../docs/DSL.md)의 Search 모듈을 따라요.

질문 재생성 v1.1은 최초 카드 생성과 같은 `format_topic_prep_priorities`의 학습 언어별 회화 연습 지침을 사용해요. 일반적인 질문을 피하고 사용자가 선택한 주제에 구체적인 질문을 만들도록 명시해요.

## 단계별 스트림 측정

- `POST /api/search/topic-prep/stream/`은 기존 Topic Prep 판정과 품질 기준을 그대로 사용하고 NDJSON을 반환해요.
- `summary_ready`는 완성된 `summary` 문자열을 확인한 뒤 한 번만 보내요. 방향·질문이 완성되기 전의 잠정 값이에요.
- `card_ready`는 전체 카드가 검증된 `TopicPrepResult`를 담아요. 낮은 품질 결과도 이 이벤트로 전달해요.
- 스트림 시작 후 실패하면 `error` 이벤트로 종료해요. 부분 실패에 대한 별도 재시도는 이 단계에서 제공하지 않아요.
- 서버는 요청 시작 기준 `summary_ready`와 `card_ready` 시각을 같은 trace_id로 기록해요. 클라이언트도 두 이벤트 수신 시각을 기록해요.
