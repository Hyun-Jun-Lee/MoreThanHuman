# 스낵 자동 제작 템플릿 v2

팀원 [under the weather 첫 게시물](../../posts/snack-series/under-the-weather/) PNG의 구성과 라일락·크림 배경을 참고한 편집 원본이에요. **영어→한국어 관용 표현** 한 건으로 캐러셀 6장과 10초 무음 세로 광고 영상을 생성해요. 기존 6장·영상 모드는 관용 표현만 지원해요. 새 `--regular` 모드는 관용 표현·단어 조합·말투 비교·동일 발음/단어의 뜻 비교·쓰임 비교를 지원하며 4장 PNG를 생성해요. 지역 표현 유형은 예문이 없는 데이터 구조이므로 이 모드에서 지원하지 않아요.

## 결과물

- [캐러셀·영상 미리보기](exports/preview.html)
- [10초 무음 MP4](../../ads/snack-widget-10s/upload/tomatalk-snack-10s.mp4)
- [캐러셀 전체 미리보기](exports/overview.png)
- [영상 주요 장면](../../ads/snack-widget-10s/storyboard.png)
- [게시글 캡션](exports/caption.txt)
- `exports/slide-01.png`부터 `slide-06.png`: 1080×1420, 팀원 원본 규격 유지
- 영상: 1080×1920, H.264, 30fps, 300프레임, 10초, 오디오 트랙 없음

## 데이터와 원본

- [data/sample.json](data/sample.json): 팀원 자료·기존 앱 캡처에서 확인한 under the weather 예시. 운영 DB에서 새로 조회한 레코드는 아니에요.
- [template.js](template.js): 표지·뜻·예문·앱 화면·위젯·마무리, 시간별 영상 장면
- [styles.css](styles.css): 색상·폰트·크기·간격
- [render.mjs](render.mjs): 로컬 Chrome 렌더링, FFmpeg 인코딩, 캡션·미리보기 생성

DB의 `language_snacks` 레코드와 같은 `content_type`, `content_language`, `explanation_language`, `payload` 구조를 받아요. `payload.expression`, `meaning`, `usage`, `example`은 필수이고 `example_translation`은 선택이에요. DB에서 추출할 때 published 상태의 영어 콘텐츠를 사용하세요. 운영 DB 접속, 주간 콘텐츠 선정, 일정 등록, SNS 게시 연동은 이번 작업에 포함하지 않았어요.

`marketing.discovery_headline`과 `marketing.short_meaning`은 선택적인 광고용 편집 문구예요. sample의 ‘날씨 얘기가 아니었어요’는 해당 표현에만 맞는 카피이므로 다른 콘텐츠에서는 삭제하거나 변경해야 해요. 생략하면 일반적인 제목과 원문의 뜻을 사용해요. 학습 카드와 재현 화면은 원문 payload를 공통으로 사용해요.

## 실행

Node.js 22 이상(WebSocket 내장), Google Chrome, FFmpeg가 필요해요. 별도 npm 설치나 생성형 영상 API는 사용하지 않아요.

```sh
node marketing/sns/templates/snack-carousel/render.mjs
```

게시물 폴더에 바로 출력하려면 `--regular --post 게시물경로`(4장) 또는 `--slides-only --post 게시물경로`(6장)를 사용해요. 이미지와 캡션은 `upload/`, 렌더링 기록과 HTML 미리보기는 `source/`에 저장해요.

다른 DB 레코드 JSON으로 임시 출력을 생성할 때는 게시물마다 별도 출력 폴더를 사용해요.

```sh
node marketing/sns/templates/snack-carousel/render.mjs \
  --data /absolute/path/snack.json \
  --out /absolute/path/output
```

이미지만 만들려면 `--slides-only`를 추가해요. 동일 출력 폴더의 결과물은 덮어쓰므로 게시 이력 관리는 호출하는 작업에서 맡아야 해요. 자격증명은 JSON에 넣지 않아요. `CHROME` 환경변수로 브라우저 경로를 바꿀 수 있어요.

`exports/preview.html`은 실행할 때 자동 갱신돼요. `overview.png`와 `storyboard.png`는 이번 샘플의 검수용 이미지이며, 원본 `overview.html`·`../../ads/snack-widget-10s/source/storyboard.html`을 브라우저에서 캡처해 별도로 갱신해요.

브라우저 편집 미리보기:

```sh
python3 -m http.server 4174 --directory marketing/sns/templates/snack-carousel
```

`http://localhost:4174/?slide=2`로 장을 선택하고 `http://localhost:4174/?video`로 반복 애니메이션을 봐요. HTML은 JSON을 fetch하므로 파일을 더블클릭하지 않고 로컬 서버로 열어요. 출력된 `exports/preview.html`은 더블클릭으로 열 수 있어요.

## 폰트 변경

현재 제목·본문 모두 앱의 Freesentation을 사용해요. 팀원 이미지의 제목 폰트를 추정해 다른 이름으로 표기하지 않았어요. 새 폰트를 `assets/`에 넣고 `styles.css`의 `@font-face`, `--heading-font` 또는 `--body-font`를 변경한 뒤 다시 출력해요. 폰트별 폭이 다르므로 PNG와 영상을 다시 검수해요. Freesentation 라이선스는 assets에 있어요.

## 화면 재구성과 타임라인

앱·위젯은 기존 실제 캡처와 Flutter 카드 구조를 참고한 HTML 재현이에요. 프레임·배경·일부 주변 UI를 단순화했으며 실제 실행 캡처가 아니에요. 관련 장에는 ‘화면 재구성’을 표시하고 위젯은 iOS 17 이상·로그인 조건을 명시했어요. 이번 작업에서는 시뮬레이터를 실행하지 않았어요.

| 구간 | 길이 | 내용 |
|---|---|---|
| 0–2초 | 2초 | 바구니·표지 |
| 2–4초 | 2초 | 온전한 토마토에서 한입 이미지로 전환·흔들림 |
| 4–7초 | 3초 | 표현·뜻 카드 |
| 7–9초 | 2초 | 위젯 재현 화면 |
| 9–10초 | 1초 | 브랜드·CTA |

문자열은 HTML 이스케이프하고 원문 표현에 해당하는 예문 구간만 강조해요. 지원하지 않는 유형과 필수값 누락을 거부하고 본문 영역 넘침을 검사해요. 자동 출력 후 시각 검수는 여전히 필요해요. 매우 긴 콘텐츠는 문구를 임의로 잘라내지 않고 템플릿 조정 대상으로 남겨요.

## 평소 게시물 4장 모드

```sh
node marketing/sns/templates/snack-carousel/render.mjs --regular \
  --data /absolute/path/content.json --out /absolute/path/output
```

`regular.js`가 표지 → 뜻·쓰임 → 예문 → 질문·브랜드를 구성해요. 비교형은 payload.items의 두 항목을 함께 보여줘요. `marketing.closing_question`은 필수, `cover_title`과 `closing_prompt`는 선택이에요. 질문은 DB의 학습 콘텐츠와 분리된 편집 문구예요. 줄바꿈은 JSON 문자열의 `\n`으로 지정해요. 이 모드는 영상 생성을 하지 않아요. 6장 모드와 출력 폴더를 분리해 이전 장 이미지가 남지 않게 해요.

[제작한 평소 게시물 4편](../../posts/snack-series/production-notes/README.md)을 입력 예시로 사용할 수 있어요.
