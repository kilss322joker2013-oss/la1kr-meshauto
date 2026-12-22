import Foundation
import PDFKit
import UIKit
import Vision

enum TextbookError: LocalizedError {
    case unsupportedFormat
    case unreadableFile
    case emptyText

    var errorDescription: String? {
        switch self {
        case .unsupportedFormat:
            return "Поддерживаются PDF, фото (PNG/JPG/HEIC) и TXT."
        case .unreadableFile:
            return "Не удалось прочитать выбранный файл."
        case .emptyText:
            return "Текст в файле не обнаружен."
        }
    }
}

struct TextbookImportResult {
    let doc: TextbookDoc
    let chunks: [TextbookChunk]
}

enum TextbookService {
    private static let docsFile = "textbooks_docs.json"
    private static let chunksFile = "textbooks_chunks.json"

    static func importFile(
        url: URL,
        subject: String,
        title: String
    ) async throws -> TextbookImportResult {
        try await Task.detached(priority: .userInitiated) {
            let scoped = url.startAccessingSecurityScopedResource()
            defer {
                if scoped {
                    url.stopAccessingSecurityScopedResource()
                }
            }

            guard let data = try? Data(contentsOf: url) else {
                throw TextbookError.unreadableFile
            }

            let docID = UUID()
            let ext = url.pathExtension.lowercased()
            let pages: [(Int, String)]

            if ext == "pdf" {
                pages = try extractPDF(data: data)
            } else if ["png", "jpg", "jpeg", "heic", "webp"]
                .contains(ext) {
                guard let cg = UIImage(data: data)?.cgImage else {
                    throw TextbookError.unreadableFile
                }
                pages = [(1, recognizeText(in: cg))]
            } else if ext == "txt" || ext == "md" {
                let text = String(data: data, encoding: .utf8)
                    ?? String(data: data, encoding: .windowsCP1251)
                    ?? ""
                pages = [(1, text)]
            } else {
                throw TextbookError.unsupportedFormat
            }

            var chunks: [TextbookChunk] = []
            for (pageNum, pageText) in pages {
                for slice in chunkText(pageText) {
                    chunks.append(
                        TextbookChunk(
                            docID: docID,
                            subject: subject,
                            page: pageNum,
                            text: slice
                        )
                    )
                }
            }

            guard !chunks.isEmpty else {
                throw TextbookError.emptyText
            }

            let cleanTitle = title
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let doc = TextbookDoc(
                id: docID,
                title: cleanTitle.isEmpty
                    ? url.deletingPathExtension().lastPathComponent
                    : cleanTitle,
                subject: subject,
                fileName: url.lastPathComponent,
                pageCount: pages.count,
                chunkCount: chunks.count
            )
            return TextbookImportResult(doc: doc, chunks: chunks)
        }.value
    }

    static func searchContext(
        for task: String,
        subject: String,
        chunks: [TextbookChunk],
        maxChars: Int = 5000
    ) -> String {
        guard !chunks.isEmpty else { return "" }
        let subLower = subject.lowercased()
        let matched = chunks.filter {
            let cs = $0.subject.lowercased()
            return cs.contains(subLower) || subLower.contains(cs)
        }
        let pool = matched.isEmpty ? chunks : matched

        let taskLower = task.lowercased()
        let numbers = regexMatches(
            pattern: "\\d+",
            in: taskLower
        )
        let stop: Set<String> = [
            "для", "или", "как", "что", "стр", "упр",
            "задание", "домашнее", "нужно", "сделать"
        ]
        let words = Set(
            regexMatches(
                pattern: "[а-яa-zё]{3,}",
                in: taskLower
            ).filter { !stop.contains($0) }
        )

        var scored: [(TextbookChunk, Int)] = []
        for chunk in pool {
            let low = chunk.text.lowercased()
            var score = 0

            for num in numbers {
                if low.contains("№\(num)")
                    || low.contains("№ \(num)")
                    || low.contains("§\(num)")
                    || low.contains("§ \(num)") {
                    score += 18
                } else if hasWordNumber(num, in: low) {
                    score += (num.count >= 2) ? 10 : 3
                }
            }
            for word in words where low.contains(word) {
                score += 2
            }
            if score > 0 {
                scored.append((chunk, score))
            }
        }

        let top = scored
            .sorted { $0.1 > $1.1 }
            .prefix(5)
            .map { $0.0 }
            .sorted { $0.page < $1.page }

        var result = ""
        for item in top {
            let block = "[Стр. \(item.page)] \(item.text)\n\n"
            if result.count + block.count > maxChars { break }
            result += block
        }
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func loadDocs() -> [TextbookDoc] {
        loadJSON(from: docsFile) ?? []
    }

    static func saveDocs(_ docs: [TextbookDoc]) {
        saveJSON(docs, to: docsFile)
    }

    static func loadChunks() -> [TextbookChunk] {
        loadJSON(from: chunksFile) ?? []
    }

    static func saveChunks(_ chunks: [TextbookChunk]) {
        saveJSON(chunks, to: chunksFile)
    }

    private static func extractPDF(
        data: Data
    ) throws -> [(Int, String)] {
        guard let pdf = PDFDocument(data: data) else {
            throw TextbookError.unreadableFile
        }
        var out: [(Int, String)] = []
        var ocrCount = 0

        for idx in 0..<pdf.pageCount {
            guard let page = pdf.page(at: idx) else { continue }
            var text = page.string?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if text.count < 20, ocrCount < 20 {
                let img = page.thumbnail(
                    of: CGSize(width: 1500, height: 2100),
                    for: .mediaBox
                )
                if let cg = img.cgImage {
                    text = recognizeText(in: cg)
                    ocrCount += 1
                }
            }
            if !text.isEmpty {
                out.append((idx + 1, text))
            }
        }
        return out
    }

    private static func recognizeText(in cgImage: CGImage) -> String {
        let req = VNRecognizeTextRequest()
        req.recognitionLevel = .accurate
        req.usesLanguageCorrection = true
        req.recognitionLanguages = ["ru-RU", "en-US"]
        let handler = VNImageRequestHandler(
            cgImage: cgImage,
            options: [:]
        )
        try? handler.perform([req])
        return req.results?
            .compactMap { $0.topCandidates(1).first?.string }
            .joined(separator: "\n") ?? ""
    }

    private static func chunkText(
        _ raw: String,
        size: Int = 900,
        overlap: Int = 150
    ) -> [String] {
        let cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return [] }
        let chars = Array(cleaned)
        let step = max(1, size - overlap)
        var result: [String] = []
        var start = 0

        while start < chars.count {
            let end = min(start + size, chars.count)
            let slice = String(chars[start..<end])
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if slice.count >= 15 {
                result.append(slice)
            }
            if end == chars.count { break }
            start += step
        }
        return result
    }

    private static func regexMatches(
        pattern: String,
        in text: String
    ) -> [String] {
        guard let re = try? NSRegularExpression(pattern: pattern) else {
            return []
        }
        let ns = text as NSString
        let range = NSRange(location: 0, length: ns.length)
        return re.matches(in: text, range: range).map {
            ns.substring(with: $0.range)
        }
    }

    private static func hasWordNumber(
        _ num: String,
        in text: String
    ) -> Bool {
        !regexMatches(
            pattern: "(?<!\\d)\(num)(?!\\d)",
            in: text
        ).isEmpty
    }

    private static func fileURL(_ name: String) -> URL {
        FileManager.default
            .urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(name)
    }

    private static func loadJSON<T: Decodable>(
        from name: String
    ) -> T? {
        guard let data = try? Data(contentsOf: fileURL(name)) else {
            return nil
        }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    private static func saveJSON<T: Encodable>(
        _ value: T,
        to name: String
    ) {
        guard let data = try? JSONEncoder().encode(value) else {
            return
        }
        try? data.write(to: fileURL(name), options: .atomic)
    }
}