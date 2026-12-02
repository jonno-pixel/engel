import Foundation
import CryptoKit
import PDFKit
import Vision
import UIKit
import NaturalLanguage
import AVFoundation

enum Library {
    static var root: URL { FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("ChatEN", isDirectory: true) }
    static var models: URL { root.appendingPathComponent("Models", isDirectory: true) }
    static func prepare() throws { try FileManager.default.createDirectory(at: models, withIntermediateDirectories: true) }
    static func load() throws -> Snapshot { try prepare(); let u = root.appendingPathComponent("state.json"); guard FileManager.default.fileExists(atPath: u.path) else { return Snapshot() }; return try JSONDecoder().decode(Snapshot.self, from: Data(contentsOf: u)) }
    static func save(_ s: Snapshot) throws { try prepare(); try JSONEncoder().encode(s).write(to: root.appendingPathComponent("state.json"), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]) }
    static func ingest(_ source: URL, name: String? = nil) throws -> ModelFile {
        try prepare(); let scoped = source.startAccessingSecurityScopedResource(); defer { if scoped { source.stopAccessingSecurityScopedResource() } }
        let id = UUID(); let dst = models.appendingPathComponent(id.uuidString + ".gguf")
        do {
            try FileManager.default.copyItem(at: source, to: dst)
            let h = try FileHandle(forReadingFrom: dst); defer { try? h.close() }
            guard try h.read(upToCount: 4) == Data("GGUF".utf8) else { throw AppError.message("Dit bestand heeft geen GGUF-header.") }
            try h.seek(toOffset: 0); var hash = SHA256(); var size: Int64 = 0
            while let data = try h.read(upToCount: 1024*1024), !data.isEmpty { hash.update(data: data); size += Int64(data.count) }
            return ModelFile(id: id, name: name ?? source.lastPathComponent, file: dst.lastPathComponent, size: size, sha256: hash.finalize().map { String(format: "%02x", $0) }.joined())
        } catch { try? FileManager.default.removeItem(at: dst); throw error }
    }
    static func extract(_ url: URL) throws -> String {
        let scoped = url.startAccessingSecurityScopedResource(); defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        if url.pathExtension.lowercased() == "pdf" {
            guard let pdf = PDFDocument(url: url) else { throw AppError.message("PDF openen mislukt") }
            return (0..<pdf.pageCount).compactMap { pdf.page(at: $0)?.string }.joined(separator: "\n\n")
        }
        if ["jpg","jpeg","png","heic","tiff"].contains(url.pathExtension.lowercased()) {
            let req = VNRecognizeTextRequest(); req.recognitionLevel = .accurate
            try VNImageRequestHandler(url: url).perform([req]); return (req.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
        }
        if ["docx","doc","rtf","html"].contains(url.pathExtension.lowercased()) {
            return try NSAttributedString(url: url, options: [:], documentAttributes: nil).string
        }
        return try String(contentsOf: url, encoding: .utf8)
    }
    static func relevant(_ query: String, notes: [Note]) -> [Note] {
        let language = NLLanguageRecognizer.dominantLanguage(for: query) ?? .english
        let embedding = NLEmbedding.sentenceEmbedding(for: language)
        let terms = Set(query.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init))
        return notes.compactMap { n -> (Note,Double)? in
            let words = Set((n.title+" "+n.text).lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init))
            let lexical = Double(terms.intersection(words).count)
            let semantic = embedding.flatMap { e -> Double? in guard e.vector(for: query) != nil, e.vector(for: n.title+" "+n.text) != nil else { return nil }; return e.distance(between: query, and: n.title+" "+n.text) }
            let score = lexical + (semantic.map { max(0, 1-$0) } ?? 0)
            return score > 0 ? (n,score) : nil
        }.sorted { $0.1 > $1.1 }.map(\.0)
    }
}
enum AppError: LocalizedError { case message(String); var errorDescription: String? { if case let .message(s) = self { return s }; return nil } }
struct HFRepo: Decodable, Identifiable { let id: String; let downloads: Int? }
struct HFFile: Decodable, Identifiable { let rfilename: String; var id: String { rfilename } }
struct HFDetail: Decodable { let siblings: [HFFile] }
enum Hub {
    static func search(_ query: String) async throws -> [HFRepo] {
        var c = URLComponents(string: "https://huggingface.co/api/models")!; c.queryItems = [.init(name:"search", value:query), .init(name:"filter",value:"gguf"), .init(name:"sort",value:"downloads"), .init(name:"direction",value:"-1")]
        return try JSONDecoder().decode([HFRepo].self, from: await data(c.url!))
    }
    static func files(_ repo: String) async throws -> [HFFile] { let u = URL(string:"https://huggingface.co/api/models")!.appendingPathComponent(repo); return try JSONDecoder().decode(HFDetail.self, from: await data(u)).siblings.filter { $0.rfilename.lowercased().hasSuffix(".gguf") } }
    static func url(_ repo: String,_ file: String) -> URL { URL(string:"https://huggingface.co")!.appendingPathComponent(repo).appendingPathComponent("resolve/main").appendingPathComponent(file) }
    private static func data(_ u: URL) async throws -> Data { let (d,r) = try await URLSession.shared.data(from:u); guard let h = r as? HTTPURLResponse, (200..<300).contains(h.statusCode) else { throw AppError.message("HTTP-fout bij \(u)") }; return d }
}
