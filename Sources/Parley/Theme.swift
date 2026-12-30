import SwiftUI
import ParleyCore

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: 1)
    }
}

/// 참가자마다 하나씩 돌아가는 색. 두 색을 이어 그라데이션으로 쓴다.
enum Palette {
    private static let pairs: [(UInt32, UInt32)] = [
        (0x5B6CFF, 0x8B5CF6),  // 남보라
        (0xFF8A4C, 0xF4516C),  // 산호
        (0x14B8A6, 0x0EA5E9),  // 청록
        (0xF5B014, 0xF97316),  // 호박
        (0xEC4899, 0xA855F7),  // 분홍
        (0x22C55E, 0x14B8A6),  // 초록
        (0x38BDF8, 0x6366F1),  // 하늘
        (0x64748B, 0x334155),  // 회청
    ]

    private static func pair(_ index: Int) -> (UInt32, UInt32) {
        pairs[((index % pairs.count) + pairs.count) % pairs.count]
    }

    static func color(_ index: Int) -> Color { Color(hex: pair(index).0) }

    static func gradient(_ index: Int) -> LinearGradient {
        let p = pair(index)
        return LinearGradient(colors: [Color(hex: p.0), Color(hex: p.1)], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    /// 앱의 대표 색. 시작 버튼과 사회자 말풍선에 쓴다.
    static let brand = LinearGradient(colors: [Color(hex: 0x5B6CFF), Color(hex: 0x8B5CF6)],
                                      startPoint: .topLeading, endPoint: .bottomTrailing)
    static let brandColor = Color(hex: 0x6C63FF)
    static let ruling = LinearGradient(colors: [Color(hex: 0xF5B014), Color(hex: 0xF97316)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing)
    static let rulingColor = Color(hex: 0xF59E0B)
    static let danger = LinearGradient(colors: [Color(hex: 0xF4516C), Color(hex: 0xDC2626)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing)
    static let agree = Color(hex: 0x16A34A)
    static let object = Color(hex: 0xF97316)
    static let propose = Color(hex: 0x3B82F6)
}

/// 이름에서 아바타에 넣을 글자를 뽑는다. "Claude 2" → "C2", "가" → "가".
func avatarInitials(_ name: String) -> String {
    let tokens = name.split(separator: " ")
    guard let first = tokens.first?.first else { return "?" }
    var result = String(first).uppercased()
    if tokens.count > 1, let last = tokens.last, last.allSatisfy(\.isNumber) { result += last.prefix(1) }
    return result
}

/// 그라데이션 원에 머리글자를 넣은 참가자 아바타. 말하는 중이면 테두리가 숨 쉬듯 움직인다.
struct AgentAvatar: View {
    let name: String
    let colorIndex: Int
    var size: CGFloat = 32
    var isActive = false

    var body: some View {
        ZStack {
            if isActive {
                // 반복 애니메이션을 쓰면 주변 배치가 바뀔 때 위치 이동까지 되풀이된다. 시간으로 직접 그린다.
                TimelineView(.animation(minimumInterval: 1.0 / 30)) { context in
                    let wave = (sin(context.date.timeIntervalSinceReferenceDate * 2 * .pi / 1.8) + 1) / 2
                    Circle()
                        .stroke(Palette.color(colorIndex).opacity(0.55 - 0.40 * wave), lineWidth: 3)
                        .frame(width: size + 8, height: size + 8)
                        .scaleEffect(1 + 0.12 * wave)
                }
                .frame(width: size + 8, height: size + 8)
            }
            Circle()
                .fill(Palette.gradient(colorIndex))
                .frame(width: size, height: size)
                .shadow(color: Palette.color(colorIndex).opacity(0.35), radius: size * 0.12, y: size * 0.06)
            Text(avatarInitials(name))
                .font(.system(size: size * 0.42, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
        }
        .frame(width: size + 8, height: size + 8)
    }
}

/// 사회자(사용자) 아바타.
struct ModeratorAvatar: View {
    var size: CGFloat = 32
    var ruling = false

    var body: some View {
        ZStack {
            Circle().fill(ruling ? Palette.ruling : Palette.brand).frame(width: size, height: size)
            Image(systemName: ruling ? "checkmark.seal.fill" : "person.fill")
                .font(.system(size: size * 0.45, weight: .semibold))
                .foregroundStyle(.white)
        }
        .frame(width: size + 8, height: size + 8)
    }
}

/// 알약 모양 버튼. 누르면 고를 목록이 팝오버로 뜬다.
/// 시스템 메뉴 버튼은 라벨의 배경과 색을 지워 버려서, 버튼과 팝오버로 직접 만든다.
struct PillPicker<Content: View>: View {
    let text: String
    let icon: String
    var fill: AnyShapeStyle? = nil
    var showsChevron = true
    /// 화면 확인용: 환경변수 PARLEY_EDIT 가 이 값이면 열어 둔다.
    var debugKey: String? = nil
    /// 목록 내용. 받은 함수를 부르면 팝오버가 닫힌다.
    @ViewBuilder var content: (_ close: @escaping () -> Void) -> Content
    @ViewState private var isOpen = false

    var body: some View {
        Button {
            isOpen = true
        } label: {
            HStack(spacing: 4) {
                Image(systemName: icon).font(.system(size: 10, weight: .semibold))
                Text(text).font(.caption.weight(.semibold)).lineLimit(1).truncationMode(.middle)
                if showsChevron { Image(systemName: "chevron.down").font(.system(size: 8, weight: .bold)) }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .foregroundStyle(fill == nil ? Color.primary.opacity(0.75) : Color.white)
            .background(Capsule().fill(fill ?? AnyShapeStyle(Color.primary.opacity(0.07))))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .popover(isPresented: $isOpen, arrowEdge: .bottom) {
            content { isOpen = false }
        }
        .onAppear {
            if let debugKey, ProcessInfo.processInfo.environment["PARLEY_EDIT"] == debugKey { isOpen = true }
        }
    }
}

/// 팝오버 목록의 한 줄. 마우스를 올리면 강조된다.
struct PickerRow: View {
    let title: String
    var detail: String? = nil
    var icon: String? = nil
    var isSelected = false
    var tint: Color = Palette.brandColor
    let action: () -> Void
    @ViewState private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(isSelected ? tint : .secondary)
                        .frame(width: 18)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).fontWeight(isSelected ? .semibold : .regular)
                    if let detail {
                        Text(detail).font(.caption).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 8)
                if isSelected {
                    Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(tint)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(hovering ? Color.primary.opacity(0.08) : Color.clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

/// 작은 알약 모양 표시.
struct Pill: View {
    let text: String
    var icon: String? = nil
    var tint: Color = .secondary
    var filled = false

    var body: some View {
        HStack(spacing: 4) {
            if let icon { Image(systemName: icon).font(.system(size: 10, weight: .semibold)) }
            Text(text).font(.caption.weight(.semibold))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .foregroundStyle(filled ? Color.white : tint)
        .background(Capsule().fill(filled ? AnyShapeStyle(tint) : AnyShapeStyle(tint.opacity(0.14))))
    }
}

extension Verdict.Status {
    var label: String {
        switch self {
        case .propose: return L("합의안 제시")
        case .agree: return L("동의")
        case .object: return L("이견")
        }
    }

    var icon: String {
        switch self {
        case .propose: return "lightbulb.fill"
        case .agree: return "checkmark.circle.fill"
        case .object: return "exclamationmark.bubble.fill"
        }
    }

    var tint: Color {
        switch self {
        case .propose: return Palette.propose
        case .agree: return Palette.agree
        case .object: return Palette.object
        }
    }
}

extension Permission {
    var icon: String {
        switch self {
        case .talk: return "bubble.left.fill"
        case .read: return "eye.fill"
        case .edit: return "pencil.tip"
        case .run: return "terminal.fill"
        }
    }

    /// 폴더를 바꿀 수 있는 권한은 눈에 띄는 색으로 보여 준다.
    var badgeStyle: AnyShapeStyle? {
        switch self {
        case .talk, .read: return nil
        case .edit: return AnyShapeStyle(Palette.ruling)
        case .run: return AnyShapeStyle(Palette.danger)
        }
    }
}

/// 떠 있는 카드 배경.
struct CardBackground: ViewModifier {
    var radius: CGFloat = 14
    var highlight: Color? = nil

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor))
                    .shadow(color: (highlight ?? .black).opacity(highlight == nil ? 0.07 : 0.28),
                            radius: highlight == nil ? 5 : 9, y: 2)
            )
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(highlight ?? Color.primary.opacity(0.07), lineWidth: highlight == nil ? 1 : 1.5)
            )
    }
}

extension View {
    func card(radius: CGFloat = 14, highlight: Color? = nil) -> some View {
        modifier(CardBackground(radius: radius, highlight: highlight))
    }
}

/// 창 전체에 까는 은은한 바탕.
struct CanvasBackground: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            Color(nsColor: .windowBackgroundColor)
            LinearGradient(colors: [Palette.brandColor.opacity(scheme == .dark ? 0.10 : 0.06), .clear],
                           startPoint: .topLeading, endPoint: .center)
            LinearGradient(colors: [.clear, Color(hex: 0x14B8A6).opacity(scheme == .dark ? 0.07 : 0.04)],
                           startPoint: .center, endPoint: .bottomTrailing)
        }
    }
}

/// 쓰는 중임을 알리는 점 세 개. 아바타와 같은 이유로 시간으로 직접 그린다.
struct TypingDots: View {
    var color: Color = .secondary

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30)) { context in
            let time = context.date.timeIntervalSinceReferenceDate
            HStack(spacing: 4) {
                ForEach(0..<3, id: \.self) { index in
                    let wave = (sin(time * 2 * .pi / 1.1 - Double(index) * 0.9) + 1) / 2
                    Circle()
                        .fill(color)
                        .frame(width: 6, height: 6)
                        .opacity(0.3 + 0.7 * wave)
                        .scaleEffect(0.7 + 0.3 * wave)
                }
            }
        }
        .frame(width: 26, height: 8)
    }
}

/// 대표 색으로 채운 주 버튼.
struct BrandButtonStyle: ButtonStyle {
    var gradient: LinearGradient = Palette.brand
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 7)
            .background(Capsule().fill(gradient))
            .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.35)
            .shadow(color: Palette.brandColor.opacity(isEnabled ? 0.3 : 0), radius: 6, y: 2)
            .contentShape(Capsule())
    }
}

/// 테두리만 있는 보조 버튼.
struct SoftButtonStyle: ButtonStyle {
    var tint: Color = .primary
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.medium))
            .foregroundStyle(tint)
            .padding(.horizontal, 13)
            .padding(.vertical, 6)
            .background(Capsule().fill(tint.opacity(configuration.isPressed ? 0.18 : 0.09)))
            .opacity(isEnabled ? 1 : 0.4)
            .contentShape(Capsule())
    }
}

/// 토큰 수를 짧게 적는다. 한국어는 1234 → "1.2천", 1234567 → "123.5만", 영어는 "1.2k", "72k", "1.2M".
/// 단위를 나누는 자리가 언어마다 달라(만과 k, M) 번역 표가 아니라 여기서 갈라 적는다.
func formatTokens(_ count: Int, language: Language = Localizer.language) -> String {
    if count < 1000 { return "\(count)" }
    if language == .english {
        // 반올림해서 "10.0k"나 "1000k"가 되는 값은 다음 단위로 넘긴다.
        if count < 9_950 { return String(format: "%.1fk", Double(count) / 1000) }
        if count < 999_500 { return String(format: "%.0fk", Double(count) / 1000) }
        return String(format: "%.1fM", Double(count) / 1_000_000)
    }
    if count < 10_000 { return String(format: "%.1f천", Double(count) / 1000) } // l10n:ignore
    if count < 1_000_000 { return String(format: "%.1f만", Double(count) / 10_000) } // l10n:ignore
    return String(format: "%.0f만", Double(count) / 10_000) // l10n:ignore
}

extension TokenUsage {
    var summary: String { L("%@ 토큰", formatTokens(total)) }

    /// 마우스를 올리면 보이는 자세한 내역.
    var detail: String {
        var lines = [L("입력 %@ (그중 캐시에서 읽음 %@)", input.formatted(), cached.formatted()),
                     L("출력 %@", output.formatted()),
                     L("%lld번의 차례를 합친 값", turns)]
        if let costUSD {
            lines.append(L("정가 기준 약 $%.2f (구독이면 실제 청구액과 다릅니다)", costUSD))
        }
        return lines.joined(separator: "\n")
    }
}

/// 토큰 사용량을 보여 주는 작은 표시.
/// 글을 클립보드로 복사하는 작은 버튼. 누르면 잠깐 "복사됨"으로 바뀐다.
struct CopyButton: View {
    let text: String
    var label: String? = nil
    @ViewState private var copied = false

    var body: some View {
        Button {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
            copied = true
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 1_400_000_000)
                copied = false
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: copied ? "checkmark" : "doc.on.doc")
                    .font(.system(size: 11, weight: .semibold))
                if let label { Text(copied ? L("복사됨") : label) }
                else if copied { Text(L("복사됨")).font(.caption.weight(.medium)) }
            }
            .foregroundStyle(copied ? Palette.agree : Color.secondary)
            .padding(.horizontal, label == nil ? 6 : 0)
            .padding(.vertical, label == nil ? 4 : 0)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(L("전체 내용을 복사합니다"))
    }
}

struct UsageBadge: View {
    let usage: TokenUsage
    var prefix: String = ""

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "gauge.with.dots.needle.33percent").font(.system(size: 10, weight: .semibold))
            Text(prefix + usage.summary).font(.caption.weight(.semibold)).monospacedDigit()
        }
        .foregroundStyle(.secondary)
        .help(usage.detail)
    }
}

extension SessionPhase {
    var label: String {
        switch self {
        case .idle: return L("준비")
        case .running: return L("토론 중")
        case .paused: return L("일시정지")
        case .needsUser: return L("사회자 차례")
        case .finalizing: return L("결과물 작성 중")
        case .awaitingApproval: return L("승인 대기")
        case .done: return L("완료")
        case .stopped: return L("중단됨")
        }
    }

    var icon: String {
        switch self {
        case .idle: return "circle.dashed"
        case .running: return "waveform"
        case .paused: return "pause.fill"
        case .needsUser: return "hand.raised.fill"
        case .finalizing: return "pencil.and.outline"
        case .awaitingApproval: return "doc.text.magnifyingglass"
        case .done: return "checkmark.seal.fill"
        case .stopped: return "stop.fill"
        }
    }

    var tint: Color {
        switch self {
        case .idle: return .secondary
        case .running, .finalizing: return Palette.brandColor
        case .paused, .stopped: return .gray
        case .needsUser, .awaitingApproval: return Palette.rulingColor
        case .done: return Palette.agree
        }
    }
}

extension AgentStatus {
    var tint: Color {
        switch self {
        case .ready: return Palette.agree
        case .needsLogin, .serverDown, .blocked: return Palette.rulingColor
        case .notInstalled: return .gray
        }
    }
}
