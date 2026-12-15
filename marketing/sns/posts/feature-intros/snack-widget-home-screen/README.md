# 스낵 중심 소개 게시물 — 5장

평소 스낵 피드에서 앱·위젯 이용으로 연결하는 다섯 번째 소개 게시물이에요. 팀원 자료의 라일락·크림 색감을 이어가고, 폰트는 제목 EF_제주돌담·본문 Freesentation을 사용했어요.

- [전체 미리보기](preview.png) · [클릭해서 각 장 보기](source/overview.html)
- [01 표지](upload/01.png): 이 토마토, 홈 화면에 심어보세요.
- [02 피드와 앱 연결](upload/02.png)
- [03 이용 흐름](upload/03.png)
- [04 위젯](upload/04.png)
- [05 프로필 링크 CTA](upload/05.png)
- [게시글 캡션](upload/caption.txt)
- [FreeChat·Role Playing 후속 기획안](../conversation-intro-proposals.md)

## 편집·출처

`source/index.html`, `source/styles.css`가 편집 원본이에요. PNG는 1080×1420, 총 5장이에요. 공통 에셋과 폰트 라이선스는 `../../../templates/snack-carousel/assets/`를 참조하므로 폴더만 이동하려면 에셋 경로도 조정해야 해요.

표현 내용은 기존 DB 기반 게시물의 break the ice, buy / purchase, bank를 사용했어요. 2·3장의 설명은 소개용 요약이며, 4장의 카드 본문은 `source/content.json`에 보관한 break the ice DB 원문이에요. 바구니·토마토는 앱 에셋이고 휴대폰·위젯 화면은 HTML 재구성이에요. 실제 기기 캡처가 아니에요. 4장과 게시글 캡션에 화면 재구성을 표시했어요.

이 게시물은 스낵 피드가 먼저 올라간다는 전제로 제작했어요. 마지막 장의 ‘프로필 링크’ 문구를 사용하려면 게시 시점에 실제 다운로드 안내 링크가 프로필에 연결돼 있어야 해요. 이번 작업은 디자인 제작이며 실제 게시나 프로필 수정은 하지 않았어요.

## PNG 재생성

```sh
python3 marketing/sns/posts/feature-intros/snack-widget-home-screen/source/export.py
```

특정 장은 `01 04`처럼 인자로 지정해요. Google Chrome이 필요해요. `source/overview.html`은 출력 이미지를 참조하고 `preview.png`는 해당 페이지를 별도로 캡처한 검수용 파일이에요.
