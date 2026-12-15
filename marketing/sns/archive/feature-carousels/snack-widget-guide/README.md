# 토마토 스낵 & 위젯 캐러셀

한국인 영어 학습자를 위한 1080×1350 인스타그램 캐러셀 6장이에요. 표지는 확정 문구인 **“토마토를 한입하면, 영어가 나와요.”**를 사용해요.

## 제작물

- [전체 미리보기](exports/overview.png) · [미리보기 HTML](overview.html)
- [01 표지](exports/slide-01.png)
- [02 한입 이용 흐름](exports/slide-02.png)
- [03 표현 속 숨은 뜻](exports/slide-03.png)
- [04 상황에 맞는 말투](exports/slide-04.png)
- [05 홈 화면 위젯](exports/slide-05.png)
- [06 위젯 추가 안내](exports/slide-06.png)
- [편집 원본](index.html) · [스타일](styles.css) · [게시글 캡션](caption.md)

## 화면 출처와 편집

2026-12-14 기존 iPhone 17 Pro 시뮬레이터에 설치된 앱에서 직접 캡처했어요. 별도 가상 기기는 생성하지 않았어요.

- `captures/snack-idiom.png`: under the weather의 뜻·예문·쓰임 전체. 3장에 실제 팝업을 확대 배치했어요.
- `captures/snack-register.png`: depart / leave 비교. 4장에 실제 팝업을 확대 배치했어요.
- `captures/snack-collocation.png`: short break / take a break. 4장 보조 카드에 내용을 발췌했어요.
- `captures/widget-basket.png`: iPhone 홈 화면에 실제로 추가한 큰 위젯. 5장에 전체 화면과 위젯 확대 화면을 사용했어요.
- `captures/app-basket.png`: 캡처 시작 당시 앱 홈 화면의 참고 원본이에요.
- 1·2·6장의 토마토와 바구니는 앱 에셋이에요. 1·2장의 표현 카드는 실제 콘텐츠를 바탕으로 구성한 편집 그래픽이며 앱 화면 캡처는 아니에요.

현재 게스트 계정은 위젯 콘텐츠 읽기가 비활성화되어 있고, 위젯 탭 시 앱이 열려요. 따라서 위젯 안의 콘텐츠가 열린 장면은 촬영하지 않았고 합성하지도 않았어요. 5·6장에는 로그인 조건을 명시했어요. 로그인 계정의 실제 위젯 읽기 동작은 이번 촬영에서 검증하지 못했어요. 해당 기능 설명은 iOS 위젯 계약 및 구현을 기준으로 했어요.

## 다시 내보내기

```sh
python3 marketing/sns/archive/feature-carousels/snack-widget-guide/export.py
```

6장 PNG를 다시 생성해요. 특정 장만 출력하려면 `03 04`처럼 장 번호를 전달해요. `overview.html`은 내보낸 PNG를 참조해요.

폰트·브랜드 파일과 라이선스는 `assets/`에 있어요. 이번 작업은 앱 코드와 로그인 상태를 변경하지 않았고, 촬영에 사용한 큰 위젯은 기존 시뮬레이터 홈 화면에 남아 있어요.
