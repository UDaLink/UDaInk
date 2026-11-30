import Foundation

// MARK: - 基础 Markdown 解析

/// 只解析小说正文会用到的 Markdown 子集：标题、粗体、斜体、引用、列表和反引号。
/// 不引入第三方解析器，保证导出结果与编辑器中的纯文本一致。
public enum UDaExportMarkdownParser {
    public static func paragraphs(from raw: String) -> [UDaExportParagraph] {
        let normalized = raw
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        let lines = normalized.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)

        var result: [UDaExportParagraph] = []
        var bodyLines: [String] = []

        func flushBody() {
            guard !bodyLines.isEmpty else { return }
            let text = bodyLines.joined(separator: "\n")
            bodyLines.removeAll()
            let runs = inlineRuns(in: text)
            if !runs.allSatisfy({ $0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) {
                result.append(UDaExportParagraph(style: .body, runs: runs))
            }
        }

        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty {
                flushBody()
                continue
            }

            if let heading = headingText(from: trimmed) {
                flushBody()
                result.append(UDaExportParagraph(style: heading.style, runs: inlineRuns(in: heading.text)))
                continue
            }

            if let item = listItemText(from: trimmed) {
                flushBody()
                result.append(UDaExportParagraph(style: .listItem, runs: inlineRuns(in: item)))
                continue
            }

            if trimmed.hasPrefix(">") {
                flushBody()
                let quote = trimmed.dropFirst().trimmingCharacters(in: .whitespaces)
                result.append(UDaExportParagraph(style: .quote, runs: inlineRuns(in: quote)))
                continue
            }

            bodyLines.append(line.trimmingCharacters(in: .whitespaces))
        }
        flushBody()
        return result
    }

    public static func plainText(from raw: String) -> String {
        paragraphs(from: raw)
            .map { paragraph in
                let prefix = paragraph.style == .listItem ? "· " : ""
                return prefix + paragraph.plainText
            }
            .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .joined(separator: "\n\n")
    }

    private static func headingText(from line: String) -> (style: UDaExportParagraph.Style, text: String)? {
        var level = 0
        var index = line.startIndex
        while index < line.endIndex, line[index] == "#" {
            level += 1
            index = line.index(after: index)
        }
        guard level > 0, level <= 6, index < line.endIndex, line[index].isWhitespace else { return nil }
        let text = String(line[index...]).trimmingCharacters(in: .whitespaces)
        let style: UDaExportParagraph.Style
        switch level {
        case 1: style = .heading1
        case 2: style = .heading2
        default: style = .heading3
        }
        return (style, text)
    }

    private static func listItemText(from line: String) -> String? {
        if let first = line.first, ["-", "*", "+"].contains(first) {
            let rest = String(line.dropFirst())
            guard rest.first?.isWhitespace == true else { return nil }
            return rest.trimmingCharacters(in: .whitespaces)
        }

        var digits = ""
        var index = line.startIndex
        while index < line.endIndex, line[index].isNumber {
            digits.append(line[index])
            index = line.index(after: index)
        }
        guard !digits.isEmpty, index < line.endIndex, line[index] == "." else { return nil }
        let afterDot = line.index(after: index)
        guard afterDot < line.endIndex, line[afterDot].isWhitespace else { return nil }
        return String(line[afterDot...]).trimmingCharacters(in: .whitespaces)
    }

    private static func inlineRuns(in text: String) -> [UDaExportRun] {
        var runs: [UDaExportRun] = []
        var buffer = ""
        var index = text.startIndex

        func flush() {
            guard !buffer.isEmpty else { return }
            runs.append(UDaExportRun(text: buffer))
            buffer.removeAll(keepingCapacity: true)
        }

        func findClosing(_ marker: String, from start: String.Index) -> Range<String.Index>? {
            guard let range = text.range(of: marker, range: start..<text.endIndex) else { return nil }
            return range
        }

        while index < text.endIndex {
            let character = text[index]

            if character == "\\" {
                let next = text.index(after: index)
                if next < text.endIndex {
                    buffer.append(text[next])
                    index = text.index(after: next)
                } else {
                    buffer.append(character)
                    index = next
                }
                continue
            }

            if character == "*" || character == "_" {
                let doubled = String(character) + String(character)
                if text[index...].hasPrefix(doubled) {
                    let contentStart = text.index(index, offsetBy: 2)
                    if let closing = findClosing(doubled, from: contentStart) {
                        flush()
                        let content = String(text[contentStart..<closing.lowerBound])
                        if !content.isEmpty {
                            runs.append(UDaExportRun(text: content, isBold: true))
                        }
                        index = closing.upperBound
                        continue
                    }
                } else {
                    let contentStart = text.index(after: index)
                    if let closing = findClosing(String(character), from: contentStart) {
                        flush()
                        let content = String(text[contentStart..<closing.lowerBound])
                        if !content.isEmpty {
                            runs.append(UDaExportRun(text: content, isItalic: true))
                        }
                        index = closing.upperBound
                        continue
                    }
                }
            }

            if character == "`" {
                let contentStart = text.index(after: index)
                if let closing = findClosing("`", from: contentStart) {
                    flush()
                    let content = String(text[contentStart..<closing.lowerBound])
                    if !content.isEmpty {
                        runs.append(UDaExportRun(text: content))
                    }
                    index = closing.upperBound
                    continue
                }
            }

            buffer.append(character)
            index = text.index(after: index)
        }

        flush()
        return runs.isEmpty ? [UDaExportRun(text: text)] : runs
    }
}
