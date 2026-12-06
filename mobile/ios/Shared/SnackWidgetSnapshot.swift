import Foundation
import WidgetKit
import UIKit

struct SnackWidgetSnapshot: Codable {
  var userId: String
  var language: String
  var basket: SnackWidgetBasket
  var page: Int
  var showingContent: Bool?
  var showingTomato: Bool? = nil
  var unlimitedReplayEnabled: Bool? = nil

  var isValid: Bool {
    !userId.isEmpty &&
      (language == "en" || language == "ko") &&
      (0...12).contains(basket.consumed) &&
      basket.snacks.count == 12 &&
      basket.snacks.allSatisfy { $0.contentLanguage == language && $0.isValid } &&
      (basket.candidates == nil || (
        !(basket.candidates?.isEmpty ?? true) && (basket.candidates?.count ?? 0) <= 30 &&
        basket.candidates!.allSatisfy { $0.contentLanguage == language && $0.isValid }
      ))
  }

  mutating func redraw(day: String? = nil) {
    basket.redraw()
    if let day { basket.day = day }
    page = 0
    showingContent = false
    showingTomato = false
  }

  mutating func closeContent() {
    showingContent = false
    page = 0
    if basket.consumed == 12 && unlimitedReplayEnabled == true {
      redraw()
    }
  }

  var currentSnack: SnackWidgetContent? {
    guard basket.consumed > 0 else { return nil }
    return basket.snacks[basket.consumed - 1]
  }

  var isTomatoOut: Bool {
    basket.consumed < 12 &&
      (showingTomato == true || (basket.consumed > 0 && basket.consumed % 4 != 0))
  }

  var visibleTomatoStage: Int {
    if showingContent == true && basket.consumed > 0 && basket.consumed % 4 == 0 {
      return 4
    }
    return basket.consumed % 4
  }

  var pages: [SnackWidgetPage] { readingPages(width: 260, height: 90, fontSize: 16) }
  var pairedPages: [SnackWidgetPage] { pages }

  func readingPages(width: CGFloat, height: CGFloat, fontSize: CGFloat) -> [SnackWidgetPage] {
    guard let snack = currentSnack else { return [] }
    let ko = snack.explanationLanguage == "ko"
    let payload = snack.payload
    var sections: [(String, String)] = []
    if snack.contentType == "idiomatic_expression" {
      sections.append((ko ? "실제 의미" : "Meaning", [payload.expression, payload.meaning].compactMap { $0 }.joined(separator: "\n")))
      sections.append((ko ? "이렇게 써요" : "In conversation", [payload.example, payload.exampleTranslation].compactMap { $0 }.joined(separator: "\n\n")))
      sections.append((ko ? "언제 쓰나요?" : "When to use it", payload.usage ?? ""))
      sections.append((ko ? "말 그대로 풀면" : "Literally", payload.literalMeaning ?? ""))
    } else {
      let cores = payload.displayItems.map { item in
        [item.label.map { snackDisplayLabel($0, korean: ko) }, Optional(item.expression), item.meaning ?? item.usage]
          .compactMap { $0 }.joined(separator: "\n")
      }
      let context = [payload.meaning, payload.headword].compactMap { $0 }.joined(separator: "\n")
      sections.append((ko ? "표현 비교" : "Compare", ([context] + cores).filter { !$0.isEmpty }.joined(separator: "\n\n")))
      if let situation = payload.situation {
        sections.append((ko ? "이런 상황에서" : "Situation", situation))
      }
      for item in payload.displayItems {
        if let example = item.example {
          sections.append((ko ? "이렇게 써요" : "In conversation", [Optional(item.expression), Optional(example), item.exampleTranslation].compactMap { $0 }.joined(separator: "\n\n")))
        }
      }
    }
    return sections.flatMap { title, body in
      snackTextChunks(body, width: width, height: height, fontSize: fontSize).enumerated().map { index, chunk in
        SnackWidgetPage(title: index == 0 ? title : "\(title) · \(ko ? "계속" : "continued")", body: chunk)
      }
    }
  }

}

// 홈 LanguageSnackContent의 카드·섹션·간격을 유지한 전체 콘텐츠예요.
struct SnackStyledPart {
  let text: NSAttributedString
  var spacing: CGFloat = 0
}

struct SnackStyledBlock {
  let parts: [SnackStyledPart]
  let isCard: Bool
  var padding: CGFloat = 16

  var text: NSAttributedString {
    let result = NSMutableAttributedString(string: "")
    for (index, part) in parts.enumerated() {
      if index > 0 { result.append(NSAttributedString(string: "\n")) }
      result.append(part.text)
    }
    return result
  }

  func height(width: CGFloat) -> CGFloat {
    let inset: CGFloat = isCard ? padding * 2 : 0
    return parts.reduce(inset) { sum, part in
      sum + part.spacing + ceil(part.text.boundingRect(
        with: CGSize(width: max(1, width - inset - 4), height: .greatestFiniteMagnitude),
        options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil).height) + 2
    }
  }
}

struct SnackStyledRow {
  let blocks: [SnackStyledBlock]
  var spacing: CGFloat = 16
  func height(width: CGFloat) -> CGFloat {
    let columnWidth = (width - CGFloat(blocks.count - 1) * 16) / CGFloat(blocks.count)
    return blocks.map { $0.height(width: columnWidth) }.max() ?? 0
  }
}

func snackFont(_ size: CGFloat, bold: Bool = false) -> UIFont {
  UIFont(name: bold ? "Freesentation-7Bold" : "Freesentation-4Regular", size: size)
    ?? UIFont.systemFont(ofSize: size, weight: bold ? .bold : .regular)
}

extension SnackWidgetContent {
  // 본문 너비는 유지하고, 여백을 먼저 줄인 뒤 글자를 줄여 다시 줄바꿈해요.
  func fittedLayout(width: CGFloat, height: CGFloat) -> SnackStyledLayout {
    let contentWidth = max(1, width)
    let availableHeight = max(1, height)
    let original = styledRows(width: contentWidth)
    func layout(fontScale: CGFloat, spacingScale: CGFloat) -> SnackStyledLayout {
      let rows = original.map { row in
        SnackStyledRow(blocks: row.blocks.map { block in
          SnackStyledBlock(parts: block.parts.map { part in
            let text = NSMutableAttributedString(attributedString: part.text)
            part.text.enumerateAttribute(.font, in: NSRange(location: 0, length: part.text.length)) { value, range, _ in
              if let font = value as? UIFont {
                text.addAttribute(.font, value: font.withSize(font.pointSize * fontScale), range: range)
              }
            }
            return SnackStyledPart(text: text, spacing: part.spacing * spacingScale * fontScale)
          }, isCard: block.isCard, padding: block.padding * spacingScale * fontScale)
        }, spacing: row.spacing * spacingScale * fontScale)
      }
      let measuredHeight = rows.reduce(CGFloat(0)) { $0 + $1.spacing + $1.height(width: contentWidth) }
      return SnackStyledLayout(rows: rows, width: contentWidth, height: measuredHeight, fontScale: fontScale)
    }
    for spacingScale: CGFloat in [1, 0.8, 0.6] {
      let candidate = layout(fontScale: 1, spacingScale: spacingScale)
      if candidate.height <= availableHeight { return candidate }
    }
    // 페이지 분할 없이 전체 내용을 보존하면서 들어갈 수 있는 가장 큰 서체를 찾아요.
    var lower: CGFloat = 0.01
    var upper: CGFloat = 1
    var best = layout(fontScale: lower, spacingScale: 0.6)
    for _ in 0..<12 {
      let scale = (lower + upper) / 2
      let candidate = layout(fontScale: scale, spacingScale: 0.6)
      if candidate.height <= availableHeight {
        best = candidate
        lower = scale
      } else {
        upper = scale
      }
    }
    return best
  }

  func styledRows(width: CGFloat) -> [SnackStyledRow] {
    let ko = explanationLanguage == "ko"
    func text(_ value: String, size: CGFloat = 14, bold: Bool = false,
              secondary: Bool = false) -> NSAttributedString {
      NSAttributedString(string: value, attributes: [
        .font: snackFont(size, bold: bold),
        .foregroundColor: secondary ? UIColor(white: 0.35, alpha: 1) : UIColor.black,
      ])
    }
    var rows: [SnackStyledRow] = []
    if contentType == "regional_variant", let meaning = payload.meaning {
      rows.append(SnackStyledRow(blocks: [SnackStyledBlock(parts: [SnackStyledPart(text: text(meaning))], isCard: false)]))
    }
    let items = payload.items ?? [SnackWidgetExpression(expression: payload.expression ?? "",
      label: nil, meaning: payload.meaning, usage: payload.usage,
      example: payload.example, exampleTranslation: payload.exampleTranslation)]
    let cores = items.map { item in
      var parts: [SnackStyledPart] = []
      if let label = item.label {
        let display = contentType == "register_contrast" ? snackDisplayLabel(label, korean: ko) : label
        let size: CGFloat = ["register_contrast", "regional_variant"].contains(contentType) ? 15 : 14
        parts.append(SnackStyledPart(text: text(display, size: size, bold: true)))
      }
      parts.append(SnackStyledPart(text: text(item.expression, size: 24, bold: true), spacing: parts.isEmpty ? 0 : 8))
      if let detail = item.meaning ?? item.usage {
        parts.append(SnackStyledPart(text: text(detail), spacing: 12))
      }
      return SnackStyledBlock(parts: parts, isCard: true)
    }
    let comparison = SnackStyledRow(blocks: cores)
    if cores.count == 2, width >= 300, items.allSatisfy({ $0.expression.unicodeScalars.count <= 18 }) {
      rows.append(comparison)
    } else {
      rows += cores.map { SnackStyledRow(blocks: [$0]) }
    }
    let examples = items.filter { $0.example != nil }
    if !examples.isEmpty {
      rows.append(SnackStyledRow(blocks: [SnackStyledBlock(parts: [SnackStyledPart(
        text: text(ko ? "이렇게 써요" : "In conversation", size: 15, bold: true))], isCard: false)], spacing: 20))
    }
    for (index, item) in examples.enumerated() {
      let example = item.example!
      let highlighted = NSMutableAttributedString(attributedString: text(example))
      let escaped = NSRegularExpression.escapedPattern(for: item.expression)
      let startsWithWord = item.expression.first?.isLetter == true || item.expression.first?.isNumber == true
      let endsWithWord = item.expression.last?.isLetter == true || item.expression.last?.isNumber == true
      let pattern = (startsWithWord ? "(?<![\\p{L}\\p{N}])" : "") + escaped + (endsWithWord ? "(?![\\p{L}\\p{N}])" : "")
      if !item.expression.isEmpty, let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) {
        for match in regex.matches(in: example, range: NSRange(location: 0, length: highlighted.length)) {
          highlighted.addAttribute(.font, value: snackFont(14, bold: true), range: match.range)
        }
      }
      var parts = [SnackStyledPart(text: highlighted)]
      if let translation = item.exampleTranslation {
        parts.append(SnackStyledPart(text: text(translation, secondary: true), spacing: 4))
      }
      rows.append(SnackStyledRow(blocks: [SnackStyledBlock(parts: parts, isCard: false)], spacing: index == 0 ? 8 : 24))
    }
    if contentType == "idiomatic_expression", let usage = payload.usage {
      let parts = [
        SnackStyledPart(text: text(ko ? "언제 쓰나요?" : "When to use it", size: 15, bold: true)),
        SnackStyledPart(text: text(usage), spacing: 8),
      ]
      rows.append(SnackStyledRow(blocks: [SnackStyledBlock(parts: parts, isCard: false)], spacing: 24))
    }
    if !rows.isEmpty { rows[0].spacing = 0 }
    return rows
  }
}

struct SnackStyledLayout {
  let rows: [SnackStyledRow]
  let width: CGFloat
  let height: CGFloat
  let fontScale: CGFloat
}

struct SnackWidgetBasket: Codable {
  var day: String
  var consumed: Int
  var resetId: String?
  var snacks: [SnackWidgetContent]
  var candidates: [SnackWidgetContent]? = nil

  static let categoryOrder = [
    "regional_variant", "usage_contrast", "homonym",
    "register_contrast", "collocation", "idiomatic_expression",
  ]

  mutating func redraw() {
    var seen = Set<String>()
    let source = (candidates ?? snacks).filter { seen.insert($0.id).inserted }.shuffled()
    let groups = Dictionary(grouping: source, by: \.contentType)
    let available = Self.categoryOrder.filter { !(groups[$0]?.isEmpty ?? true) }
    guard !available.isEmpty else { return }
    snacks = (0..<12).map { index in
      let group = groups[available[index % available.count]]!
      return group[(index / available.count) % group.count]
    }
    consumed = 0
  }
}

struct SnackWidgetContent: Codable {
  var id: String
  var contentType: String
  var schemaVersion: Int
  var contentLanguage: String
  var explanationLanguage: String
  var payload: SnackWidgetPayload
  var publishedAt: String
  var createdAt: String
  var updatedAt: String

  var isValid: Bool {
    schemaVersion == 1 &&
      (contentLanguage == "en" || contentLanguage == "ko") &&
      explanationLanguage == (contentLanguage == "en" ? "ko" : "en") &&
      payload.isValid(for: contentType)
  }
}

struct SnackWidgetPayload: Codable {
  var items: [SnackWidgetExpression]?
  var meaning: String?
  var situation: String? = nil
  var headword: String? = nil
  var expression: String? = nil
  var literalMeaning: String? = nil
  var usage: String? = nil
  var example: String? = nil
  var exampleTranslation: String? = nil

  var displayItems: [SnackWidgetExpression] {
    if let items { return items }
    guard let expression else { return [] }
    return [SnackWidgetExpression(expression: expression, label: nil, meaning: nil,
                                  usage: nil, example: nil, exampleTranslation: nil)]
  }

  func isValid(for type: String) -> Bool {
    func text(_ value: String?, _ max: Int) -> Bool {
      guard let value else { return false }
      return !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && value.unicodeScalars.count <= max
    }
    if type == "idiomatic_expression" {
      return items == nil && text(expression, 80) && text(literalMeaning, 160) &&
        text(meaning, 160) && text(usage, 160) && text(example, 240) &&
        (exampleTranslation == nil || text(exampleTranslation, 240))
    }
    guard ["regional_variant", "usage_contrast", "homonym", "register_contrast", "collocation"].contains(type),
          let items, items.count == 2 else { return false }
    if type == "regional_variant" && !text(meaning, 160) { return false }
    if type == "register_contrast" && !text(situation, 160) { return false }
    if type == "collocation" && !text(headword, 80) { return false }
    return items.allSatisfy { item in
      guard text(item.expression, 80) else { return false }
      if ["regional_variant", "register_contrast"].contains(type) && !text(item.label, 48) { return false }
      if type == "regional_variant" { return true }
      if ["usage_contrast", "register_contrast"].contains(type) && !text(item.usage, 160) { return false }
      if ["homonym", "collocation"].contains(type) && !text(item.meaning, 160) { return false }
      return text(item.example, 240) && (item.exampleTranslation == nil || text(item.exampleTranslation, 240))
    }
  }
}

struct SnackWidgetExpression: Codable {
  var expression: String
  var label: String?
  var meaning: String?
  var usage: String?
  var example: String?
  var exampleTranslation: String?
}

struct SnackWidgetPage {
  let title: String
  let body: String
  let secondaryTitle: String?
  let secondaryBody: String?

  init(title: String, body: String, secondaryTitle: String? = nil, secondaryBody: String? = nil) {
    self.title = title
    self.body = body
    self.secondaryTitle = secondaryTitle
    self.secondaryBody = secondaryBody
  }
}

enum SnackWidgetStore {
  static let group = "group.com.morethanhuman.curitalk"
  static let key = "snack.widget.snapshot.v1"
  static let kind = "SnackTomatoWidget"

  private static var defaults: UserDefaults? { UserDefaults(suiteName: group) }

  static func readRaw() -> String? { defaults?.string(forKey: key) }

  static func read() -> SnackWidgetSnapshot? {
    guard let raw = readRaw(), let data = raw.data(using: .utf8) else { return nil }
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    guard let snapshot = try? decoder.decode(SnackWidgetSnapshot.self, from: data),
          snapshot.isValid else { return nil }
    return snapshot
  }

  static func saveRaw(_ raw: String, reload: Bool = true) -> Bool {
    guard let data = raw.data(using: .utf8) else { return false }
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    guard let snapshot = try? decoder.decode(SnackWidgetSnapshot.self, from: data),
          snapshot.isValid, let defaults else { return false }
    defaults.set(raw, forKey: key)
    if reload { WidgetCenter.shared.reloadTimelines(ofKind: kind) }
    return true
  }

  static func save(_ snapshot: SnackWidgetSnapshot, reload: Bool = true) {
    guard snapshot.isValid else { return }
    let encoder = JSONEncoder()
    encoder.keyEncodingStrategy = .convertToSnakeCase
    guard let data = try? encoder.encode(snapshot),
          let raw = String(data: data, encoding: .utf8) else { return }
    _ = saveRaw(raw, reload: reload)
  }

  static func clear() {
    ConversationWidgetStore.activate(nil)
    defaults?.removeObject(forKey: key)
    WidgetCenter.shared.reloadTimelines(ofKind: kind)
  }

  static func current() -> SnackWidgetSnapshot? {
    guard var snapshot = read() else { return nil }
    let today = dayString(Date())
    if snapshot.basket.day != today {
      snapshot.redraw(day: today)
      save(snapshot)
    }
    return snapshot
  }

  static func nextMidnight() -> Date {
    Calendar.current.nextDate(
      after: Date(),
      matching: DateComponents(hour: 0, minute: 0, second: 0),
      matchingPolicy: .nextTime
    ) ?? Date().addingTimeInterval(86_400)
  }

  private static func dayString(_ date: Date) -> String {
    let parts = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: date)
    return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
  }
}

// 실제 글꼴과 가용 영역으로 분할하며 공백·줄바꿈도 버리지 않아요.
func snackTextChunks(_ text: String, width: CGFloat, height: CGFloat, fontSize: CGFloat) -> [String] {
  guard !text.isEmpty else { return [] }
  let font = UIFont.systemFont(ofSize: fontSize)
  let characters = Array(text)
  var offset = 0
  var chunks: [String] = []
  while offset < characters.count {
    var low = 1
    var high = characters.count - offset
    var fit = 1
    while low <= high {
      let length = (low + high) / 2
      let candidate = String(characters[offset..<(offset + length)]).trimmingCharacters(in: .whitespacesAndNewlines)
      let rect = (candidate as NSString).boundingRect(
        with: CGSize(width: max(1, width - 4), height: CGFloat.greatestFiniteMagnitude),
        options: [.usesLineFragmentOrigin, .usesFontLeading],
        attributes: [.font: font], context: nil)
      if ceil(rect.height) <= max(font.lineHeight, height - 4) {
        fit = length
        low = length + 1
      } else { high = length - 1 }
    }
    if offset + fit < characters.count, fit > 1,
       let boundary = characters[offset..<(offset + fit)].lastIndex(where: { $0.isWhitespace }),
       boundary > offset {
      fit = boundary - offset + 1
    }
    // 공백 경계로 되돌리면 마지막 줄바꿈이 빈 줄을 만들 수 있어 다시 측정해요.
    while fit > 1 {
      let finalText = String(characters[offset..<(offset + fit)]).trimmingCharacters(in: .whitespacesAndNewlines)
      let bounds = (finalText as NSString).boundingRect(
        with: CGSize(width: max(1, width - 4), height: CGFloat.greatestFiniteMagnitude),
        options: [.usesLineFragmentOrigin, .usesFontLeading],
        attributes: [.font: font], context: nil)
      if ceil(bounds.height) <= max(font.lineHeight, height - 4) { break }
      fit -= 1
    }
    let chunk = String(characters[offset..<(offset + fit)])
    if chunk.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, !chunks.isEmpty {
      chunks[chunks.count - 1] += chunk
    } else {
      chunks.append(chunk)
    }
    offset += fit
  }
  return chunks
}

func snackDisplayLabel(_ label: String, korean: Bool) -> String {
  guard korean else { return label }
  switch label.lowercased() {
  case "formal": return "격식 있는 표현"
  case "informal": return "일상적인 표현"
  case "polite": return "정중한 표현"
  case "casual": return "편한 표현"
  default: return label
  }
}

struct ConversationWidgetSnapshot: Codable {
  struct Conversation: Codable {
    let id: String
    let title: String
    var hasUnreadReply: Bool? = nil
  }
  struct Topic: Codable { let id: String; let text: String }
  let scope: String
  let locale: String
  let loaded: Bool
  let updatedAt: String
  let conversations: [Conversation]
  var topic: Topic?
  let topicsLoaded: Bool
  var topics: [Topic]? = nil
  var page: Int? = nil

  var availableTopics: [Topic] { topics ?? topic.map { [$0] } ?? [] }
  var pageCount: Int { max(1, conversations.isEmpty ? availableTopics.count : (conversations.count + 2) / 3) }
  var currentPage: Int { min(max(page ?? 0, 0), pageCount - 1) }
  var visibleConversations: [Conversation] { Array(conversations.dropFirst(currentPage * 3).prefix(3)) }
  var currentTopic: Topic? { availableTopics.indices.contains(currentPage) ? availableTopics[currentPage] : nil }
  var itemIDs: [String] { conversations.isEmpty ? availableTopics.map(\.id) : conversations.map(\.id) }
}

enum ConversationWidgetStore {
  static let key = "conversation.widget.snapshot.v1"
  static let scopeKey = "conversation.widget.scope.v1"
  private static var defaults: UserDefaults? { UserDefaults(suiteName: SnackWidgetStore.group) }
  static var scope: String? { defaults?.string(forKey: scopeKey) }

  static func activate(_ nextScope: String?) {
    guard nextScope != scope || nextScope == nil else { return }
    defaults?.removeObject(forKey: key)
    if let nextScope { defaults?.set(nextScope, forKey: scopeKey) }
    else { defaults?.removeObject(forKey: scopeKey) }
    WidgetCenter.shared.reloadTimelines(ofKind: SnackWidgetStore.kind)
  }

  static func read() -> ConversationWidgetSnapshot? {
    guard let data = defaults?.data(forKey: key),
          let value = try? JSONDecoder().decode(ConversationWidgetSnapshot.self, from: data),
          value.scope == scope else { return nil }
    return value
  }

  static func saveRaw(_ raw: String) -> Bool {
    guard let data = raw.data(using: .utf8),
          var value = try? JSONDecoder().decode(ConversationWidgetSnapshot.self, from: data),
          value.scope == scope,
          value.conversations.allSatisfy({ UUID(uuidString: $0.id) != nil }),
          value.availableTopics.allSatisfy({ UUID(uuidString: $0.id) != nil }) else { return false }
    let previous = read()
    if !value.topicsLoaded && value.conversations.isEmpty {
      value.topic = previous?.topic
      value.topics = previous?.topics
    }
    // 목록·순서가 그대로이면 읽던 페이지를 유지하고, 바뀌면 첫 페이지로 돌아가요.
    value.page = previous?.itemIDs == value.itemIDs && previous?.conversations.isEmpty == value.conversations.isEmpty
      ? previous?.currentPage : 0
    return persist(value)
  }

  @discardableResult
  static func movePage(scope expectedScope: String, revision: String, fromPage: Int, direction: Int) -> Bool {
    guard var value = read(), value.scope == expectedScope, value.updatedAt == revision,
          value.currentPage == fromPage, direction == -1 || direction == 1 else { return false }
    let target = fromPage + direction
    guard target >= 0 && target < value.pageCount else { return false }
    value.page = target
    return persist(value)
  }

  private static func persist(_ value: ConversationWidgetSnapshot) -> Bool {
    guard let encoded = try? JSONEncoder().encode(value) else { return false }
    defaults?.set(encoded, forKey: key)
    WidgetCenter.shared.reloadTimelines(ofKind: SnackWidgetStore.kind)
    return true
  }
}
