import Foundation
import UIKit

struct EngineEvent: Sendable { let kind: Int32; let bytes: Data; let number: Int64; var text: String { String(decoding: bytes, as: UTF8.self) } }
private final class StreamBox: @unchecked Sendable { let continuation: AsyncStream<EngineEvent>.Continuation; init(_ c: AsyncStream<EngineEvent>.Continuation) { continuation = c } }
private let receiveEvent: CEEvent = { user, kind, bytes, count, number in
    guard let user else { return }
    let box = Unmanaged<StreamBox>.fromOpaque(user).takeUnretainedValue()
    let data = bytes.map { Data(bytes: $0, count: max(0, Int(count))) } ?? Data()
    box.continuation.yield(EngineEvent(kind: kind, bytes: data, number: number))
}
final class RunControl: @unchecked Sendable {
    private let lock = NSLock(); private var handle: OpaquePointer? = ce_control_create()
    func stop() { lock.lock(); defer { lock.unlock() }; if let handle { ce_control_stop(handle) } }
    func pointer() -> OpaquePointer? { lock.lock(); defer { lock.unlock() }; return handle }
    func release() { lock.lock(); defer { lock.unlock() }; if let handle { ce_control_destroy(handle); self.handle = nil } }
    deinit { release() }
}
struct EngineRun { let events: AsyncStream<EngineEvent>; let control: RunControl }
enum Engine {
    static func start(url: URL, messages: [Message], raw: String?, profile: Profile) -> EngineRun {
        let control = RunControl()
        let stream = AsyncStream<EngineEvent> { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                defer { control.release(); continuation.finish() }
                guard let handle = control.pointer() else { return }
                let box = StreamBox(continuation)
                let user = Unmanaged.passRetained(box).toOpaque(); defer { Unmanaged<StreamBox>.fromOpaque(user).release() }
                let roles = messages.map { strdup($0.role) }; let texts = messages.map { strdup($0.text) }
                defer { roles.forEach { free($0) }; texts.forEach { free($0) } }
                let rolePointers: [UnsafePointer<CChar>?] = roles.map { $0.map { UnsafePointer($0) } }
                let textPointers: [UnsafePointer<CChar>?] = texts.map { $0.map { UnsafePointer($0) } }
                let rawPointer = raw.flatMap { strdup($0) }; defer { free(rawPointer) }
                let threads = profile.threads == 0 ? Int32(ProcessInfo.processInfo.activeProcessorCount) : profile.threads
                url.path.withCString { path in profile.template.withCString { template in
                    rolePointers.withUnsafeBufferPointer { r in textPointers.withUnsafeBufferPointer { t in
                        ce_generate(handle, path, r.baseAddress, t.baseAddress, Int32(messages.count), rawPointer, template, profile.context, profile.gpuLayers < 0 ? Int32.max : profile.gpuLayers, threads, profile.temperature, profile.topK, profile.topP, profile.repetition, profile.seed, receiveEvent, user)
                    }}
                }}
            }
            continuation.onTermination = { _ in control.stop() }
        }
        return EngineRun(events: stream, control: control)
    }
}
