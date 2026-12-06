import AppIntents
import SwiftUI
import WidgetKit

struct OpenSnackBasketIntent: AppIntent {
  static var title: LocalizedStringResource = "바구니에서 토마토 꺼내기"
  static var openAppWhenRun = false

  @MainActor func perform() async throws -> some IntentResult {
    guard var snapshot = SnackWidgetStore.current(),
          snapshot.basket.consumed < 12,
          snapshot.basket.consumed % 4 == 0,
          !snapshot.isTomatoOut,
          snapshot.showingContent != true else {
      return .result()
    }
    snapshot.showingTomato = true
    SnackWidgetStore.save(snapshot, reload: false)
    return .result()
  }
}

struct TakeSnackBiteIntent: AppIntent {
  static var title: LocalizedStringResource = "토마토 한입"
  static var openAppWhenRun = false

  @MainActor func perform() async throws -> some IntentResult {
    guard var snapshot = SnackWidgetStore.current(),
          snapshot.isTomatoOut,
          snapshot.showingContent != true else {
      return .result()
    }
    snapshot.basket.consumed += 1
    snapshot.page = 0
    snapshot.showingContent = true
    snapshot.showingTomato = snapshot.basket.consumed % 4 != 0
    SnackWidgetStore.save(snapshot, reload: false)
    return .result()
  }
}

struct CloseSnackContentIntent: AppIntent {
  static var title: LocalizedStringResource = "스낵 닫기"
  static var openAppWhenRun = false

  func perform() async throws -> some IntentResult {
    guard var snapshot = SnackWidgetStore.current() else { return .result() }
    snapshot.closeContent()
    SnackWidgetStore.save(snapshot, reload: false)
    return .result()
  }
}

struct SnackWidgetEntry: TimelineEntry {
  let date: Date
  let snapshot: SnackWidgetSnapshot?
  var conversations: ConversationWidgetSnapshot? = nil
  var conversationScope: String? = nil
}

struct SnackWidgetProvider: TimelineProvider {
  func placeholder(in context: Context) -> SnackWidgetEntry {
    SnackWidgetEntry(date: .now, snapshot: nil)
  }

  func getSnapshot(in context: Context, completion: @escaping (SnackWidgetEntry) -> Void) {
    completion(SnackWidgetEntry(date: .now, snapshot: SnackWidgetStore.current(), conversations: ConversationWidgetStore.read(), conversationScope: ConversationWidgetStore.scope))
  }

  func getTimeline(in context: Context, completion: @escaping (Timeline<SnackWidgetEntry>) -> Void) {
    let entry = SnackWidgetEntry(date: .now, snapshot: SnackWidgetStore.current(), conversations: ConversationWidgetStore.read(), conversationScope: ConversationWidgetStore.scope)
    completion(Timeline(entries: [entry], policy: .after(SnackWidgetStore.nextMidnight())))
  }
}

struct SnackWidgetView: View {
  let entry: SnackWidgetEntry
  @Environment(\.widgetFamily) private var family
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  private var isLarge: Bool { family == .systemLarge }
  private var tomatoBackground: Color { Color(red: 1, green: 0.97, blue: 0.94) }

  private var widgetBackground: Color {
    if let snapshot = entry.snapshot,
       snapshot.showingContent == true,
       let snack = snapshot.currentSnack {
      return backgroundColor(snack.contentType)
    }
    return tomatoBackground
  }

  var body: some View {
    Group {
      if family == .systemMedium {
        ConversationWidgetView(snapshot: entry.conversations, scope: entry.conversationScope)
      } else if let snapshot = entry.snapshot,
         snapshot.showingContent == true,
         let snack = snapshot.currentSnack {
        contentCard(snack: snack)
          .transition(.identity)
      } else {
        tomatoCard
          .transition(.identity)
      }
    }
    .containerBackground(family == .systemMedium ? tomatoBackground : widgetBackground, for: .widget)
  }

  private var tomatoCard: some View {
    Group {
      if isLarge {
        GeometryReader { geometry in
          let size = max(0, min(200, min(geometry.size.width, geometry.size.height - 56)))
          tomatoControl(size: size)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(alignment: .top) { tomatoTitle }
        }
        .padding(18)
      } else {
        VStack(spacing: 8) {
          tomatoTitle
          tomatoControl(size: 96)
          Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .padding(12)
      }
    }
    .background(tomatoBackground)
  }

  private var tomatoTitle: some View {
    Text("오늘의 토마토")
      .font(.system(size: isLarge ? 17 : 16, weight: .bold))
      .lineLimit(1)
      .minimumScaleFactor(0.8)
  }

  private func tomatoControl(size: CGFloat) -> some View {
    let snapshot = entry.snapshot
    let consumed = snapshot?.basket.consumed ?? 0
    let tomatoOut = snapshot?.isTomatoOut == true
    let stage = snapshot?.visibleTomatoStage ?? 0
    return ZStack {
      basketImage(consumed, size: size)
        .opacity(tomatoOut ? 0 : 1)
      tomatoImage(stage: stage, size: size)
        .opacity(tomatoOut ? 1 : 0)
    }
    .animation(reduceMotion ? nil : .easeInOut(duration: 0.28), value: tomatoOut)
    .overlay {
      if let snapshot, snapshot.basket.consumed < 12, snapshot.showingContent != true {
        if tomatoOut {
          Button(intent: TakeSnackBiteIntent()) { Color.clear.contentShape(Rectangle()) }
            .accessibilityLabel("토마토 한입 먹기")
        } else {
          Button(intent: OpenSnackBasketIntent()) { Color.clear.contentShape(Rectangle()) }
            .accessibilityLabel("바구니에서 토마토 꺼내기")
        }
      }
    }
    .buttonStyle(.plain)
  }

  private func contentCard(snack: SnackWidgetContent) -> some View {
    GeometryReader { geometry in
      let padding: CGFloat = 8
      let availableWidth = max(1, geometry.size.width - padding * 2)
      let bodyHeight = max(1, geometry.size.height - padding * 2 - 36)
      let layout = snack.fittedLayout(width: availableWidth, height: bodyHeight)
      let rows = layout.rows
      let contentWidth = layout.width
      let naturalHeight = layout.height
      VStack(alignment: .leading, spacing: 8) {
        HStack {
          Text(typeLabel(snack.contentType, language: snack.explanationLanguage))
            .font(.custom("Freesentation-7Bold", fixedSize: 18))
            .lineLimit(1)
            .minimumScaleFactor(0.85)
          Spacer()
          Button(intent: CloseSnackContentIntent()) {
            Image(systemName: "xmark")
              .font(.system(size: 18, weight: .medium))
              .foregroundStyle(Color(red: 0x6B / 255, green: 0x72 / 255, blue: 0x80 / 255))
              .frame(width: 28, height: 28)
          }
          .buttonStyle(.plain)
          .accessibilityLabel(snack.explanationLanguage == "ko" ? "스낵 닫기" : "Close snack")
        }.frame(height: 28)
        VStack(alignment: .leading, spacing: 0) {
          ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
            HStack(alignment: .top, spacing: 16) {
              ForEach(Array(row.blocks.enumerated()), id: \.offset) { _, block in
                VStack(alignment: .leading, spacing: 0) {
                  ForEach(Array(block.parts.enumerated()), id: \.offset) { _, part in
                    Text(AttributedString(part.text))
                      .fixedSize(horizontal: false, vertical: true)
                      .padding(.top, part.spacing)
                  }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(block.isCard ? block.padding : 0)
                .background {
                  if block.isCard {
                    RoundedRectangle(cornerRadius: 6).fill(Color.white.opacity(0.55))
                  }
                }
              }
            }
            .padding(.top, row.spacing)
          }
        }
        .frame(width: contentWidth, height: naturalHeight, alignment: .topLeading)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      }
      .padding(padding)
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
    .foregroundStyle(Color.black)
    .background(backgroundColor(snack.contentType))
  }

  private func tomatoImage(stage: Int, size: CGFloat) -> some View {
    let name = ["TomatoWhole", "TomatoBite1", "TomatoBite2", "TomatoBite3", "TomatoBite4"][stage]
    return Image(name)
      .resizable()
      .scaledToFit()
      .frame(width: size, height: size)
      .contentTransition(.identity)
      .accessibilityHidden(true)
  }

  private func basketImage(_ consumed: Int, size: CGFloat) -> some View {
    let stage = min(consumed / 4, 3)
    let name = ["Basket3", "Basket2", "Basket1", "Basket0"][stage]
    return Image(name)
      .resizable()
      .scaledToFit()
      .frame(width: size, height: size)
      .accessibilityHidden(true)
  }

  private func backgroundColor(_ type: String) -> Color {
    switch type {
    case "usage_contrast", "register_contrast": return Color(red: 0xDB / 255, green: 0xEA / 255, blue: 0xFE / 255)
    case "homonym", "collocation": return Color(red: 0xE5 / 255, green: 0xF5 / 255, blue: 0xD3 / 255)
    default: return Color(red: 0xE8 / 255, green: 0xE4 / 255, blue: 0xF4 / 255)
    }
  }

  private func typeLabel(_ type: String, language: String) -> String {
    switch type {
    case "register_contrast": return language == "ko" ? "상황에 맞는 말투" : "The right tone"
    case "collocation": return language == "ko" ? "함께 쓰면 자연스러운 말" : "Words that go together"
    case "idiomatic_expression": return language == "ko" ? "표현 속 숨은 뜻" : "Beyond literal meaning"
    case "regional_variant": return language == "ko" ? "지역마다 다른 표현" : "Regional expressions"
    case "usage_contrast": return language == "ko" ? "비슷하지만 다른 쓰임" : "Usage differences"
    default: return language == "ko" ? "같은 소리, 다른 뜻" : "Same sound, different meanings"
    }
  }
}

@main
struct SnackTomatoWidget: Widget {
  let kind = SnackWidgetStore.kind

  var body: some WidgetConfiguration {
    StaticConfiguration(kind: kind, provider: SnackWidgetProvider()) { entry in
      SnackWidgetView(entry: entry)
    }
    .configurationDisplayName("tomatalk")
    .description("중간 크기로 대화를 이어가고, 큰 크기로 언어 스낵을 배워요.")
    .supportedFamilies([.systemMedium, .systemLarge])
  }
}


struct ShowConversationWidgetPageIntent: AppIntent {
  static var title: LocalizedStringResource = "대화·추천 페이지 이동"
  static var openAppWhenRun = false
  @Parameter(title: "계정 범위") var scope: String
  @Parameter(title: "목록 버전") var revision: String
  @Parameter(title: "현재 페이지") var fromPage: Int
  @Parameter(title: "방향") var direction: Int

  init() {}
  init(snapshot: ConversationWidgetSnapshot, direction: Int) {
    self.scope = snapshot.scope
    self.revision = snapshot.updatedAt
    self.fromPage = snapshot.currentPage
    self.direction = direction
  }
  func perform() async throws -> some IntentResult {
    ConversationWidgetStore.movePage(scope: scope, revision: revision, fromPage: fromPage, direction: direction)
    return .result()
  }
}

struct ConversationWidgetView: View {
  let snapshot: ConversationWidgetSnapshot?
  let scope: String?
  private var ko: Bool { snapshot?.locale != "en" }

  private func url(_ action: String, id: String? = nil, text: String? = nil) -> URL {
    var components = URLComponents()
    components.scheme = "tomatalk"
    components.host = ""
    components.path = "/widget"
    components.queryItems = [URLQueryItem(name: "action", value: action)]
    if let scope { components.queryItems?.append(URLQueryItem(name: "scope", value: scope)) }
    if let id { components.queryItems?.append(URLQueryItem(name: "id", value: id)) }
    if let text { components.queryItems?.append(URLQueryItem(name: "text", value: text)) }
    return components.url!
  }

  var body: some View {
    GeometryReader { geometry in
      VStack(spacing: 8) {
        HStack(spacing: 12) {
          Image("ConversationLogo")
            .resizable()
            .scaledToFit()
            .frame(width: geometry.size.width * 0.27)
            .frame(width: geometry.size.width * 0.3)
            .accessibilityHidden(true)
          conversationContent(width: max(0, geometry.size.width * 0.7 - 12))
            .frame(width: max(0, geometry.size.width * 0.7 - 12))
        }
        .frame(maxHeight: .infinity)
        .clipped()
        if let snapshot, snapshot.loaded,
           snapshot.conversations.count >= 3 || snapshot.conversations.isEmpty && snapshot.availableTopics.count > 1 {
          pageControls(snapshot)
        }
      }
    }
    .foregroundStyle(Color.primary)
    .padding(.vertical, 2)
    .privacySensitive()
  }

  private func conversationContent(width: CGFloat) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      if let snapshot, snapshot.loaded {
        if !snapshot.conversations.isEmpty {
          ForEach(snapshot.visibleConversations, id: \.id) { conversation in
            Link(destination: url("conversation", id: conversation.id)) {
              HStack(spacing: 8) {
                HStack(spacing: 4) {
                  Text(conversation.title)
                    .font(.system(size: 14, weight: .medium))
                    .lineLimit(1)
                    .truncationMode(.tail)
                  Image(systemName: "chevron.right")
                    .font(.system(size: 10))
                    .fixedSize()
                    .accessibilityHidden(true)
                }
                Spacer(minLength: 8)
                if conversation.hasUnreadReply == true {
                  Circle()
                    .fill(Color(red: 0xBA / 255, green: 0x1A / 255, blue: 0x1A / 255))
                    .frame(width: 10, height: 10)
                    .accessibilityHidden(true)
                }
              }
              .frame(maxWidth: .infinity, minHeight: 22, alignment: .leading)
              .contentShape(Rectangle())
              .accessibilityElement(children: .ignore)
              .accessibilityLabel(conversation.title + (conversation.hasUnreadReply == true
                ? (ko ? ", 읽지 않은 AI 답장" : ", Unread AI reply") : ""))
            }
          }
          if snapshot.visibleConversations.count < 3 {
            if snapshot.visibleConversations.count == 1 {
              Color.clear.frame(height: 22).accessibilityHidden(true)
            }
            Link(destination: url("new")) {
              HStack(spacing: 4) {
                Image(systemName: "plus")
                  .font(.system(size: 11.7, weight: .semibold))
                  .accessibilityHidden(true)
                Text(ko ? "대화를 시작하세요" : "Start a conversation")
                  .font(.system(size: 11.7, weight: .semibold))
                  .lineLimit(1)
                  .minimumScaleFactor(0.8)
              }
              .foregroundStyle(Color.white)
              .padding(.horizontal, 9)
              .frame(width: width * 0.9, height: 28.8)
              .background(Color.black, in: Capsule())
              .contentShape(Capsule())
            }
            .buttonStyle(.plain)

          }
          Spacer(minLength: 0)
        } else {
          Text(snapshot.currentTopic?.text ?? (ko ? "어떤 이야기부터 나눠볼까요?" : "What would you like to talk about?"))
            .font(.system(size: 16, weight: .medium)).lineLimit(2)
            .frame(maxWidth: .infinity, alignment: .leading)
          Spacer(minLength: 0)
          Link(destination: snapshot.currentTopic.map { url("topic", id: $0.id, text: $0.text) } ?? url("new")) {
            Text(snapshot.currentTopic == nil
                 ? (ko ? "＋ 대화 시작하기" : "+ Start a conversation")
                 : (ko ? "이 주제로 대화 시작하기 →" : "Start with this topic →"))
              .font(.system(size: 13, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
          }
        }
      } else {
        Spacer(minLength: 0)
        Text(scope == nil
             ? (ko ? "로그인하고 대화를 이어가세요" : "Sign in to continue your conversations")
             : (ko ? "앱을 열어 대화 목록을 불러오세요" : "Open the app to load your conversations"))
          .font(.system(size: 14)).lineLimit(2)
        Link(destination: url(scope == nil ? "login" : "home")) {
          Text(scope == nil ? (ko ? "로그인 →" : "Sign in →") : (ko ? "앱 열기 →" : "Open app →"))
            .font(.system(size: 13, weight: .semibold))
        }
        Spacer(minLength: 0)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  private func pageControls(_ snapshot: ConversationWidgetSnapshot) -> some View {
    HStack {
      Button(intent: ShowConversationWidgetPageIntent(snapshot: snapshot, direction: -1)) {
        Label(ko ? "이전" : "Previous", systemImage: "chevron.left")
      }
      .disabled(snapshot.currentPage == 0)
      Spacer()
      Text("\(snapshot.currentPage + 1) / \(snapshot.pageCount)")
        .monospacedDigit()
        .accessibilityLabel(ko ? "\(snapshot.pageCount)페이지 중 \(snapshot.currentPage + 1)페이지" : "Page \(snapshot.currentPage + 1) of \(snapshot.pageCount)")
      Spacer()
      Button(intent: ShowConversationWidgetPageIntent(snapshot: snapshot, direction: 1)) {
        HStack(spacing: 4) { Text(ko ? "다음" : "Next"); Image(systemName: "chevron.right") }
      }
      .disabled(snapshot.currentPage + 1 >= snapshot.pageCount)
    }
    .buttonStyle(.plain)
    .font(.system(size: 11, weight: .medium))
    .frame(minHeight: 20)
  }
}
