import SwiftUI
import ParleyCore

/// 개발용 훅. 환경변수가 있을 때만 동작하며 평소 실행에는 영향이 없다.
///
/// - `PARLEY_SNAPSHOT=/경로/접두어` : 2초마다 창을 `접두어-번호.png`로 저장한다 (화면 녹화 권한 없이 화면 확인용)
/// - `PARLEY_AUTOSTART=주제` : 실행하자마자 그 주제로 토론을 시작한다
/// - `PARLEY_AGENTS=claude:haiku,ollama` : 자동 시작 때 넣을 에이전트 (종류:모델)
/// - `PARLEY_MAX_ROUNDS=2`, `PARLEY_WORK_FOLDER=/경로`
/// - `PARLEY_ON_ATTENTION=rule:글` (또는 `moderate:글`, `finish`) : 사회자를 처음 부를 때 한 번 대신 답한다
/// - `PARLEY_OPEN=폴더이름` : 저장된 토론을 연다
/// - `PARLEY_SETTINGS=1` : 설정 창을 연다
/// - `PARLEY_DARK=1` : 어두운 모드로 띄운다
/// - `PARLEY_EDIT=editor|model|permission` : 첫 카드의 편집 창, 모델 목록, 권한 목록을 열어 둔다
/// - `PARLEY_PERMISSIONS=run,read` : 참가자 순서대로 권한을 준다
/// - `PARLEY_SNAPSHOT_INTERVAL=0.5`, `PARLEY_SNAPSHOT_ALL=1` : 받는 간격(초)을 바꾸고 모든 장을 번호로 저장한다 (움직이는 화면을 만들 때)
/// - `PARLEY_LANG=en|ko` : 저장된 설정을 건드리지 않고 화면과 토론 언어만 바꿔 띄운다 (`AppModel`이 읽는다)
/// - `PARLEY_THEME=light|dark` : 저장된 설정을 건드리지 않고 테마만 바꿔 띄운다
/// - `PARLEY_WINDOW=1440x900` : 창 크기를 정한다 (문서용 화면을 받을 때)
/// - `PARLEY_HOME=/경로` : 토론 저장 위치를 바꾼다 (실제 기록을 건드리지 않고 시험할 때)
@MainActor
enum DebugHooks {
    static func install(model: AppModel, openSettings: @escaping () -> Void) {
        let env = ProcessInfo.processInfo.environment
        if env["PARLEY_DARK"] != nil { NSApp.appearance = NSAppearance(named: .darkAqua) }
        if let theme = env["PARLEY_THEME"] {
            NSApp.appearance = NSAppearance(named: theme == "dark" ? .darkAqua : .aqua)
        }
        if let prefix = env["PARLEY_SNAPSHOT"] { startSnapshots(prefix: prefix) }
        if let size = env["PARLEY_WINDOW"] {
            let parts = size.lowercased().split(separator: "x").compactMap { Double($0) }
            if parts.count == 2 {
                Task {
                    try? await Task.sleep(nanoseconds: 600_000_000)
                    guard let window = NSApp.windows.first(where: { $0.isVisible }) else { return }
                    var frame = window.frame
                    frame.size = NSSize(width: parts[0], height: parts[1])
                    window.setFrame(frame, display: true)
                }
            }
        }

        if let folder = env["PARLEY_OPEN"] {
            if let summary = model.summaries.first(where: { $0.folderName == folder }) { model.open(summary) }
        }

        if env["PARLEY_SETTINGS"] != nil {
            Task {
                try? await Task.sleep(nanoseconds: 1_500_000_000)
                openSettings()
            }
        }

        guard let topic = env["PARLEY_AUTOSTART"] else { return }
        Task {
            // 자동 감지가 끝날 때까지 기다린다.
            for _ in 0..<100 where !model.hasDetectedOnce {
                try? await Task.sleep(nanoseconds: 200_000_000)
            }
            let engine = model.engine
            if let spec = env["PARLEY_AGENTS"] {
                for participant in engine.session.participants { engine.removeParticipant(participant.id) }
                for item in spec.split(separator: ",") {
                    let parts = item.split(separator: ":", maxSplits: 1).map(String.init)
                    guard let kind = AgentKind(rawValue: parts[0]), let agent = model.agent(for: kind) else { continue }
                    model.addAgent(agent, model: parts.count > 1 ? parts[1] : nil)
                }
            }
            // 참가자 순서대로 권한을 준다. 예: run,read
            if let levels = env["PARLEY_PERMISSIONS"] {
                for (index, raw) in levels.split(separator: ",").enumerated() where index < engine.session.participants.count {
                    if let permission = Permission(rawValue: String(raw)) {
                        engine.setPermission(engine.session.participants[index].id, permission)
                    }
                }
            }
            engine.setTopic(topic)
            if let rounds = env["PARLEY_MAX_ROUNDS"].flatMap(Int.init) { engine.setMaxRounds(rounds) }
            if let folder = env["PARLEY_WORK_FOLDER"] { engine.setWorkFolder(folder) }
            engine.start()

            guard let action = env["PARLEY_ON_ATTENTION"] else { return }
            while engine.session.phase != .needsUser {
                if [.awaitingApproval, .done, .stopped].contains(engine.session.phase) { return }
                try? await Task.sleep(nanoseconds: 300_000_000)
            }
            // 사회자 차례 화면이 스냅샷에 남도록 잠깐 둔다.
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            if action == "finish" {
                engine.finishNow()
            } else if action.hasPrefix("rule:") {
                engine.rule(String(action.dropFirst(5)))
            } else if action.hasPrefix("moderate:") {
                engine.moderate(String(action.dropFirst(9)))
            }
        }
    }

    private static func startSnapshots(prefix: String) {
        Task {
            var counter = 0
            let env = ProcessInfo.processInfo.environment
            let interval = env["PARLEY_SNAPSHOT_INTERVAL"].flatMap(Double.init) ?? 2
            let saveAll = env["PARLEY_SNAPSHOT_ALL"] != nil
            while true {
                try? await Task.sleep(nanoseconds: UInt64(max(0.1, interval) * 1_000_000_000))
                for (index, window) in NSApp.windows.enumerated() where window.isVisible {
                    guard let view = window.contentView?.superview ?? window.contentView,
                          let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { continue }
                    view.cacheDisplay(in: view.bounds, to: rep)
                    guard let data = rep.representation(using: .png, properties: [:]) else { continue }
                    let suffix = index == 0 ? "" : "-w\(index)"
                    try? data.write(to: URL(fileURLWithPath: "\(prefix)\(suffix)-latest.png"))
                    if saveAll || counter % 5 == 0 {
                        try? data.write(to: URL(fileURLWithPath: "\(prefix)\(suffix)-\(String(format: "%04d", counter)).png"))
                    }
                }
                counter += 1
            }
        }
    }
}
