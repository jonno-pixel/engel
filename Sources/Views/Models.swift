import SwiftUI
import UniformTypeIdentifiers
struct ModelsView:View {
 @ObservedObject var state:AppState; @Environment(\.dismiss) private var dismiss; @State private var importing=false; @State private var url=""; @State private var query=""; @State private var repos:[HFRepo]=[]; @State private var files:[HFFile]=[]; @State private var repo=""; @State private var busy=false
 var body:some View { NavigationStack { List {
  Section("Lokale modellen") { ForEach(state.snapshot.models){m in NavigationLink { ProfileView(state:state,model:m) } label:{VStack(alignment:.leading){HStack{Text(m.name);if state.snapshot.selected==m.id{Image(systemName:"checkmark.circle.fill").foregroundStyle(.green)}};Text(ByteCountFormatter.string(fromByteCount:m.size,countStyle:.file)).font(.caption).foregroundStyle(.secondary)}}.swipeActions { Button(role:.destructive){state.deleteModel(m)}label:{Label("Verwijder",systemImage:"trash")}.disabled(state.running);Button{state.choose(m.id)}label:{Text("Selecteer")}.tint(.blue).disabled(state.running) } }; Button{importing=true}label:{Label("Importeer GGUF",systemImage:"folder.badge.plus")}.disabled(state.importBusy) }
  Section("Download via URL"){TextField("https://…/model.gguf",text:$url).textInputAutocapitalization(.never).autocorrectionDisabled();Button("Download"){if let u=URL(string:url){Task{await state.download(u)}}}.disabled(state.importBusy)}
  Section("Hugging Face"){TextField("Zoek model",text:$query).onSubmit{search()};Button("Zoeken"){search()}.disabled(busy);ForEach(repos){r in Button(r.id){repo=r.id;files=[];Task{do{files=try await Hub.files(r.id)}catch{state.error=error.localizedDescription}}}};if !repo.isEmpty { Text(repo).font(.caption);ForEach(files){f in Button{Task{await state.download(Hub.url(repo,f.rfilename))}}label:{Label(f.rfilename,systemImage:"arrow.down.circle")}.disabled(state.importBusy)} } }
  if state.importBusy{Section{if let p=state.downloadProgress{ProgressView(value:p)}else{ProgressView("Bestand verwerken")}}}
 }.navigationTitle("GGUF-modellen").toolbar{ToolbarItem(placement:.cancellationAction){Button("Sluit"){dismiss()}}}.fileImporter(isPresented:$importing,allowedContentTypes:[.data]){r in switch r{case .success(let u):Task{await state.importModel(u)};case .failure(let e):state.error=e.localizedDescription}} } }
 func search(){busy=true;Task{defer{busy=false};do{repos=try await Hub.search(query)}catch{state.error=error.localizedDescription}}}
}
struct ProfileView:View {
 @ObservedObject var state:AppState; let model:ModelFile; @State private var p:Profile
 init(state:AppState,model:ModelFile){self.state=state;self.model=model;_p=SwiftUI.State(initialValue:model.profile)}
 var body:some View { Form { Section("Bestand"){Text(model.name);Text(model.sha256).font(.caption.monospaced()).textSelection(.enabled);Button("Selecteer model"){state.choose(model.id)}.disabled(state.running)}
 Section("Hardware (0 context/threads = automatisch, -1 GPU = alle)"){field("Context",$p.context);field("GPU-lagen",$p.gpuLayers);field("Threads",$p.threads)}
 Section("Sampling"){field("Temperatuur",$p.temperature);field("Top K",$p.topK);field("Top P",$p.topP);field("Herhalingsfactor",$p.repetition);field("Seed",$p.seed)}
 Section("Eigen systeemprompt"){TextEditor(text:$p.system).frame(minHeight:90)};Section("Eigen chattemplate (leeg = GGUF)"){TextEditor(text:$p.template).font(.system(.body,design:.monospaced)).frame(minHeight:120)}
 Button("Bewaar profiel"){guard p.gpuLayers >= -1,p.threads >= 0,p.temperature.isFinite,p.temperature>=0,p.topK>=0,p.topP.isFinite,(0...1).contains(p.topP),p.repetition.isFinite,p.repetition>0 else{state.error="Ongeldige engineparameters";return};state.updateProfile(p,id:model.id)};Button("Herstel ChatEN-startwaarden"){p=Profile()}
 }.navigationTitle("Modelprofiel") }
 @ViewBuilder func field(_ title:String,_ value:Binding<Int32>)->some View { HStack{Text(title);Spacer();TextField(title,value:value,format:.number).multilineTextAlignment(.trailing).keyboardType(.numbersAndPunctuation)} }
 @ViewBuilder func field(_ title:String,_ value:Binding<UInt32>)->some View { HStack{Text(title);Spacer();TextField(title,value:value,format:.number).multilineTextAlignment(.trailing).keyboardType(.numbersAndPunctuation)} }
 @ViewBuilder func field(_ title:String,_ value:Binding<Float>)->some View { HStack{Text(title);Spacer();TextField(title,value:value,format:.number).multilineTextAlignment(.trailing).keyboardType(.numbersAndPunctuation)} }
}
