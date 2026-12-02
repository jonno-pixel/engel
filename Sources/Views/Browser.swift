import SwiftUI
import WebKit

@MainActor final class BrowserSession: NSObject, ObservableObject, WKNavigationDelegate, WKUIDelegate {
    let web = WKWebView(frame:.zero)
    @Published var location = ""
    @Published var loading = false
    @Published var history: [String] = UserDefaults.standard.stringArray(forKey:"browser.history") ?? []
    @Published var bookmarks: [String] = UserDefaults.standard.stringArray(forKey:"browser.bookmarks") ?? []
    @Published var error: String? = nil
    @Published var provider = "Google"
    override init() { super.init(); web.navigationDelegate=self; web.uiDelegate=self; web.allowsBackForwardNavigationGestures=true }
    func go(_ input: String) {
        let t=input.trimmingCharacters(in:.whitespacesAndNewlines); guard !t.isEmpty else { return }
        var u:URL?
        if let direct=URL(string:t), ["https","http"].contains(direct.scheme?.lowercased() ?? "") { u=direct }
        else if !t.contains(" "),t.contains("."),!t.contains(":") { u=URL(string:"https://"+t) }
        else { let root=provider=="DuckDuckGo" ? "https://duckduckgo.com/" : provider=="Bing" ? "https://www.bing.com/search" : "https://www.google.com/search"; var c=URLComponents(string:root); c?.queryItems=[URLQueryItem(name:"q",value:t)]; u=c?.url }
        if let u { web.load(URLRequest(url:u)); location=u.absoluteString }
    }
    func webView(_ webView: WKWebView,didStartProvisionalNavigation navigation: WKNavigation!) { loading=true }
    func webView(_ webView: WKWebView,didFinish navigation: WKNavigation!) { loading=false; if let u=web.url?.absoluteString { location=u; if history.last != u { history.append(u); UserDefaults.standard.set(history,forKey:"browser.history") } } }
    func webView(_ webView: WKWebView,didFail navigation: WKNavigation!,withError error:Error){ loading=false; self.error=error.localizedDescription }
    func webView(_ webView: WKWebView,didFailProvisionalNavigation navigation: WKNavigation!,withError error:Error){ loading=false; self.error=error.localizedDescription }
    func webView(_ webView:WKWebView,createWebViewWith configuration:WKWebViewConfiguration,for navigationAction:WKNavigationAction,windowFeatures:WKWindowFeatures)->WKWebView? { if navigationAction.targetFrame == nil { webView.load(navigationAction.request) }; return nil }
    func bookmark(){ guard let u=web.url?.absoluteString else{return}; if !bookmarks.contains(u){bookmarks.append(u);UserDefaults.standard.set(bookmarks,forKey:"browser.bookmarks")} }
    func read() async throws -> (String,String) { let text=try await web.evaluateJavaScript("document.body ? document.body.innerText : ''") as? String ?? ""; guard !text.isEmpty,let url=web.url?.absoluteString else { throw AppError.message("Geen leesbare pagina") }; return (text,url) }
}
struct WebSurface:UIViewRepresentable { let session:BrowserSession; func makeUIView(context:Context)->WKWebView{session.web};func updateUIView(_ uiView:WKWebView,context:Context){} }
struct BrowserView:View {
    @ObservedObject var state:AppState; @State private var tabs:[BrowserSession] = [BrowserSession()]; @State private var active=0
    var body: some View { BrowserTab(state:state,session:tabs[active],tabCount:tabs.count,addTab:{tabs.append(BrowserSession());active=tabs.count-1},selectTab:{active=$0},closeTab:{if tabs.count>1{tabs.remove(at:active);active=max(0,active-1)}}).id(ObjectIdentifier(tabs[active])) }
}
struct BrowserTab:View {
    @ObservedObject var state:AppState; @ObservedObject var session:BrowserSession; let tabCount:Int; let addTab:()->Void; let selectTab:(Int)->Void; let closeTab:()->Void; @Environment(\.dismiss) private var dismiss; @State private var address=""
    var body:some View { NavigationStack { VStack(spacing:0){ HStack { TextField("Zoeken of URL",text:$address).textInputAutocapitalization(.never).autocorrectionDisabled().onSubmit{session.go(address)}; Button{session.go(address)} label:{Image(systemName:"arrow.right.circle.fill")} }.padding().background(.thinMaterial)
        HStack { Button{session.web.goBack()}label:{Image(systemName:"chevron.left")}; Spacer(); Button{session.web.goForward()}label:{Image(systemName:"chevron.right")};Spacer();Button{session.web.reload()}label:{Image(systemName:"arrow.clockwise")};Spacer();Button{session.bookmark()}label:{Image(systemName:"bookmark")};Spacer();Menu { Button("Nieuw tabblad",action:addTab); ForEach(0..<tabCount,id:\.self){i in Button("Tabblad \(i+1)"){selectTab(i)}}; Button("Sluit huidig tabblad",action:closeTab).disabled(tabCount<2) } label:{Image(systemName:"square.on.square")};Spacer();Menu { Picker("Zoekmachine",selection:$session.provider){ForEach(["Google","DuckDuckGo","Bing"],id:\.self){Text($0)}}; Section("Bladwijzers"){ForEach(session.bookmarks,id:\.self){u in Button(u){session.go(u)}}}; Section("Geschiedenis"){ForEach(Array(session.history.reversed().enumerated()),id:\.offset){_,u in Button(u){session.go(u)}}} } label:{Image(systemName:"ellipsis.circle")} }.padding(.horizontal).padding(.bottom,8)
        if session.loading { ProgressView().frame(maxWidth:.infinity) }; if let e=session.error { Text(e).font(.caption).foregroundStyle(.red) }; WebSurface(session:session)
        Button { Task { do { let (text,url)=try await session.read(); state.addWeb(text,url:url);dismiss() } catch { state.error=error.localizedDescription } } } label:{Label("Gebruik deze pagina in chat",systemImage:"text.append").frame(maxWidth:.infinity)}.buttonStyle(.borderedProminent).padding()
    }.navigationTitle("Web").navigationBarTitleDisplayMode(.inline).toolbar { ToolbarItem(placement:.cancellationAction){Button("Sluit"){dismiss()}} }.onAppear{address=session.location}.onChange(of:session.location){_,v in address=v} } }
}
