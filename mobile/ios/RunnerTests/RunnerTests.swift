import Flutter
import UIKit
import XCTest
@testable import Runner

class RunnerTests: XCTestCase {

  func testConversationWidgetPaginationAndStaleButtons() throws {
    defer { ConversationWidgetStore.activate(nil) }
    let scope = "pagination-test|ko|en"
    ConversationWidgetStore.activate(scope)
    func raw(_ count: Int, topics: Bool = false, revision: String = "v1") throws -> String {
      let items = (0..<count).map { index in
        ["id": String(format: "550e8400-e29b-41d4-a716-%012d", index),
         topics ? "text" : "title": "Item \(index)"]
      }
      let payload: [String: Any] = ["scope": scope, "locale": "ko", "loaded": true,
        "updatedAt": revision, "conversations": topics ? [] : items,
        "topics": topics ? items : [], "topicsLoaded": true]
      return String(data: try JSONSerialization.data(withJSONObject: payload), encoding: .utf8)!
    }
    for count in [0, 1, 2, 3, 4, 7] {
      XCTAssertTrue(ConversationWidgetStore.saveRaw(try raw(count)))
      let value = try XCTUnwrap(ConversationWidgetStore.read())
      XCTAssertEqual(value.pageCount, max(1, (count + 2) / 3))
      XCTAssertEqual(value.visibleConversations.count, min(count, 3))
    }
    XCTAssertTrue(ConversationWidgetStore.movePage(scope: scope, revision: "v1", fromPage: 0, direction: 1))
    XCTAssertEqual(ConversationWidgetStore.read()?.visibleConversations.first?.title, "Item 3")
    XCTAssertFalse(ConversationWidgetStore.movePage(scope: scope, revision: "v1", fromPage: 0, direction: 1))
    XCTAssertTrue(ConversationWidgetStore.movePage(scope: scope, revision: "v1", fromPage: 1, direction: 1))
    XCTAssertEqual(ConversationWidgetStore.read()?.visibleConversations.count, 1)
    XCTAssertFalse(ConversationWidgetStore.movePage(scope: scope, revision: "v1", fromPage: 2, direction: 1))
    XCTAssertTrue(ConversationWidgetStore.saveRaw(try raw(7, revision: "v2")))
    XCTAssertEqual(ConversationWidgetStore.read()?.currentPage, 2)
    XCTAssertFalse(ConversationWidgetStore.movePage(scope: scope, revision: "v1", fromPage: 2, direction: -1))
    XCTAssertFalse(ConversationWidgetStore.movePage(scope: "other", revision: "v2", fromPage: 2, direction: -1))
    XCTAssertTrue(ConversationWidgetStore.movePage(scope: scope, revision: "v2", fromPage: 2, direction: -1))
    XCTAssertTrue(ConversationWidgetStore.saveRaw(try raw(2)))
    XCTAssertEqual(ConversationWidgetStore.read()?.currentPage, 0)
    XCTAssertFalse(ConversationWidgetStore.movePage(scope: scope, revision: "v1", fromPage: 0, direction: -1))
    XCTAssertTrue(ConversationWidgetStore.saveRaw(try raw(3, topics: true)))
    XCTAssertEqual(ConversationWidgetStore.read()?.currentTopic?.text, "Item 0")
    XCTAssertTrue(ConversationWidgetStore.movePage(scope: scope, revision: "v1", fromPage: 0, direction: 1))
    XCTAssertEqual(ConversationWidgetStore.read()?.currentTopic?.text, "Item 1")
    XCTAssertTrue(ConversationWidgetStore.saveRaw(try raw(3, topics: true, revision: "v3")))
    XCTAssertEqual(ConversationWidgetStore.read()?.currentPage, 1)
  }


  func testConversationWidgetScopeRejectsLateAccountWrites() throws {
    defer { ConversationWidgetStore.activate(nil) }
    ConversationWidgetStore.activate("widget-test-a|ko|en")
    let raw = """
      {"scope":"widget-test-a|ko|en","locale":"ko","loaded":true,"updatedAt":"2026-12-04",
       "conversations":[{"id":"550e8400-e29b-41d4-a716-446655440000","title":"대화"}],
       "topic":null,"topicsLoaded":false}
      """
    XCTAssertTrue(ConversationWidgetStore.saveRaw(raw))
    XCTAssertEqual(ConversationWidgetStore.read()?.conversations.count, 1)
    ConversationWidgetStore.activate("widget-test-b|ko|en")
    XCTAssertNil(ConversationWidgetStore.read())
    XCTAssertFalse(ConversationWidgetStore.saveRaw(raw))
    ConversationWidgetStore.activate(nil)
    XCTAssertNil(ConversationWidgetStore.scope)
  }

  func testConversationWidgetUnreadBadgeUpdatesAndLegacySnapshot() throws {
    defer { ConversationWidgetStore.activate(nil) }
    let scope = "widget-badge-test|ko|en"
    ConversationWidgetStore.activate(scope)
    func raw(_ unread: Bool?) throws -> String {
      let items: [[String: Any]] = (0..<4).map { index in
        var item: [String: Any] = [
          "id": String(format: "550e8400-e29b-41d4-a716-%012d", index), "title": "대화"]
        if let unread { item["hasUnreadReply"] = index == 3 && unread }
        return item
      }
      let payload: [String: Any] = ["scope": scope, "locale": "ko", "loaded": true,
        "updatedAt": "v1", "conversations": items, "topicsLoaded": false]
      return String(data: try JSONSerialization.data(withJSONObject: payload), encoding: .utf8)!
    }
    XCTAssertTrue(ConversationWidgetStore.saveRaw(try raw(nil)))
    XCTAssertNil(ConversationWidgetStore.read()?.conversations.first?.hasUnreadReply)
    XCTAssertTrue(ConversationWidgetStore.movePage(scope: scope, revision: "v1", fromPage: 0, direction: 1))
    for unread in [true, false, true] {
      XCTAssertTrue(ConversationWidgetStore.saveRaw(try raw(unread)))
      let snapshot = try XCTUnwrap(ConversationWidgetStore.read())
      XCTAssertEqual(snapshot.currentPage, 1)
      XCTAssertEqual(snapshot.visibleConversations.first?.hasUnreadReply, unread)
      XCTAssertEqual(snapshot.conversations.first?.hasUnreadReply, false)
    }
  }

  func testConversationWidgetPreservesTopicOnlyWhenRefreshFails() throws {
    defer { ConversationWidgetStore.activate(nil) }
    ConversationWidgetStore.activate("widget-topic-test|ko|en")
    let raw = """
      {"scope":"widget-topic-test|ko|en","locale":"en","loaded":true,"updatedAt":"2026-12-04",
       "conversations":[],"topic":{"id":"550e8400-e29b-41d4-a716-446655440000","text":"Weekend plans"},"topicsLoaded":true}
      """
    XCTAssertTrue(ConversationWidgetStore.saveRaw(raw))
    var snapshot = try JSONDecoder().decode(ConversationWidgetSnapshot.self, from: Data(raw.utf8))
    snapshot.topic = nil
    let cleared = String(data: try JSONEncoder().encode(snapshot), encoding: .utf8)!
    XCTAssertTrue(ConversationWidgetStore.saveRaw(cleared.replacingOccurrences(of: "\"topicsLoaded\":true", with: "\"topicsLoaded\":false")))
    XCTAssertEqual(ConversationWidgetStore.read()?.topic?.text, "Weekend plans")
    XCTAssertTrue(ConversationWidgetStore.saveRaw(cleared))
    XCTAssertNil(ConversationWidgetStore.read()?.topic)
  }


  func testWidgetRedrawCyclesCategoriesAndHonorsReplayPermission() throws {
    let items = ["one", "two"].map {
      SnackWidgetExpression(expression: $0, label: "label", meaning: "meaning",
        usage: "usage", example: "example", exampleTranslation: nil)
    }
    let candidates = (0..<30).map { index in
      let kind = SnackWidgetBasket.categoryOrder[index % 6]
      return SnackWidgetContent(id: "candidate-\(index)", contentType: kind,
        schemaVersion: 1, contentLanguage: "en", explanationLanguage: "ko",
        payload: SnackWidgetPayload(items: kind == "idiomatic_expression" ? nil : items,
          meaning: "meaning", situation: "situation", headword: "headword",
          expression: "expression", literalMeaning: "literal", usage: "usage", example: "example"),
        publishedAt: "2026-11-27", createdAt: "2026-11-27", updatedAt: "2026-11-27")
    }
    var snapshot = SnackWidgetSnapshot(userId: "user", language: "en",
      basket: SnackWidgetBasket(day: "2026-11-27", consumed: 12, resetId: "marker",
        snacks: Array(candidates.prefix(12)), candidates: candidates), page: 2, showingContent: true)
    XCTAssertTrue(snapshot.isValid)
    snapshot.closeContent()
    XCTAssertEqual(snapshot.basket.consumed, 12)
    snapshot.unlimitedReplayEnabled = true
    snapshot.closeContent()
    XCTAssertEqual(snapshot.basket.consumed, 0)
    XCTAssertEqual(snapshot.basket.resetId, "marker")
    XCTAssertEqual(snapshot.page, 0)
    XCTAssertFalse(snapshot.showingContent!)
    XCTAssertFalse(snapshot.showingTomato!)
    let expected = SnackWidgetBasket.categoryOrder + SnackWidgetBasket.categoryOrder
    var selections = Set<String>()
    for _ in 0..<10 {
      snapshot.redraw(day: "2026-11-28")
      XCTAssertEqual(snapshot.basket.snacks.map(\.contentType), expected)
      XCTAssertEqual(Set(snapshot.basket.snacks.map(\.id)).count, 12)
      XCTAssertEqual(snapshot.basket.candidates?.count, 30)
      selections.insert(snapshot.basket.snacks.map(\.id).joined(separator: ","))
    }
    XCTAssertGreaterThan(selections.count, 1)
    XCTAssertEqual(snapshot.basket.day, "2026-11-28")
    // 이전 스냅샷은 기존 카드만으로도 순환하며 권한이 없으면 반복하지 않아요.
    snapshot.basket.candidates = nil
    snapshot.unlimitedReplayEnabled = nil
    snapshot.redraw()
    XCTAssertEqual(snapshot.basket.snacks.map(\.contentType), expected)
    snapshot.basket.consumed = 12
    snapshot.closeContent()
    XCTAssertEqual(snapshot.basket.consumed, 12)
    snapshot.basket.candidates = []
    XCTAssertFalse(snapshot.isValid)
  }

  func testWidgetDecodesFlutterBasketSnapshot() throws {
    let snack = """
      {"id":"en-1","content_type":"regional_variant","schema_version":1,
      "content_language":"en","explanation_language":"ko",
      "payload":{"meaning":"같은 뜻이에요.","items":[
      {"label":"UK","expression":"biscuit"},
      {"label":"US","expression":"cookie"}]},
      "published_at":"2026-10-27T00:00:00Z",
      "created_at":"2026-10-27T00:00:00Z",
      "updated_at":"2026-10-27T00:00:00Z"}
      """
    let snacks = Array(repeating: snack, count: 12).joined(separator: ",")
    let json = """
      {"user_id":"user-1","language":"en","page":0,
      "basket":{"day":"2026-10-27","consumed":1,"reset_id":null,
      "snacks":[\(snacks)]}}
      """
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    var snapshot = try decoder.decode(SnackWidgetSnapshot.self, from: Data(json.utf8))
    XCTAssertTrue(snapshot.isValid)
    XCTAssertNil(snapshot.showingContent)
    XCTAssertNil(snapshot.showingTomato)
    XCTAssertEqual(snapshot.pages.first?.title, "표현 비교")
    XCTAssertTrue(snapshot.pages.map(\.body).joined().contains("같은 뜻이에요."))
    XCTAssertTrue(snapshot.isTomatoOut)
    snapshot.basket.consumed = 0
    XCTAssertFalse(snapshot.isTomatoOut)
    snapshot.showingTomato = true
    XCTAssertTrue(snapshot.isTomatoOut)
    snapshot.basket.consumed = 4
    snapshot.showingTomato = false
    XCTAssertFalse(snapshot.isTomatoOut)
    snapshot.showingContent = true
    XCTAssertEqual(snapshot.visibleTomatoStage, 4)
    snapshot.showingContent = false
    XCTAssertEqual(snapshot.visibleTomatoStage, 0)
    snapshot.showingTomato = true
    XCTAssertTrue(snapshot.isTomatoOut)
    snapshot.basket.consumed = 12
    XCTAssertFalse(snapshot.isTomatoOut)
    snapshot.showingContent = true
    XCTAssertEqual(snapshot.visibleTomatoStage, 4)
    for consumed in 1...12 {
      snapshot.basket.consumed = consumed
      XCTAssertEqual(snapshot.visibleTomatoStage, (consumed - 1) % 4 + 1)
    }
  }

  func testUsageContrastStartsWithActualContent() throws {
    let snack = SnackWidgetContent(
      id: "en-2",
      contentType: "usage_contrast",
      schemaVersion: 1,
      contentLanguage: "en",
      explanationLanguage: "ko",
      payload: SnackWidgetPayload(items: [
        SnackWidgetExpression(
          expression: "say", label: nil, meaning: nil,
          usage: "말하는 내용에 초점을 둬요.", example: "Say hello.",
          exampleTranslation: "안녕하세요라고 말해요."
        ),
        SnackWidgetExpression(
          expression: "tell", label: nil, meaning: nil,
          usage: "듣는 사람에 초점을 둬요.", example: "Tell me.",
          exampleTranslation: "내게 말해요."
        ),
      ], meaning: nil),
      publishedAt: "2026-10-27T00:00:00Z",
      createdAt: "2026-10-27T00:00:00Z",
      updatedAt: "2026-10-27T00:00:00Z"
    )
    let snapshot = SnackWidgetSnapshot(
      userId: "user-1",
      language: "en",
      basket: SnackWidgetBasket(day: "2026-10-27", consumed: 1, resetId: nil,
                                snacks: Array(repeating: snack, count: 12)),
      page: 0,
      showingContent: true
    )
    let pages = snapshot.readingPages(width: 300, height: 240, fontSize: 16)
    XCTAssertEqual(pages.first?.title, "표현 비교")
    XCTAssertTrue(pages.first!.body.contains("say"))
    XCTAssertTrue(pages.first!.body.contains("tell"))
    XCTAssertTrue(pages.contains { $0.body.contains("Say hello.") && $0.body.contains("안녕하세요라고 말해요.") })
    let allText = pages.map(\.body).joined()
    XCTAssertTrue(allText.contains("듣는 사람에 초점을 둬요."))

    let styled = snack.styledRows(width: 300)
    XCTAssertEqual(styled.first?.blocks.count, 2)
    XCTAssertTrue(styled.first!.blocks.allSatisfy(\.isCard))
    let rendered = styled.flatMap(\.blocks).map { $0.text.string }.joined()
    XCTAssertTrue(rendered.contains("Say hello.\n안녕하세요라고 말해요."))
    let example = styled.flatMap(\.blocks).first { $0.text.string.contains("Say hello.") }!
    let range = (example.text.string as NSString).range(of: "Say")
    let font = example.text.attribute(.font, at: range.location, effectiveRange: nil) as! UIFont
    XCTAssertTrue(font.fontDescriptor.symbolicTraits.contains(.traitBold))
    var longSnack = snack
    let longDetail = String(repeating: "긴 설명 👨‍👩‍👧‍👦과 예문을 모두 보존해요. ", count: 20)
    longSnack.payload.items![0].usage = longDetail
    longSnack.payload.items![0].example = "Say hello, yesterday is not say."
    for width: CGFloat in [240, 300] {
      let longPages = longSnack.styledRows(width: width)
      let preserved = longPages.flatMap(\.blocks).map { $0.text.string }.joined()
      XCTAssertTrue(preserved.contains(longDetail))
      let fullHeight = longPages.reduce(CGFloat(0)) { $0 + $1.spacing + $1.height(width: width) }
      let scale = min(1, 160 / fullHeight)
      XCTAssertLessThanOrEqual(fullHeight * scale, 160.001)
      XCTAssertEqual(longPages.filter { $0.blocks.contains { $0.text.string == "이렇게 써요" } }.count, 1)
      let exampleBlock = longPages.flatMap(\.blocks)
        .first { $0.text.string.contains("yesterday") }!
      let middle = (exampleBlock.text.string as NSString).range(of: "yesterday")
      let regular = exampleBlock.text.attribute(.font, at: middle.location, effectiveRange: nil) as! UIFont
      XCTAssertFalse(regular.fontDescriptor.symbolicTraits.contains(.traitBold))
    }

  }

  func testNewTypesDecodeAndRoundTripWithoutLosingPayload() throws {
    let payloads: [(String, [String: Any])] = [
      ("regional_variant", ["meaning": "감자튀김", "items": [
        ["expression": "fries", "label": "미국"], ["expression": "chips", "label": "영국"]]]),
      ("usage_contrast", ["items": [
        ["expression": "say", "usage": "내용", "example": "Say hello."],
        ["expression": "tell", "usage": "대상", "example": "Tell me."]]]),
      ("homonym", ["items": [
        ["expression": "bank", "meaning": "은행", "example": "Go to the bank."],
        ["expression": "bank", "meaning": "강둑", "example": "Walk along the bank."]]]),
      ("register_contrast", ["situation": "도움을 요청할 때", "items": [
        ["expression": "Help me", "label": "친구", "usage": "편하게", "example": "Help me."],
        ["expression": "Could you help?", "label": "정중하게", "usage": "공손하게", "example": "Could you help?"]]]),
      ("collocation", ["headword": "decision", "items": [
        ["expression": "make a decision", "meaning": "결정하다", "example": "Make a decision."],
        ["expression": "reach a decision", "meaning": "결정에 이르다", "example": "We reached a decision."]]]),
      ("idiomatic_expression", ["expression": "break the ice", "literal_meaning": "얼음을 깨다",
        "meaning": "어색함을 풀다", "usage": "첫 만남", "example": "A game broke the ice."])
    ]
    for (kind, payload) in payloads {
      let raw: [String: Any] = ["id": kind, "content_type": kind, "schema_version": 1,
        "content_language": "en", "explanation_language": "ko", "payload": payload,
        "published_at": "2026-11-26T00:00:00Z", "created_at": "2026-11-26T00:00:00Z", "updated_at": "2026-11-26T00:00:00Z"]
      let decoder = JSONDecoder()
      decoder.keyDecodingStrategy = .convertFromSnakeCase
      let snack = try decoder.decode(SnackWidgetContent.self, from: JSONSerialization.data(withJSONObject: raw))
      XCTAssertTrue(snack.isValid)
      let rows = snack.styledRows(width: 320)
      let cards = rows.flatMap(\.blocks).filter(\.isCard)
      XCTAssertEqual(cards.count, kind == "idiomatic_expression" ? 1 : 2)
      let exampleHeaders = rows.flatMap(\.blocks).filter { $0.text.string == "이렇게 써요" }
      XCTAssertEqual(exampleHeaders.count, kind == "regional_variant" ? 0 : 1)
      if ["register_contrast", "collocation"].contains(kind) {
        var longSnack = snack
        longSnack.payload.items![0].expression = "Could you give me a hand?"
        longSnack.payload.items![1].expression = "Would you mind helping me?"
        for width: CGFloat in [280, 320] {
          let original = longSnack.styledRows(width: max(300, width))
          let originalHeight = original.reduce(CGFloat(0)) { $0 + $1.spacing + $1.height(width: max(300, width)) }
          let originalScale = min(1, width / max(300, width), 230 / originalHeight)
          let fitted = longSnack.fittedLayout(width: width, height: 230)
          XCTAssertGreaterThan(fitted.fontScale, originalScale)
          XCTAssertEqual(fitted.width, width)
          XCTAssertLessThanOrEqual(fitted.height, 230.01)
          XCTAssertEqual(fitted.rows.flatMap(\.blocks).map { $0.text.string },
                         original.flatMap(\.blocks).map { $0.text.string })
        }
      }
      // 여섯 유형 모두 긴 본문에서도 가로폭·전체 텍스트·강조를 보존해요.
      var lengthy = snack
      let detail = String(repeating: "어색한 분위기에서 자연스럽게 대화를 시작하는 표현이에요. ", count: 4)
      if lengthy.payload.items != nil {
        for index in lengthy.payload.items!.indices {
          lengthy.payload.items![index].meaning = detail
          lengthy.payload.items![index].exampleTranslation = detail
        }
      } else {
        lengthy.payload.meaning = detail
        lengthy.payload.exampleTranslation = detail
        lengthy.payload.usage = detail
      }
      for width: CGFloat in [250, 280, 320] {
        let original = lengthy.styledRows(width: width).flatMap(\.blocks).flatMap(\.parts)
        let fitted = lengthy.fittedLayout(width: width, height: 230)
        let parts = fitted.rows.flatMap(\.blocks).flatMap(\.parts)
        XCTAssertEqual(fitted.width, width, kind)
        XCTAssertLessThanOrEqual(fitted.height, 230.01, kind)
        XCTAssertLessThan(fitted.fontScale, 1, kind)
        XCTAssertEqual(parts.map { $0.text.string }, original.map { $0.text.string }, kind)
        for (before, after) in zip(original, parts) {
          before.text.enumerateAttribute(.font, in: NSRange(location: 0, length: before.text.length)) { value, range, _ in
            let oldFont = value as! UIFont
            let newFont = after.text.attribute(.font, at: range.location, effectiveRange: nil) as! UIFont
            XCTAssertEqual(newFont.pointSize, oldFont.pointSize * fitted.fontScale, accuracy: 0.001)
            XCTAssertEqual(newFont.fontDescriptor.symbolicTraits, oldFont.fontDescriptor.symbolicTraits)
          }
        }
      }
      let roomy = snack.fittedLayout(width: 320, height: 2000)
      XCTAssertEqual(roomy.fontScale, 1)
      XCTAssertEqual(roomy.rows.first?.blocks.first?.padding, 16)
      if kind == "regional_variant" {
        XCTAssertEqual(rows.first?.blocks.first?.text.string, "감자튀김")
        XCTAssertEqual(rows[1].blocks.count, 2)
      }
      let snapshot = SnackWidgetSnapshot(userId: "user", language: "en",
        basket: SnackWidgetBasket(day: "2026-11-26", consumed: 5, resetId: "reset", snacks: Array(repeating: snack, count: 12)), page: 0)
      XCTAssertTrue(snapshot.isValid)
      XCTAssertFalse(snapshot.pairedPages.isEmpty)
      let encoder = JSONEncoder()
      encoder.keyEncodingStrategy = .convertToSnakeCase
      let encoded = try encoder.encode(snack)
      let saved = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
      XCTAssertEqual(saved["payload"] as? NSDictionary, payload as NSDictionary)
      if kind == "idiomatic_expression" {
        let styled = snack.styledRows(width: 280)
        let text = styled.flatMap(\.blocks).map { $0.text.string }.joined()
        XCTAssertTrue(text.contains("break the ice\n어색함을 풀다"))
        XCTAssertTrue(text.contains("언제 쓰나요?\n첫 만남"))
        XCTAssertFalse(text.contains("얼음을 깨다")) // 홈 팝업과 동일한 표시 항목
        XCTAssertEqual(snack.payload.displayItems.count, 1)
        XCTAssertEqual(snapshot.pairedPages.first?.title, "실제 의미")
        XCTAssertTrue(snapshot.pairedPages.contains { $0.title == "실제 의미" && $0.body.contains("어색함을 풀다") })
        var broken = snack
        broken.payload.meaning = nil
        XCTAssertFalse(broken.isValid)
      }
    }
  }

  func testPaginationPreservesAllTextAtBothWidgetSizes() {
    for text in [String(repeating: "긴 설명과 예문을 빠짐없이 읽어요. ", count: 30),
                 String(repeating: "Long examples and their translations. ", count: 30),
                 String(repeating: "👨‍👩‍👧‍👦", count: 80), "first\n\nsecond\ntranslation"] {
      for height: CGFloat in [30, 220] {
        let chunks = snackTextChunks(text, width: 260, height: height, fontSize: 16)
        XCTAssertEqual(chunks.joined(), text)
        XCTAssertTrue(chunks.allSatisfy { !$0.isEmpty })
        for chunk in chunks {
          let displayed = chunk.trimmingCharacters(in: .whitespacesAndNewlines)
          let rect = (displayed as NSString).boundingRect(with: CGSize(width: 260, height: CGFloat.greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: [.font: UIFont.systemFont(ofSize: 16)], context: nil)
          XCTAssertLessThanOrEqual(ceil(rect.height), height)
        }
      }
    }
    XCTAssertEqual(snackDisplayLabel("Formal", korean: true), "격식 있는 표현")
    XCTAssertEqual(snackDisplayLabel("친구", korean: true), "친구")
  }

}
