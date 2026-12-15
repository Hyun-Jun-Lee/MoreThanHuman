# Role Playing 소개 게시물 — 5장

승인된 [소개 기획](../conversation-intro-proposals.md)의 Role Playing 편이에요. 기존 확정 표지와 세 상황을 유지하고, 실제 입력·대화 캡처를 사용해 5장으로 제작했어요.

- [전체 미리보기](preview.png) · [개별 이미지 보기](source/overview.html)
- [01 표지](upload/01.png)
- [02 세 가지 상황](upload/02.png)
- [03 직접 상황 입력](upload/03.png)
- [04 상황에 맞는 말투](upload/04.png)
- [05 시작 안내](upload/05.png)
- [게시글 캡션](upload/caption.txt)

## 원본과 출처

- 편집: `source/index.html`, `source/styles.css`
- PNG: 1080×1420, 5장
- 폰트: Freesentation. 팀원 제목 폰트가 전달되면 교체할 수 있어요.
- 색상: 스낵 소개편과 이어지는 크림 본문·라일락 표지/마무리
- 3장: `../../../archive/feature-carousels/roleplay-six-slides/captures/coffee-setup.png`의 실제 상황 입력과 시작 버튼을 확대했어요.
- 4장: `../../../archive/feature-carousels/roleplay-six-slides/captures/coffee-conversation.png`의 실제 요청과 응답을 확대했어요.
- 상황 3개는 직접 입력한 예시이며 앱 기본 프리셋이라고 설명하지 않아요.
- 공통 폰트·로고·실제 캡처는 기존 `../../../archive/feature-carousels/roleplay-six-slides/` 폴더를 상대 경로로 참조해요.

이번 작업은 기존 캡처를 재사용했고 새 시뮬레이터 대화는 진행하지 않았어요. 마지막 CTA는 프로필에 다운로드 안내 링크가 준비된 뒤 사용하는 문구예요. 실제 게시·계정 수정은 하지 않았어요.

## 다시 출력

```sh
python3 marketing/sns/posts/feature-intros/roleplay-wrong-coffee/source/export.py
```

특정 장만 출력할 때는 `03 04`처럼 번호를 붙여요. `source/overview.html`은 출력 PNG를 참조하고, `preview.png`는 별도 캡처한 검수용 이미지예요.
