import SwiftUI
import ParleyCore

@main
struct ParleyApp: App {
    @ViewState private var model = AppModel()

    init() {
        // 저장된 창 상태를 복원하지 않고 항상 기본 창을 띄운다.
        // macOS 15 SDK 이상으로 빌드하면(배포용 빌드) 저장된 상태를 따라가다 창 없이 뜨는 일이 실제로 있었다.
        // 창 크기와 위치는 복원과 별개로 기억된다.
        UserDefaults.standard.register(defaults: ["ApplePersistenceIgnoreState": true])
    }

    var body: some Scene {
        WindowGroup("Parley") {
            ContentView()
                // 언어를 바꾸면 문구를 전부 다시 읽도록 화면을 새로 만든다. 진행 중인 토론은 모델이 들고 있어 끊기지 않는다.
                .id(model.language)
                .environment(model)
                .frame(minWidth: 980, minHeight: 640)
        }
        // 처음 열 때는 넉넉하게. 최소 크기로 열리면 카드와 글이 좁아 보인다.
        .defaultSize(width: 1360, height: 880)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button(L("새 토론")) { model.newSession() }
                    .keyboardShortcut("n")
            }
        }

        Settings {
            SettingsView()
                .id(model.language)
                .environment(model)
        }
    }
}

struct ContentView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        NavigationSplitView {
            SessionSidebar()
                .navigationSplitViewColumnWidth(min: 180, ideal: 220, max: 320)
        } detail: {
            SessionView(engine: model.engine)
                .id(model.engine.session.id)
        }
        .task {
            model.applyAppearance()
            DebugHooks.install(model: model, openSettings: { openSettings() })
        }
    }
}

struct SessionSidebar: View {
    @Environment(AppModel.self) private var model

    /// 언어마다 날짜 적는 법이 달라 포매터를 따로 둔다. 하나를 두 언어에 돌려 쓰지 않는다.
    private static let koreanDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ko_KR")
        formatter.dateFormat = "M월 d일 HH:mm" // l10n:ignore
        return formatter
    }()

    private static let englishDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "MMM d, HH:mm"
        return formatter
    }()

    private static func dateFormatter(for language: Language) -> DateFormatter {
        language == .english ? englishDateFormatter : koreanDateFormatter
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 9) {
                    AppMark(size: 30)
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Parley").font(.system(.title3, design: .rounded).weight(.heavy))
                        Text(L("AI 토론으로 결과물 만들기")).font(.caption2).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    ThemeMenu()
                }
                Button {
                    model.newSession()
                } label: {
                    Label(L("새 토론"), systemImage: "plus")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(BrandButtonStyle())
            }
            .padding(.horizontal, 14)
            .padding(.top, 6)
            .padding(.bottom, 12)

            HStack {
                Text(L("지난 토론"))
                    .font(.system(.caption, design: .rounded).weight(.bold))
                    .foregroundStyle(.secondary)
                Spacer()
                if !model.summaries.isEmpty {
                    Text("\(model.summaries.count)")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(Color.primary.opacity(0.07)))
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 6)

            ScrollView {
                LazyVStack(spacing: 4) {
                    if model.summaries.isEmpty {
                        VStack(spacing: 6) {
                            Image(systemName: "bubble.left.and.bubble.right")
                                .font(.title2)
                                .foregroundStyle(.tertiary)
                            Text(L("끝낸 토론이 여기에 쌓입니다"))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.top, 30)
                    }
                    ForEach(model.summaries) { summary in
                        SessionRow(summary: summary,
                                   isSelected: summary.sessionID == model.engine.session.id,
                                   date: Self.dateFormatter(for: model.language).string(from: summary.createdAt))
                    }
                }
                .padding(.horizontal, 8)
                .padding(.bottom, 10)
            }
        }
        .onChange(of: model.engine.session.phase) { _, _ in model.refreshSessions() }
    }
}

/// 앱 표식: 두 원이 겹치고, 겹친 부분이 밝게 빛난다. 앱 아이콘과 같은 모양.
struct AppMark: View {
    var size: CGFloat = 30

    var body: some View {
        let radius = size * 0.24
        let offset = size * 0.135
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: 0x262356), Color(hex: 0x0D0B1F)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
            Circle().fill(Color(hex: 0x6C7BFF)).frame(width: radius * 2, height: radius * 2).offset(x: -offset)
            Circle().fill(Color(hex: 0xA873FA)).frame(width: radius * 2, height: radius * 2).offset(x: offset)
            // 겹친 부분만 흰색으로 덮는다.
            Circle().fill(Color.white).frame(width: radius * 2, height: radius * 2).offset(x: -offset)
                .mask(Circle().frame(width: radius * 2, height: radius * 2).offset(x: offset))
        }
        .frame(width: size, height: size)
        .shadow(color: Palette.brandColor.opacity(0.35), radius: 4, y: 2)
    }
}

struct SessionRow: View {
    @Environment(AppModel.self) private var model
    let summary: SessionSummary
    let isSelected: Bool
    let date: String
    @ViewState private var hovering = false

    var body: some View {
        Button {
            model.open(summary)
        } label: {
            HStack(alignment: .top, spacing: 9) {
                Image(systemName: summary.phase.icon)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 22, height: 22)
                    .background(Circle().fill(summary.phase.tint))
                    .padding(.top, 1)
                VStack(alignment: .leading, spacing: 3) {
                    Text(summary.topic)
                        .font(.callout.weight(isSelected ? .semibold : .regular))
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    HStack(spacing: 6) {
                        Text(summary.phase.label).foregroundStyle(summary.phase.tint).fontWeight(.semibold)
                        Text(date).foregroundStyle(.secondary)
                    }
                    .font(.caption2)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(isSelected ? Palette.brandColor.opacity(0.16)
                          : hovering ? Color.primary.opacity(0.05) : Color.clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(isSelected ? Palette.brandColor.opacity(0.35) : Color.clear)
            )
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .contextMenu {
            Button(L("Finder에서 보기")) {
                NSWorkspace.shared.open(model.store.folderURL(summary.folderName))
            }
            Button(L("삭제"), role: .destructive) { model.delete(summary) }
        }
    }
}

/// 토론 한 판의 화면.
struct SessionView: View {
    @Environment(AppModel.self) private var model
    let engine: DebateEngine

    var body: some View {
        VStack(spacing: 0) {
            TopicBar(engine: engine)
            AgentStrip(engine: engine)
            Rectangle().fill(Color.primary.opacity(0.07)).frame(height: 1)
            HSplitView {
                TranscriptView(engine: engine)
                    .frame(minWidth: 420, maxWidth: .infinity, maxHeight: .infinity)
                ProposalPanel(engine: engine)
                    .frame(minWidth: 280, idealWidth: 350, maxWidth: 520, maxHeight: .infinity)
            }
            Rectangle().fill(Color.primary.opacity(0.07)).frame(height: 1)
            BottomBar(engine: engine)
        }
        .background(CanvasBackground().ignoresSafeArea())
    }
}

/// 사이드바 위의 테마 버튼. 시스템 설정, 라이트, 다크 중에서 고른다.
struct ThemeMenu: View {
    @Environment(AppModel.self) private var model

    private func icon(_ appearance: AppAppearance) -> String {
        switch appearance {
        case .system: return "circle.lefthalf.filled"
        case .light: return "sun.max.fill"
        case .dark: return "moon.fill"
        }
    }

    var body: some View {
        @Bindable var model = model
        Menu {
            Picker(L("테마"), selection: $model.settings.appearance) {
                ForEach(AppAppearance.allCases, id: \.self) { appearance in
                    Label(appearance.label, systemImage: icon(appearance)).tag(appearance)
                }
            }
            .pickerStyle(.inline)
        } label: {
            Image(systemName: icon(model.settings.appearance))
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.secondary)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(L("테마: %@", model.settings.appearance.label))
    }
}
