import SwiftUI
import ParleyCore

/// 참가 에이전트 카드 줄. 마지막 칸의 + 로 에이전트를 더 넣는다.
struct AgentStrip: View {
    @Environment(AppModel.self) private var model
    let engine: DebateEngine

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 12) {
                ForEach(engine.session.participants) { participant in
                    AgentCard(engine: engine, participant: participant)
                }
                if engine.session.phase != .done {
                    AddAgentButton(engine: engine)
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 8)
        }
    }
}

struct AgentCard: View {
    @Environment(AppModel.self) private var model
    let engine: DebateEngine
    let participant: Participant
    @ViewState private var isEditing = false
    @ViewState private var confirmRun = false

    private var spec: AgentSpec { AgentCatalog.spec(for: participant.kind) }
    private var detected: DetectedAgent? { model.agent(for: participant.kind) }
    private var color: Color { Palette.color(participant.colorIndex) }
    private var liveStatus: LiveStatus { engine.live[participant.id] ?? .idle }
    private var isBusy: Bool { liveStatus == .speaking || liveStatus == .waiting }
    private var isScribe: Bool {
        (engine.session.scribeID ?? engine.session.participants.first?.id) == participant.id
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .top, spacing: 8) {
                AgentAvatar(name: participant.name, colorIndex: participant.colorIndex, size: 36, isActive: isBusy)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        Text(participant.name)
                            .font(.system(.headline, design: .rounded))
                            .lineLimit(1)
                        if isScribe && engine.session.participants.count > 1 {
                            Image(systemName: "pencil.line")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(color)
                                .help(L("서기: 마지막에 결과물 문서를 씁니다"))
                        }
                    }
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Spacer(minLength: 0)
                Menu {
                    Button(L("이름, 모델, 역할 바꾸기")) { isEditing = true }
                    Button(isScribe ? L("서기 (문서 작성 담당)") : L("서기로 지정")) { engine.setScribe(participant.id) }
                        .disabled(isScribe)
                    if isBusy {
                        Button(L("이번 발언 끊기")) { engine.skipSpeaker(participant.id) }
                    }
                    Divider()
                    Button(L("내보내기"), role: .destructive) { engine.removeParticipant(participant.id) }
                } label: {
                    Image(systemName: "ellipsis")
                        .foregroundStyle(.secondary)
                        .frame(width: 22, height: 22)
                        .contentShape(Rectangle())
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
            }

            if !participant.role.isEmpty {
                Text(participant.role)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(color.opacity(0.09)))
            }

            HStack(spacing: 6) {
                statusView
                if !spec.verified {
                    Pill(text: L("미검증"), tint: Palette.rulingColor)
                        .help(L("이 맥에서 실제 실행으로 확인하지 못한 에이전트입니다"))
                }
                Spacer(minLength: 0)
                if let usage = participant.usage {
                    UsageBadge(usage: usage)
                }
            }

            HStack(spacing: 6) {
                modelMenu
                Spacer(minLength: 0)
                permissionMenu
            }
        }
        .padding(12)
        .frame(width: 250, alignment: .leading)
        .card(highlight: isBusy ? color : nil)
        .animation(.easeInOut(duration: 0.25), value: isBusy)
        .popover(isPresented: $isEditing, arrowEdge: .bottom) {
            AgentEditor(engine: engine, participant: participant, detected: detected)
        }
        // 화면 확인용: PARLEY_EDIT=editor 면 편집 창을 열어 둔다.
        .onAppear { if ProcessInfo.processInfo.environment["PARLEY_EDIT"] == "editor" { isEditing = true } }
        .alert(L("%@에게 실행 권한을 줄까요?", participant.name), isPresented: $confirmRun) {
            Button(L("취소"), role: .cancel) {}
            Button(L("실행 권한 주기"), role: .destructive) { engine.setPermission(participant.id, .run) }
        } message: {
            Text(runWarning)
        }
    }

    private var runWarning: String {
        var text = L("이 에이전트가 작업 폴더에서 테스트나 스크립트 같은 명령을 직접 실행하고 파일도 고칠 수 있게 됩니다. 실행 권한은 한 토론에 한 에이전트만 가집니다.")
        if let folder = engine.session.workFolder {
            text += "\n\n" + L("작업 폴더: %@", (folder as NSString).abbreviatingWithTildeInPath)
        } else {
            text += "\n\n" + L("지금은 작업 폴더가 없어 빈 임시 폴더에서 실행됩니다.")
        }
        text += "\n\n" + spec.runNote
        return text
    }

    private var subtitle: String { spec.label }

    private var modelName: String {
        guard let id = participant.model, !id.isEmpty else { return L("기본 모델") }
        return detected?.modelLabel(id) ?? AgentCatalog.modelLabel(id, kind: participant.kind)
    }

    /// 모델과 버전을 고르는 버튼. 토론이 시작되면 바꿀 수 없다.
    private var modelMenu: some View {
        PillPicker(text: modelName, icon: "cpu", showsChevron: !participant.hasStarted, debugKey: "model") { close in
            VStack(alignment: .leading, spacing: 0) {
                Text(L("모델과 버전"))
                    .font(.system(.caption, design: .rounded).weight(.bold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 10)
                    .padding(.top, 4)
                    .padding(.bottom, 6)
                ScrollView {
                    VStack(alignment: .leading, spacing: 1) {
                        if participant.kind != .ollama {
                            PickerRow(title: L("기본 모델"), detail: L("에이전트에 설정된 모델을 씁니다"),
                                      isSelected: participant.model == nil) {
                                engine.updateParticipant(participant.id, model: .some(nil))
                                close()
                            }
                        }
                        ForEach(detected?.models ?? [], id: \.self) { id in
                            let name = detected?.modelLabel(id) ?? id
                            PickerRow(title: name, detail: name == id ? nil : id, isSelected: participant.model == id) {
                                engine.updateParticipant(participant.id, model: .some(id))
                                close()
                            }
                        }
                    }
                }
                .frame(maxHeight: 320)
                Divider().padding(.vertical, 4)
                PickerRow(title: L("모델 ID 직접 입력…"), icon: "pencil") {
                    close()
                    // 팝오버가 닫힌 뒤에 편집 창을 연다.
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { isEditing = true }
                }
            }
            .padding(8)
            .frame(width: 280)
        }
        .frame(maxWidth: 168, alignment: .leading)
        .disabled(participant.hasStarted)
        .help(participant.hasStarted ? L("토론이 시작된 뒤에는 모델을 바꿀 수 없습니다") : L("이 에이전트가 쓸 모델과 버전"))
    }

    /// 권한을 고르는 버튼. 지금 권한을 아이콘과 함께 보여 준다.
    private var permissionMenu: some View {
        PillPicker(text: permissionText, icon: participant.permission.icon,
                   fill: participant.permission.badgeStyle, showsChevron: spec.maxPermission > .talk,
                   debugKey: "permission") { close in
            VStack(alignment: .leading, spacing: 1) {
                Text(L("권한"))
                    .font(.system(.caption, design: .rounded).weight(.bold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 10)
                    .padding(.top, 4)
                    .padding(.bottom, 6)
                ForEach(Permission.allCases.filter { $0 <= spec.maxPermission }, id: \.self) { permission in
                    PickerRow(title: permission.label, detail: permission.detail, icon: permission.icon,
                              isSelected: participant.permission == permission,
                              tint: permission == .run ? .red : permission == .edit ? Palette.rulingColor : Palette.brandColor) {
                        close()
                        if permission == .run && participant.permission != .run {
                            // 팝오버가 닫힌 뒤에 확인 창을 띄운다.
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { confirmRun = true }
                        } else {
                            engine.setPermission(participant.id, permission)
                        }
                    }
                }
                if participant.permission >= .read {
                    Divider().padding(.vertical, 4)
                    Toggle(isOn: Binding(get: { participant.webAccess },
                                         set: { engine.setWebAccess(participant.id, $0) })) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(L("웹 사용"))
                            Text(webHelp).font(.caption).foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                }
                Text(permissionHelp)
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 10)
                    .padding(.top, 6)
                    .padding(.bottom, 2)
            }
            .padding(8)
            .frame(width: 300)
        }
        .fixedSize()
        .disabled(spec.maxPermission == .talk)
        .help(permissionHelp)
    }

    private var permissionText: String {
        participant.permission >= .read && !participant.webAccess
            ? L("%@, 웹 끔", participant.permission.label) : participant.permission.label
    }

    private var webHelp: String {
        participant.kind == .antigravity
            ? L("끄면 웹 페이지를 열지 못합니다. 이 에이전트의 검색 기능은 끌 수 없습니다")
            : L("파일에 숨은 지시에 속으면 폴더의 내용이 웹으로 나갈 수 있습니다. 민감한 폴더라면 끄세요")
    }

    private var permissionHelp: String {
        if spec.maxPermission == .talk { return L("이 에이전트는 파일과 웹을 쓰지 못해 대화만 합니다") }
        if engine.session.workFolder == nil { return L("작업 폴더가 없으면 읽을 파일이 없습니다") }
        return L("읽기는 작업 폴더 안만 되고, 편집과 실행은 한 번에 한 에이전트만 가질 수 있습니다")
    }

    @ViewBuilder
    private var statusView: some View {
        if let detected, detected.status != .ready {
            Pill(text: detected.status.label, icon: "exclamationmark.triangle.fill", tint: Palette.rulingColor)
                .help(detected.hint ?? "")
        } else {
            switch liveStatus {
            case .waiting:
                HStack(spacing: 6) {
                    TypingDots(color: color)
                    Text(L("생각 중")).font(.caption.weight(.semibold)).foregroundStyle(color)
                }
            case .speaking:
                Pill(text: L("발언 중"), icon: "waveform", tint: color, filled: true)
            case .failed:
                Pill(text: L("실패"), icon: "xmark.octagon.fill", tint: .red)
            case .idle:
                stanceView
            }
        }
    }

    @ViewBuilder
    private var stanceView: some View {
        switch participant.stance {
        case .agree: Pill(text: L("동의"), icon: "checkmark.circle.fill", tint: Palette.agree)
        case .object: Pill(text: L("이견"), icon: "exclamationmark.bubble.fill", tint: Palette.object)
        case .drafted: Pill(text: L("초안 제시"), icon: "doc.text.fill", tint: Palette.propose)
        case .none: Pill(text: L("대기"), icon: "circle.dashed", tint: .secondary)
        }
    }
}

/// 이름, 모델, 역할을 고치는 작은 창.
struct AgentEditor: View {
    let engine: DebateEngine
    let participant: Participant
    let detected: DetectedAgent?
    @ViewState private var name = ""
    @ViewState private var role = ""
    @ViewState private var model = ""

    var body: some View {
        // 시스템 폼은 좁은 팝오버에서 라벨을 밀어내 깨진다. 라벨을 칸 위에 두고 직접 배치한다.
        VStack(alignment: .leading, spacing: 14) {
            field(L("이름")) {
                TextField(L("이름"), text: $name)
                    .textFieldStyle(.roundedBorder)
                    .labelsHidden()
            }
            field(L("모델")) {
                if participant.hasStarted {
                    Text(participant.model.map { detected?.modelLabel($0) ?? $0 } ?? L("기본 모델"))
                    Text(L("토론이 시작된 뒤에는 모델을 바꿀 수 없습니다"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    HStack(spacing: 8) {
                        TextField(L("모델 ID (비우면 기본 모델)"), text: $model)
                            .textFieldStyle(.roundedBorder)
                            .labelsHidden()
                        if let models = detected?.models, !models.isEmpty {
                            Menu(L("고르기")) {
                                ForEach(models, id: \.self) { id in
                                    Button(detected?.modelLabel(id) ?? id) { model = id }
                                }
                            }
                            .fixedSize()
                        }
                    }
                    Text(L("목록에 없는 버전도 ID를 직접 적으면 됩니다. 예: claude-opus-4-8"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            field(L("역할")) {
                TextField(L("예: 반대 입장에서 허점을 찾는다"), text: $role, axis: .vertical)
                    .textFieldStyle(.roundedBorder)
                    .labelsHidden()
                    .lineLimit(2...4)
                Text(L("비워 두면 일반 참가자입니다"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .frame(width: 360, alignment: .leading)
        .onAppear {
            name = participant.name
            role = participant.role
            model = participant.model ?? ""
        }
        .onDisappear {
            let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
            let trimmedModel = model.trimmingCharacters(in: .whitespacesAndNewlines)
            engine.updateParticipant(participant.id,
                                     name: trimmedName.isEmpty ? nil : trimmedName,
                                     model: .some(trimmedModel.isEmpty ? nil : trimmedModel),
                                     role: role.trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }

    private func field<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .font(.system(.caption, design: .rounded).weight(.bold))
                .foregroundStyle(.secondary)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// + 버튼. 누르면 감지된 에이전트 목록이 뜨고, 쓸 수 있는 것만 바로 추가된다.
struct AddAgentButton: View {
    @Environment(AppModel.self) private var model
    let engine: DebateEngine
    @ViewState private var isOpen = false
    @ViewState private var isHovering = false

    var body: some View {
        Button {
            isOpen = true
        } label: {
            VStack(spacing: 7) {
                ZStack {
                    Circle()
                        .fill(isHovering ? AnyShapeStyle(Palette.brand) : AnyShapeStyle(Palette.brandColor.opacity(0.12)))
                        .frame(width: 34, height: 34)
                    Image(systemName: "plus")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(isHovering ? Color.white : Palette.brandColor)
                }
                Text(L("에이전트 추가"))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .frame(width: 128, height: 92)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Palette.brandColor.opacity(isHovering ? 0.7 : 0.35),
                              style: StrokeStyle(lineWidth: 1.2, dash: [5, 4])))
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .help(L("토론에 에이전트를 더 넣습니다"))
        .popover(isPresented: $isOpen, arrowEdge: .bottom) {
            AddAgentList(isOpen: $isOpen)
        }
    }
}

struct AddAgentList: View {
    @Environment(AppModel.self) private var model
    @Binding var isOpen: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(L("이 맥에서 찾은 에이전트")).font(.system(.headline, design: .rounded))
                Spacer()
                if model.isDetecting { ProgressView().controlSize(.small) }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            Divider()

            if model.detected.isEmpty {
                Text(L("찾는 중입니다")).foregroundStyle(.secondary).padding(14)
            }
            ForEach(Array(model.detected.enumerated()), id: \.element.id) { index, agent in
                row(agent, index: index)
                Divider()
            }

            HStack {
                Button(L("다시 감지")) { Task { await model.detect() } }
                    .disabled(model.isDetecting)
                Spacer()
                SettingsLink { Text(L("에이전트 설정")) }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
        }
        .frame(width: 400)
        // 목록을 열 때마다 뒤에서 다시 감지한다. 그동안은 직전 결과를 보여 준다.
        .task { await model.detect() }
    }

    @ViewBuilder
    private func row(_ agent: DetectedAgent, index: Int) -> some View {
        let ready = agent.status == .ready
        HStack(alignment: .top, spacing: 10) {
            ZStack(alignment: .bottomTrailing) {
                AgentAvatar(name: agent.spec.label, colorIndex: index, size: 30)
                    .saturation(ready ? 1 : 0)
                    .opacity(ready ? 1 : 0.55)
                Circle()
                    .fill(agent.status.tint)
                    .frame(width: 10, height: 10)
                    .overlay(Circle().stroke(Color(nsColor: .windowBackgroundColor), lineWidth: 2))
                    .offset(x: -2, y: -2)
            }
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(agent.spec.label).fontWeight(.semibold)
                    if !agent.spec.verified { Pill(text: L("미검증"), tint: Palette.rulingColor) }
                }
                if ready {
                    Text(agent.version ?? agent.status.label).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                } else {
                    Text(agent.status.label).font(.caption.weight(.semibold)).foregroundStyle(agent.status.tint)
                    if let hint = agent.hint {
                        Text(hint)
                            .font(.system(.caption, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            Spacer(minLength: 8)
            if ready {
                if agent.models.count > 1 {
                    Menu(L("추가")) {
                        if agent.kind != .ollama {
                            Button(L("기본 모델")) { add(agent, nil) }
                            Divider()
                        }
                        ForEach(agent.models, id: \.self) { name in
                            Button(agent.modelLabel(name)) { add(agent, name) }
                        }
                    }
                    .fixedSize()
                } else {
                    Button(L("추가")) { add(agent, nil) }
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
    }

    private func add(_ agent: DetectedAgent, _ modelName: String?) {
        model.addAgent(agent, model: modelName)
        isOpen = false
    }
}
