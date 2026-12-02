import SwiftUI
import LocalAuthentication
import AVFoundation
import os
import Metal

@MainActor final class AppState: ObservableObject {
    @Published var snapshot = Snapshot()
    @Published var trace = Trace()
    @Published var status = "Gereed"
    @Published var error: String? = nil
    @Published var running = false
    @Published var draft = ""
    @Published var attachment: Message? = nil
    @Published var sources: [String] = []
    @Published var locked = false
    @Published var importBusy = false
    @Published var downloadProgress: Double? = nil
    private var control: RunControl?
    private var interrupted: String?
    private let speaker = AVSpeechSynthesizer()
    init() { do { snapshot = try Library.load() } catch { self.error = error.localizedDescription }; locked = snapshot.faceID; if snapshot.current == nil { snapshot.current = snapshot.chats.first?.id } }
    var currentIndex: Int? { snapshot.chats.firstIndex { $0.id == snapshot.current } }
    var messages: [Message] { currentIndex.map { snapshot.chats[$0].messages } ?? [] }
    var selected: ModelFile? { snapshot.models.first { $0.id == snapshot.selected } }
    func save() { do { try Library.save(snapshot) } catch { self.error = error.localizedDescription } }
    func newChat() { guard !running else { return }; let c = Conversation(); snapshot.chats.insert(c, at:0); snapshot.current = c.id; save() }
    func selectChat(_ id: UUID) { guard !running else { return }; snapshot.current=id; save() }
    func choose(_ id: UUID) { guard !running else { return }; snapshot.selected=id; save() }
    func deleteModel(_ m: ModelFile) { guard !running else { return }; do { try FileManager.default.removeItem(at:Library.models.appendingPathComponent(m.file)); snapshot.models.removeAll { $0.id == m.id }; if snapshot.selected == m.id { snapshot.selected=nil }; save() } catch { self.error=error.localizedDescription } }
    func importModel(_ url: URL, name: String? = nil) async { guard !importBusy else { return }; importBusy=true; defer { importBusy=false }; do { let m = try await Task.detached(priority:.utility) { try Library.ingest(url,name:name) }.value; snapshot.models.append(m); if snapshot.selected == nil { snapshot.selected=m.id }; save() } catch { self.error=error.localizedDescription } }
    func download(_ url: URL) async { guard !importBusy else { return }; importBusy=true; defer { importBusy=false; downloadProgress=nil }; do {
        guard ["http","https"].contains(url.scheme?.lowercased() ?? "") else { throw AppError.message("Gebruik een HTTP(S)-URL") }
        let delegate=DownloadProgress { [weak self] value in Task { @MainActor in self?.downloadProgress=value } }; let session=URLSession(configuration:.default,delegate:delegate,delegateQueue:nil); defer { session.finishTasksAndInvalidate() }
        let (tmp,response)=try await session.download(from:url); guard let http=response as? HTTPURLResponse,(200..<300).contains(http.statusCode) else { throw AppError.message("Download HTTP-fout") }
        let name=response.suggestedFilename ?? url.lastPathComponent
        // Move before URLSession can remove its temporary file.
        let local=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString); try FileManager.default.moveItem(at:tmp,to:local); defer { try? FileManager.default.removeItem(at:local) }
        let m=try await Task.detached(priority:.utility) { try Library.ingest(local,name:name) }.value; snapshot.models.append(m); if snapshot.selected == nil { snapshot.selected=m.id }; save()
    } catch { self.error=error.localizedDescription } }
    func updateProfile(_ p: Profile, id: UUID) { if let i=snapshot.models.firstIndex(where:{$0.id==id}) { snapshot.models[i].profile=p; save() } }
    func attach(_ url: URL) async { do { let t=try await Task.detached { try Library.extract(url) }.value; guard !t.isEmpty else { throw AppError.message("Geen leesbare tekst gevonden") }; attachment=Message(role:"user",text:t,source:url.lastPathComponent) } catch { self.error=error.localizedDescription } }
    func addWeb(_ text: String, url: String) { attachment=Message(role:"user",text:text,source:url); sources.append(url) }
    func stop(reason: String = "user_stop") { interrupted=reason; control?.stop() }
    func speak(_ text: String) { speaker.stopSpeaking(at:.immediate); speaker.speak(AVSpeechUtterance(string:text)) }
    func authenticate() async { let la=LAContext(); do { if try await la.evaluatePolicy(.deviceOwnerAuthentication,localizedReason:"Ontgrendel ChatEN") { locked=false } } catch { self.error=error.localizedDescription } }
    func send() async {
        guard !running,!draft.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else { return }
        guard let model=selected else { error="Importeer en selecteer eerst een GGUF-model."; return }
        if currentIndex == nil { newChat() }; guard let i=currentIndex else { return }
        let mode=snapshot.mode; let question=draft; draft=""
        let input=Message(role:"user",text:question); snapshot.chats[i].messages.append(input)
        if let a=attachment { snapshot.chats[i].messages.append(a); attachment=nil }
        if snapshot.chats[i].messages.filter({$0.role=="user"}).count==1 { snapshot.chats[i].title=question }
        var history=snapshot.chats[i].messages; var raw:String?=nil
        if mode == .raw { raw=question + (history.last?.source != nil ? "\n"+history.last!.text : "") }
        else {
            if !model.profile.system.isEmpty { history.insert(Message(role:"system",text:model.profile.system),at:0) }
            if mode == .integrated {
                let notes=Library.relevant(question,notes:snapshot.notes)
                if !notes.isEmpty { history.append(Message(role:"user",text:"Geselecteerde lokale kennisbronnen:\n"+notes.map{$0.title+"\n"+$0.text}.joined(separator:"\n\n"))) }
            }
            // Some native templates require alternating turns. Combine adjacent user context explicitly.
            var merged:[Message]=[]; for m in history { if let last=merged.last,last.role==m.role { merged[merged.count-1].text += "\n\n"+(m.source.map{"Bron: \($0)\n"} ?? "")+m.text } else { var item=m; if let s=m.source { item.text="Bron: \(s)\n"+m.text }; merged.append(item) } }; history=merged
        }
        let file=Library.models.appendingPathComponent(model.file)
        trace=Trace(model:model.name,sha256:model.sha256,path:file.path,mode:mode.rawValue,profile:model.profile)
        snapshot.chats[i].messages.append(Message(role:"assistant",text:"")); let messageIndex=snapshot.chats[i].messages.count-1
        running=true; interrupted=nil; save(); let start=Date(); let run=Engine.start(url:file,messages:history,raw:raw,profile:model.profile); control=run.control
        var decoder=UTF8StreamDecoder(); var buffered=""; var lastPaint=Date()
        for await event in run.events {
            switch event.kind {
            case 0: status=event.text
            case 1: trace.prompt=event.text
            case 2: trace.raw.append(event.bytes); trace.tokenIDs.append(event.number); buffered += decoder.push(event.bytes); if Date().timeIntervalSince(lastPaint)>=0.04 { snapshot.chats[i].messages[messageIndex].text += buffered; buffered="";lastPaint=Date() }
            case 3: trace.diagnostics.append(event.text)
            case 4: trace.reason=event.text == "cancelled" ? interrupted ?? "cancelled" : event.text
            case 5: trace.error=event.text; error=event.text
            case 6: trace.template=event.text
            case 7: trace.context=event.number
            case 8: trace.inputTokens=event.number
            default: break
            }
            trace.duration=Date().timeIntervalSince(start)
        }
        snapshot.chats[i].messages[messageIndex].text += buffered + decoder.finish()
        snapshot.chats[i].messages[messageIndex].originalBytes=trace.raw
        if trace.raw.isEmpty { snapshot.chats[i].messages.remove(at:messageIndex) }
        running=false; control=nil; status=trace.reason.isEmpty ? "Engine beëindigd" : trace.reason; save()
    }
    func branch(_ id: UUID) { guard !running,let index=messages.firstIndex(where:{$0.id==id}) else { return }; let c=Conversation(title:"Vertakking",messages:Array(messages.prefix(index+1))); snapshot.chats.insert(c,at:0); snapshot.current=c.id; save() }
    func regenerate() async { guard !running,let i=currentIndex,let last=snapshot.chats[i].messages.last,last.role=="assistant" else { return }; snapshot.chats[i].messages.removeLast(); guard let u=snapshot.chats[i].messages.lastIndex(where:{$0.role=="user" && $0.source==nil}) else { return }; let suffix=Array(snapshot.chats[i].messages.suffix(from:u)); draft=suffix[0].text; attachment=suffix.dropFirst().last; snapshot.chats[i].messages.removeSubrange(u...); await send() }
}
final class DownloadProgress: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    let update: @Sendable (Double)->Void; init(_ update:@escaping @Sendable(Double)->Void){ self.update=update }
    func urlSession(_ session:URLSession,downloadTask:URLSessionDownloadTask,didFinishDownloadingTo location:URL) {}
    func urlSession(_ session:URLSession,downloadTask:URLSessionDownloadTask,didWriteData bytesWritten:Int64,totalBytesWritten:Int64,totalBytesExpectedToWrite:Int64){ if totalBytesExpectedToWrite>0 { update(Double(totalBytesWritten)/Double(totalBytesExpectedToWrite)) } }
}
