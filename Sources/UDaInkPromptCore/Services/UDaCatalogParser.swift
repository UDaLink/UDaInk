import Foundation

public struct UDaCatalogEntry: Equatable {
    public var index: Int
    public var title: String
    public var summary: String

    public init(index: Int, title: String, summary: String = "") {
        self.index = index
        self.title = title
        self.summary = summary
    }
}

/// 解析「章节目录」生成结果：优先识别 `序号|标题|梗概`，同时兼容 `1. 标题｜梗概`、`第1章 标题：梗概` 等写法。
public enum UDaCatalogParser {
    public static func parse(_ text: String, unit: String = "章") -> [UDaCatalogEntry] {
        var entries: [UDaCatalogEntry] = []
        let lines = text.components(separatedBy: .newlines)

        for rawLine in lines {
            var line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty else { continue }
            line = line.replacingOccurrences(of: "**", with: "")
            line = line.trimmingCharacters(in: CharacterSet(charactersIn: "-*# "))

            if let entry = parsePipeStyle(line, unit: unit) ?? parseDotStyle(line) ?? parseChineseStyle(line, unit: unit) {
                entries.append(entry)
            }
        }

        // 若模型输出的是连续编号，按出现顺序补正序号。
        if entries.isEmpty {
            for (offset, rawLine) in lines.enumerated() {
                let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !line.isEmpty else { continue }
                let compact = line.replacingOccurrences(of: "**", with: "")
                if compact.count <= 40 {
                    entries.append(UDaCatalogEntry(index: offset + 1, title: compact, summary: ""))
                }
            }
        }
        return entries
    }

    private static func parsePipeStyle(_ line: String, unit: String) -> UDaCatalogEntry? {
        let separators = ["|", "｜"]
        for separator in separators {
            var parts = line.components(separatedBy: separator)
                .map { $0.trimmingCharacters(in: .whitespaces) }
            guard parts.count >= 2 else { continue }

            var index = Int(parts[0]) ?? 0
            var titleIndex = 1
            let unitPattern = NSRegularExpression.escapedPattern(for: unit)
            if let regex = try? NSRegularExpression(pattern: "^第([0-9]+)\(unitPattern)$"),
               let match = regex.firstMatch(in: parts[0], options: [], range: NSRange(location: 0, length: (parts[0] as NSString).length)) {
                index = Int((parts[0] as NSString).substring(with: match.range(at: 1))) ?? 0
                parts.removeFirst()
                titleIndex = 0
            }

            guard parts.count > titleIndex else { continue }
            let title = parts[titleIndex]
            guard !title.isEmpty else { continue }
            let summary = parts.count > titleIndex + 1
                ? parts.dropFirst(titleIndex + 1).joined(separator: " ").trimmingCharacters(in: .whitespaces)
                : ""
            return UDaCatalogEntry(index: index, title: title, summary: summary)
        }
        return nil
    }

    private static func parseDotStyle(_ line: String) -> UDaCatalogEntry? {
        guard let regex = try? NSRegularExpression(pattern: "^\\d+[.、]\\s*(.+)$", options: []) else {
            return nil
        }
        let nsLine = line as NSString
        guard let match = regex.firstMatch(in: line, options: [], range: NSRange(location: 0, length: nsLine.length)) else {
            return nil
        }
        let body = nsLine.substring(with: match.range(at: 1))
        let pieces = body.components(separatedBy: CharacterSet(charactersIn: "｜|:："))
        let title = pieces[0].trimmingCharacters(in: .whitespaces)
        guard !title.isEmpty else { return nil }
        let summary = pieces.count > 1 ? pieces.dropFirst().joined(separator: " ").trimmingCharacters(in: .whitespaces) : ""
        return UDaCatalogEntry(index: 0, title: title, summary: summary)
    }

    private static func parseChineseStyle(_ line: String, unit: String) -> UDaCatalogEntry? {
        let unitPattern = NSRegularExpression.escapedPattern(for: unit)
        guard let regex = try? NSRegularExpression(
            pattern: "^第[0-9一二三四五六七八九十百千]+\(unitPattern)[\\s　]*([^:：｜|]+)(?:[:：｜|](.*))?$",
            options: []
        ) else {
            return nil
        }
        let nsLine = line as NSString
        guard let match = regex.firstMatch(in: line, options: [], range: NSRange(location: 0, length: nsLine.length)) else {
            return nil
        }
        let title = nsLine.substring(with: match.range(at: 1)).trimmingCharacters(in: .whitespaces)
        guard !title.isEmpty else { return nil }
        let summary: String
        if match.range(at: 2).location != NSNotFound {
            summary = nsLine.substring(with: match.range(at: 2)).trimmingCharacters(in: .whitespaces)
        } else {
            summary = ""
        }
        return UDaCatalogEntry(index: 0, title: title, summary: summary)
    }
}
