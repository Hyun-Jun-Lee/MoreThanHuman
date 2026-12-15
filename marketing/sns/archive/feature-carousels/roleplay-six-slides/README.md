# tomatalk Role Playing 캐러셀

버전: v1 · 2026-12-14 · 브랜치: `marketing/sns`

표지 문구는 **“괜찮아요”라고 했지만, 사실 아니었어요...**예요. 선택한 세 상황은 잘못 나온 커피, 공연 시작 전 옆자리 팬에게 말 걸기, 외국인 친구의 초대에 다른 날 제안하기예요.

## 결과물

- [6장 미리보기 이미지](exports/overview.png) · [미리보기 HTML](overview.html)
- [편집 원본](index.html) · [스타일](styles.css) · [내보내기 스크립트](export.py)
- [게시글 캡션](caption.md)

| 장 | 내용 | PNG |
|---|---|---|
| 1 | 확정된 표지 문구와 잘못 나온 커피 | [1장](exports/slide-01.png) |
| 2 | 사용자가 선택한 세 상황 | [2장](exports/slide-02.png) |
| 3 | 커피 상황 직접 입력과 역할극 시작 | [3장](exports/slide-03.png) |
| 4 | 상황에 맞는 자연스러운 요청과 응답 | [4장](exports/slide-04.png) |
| 5 | 공연장·친구의 초대 상황으로 확장 | [5장](exports/slide-05.png) |
| 6 | 내 상황으로 역할극 시작하기 | [6장](exports/slide-06.png) |

장별 PNG는 1080×1350px이에요. 앱의 Freesentation 서체, 기존 워드마크, 흰색 바탕과 크림·연보라·연두색을 사용했어요. 폰트·로고와 라이선스는 `assets/`에 함께 보관해요. 단순 선 아이콘은 HTML 안의 SVG예요.

## 실제 화면 근거

2026-12-14, iOS 26.5의 촬영 전용 iPhone 17 Pro 시뮬레이터에서 현재 앱 빌드를 실행했어요. 기존 공개 운영 API 설정을 사용했으며, 촬영용 새 게스트로 진행했어요. 음성 녹음은 사용하지 않았어요. 촬영 후 새로 만든 가상 기기는 삭제했고, 기존 시뮬레이터와 데이터는 유지했어요.

| 원본 | 확인한 내용 |
|---|---|
| [커피 상황 입력](captures/coffee-setup.png) | 직접 입력하기와 역할극 시작 버튼 |
| [공연장 상황 입력](captures/concert-setup.png) | 공연 시작 전 처음 만난 옆자리 팬 상황을 입력 |
| [친구 초대 상황 입력](captures/invitation-setup.png) | 금요일 저녁 초대에 토요일을 제안하는 상황을 입력 |
| [커피 역할극 대화](captures/coffee-conversation.png) | 실제 사용자 요청과 서버가 생성한 카페 직원 응답 |

원본은 `xcrun simctl io <기기 ID> screenshot <파일>`로 저장한 1206×2622 PNG예요. 캐러셀에서는 CSS로 필요한 영역을 확대·발췌했으며, 캡처 안의 문구나 UI를 합성하거나 수정하지 않았어요. 3·5장은 실제 상황 입력 화면이며, 이 상황들이 기본 프리셋으로 등록되어 있다는 의미는 아니에요. 공연장·친구 초대는 입력 화면만 촬영했고 실제 대화는 커피 상황에서 진행했어요.

### 촬영용 입력

- 커피: `You are a barista. I ordered an iced latte, but got a hot one.`
- 공연: `You are a fan sitting next to me before a concert. We have not met before.`
- 초대: `You are my friend. You invited me to dinner on Friday, but I want to suggest Saturday.`
- 사용자 메시지: `No worries! Could you make it iced, please?`
- 실제 응답: `Of course, I'm really sorry for the mix-up. Let me get that fixed for you right away!`

4장은 AI 자체를 강조하지 않고 짧은 반응과 자연스러운 요청·응답에 집중해요. 제품 근거는 [영어 대화 지침](../../../../../backend/shared/language_prompt_policy.py)의 상황에 맞는 축약형·일상적 표현 사용이에요. ‘현지인 사용 빈도 검증’이나 문법 정확성보다 유창성을 우선한다는 주장은 하지 않아요.

## 수정과 재출력

폴더의 `index.html`을 브라우저에서 직접 열어요. `?slide=01`부터 `?slide=06`까지 한 장씩 표시할 수 있어요. 화면은 출력용 고정 크기이며, 전체 검토는 `overview.html`을 사용해요.

```bash
python3 marketing/sns/archive/feature-carousels/roleplay-six-slides/export.py 01 02 03 04 05 06
```

내보내기는 macOS의 로컬 Chrome을 사용해요. 다른 위치는 `--chrome`으로 지정해요. 원본을 수정하면 PNG를 다시 내보낸 뒤 `overview.html`을 열어 전체 흐름을 검토해요. 미리보기 PNG는 이 HTML을 1084×1020 뷰포트로 캡처한 파일이에요.

## 변경 이력

- v1 (2026-12-14): 확정된 표지·세 상황을 반영해 6장을 제작하고 실제 Role Playing 입력·대화 화면을 촬영했어요.
