import Foundation

/// 模型路由：任务模板 → 章 → 篇 → 卷 → 项目 → 应用默认，逐级向上回退。
public enum UDaModelResolver {
    public struct Resolution: Equatable {
        public var profileID: UUID?
        public var source: String

        public init(profileID: UUID?, source: String) {
            self.profileID = profileID
            self.source = source
        }
    }

    public static func resolve(
        template: UDaTaskTemplate?,
        chapter: UDaChapter?,
        part: UDaPart? = nil,
        volume: UDaVolume?,
        project: UDaProject?,
        appDefault: UUID?
    ) -> Resolution {
        if let id = template?.modelProfileID {
            return Resolution(profileID: id, source: "任务模板")
        }
        if let id = chapter?.modelProfileID {
            return Resolution(profileID: id, source: "本章")
        }
        if let id = part?.modelProfileID {
            return Resolution(profileID: id, source: "本篇")
        }
        if let id = volume?.modelProfileID {
            return Resolution(profileID: id, source: "本卷")
        }
        if let id = project?.defaultModelProfileID {
            return Resolution(profileID: id, source: "项目默认")
        }
        return Resolution(profileID: appDefault, source: "应用默认")
    }
}
