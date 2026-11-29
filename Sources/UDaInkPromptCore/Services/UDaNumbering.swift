import Foundation

/// 全书的卷、篇、章编号规则。
public enum UDaNumberingMode: String, Codable, CaseIterable, Identifiable, Equatable {
    /// 卷、篇、章各自使用全书独立的连续计数。
    case unified
    /// 卷号全书连续；篇在每卷内重新编号；章在每篇内重新编号。
    case hierarchical

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .unified: return "统一编号"
        case .hierarchical: return "分层编号"
        }
    }

    public var summary: String {
        switch self {
        case .unified:
            return "卷、篇、章各自在全书内连续编号；不计号的整段内容会被跳过。"
        case .hierarchical:
            return "卷号全书连续；每卷的篇、每篇的章分别从 1 开始。"
        }
    }
}

/// 一次编号计算的结果。所有界面与提示词都从这里取编号，避免各处自行数数组。
public struct UDaNumberingAssignments: Equatable {
    public var mode: UDaNumberingMode
    public var volumeNumbers: [UUID: Int]
    public var partNumbers: [UUID: Int]
    public var chapterNumbers: [UUID: Int]

    public init(
        mode: UDaNumberingMode,
        volumeNumbers: [UUID: Int] = [:],
        partNumbers: [UUID: Int] = [:],
        chapterNumbers: [UUID: Int] = [:]
    ) {
        self.mode = mode
        self.volumeNumbers = volumeNumbers
        self.partNumbers = partNumbers
        self.chapterNumbers = chapterNumbers
    }

    public func volumeNumber(for volume: UDaVolume) -> Int? {
        volumeNumbers[volume.id]
    }

    public func partNumber(for part: UDaPart) -> Int? {
        partNumbers[part.id]
    }

    public func chapterNumber(for chapter: UDaChapter) -> Int? {
        chapterNumbers[chapter.id]
    }

    public func volumeNumber(for id: UUID) -> Int? {
        volumeNumbers[id]
    }

    public func partNumber(for id: UUID) -> Int? {
        partNumbers[id]
    }

    public func chapterNumber(for id: UUID) -> Int? {
        chapterNumbers[id]
    }

    /// 卷的完整显示名，例如“第1卷”或“第1卷 · 山门风雪”。
    public func displayTitle(for volume: UDaVolume) -> String {
        UDaNumbering.displayTitle(number: volumeNumber(for: volume), unit: "卷", title: volume.title)
    }

    public func displayTitle(for part: UDaPart) -> String {
        UDaNumbering.displayTitle(number: partNumber(for: part), unit: "篇", title: part.title)
    }

    public func displayTitle(for chapter: UDaChapter) -> String {
        UDaNumbering.displayTitle(number: chapterNumber(for: chapter), unit: "章", title: chapter.title)
    }

    /// 只取编号部分；不计号时为 nil。
    public func numberLabel(for volume: UDaVolume) -> String? {
        volumeNumber(for: volume).map { "第\($0)卷" }
    }

    public func numberLabel(for part: UDaPart) -> String? {
        partNumber(for: part).map { "第\($0)篇" }
    }

    public func numberLabel(for chapter: UDaChapter) -> String? {
        chapterNumber(for: chapter).map { "第\($0)章" }
    }
}

public enum UDaNumbering {
    /// 按当前项目模式与结构顺序计算编号。
    ///
    /// 规则：
    /// - 某一项不计号时，它和它的整棵下级结构都不显示编号，也不占用计数。
    /// - 统一编号：卷、篇、章分别使用独立的全局连续计数。
    /// - 分层编号：卷号全书连续；篇按卷重新从 1 开始；章按篇重新从 1 开始。
    public static func assignments(for project: UDaProject) -> UDaNumberingAssignments {
        var result = UDaNumberingAssignments(mode: project.numberingMode)
        var globalVolume = 0
        var globalPart = 0
        var globalChapter = 0

        for volume in project.volumes {
            let volumeIsNumbered = volume.isNumbered
            if volumeIsNumbered {
                globalVolume += 1
                result.volumeNumbers[volume.id] = globalVolume
            }

            var localPart = 0
            for part in volume.parts {
                let partIsNumbered = volumeIsNumbered && part.isNumbered
                if partIsNumbered {
                    let partNumber: Int
                    switch project.numberingMode {
                    case .unified:
                        globalPart += 1
                        partNumber = globalPart
                    case .hierarchical:
                        localPart += 1
                        partNumber = localPart
                    }
                    result.partNumbers[part.id] = partNumber
                }

                var localChapter = 0
                for chapter in part.chapters {
                    guard partIsNumbered, chapter.isNumbered else { continue }
                    let chapterNumber: Int
                    switch project.numberingMode {
                    case .unified:
                        globalChapter += 1
                        chapterNumber = globalChapter
                    case .hierarchical:
                        localChapter += 1
                        chapterNumber = localChapter
                    }
                    result.chapterNumbers[chapter.id] = chapterNumber
                }
            }
        }

        return result
    }

    /// 组合“第N卷/篇/章”和自定义标题；没有标题时只显示编号，不计号时只显示标题。
    public static func displayTitle(number: Int?, unit: String, title: String) -> String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if let number {
            let label = "第\(number)\(unit)"
            return trimmed.isEmpty ? label : "\(label) · \(trimmed)"
        }
        return trimmed.isEmpty ? "未命名\(unit)" : trimmed
    }

}
