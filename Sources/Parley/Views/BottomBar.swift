import SwiftUI
import ParleyCore

/// 아래쪽 영역. 진행 상태에 따라 끼어들기, 중재와 결정, 문서 승인으로 바뀐다.
struct BottomBar: View {
    @Environment(AppModel.self) private var model
    let engine: DebateEngine
    @ViewState private var text = ""
    @ViewState private var extraRounds = 2

    private var session: Session { engine.session }
    private var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        Group {
            switch session.phase {
            case .idle:
                idleHint
            case .running:
                interjectBar(placeholder: L("끼어들기: 각 에이전트의 다음 차례에 전달됩니다"))
            case .paused, .stopped:
                pausedBar
            case .needsUser:
                attentionBar
            case .finalizing:
                HStack(spacing: 10) {
                    TypingDots(color: Palette.brandColor)
                    Text(L("결과물을 쓰고 서로 확인하는 중입니다")).fontWeight(.medium)
                    Spacer()
                }
                .padding(.horizontal, 4)
            case .awaitingApproval:
                approvalBar
            case .done:
                doneBar
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
    }

    // MARK: 입력창

    private func inputField(_ placeholder: String, lines: ClosedRange<Int> = 1...4,
                            onSubmit: @escaping () -> Void = {}) -> some View {
        TextField(placeholder, text: $text, axis: .vertical)
            .textFieldStyle(.plain)
            .lineLimit(lines)
            .padding(.horizontal, 13)
            .padding(.vertical, 9)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor)))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.10)))
            .onSubmit(onSubmit)
    }

    // MARK: 시작 전

    private var idleHint: some View {
        HStack(spacing: 8) {
            let blocked = session.participants.compactMap { participant -> String? in
                guard let agent = model.agent(for: participant.kind), agent.status != .ready else { return nil }
                return "\(participant.name): \(agent.status.label). \(agent.hint ?? "")"
            }
            if let first = blocked.first {
                Label(first, systemImage: "exclamationmark.triangle.fill").foregroundStyle(Palette.rulingColor)
            } else if session.participants.isEmpty {
                Text(model.isDetecting ? L("설치된 에이전트를 찾는 중입니다") : L("+ 버튼으로 에이전트를 넣어 주세요"))
                    .foregroundStyle(.secondary)
            } else if session.workFolder != nil,
                      case let blind = session.participants.filter({ !engine.canReadWorkspace($0) }), !blind.isEmpty {
                Label(L("작업 폴더를 읽지 못하는 참가자: %@. 다른 참가자가 인용한 내용만 보고 판단합니다.", blind.map(\.name).joined(separator: ", ")),
                      systemImage: "eye.slash.fill")
                    .foregroundStyle(Palette.rulingColor)
            } else {
                Image(systemName: "keyboard").foregroundStyle(.tertiary)
                Text(L("⌘↩ 로 시작합니다. 에이전트는 + 버튼으로 더 넣을 수 있습니다."))
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .font(.callout)
    }

    // MARK: 진행 중

    private func interjectBar(placeholder: String) -> some View {
        HStack(spacing: 10) {
            ModeratorAvatar(size: 28)
            inputField(placeholder, onSubmit: sendInterjection)
            Button(action: sendInterjection) {
                Image(systemName: "arrow.up")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 32, height: 32)
                    .background(Circle().fill(Palette.brand))
                    .opacity(trimmed.isEmpty ? 0.35 : 1)
            }
            .buttonStyle(.plain)
            .disabled(trimmed.isEmpty)
            .help(L("보내기"))
        }
    }

    private func sendInterjection() {
        guard !trimmed.isEmpty else { return }
        engine.interject(trimmed)
        text = ""
    }

    private var pausedBar: some View {
        VStack(alignment: .leading, spacing: 10) {
            interjectBar(placeholder: L("남길 말이 있으면 적어 두세요. 이어서 진행하면 전달됩니다"))
            HStack(spacing: 8) {
                Label(session.phase == .stopped ? L("토론을 중단했습니다") : L("잠시 멈췄습니다"),
                      systemImage: session.phase.icon)
                    .foregroundStyle(.secondary)
                Spacer()
                Button(L("여기서 마무리하고 결과물 쓰기")) { engine.finishNow() }
                    .buttonStyle(SoftButtonStyle())
                    .disabled(session.round == 0 || engine.isRunning)
                Button {
                    engine.resume()
                } label: {
                    Label(L("이어서 진행"), systemImage: "play.fill")
                }
                .buttonStyle(BrandButtonStyle())
                .disabled(session.participants.isEmpty)
            }
        }
    }

    // MARK: 사회자 차례

    @ViewBuilder
    private var attentionBar: some View {
        let reason = session.attention ?? .maxRounds
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "hand.raised.fill")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(Palette.ruling))
                VStack(alignment: .leading, spacing: 1) {
                    Text(L("사회자 차례"))
                        .font(.system(.caption, design: .rounded).weight(.bold))
                        .foregroundStyle(Palette.rulingColor)
                    Text(reason.title).font(.system(.title3, design: .rounded).weight(.bold))
                }
                Spacer()
            }

            switch reason {
            case .soloReview:
                soloReview
            case .agentFailed:
                agentFailed
            case .maxRounds, .repeatedIssues:
                deadlock
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
                .shadow(color: Palette.rulingColor.opacity(0.25), radius: 10, y: 2)
        )
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
            .strokeBorder(Palette.rulingColor.opacity(0.55), lineWidth: 1.5))
    }

    private var soloReview: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L("고칠 점을 적어 보내거나, 지금 합의안으로 확정하세요. + 버튼으로 다른 에이전트를 불러 토론시킬 수도 있습니다."))
                .font(.callout)
                .foregroundStyle(.secondary)
            inputField(L("의견이나 답을 적어 주세요"), lines: 1...5, onSubmit: sendModeration)
            HStack(spacing: 8) {
                Spacer()
                Button(L("이대로 확정")) { engine.finishNow() }
                    .buttonStyle(SoftButtonStyle(tint: Palette.agree))
                    .disabled(session.currentProposal == nil)
                Button {
                    sendModeration()
                } label: {
                    Label(session.participants.count > 1 ? L("토론 시작") : L("의견 보내기"), systemImage: "paperplane.fill")
                }
                .buttonStyle(BrandButtonStyle())
                .disabled(trimmed.isEmpty && session.participants.count == 1)
            }
        }
    }

    private var agentFailed: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L("오류 내용은 위 발언에 표시돼 있습니다. 로그인이나 설치 상태를 확인한 뒤 다시 시도하거나, 카드의 … 메뉴에서 그 에이전트를 내보내고 계속하세요."))
                .font(.callout)
                .foregroundStyle(.secondary)
            HStack(spacing: 8) {
                Spacer()
                Button(L("다시 감지")) { Task { await model.detect() } }
                    .buttonStyle(SoftButtonStyle())
                Button(L("여기서 마무리하고 결과물 쓰기")) { engine.finishNow() }
                    .buttonStyle(SoftButtonStyle())
                    .disabled(session.round == 0)
                Button {
                    engine.continueDebate(extraRounds: 0)
                } label: {
                    Label(L("다시 시도"), systemImage: "arrow.clockwise")
                }
                .buttonStyle(BrandButtonStyle())
                .disabled(session.participants.isEmpty)
            }
        }
    }

    private var deadlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            let issues = session.openIssuesByParticipant
            if !issues.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(issues, id: \.name) { item in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(item.name)
                                .font(.callout.weight(.bold))
                                .foregroundStyle(Palette.object)
                            Text(item.issues.joined(separator: " / ")).font(.callout)
                        }
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Palette.object.opacity(0.10)))
            }

            inputField(L("중재 의견이나 결정을 적어 주세요"), lines: 2...6)

            HStack(spacing: 8) {
                if session.isUnlimited {
                    Label(L("라운드 무제한"), systemImage: "infinity")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                } else {
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.triangle.2.circlepath").foregroundStyle(.secondary)
                        Stepper(L("%lld라운드 더", extraRounds), value: $extraRounds, in: 1...10).fixedSize()
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Color.primary.opacity(0.05)))
                }

                Spacer()

                Button(L("마무리")) { engine.finishNow() }
                    .buttonStyle(SoftButtonStyle())
                    .help(L("남은 이견을 기록하고 결과물을 씁니다"))
                Button(L("그냥 계속")) { engine.continueDebate(extraRounds: extraRounds) }
                    .buttonStyle(SoftButtonStyle())
                    .help(L("의견 없이 라운드만 더 줍니다"))
                Button {
                    sendModeration()
                } label: {
                    Label(L("중재"), systemImage: "bubble.left.and.bubble.right.fill")
                }
                .buttonStyle(BrandButtonStyle())
                .disabled(trimmed.isEmpty)
                .help(L("방향을 제시하고 토론을 이어 갑니다"))
                Button {
                    engine.rule(trimmed, extraRounds: extraRounds)
                    text = ""
                } label: {
                    Label(L("결정"), systemImage: "checkmark.seal.fill")
                }
                .buttonStyle(BrandButtonStyle(gradient: Palette.ruling))
                .disabled(trimmed.isEmpty)
                .help(L("구속력 있는 결정으로 기록하고, 에이전트는 그 위에서 마무리합니다"))
            }
        }
    }

    private func sendModeration() {
        if trimmed.isEmpty {
            engine.continueDebate(extraRounds: extraRounds)
        } else {
            engine.moderate(trimmed, extraRounds: extraRounds)
        }
        text = ""
    }

    // MARK: 문서 승인

    private var approvalBar: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "doc.text.magnifyingglass")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(Palette.agree))
                VStack(alignment: .leading, spacing: 1) {
                    Text(L("마지막 확인"))
                        .font(.system(.caption, design: .rounded).weight(.bold))
                        .foregroundStyle(Palette.agree)
                    Text(L("오른쪽의 결과물을 확인해 주세요"))
                        .font(.system(.title3, design: .rounded).weight(.bold))
                }
                Spacer()
                Button {
                    engine.requestRevision(Prompts.plainRewriteRequest(language: session.resolvedLanguage))
                } label: {
                    Label(L("쉬운 말로 다시 쓰기"), systemImage: "text.bubble")
                }
                .buttonStyle(SoftButtonStyle())
                .help(L("전문 용어와 코드 이름을 풀어서, 처음 읽는 사람도 이해할 수 있게 다시 씁니다"))
            }
            HStack(spacing: 8) {
                inputField(L("고칠 점이 있으면 적어 주세요"))
                Button(L("수정 요청")) {
                    engine.requestRevision(trimmed)
                    text = ""
                }
                .buttonStyle(SoftButtonStyle())
                .disabled(trimmed.isEmpty)
                Button {
                    engine.approveDocument()
                } label: {
                    Label(L("승인하고 저장"), systemImage: "checkmark")
                }
                .buttonStyle(BrandButtonStyle(gradient: LinearGradient(colors: [Color(hex: 0x22C55E), Color(hex: 0x14B8A6)],
                                                                       startPoint: .topLeading, endPoint: .bottomTrailing)))
            }
        }
        .padding(14)
        .card(radius: 16, highlight: Palette.agree.opacity(0.7))
    }

    private var doneBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark.seal.fill").font(.title3).foregroundStyle(Palette.agree)
            VStack(alignment: .leading, spacing: 1) {
                Text(L("결과물을 저장했습니다")).fontWeight(.semibold)
                if let folder = session.folderName {
                    Text((model.store.folderURL(folder).path as NSString).abbreviatingWithTildeInPath)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .textSelection(.enabled)
                }
            }
            Spacer()
            if let document = session.goalDocument {
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(document, forType: .string)
                } label: {
                    Label(L("결과물 복사"), systemImage: "doc.on.doc")
                }
                .buttonStyle(SoftButtonStyle())
            }
            if let folder = session.folderName {
                Button(L("결과물 열기")) {
                    NSWorkspace.shared.open(model.store.resultURL(folder))
                }
                .buttonStyle(SoftButtonStyle())
                Button(L("폴더 열기")) { NSWorkspace.shared.open(model.store.folderURL(folder)) }
                    .buttonStyle(SoftButtonStyle())
            }
            Button {
                model.newSession()
            } label: {
                Label(L("새 토론"), systemImage: "plus")
            }
            .buttonStyle(BrandButtonStyle())
        }
    }
}
