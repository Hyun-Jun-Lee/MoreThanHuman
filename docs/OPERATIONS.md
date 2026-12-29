# 운영 가이드

> 최종 갱신: 2026-12-06 · Android parity v1.1 · iOS TestFlight·배포·주간 생성·복구 절차

## 계정 삭제 처리

계정 삭제 기능을 켜기 전에 서버 전용 `SUPABASE_SECRET_KEY`를 설정하고 `alembic upgrade head`를 적용해요. Apple 로그인 연결을 서버에서 해제하려면 별도의 `APPLE_SIGNIN_TEAM_ID`, `APPLE_SIGNIN_KEY_ID`, `APPLE_SIGNIN_CLIENT_ID`, `APPLE_SIGNIN_PRIVATE_KEY`도 설정해요. Apple 키가 없거나 폐기에 실패해도 사용자 데이터 삭제는 진행하며 앱이 수동 연결 해제를 안내해요.

외부 장애로 남은 삭제 요청은 `docker compose exec -T api python -m scripts.retry_account_deletions`로 재시도해요. 운영 호스트에서 아래와 같이 5분마다 실행하고 실패 로그를 모니터링해요. 경로를 실제 저장소 경로로 바꿔요.

```cron
*/5 * * * * cd /path/to/MoreThanHuman && docker compose exec -T api python -m scripts.retry_account_deletions >> /var/log/tomatalk-account-deletion.log 2>&1
```

`account_deletions.status='processing'`이 오래 남지 않는지 확인해요. 완료 전에 고객에게 계정 삭제가 끝났다고 안내하지 않아요. 삭제 처리 기록과 `billing_tombstones`의 버전형 HMAC은 삭제된 JWT의 재접근과 과거 구매의 중복 지급을 막는 데 사용해요. 구매 복원용 기록이 아니며 운영자가 임의로 지우지 않아요.

## 게스트 계정 운영

운영 Supabase Auth 프로젝트에서 익명 로그인을 활성화하고 수동 신원 연결을 허용해요. 앱은 온보딩 뒤 익명 세션을 생성해 Home을 열고, 사용자가 Google 또는 Apple로 전환할 때 새 신원이면 같은 Supabase 사용자에 연결해요. 이미 존재하는 신원이면 앱이 10분짜리 일회용 이전 영수증을 사용해 기존 회원 계정으로 대화·동의·게스트 사용 기록을 옮겨요. 배포 전 새 신원 연결과 기존 신원 충돌 두 경로를 모두 확인해요.

게스트는 서버에서 활성 대화 1개와 계정 전체 누적 사용자 발화 5회를 적용해요. 이 정책 외에 tomatalk API의 게스트 전용 추가 속도 제한은 두지 않아요. Supabase Auth의 익명 가입 보호 설정은 계정 대량 생성 방어를 위한 별도 운영 설정이에요.

회원으로 전환하지 않고 30일 동안 bootstrap 또는 AI 활동이 없는 게스트는 기존 계정 삭제 파이프라인으로 정리해요. `SUPABASE_SECRET_KEY`와 migration 적용을 먼저 확인한 뒤 아래 작업을 하루 한 번 실행하고, 시작 수와 완료 수가 다르면 계정 삭제 재시도 작업과 `account_deletions.status='processing'`을 확인해요. 후보 조회 뒤 삭제 직전에 잠금 아래 게스트 여부와 마지막 활동 시각을 다시 확인하므로 경계 사이에 활동하거나 회원으로 전환한 계정은 제외돼요.

```cron
25 3 * * * cd /path/to/MoreThanHuman && docker compose exec -T api python -m scripts.cleanup_inactive_guests >> /var/log/tomatalk-guest-cleanup.log 2>&1
```

보관 기간을 바꾸려면 `GUEST_RETENTION_DAYS`를 수정하고 API와 정리 작업에 같은 환경 파일을 사용해요. 수동 삭제 테스트에서는 정식 회원이 후보가 되지 않는지, 정확히 30일 경계의 게스트가 후보가 되는지, 활동 갱신 후 제외되는지 확인해요.

[실행 및 CLI](../README.md) · [환경변수](ENVIRONMENT.md) · [API 계약](DSL.md)

## 주제 준비 CLI

앱·API 서버·인증·DB 없이 `SearchService.prepare_topic()`을 직접 반복 실행해요. `backend/`의 LLM·검색 설정이 필요하며, 각 반복은 실제 외부 검색·LLM 호출을 수행해요.

```bash
cd backend
uv run python -m scripts.probe_topic_prep "최근 KBO 경기 결과" --runs 3 > topic-prep.json
```

기본 언어는 모국어 `ko`, 학습 언어 `en`, 피드백 언어 `ko`예요. `--native en --target ko --feedback en`처럼 바꿀 수 있어요. 지원되지 않는 언어쌍·2~200자 범위를 벗어나는 주제·1 미만 반복 수는 실행 전에 거절해요.

표준 출력에는 `topic`, `language`, `runs`가 있는 JSON 객체 한 개를 써요. 각 실행은 `run`, `duration_ms`, 전체 `data`(`ready`, `failure_reason`, `card.summary`, `card.directions`, `card.sources` 포함)를 담아요. 예상 밖의 예외는 본문을 노출하지 않고 `error.code=UNEXPECTED_ERROR`와 예외 종류만 기록해요. 서버 진단 로그는 표준 오류로 보내므로 JSON 파일에 섞이지 않아요. 모든 실행이 `ready=true`면 종료 코드 0, 하나라도 `ready=false` 또는 예외면 1이에요.

## 배포 전 확인

- API와 생성 작업 모두 같은 외부 PostgreSQL에 연결해야 해요. 저장소의 Compose는 DB 서버를 설치하지 않아요.
- 운영 환경 파일은 서버에서만 관리해요. 예: `export CURITALK_ENV_FILE=/secure/path/curitalk.env`. cron에도 같은 경로를 지정해요.
- DB 백업과 미적용 Alembic revision을 확인해요. API 컨테이너는 시작할 때마다 `alembic upgrade head`를 먼저 실행해요. 스키마 변경이 있는 배포에서는 기존 API 쓰기와 생성 작업을 중지해 구버전 코드의 접근을 막아요.
- **스낵 v2 revision 20260912_0001은 기존 language_snacks를 삭제해요.** 적용 후 별도 생성 전까지 Home 스낵 목록은 비어 있어요.
- API 컨테이너의 8010 포트는 내부 네트워크에만 노출돼요. 외부 접근은 nginx의 80/443 포트를 통해 제공해요.
- 음성 캐시용 호스트 디렉터리를 API 시작 전에 만들어야 해요. Compose는 bind source를 자동 생성하지 않고, API는 영속 마운트가 아니면 시작을 거부해요.

## iOS TestFlight 배포 서명

`mobile/scripts/build_testflight_ipa.sh`는 `flutter build ipa`를 실행하고 IPA 내보내기 옵션을 전달해요. Xcode 프로젝트의 Runner와 SnackWidget Release 서명 설정이 아카이브에 적용돼요. 두 타깃의 App ID(`com.morethanhuman.curitalk`, `com.morethanhuman.curitalk.SnackWidget`) 모두 Apple Developer에서 `group.com.morethanhuman.curitalk` App Group에 속해야 해요.

두 App ID에 각각 App Store Connect 배포 프로파일을 발급하고, 두 프로파일이 같은 Apple Distribution 인증서를 포함하는지 확인해요. 프로젝트는 Runner와 SnackWidget의 Release·Profile 구성에 프로파일 UUID와 인증서 SHA-1을 지정해요. 프로파일·인증서가 재발급되면 `mobile/ios/Runner.xcodeproj/project.pbxproj`의 두 타깃 값을 새 값으로 함께 갱신해요. 프로파일 이름이 같은 구형 파일만 선택하면 App Group이나 인증서가 일치하지 않을 수 있어요. TestFlight 배포 프로파일에는 등록 기기가 필요하지 않아요.

서명 값이 일치하면 실제 버전과 빌드 번호로 `mobile/scripts/build_testflight_ipa.sh`를 실행해요. 세 번째 인수를 생략하면 `mobile/.env.prod.json`을 사용해요. 스크립트는 `mobile/ios/ExportOptions.plist`를 IPA 내보내기에 전달해 Runner·SnackWidget 각각의 프로파일 UUID와 공통 배포 인증서 SHA-1을 고정해요. 프로파일이나 인증서를 재발급하면 Xcode 프로젝트뿐 아니라 이 파일도 같은 값으로 갱신해요. 아카이브는 성공하고 내보내기만 실패한 경우에는 기존 `.xcarchive`에서 다시 내보낼 수 있어요. IPA 포장 단계에서 Xcode는 macOS 기본 `rsync`의 `-E` 옵션을 사용해요. Homebrew `rsync`가 PATH에서 우선하면 `Copy failed`가 발생할 수 있어 스크립트는 빌드 실행 중 `/usr/bin`을 PATH 앞에 놓아요.

## 대화 음성 파일 운영

첫 배포 전에 호스트에서 전용 디스크의 여유 공간을 확인하고 음성 디렉터리를 만들어요. 다른 위치를 쓰면 `CURITALK_AUDIO_HOST_DIR`을 Compose 실행 환경에 지정해요. 컨테이너 내부 경로는 `/var/lib/curitalk/audio`예요.

```bash
sudo install -d -m 750 /var/lib/curitalk/audio
df -h /var/lib/curitalk/audio
```

`20261010_0001` migration은 파일 manifest와 생성 lease를 DB에 추가하고 메시지 조회 인덱스를 만들어요. MP3 문장 조각을 먼저 임시 디렉터리에 쓰고 모든 조각이 완성되면 공개해요. 메시지 목록의 `audio_available`은 재생 가능한 스트림 메시지라는 표시예요. 재생 때 저장 파일이 없거나 손상됐으면 해당 답변 전체를 다시 합성하고 같은 저장소에 기록해요. 다른 워커가 합성 중이면 409를 반환해요. 대화 삭제 시 관련 파일을 지우며, 파일 삭제에 실패하면 정리 작업이 DB에 없는 메시지 디렉터리를 다음 실행에서 다시 삭제해요.

파일 보관 기간은 `AUDIO_CACHE_RETENTION_DAYS=30`이 기본이에요. 운영 호스트의 cron에서 매일 정리 작업을 등록해요. 아래 경로를 실제 저장소·환경 파일 경로로 바꾸고, `docker compose run --rm audio-cache-cleanup`이 성공하는지 먼저 확인해요.

```cron
17 4 * * * cd /path/to/MoreThanHuman && CURITALK_ENV_FILE=/secure/path/curitalk.env /usr/bin/docker compose run --rm audio-cache-cleanup >> /var/log/curitalk-audio-cleanup.log 2>&1
```

`du -sh /var/lib/curitalk/audio`와 `df -h`로 사용량·여유 공간을 확인하고, 남은 공간이 10% 또는 10GB 미만이면 운영 알림을 설정해요. `conversation.audio_cache.hit`·`miss`·`regenerated` 로그의 비율과 정리 작업 종료 코드, `orphaned_audio_messages_removed`·`expired_audio_generations_removed` 결과를 점검해요. 삭제 실패가 있으면 정리 명령은 0이 아닌 종료 코드로 끝나며 다음 실행에서 재시도해요. DB manifest는 만료 뒤에도 남을 수 있으며 파일 누락으로 판정되면 다음 재생 요청에서 다시 생성해요. 디스크를 교체하거나 복구할 때는 경로와 권한을 먼저 복원하고 API를 시작해요. 음성 파일만 잃어도 저장된 대화 텍스트는 유지돼요.

## Docker 실행

저장소 루트에서 실행해요. 이미 운영 구성이 완료된 API만 갱신할 때:

```bash
docker compose up -d --build --force-recreate --no-deps api
docker compose ps
docker compose logs --tail=100 api
```

API는 Uvicorn worker 2개로 실행해요. Compose 명령만 바꾼 경우에도 위 `up --force-recreate --no-deps api`로 API 컨테이너만 재생성하면 돼요. 전체 `docker compose down`은 필요하지 않으며 nginx는 실행 상태를 유지해요. API 재생성 중 짧은 요청 실패가 발생할 수 있으므로 상태 확인 뒤 실제 API 요청도 점검해요.

운영 nginx는 [HTTPS 설정](../deploy/nginx/conf.d/api.conf)을 기본으로 읽어요. 최초 실행 전 도메인과 호스트 볼륨 경로를 확인하고, `/etc/letsencrypt/live/api.curitalk.app/fullchain.pem`과 `privkey.pem`이 있는지 확인해요. 인증서와 개인키는 Git에 넣지 않고 호스트에서 관리하며 Compose가 컨테이너에 읽기 전용으로 마운트해요. 인증서가 없는 새 서버라면 nginx를 시작하기 **전에** [HTTP 최초 발급 설정](../deploy/nginx/bootstrap/api.conf)을 `deploy/nginx/conf.d/api.conf`에 임시로 복사해요. 문서 접근용 `deploy/nginx/auth/docs.htpasswd`도 준비해요. [계정 파일 생성 스크립트](../deploy/scripts/create-docs-htpasswd.sh)는 사용자명·비밀번호를 인자로 받아 파일을 생성하며 기존 파일을 덮어써요. 비밀번호를 명령 기록·프로세스 인자로 노출하지 않도록 서버의 secret 관리 절차를 사용해요.

```bash
docker compose up -d --build api nginx
```

HTTP 최초 발급 설정으로 시작했다면 호스트에서 `sudo certbot certonly --webroot --webroot-path=/var/www/certbot -d api.curitalk.app`을 실행해요. 발급 후 `git restore -- deploy/nginx/conf.d/api.conf`로 Git의 HTTPS 설정을 복원해요. 이어 `docker compose exec nginx nginx -t`가 성공하면 `docker compose exec nginx nginx -s reload`하고 `curl -fS https://api.curitalk.app/health`로 외부 접속을 확인해요. 임시 HTTP 설정을 사용한 채 배포를 끝내지 않아요. 이미 인증서가 있는 운영 서버에서는 이 최초 발급 절차가 필요하지 않아요. [인증서 갱신 스크립트](../deploy/scripts/certbot-renew.sh)는 호스트 certbot과 root 권한이 필요하고, 저장소 루트에서 실행해야 해요.

## API 로그 점검

API와 nginx는 JSON을 stdout에 기록하고 Docker `json-file`이 각 컨테이너에서 `20m × 5`로 회전해요. 이 용량 상한은 보존 일수를 보장하지 않아요. API 기본 접근 로그는 중복과 URL 쿼리 노출을 막기 위해 끄고, nginx 접근 로그에는 원본 URL 대신 메서드·상태·시간·요청 ID만 남겨요. 필드·측정 경계·조회 예시는 [API 로그 문서](OBSERVABILITY.md)에 있어요.

배포 전 `CURITALK_ENV_FILE`을 지정한 상태에서 `docker compose config -q`를 실행해요. nginx 설정을 바꿨다면 먼저 `docker compose exec nginx nginx -t`로 검증하고 성공한 경우에만 `docker compose exec nginx nginx -s reload`해요. 배포 후에는 `curl -fS https://api.curitalk.app/health`와 API 성공·실패 요청 각 한 건에서 `trace_id`·`request_id`·`proxy_request_id`와 nginx 시간을 대조해요. 호스트에서는 `docker inspect <container> --format '{{json .HostConfig.LogConfig}}'`로 로깅 드라이버와 회전 설정을, `df -h`로 디스크 여유를 확인해요. 실제 로그량을 본 뒤 회전 상한을 조정해요.

## 상태 확인

로컬 직접 실행은 `http://localhost:8010/health`, nginx 배포는 `https://api.curitalk.app/health`를 확인해요. 현재 health 응답의 database 값은 고정 문자열이므로 실제 DB 접근은 인증된 조회 API나 별도 DB 점검으로 확인해야 해요.

## Swagger 인증

1. 모바일 앱 또는 Supabase Auth tooling에서 로그인된 사용자의 Supabase `access_token`을 복사해요.
2. Swagger 우측 상단 `Authorize`에 `Bearer <supabase_access_token>` 형식으로 입력해요.
3. `/api/search/`, `/api/search/topic-prep/`, `/api/conversations/` 같은 인증 API를 호출해요.
4. 만료되었거나 다른 Supabase project의 token이면 FastAPI가 `401`을 반환해요.

테스트 계정이 Supabase email/password 로그인을 사용할 수 있으면 Swagger에서 `POST /api/auth/swagger/token`으로 `access_token`을 발급받을 수 있어요. 이 helper는 `ENV=dev`에서는 기본 활성화되고, 그 외 환경에서는 `SWAGGER_TOKEN_ISSUER_ENABLED=true`와 `SWAGGER_TOKEN_ISSUER_SECRET`이 모두 설정되어야 해요. 운영에서 열 때는 nginx docs basic auth와 별개로 요청 body의 `secret`도 맞아야 합니다.

로컬 대화 목록의 반복 지연 측정은 별도의 Supabase 이메일·비밀번호 개발 계정을 키체인에 등록하고 `backend/scripts/benchmark_conversation_list.py`로 실행해요. 준비 요청·중앙값·p95·느린 요청 ID와 키체인 명령은 [API 로그 문서](OBSERVABILITY.md#개발-계정으로-대화-목록-반복-측정)에 있어요. 이 측정 도구는 로컬 HTTP 주소만 허용해요.

Topic Prep 요약·카드 스트림의 도착 시각은 같은 개발 계정으로 `backend/scripts/benchmark_api_flows.py`의 `topic-prep-stream --topic '...' --allow-cost`를 사용해요. 요청 ID별 단계와 실행 옵션은 [API 로그 문서](OBSERVABILITY.md#앱-주요-흐름-반복-측정)에 있어요.

```text
Flutter App
→ Google Sign-In SDK로 로그인
→ Google id_token + access_token 획득
→ Supabase signInWithIdToken
→ Supabase access_token 획득
→ FastAPI API 호출 시 Authorization 헤더 사용
```

## 관리자 계정과 수동 자원 권한

`20261115_0001`은 기본 false인 `profiles.is_admin`과 당시의 수동 구독 부여 이력 테이블을 추가한 마이그레이션이에요. 이후 `20261125_0001`에서 구독·수동 구독 표를 제거하고 `manual_resource_grants` 등 일회성 자원 원장으로 전환했어요. 현재 지급·회수는 대화창 슬롯·대화권을 대상으로 해요. 첫 관리자는 운영자가 대상 사용자 UUID를 확인한 뒤 DB에서 직접 `is_admin=true`로 설정해요. 앱이나 API에는 관리자 임명 경로가 없어요. 운영 DB에서 변경 전후의 대상 계정을 확인하고, 필요하면 같은 컬럼을 false로 되돌려요.

이 마이그레이션을 downgrade하면 관리자 플래그와 수동 부여 이력 전체가 삭제돼요. 이전 코드로 되돌리기 전에 해당 값을 별도로 백업하고, 복구 시 다시 반영해요.

관리자는 `/api/admin/users/`에서 대상 UUID를 확인하고 `PUT /api/admin/users/{user_id}/manual-entitlement/`에 `request_id`(UUID), `resource_kind`(`slots` 또는 `turns`), 양의 정수 `quantity`를 전달해요. 같은 request_id 재시도는 중복 지급하지 않아요. `DELETE /api/admin/users/{user_id}/manual-entitlement/{grant_id}/`는 미사용 자원만 철회해요. 예약 중 답변은 성공 시 차감·실패 시 폐기하며 사용 이력은 보존해요. 계정별 구매 이력의 환불 검토 표시는 실제 환불 실행이 아니에요. [관리자 계약](../.agent/_contracts/ADMIN_ENTITLEMENTS.md)을 참고해요.

관리자 웹 활성화 전 서버의 비밀 환경변수 `ADMIN_ACCESS_CODE`에 공통 입장 코드를 설정하고 API를 재시작해요. `backend/`에서 `alembic upgrade head`를 실행해요. 코드는 DB에 저장하지 않으며 Git 파일에도 넣지 않아요. 코드를 교체하고 API를 재시작하면 기존 관리자 세션은 무효화돼요. `ADMIN_PUBLIC_ORIGIN=https://api.curitalk.app`은 쓰기 요청의 Origin 검사 기준이에요. `/admin`에서 공유 코드만 입력해요. API를 직접 사용할 때도 `POST /api/admin/access/verify/`에서 코드를 확인하고, 세션 쿠키와 `GET /api/admin/access/status/`의 CSRF 토큰을 PUT·DELETE 요청에 함께 전달해요. 개인별 계정 인증이 없으므로 누가 수동 권한을 변경했는지 이력으로 구별할 수 없어요.

`20261115_0002`는 관리자 코드·기존 접근 세션·입력 실패 기록·OAuth 임시 상태 테이블을 추가해요. `20261115_0003`은 접근 세션을 코드 전용으로 전환하고 로그인 시도 기록을 요청 IP별로 바꾸며 OAuth 임시 표를 제거해요. `20261115_0004`는 DB 코드 표를 삭제하고 세션 구조를 환경변수 방식으로 전환해요. 기존 세션은 종료돼요. 이전 환경에서 DB 코드를 이미 사용 중이라면 마이그레이션 전에 해당 코드를 운영 비밀 환경변수로 옮겨요. 로컬에서는 `ADMIN_PUBLIC_ORIGIN=http://localhost:8010`으로 설정해요. `0004`를 downgrade해도 이전 DB 코드 값은 복구되지 않아요.

PostgreSQL에서는 관리자 마이그레이션이 `profiles`와 관리자 관련 표의 RLS를 활성화하고 `anon`·`authenticated`의 직접 표 권한을 회수해요. 관리자 세션·시도 표에서는 `service_role` 직접 표 권한도 회수해요. 운영 전 FastAPI의 `DATABASE_URL` 역할이 표 소유자 또는 RLS 우회 권한을 가진 역할이고, 정상적으로 읽고 쓸 수 있는지 확인해요. 기존 클라이언트가 Supabase Data API에서 `profiles`를 직접 조회·수정한다면 FastAPI 경로로 옮겨야 해요.

배포 DB에서 아래 조회의 `rls_enabled`가 모두 true이고 `anon_data_api`, `authenticated_data_api`가 모두 false인지 확인해요. 관리자 접근 표 두 개는 `service_role_data_api`도 false여야 해요. 같은 연결에서 관리자 API가 실제로 표를 읽고 쓰는지도 확인해요.

```sql
SELECT c.relname, c.relrowsecurity AS rls_enabled,
       has_table_privilege('anon', c.oid, 'SELECT,INSERT,UPDATE,DELETE') AS anon_data_api,
       has_table_privilege('authenticated', c.oid, 'SELECT,INSERT,UPDATE,DELETE') AS authenticated_data_api,
       has_table_privilege('service_role', c.oid, 'SELECT,INSERT,UPDATE,DELETE') AS service_role_data_api
FROM pg_class AS c
JOIN pg_namespace AS n ON n.oid = c.relnamespace
WHERE n.nspname = 'public' AND c.relname IN (
  'profiles', 'manual_resource_grants', 'purchase_deliveries', 'credit_lots',
  'turn_reservations', 'billing_tombstones', 'purchase_notifications',
  'admin_access_sessions', 'admin_access_attempts'
)
ORDER BY c.relname;
```

### 채팅 내역 열람

서버에서 `alembic upgrade head`로 열람 기록 테이블을 적용해요. 채팅 조회에는 기존 `ADMIN_ACCESS_CODE`로 확인된 관리자 세션을 사용해요.

관리자 웹에서 사용자를 선택하고 ‘채팅 내역 보기’를 누르면 목록이 열려요. 본문 페이지를 조회할 때마다 `admin_chat_reads`에 세션 식별자, 대상 사용자 ID, 대화 ID, UTC 열람 시각을 기록해요. 공유 코드를 사용하므로 개인별 담당자는 식별할 수 없어요.

## 대화 이용 권한 활성화

### 일회성 결제 v3 — 2026-11-25

운영 스위치는 검증 전 `CONVERSATION_ACCESS_ENABLED=false`로 유지해요. 게스트의 활성 대화창 슬롯 1개·누적 체험 5회는 항상 적용하고, 회원 제한을 켜면 기본 대화창 슬롯 1개·계정 최초 체험 대화권 10회와 구매 잔액을 적용해요. 회원의 슬롯 초과는 새 생성만 막고 기존 대화를 잠그지 않아요. 대화권이 남아 있으면 기존 대화에서 계속 발화할 수 있고, 소진돼도 기록은 열람할 수 있어요. 대화 삭제는 대화창 슬롯만 비우고 사용한 대화권은 반환하지 않아요.

1. DB를 백업하고 구 API·worker 쓰기를 중지해요. 독립적인 `BILLING_HMAC_KEYS`와 `BILLING_HMAC_CURRENT_KEY`를 서버 비밀 저장소에 준비해요. 키는 최소 32바이트이며 토큰 서명 키와 공유하지 않아요.
2. `backend/`에서 `uv run alembic upgrade head`를 실행해요. `20261125_0001`은 새 원장을 만들고 일반 회원에게 체험 대화권 10회를 한 번 지급하며 기존 구독·수동 구독 표를 제거해요. 실제 유료 구독자가 없다는 출시 전 전제가 달라졌다면 이 migration을 실행하지 말고 별도 이관을 설계해요.
3. App Store Connect에 [DSL 상품 목록](DSL.md#대화창-슬롯과-소비성-대화권-v3-2026-11-25)의 다섯 상품을 **Consumable**로 등록해요. Bundle ID·상품 ID는 기존 네임스페이스를 유지해요. 서버 알림 V2 URL은 `https://<API>/api/billing/apple/notifications/`예요.
4. `APPLE_IAP_ENVIRONMENT`, `APPLE_IAP_BUNDLE_ID`, 운영용 `APPLE_IAP_APP_ID`와 Apple 공식 루트 인증서를 준비해요. 서명 검증만 사용하므로 기존 구독 상태 재조회 cron과 IAP API 개인 키는 사용하지 않아요.
5. 아래 사람 검증을 통과한 뒤 신 API·앱으로 전환하고 스위치를 켜요. 프로덕션 DB 역할이 새 결제 원장 표의 소유자 또는 RLS 우회 역할인지, `anon`·`authenticated`의 직접 읽기·쓰기 권한이 없는지 확인해요.

### 수동 검증 체크리스트 — 아직 실행하지 않음

실기기·Apple Sandbox 또는 운영 설정 접근이 필요한 항목이에요. 이 목록이 남아 있는 동안 결제를 출시하지 않아요.

- [ ] 다섯 Consumable의 심사 상태·현지 가격·상품 설명·실제 기기 노출 확인.
- [ ] `대화창 슬롯 +1개`·`대화창 슬롯 +3개`, `대화권 5회 충전`·`대화권 10회 충전`·`대화권 20회 충전` 각각 구매 및 같은 상품 반복 구매. 서버 잔액과 실제 가격 표시 확인.
- [ ] 결제 승인 직후 앱 종료·네트워크 차단·서버 오류 후 재실행: 한 번만 지급되고 terminal 응답 뒤에만 StoreKit finish.
- [ ] 계정 A 구매를 B에서 처리할 때 안내만 표시하고 finish하지 않음. A로 다시 로그인하면 지급 재시도.
- [ ] 같은 계정 재설치·다른 기기 로그인에서 서버 잔액 유지. 별도 구매 복원 버튼 없음.
- [ ] 구매 계정 삭제 후 미완료 거래 재전송: 로그인 없이 deleted terminal 처리, 재가입·다른 계정 재지급 없음.
- [ ] 미사용/일부 사용 대화권과 대화창 슬롯 환불, 지급 전 REFUND, 환불 당시 진행 중 답변 성공·실패. Apple 알림 중복·역순 전달 확인.
- [ ] 체험 대화권 10회 안내, 체험 우선 차감, 0회에서 텍스트·음성 요청 전 안내와 대화권 충전 구역 포커스 확인. 기존 대화 기록은 계속 열람 가능.
- [ ] 대화창 슬롯 초과 상태에서 기존 대화 열람·대화권 잔액 내 발화 유지와 새 생성 차단, 부족 시 대화창 슬롯 추가 구역 포커스 확인.
- [ ] 한국어·영어, VoiceOver·큰 글씨·좁은 기기에서 상점과 삭제 경고 확인.
- [ ] 관리자 수동 지급·미사용 철회·사용 이력·환불 검토 표시, 게스트 5회·관리자 무제한 확인.
- [ ] 공개 지원/개인정보처리방침을 배포하고 법무·정책 담당자가 보관 목적과 삭제 고지를 확인.

### 자동 검증과 복구

PostgreSQL 행 잠금이 직렬화 경계예요. SQLite는 동시성 검증을 대체하지 않아요. 별도 테스트 DB에서
`BILLING_TEST_POSTGRES_URL=postgresql://... .venv/bin/python -m pytest tests/domains/billing/test_billing_concurrency.py`
를 실행해요. 기본 테스트는 Apple·LLM 실서비스를 호출하지 않아요.

지급/예약/환불/계정 삭제는 프로필 행을 먼저 잠가요. 만료된 예약은 잔액 조회·다음 작업에서 해제하고 늦은 completion은 거부해요. 텍스트 저장 성공 뒤 TTS만 실패하면 차감을 유지해요. 알림은 UUID로 멱등 처리하고 `CONSUMPTION_REQUEST`는 감사 기록만 남겨요.

문제가 있으면 구매 진입을 중지하고 스위치를 끈 뒤 신 코드와 원장을 유지한 상태에서 원인을 확인해요. 스위치를 끄면 회원 대화 제한도 풀린다는 점에 유의해요. 지급·사용 데이터가 생긴 뒤 구 코드로 단순 rollback하거나 migration을 downgrade하지 않아요. migration 자체도 관련 데이터가 있으면 downgrade를 거부해요.

HMAC 키 교체는 **새 키 추가 → current 버전 변경 → 모든 서버 재시작** 순서예요. 과거 버전은 해당 tombstone을 검증하는 동안 제거하지 않아요. DB와 키를 분리해 암호화 백업하고 복구 시 둘 다 복구해요. 키 누락 시 서버는 시작하지 않으며, 키를 새로 만들어 우회하지 않아요. 삭제 완료 후 원문 user ID·appAccountToken·transaction ID·잔액은 남기지 않고 버전형 HMAC·terminal 상태·시각만 남겨 재지급과 삭제 전 JWT 접근을 막아요. 계정 삭제 처리 중에는 외부 삭제 재시도를 위해 원문 ID가 잠시 남아요.

`ENV=dev`만으로 운영과 분리되지 않아요. 수동 시험 전 DB·Supabase·Apple 환경이 별도 테스트 환경인지 확인해요.

## 언어 스낵 운영

관리자 웹 `/admin/snacks`에서 published·draft 카드의 요약·뜻·쓰임·예문 등 유형별 입력란을 수정하거나 `보관`할 수 있어요. 본문은 기존 identity의 표현·유형과 일치해야 하며 예약 중인 카드는 수정하지 않아요. 생성 작업과 같은 DB 잠금을 사용하므로 생성 중에는 잠금 오류가 날 수 있어요. 구조 검사는 다시 하지만 LLM 의미·품질 심사는 실행하지 않으므로 내용을 확인해 저장해요. 보관 후 새 피드에서는 빠지지만 이미 저장된 당일 앱·위젯 카드에는 남을 수 있어요.

### 여섯 유형 확장 배포 (2026-11-26)

1. 새 여섯 유형을 읽는 Flutter 앱·iOS 위젯을 먼저 배포해요. 기존 세 유형 데이터도 읽을 수 있어요.
2. 기존 생성 worker·cron을 멈추고 진행 중 작업 종료와 백업을 확인해요. `20261126_0003` migration과 API·worker 이미지를 함께 갱신해요. 이 migration은 기존 카드·해시를 보존하고 기존 실행의 content_types를 세 유형으로 백필해요.
3. 격리 DB에서 신규 세 유형 × 두 언어 표본의 정확성·앱/위젯 표시를 확인한 뒤 새 run_key로 운영 초기 생성을 실행해요. 실제 생성은 검증 후 즉시 발행하며 LLM 비용이 발생해요. dry-run은 DB를 쓰지 않고 카테고리별 한 번씩 최대 3개 후보를 병렬로 요청해요(언어별 6회, 최대 18개). 후보가 부족하면 더 적게 반환할 수 있고 목표 전량은 보장하지 않아요.
4. 새 run의 목표는 언어별 18개예요. 저장된 대상 목록으로 재개하며 기존 성공 run 키는 추가 생성하지 않아요. 호출 횟수 기본 한도는 유지하므로 partial 상태와 비용을 확인한 뒤 cron을 재개해요.
5. 문제가 있으면 생성 작업을 멈추고 문제 콘텐츠를 archived 처리한 뒤 호환 서버에서 수정해요. 새 유형 행·새 대상 run이 있으면 downgrade는 데이터 변경 전에 거절돼요. 구버전 서버로 바로 되돌리지 말고 forward fix를 기본으로 해요. 오프라인 당일 스냅샷은 즉시 회수되지 않아요.

구버전 v2 앱은 새 유형을 건너뛰므로 조회한 12개 중 실제 표시 가능한 수가 줄어들 수 있어요. 신규 앱도 이미 정한 당일 묶음은 교체하지 않고 다음 묶음에서 새 콘텐츠를 보여줘요.

### 정기 생성과 v2 최초 도입

월요일 05:00 Asia/Seoul에 영어·한국어 각각 여섯 유형별 3개, 총 36개를 목표로 생성해요. 실패·중복·호출 한도 초과 시 목표보다 적게 발행할 수 있어요. 모든 상태의 기존 지식 요약을 LLM에 전달하고 동일 identity 해시의 UNIQUE 제약과 의미 중복 검사를 함께 적용해요. 의미상 중복이나 내용 오류가 완전히 사라진다는 보장은 없어요.

1. 기존 스낵 쓰기·cron을 중지하고 필요한 백업을 확보해요. API 이미지를 빌드해 재시작하면 기존 compose command가 Alembic을 실행해요. **revision `20260912_0001`은 기존 스낵을 모두 삭제하고 테이블을 교체해요.** 다른 도메인 데이터는 보존해요.
2. `LANGUAGE_SNACKS_LOCK_DATABASE_URL`은 API와 **같은 DB**의 direct 또는 session pooling URL로 설정해요. `DATABASE_URL` 자체가 direct/session 연결이면 생략할 수 있어요. transaction pooling URL로 session advisory lock을 사용하면 안 돼요. API와 job에 같은 설정을 사용해요.
3. 배포 후 아래 후보 미리보기·초기 생성을 수동 확인해요. **dry-run도 LLM을 호출하지만 DB에는 저장하지 않아요.** 실제 발행 표본에서 여섯 유형·두 언어의 정확성을 확인해요.
4. [cron 예시](../deploy/cron/language-snacks.cron.example)의 저장소·로그 경로, Docker PATH, cron 데몬 시간대를 확인한 뒤 서버 사용자 crontab에 등록해요. 예시는 UTC 일요일 20시이며 KST 데몬에서는 월요일 05시를 사용해요. 이 저장소 변경만으로 cron이 설치되지는 않아요.

```bash
docker compose up -d --build --force-recreate --no-deps api
/bin/sh deploy/scripts/generate-language-snacks.sh --language en --dry-run
/bin/sh deploy/scripts/generate-language-snacks.sh --run-key initial-v2
```

작업은 API 이미지의 별도 `snack-generator` 컨테이너에서 실행하며 migration과 웹 서버를 실행하지 않아요. `CURITALK_ENV_FILE`을 사용하는 서버는 cron에도 같은 절대 경로를 지정해야 해요.

- 실행 키를 생략하면 가장 최근 월요일 05시 슬롯의 `weekly:YYYY-MM-DD:{en|ko}`를 사용해요. 같은 키·언어·수량 재실행은 같은 run을 재개하고 성공한 run에는 추가 생성하지 않아요. 수동 키에도 언어 suffix가 자동으로 붙어요.
- `--language en|ko|all`, `--per-type 1..6`을 지원해요. 같은 실행 키에서 목표 수량을 바꾸면 409에 해당하는 오류로 종료해요. 지난 주 누락분을 다음 주에 자동 누적하지 않아요.
- 예약을 먼저 재개하고 후보 라운드는 기존 세 유형 run에서 최대 3회, 새 여섯 유형 run에서 최대 6회예요. 한 라운드는 미완료 카테고리 작업을 최대 6개 병렬 실행하며 요청당 최대 3개 후보를 받아요. 기존 rounds는 재개 시 보존해요. 한 유형의 후보 응답 실패는 candidate_errors에 남기고 다른 유형은 계속 진행하지만 호출 한도·이력 한도·잠금 실패는 실행을 중단해요. 본문 생성은 예약당 최대 2회예요. API 일시 오류는 호출당 한 번 재시도해요. 호출 횟수는 재실행에도 누적해요. 추정 토큰·전체 실행 시간 한도는 없으며 각 요청은 최대 65초예요. 호출 한도를 다 쓴 run은 같은 설정에서 계속 재시도해도 진행하지 않아요. 과거 토큰 한도로 중단한 run은 호출·라운드 여유가 있으면 같은 키로 재개할 수 있어요.
- 2026-11-26 병렬 실행: 후보·본문·품질 요청은 카테고리별로 겹쳐 실행하지만 의미 중복 검사부터 예약 저장까지는 asyncio 잠금으로 직렬화해 다른 작업의 reserved 지식도 검사해요. 동기 DB 작업과 metrics 갱신은 단일 이벤트 루프에서 await 없이 끝내요. 호출 횟수는 요청 시작 전에 예약하고 실패 진단에는 해당 호출 번호를 기록해요. 한도·잠금 실패나 취소 시 모든 자식 작업을 회수한 뒤 외부 DB 쓰기 잠금을 해제하고, 취소된 예약은 본문 재시도 기회를 보존해요. 영어·한국어 run은 순차 실행해요.
- 2026-11-26 후보 분리: 후보 strict 스키마는 요청한 유형·언어·relation과 관련 필드만 허용해요. 후보 이력에는 같은 언어의 모든 유형·상태 identity만 전달하고 ID·요약은 제외해요. 최종 의미 중복 검사는 ID·identity·요약 전체를 사용해 범위를 줄이지 않아요. 스키마는 API 옵션으로 전달하고 프롬프트에는 중복 삽입하지 않아요. 카테고리 분리로 호출 수가 늘 수 있으므로 전체 입력 토큰 감소를 보장하지는 않아요.
- 2026-11-26 생성 진단([OpenRouter 명세](https://openrouter.ai/docs/guides/features/structured-outputs), [Ollama 호환 API](https://docs.ollama.com/api/openai-compatibility)): 모든 스낵 LLM 단계는 strict JSON Schema를 요청하고 OpenRouter는 `require_parameters=true`로 지원 endpoint만 사용해요. 미지원 시 일반 텍스트로 폴백하지 않아요. `metrics.failures`에 최근 20건의 schema·call·code·finish_reason·HTTP status_code 및 최대 10개 검증 오류(type·loc·허용된 도메인 reason)를 저장하고 CLI JSON으로 출력해요. 원문·입력값·거절 사유 원문·provider 오류 본문은 저장하지 않아요. `llm_length`는 출력 잘림, `llm_refusal`은 거절, `schema_validation`은 JSON/필드/도메인 검증 실패예요. 실제 reported_tokens는 관측용이에요.
- stdout JSON에서 언어별 상태·발행 수·중복/불확실 판정 수·호출/토큰 사용량·오류 코드를 확인해요. `partial`/`failed`는 exit 1, 실행 중 잠금 충돌은 `skipped`예요. 로그 회전과 실패 알림은 서버 운영 도구에서 설정해요.
- `history_budget_exceeded`는 이력을 자르지 않고 중단해요. 모델 컨텍스트·비용을 검토해 상한을 조정하거나 후속 검색 기반 설계를 적용해요.
- 잘못된 발행은 PATCH로 보관해요. archived identity는 재생성하지 않으며 오프라인 캐시를 즉시 회수하지는 못해요. 수동 POST의 검증 실패도 identity를 보관하므로 같은 지식을 다시 등록할 수 없어요.
- 아래 v1 복구는 여섯 유형 확장 이전 데이터에만 해당해요. 새 유형·대상 run이 있으면 먼저 위 확장 복구 절차를 따라요. v1 롤백은 생성 작업을 중지하고 API를 정지한 뒤 **새 이미지로** `alembic downgrade 20260906_0002`를 실행하고 v1 이미지를 복원해요. downgrade도 모든 v2 스낵·생성 이력을 삭제하며 예전 스낵은 복원하지 않아요. 필요하면 사전 백업을 별도로 복원해요.

v1 구버전 앱은 정상 온라인 조회 후 스낵이 숨겨지고, 새 앱은 언어별 v2 캐시를 사용해요. 구버전 앱의 이미 저장된 오프라인 카드는 원격 삭제할 수 없어요.

### 테스트용 바구니 리셋

2026-09-19 v1: `POST /api/v2/language-snacks/basket-reset/`은 운영자만 사용하는 테스트·지원용 리셋이에요. 사용자 진행은 기기에 있고 서버에는 최신 리셋 ID만 저장해요.

1. 신규 revision `20260919_0001`을 `uv run alembic upgrade head`로 적용하고 변경된 API·앱을 배포해요. 이 revision은 `language_snack_basket_resets` 테이블만 추가하며 기존 사용자·스낵은 삭제하지 않아요. 아직 v2 이전 DB라면 먼저 적용되는 `20260912_0001`의 데이터 삭제 경고도 확인해야 해요.
2. Swagger에서 대상 사용자의 Bearer로 `GET /api/auth/me`를 호출해 사용자 `id`를 확인해요.
3. `POST /api/v2/language-snacks/basket-reset/`의 `X-Operations-Key`에 서버 `LANGUAGE_SNACKS_OPERATIONS_KEY`를 입력하고 아래 body를 보내요. `content_language`는 영어 학습 `en`, 한국어 학습 `ko`예요.

```json
{
  "user_id": "대상 사용자의 UUID",
  "content_language": "en"
}
```

4. 200 응답의 `reset_id`를 확인하고 앱을 백그라운드로 보냈다가 Home으로 복귀해요. 앱 시작·Home 재진입에도 확인하며 카테고리별 콘텐츠를 다시 조회·추첨한 뒤 바구니에 토마토 3개가 복원돼요. 신규 앱의 category_cycle 조회를 지원하는 API를 먼저 배포해요. 팝업·애니메이션 중이라면 종료 후 적용돼요.

GET은 일반 Bearer로 조회하며 운영 키를 앱에 넣지 않아요. 다른 기기는 각자 다음 조회 성공 때 반영돼요. 오프라인·구 앱에서는 즉시 반영되지 않으며, POST 성공 자체가 앱 리셋 완료를 뜻하지는 않아요. 테스트를 다시 시작하려면 POST를 다시 호출해요. 리셋 ID는 자정 이후에도 로컬에 유지되므로 같은 요청이 다음 날 소비를 초기화하지 않아요. DB 리셋 기록만 롤백할 때는 API 중지 후 `alembic downgrade 20260912_0001`로 새 테이블만 제거할 수 있어요.

### 계정별 무제한 스낵 반복

`20261113_0001` 마이그레이션은 `profiles.snack_unlimited_replay_enabled`를 `false` 기본값으로 추가해요. 운영 DB에 동일한 컬럼을 먼저 수동 추가한 경우에는 컬럼을 다시 만들지 않고 revision만 적용해요. 변경된 API와 Flutter 앱을 배포한 뒤, 백엔드 `DATABASE_URL`이 연결된 DB에서 대상 `profiles.id`만 활성화해요.

```sql
UPDATE public.profiles
SET snack_unlimited_replay_enabled = true
WHERE id = '대상 사용자 UUID'
RETURNING id, snack_unlimited_replay_enabled;
```

결과가 0행이면 대상 ID 또는 DB 연결을 확인해요. 권한을 회수할 때는 `false`로 변경해요. 앱 Home 진입·복귀·홈 당겨서 새로고침의 다음 성공 조회부터 권한이 반영되며, 12번째 팝업을 닫으면 카테고리별 콘텐츠를 다시 조회·추첨한 새 묶음이 시작돼요. iOS 홈 화면 위젯도 앱이 마지막으로 확인한 권한을 사용해 공유 후보에서 무제한 재추첨해요. 앱이 다시 서버를 조회하기 전까지는 기존 권한이 적용돼요.

`20261113_0001`을 되돌리면 수동으로 먼저 추가한 경우를 포함해 해당 컬럼과 권한 값이 삭제되므로, 롤백 전 권한 설정을 별도로 보관해요.

## 주간 대화 추천 운영

`20261003_0001` migration 적용 뒤 `backend/`에서 수동 CLI를 실행해요. 이 버전은 cron·상시 worker·자동 알림을 설치하지 않아요. 새 묶음은 운영자가 실행한 경우에만 발행돼요.

```bash
cd backend
uv run alembic upgrade head
uv run python -m scripts.generate_weekly_topics --pair all
```

Docker Compose로 배포한 서버에서는 저장소 루트에서 `docker compose exec api python -m scripts.generate_weekly_topics --pair all`을 실행해요. API 배포와 DB migration만으로는 첫 주제가 생성되지 않아요.

`--pair ko-en|en-ko|all`로 대상 언어쌍을 고르고 `--week-start YYYY-MM-DD`로 슬롯을 지정할 수 있어요. 이 날짜는 월요일이어야 하며 미래 슬롯은 발행하지 않아요. 기본 슬롯은 서울 시간 월요일 05:00부터 시작해요. 실행하면 LLM 사용량이 발생해요. JSON stdout의 각 언어쌍 `published`/`existing`/`republished`/`failed`와 개수를 확인해요. 각 언어쌍당 모국어 주제와 학습 언어 첫 질문 8쌍을 요청하고 최소 6쌍이 검사를 통과해야 발행해요. 기본 재실행은 기존 묶음을 유지해요.

`20261130_0001` 이후 신규 발행은 승인된 각 주제의 요약·방향 3개·방향별 질문과 번역 3개를 추가 생성해 검증·안전성 심사를 마친 뒤 저장해요. 하나라도 실패하면 해당 언어쌍 묶음을 발행하지 않아요. 추가 실패 코드는 `invalid_prepared_directions`, `preparation_failed`, `unsafe_prepared_directions`, `preparation_review_failed`예요. 기존 주제의 준비 데이터는 이번 발행 명령이 채우지 않으며, 이를 위해 `--republish`를 실행하면 기존 문구와 첫 질문까지 교체돼요.

기존 발행 주제의 준비 카드는 새 마이그레이션 적용 후 별도 명령으로 채워요. 먼저 `--dry-run`으로 언어쌍별 대상을 확인하고, 실제 실행 후 다시 `--dry-run`을 실행해 남은 항목을 확인해요. 모든 주차의 보관되지 않은 미준비 주제를 처리하며, 주제 문구·ID는 유지하고 첫 질문을 카드의 첫 질문으로 교체해요. 항목별로 생성·검증·안전성 심사 후 저장하므로 일부 실패해도 성공한 항목은 남아요. 같은 명령을 다시 실행하면 실패하거나 새로 누락된 항목만 처리해요. `--limit N`은 언어쌍당 최대 N개를 처리해요. 결과에는 원문·DB 오류·비밀 설정을 출력하지 않아요.

```bash
uv run python -m scripts.backfill_weekly_topic_preparations --pair all --dry-run
uv run python -m scripts.backfill_weekly_topic_preparations --pair all
uv run python -m scripts.backfill_weekly_topic_preparations --pair all --dry-run
```

재발행은 후보 12쌍에서 최대 8쌍을 선별해요. 실패 결과의 `error`는 `invalid_generated_json`, `not_enough_valid_topics`, `not_enough_fresh_topics`, `invalid_safety_review`, `not_enough_approved_topics`, `not_enough_topics_to_preserve_ids`, `generation_failed`, `publication_failed` 중 하나예요. `valid_count`, `approved_count`, `required_count`는 해당 단계에서 확인된 개수예요. CLI는 원문이나 DB 오류 세부 정보를 출력하지 않아요. 한 언어쌍만 실패했다면 성공한 쌍을 다시 생성할 필요 없이 `--pair ko-en --republish`처럼 실패한 쌍만 재실행해요.

기존 주차를 새 주제·첫 질문으로 교체하려면 migration과 새 API 배포 후 `uv run python -m scripts.generate_weekly_topics --pair all --republish`를 실행해요. Docker에서는 `docker compose exec api python -m scripts.generate_weekly_topics --pair all --republish`를 사용해요. 모든 후보를 검증한 다음 활성 주제의 ID를 유지하며 문구와 질문을 한 트랜잭션에서 교체해요. 기존 활성 주제 수보다 검증된 후보가 적으면 기존 발행을 유지하고 실패로 종료해요. 보관된 주제와 완료된 대화·시작 예약은 보존해요. `--pair all`은 언어쌍별로 순서대로 실행되므로 한쪽만 성공할 수 있어요. migration 후 재발행 전의 구형 주제는 첫 질문이 없어 새 대화를 시작할 수 없으므로, 배포 작업 중 재발행을 완료하고 목록·시작 동작을 확인해요.

목록 API는 주차와 관계없이 전체 발행 주제 중 시작 가능한 항목을 최대 8개 무작위 반환해요. 생성 실패나 미실행 시에도 기존 발행 주제 전체가 추출 대상이에요. 처음부터 발행 기록이 없으면 홈의 추천 영역이 숨겨져요. 문제 주제를 발견하면 아래 명령으로 보관해요. 보관 후 새 목록에서 빠지고 기존 앱 캐시의 해당 ID도 대화 시작 시 서버가 거절해요.

관리자 웹 `/admin/topics`에서도 주제 문구·준비 카드 또는 구형 첫 질문을 수정하고 `보관`을 누를 수 있어요. 주제 문구를 바꾸면 준비 카드도 함께 수정해야 해요. 방향별 제목·설명·질문·번역은 개별 입력란에서 수정해요. 카드 구조·언어는 서버가 검증하지만 의미·안전성 LLM 심사는 다시 실행하지 않으므로 저장 전 내용을 검토해요. 다른 작업이 먼저 바꾼 항목은 409로 거절하며 목록을 새로 불러와야 해요.

```bash
uv run python -m scripts.archive_weekly_topic TOPIC_UUID
```

백업·복구에서는 API와 생성 CLI를 중지하고 `weekly_topic_batches`, `weekly_topics`, `suggested_starts`를 함께 다뤄요. `alembic downgrade 20261001_0001`은 이 세 테이블과 발행·멱등성 이력을 삭제하므로 운영 데이터 롤백에는 사전 DB 백업을 사용해요. 실제 LLM 출력은 자동 검사 후에도 의미·어조 오류가 남을 수 있으므로 첫 발행 표본을 확인해요.

## 변경 기록

- 2026-12-29 · 사용자 채팅 열람과 열람 기록 조회 절차를 추가했어요.

- 2026-12-01: 관리자 웹에서 추천 주제와 스낵의 수정·보관 절차를 추가했어요.

- 2026-11-27: 추천 목록 v2를 전체 발행 주제의 최대 8개 무작위 추출로 변경했어요. 주차는 발행 관리에만 사용해요.

- 2026-11-25: 상품명을 대화창 슬롯·대화권으로 통일하고 삭제 기록·구독 테이블 이관·잔액별 이용 제한 설명을 현행 정책에 맞췄어요.

- 2026-11-25: 소비성 원장 전환·HMAC 키 운영과 Apple Sandbox 수동 검증 체크리스트를 추가했어요.

- 2026-11-23: 익명 게스트 활성화·회원 전환·누적 5회 제한과 30일 미활동 정리 작업을 추가했어요.
- 2026-11-15: 관리자 웹을 공유 코드 단독 로그인으로 바꾸고 세션·마이그레이션 절차를 갱신했어요.
- 2026-11-15: 관리자 계정 지정과 수동 구독 권한의 부여·예약 철회·즉시 철회 절차를 추가했어요.
- 2026-11-13: 홈 당겨서 새로고침도 계정별 무제한 스낵 반복 권한을 재조회하도록 안내를 갱신했어요.
- 2026-11-13: 계정별 무제한 스낵 반복 권한의 마이그레이션·부여·회수 절차를 추가했어요.
- 2026-10-31: TestFlight IPA 내보내기의 타깃별 프로파일·인증서 지문 지정과 시스템 `rsync` 우선 사용 절차를 추가했어요.
- 2026-10-31: iOS 앱·위젯의 App Group 및 TestFlight 수동 서명 갱신 절차를 추가했어요.
- 2026-10-05: API Uvicorn worker를 2개로 설정하고 전체 Compose 중단 없이 API만 재생성하는 절차를 명시했어요.
- 2026-10-04: 재발행 후보를 12쌍으로 늘리고 실패 코드·검증 개수를 CLI 결과에 추가했어요.
- 2026-10-04: 주간 주제 첫 질문 생성과 `--republish` 재발행 절차를 추가했어요.
- 2026-10-03: 수동 주간 대화 추천 발행·보관·마지막 묶음 복구 절차를 추가했어요.
- 2026-10-01: 기본 비활성화 대화 권한 설정, 기존 슬롯 스냅샷 CLI와 향후 활성화·롤백 절차를 추가했어요.
- 2026-09-19: 바구니 리셋 API·추가 테이블 마이그레이션·앱 복귀 확인·구버전/오프라인 제한을 추가했어요.

- 2026-09-13: README의 Swagger·스낵 배포/복구 절차를 이관하고 Docker의 DB·포트·초기 nginx 전제를 명시했어요.


### 개인정보 안내·AI 처리 선택 배포 (2026-11-26)

새 모바일 배포 전에 서버 migration `20261126_0001`을 적용해 `user_consents.consent_kind`에 `privacy_notice`를 허용해요. 기존 동의 행은 변경하지 않아요. 새 앱은 공개 고지 조회와 버전이 명시된 선택 API를 사용하며, 구버전 앱의 본문 없는 동의 요청도 계속 지원해요. migration을 되돌리면 새 안내 확인 행만 제거하고 기존 명시 동의는 보존해요. 처리방침 안내 버전 변경은 AI 동의를 무효화하지 않으며 AI 처리 조건을 바꿀 때는 `AI_DATA_PROCESSING_VERSION`을 갱신해요.


### 미확인 답변 배포 (2026-11-26)

2026-12-05 배지 v4: 신규 DB migration 없이 `read_at`이 null인 AI 답변만 집계해요. 백엔드와 모바일 문구를 함께 반영하고, 이미 읽은 대화는 답장 여부와 무관하게 배지가 해제되는지 확인해요.

`20261126_0002`는 `messages.read_at`과 `(conversation_id, role, read_at)` 인덱스를 추가하고 기존 assistant의 읽음 시각을 생성 시각으로 채워요. 배포 전 대상 DB·백업·assistant 행 수를 확인하고 백필 UPDATE와 인덱스 생성 시간을 감안해요. 서버 migration 적용 후 앱을 배포해요. downgrade는 읽음 시각과 인덱스만 제거하며 메시지는 삭제하지 않아요.

iOS 16 이상 실기기에서 권한 허용·거부·설정 해제, 회원/게스트 전환, 미확인 답변 2개 이상·1개·읽음 저장 후 0을 검증해요. 앱 종료 중 갱신은 지원하지 않아요. 자동 검증과 남은 실기기·대화 지연 검증은 [배지 계약](../.agent/_contracts/IOS_UNREAD_BADGE.md)에 기록해요.


읽음 migration 직후, 새 트래픽을 열기 전에 다음 조회의 `unread`가 0인지 확인해요. 배포 후 생성된 AI 답변은 정상적으로 null을 가지므로 트래픽 시작 후에는 0이 아닐 수 있어요.

```sql
SELECT role, COUNT(*) AS total,
       SUM(CASE WHEN read_at IS NULL THEN 1 ELSE 0 END) AS unread
FROM messages
GROUP BY role;
```

되돌릴 때는 앱·서버의 읽음 API 사용을 중지하고 이전 서버 버전으로 전환한 다음 `alembic downgrade 20261126_0001`을 수행해요. 되돌림은 읽음 기록을 잃지만 대화·메시지 본문은 유지해요. 다시 올리면 그때 존재하는 답변을 모두 읽음으로 이관해요.


수동 출시 검증은 사용자가 수행하고 [배지 계약의 검증 표](../.agent/_contracts/IOS_UNREAD_BADGE.md#남은-출시-검증)에 결과를 기록해요.

- 실기기: 회원 홈에서 안내·닉네임을 마친 뒤 배지를 선택해요. 허용·거부·건너뛰기·프로필 재선택·시스템 설정 해제를 확인하고, 미확인 답변이 여러 개면 아이콘에 합계가 표시되고 각 대화에서 답변을 확인하면 답장 없이 감소해 0이 되는지 확인해요. 앱 복귀·재로그인·계정 전환에서도 이전 계정 배지가 남지 않아야 해요. 게스트에는 선택·설정이 없어야 해요.
- 지연: 같은 기기·네트워크·서버·모델·입력 조건에서 변경 전후를 반복 측정해요. 기존 latency 로그의 `first_text_frame`과 첫 음성 재생 시점을 같은 기준으로 비교하고, 읽음·미확인 API 또는 native 호출을 늦추거나 실패시켜도 답변 공개·재생·다음 전송이 기다리지 않는지 확인해요. 실행 횟수와 각 측정값을 남기고 증가가 반복되면 원인을 확인해요.
- DB: 위 migration 절차를 직접 수행하고 적용 revision과 기존 assistant 이관 결과를 기록해요. 적용 후 새 답변은 미확인, 해당 답변을 UI에 공개한 뒤에는 읽음으로 바뀌는지도 확인해요.

## Android 결제 운영 준비 — v1, 2026-12-02

`20261202_0001`은 기존 Apple 지급에 `provider=apple` 기본값을 추가하고 Google 계정 매핑·소비 작업·환불 cursor를 만들어요. 먼저 격리 DB에서 `uv run alembic upgrade head`를 검증해요. Google 데이터가 생긴 뒤 downgrade는 거부해요. 앱은 먼저 서버 잔액을 확정하고 서버가 consume하므로 기존 Apple 클라이언트는 그대로 동작해요.

1. Play Console에 동일한 다섯 일회성 상품을 등록하고 Android Publisher 서비스 계정에 앱 구매 조회·소비 권한을 부여해요. Compose로 api를 생성하기 전에 서버의 `/etc/curitalk/secrets/google-play.json`에 서비스 계정 JSON을 보관해요. 다른 서버 경로를 사용하면 Compose 프로젝트의 `.env`에서 `GOOGLE_PLAY_KEY_HOST_FILE`을 지정해요. api 컨테이너는 이 파일을 `/run/secrets/google-play.json`으로 읽기 전용 마운트해요.
2. RTDN Pub/Sub push 주소는 `/api/billing/google/notifications/`예요. push OIDC 서비스 계정·audience를 ENVIRONMENT 문서와 맞추고 미인증 요청 401, 일시 실패 503 재전송을 확인해요.
3. `backend/`에서 `uv run python -m scripts.reconcile_google_play_purchases`를 실행해요. 배포 후 서버 scheduler에서 5분마다 실행하고 종료 코드 1·pending_failures 증가를 경보로 연결해요. 이 작업은 실제 Google API와 운영 DB를 사용하므로 로컬 테스트 단계에서는 실행하지 않아요. 컨테이너에서는 자격 증명을 마운트한 api에 `docker compose exec -T api python -m scripts.reconcile_google_play_purchases`를 사용할 수 있어요.
4. 소비 재시도는 최대 1시간 간격으로 늘어나며 암호화 토큰을 완료까지 보존해요. Voided Purchases는 최대 최근 30일, 마지막 성공 시각에서 1시간 겹쳐 조회하고 모든 페이지를 마친 뒤에만 cursor를 전진해요. 30일 이상 장애가 지속되면 Console 환불 기록과 수동 대조가 필요해요.
5. `google_purchase_jobs WHERE status='pending'`의 수·최초/최종 처리 시각·attempts, `billing_cursors`의 `google-voided` 시각을 모니터링해요. 토큰 원문은 조회 결과나 로그에 출력하지 않아요. 소비 응답 유실·앱 종료·중복 RTDN·선행 환불·삭제 후 알림을 내부 테스트에서 확인해요.

Android 로그인은 Google과 게스트만 제공해요. Apple 로그인은 iOS 전용이며 Android용 Services ID·Apple 콜백·App Link 설정은 필요하지 않아요.

2026-12-02 현재 업로드 키·운영 공개 설정·콘솔 설정이 제공되지 않았으므로 서명 AAB·내부 트랙 구매·실제 Google 로그인·Pixel/Samsung launcher 검증은 실행하지 않았어요. 로컬 코드·테스트 결과만 출시 완료로 해석하지 않아요.


## Android 릴리스 빌드

2026-12-02 v1: application ID는 `com.morethanhuman.curitalk`, 최소 SDK는 24예요. compile/target SDK와 NDK는 설치한 Flutter SDK의 기본값을 사용해요. 현재 로컬 Flutter 설정은 compile/target 36, NDK 28.2.13676358이며 빌드 결과와 함께 확인해야 해요. Gradle 9.1.0·AGP 9.0.1·Java 17을 사용해요.

1. Android SDK/JDK를 준비하고 `flutter doctor -v`로 경로를 확인해요. SDK가 기본 위치에 없으면 `ANDROID_HOME`을 지정해요.
2. `mobile/android/key.properties.example`을 `key.properties`로 복사하고 실제 업로드 키 경로·alias·비밀번호를 로컬에서 입력해요. 상대 `storeFile` 경로는 `mobile/android/` 기준이에요. 업로드 키와 Play App Signing 인증서는 별개이며 파일·비밀번호를 저장소에 넣지 않아요.
3. 무시되는 `mobile/.env.android.prod.json`에 `API_BASE_URL`, `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY`, `GOOGLE_SERVER_CLIENT_ID`를 넣어요. API·Supabase 주소는 HTTPS로 명시해요. Android 이용약관 링크를 표시할 때만 `TERMS_OF_USE_URL`에 공개 HTTPS 주소를 지정해요. `TERMS_OF_USE_URL`에 기본 Apple EULA를 사용할 수 없어요. 개인정보 주소는 실제 배포 주소를 확인하고 필요하면 `PRIVACY_POLICY_URL`·`PRIVACY_POLICY_URL_EN`도 지정해요.
4. `mobile/`에서 아래 명령을 실행해요. 버전번호는 Play에 올린 이전 값보다 커야 해요.

```bash
bash scripts/build_android_bundle.sh 1.0.0 1 .env.android.prod.json
```

결과는 `mobile/build/app/outputs/bundle/release/app-release.aab`예요. 서명·필수 설정 누락은 Gradle에서 실패하며 debug 키로 대체하지 않아요. 이 스크립트는 업로드·공개 배포를 실행하지 않아요. macOS/Linux용 Bash 스크립트이며 Windows에서는 같은 Gradle 검증을 거치는 `flutter build appbundle --release --build-name=... --build-number=... --dart-define-from-file=...`를 사용해요.

앱의 INTERNET·마이크 권한은 main manifest가 소유해요. HTTP는 debug에서만 허용하고 release/profile은 HTTPS만 사용해요. 백업과 기기 이전은 암호화 저장소·로컬 스낵 진행을 포함해 제외해요. 새 기기에서는 재로그인으로 서버 기록을 복구하며 일일 스낵 진행은 이전하지 않아요.

출시 전에는 AAB 서명·merged manifest·실효 SDK·네이티브 라이브러리 호환, Play 내부 트랙 설치·Google 인증서 설정, 개인정보처리방침 URL과 설정한 경우 이용약관 URL, Pixel/Samsung에서 아이콘·시작 화면·키보드·뒤로가기·권한·음성 중단을 확인해요. Play 결제·Glance 위젯 코드는 포함돼 있지만 외부 설정·실제 구매·Google 로그인·launcher 검증 전에는 공개 출시하지 않아요. [Flutter 배포 안내](https://docs.flutter.dev/deployment/android)와 [Android 백업 정책](https://developer.android.com/identity/data/autobackup)을 기준으로 재확인해요.



### Android 통합 v1.1 — 2026-12-06

새 Play 슬롯 +1/+3개 구매는 대화권 10/30회를 포함해요. 기존 지급에는 소급하지 않아요. 내부 테스트에서 최초 지급·동일 token 재검증·소비 실패 재시도·환불 후 미사용 동봉 대화권 회수를 확인해요. 앱 업데이트 전 서버 지급 로직을 먼저 배포해 상점 안내와 실제 지급을 맞춰요.

대화 목록 위젯은 `tomatalk://app/widget`으로 앱을 열고 기존 스낵 위젯과 별도로 추가해요. Pixel/Samsung에서 로그인·언어 전환·읽음 표시·다중 위젯 페이지·cold/warm 진입을 검증해요. 앱 종료 중 위젯이 서버를 조회하지 않으므로 최신화는 다음 앱 실행·복귀 이후에 일어나요. 세부 계약은 [Android 대화 위젯](../.agent/_contracts/ANDROID_CONVERSATION_WIDGET.md)을 참고해요.


2026-12-06 로컬 검증: `flutter analyze --no-pub` 오류 없음, `flutter test --no-pub` 536개 통과, `pytest -q` 584개 통과·11개 skip, Gradle `:app:testDebugUnitTest` 13개 통과와 `:app:assembleDebug` 성공, `flutter build ios --simulator --debug --no-pub` 성공을 확인했어요. Android SDK는 임시 `/tmp/tomatalk-android-sdk`(API 36·NDK 28.2.13676358), Java는 Homebrew OpenJDK 17을 사용했어요. 임시 SDK가 정리되면 다음 빌드 전에 재설치하거나 유지되는 SDK 경로로 변경해요. 실제 스토어 호출·운영 DB migration·서명 AAB 배포·launcher 실기기 검증은 이번 작업에서 실행하지 않았어요.
