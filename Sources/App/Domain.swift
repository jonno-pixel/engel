import Foundation

enum Mode: String, Codable, CaseIterable, Identifiable { case native = "Native model", integrated = "Geïntegreerd", raw = "Ruwe prompt"; var id: String { rawValue } }
enum DisplayStyle: String, Codable, CaseIterable, Identifiable { case full = "Schermvullend", bubbles = "Chatballonnen", technical = "Technisch", raw = "Ruw"; var id: String { rawValue } }
struct Message: Codable, Identifiable, Equatable { var id = UUID(); var role: String; var text: String; var date = Date(); var source: String? = nil; var originalBytes: Data? = nil }
struct Conversation: Codable, Identifiable { var id = UUID(); var title = "Nieuwe chat"; var messages: [Message] = []; var date = Date() }
struct Profile: Codable, Equatable { var context: UInt32 = 0; var gpuLayers: Int32 = -1; var threads: Int32 = 0; var temperature: Float = 0.7; var topK: Int32 = 40; var topP: Float = 0.95; var repetition: Float = 1; var seed: UInt32 = UInt32.max; var system = ""; var template = "" }
struct ModelFile: Codable, Identifiable, Equatable { var id = UUID(); var name: String; var file: String; var size: Int64; var sha256: String; var profile = Profile() }
struct Note: Codable, Identifiable { var id = UUID(); var title: String; var text: String }
struct Snapshot: Codable { var models: [ModelFile] = []; var selected: UUID?; var chats: [Conversation] = [Conversation()]; var current: UUID?; var notes: [Note] = []; var mode: Mode = .native; var display: DisplayStyle = .full; var toolbar: [String] = ["plus", "globe", "wrench", "mic", "speaker.wave.2"]; var faceID = false }
struct Trace: Codable { var model = ""; var sha256 = ""; var path = ""; var prompt = ""; var template = ""; var diagnostics: [String] = []; var raw = Data(); var tokenIDs: [Int64] = []; var context: Int64 = 0; var inputTokens: Int64 = 0; var reason = ""; var duration: Double = 0; var mode = ""; var profile: Profile?; var error = "" }

// Holds incomplete UTF-8 bytes between llama token pieces; original bytes remain separately stored.
struct UTF8StreamDecoder {
    private var tail = Data()
    mutating func push(_ data: Data) -> String {
        tail.append(data)
        // A Unicode scalar is at most four bytes. Hold an incomplete suffix, not a complete scalar.
        let bytes = Array(tail)
        var end = bytes.count
        if end > 0 {
            var start = end - 1
            while start > 0 && bytes[start] & 0xC0 == 0x80 && end-start < 4 { start -= 1 }
            let lead = bytes[start]
            let expected = lead < 0x80 ? 1 : (lead & 0xE0 == 0xC0 ? 2 : (lead & 0xF0 == 0xE0 ? 3 : (lead & 0xF8 == 0xF0 ? 4 : 1)))
            if expected > end-start { end=start }
        }
        let result=String(decoding: bytes.prefix(end),as:UTF8.self)
        tail=Data(bytes.dropFirst(end));return result
    }
    mutating func finish() -> String { defer { tail.removeAll() }; return String(decoding:tail,as:UTF8.self) }
}
