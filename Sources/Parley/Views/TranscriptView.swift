import SwiftUI
import ParleyCore

/// 발언 타임라인. 새 글이 오면 맨 아래로 따라간다.
struct TranscriptView: View {
    let engine: DebateEngine

    private var messages: [Message] { engine.session.messages }
    private var showRounds: Bool { engine.session.participants.count > 1 }

    var body: some View {
        if messages.isEmpty {
            EmptyTranscript(engine: engine)
        } else {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 14) {
                        ForEach(Array(messages.enumerated()), id: \.element.id) { index, message in
                            if showRounds, let round = roundStarting(at: index) {
                                RoundDivider(round: round)
                            }
                            MessageRow(message: message, colorIndex: colorIndex(for: message))
                                .id(message.id)
                        }
                        Color.clear.frame(height: 1).id("bottom")
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 14)
                }
                .onChange(of: messages.count) { _, _ in scrollToBottom(proxy) }
                .onChange(of: messages.last?.text.count) { _, _ in scrollToBottom(proxy, animated: false) }
                .onAppear { scrollToBottom(proxy, animated: false) }
            }
        }
    }

    /// 이 위치의 발언이 새 라운드의 첫 발언이면 그 라운드 번호.
    private func roundStarting(at index: Int) -> Int? {
        let message = messages[index]
        guard message.kind == .statement, message.round > 0 else { return nil }
        let previous = messages[..<index].last { $0.kind == .statement }
        return previous?.round == message.round ? nil : message.round
    }

    private func scrollToBottom(_ proxy: ScrollViewProxy, animated: Bool = true) {
        if animated {
            withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo("bottom", anchor: .bottom) }
        } else {
            proxy.scrollTo("bottom", anchor: .bottom)
        }
    }

    private func colorIndex(for message: Message) -> Int {
        guard let id = message.participantID,
              let participant = engine.session.participants.first(where: { $0.id == id }) else { return 7 }
        return participant.colorIndex
    }
}

/// 시작 전 화면: 참가자 얼굴과 진행 순서를 보여 준다.
struct EmptyTranscript: View {
    let engine: DebateEngine

    private var participants: [Participant] { engine.session.participants }

    var body: some View {
        // 창이 작으면 넘치지 않고 스크롤되게, 크면 가운데 오게 한다.
        GeometryReader { proxy in
            ScrollView {
                content
                    .padding(28)
                    .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
        }
    }

    private var content: some View {
        VStack(spacing: 22) {
            HStack(spacing: -12) {
                ForEach(participants.prefix(6)) { participant in
                    AgentAvatar(name: participant.name, colorIndex: participant.colorIndex, size: 54)
                        .overlay(Circle().stroke(Color(nsColor: .windowBackgroundColor), lineWidth: 3).padding(4))
                }
                ModeratorAvatar(size: 54)
                    .overlay(Circle().stroke(Color(nsColor: .windowBackgroundColor), lineWidth: 3).padding(4))
            }

            VStack(spacing: 6) {
                Text(participants.count > 1 ? L("토론할 준비가 됐어요") : L("함께 결과물을 다듬어요"))
                    .font(.system(.title, design: .rounded).weight(.bold))
                Text(participants.count > 1
                     ? L("에이전트들이 서로 검증하고 보완하며 완성도 높은 결과물을 만듭니다. 막히면 사회자인 당신이 정합니다.")
                     : L("에이전트가 하나면 당신과 주고받으며 결과물을 다듬습니다. + 로 더 넣으면 서로 토론합니다."))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: 460)
                    .fixedSize(horizontal: false, vertical: true)
            }

            // 넓으면 한 줄에 넷, 좁으면 두 줄로 나눈다.
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(1...4, id: \.self) { step($0).frame(width: 168) }
                }
                VStack(spacing: 12) {
                    HStack(alignment: .top, spacing: 12) { step(1).frame(width: 190); step(2).frame(width: 190) }
                    HStack(alignment: .top, spacing: 12) { step(3).frame(width: 190); step(4).frame(width: 190) }
                }
            }
        }
    }

    private func step(_ number: Int) -> some View {
        switch number {
        case 1: return step(1, "square.and.pencil", L("각자 초안"), L("서로의 답을 보지 않고 동시에 첫 안을 냅니다"))
        case 2: return step(2, "arrow.left.arrow.right", L("교차 토론"), L("서로의 안을 검증하고 고쳐 하나로 모읍니다"))
        case 3: return step(3, "hand.raised.fill", L("사회자 중재"), L("합의가 안 되면 당신이 중재하거나 결정합니다"))
        default: return step(4, "doc.text.fill", L("최종 결과물"), L("다듬은 결론과 방안을 문서로 저장합니다"))
        }
    }

    private func step(_ number: Int, _ icon: String, _ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 32, height: 32)
                    .background(Circle().fill(Palette.gradient(number - 1)))
                Spacer()
                Text("\(number)")
                    .font(.system(.title3, design: .rounded).weight(.heavy))
                    .foregroundStyle(Color.primary.opacity(0.12))
            }
            Text(title).font(.system(.headline, design: .rounded)).lineLimit(1).minimumScaleFactor(0.8)
            Text(detail)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .card()
    }
}

/// 발언을 시작한 뒤 흐른 시간. 오래 걸리는 차례가 멈춘 것처럼 보이지 않게 한다.
struct ElapsedText: View {
    let since: Date

    var body: some View {
        TimelineView(.periodic(from: since, by: 1)) { context in
            let seconds = max(0, Int(context.date.timeIntervalSince(since)))
            Text(seconds < 60 ? L("%lld초", seconds) : L("%lld분 %02lld초", seconds / 60, seconds % 60))
                .font(.caption.weight(.medium))
                .monospacedDigit()
                .foregroundStyle(.tertiary)
        }
    }
}

struct RoundDivider: View {
    let round: Int

    var body: some View {
        HStack(spacing: 10) {
            line
            Text(round == 1 ? L("1라운드  각자 초안") : L("%lld라운드", round))
                .font(.system(.caption, design: .rounded).weight(.bold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 3)
                .background(Capsule().fill(Color.primary.opacity(0.06)))
            line
        }
        .padding(.vertical, 2)
    }

    private var line: some View {
        Rectangle().fill(Color.primary.opacity(0.08)).frame(height: 1)
    }
}

struct MessageRow: View {
    let message: Message
    let colorIndex: Int
    @ViewState private var showProposal = false

    private var color: Color { Palette.color(colorIndex) }

    var body: some View {
        switch message.kind {
        case .statement: statement
        case .moderation: moderatorBubble(ruling: false)
        case .ruling: moderatorBubble(ruling: true)
        case .system: systemNote
        case .document: documentNote
        }
    }

    // MARK: 에이전트 발언

    private var statement: some View {
        HStack(alignment: .top, spacing: 8) {
            AgentAvatar(name: message.speakerName, colorIndex: colorIndex, size: 32, isActive: message.isStreaming)

            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Text(message.speakerName)
                        .font(.system(.subheadline, design: .rounded).weight(.bold))
                        .foregroundStyle(color)
                    if let status = message.verdict?.status {
                        Pill(text: status.label, icon: status.icon, tint: status.tint)
                    }
                    Spacer(minLength: 0)
                }

                if !message.text.isEmpty {
                    MarkdownText(message.text).textSelection(.enabled)
                }

                if message.isStreaming {
                    HStack(spacing: 8) {
                        TypingDots(color: color)
                        Text(message.activity ?? (message.text.isEmpty ? L("생각 중") : L("쓰는 중")))
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        ElapsedText(since: message.date)
                    }
                }

                if let issues = message.verdict?.openIssues, !issues.isEmpty {
                    VStack(alignment: .leading, spacing: 5) {
                        ForEach(issues, id: \.self) { issue in
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                Image(systemName: "exclamationmark.bubble.fill")
                                    .font(.caption)
                                    .foregroundStyle(Palette.object)
                                Text(issue).font(.callout)
                            }
                        }
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Palette.object.opacity(0.10)))
                }

                if let proposal = message.verdict?.proposal {
                    if message.text.isEmpty {
                        // 본문 없이 합의안만 낸 발언은 접지 않고 바로 보여 준다.
                        proposalBox(proposal)
                    } else {
                        VStack(alignment: .leading, spacing: 8) {
                            Button {
                                withAnimation(.easeInOut(duration: 0.18)) { showProposal.toggle() }
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: "target")
                                    Text(showProposal ? L("합의안 접기") : L("이 발언의 합의안 보기"))
                                    Image(systemName: showProposal ? "chevron.up" : "chevron.down")
                                        .font(.system(size: 9, weight: .bold))
                                }
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(color)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .background(Capsule().fill(color.opacity(0.12)))
                                .contentShape(Capsule())
                            }
                            .buttonStyle(.plain)
                            if showProposal { proposalBox(proposal) }
                        }
                    }
                }
            }
            .padding(13)
            .frame(maxWidth: 760, alignment: .leading)
            .background(
                UnevenRoundedRectangle(topLeadingRadius: 4, bottomLeadingRadius: 16,
                                       bottomTrailingRadius: 16, topTrailingRadius: 16, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor))
                    .shadow(color: .black.opacity(0.06), radius: 4, y: 1)
            )
            .overlay(
                UnevenRoundedRectangle(topLeadingRadius: 4, bottomLeadingRadius: 16,
                                       bottomTrailingRadius: 16, topTrailingRadius: 16, style: .continuous)
                    .strokeBorder(color.opacity(message.isStreaming ? 0.6 : 0.18), lineWidth: message.isStreaming ? 1.5 : 1)
            )

            Spacer(minLength: 30)
        }
    }

    private func proposalBox(_ proposal: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            RoundedRectangle(cornerRadius: 2).fill(Palette.gradient(colorIndex)).frame(width: 3)
            MarkdownText(proposal).textSelection(.enabled)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(color.opacity(0.07)))
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: 사회자

    private func moderatorBubble(ruling: Bool) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Spacer(minLength: 80)
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 5) {
                    Image(systemName: ruling ? "checkmark.seal.fill" : "person.fill").font(.caption)
                    Text(ruling ? L("사회자 결정") : message.speakerName)
                        .font(.system(.caption, design: .rounded).weight(.bold))
                    if ruling {
                        Text(L("구속력 있음"))
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(Color.white.opacity(0.25)))
                    }
                }
                .opacity(0.92)
                Text(message.text).textSelection(.enabled)
            }
            .foregroundStyle(.white)
            .padding(12)
            .frame(maxWidth: 560, alignment: .leading)
            .background(
                UnevenRoundedRectangle(topLeadingRadius: 16, bottomLeadingRadius: 16,
                                       bottomTrailingRadius: 16, topTrailingRadius: 4, style: .continuous)
                    .fill(ruling ? Palette.ruling : Palette.brand)
                    .shadow(color: (ruling ? Palette.rulingColor : Palette.brandColor).opacity(0.3), radius: 6, y: 2)
            )
            ModeratorAvatar(size: 32, ruling: ruling)
        }
    }

    // MARK: 안내

    /// 합의를 알리는 안내인지. 안내 글은 토론 언어로 저장되므로 두 언어를 모두 본다.
    private var isConsensusNote: Bool {
        if message.text.contains("합의") { return true } // l10n:ignore
        let lowered = message.text.lowercased()
        return lowered.contains("agreed") || lowered.contains("consensus")
    }

    private var systemNote: some View {
        HStack(spacing: 6) {
            Image(systemName: isConsensusNote ? "checkmark.seal.fill" : "info.circle.fill")
                .foregroundStyle(isConsensusNote ? Palette.agree : .secondary)
            Text(message.text)
        }
        .font(.callout.weight(.medium))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
        .background(Capsule().fill(Color.primary.opacity(0.05)))
        .frame(maxWidth: .infinity, alignment: .center)
    }

    private var documentNote: some View {
        HStack(spacing: 7) {
            if message.isStreaming {
                TypingDots(color: color)
                Text(L("결과물 작성 중 (서기 %@)", message.speakerName))
            } else {
                Image(systemName: "doc.text.fill").foregroundStyle(color)
                Text(L("결과물이 나왔습니다 (서기 %@). 오른쪽에서 확인하세요.", message.speakerName))
            }
        }
        .font(.callout.weight(.medium))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
        .background(Capsule().fill(color.opacity(0.08)))
        .frame(maxWidth: .infinity, alignment: .center)
    }
}

/// 제목, 목록, 굵은 글씨 정도만 다루는 가벼운 마크다운 표시.
struct MarkdownText: View {
    private let blocks: [Block]

    private struct Block: Identifiable {
        enum Kind { case heading(Int), bullet, numbered(String), paragraph, code, spacer }
        let id: Int
        let kind: Kind
        let text: String
    }

    init(_ source: String) {
        var result: [Block] = []
        var inCode = false
        var codeLines: [String] = []
        var index = 0
        func add(_ kind: Block.Kind, _ text: String) {
            result.append(Block(id: index, kind: kind, text: text))
            index += 1
        }
        for raw in source.components(separatedBy: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("```") {
                if inCode {
                    add(.code, codeLines.joined(separator: "\n"))
                    codeLines = []
                }
                inCode.toggle()
                continue
            }
            if inCode {
                codeLines.append(raw)
                continue
            }
            if line.isEmpty {
                if case .spacer? = result.last?.kind { continue }
                add(.spacer, "")
            } else if let level = Self.headingLevel(line) {
                add(.heading(level), String(line.drop { $0 == "#" }).trimmingCharacters(in: .whitespaces))
            } else if line.hasPrefix("- ") || line.hasPrefix("* ") || line.hasPrefix("• ") {
                add(.bullet, String(line.dropFirst(2)))
            } else if let (marker, rest) = Self.numbered(line) {
                add(.numbered(marker), rest)
            } else {
                add(.paragraph, line)
            }
        }
        if inCode && !codeLines.isEmpty { add(.code, codeLines.joined(separator: "\n")) }
        while case .spacer? = result.last?.kind { result.removeLast() }
        blocks = result
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            ForEach(blocks) { block in
                switch block.kind {
                case .heading(let level):
                    Text(Self.inline(block.text))
                        .font(level <= 1 ? .system(.title2, design: .rounded).bold()
                              : level == 2 ? .system(.title3, design: .rounded).bold()
                              : .system(.headline, design: .rounded))
                        .padding(.top, level <= 2 ? 6 : 3)
                case .bullet:
                    HStack(alignment: .firstTextBaseline, spacing: 7) {
                        Circle().fill(Color.secondary).frame(width: 4, height: 4).offset(y: -3)
                        Text(Self.inline(block.text)).lineSpacing(2)
                    }
                case .numbered(let marker):
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(marker).monospacedDigit().foregroundStyle(.secondary)
                        Text(Self.inline(block.text)).lineSpacing(2)
                    }
                case .paragraph:
                    Text(Self.inline(block.text)).lineSpacing(2)
                case .code:
                    Text(block.text)
                        .font(.system(.callout, design: .monospaced))
                        .padding(9)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.primary.opacity(0.06)))
                case .spacer:
                    Color.clear.frame(height: 3)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private static func headingLevel(_ line: String) -> Int? {
        let hashes = line.prefix { $0 == "#" }.count
        guard hashes >= 1, hashes <= 6, line.dropFirst(hashes).hasPrefix(" ") else { return nil }
        return hashes
    }

    private static func numbered(_ line: String) -> (String, String)? {
        let digits = line.prefix { $0.isNumber }
        guard !digits.isEmpty, digits.count <= 3 else { return nil }
        let rest = line.dropFirst(digits.count)
        guard rest.hasPrefix(". ") || rest.hasPrefix(") ") else { return nil }
        return (String(digits) + ".", String(rest.dropFirst(2)))
    }

    private static func inline(_ text: String) -> AttributedString {
        // 표준 규칙은 "**(월, 금)**을"처럼 닫는 별표 앞이 문장부호이고 뒤가 글자면 굵게로 보지 않는다.
        // 한국어에서는 조사가 바로 붙어 흔한 모양이라, 별표 두 개로 직접 나눠 굵게 만든다.
        let parts = text.components(separatedBy: "**")
        guard parts.count >= 3, parts.count % 2 == 1 else { return parseInline(text) }
        var result = AttributedString()
        for (index, part) in parts.enumerated() where !part.isEmpty {
            var piece = parseInline(part)
            if index % 2 == 1 {
                for run in piece.runs {
                    piece[run.range].inlinePresentationIntent =
                        (run.inlinePresentationIntent ?? []).union(.stronglyEmphasized)
                }
            }
            result += piece
        }
        return result
    }

    private static func parseInline(_ text: String) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        guard let parsed = try? AttributedString(markdown: text, options: options) else { return AttributedString(text) }
        return SafeLink.strippingUnsafeLinks(parsed)
    }
}
