import SwiftUI
import ParleyCore

/// 오른쪽 칸: 합의 상황, 결과물, 현재 기준 합의안, 참가자별 입장과 쟁점, 사회자 결정.
struct ProposalPanel: View {
    let engine: DebateEngine

    private var session: Session { engine.session }

    /// 사용자가 직접 접거나 편 칸. 없으면 기본값을 따른다.
    @ViewState private var expandedOverride: [String: Bool] = [:]

    private func isExpanded(_ key: String) -> Bool {
        if let chosen = expandedOverride[key] { return chosen }
        // 결과물이 나온 뒤에는 합의안이 같은 내용의 앞 단계라서 접어 둔다.
        if key == "proposal" { return session.goalDocument == nil }
        return true
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if session.participants.count > 1 && session.round > 0 {
                    consensusCard
                }

                if let document = session.goalDocument {
                    section("document", session.phase == .done ? L("최종 결과물") : L("결과물 초안"), icon: "doc.text.fill",
                            tint: Palette.agree, badge: session.phase == .done ? L("저장됨") : L("승인 전"), copyText: document) {
                        MarkdownText(document).textSelection(.enabled)
                    }
                }

                section("proposal", L("현재 합의안"), icon: "target", tint: Palette.brandColor,
                        badge: session.proposalAuthor.map { L("%@ 제안", $0) }, copyText: session.currentProposal) {
                    if let proposal = session.currentProposal {
                        MarkdownText(proposal).textSelection(.enabled)
                    } else {
                        Text(session.round == 0 ? L("토론을 시작하면 지금까지 모인 합의안이 여기에 나타납니다.")
                             : L("아직 기준 합의안이 없습니다. 각자의 초안을 종합하는 중입니다."))
                            .foregroundStyle(.secondary)
                    }
                }

                if session.participants.count == 1, let solo = session.participants.first, !solo.openIssues.isEmpty {
                    section("solo", L("확인이 필요한 점"), icon: "questionmark.bubble.fill", tint: Palette.propose) {
                        ForEach(solo.openIssues, id: \.self) { issue in
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                Image(systemName: "questionmark.circle.fill").foregroundStyle(Palette.propose).font(.caption)
                                Text(issue).font(.callout)
                            }
                        }
                    }
                }

                if !session.rulings.isEmpty {
                    section("rulings", L("사회자 결정"), icon: "checkmark.seal.fill", tint: Palette.rulingColor) {
                        ForEach(Array(session.rulings.enumerated()), id: \.offset) { index, ruling in
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text("\(index + 1)")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(.white)
                                    .frame(width: 18, height: 18)
                                    .background(Circle().fill(Palette.ruling))
                                Text(ruling)
                            }
                        }
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// 누가 동의했고 누가 이견인지를 한눈에 보여 주는 카드.
    private var consensusCard: some View {
        let agreed = session.participants.filter { $0.stance == .agree }.count
        let total = session.participants.count
        let all = session.hasConsensus
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                ZStack {
                    Circle().stroke(Color.primary.opacity(0.08), lineWidth: 6)
                    Circle()
                        .trim(from: 0, to: total == 0 ? 0 : CGFloat(agreed) / CGFloat(total))
                        .stroke(all ? AnyShapeStyle(Palette.agree) : AnyShapeStyle(Palette.brand),
                                style: StrokeStyle(lineWidth: 6, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .animation(.easeInOut(duration: 0.4), value: agreed)
                    Text("\(agreed)/\(total)")
                        .font(.system(.callout, design: .rounded).weight(.bold))
                }
                .frame(width: 52, height: 52)

                VStack(alignment: .leading, spacing: 2) {
                    Text(all ? L("전원 합의") : agreed == 0 ? L("합의 전") : L("합의 진행 중"))
                        .font(.system(.title3, design: .rounded).weight(.bold))
                        .foregroundStyle(all ? Palette.agree : Color.primary)
                    Text(all ? L("모두가 같은 합의안에 동의했습니다") : L("전원이 같은 합의안에 동의하면 합의입니다"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }

            VStack(alignment: .leading, spacing: 8) {
                ForEach(session.participants) { participant in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 8) {
                            AgentAvatar(name: participant.name, colorIndex: participant.colorIndex, size: 22)
                            Text(participant.name).fontWeight(.medium)
                            Spacer()
                            stancePill(participant.stance)
                        }
                        ForEach(participant.openIssues, id: \.self) { issue in
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                Image(systemName: "exclamationmark.bubble.fill")
                                    .font(.caption2)
                                    .foregroundStyle(Palette.object)
                                Text(issue).font(.callout)
                            }
                            .padding(.leading, 38)
                        }
                    }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(highlight: all ? Palette.agree : nil)
    }

    /// 제목 줄을 누르면 접히는 칸. `copyText`가 있으면 복사 버튼이 붙고, 접힌 동안에는 앞부분만 보인다.
    private func section<Content: View>(_ key: String, _ title: String, icon: String, tint: Color, badge: String? = nil,
                                        copyText: String? = nil,
                                        @ViewBuilder content: () -> Content) -> some View {
        let expanded = isExpanded(key)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Button {
                    expandedOverride[key] = !expanded
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: icon)
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 24, height: 24)
                            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(tint))
                        Text(title).font(.system(.headline, design: .rounded))
                        Image(systemName: "chevron.right")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.secondary)
                            .rotationEffect(.degrees(expanded ? 90 : 0))
                        Spacer(minLength: 4)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(expanded ? L("접기") : L("펼치기"))
                if let badge { Pill(text: badge, tint: tint) }
                if let copyText, !copyText.isEmpty { CopyButton(text: copyText) }
            }
            if expanded {
                VStack(alignment: .leading, spacing: 8) { content() }
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else if let copyText, !copyText.isEmpty {
                Text(Self.preview(of: copyText))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    /// 접힌 칸에 보일 앞부분. 마크다운 기호를 걷어 낸 첫 몇 줄.
    static func preview(of text: String) -> String {
        text.split(separator: "\n")
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "#*-> `|").union(.whitespaces)) }
            .filter { !$0.isEmpty }
            .prefix(3)
            .joined(separator: " ")
    }

    @ViewBuilder
    private func stancePill(_ stance: Stance) -> some View {
        switch stance {
        case .agree: Pill(text: L("동의"), icon: "checkmark.circle.fill", tint: Palette.agree)
        case .object: Pill(text: L("이견"), icon: "exclamationmark.bubble.fill", tint: Palette.object)
        case .drafted: Pill(text: L("초안 제시"), icon: "doc.text.fill", tint: Palette.propose)
        case .none: Pill(text: L("아직 답 없음"), tint: .secondary)
        }
    }
}
