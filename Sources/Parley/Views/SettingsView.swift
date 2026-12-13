import SwiftUI
import ParleyCore

struct SettingsView: View {
    var body: some View {
        TabView {
            AgentSettings()
                .tabItem { Label(L("에이전트"), systemImage: "person.2") }
            DebateSettings()
                .tabItem { Label(L("토론"), systemImage: "bubble.left.and.bubble.right") }
            AppearanceSettings()
                .tabItem { Label(L("화면"), systemImage: "circle.lefthalf.filled") }
        }
        .frame(width: 640, height: 560)
    }
}

/// 화면 테마와 언어를 고른다.
struct AppearanceSettings: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Form {
            Section(L("테마")) {
                Picker(L("테마"), selection: $model.settings.appearance) {
                    ForEach(AppAppearance.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                Text(L("기본은 다크입니다. 시스템 설정을 고르면 맥의 화면 모드를 따라 자동으로 바뀝니다."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Section(L("언어")) {
                Picker(L("언어"), selection: $model.settings.language) {
                    ForEach(AppLanguage.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                Text(L("시스템 설정을 고르면 맥의 언어를 따릅니다. 진행 중인 토론은 시작할 때의 언어를 유지합니다."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

/// 설치된 에이전트를 자동으로 찾아 상태, 경로, 버전, 모델을 보여 준다.
struct AgentSettings: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(L("이 맥에서 찾은 에이전트")).font(.headline)
                Spacer()
                if model.isDetecting { ProgressView().controlSize(.small) }
                Button(L("다시 감지")) { Task { await model.detect() } }
                    .disabled(model.isDetecting)
            }
            .padding(16)

            Divider()

            ScrollView {
                VStack(spacing: 12) {
                    if model.detected.isEmpty {
                        Text(L("찾는 중입니다")).foregroundStyle(.secondary).padding(30)
                    }
                    ForEach(model.detected) { agent in
                        AgentSettingsRow(agent: agent)
                    }
                }
                .padding(16)
            }
        }
    }
}

struct AgentSettingsRow: View {
    @Environment(AppModel.self) private var model
    let agent: DetectedAgent
    @ViewState private var overridePath = ""

    private var key: String { agent.kind.rawValue }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Circle().fill(agent.status.tint).frame(width: 10, height: 10)
                Text(agent.spec.label).font(.headline)
                Text(agent.status.label)
                    .font(.callout)
                    .foregroundStyle(agent.status.tint)
                if !agent.spec.verified {
                    Text(L("미검증"))
                        .font(.caption2)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(Color.orange.opacity(0.2)))
                        .help(L("이 맥에서 실제 실행으로 확인하지 못했습니다"))
                }
                Spacer()
                if let version = agent.version {
                    Text(version).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }

            if let path = agent.path {
                Text(path)
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            if let hint = agent.hint {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Image(systemName: "arrow.turn.down.right").foregroundStyle(.secondary)
                    Text(hint)
                        .font(.system(.callout, design: .monospaced))
                        .textSelection(.enabled)
                }
            }

            if agent.status != .notInstalled {
                HStack(spacing: 16) {
                    if !agent.models.isEmpty {
                        Picker(L("기본 모델"), selection: Binding(
                            get: { model.settings.defaultModels[key] ?? "" },
                            set: { model.settings.defaultModels[key] = $0 })) {
                            Text(agent.kind == .ollama ? L("첫 모델") : L("에이전트 기본")).tag("")
                            ForEach(agent.models, id: \.self) { Text(agent.modelLabel($0)).tag($0) }
                        }
                        .frame(maxWidth: 280)
                    }
                    if agent.spec.maxPermission > .talk {
                        Picker(L("기본 권한"), selection: Binding(
                            get: { model.settings.defaultPermission(for: agent.kind) },
                            set: { model.settings.defaultPermissions[key] = $0 })) {
                            ForEach(Permission.allCases.filter { $0 <= min(agent.spec.maxPermission, .read) },
                                    id: \.self) { permission in
                                Text(permission.label).tag(permission)
                            }
                        }
                        .frame(maxWidth: 200)
                    } else {
                        Text(L("도구 없이 대화만 합니다")).font(.callout).foregroundStyle(.secondary)
                    }
                    Spacer()
                }
            }

            HStack(spacing: 8) {
                TextField(L("실행 파일 경로 직접 지정 (비우면 자동으로 찾음)"), text: $overridePath)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(.callout, design: .monospaced))
                    .onSubmit(applyOverride)
                Button(L("찾아보기")) {
                    let panel = NSOpenPanel()
                    panel.canChooseFiles = true
                    panel.canChooseDirectories = false
                    panel.showsHiddenFiles = true
                    if panel.runModal() == .OK, let url = panel.url {
                        overridePath = url.path
                        applyOverride()
                    }
                }
                Button(L("적용"), action: applyOverride)
                    .disabled(overridePath == (model.settings.commandOverrides[key] ?? ""))
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color(nsColor: .controlBackgroundColor)))
        .onAppear { overridePath = model.settings.commandOverrides[key] ?? "" }
    }

    private func applyOverride() {
        let trimmed = overridePath.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty {
            model.settings.commandOverrides[key] = nil
        } else {
            model.settings.commandOverrides[key] = trimmed
        }
        Task { await model.detect() }
    }
}

struct DebateSettings: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Form {
            Section(L("토론")) {
                Picker(L("새 토론의 최대 라운드"), selection: $model.settings.maxRounds) {
                    ForEach([2, 3, 4, 5, 6, 8, 10, 15, 20], id: \.self) { Text(L("%lld라운드", context: "count", $0)).tag($0) }
                    Text(L("무제한")).tag(0)
                }
                .fixedSize()
                Text(L("이 라운드 안에 합의하지 못하면 사회자를 부릅니다. 1라운드는 각자 독립 의견을 내는 라운드입니다."))
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Section(L("작업 폴더에서 가릴 파일")) {
                TextField(L("파일 이름 패턴 (쉼표로 구분)"), text: Binding(
                    get: { model.settings.protectedPatterns.joined(separator: ", ") },
                    set: { text in
                        model.settings.protectedPatterns = text.split(separator: ",")
                            .map { $0.trimmingCharacters(in: .whitespaces) }
                            .filter { !$0.isEmpty }
                    }), axis: .vertical)
                    .lineLimit(2...4)
                    .font(.system(.callout, design: .monospaced))
                HStack {
                    Text(L("여기에 맞는 파일은 에이전트가 읽거나 검색하거나 고칠 수 없습니다. 키와 비밀번호가 토론 기록에 남는 것을 막습니다."))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button(L("기본값")) { model.settings.protectedPatterns = AppSettings.defaultProtectedPatterns }
                }
            }
            Section("Ollama") {
                TextField(L("서버 주소"), text: $model.settings.ollamaURL)
                    .onSubmit { Task { await model.detect() } }
            }
            Section(L("저장 위치")) {
                HStack {
                    Text(model.store.root.path).textSelection(.enabled)
                    Spacer()
                    Button(L("열기")) {
                        try? FileManager.default.createDirectory(at: model.store.root, withIntermediateDirectories: true)
                        NSWorkspace.shared.open(model.store.root)
                    }
                }
                Text(L("토론마다 폴더가 하나 생기고 result.md, transcript.md, session.json 이 들어갑니다."))
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}
