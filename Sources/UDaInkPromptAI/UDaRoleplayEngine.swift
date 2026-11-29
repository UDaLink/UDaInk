import Foundation
import UDaInkPromptCore

public enum UDaRoleplaySpeaker: Equatable {
    case director
    case character(UUID)
}

public struct UDaRoleplayStep {
    public var speaker: UDaRoleplaySpeaker
    public var displayName: String
    public var systemPrompt: String
    public var userPrompt: String
    public var modelID: UUID?
}

/// 演绎室引擎：决定下一位发言者，并组装导演 / 角色的提示词。
public enum UDaRoleplayEngine {
    public static func transcriptText(_ entries: [UDaTranscriptEntry], limit: Int = 12) -> String {
        let sliced = entries.suffix(limit)
        return sliced.map { entry in
            "【\(entry.speakerName)】\(entry.text)"
        }.joined(separator: "\n")
    }

    public static func nextSpeaker(session: UDaRoleplaySession, characterAssets: [UDaAsset]) -> UDaRoleplaySpeaker? {
        guard !characterAssets.isEmpty else { return nil }
        if session.transcript.isEmpty { return .director }

        let lastDirectorIndex = session.transcript.lastIndex(where: { $0.kind == .director })
        if let lastDirectorIndex {
            let after = session.transcript[(lastDirectorIndex + 1)...]
            let spokenAfter = after.filter { $0.kind == .character }.count
            if spokenAfter < characterAssets.count {
                return .character(characterAssets[spokenAfter].id)
            }
            return .director
        }
        // 没有导演开场但已有角色发言：继续按轮次补齐。
        let spoken = session.transcript.filter { $0.kind == .character }.count
        if spoken < characterAssets.count {
            return .character(characterAssets[spoken].id)
        }
        return .director
    }

    public static func prepareStep(
        session: UDaRoleplaySession,
        document: UDaProjectDocument,
        defaultModelID: UUID?
    ) -> UDaRoleplayStep? {
        let characters = session.characterAssetIDs.compactMap { id in
            document.assets.first(where: { $0.id == id })
        }
        guard let speaker = nextSpeaker(session: session, characterAssets: characters) else {
            return nil
        }

        var variables: [String: String] = [
            "scene": session.scene,
            "transcript": transcriptText(session.transcript)
        ]

        switch speaker {
        case .director:
            guard let template = document.template(for: .directorScene) else { return nil }
            let context = UDaPromptContext(
                project: document.project,
                assets: document.assets,
                explicitAssets: characters,
                extraVariables: variables
            )
            let composed = UDaPromptComposer.compose(
                templateText: template.prompt,
                context: context,
                includeGlobal: true,
                includeVolume: false,
                includeChapter: false
            )
            let modelID = session.directorProfileID
                ?? UDaModelResolver.resolve(
                    template: template,
                    chapter: nil,
                    volume: nil,
                    project: document.project,
                    appDefault: defaultModelID
                ).profileID
            return UDaRoleplayStep(
                speaker: .director,
                displayName: "导演",
                systemPrompt: composed.systemPrompt,
                userPrompt: composed.userPrompt,
                modelID: modelID
            )

        case .character(let characterID):
            guard let character = document.assets.first(where: { $0.id == characterID }),
                  let template = document.template(for: .characterTurn) else { return nil }
            let name = character.character?.displayName ?? character.title
            variables["character.name"] = name
            variables["character.persona"] = character.content
            let context = UDaPromptContext(
                project: document.project,
                assets: document.assets,
                explicitAssets: [character],
                extraVariables: variables
            )
            let composed = UDaPromptComposer.compose(
                templateText: template.prompt,
                context: context,
                includeGlobal: true,
                includeVolume: false,
                includeChapter: false
            )
            let modelID = character.character?.modelProfileID
                ?? UDaModelResolver.resolve(
                    template: template,
                    chapter: nil,
                    volume: nil,
                    project: document.project,
                    appDefault: defaultModelID
                ).profileID
            return UDaRoleplayStep(
                speaker: .character(characterID),
                displayName: name,
                systemPrompt: composed.systemPrompt,
                userPrompt: composed.userPrompt,
                modelID: modelID
            )
        }
    }
}
