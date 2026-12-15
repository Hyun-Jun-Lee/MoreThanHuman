# tomatalk 인스타그램 캐러셀 시안

버전: v3 · 2026-12-14 · 브랜치: `marketing/sns`

6장 소개 캐러셀 중 1·3·4·5장 시안이에요. PNG는 1080×1350px이에요.

| 장 | 내용 | PNG |
|---|---|---|
| 1 | 관심사 중심 표지 | [1장](exports/slide-01.png) |
| 3 | 원하는 주제 직접 입력 | [3장](exports/slide-03.png) |
| 4 | 대화 방향과 첫 질문 선택 | [4장](exports/slide-04.png) |
| 5 | 실제 AI 대화와 문법 피드백 | [5장](exports/slide-05.png) |

- [편집 가능한 HTML 원본](index.html) · [공통 스타일](styles.css) · [PNG 내보내기](export.py)
- [기존 4장 컨셉 시안](exports/slide-04-concept.png): 실제 캡처로 교체하기 전의 예시 UI를 비교용으로 보관했어요.
- 기준: [앱 디자인 시스템](../../../../../docs/design/DESIGN_SYSTEM.md), [실제 색상 토큰](../../../../../mobile/lib/app/theme/tokens/app_palette.dart)

## 실제 화면 캡처

2026-12-14, iPhone 17 Pro / iOS 26.5 Simulator에서 현재 Flutter 코드를 debug 빌드하고 기존 `.env.prod.ios.json`의 공개 설정으로 실행했어요. API 주소는 `https://api.curitalk.app/api/`예요. 사용자 승인 후 AI 처리 동의를 진행했으며 음성 녹음은 사용하지 않았어요.

화면은 `xcrun simctl io booted screenshot`으로 저장한 1206×2622 원본이에요. 이미지 안의 텍스트나 응답은 수정하지 않았어요. 캐러셀에서는 CSS로 영역을 잘라 확대하고, 설명 문구를 이미지 밖에 배치했어요.

| 원본 | 사용 영역 |
|---|---|
| [주제 입력](captures/03-topic-input.png) | 직접 입력 버튼, 입력값, 대화하기 버튼 |
| [주제 준비](captures/04-topic-prep.png) | 서버가 생성한 방향 선택 칩과 선택된 첫 질문·한국어 번역 |
| [대화](captures/05-conversation.png) | 사용자 메시지와 AI 답변의 앞 두 문단 |
| [문법 피드백](captures/05-grammar-feedback.png) | 교정 결과의 첫 문장 |

캡처용 주제는 `My favorite band`예요. 실제 첫 질문은 `What was the first song by this band that made you fall in love with their music?`이며, 사용자 예시 답변은 `I first hear Yellow last year. Their music makes me happy.`예요. 서버가 `hear`를 `heard`로 교정했고, AI는 Coldplay 음악에 관한 답변을 생성했어요.

5장은 원래 앱 화면에서 문법 피드백을 펼친 상태와 접은 상태를 각각 캡처해 편집했어요. 원문 전체와 긴 AI 답변·교정 이유는 원본에서 확인할 수 있으며, 캐러셀에는 ‘실제 대화·피드백 일부’라고 표시했어요. 개인 대화나 고객 후기가 아닌 캡처용 예시 대화예요.

## 보기와 내보내기

HTML 파일을 브라우저에서 직접 열면 모든 장을 볼 수 있어요. `?slide=01`, `?slide=03`, `?slide=04`, `?slide=05`로 한 장씩 표시할 수 있어요. 로컬 서버가 필요하면 저장소 루트에서 `python3 -m http.server 4174`를 실행한 뒤 `/marketing/sns/intro-carousel/index.html`을 열어요.

macOS에 설치된 Chrome으로 다시 내보내려면 저장소 루트에서 실행해요.

```bash
python3 marketing/sns/archive/feature-carousels/freechat-topic-demo/export.py 01 03 04 05
```

서체·로고·토마토는 저장소의 기존 에셋을 `assets/`에 복사해 함께 보관했어요. 폰트 라이선스도 포함되어 있어 이 폴더만 옮겨도 HTML을 열 수 있어요. 원본 HTML의 문구와 CSS를 수정한 뒤 필요한 장 번호만 지정해 내보내면 돼요. 다른 위치의 Chrome은 `--chrome`으로 지정할 수 있어요.

## 변경 이력

- v3 (2026-12-14): 모든 제작물과 필요한 에셋을 `marketing/sns/archive/feature-carousels/freechat-topic-demo/`에 모아 독립적으로 열 수 있게 정리했어요.

- v2 (2026-12-14): 시뮬레이터 실제 화면으로 3·5장을 추가하고 4장을 교체했어요. 원본 캡처와 재현 가능한 PNG 내보내기 스크립트를 보관했어요.
- v1 (2026-12-14): 승인된 6장 기획에서 1·4장을 제작했어요.
