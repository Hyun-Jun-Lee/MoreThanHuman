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

struct ShowSnackPageIntent: AppIntent {
  static var title: LocalizedStringResource = "스낵 내용 넘기기"
  static var openAppWhenRun = false

  @Parameter(title: "방향") var direction: Int
  @Parameter(title: "페이지 수", default: 1) var pageCount: Int

  init() {}

  init(direction: Int, pageCount: Int) {
    self.pageCount = pageCount
    self.direction = direction
  }

  func perform() async throws -> some IntentResult {
    guard var snapshot = SnackWidgetStore.current(), snapshot.showingContent == true else {
      return .result()
    }
    let last = max(pageCount - 1, 0)
    let current = min(max(snapshot.page, 0), last)
    snapshot.page = min(max(current + direction, 0), last)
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
       let snack = snapshot.currentSnack,
       !snapshot.pairedPages.isEmpty {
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
         let snack = snapshot.currentSnack,
         !snapshot.pairedPages.isEmpty {
        contentCard(snapshot: snapshot, snack: snack)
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
        tomatoControl(size: 150)
          .frame(maxWidth: .infinity, maxHeight: .infinity)
          .overlay(alignment: .top) { tomatoTitle }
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

  private func contentCard(snapshot: SnackWidgetSnapshot, snack: SnackWidgetContent) -> some View {
    GeometryReader { geometry in
      let padding: CGFloat = isLarge ? 16 : 8
      let fontSize: CGFloat = isLarge ? 18 : 16
      let bodyHeight = max(20, geometry.size.height - padding * 2 - 92)
      let pages = snapshot.readingPages(width: geometry.size.width - padding * 2,
                                       height: bodyHeight, fontSize: fontSize)
      let page = min(max(snapshot.page, 0), max(0, pages.count - 1))
      VStack(alignment: .leading, spacing: 4) {
        HStack {
          Text(typeLabel(snack.contentType, language: snack.explanationLanguage))
            .font(.system(size: isLarge ? 15 : 12, weight: .semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.85)
          Spacer()
          Button(intent: CloseSnackContentIntent()) {
            Image(systemName: "xmark").frame(width: 28, height: 28)
          }
          .buttonStyle(.plain)
          .accessibilityLabel(snack.explanationLanguage == "ko" ? "스낵 닫기" : "Close snack")
        }.frame(height: 28)
        if !pages.isEmpty {
          Text(pages[page].title)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(.secondary)
            .frame(height: 16, alignment: .leading)
          Text(pages[page].body.trimmingCharacters(in: .whitespacesAndNewlines))
            .font(.system(size: fontSize))
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, minHeight: bodyHeight, maxHeight: bodyHeight, alignment: .topLeading)
          Spacer(minLength: 0)
          HStack {
            Button(intent: ShowSnackPageIntent(direction: -1, pageCount: pages.count)) {
              Image(systemName: "chevron.left").frame(width: 40, height: 28)
            }.disabled(page == 0)
              .accessibilityLabel(snack.explanationLanguage == "ko" ? "이전 내용" : "Previous page")
            Spacer()
            Text("\(page + 1) / \(pages.count)").font(.system(size: 12))
            Spacer()
            Button(intent: ShowSnackPageIntent(direction: 1, pageCount: pages.count)) {
              Image(systemName: "chevron.right").frame(width: 40, height: 28)
            }.disabled(page == pages.count - 1)
              .accessibilityLabel(snack.explanationLanguage == "ko" ? "다음 내용" : "Next page")
          }.buttonStyle(.plain)
        }
      }
      .padding(padding)
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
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
    VStack(alignment: .leading, spacing: 4) {
      if let snapshot, snapshot.loaded {
        if !snapshot.conversations.isEmpty {
          ForEach(snapshot.visibleConversations, id: \.id) { conversation in
            Link(destination: url("conversation", id: conversation.id)) {
              HStack(spacing: 8) {
                Image("TomatoWhole")
                  .resizable()
                  .scaledToFit()
                  .frame(width: 20, height: 20)
                  .accessibilityHidden(true)
                HStack(spacing: 4) {
                  Text(conversation.title)
                    .font(.system(size: 14, weight: .medium))
                    .lineLimit(1)
                  Image(systemName: "chevron.right")
                    .font(.system(size: 10))
                    .fixedSize()
                    .accessibilityHidden(true)
                }
                Spacer(minLength: 8)
                Circle()
                  .fill(Color(red: 186.0 / 255, green: 26.0 / 255, blue: 26.0 / 255))
                  .frame(width: 10, height: 10)
                  .opacity(conversation.showsReplyBadge ? 1 : 0)
                  .accessibilityHidden(true)
              }
              .frame(maxWidth: .infinity, minHeight: 22, alignment: .leading)
              .contentShape(Rectangle())
              .accessibilityElement(children: .ignore)
              .accessibilityLabel(conversation.title + (conversation.showsReplyBadge
                ? (ko ? ", 미답변" : ", Unanswered reply") : ""))
            }
          }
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
        if snapshot.conversations.count >= 3 || snapshot.availableTopics.count > 1 && snapshot.conversations.isEmpty {
          Spacer(minLength: 0)
          pageControls(snapshot)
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
    .foregroundStyle(Color.primary)
    .padding(.vertical, 2)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .privacySensitive()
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
