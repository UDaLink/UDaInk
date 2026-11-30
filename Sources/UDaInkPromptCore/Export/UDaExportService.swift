import Foundation

public struct UDaExportResult: Equatable, Sendable {
    public var format: UDaExportFormat
    public var url: URL

    public init(format: UDaExportFormat, url: URL) {
        self.format = format
        self.url = url
    }
}

public enum UDaExportService {
    public static func data(
        for manuscript: UDaExportManuscript,
        format: UDaExportFormat
    ) throws -> Data {
        switch format {
        case .markdown:
            return Data(UDaExportTextRenderer.markdown(for: manuscript).utf8)
        case .txt:
            return Data(UDaExportTextRenderer.plainText(for: manuscript).utf8)
        case .docx:
            do {
                return try UDaExportDOCXRenderer.data(for: manuscript)
            } catch let error as UDaExportError {
                throw error
            } catch {
                throw UDaExportError.docxGenerationFailed(error.localizedDescription)
            }
        case .pdf:
            do {
                return try UDaExportPDFRenderer.data(for: manuscript)
            } catch let error as UDaExportError {
                throw error
            } catch {
                throw UDaExportError.pdfGenerationFailed(error.localizedDescription)
            }
        }
    }

    public static func export(
        manuscript: UDaExportManuscript,
        formats: [UDaExportFormat],
        baseName: String,
        directory: URL
    ) throws -> [UDaExportResult] {
        guard !formats.isEmpty else { throw UDaExportError.emptyFormats }

        let trimmedName = baseName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else { throw UDaExportError.noBaseName }

        let base = UDaExportBuilder.sanitizedFileName(trimmedName)
        var results: [UDaExportResult] = []
        for format in formats {
            let url = directory.appendingPathComponent("\(base).\(format.fileExtension)")
            do {
                let data = try data(for: manuscript, format: format)
                try data.write(to: url, options: .atomic)
            } catch let error as UDaExportError {
                throw error
            } catch {
                throw UDaExportError.cannotCreateFile("\(url.lastPathComponent)：\(error.localizedDescription)")
            }
            results.append(UDaExportResult(format: format, url: url))
        }
        return results
    }

    public static func existingFileURLs(
        baseName: String,
        formats: [UDaExportFormat],
        directory: URL
    ) -> [URL] {
        let base = UDaExportBuilder.sanitizedFileName(baseName)
        return formats.compactMap { format in
            let url = directory.appendingPathComponent("\(base).\(format.fileExtension)")
            return FileManager.default.fileExists(atPath: url.path) ? url : nil
        }
    }
}
