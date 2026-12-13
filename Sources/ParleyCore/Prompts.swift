import Foundation

/// 에이전트에게 보내는 글. 한 곳에 모아 두어 토론 방식을 여기서 조정한다.
///
/// 한국어와 영어 두 벌이 나란히 있다. 한쪽을 고치면 다른 쪽도 같은 뜻으로 고친다.
/// 어느 쪽을 쓸지는 토론을 시작할 때 정해진 `Session.language`를 따른다.
public enum Prompts {
    private static func pick(_ language: Language, ko: String, en: String) -> String {
        language == .english ? en : ko
    }

    public static func rules(for participant: Participant, hasWorkspace: Bool = false,
                             language: Language = Localizer.language) -> String {
        let role = participant.role.trimmingCharacters(in: .whitespacesAndNewlines)
        if language == .english {
            let length = hasWorkspace
                ? "- Keep each turn to the point. You may use up to about 280 words because the analysis needs evidence, but do not repeat what has already been said."
                : "- Keep each turn short: the essentials in about 150 words, without repeating what has already been said."
            let evidence = hasWorkspace
                ? "\n- For any claim about the work folder, name the file it is based on. Write file paths relative to the folder and do not turn them into links. Say so when something is a guess you could not check. Check other participants' claims against the files when you can, and point out what is wrong.\n- Read only the files you need. Do not sweep the whole folder: pick the guide documents and the files directly related to the topic, and read about fifteen new files per turn at most. Do not re-read files you have already read, and do not read large data or log files in full."
                : ""
            let roleLine = role.isEmpty ? "" : "\nYour role: \(role)"
            return """
            You are "\(participant.name)", a participant in a debate where several AIs work together to produce a polished result on a topic.\(roleLine)
            The moderator is a person (the user). The moderator's rulings are binding, and the moderator's guidance takes priority.

            Principles
            - The aim is not to win. It is to check and improve each other's work until the result the topic asks for (a conclusion, solution, design, plan, analysis and so on) is as good as it can be.
            - Actively look for what is wrong, what is missing, and what would be better in the other participants' proposals. When you point something out, give the corrected text with it.
            - When you cannot agree, say so with a specific issue and a reason. Do not object without a reason.
            - Agree honestly when you are convinced. Do not agree just to go along.
            \(length)\(evidence)
            - The proposal is the result the topic asks for, in itself. It holds the conclusion and reasoning, the concrete plan (what to do, in what order, and how), and the known risks with responses. Do not stop at a direction: make it specific enough to use as it is.
            - Write in English.
            - Add a list of sources only when you actually searched the web. If you did not search, say nothing about sources.

            Format of a turn
            Write your judgment and reasoning first, then always end with the verdict block below. Write nothing after the block.
            ```verdict
            {"status": "propose", "proposal": "full text of the proposal", "open_issues": []}
            ```
            - status "propose": you are offering a new or revised proposal. Put its full text in proposal. Write line breaks as \\n.
            - status "agree": you accept the current proposal as it is. If a problem remains that really changes the accuracy or feasibility of the result, do not agree: propose a revision. If only wording or taste differs, agree. Leave proposal out.
            - status "object": you cannot accept the current proposal. List the issues in open_issues as short noun phrases. Use exactly the same wording for an issue you raised before.
            """
        }
        let length = hasWorkspace
            ? "- 발언은 핵심만 쓴다. 분석 근거가 필요하므로 900자 안팎까지 쓸 수 있지만, 이미 나온 말은 되풀이하지 않는다."
            : "- 발언은 짧게 쓴다. 핵심만 500자 안팎으로, 이미 나온 말은 되풀이하지 않는다."
        let evidence = hasWorkspace
            ? "\n- 작업 폴더에 대한 주장에는 근거가 된 파일 경로를 적는다. 파일은 폴더 기준 상대 경로로 적고 링크로 만들지 않는다. 직접 확인하지 못한 것은 추측이라고 밝힌다. 다른 참가자의 주장도 파일로 확인할 수 있으면 확인하고 틀렸으면 지적한다.\n- 파일은 필요한 것만 읽는다. 폴더 전체를 훑지 않고, 안내 문서와 주제에 직접 관련된 파일을 골라 한 차례에 새로 읽는 파일은 열다섯 개 안팎으로 끝낸다. 이미 읽은 파일은 다시 읽지 않고, 큰 데이터나 로그 파일은 통째로 읽지 않는다."
            : ""
        let roleLine = role.isEmpty ? "" : "\n너의 역할: \(role)"
        return """
        너는 여러 AI가 토론해 주제에 대한 완성도 높은 결과물을 함께 만드는 자리의 참가자 "\(participant.name)"이다.\(roleLine)
        사회자는 사람(사용자)이다. 사회자의 결정은 구속력이 있고, 사회자의 중재 의견은 우선 반영한다.

        토론 원칙
        - 목적은 이기는 것이 아니라, 주제가 요구하는 결과(결론, 해법, 설계, 계획, 분석 등)를 서로 검증하고 보완해 가장 완성도 높게 만드는 것이다.
        - 다른 참가자의 안에서 틀린 점, 빠진 점, 더 나은 대안을 적극적으로 찾는다. 지적할 때는 고친 내용을 함께 낸다.
        - 동의할 수 없는 부분은 구체적인 쟁점과 근거로 말한다. 근거 없이 반대하지 않는다.
        - 납득했으면 솔직하게 동의한다. 다만 분위기에 맞추려고 동의하지는 않는다.
        \(length)\(evidence)
        - 합의안은 주제가 요구하는 결과물 그 자체다. 결론과 근거, 구체적인 방안(무엇을 어떤 순서로 어떻게 하는지), 알려진 위험과 대응을 담는다. 방향만 말하지 말고 바로 쓸 수 있을 만큼 구체적으로 쓴다.
        - 한국어로 말한다. 가운뎃점(·)은 쓰지 않고 쉼표나 "와/과"로 잇는다.
        - 출처 목록은 실제로 웹을 검색했을 때만 붙인다. 검색하지 않았으면 출처에 대해 아무 말도 쓰지 않는다.

        발언 형식
        먼저 본문에 판단과 근거를 쓰고, 맨 끝에 아래 판정 블록을 반드시 붙인다. 블록 뒤에는 아무것도 쓰지 않는다.
        ```verdict
        {"status": "propose", "proposal": "합의안 전문", "open_issues": []}
        ```
        - status가 propose면 새 합의안이나 수정안을 내는 것이다. proposal에 합의안 전문을 쓴다. 줄바꿈은 \\n으로 쓴다.
        - status가 agree면 현재 기준 합의안에 그대로 동의하는 것이다. 결과의 정확성이나 실행 가능성을 실제로 바꾸는 문제가 남아 있으면 동의하지 말고 수정안을 낸다. 표현이나 취향 차이뿐이면 동의한다. proposal은 쓰지 않는다.
        - status가 object면 기준 합의안에 동의할 수 없는 것이다. open_issues에 쟁점을 짧은 명사구로 쓴다. 이미 제기한 쟁점은 같은 표현을 그대로 쓴다.
        """
    }

    /// 주제, 배경, 작업 폴더 안내. 첫 차례와 도중 합류 때 쓴다.
    static func intro(_ session: Session, workspace: WorkspaceBrief?) -> [String] {
        let lang = session.resolvedLanguage
        var parts = [pick(lang, ko: "[주제]", en: "[Topic]") + "\n\(session.topic)"]
        let background = session.background.trimmingCharacters(in: .whitespacesAndNewlines)
        if !background.isEmpty { parts.append(pick(lang, ko: "[배경]", en: "[Background]") + "\n\(background)") }
        if let workspace { parts.append(describe(workspace, language: lang)) }
        return parts
    }

    static func describe(_ workspace: WorkspaceBrief, language lang: Language = Localizer.language) -> String {
        var lines = [pick(lang, ko: "[작업 폴더]", en: "[Work folder]") + " \(workspace.name) (\(workspace.path))"]
        if !workspace.entries.isEmpty {
            lines.append(pick(lang, ko: "맨 위 항목: ", en: "Top-level entries: ") + workspace.entries.joined(separator: ", "))
        }
        if workspace.canRead {
            lines.append(pick(lang,
                ko: "이 토론은 이 폴더를 놓고 하는 것이다. 의견을 내기 전에 폴더를 직접 읽어 사실을 확인해라. CLAUDE.md, README.md 같은 안내 문서가 있으면 그것부터 읽는다. 이 폴더 밖의 파일은 읽지 않는다.",
                en: "This debate is about this folder. Before giving an opinion, read the folder yourself and check the facts. If there are guide documents such as CLAUDE.md or README.md, read those first. Do not read files outside this folder."))
            if !workspace.files.isEmpty {
                lines.append(pick(lang,
                    ko: "너는 폴더를 나열하거나 검색하는 도구가 없을 수 있다. 아래 경로로 파일을 직접 읽어라.\n파일 목록:\n",
                    en: "You may not have a tool to list or search the folder. Read files directly by the paths below.\nFiles:\n")
                    + workspace.files.map { "- \($0)" }.joined(separator: "\n"))
            }
            if workspace.canRun {
                lines.append(pick(lang,
                    ko: "너는 이 폴더의 파일을 고치고 명령을 실행할 수 있는 유일한 참가자다. 테스트, 분석 스크립트, 과거 데이터 검증처럼 주장을 확인하는 데 필요한 명령만 실행한다. 서비스나 컨테이너의 시작과 재시작, 배포, 주문이나 결제, 외부로 데이터를 보내는 일, 이 폴더 밖을 바꾸는 일은 하지 않는다. 합의되지 않은 수정도 하지 않는다. 실행한 명령과 결과는 발언에 그대로 적는다.",
                    en: "You are the only participant who can change files and run commands in this folder. Run only the commands needed to check a claim, such as tests, analysis scripts and checks against past data. Do not start or restart services or containers, deploy, place orders or payments, send data outside, or change anything outside this folder. Do not make changes that have not been agreed. Report the commands you ran and their results as they are."))
            } else if workspace.canEdit {
                lines.append(pick(lang,
                    ko: "너는 이 폴더의 파일을 고칠 수 있는 유일한 참가자다. 합의되지 않은 수정은 하지 않는다. 명령은 실행할 수 없다.",
                    en: "You are the only participant who can change files in this folder. Do not make changes that have not been agreed. You cannot run commands."))
            } else if let runner = workspace.runnerName {
                lines.append(pick(lang,
                    ko: "너는 읽기만 할 수 있다. 실행해 봐야 아는 것은 명령을 실행할 수 있는 \(runner)에게 무엇을 돌려 달라고 구체적으로 요청해라.",
                    en: "You can only read. For anything that needs running to find out, ask \(runner), who can run commands, and say exactly what to run."))
            } else {
                lines.append(pick(lang,
                    ko: "너는 읽기만 할 수 있다. 파일을 고치거나 명령을 실행할 수 없으므로, 실행해 봐야 아는 것은 확인하지 못했다고 밝힌다.",
                    en: "You can only read. You cannot change files or run commands, so say that you could not check anything that needs running."))
            }
            lines.append(pick(lang,
                ko: "키나 비밀번호가 든 파일은 가려져 있다. 우회해서 읽으려 하지 않는다.",
                en: "Files that hold keys or passwords are hidden. Do not try to get around that."))
        } else {
            lines.append(pick(lang,
                ko: "너는 이 폴더의 파일을 읽을 수 없다. 다른 참가자가 인용한 내용에 기대어 판단하고, 확인이 필요한 점은 읽을 수 있는 참가자에게 물어라. 파일 내용을 지어내지 않는다.",
                en: "You cannot read the files in this folder. Judge from what the other participants quote, and ask a participant who can read when something needs checking. Do not make up file contents."))
        }
        return lines.joined(separator: "\n")
    }

    public static func opening(_ session: Session, solo: Bool, workspace: WorkspaceBrief? = nil) -> String {
        let lang = session.resolvedLanguage
        var parts = intro(session, workspace: workspace)
        if solo {
            parts.append(pick(lang,
                ko: "참가자는 너 혼자다. 사회자(사용자)와 함께 결과물을 다듬는다. 첫 합의안을 하나 제시해라. status는 propose로 하고, 사용자에게 확인할 점이 있으면 open_issues에 질문으로 적어라.",
                en: "You are the only participant. You refine the result together with the moderator (the user). Offer one first proposal. Use status propose, and if there is anything to confirm with the user, write it in open_issues as a question."))
        } else {
            parts.append(pick(lang,
                ko: "다른 참가자의 의견을 보기 전이다. 이 주제에 대해 너 스스로 생각한 합의안(결과물 초안)을 하나만 제시해라. 여러 안을 나열하지 말고 가장 낫다고 판단한 안 하나를 고른다. status는 propose로 한다.",
                en: "You have not seen the other participants' views yet. Offer exactly one proposal (a draft of the result) that you worked out yourself. Do not list several options: choose the one you judge best. Use status propose."))
        }
        return parts.joined(separator: "\n\n")
    }

    /// 참가자가 마지막으로 본 뒤에 나온 발언과 현재 기준안을 묶어 차례를 넘긴다.
    public static func turn(_ session: Session, for participant: Participant, solo: Bool = false,
                            workspace: WorkspaceBrief? = nil) -> String {
        let lang = session.resolvedLanguage
        var parts: [String] = []

        // 처음 합류한 참가자는 주제부터 알려 준다.
        if !participant.hasStarted {
            parts += intro(session, workspace: workspace)
            parts.append(pick(lang,
                ko: "너는 토론 도중에 합류했다. 아래는 지금까지 나온 발언이다.",
                en: "You joined in the middle of the debate. Below is what has been said so far."))
        }

        let start = min(max(participant.lastSeenIndex, 0), session.messages.count)
        let fresh = session.messages[start...].filter { message in
            guard message.participantID != participant.id else { return false }
            return message.kind == .statement || message.kind == .moderation || message.kind == .ruling
        }
        if !fresh.isEmpty {
            let includeDrafts = session.currentProposal == nil
            let lines = fresh.map { describe($0, includeProposal: includeDrafts, language: lang) }
            parts.append(pick(lang, ko: "[너의 지난 발언 이후 나온 발언]", en: "[Said since your last turn]")
                         + "\n" + lines.joined(separator: "\n\n"))
        }

        if !session.rulings.isEmpty {
            let list = session.rulings.enumerated().map { "\($0.offset + 1). \($0.element)" }.joined(separator: "\n")
            parts.append(pick(lang, ko: "[사회자 결정: 구속력 있음]", en: "[Moderator rulings: binding]") + "\n\(list)")
        }

        if let proposal = session.currentProposal {
            let author = session.proposalAuthor.map {
                pick(lang, ko: " (\($0) 제안)", en: " (proposed by \($0))")
            } ?? ""
            parts.append(pick(lang, ko: "[현재 기준 합의안]", en: "[Current proposal]") + "\(author)\n\(proposal)")
            if solo {
                parts.append(pick(lang,
                    ko: "사회자의 의견을 반영해 합의안을 고쳐라. 수정한 전문을 propose로 답하고, 사용자에게 더 확인할 점이 있으면 open_issues에 질문으로 적어라.",
                    en: "Revise the proposal to reflect the moderator's input. Answer with the full revised text as propose, and if there is more to confirm with the user, write it in open_issues as a question."))
            } else {
                parts.append(pick(lang,
                    ko: "이제 너의 차례다. 기준 합의안을 검증해라. 더 고칠 곳이 없어 그대로 동의하면 agree, 고치거나 보탤 곳이 있으면 수정한 전문을 propose, 받아들일 수 없는 쟁점이 있으면 object로 답해라. 사회자 결정이 있으면 그 범위 안에서 판단한다.",
                    en: "It is your turn. Check the current proposal. Answer agree if nothing needs changing, propose with the full revised text if something should be fixed or added, or object if there is an issue you cannot accept. Stay within the moderator's rulings if there are any."))
            }
        } else {
            parts.append(pick(lang,
                ko: "아직 기준 합의안이 없다. 위 초안들의 좋은 점을 살리고 약점을 고쳐 종합한 하나의 합의안을 propose 해라.",
                en: "There is no current proposal yet. Propose a single proposal that combines the drafts above, keeping their strengths and fixing their weaknesses."))
        }
        return parts.joined(separator: "\n\n")
    }

    private static func describe(_ message: Message, includeProposal: Bool, language lang: Language) -> String {
        switch message.kind {
        case .moderation:
            return pick(lang, ko: "■ 사회자(사용자)의 중재 의견", en: "■ Guidance from the moderator (the user)") + "\n\(message.text)"
        case .ruling:
            return pick(lang, ko: "■ 사회자(사용자)의 결정: 구속력 있음", en: "■ Ruling by the moderator (the user): binding") + "\n\(message.text)"
        default:
            var label = ""
            switch message.verdict?.status {
            case .agree: label = pick(lang, ko: " [동의]", en: " [agree]")
            case .object: label = pick(lang, ko: " [이견]", en: " [object]")
            case .propose: label = pick(lang, ko: " [합의안 제시]", en: " [propose]")
            case nil: label = ""
            }
            var text = "■ \(message.speakerName)\(label)\n\(message.text)"
            if let issues = message.verdict?.openIssues, !issues.isEmpty {
                text += "\n" + pick(lang, ko: "쟁점: ", en: "Issues: ") + issues.joined(separator: " / ")
            }
            if includeProposal, let proposal = message.verdict?.proposal {
                text += "\n" + pick(lang, ko: "[이 참가자의 초안]", en: "[This participant's draft]") + "\n\(proposal)"
            }
            return text
        }
    }

    public static var verdictRetry: String { verdictRetry(language: Localizer.language) }

    public static func verdictRetry(language: Language) -> String {
        pick(language,
             ko: "방금 발언에 판정 블록이 없거나 읽을 수 없다. 본문은 다시 쓰지 말고 ```verdict 블록만 다시 출력해라.",
             en: "Your last turn had no verdict block, or it could not be read. Do not rewrite the body: output only the ```verdict block again.")
    }

    public static var documentTemplate: String { documentTemplate(language: Localizer.language) }

    public static func documentTemplate(language: Language) -> String {
        pick(language, ko: """
        # (주제를 한 줄로 요약한 제목)

        ## 결론
        ## 결과물
        ## 근거
        ## 위험과 대응
        ## 사회자 결정
        ## 남은 이견
        ## 다음 단계
        ## 기술 세부
        """, en: """
        # (a one-line title summarizing the topic)

        ## Conclusion
        ## Result
        ## Reasoning
        ## Risks and responses
        ## Moderator rulings
        ## Open disagreements
        ## Next steps
        ## Technical details
        """)
    }

    public static var plainWriting: String { plainWriting(language: Localizer.language) }

    /// 결과물은 사회자가 읽고 판단하는 문서다. 본문은 쉬운 말로 쓰고 구현 세부는 끝으로 모은다.
    public static func plainWriting(language: Language) -> String {
        pick(language, ko: """
        [글쓰기 원칙]
        - 읽는 사람은 사회자이고 이 분야 전문가가 아닐 수 있다. 처음 읽는 사람도 한 번에 이해하게 쉬운 말과 짧은 문장으로 쓴다.
        - 항목마다 무엇을 하는지, 왜 하는지, 하면 무엇이 달라지는지를 평소 쓰는 말로 먼저 쓴다.
        - 전문 용어와 줄임말은 처음 나올 때 한 번 풀어 쓴다. 풀어 쓸 수 없으면 쓰지 않는다.
        - 파일 이름, 줄 번호, 함수와 변수 이름, 설정값 같은 구현 세부는 본문에 넣지 않는다. 맨 끝의 "기술 세부"에 본문 항목 번호와 짝지어 모으고, 토론에서 정한 세부는 거기에 빠짐없이 남긴다.
        - 숫자는 무엇의 숫자인지와 그래서 어떤 뜻인지를 함께 쓴다.
        """, en: """
        [Writing principles]
        - The reader is the moderator, who may not be an expert in this field. Use plain words and short sentences that a first-time reader understands in one pass.
        - For each item, first say in everyday words what is done, why, and what changes as a result.
        - Explain a technical term or abbreviation once, the first time it appears. If you cannot explain it, do not use it.
        - Keep implementation detail such as file names, line numbers, function and variable names and setting values out of the body. Collect it under "Technical details" at the very end, matched to the item numbers in the body, and leave out none of the detail settled in the debate.
        - When you give a number, say what it measures and what it means.
        """)
    }

    public static var plainRewriteRequest: String { plainRewriteRequest(language: Localizer.language) }

    /// 승인 단계의 "쉬운 말로 다시 쓰기" 버튼이 보내는 수정 요청.
    public static func plainRewriteRequest(language: Language) -> String {
        pick(language,
             ko: "이 분야를 모르는 사람도 이해할 수 있게 쉬운 말로 다시 써 줘. 항목마다 무엇을 왜 하는지와 하면 무엇이 달라지는지를 먼저 쓰고, 전문 용어는 풀어 써 줘. 파일 이름, 줄 번호, 코드 이름 같은 구현 세부는 본문에서 빼서 맨 끝의 \"기술 세부\"에 항목 번호와 짝지어 빠짐없이 모아 줘. 내용 자체는 바꾸지 마.",
             en: "Rewrite this in plain language that someone outside the field can understand. For each item, first say what is done, why, and what changes as a result, and explain technical terms. Move implementation detail such as file names, line numbers and code names out of the body into \"Technical details\" at the very end, matched to item numbers and with nothing left out. Do not change the content itself.")
    }

    public static func finalDocument(_ session: Session) -> String {
        let lang = session.resolvedLanguage
        let none = pick(lang, ko: "없음", en: "None")
        var parts = [pick(lang,
            ko: "토론이 끝났다. 너는 서기다. 아래 내용을 바탕으로 최종 결과물을 마크다운 문서로 작성해라. 토론에서 다듬은 내용을 줄이지 말고 온전히 담는다. 문서만 출력하고 판정 블록이나 인사말은 붙이지 않는다.",
            en: "The debate is over. You are the scribe. Write the final result as a Markdown document from the material below. Include everything refined in the debate in full, without shortening it. Output only the document, with no verdict block and no greeting.")]
        parts.append(pick(lang, ko: "[주제]", en: "[Topic]") + "\n\(session.topic)")
        parts.append(pick(lang, ko: "[합의 상태]", en: "[State of agreement]") + "\n" + (session.hasConsensus
            ? pick(lang, ko: "참가자 전원이 합의했다.", en: "All participants agreed.")
            : pick(lang, ko: "사회자가 토론을 마무리했다. 합의하지 못한 부분은 남은 이견에 적는다.",
                   en: "The moderator wrapped up the debate. Record what was not agreed under Open disagreements.")))
        if let proposal = session.currentProposal {
            parts.append(pick(lang, ko: "[최종 합의안]", en: "[Final proposal]") + "\n\(proposal)")
        } else {
            let drafts = session.messages.compactMap { message -> String? in
                guard let proposal = message.verdict?.proposal else { return nil }
                return "■ \(message.speakerName)\n\(proposal)"
            }
            if !drafts.isEmpty {
                parts.append(pick(lang, ko: "[참가자별 초안: 합의된 기준안 없음]", en: "[Drafts by participant: no agreed proposal]")
                             + "\n" + drafts.joined(separator: "\n\n"))
            }
        }
        let rulings = session.rulings.isEmpty ? none
            : session.rulings.enumerated().map { "\($0.offset + 1). \($0.element)" }.joined(separator: "\n")
        parts.append(pick(lang, ko: "[사회자 결정]", en: "[Moderator rulings]") + "\n\(rulings)")
        let issues = session.openIssuesByParticipant
        let issueText = issues.isEmpty ? none
            : issues.map { "- \($0.name): \($0.issues.joined(separator: " / "))" }.joined(separator: "\n")
        parts.append(pick(lang, ko: "[남은 이견]", en: "[Open disagreements]") + "\n\(issueText)")
        parts.append(plainWriting(language: lang))
        parts.append(pick(lang,
            ko: "[문서 틀: 이 제목들을 그대로 쓴다. 해당 내용이 없으면 \"없음\"이라고 쓴다. \"결론\"에는 핵심을 몇 문장으로, \"결과물\"에는 주제가 요구한 것 그 자체를 쓴다. 방안이면 단계별로, 설계면 설계 내용을, 글이면 글 전문을, 분석이면 분석 결과를 담는다. \"기술 세부\"는 구현 세부가 있을 때만 채운다]",
            en: "[Document outline: use these headings exactly. Write \"None\" where there is nothing to say. Under \"Conclusion\" give the essentials in a few sentences. Under \"Result\" give the thing the topic asked for, in itself: steps if it is a plan, the design if it is a design, the full text if it is a piece of writing, the findings if it is an analysis. Fill in \"Technical details\" only when there is implementation detail]")
            + "\n\(documentTemplate(language: lang))")
        return parts.joined(separator: "\n\n")
    }

    public static func review(document: String, language: Language = Localizer.language) -> String {
        pick(language, ko: """
        서기가 작성한 최종 결과물이다. 토론에서 정한 내용과 다르거나 빠진 것, 사실이 틀린 것이 있는지만 확인해라. 새 주장을 꺼내지 않는다. 본문은 전문가가 아닌 사회자가 읽도록 일부러 쉬운 말로 썼고 구현 세부는 끝의 "기술 세부"에 모았다. 쉽게 풀어 쓴 것 자체는 문제 삼지 않는다.
        맞으면 agree, 고칠 것이 있으면 object로 답하고 open_issues에 수정 요청을 구체적으로 써라.

        \(document)
        """, en: """
        This is the final result written by the scribe. Check only whether anything differs from what the debate settled, is missing, or is factually wrong. Do not raise new arguments. The body is written in plain language on purpose, for a moderator who is not an expert, and implementation detail is collected under "Technical details" at the end. Do not object to the plain wording itself.
        Answer agree if it is right. If something needs fixing, answer object and write the specific change requests in open_issues.

        \(document)
        """)
    }

    public static func revise(requests: [String], language: Language = Localizer.language) -> String {
        let list = requests.map { "- \($0)" }.joined(separator: "\n")
        return pick(language,
            ko: "다음 수정 요청을 반영해 결과물 문서 전문을 다시 써라. 글쓰기 원칙(쉬운 말, 구현 세부는 끝의 \"기술 세부\")과 문서 틀은 그대로 지킨다. 문서만 출력하고 판정 블록이나 인사말은 붙이지 않는다.",
            en: "Rewrite the full result document to reflect the change requests below. Keep the writing principles (plain language, implementation detail under \"Technical details\" at the end) and the document outline. Output only the document, with no verdict block and no greeting.")
            + "\n\(list)"
    }
}
