# 평소 게시물 4편 — 2026-12-15

설정된 DB의 `language_snacks`에서 발행된 영어 콘텐츠·한국어 설명을 읽기 전용 트랜잭션으로 조회했어요. 기존 under the weather와 piece of cake를 제외한 4건을 각각 4장으로 제작했어요. DB는 변경하지 않았어요.

- [전체 16장 미리보기](overview.png) · [클릭해서 개별 장 보기](preview.html)
- [01 break the ice](01-break-the-ice/exports/overview.png) · [캡션](01-break-the-ice/exports/caption.txt)
- [02 make / reach a decision](02-make-reach-decision/exports/overview.png) · [캡션](02-make-reach-decision/exports/caption.txt)
- [03 buy / purchase](03-buy-purchase/exports/overview.png) · [캡션](03-buy-purchase/exports/caption.txt)
- [04 bank](04-bank/exports/overview.png) · [캡션](04-bank/exports/caption.txt)

각 폴더의 `exports/slide-01.png`부터 `slide-04.png`가 업로드용 파일이에요. 1080×1420 PNG 총 16장이며, 구성은 표지 → 뜻·쓰임 → 예문·번역 → 질문·브랜드예요. 앱 사용 안내와 위젯 소개 장은 넣지 않았어요. 폰트는 교체 전 Freesentation이에요.

## 원문과 편집 구분

- `source.json`: DB 조회 원문과 ID·발행일·수정일
- `content.json`: 원문에 SNS용 표지 제목·마무리 질문·참여 안내를 추가한 렌더링 입력
- `manifest.json`: 선택한 4건의 ID·유형·조회일·조회 필터
- DB의 뜻·쓰임·예문·번역은 수정하지 않았어요. Formal/Informal 표시는 한국어로 바꿨어요.
- 새로 작성한 질문과 참여 안내는 `marketing`에 분리해 보관해요.
- 예약 업로드나 SNS 실제 게시는 수행하지 않았어요.

## 다시 만들기

```sh
node marketing/sns/cron_content/template/render.mjs --regular \
  --data marketing/sns/cron_content/regular-batch-2026-12-15/01-break-the-ice/content.json \
  --out marketing/sns/cron_content/regular-batch-2026-12-15/01-break-the-ice/exports
```

나머지 폴더도 같은 방식으로 실행해요. DB 재조회 없이 저장한 JSON으로 생성해요. 4장 모드는 영상 생성을 하지 않아요. 전체 미리보기 PNG는 각 `overview.html` 및 최상위 `preview.html`을 캡처한 검수용 파일이에요.
