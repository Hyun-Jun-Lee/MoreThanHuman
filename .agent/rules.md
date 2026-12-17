# 프로젝트 정책

> SSoT: `AGENTS.md` · 최종 갱신: 2026-11-24

---

## 언어 정책

- 코드 주석: 한국어 (필요 시 영어 기술 용어 허용)
- 커밋 메시지: `<type>: <영문 subject>` (제목 영문, 본문 한국어 허용)
- 문서: 한국어 기본 (API 명세·코드 내 docstring은 영어 허용)
- 변수/함수명: 영문 snake\_case (Python), camelCase (JavaScript)

---

## 코딩 정책

### Python (Backend)

- Python ≥ 3.12, 패키지 관리 uv
- 순수 함수 위주 함수형 프로그래밍 선호
- DDD 계층: `models → schemas → repository → service → router`
- 도메인 간 직접 참조 금지, `shared/` 모듈만 의존
- 서비스 계층에서 도메인 간 연동
- Pydantic v2 모델 사용
- SQLAlchemy 2.0 패턴
- FastAPI 0.109.x 표준 라우팅
- API 응답 래퍼: `{ success: bool, data/error, message? }`
- 에러 처리: `AppException` 기반 커스텀 예외

### Mobile Client

- 사용자 앱은 `mobile/`의 Flutter 기반 iOS·Android 앱으로 개발
- 모바일 코드는 feature-first 구조를 기본으로 사용
- 클라이언트 문서는 모바일 앱 요구사항, UX flow, API 계약 중심으로 작성

### 공통

- 환경변수: `.env` 파일로 관리하고 `.env.example`·`docs/ENVIRONMENT.md`·`backend/config.py` 동기화 필수
- 새 도메인 추가 시: `domains/{name}/` 폴더 → models → schemas → repository → service → router → `main.py` 라우터 등록

---

## 문서 정책

- 인덱스 ↔ 본문 동기화: 본문 변경 시 관련 인덱스 같은 커밋에 갱신
- N-way sync: `AGENTS.md §5.8` 등록부 참조
- README는 소개·실행·CLI 중심으로 유지하고, 상세 API는 `docs/DSL.md`, 환경변수는 `docs/ENVIRONMENT.md`, 운영 절차는 `docs/OPERATIONS.md`에서 관리
- 문서 위치:
  - 기술 문서 → `docs/`
  - AI 에이전트 운영 → `.agent/`
  - 프로젝트 관리 → `.agent/PM/`
- 기능별 계획·브레인스토밍 문서는 상시 보관하지 않아요. 구현 후 결정은 `docs/DSL.md`, `.agent/architecture.md`, 관련 계약과 테스트에 반영해요.

---

## Git 정책

- 기본적으로 현재 체크아웃된 브랜치에서 작업해요. 사용자가 브랜치 생성이나 전환을 명시한 경우에만 해당 작업을 수행해요.
- 커밋 형식: `AGENTS.md §7` 참조
- 멀티에이전트가 동시에 작업할 때 공유 파일 편집 전 `HANDOFF.md` claim 필수
- 별도 브랜치의 변경을 통합할 때는 PR을 기본으로 해요. 해당 변경을 `main`에 직접 반영하는 것은 사용자가 명시한 경우에만 허용해요.

---

## 협업 정책

- 태스크 시작/종료 시 `STATE.md` 갱신
- 완료 기록은 `CHANGELOG.md`에 추가하고 최근 2개만 유지
- 블로커 >30분: `.agent/_lessons/NNN_title.md` 기록
- 인터페이스 변경: `_contracts/` DRAFT → REVIEW → ACTIVE
- 질문: `_questions/open/`에 파일 생성 (우선순위 🔴🟡🟢)

---

## 트러블슈팅 루프

블로커 >30분 시:

1. 수정 후 `.agent/_lessons/NNN_title.md` 작성
2. 내용: Symptom · Reproduction · Root cause · Fix · Prevention · Related commits · Search tags
3. 새 태스크 전 관련 태그로 grep
4. 여러 lesson에 패턴 발견 시 → `docs/troubleshooting/`로 승격
