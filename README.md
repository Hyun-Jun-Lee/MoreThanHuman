# tomatalk

tomatalk은 관심 있는 주제로 AI와 대화하고 문법 피드백과 짧은 언어 지식을 학습하는 다국어 회화 앱이에요. 이 저장소는 FastAPI 백엔드(`backend/`)와 Flutter iOS·Android 앱(`mobile/`)을 함께 관리해요.

## 실행 준비

- 백엔드: Python 3.12 이상과 uv
- 모바일: Dart 3.12.2 이상을 포함한 Flutter SDK, iOS용 Xcode 또는 Android SDK
- 인증·LLM: 익명 로그인과 Google·Apple 로그인이 설정된 Supabase 프로젝트, OpenRouter 설정
- Docker 실행을 선택할 때만 Docker Engine과 Compose가 필요해요.

**아래 명령 블록은 각각 저장소 루트에서 시작하는 기준이에요.** 이미 .env가 있다면 덮어쓰지 말고 필요한 항목만 추가해요.

```bash
cp .env.example .env
```

| 필수 설정 | 용도 |
|-----------|------|
| `DATABASE_URL` | 로컬 SQLite 예시 또는 운영 PostgreSQL 연결 |
| `OPENROUTER_API_KEY`, `OPENROUTER_MODEL` | 기본 LLM API 키·모델 |
| `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY` | 사용자 인증 |
| `JWT_SECRET_KEY` | 현재 설정 로더에서 요구하는 레거시 secret |

기본 provider는 OpenRouter이며 Ollama도 지원해요. 전체 설정과 우선순위는 [환경변수 문서](docs/ENVIRONMENT.md)를 참고해요. **.env와 서버 전용 키는 커밋하거나 Flutter에 포함하지 않아요.**

## 실행 방법

### 로컬 백엔드

```bash
cd backend
uv sync
uv run alembic upgrade head
uv run uvicorn main:app --reload --host 0.0.0.0 --port 8010
```

**마이그레이션 실행 전 대상 DB와 백업을 확인하세요. 스낵 v2 마이그레이션은 기존 스낵 데이터를 삭제해요.** 새 콘텐츠는 별도로 생성해야 해요.

실행 후 [Swagger](http://localhost:8010/docs)에서 API를 확인하고 [/health](http://localhost:8010/health)로 서버 응답을 확인할 수 있어요.

### 모바일 앱

```bash
cd mobile
flutter pub get
flutter run --dart-define-from-file=.env.local.json
```

Flutter는 서버 `.env`를 자동으로 읽지 않아요. `mobile/.env.local.json`에 로컬 API 주소와 Supabase·Google 공개 설정을 넣고 커밋하지 않아요. 필드와 Google 로그인 플랫폼 설정은 [모바일 문서](mobile/README.md#실행-설정)를 따라주세요. Android 에뮬레이터는 API 주소의 호스트를 `10.0.2.2`, 실제 기기는 접근 가능한 개발 PC 주소로 바꿔요.

iOS TestFlight IPA의 앱·위젯 서명 설정은 [운영 가이드](docs/OPERATIONS.md#ios-testflight-배포-서명)를 따라주세요.

Android AAB는 `mobile/`에서 `bash scripts/build_android_bundle.sh <버전명> <버전번호> <공개설정파일>`로 만들어요. 업로드 키와 Android용 HTTPS 설정이 필요하며 [Android 릴리스 빌드](docs/OPERATIONS.md#android-릴리스-빌드)를 먼저 확인해요.

### 공개 웹사이트

```bash
cd website
npm run build
npm run dev
```

`http://localhost:4173`에서 랜딩·지원·개인정보처리방침의 한국어·영어 페이지를 확인할 수 있어요. Vercel에는 `website/`를 Root Directory로 설정해요. 공개 주소와 출시 전 확인 항목은 [웹사이트 문서](docs/WEBSITE.md)를 참고해요.

### Docker 백엔드

외부 PostgreSQL·nginx 구성을 마친 운영 서버에서 API를 갱신하는 명령이에요.

```bash
docker compose up -d --build --force-recreate --no-deps api
```

컨테이너 시작 시 마이그레이션도 실행돼요. 음성 캐시를 사용할 때는 첫 배포 전에 호스트의 `/var/lib/curitalk/audio` 디렉터리를 만들고 [만료 작업](docs/OPERATIONS.md#대화-음성-파일-운영)을 등록해요. API의 8010 포트는 호스트에 직접 공개되지 않으며 nginx를 통해 접근해요. 최초 설치·HTTPS·복구는 [운영 가이드](docs/OPERATIONS.md)를 참고해요.

## CLI 명령어

### DB 마이그레이션

`backend/`에서 실행해요. 조회 명령으로 상태를 확인한 뒤 필요한 변경만 적용해요.

| 명령 | 설명 |
|------|------|
| `uv run alembic current` | 연결된 DB의 적용 revision 확인 |
| `uv run alembic heads` | 코드의 최신 revision 확인 |
| `uv run alembic upgrade head` | 미적용 마이그레이션 반영 |

관리자 웹 `/admin`은 공유 입장 코드만으로 열어요. 처음 사용하기 전 [관리자 운영 절차](docs/OPERATIONS.md#관리자-계정과-수동-자원-권한)에 따라 `alembic upgrade head`를 실행하고 서버의 `ADMIN_ACCESS_CODE` 환경변수를 설정해요.

일회성 대화 상점을 활성화하려면 [운영 가이드](docs/OPERATIONS.md#대화-이용-권한-활성화)의 migration·Apple Sandbox 검증을 먼저 마쳐요. 서버 시작에는 `BILLING_HMAC_KEYS`·`BILLING_HMAC_CURRENT_KEY`가 필수예요. 운영 `CONVERSATION_ACCESS_ENABLED`는 검증 전 `false`로 유지해요.

계정 삭제 중 외부 장애로 남은 작업은 `backend/`에서 `uv run python -m scripts.retry_account_deletions`로 재시도해요. 서버 키와 정기 실행 절차는 [계정 삭제 운영 가이드](docs/OPERATIONS.md#계정-삭제-처리)를 참고해요.

### 스낵 콘텐츠 생성

로컬에서는 Docker나 API 서버 없이 DB와 LLM에 직접 연결해요. 먼저 의존성 설치와 마이그레이션을 완료해야 해요.

```bash
cd backend
uv run python -m scripts.generate_language_snacks \
  --language en --per-type 3 --run-key initial-v2
```

카테고리별 생성 작업을 최대 6개 병렬로 실행해요. 후보 요청당 최대 3개를 받고 본문 작성·품질 검사는 각 작업에서 진행하며, 중복 검사·예약은 순서대로 처리해요. 영어와 한국어 실행은 순차예요.

위 명령은 영어 콘텐츠를 지역별 표현·용법 차이·동음이의어·상황별 말투·자연스러운 조합·관용 표현 **각 3개씩, 총 18개** 목표로 생성해요. 검증 통과 시 즉시 발행하며 실패·중복·호출 제한으로 목표보다 적을 수 있어요.

| 옵션 | 설명 |
|------|------|
| `--language en\|ko\|all` | 생성 언어. 기본 all은 두 언어 합계 36개 목표 |
| `--per-type 3` | 언어별 유형별 목표 수량, 1..6. 생략하면 환경 설정 사용 |
| `--run-key initial-v2` | 같은 키·언어·수량은 기존 작업을 재개하고 완료된 작업은 추가 생성하지 않아요 |
| `--dry-run` | 카테고리별 최대 3개 후보를 미리 생성하고 DB에는 저장하지 않아요 |
| `--help` | 전체 옵션 확인 |

2026-11-26 여섯 유형 확장: 새 run은 여섯 유형을 생성하고 기존 run은 시작 당시 세 유형을 유지해요. 새 유형 초기 발행에는 새 실행 키를 사용해요. 실행 키를 생략하면 현재 주간 슬롯을 사용해요. **실제 생성과 dry-run 모두 LLM 사용량이 발생해요.** 스낵 전용 설정이 없으면 기본 LLM provider·model을 사용해요.

Docker에서는 이미지 빌드와 DB 마이그레이션을 완료한 뒤 저장소 루트에서 실행해요.

```bash
/bin/sh deploy/scripts/generate-language-snacks.sh \
  --language en --per-type 3 --run-key initial-v2
```

이 래퍼만 Docker 실행을 요구해요. 월요일 오전 5시(한국 시간) cron 등록, 오류·재시도·잠금 설정은 [스낵 운영 절차](docs/OPERATIONS.md#언어-스낵-운영)를 참고해요.

### 주간 대화 추천 발행

추천 주제는 예약 작업 없이 운영자가 `backend/`에서 직접 발행해요. 마이그레이션과 LLM 설정을 완료한 뒤 실행해요.

```bash
cd backend
uv run python -m scripts.generate_weekly_topics --pair all
```

`--pair ko-en|en-ko|all`, `--week-start YYYY-MM-DD`, 동일 주차를 다시 생성하는 `--republish`를 지원해요. 주제 보관과 실패 복구는 [주간 대화 추천 운영 절차](docs/OPERATIONS.md#주간-대화-추천-운영)를 참고해요.

### 테스트

로컬 대화 목록 API의 중앙값·p95를 반복 측정하려면 [API 로그 문서의 개발 계정 절차](docs/OBSERVABILITY.md#개발-계정으로-대화-목록-반복-측정)를 따라주세요.

FreeChat 주제 준비 로직은 앱 없이 반복 실행할 수 있어요. `backend/`에서 `uv run python -m scripts.probe_topic_prep "최근 KBO 경기 결과" --runs 3`을 실행하면 실행별 요약·대화 방향·질문과 소요 시간을 JSON으로 출력해요. 언어 옵션과 출력·종료 코드 설명은 [주제 준비 CLI 운영 절차](docs/OPERATIONS.md#주제-준비-cli)를 참고해요.

백엔드:

```bash
cd backend
uv run pytest -q
```

모바일:

```bash
cd mobile
flutter analyze
flutter test
```

스낵 PostgreSQL 통합 테스트는 별도의 격리 테스트 DB를 `SNACK_TEST_POSTGRES_URL`로 지정해야 해요. 운영 DB를 사용하지 않아요.

## 상세 문서

Topic Prep의 요약·카드 도착 시간은 [API 로그와 지연 진단](docs/OBSERVABILITY.md#앱-주요-흐름-반복-측정)의 `topic-prep-stream`으로 측정해요.

| 문서 | 내용 |
|------|------|
| [환경변수](docs/ENVIRONMENT.md) | 전체 설정·기본값·provider 선택 |
| [운영 가이드](docs/OPERATIONS.md) | Docker 배포·인증·cron·복구 |
| [API 명세](docs/DSL.md) | 요청·응답·인증·도메인 계약 |
| [API 로그와 지연 진단](docs/OBSERVABILITY.md) | 요청·예외 JSON 로그, nginx 시간, Docker 보관·Loki 검색 계약 |
| [모바일 가이드](mobile/README.md) | 플랫폼·로그인 설정과 앱 개발 |
| [모바일 UX 흐름](docs/mobile-flow-spec.md) | 온보딩·게스트·대화·내 정보 화면 흐름 |
| [아키텍처](.agent/architecture.md) | 내부 구조와 데이터 흐름 |
| [디자인 시스템](docs/design/DESIGN_SYSTEM.md) | UI 토큰과 컴포넌트 기준 |
| [기여 규칙](AGENTS.md) | 코드·문서·Git 협업 규칙 |

Android Play 복구 작업은 `backend/`에서 `uv run python -m scripts.reconcile_google_play_purchases`로 실행해요. 운영 자격 증명과 DB를 사용하므로 [운영 준비](docs/OPERATIONS.md#android-결제-운영-준비--v1-2026-12-02)를 먼저 확인해요.
