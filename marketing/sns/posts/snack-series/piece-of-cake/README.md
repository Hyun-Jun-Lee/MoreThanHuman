# piece of cake — DB 기반 스낵 캐러셀

2026-12-15 프로젝트의 DATABASE_URL로 설정된 DB를 읽기 전용 트랜잭션으로 조회해 제작했어요. DB 데이터는 수정하지 않았어요.

- [전체 미리보기](preview.png)
- [6장 개별 이미지 미리보기](source/preview.html)
- [게시글 캡션](upload/caption.txt)
- [조회한 콘텐츠](source/content.json)
- [사용한 템플릿](../../../templates/snack-carousel/README.md)

## 출처

- 테이블: `language_snacks`
- ID: `024893d1-3b9a-4054-97dd-4d2724d0a2bc`
- 조회 조건: `status=published`, `content_type=idiomatic_expression`, 영어 콘텐츠·한국어 설명
- 표현: **piece of cake**
- 조회일: 2026-12-15 (Asia/Seoul)
- 조회 결과 중 이미 제작한 under the weather를 제외하고 선정했어요.

뜻·쓰임·영어 예문·한국어 번역은 DB 원문을 그대로 사용했어요. literal_meaning은 조회 원본에는 보관하지만 기존 템플릿과 앱의 표시 방식에 맞춰 카드에는 표시하지 않아요. 앱·위젯은 디자인 재현 화면이고 실제 실행 캡처는 아니에요.

PNG 6장은 1080×1420이며 폰트는 제목 EF_제주돌담·본문 Freesentation이에요. 원본 레코드·출력 이미지·캡션에 DB 접속 정보나 인증 키를 포함하지 않아요.

## 다시 생성

저장소 루트에서 실행해요.

```sh
node marketing/sns/templates/snack-carousel/render.mjs \
  --data marketing/sns/posts/snack-series/piece-of-cake/source/content.json \
  --post marketing/sns/posts/snack-series/piece-of-cake \
  --slides-only
```

이 명령은 저장한 조회 결과로 다시 제작하며 DB를 재조회하지 않아요. 전체 미리보기 PNG는 `source/overview.html`을 브라우저에서 캡처한 파일이에요.
