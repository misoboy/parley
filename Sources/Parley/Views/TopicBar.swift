import SwiftUI
import ParleyCore

/// 위쪽 영역: 시작 전에는 안건을 적는 카드, 시작 뒤에는 안건과 진행 상황.
struct TopicBar: View {
    @Environment(AppModel.self) private var model
    let engine: DebateEngine
    @ViewState private var showDetails = false

    private var session: Session { engine.session }

    var body: some View {
        Group {
            if session.phase == .idle { composer } else { header }
        }
        .padding(.horizontal, 18)
        .padding(.top, 14)
        .padding(.bottom, 10)
    }

    // MARK: 시작 전: 안건 카드

    private var canStart: Bool {
        guard !session.topic.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !session.participants.isEmpty else { return false }
        return session.participants.allSatisfy { model.agent(for: $0.kind)?.status == .ready }
    }

    private var composer: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L("오늘의 안건"))
                .font(.system(.caption, design: .rounded).weight(.bold))
                .foregroundStyle(Palette.brandColor)
                .kerning(0.8)

            TextField(L("무엇을 토론해서 만들어 낼까요?"), text: Binding(get: { session.topic }, set: { engine.setTopic($0) }),
                      axis: .vertical)
                .textFieldStyle(.plain)
                .font(.system(.title, design: .rounded).weight(.semibold))
                .lineLimit(1...3)
                .onSubmit { if canStart { engine.start() } }

            Divider().opacity(0.6)

            workspaceRow

            if showDetails {
                VStack(alignment: .leading, spacing: 8) {
                    Text(L("배경 설명")).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    TextEditor(text: Binding(get: { session.background }, set: { engine.setBackground($0) }))
                        .font(.body)
                        .frame(height: 72)
                        .scrollContentBackground(.hidden)
                        .padding(8)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color.primary.opacity(0.04)))
                }
                .transition(.opacity)
            }

            HStack(spacing: 10) {
                Button {
                    withAnimation(.easeInOut(duration: 0.18)) { showDetails.toggle() }
                } label: {
                    Label(showDetails ? L("배경 접기") : L("배경 설명 추가"),
                          systemImage: showDetails ? "chevron.up" : "text.alignleft")
                }
                .buttonStyle(SoftButtonStyle())

                HStack(spacing: 6) {
                    Image(systemName: "arrow.triangle.2.circlepath").foregroundStyle(.secondary)
                    Menu(session.isUnlimited ? L("라운드 무제한") : L("최대 %lld라운드", session.maxRounds)) {
                        ForEach([2, 3, 4, 5, 6, 8, 10, 15, 20], id: \.self) { count in
                            Button(L("최대 %lld라운드", count)) { engine.setMaxRounds(count) }
                        }
                        Divider()
                        Button(L("무제한: 합의하거나 내가 멈출 때까지")) { engine.setMaxRounds(0) }
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 3)
                .background(Capsule().fill(Color.primary.opacity(0.05)))

                Spacer()

                Button {
                    engine.start()
                } label: {
                    Label(L("토론 시작"), systemImage: "play.fill")
                }
                .buttonStyle(BrandButtonStyle())
                .keyboardShortcut(.return, modifiers: .command)
                .disabled(!canStart)
            }
        }
        .padding(18)
        .card(radius: 18)
    }

    /// 작업 폴더 줄. 폴더를 정하면 에이전트가 그 안을 읽고 토론한다.
    private var workspaceRow: some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(session.workFolder == nil ? AnyShapeStyle(Color.primary.opacity(0.06)) : AnyShapeStyle(Palette.brand))
                    .frame(width: 30, height: 30)
                Image(systemName: session.workFolder == nil ? "folder.badge.plus" : "folder.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(session.workFolder == nil ? Color.secondary : Color.white)
            }
            if let folder = session.workFolder {
                VStack(alignment: .leading, spacing: 1) {
                    Text((folder as NSString).lastPathComponent).fontWeight(.semibold)
                    Text((folder as NSString).abbreviatingWithTildeInPath)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            } else {
                VStack(alignment: .leading, spacing: 1) {
                    Text(L("작업 폴더 없음")).foregroundStyle(.secondary)
                    Text(L("폴더를 정하면 에이전트가 그 안의 코드와 문서를 읽고 토론합니다"))
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            Menu(session.workFolder == nil ? L("폴더 정하기") : L("바꾸기")) {
                let recents = model.recentWorkFolders
                if !recents.isEmpty {
                    Section(L("최근 폴더")) {
                        ForEach(recents, id: \.self) { path in
                            Button((path as NSString).abbreviatingWithTildeInPath) { model.setWorkFolder(path) }
                        }
                    }
                }
                Button(L("폴더 고르기…")) { model.pickWorkFolder() }
                if session.workFolder != nil {
                    Divider()
                    Button(L("작업 폴더 없이 진행")) { model.setWorkFolder(nil) }
                }
            }
            .fixedSize()
        }
    }

    // MARK: 진행 중: 안건과 진행 상황

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                Text(session.topic)
                    .font(.system(.title2, design: .rounded).weight(.bold))
                    .lineLimit(2)
                    .textSelection(.enabled)
                Spacer(minLength: 12)
                controls
            }

            HStack(spacing: 8) {
                Pill(text: session.phase.label, icon: session.phase.icon, tint: session.phase.tint, filled: true)

                if session.participants.count > 1 && session.round > 0 {
                    roundMeter
                    consensusMeter
                }

                if let folder = session.workFolder {
                    Pill(text: (folder as NSString).lastPathComponent, icon: "folder.fill", tint: .secondary)
                        .help(L("작업 폴더: %@", folder))
                }
                if let usage = session.totalUsage {
                    UsageBadge(usage: usage, prefix: L("전체 "))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(Color.primary.opacity(0.05)))
                }
                Spacer(minLength: 0)
            }
        }
    }

    /// 라운드 진행을 칸으로 보여 준다.
    private var roundMeter: some View {
        let current = session.isUnlimited ? max(session.round, 1) : min(max(session.round, 1), session.maxRounds)
        return HStack(spacing: 6) {
            if session.isUnlimited {
                Text(L("라운드 %lld", current))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Image(systemName: "infinity")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Palette.brandColor)
                    .help(L("라운드 제한 없이 합의하거나 멈출 때까지 진행합니다"))
            } else {
                Text(L("라운드 %lld/%lld", current, session.maxRounds))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                HStack(spacing: 3) {
                    ForEach(1...min(session.maxRounds, 12), id: \.self) { round in
                        Capsule()
                            .fill(round <= current ? AnyShapeStyle(Palette.brand) : AnyShapeStyle(Color.primary.opacity(0.12)))
                            .frame(width: 14, height: 5)
                    }
                }
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(Capsule().fill(Color.primary.opacity(0.05)))
    }

    /// 참가자별 입장을 점으로 보여 준다.
    private var consensusMeter: some View {
        let agreed = session.participants.filter { $0.stance == .agree }.count
        return HStack(spacing: 6) {
            Text(L("동의 %lld/%lld", agreed, session.participants.count))
                .font(.caption.weight(.semibold))
                .foregroundStyle(agreed == session.participants.count ? Palette.agree : .secondary)
            HStack(spacing: 3) {
                ForEach(session.participants) { participant in
                    Circle()
                        .fill(dotColor(participant.stance))
                        .frame(width: 8, height: 8)
                        .help("\(participant.name)")
                }
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(Capsule().fill(Color.primary.opacity(0.05)))
    }

    private func dotColor(_ stance: Stance) -> Color {
        switch stance {
        case .agree: return Palette.agree
        case .object: return Palette.object
        case .drafted, .none: return Color.primary.opacity(0.18)
        }
    }

    @ViewBuilder
    private var controls: some View {
        HStack(spacing: 8) {
            switch session.phase {
            case .running:
                Button {
                    engine.pause()
                } label: {
                    Label(engine.pauseRequested ? L("발언 끝나면 멈춤") : L("일시정지", context: "button"), systemImage: "pause.fill")
                }
                .buttonStyle(SoftButtonStyle())
                .disabled(engine.pauseRequested)
                stopButton
            case .finalizing, .needsUser:
                stopButton
            case .paused, .stopped:
                Button {
                    engine.resume()
                } label: {
                    Label(L("이어서 진행"), systemImage: "play.fill")
                }
                .buttonStyle(BrandButtonStyle())
                .disabled(session.participants.isEmpty)
            case .idle, .done, .awaitingApproval:
                EmptyView()
            }

            if let folder = session.folderName {
                Button {
                    NSWorkspace.shared.open(model.store.folderURL(folder))
                } label: {
                    Image(systemName: "folder")
                }
                .buttonStyle(SoftButtonStyle())
                .help(L("저장 폴더 열기"))
            }
        }
    }

    private var stopButton: some View {
        Button {
            engine.stop()
        } label: {
            Label(L("정지"), systemImage: "stop.fill")
        }
        .buttonStyle(SoftButtonStyle(tint: .red))
        .help(L("진행 중인 발언까지 바로 끊습니다"))
    }
}
