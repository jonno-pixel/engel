import Foundation
@main struct DomainTests {
 static func main() throws {
    var s=Snapshot(); let model=ModelFile(name:"test.gguf",file:"id.gguf",size:42,sha256:"abc");s.models.append(model);s.selected=model.id;s.current=s.chats[0].id
    let original=Data([0x61,0xf0,0x9f,0x98,0x80,0x00,0xff]);s.chats[0].messages=[Message(role:"assistant",text:String(decoding:original,as:UTF8.self),originalBytes:original)]
    let decoded=try JSONDecoder().decode(Snapshot.self,from:JSONEncoder().encode(s))
    precondition(decoded.selected==model.id && decoded.models[0].sha256=="abc");precondition(decoded.chats[0].messages[0].originalBytes==original);precondition(decoded.models[0].profile.context==0);precondition(decoded.mode == .native);precondition(decoded.display == .full)
    let samples=["Hallo 🌍 — café 漢字", "😀😃😄", "a\u{0000}b", "één", ""]
    for sample in samples { let d=Data(sample.utf8);for chunkSize in 1...8{ var decoder=UTF8StreamDecoder();var out="";var idx=0;while idx<d.count {let end=min(d.count,idx+chunkSize);out += decoder.push(d.subdata(in:idx..<end));idx=end};out += decoder.finish();precondition(out==sample,"UTF-8 stream altered") } }
    print("PASS: snapshot, model selection/profile, byte-preserving export, UTF-8 token streaming")
 }
}
