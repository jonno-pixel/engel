import SwiftUI
import EventKit
import Contacts
import MapKit
import MessageUI
import CoreLocation

// User-operated, native tools. No model-generated mutation is executed implicitly.
struct NativeActionsView: View {
    @ObservedObject var state: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var output = ""
    @State private var query = ""
    @State private var busy = false
    @State private var mail = false
    @State private var sms = false
    @State private var title = ""
    @State private var start = Date()
    @State private var end = Date().addingTimeInterval(3600)
    @State private var confirmEvent = false
    private let events = EKEventStore()
    var body: some View {
        NavigationStack { Form {
            Section("Agenda en herinneringen") {
                DatePicker("Van", selection:$start); DatePicker("Tot", selection:$end)
                Button("Lees agenda") { run { guard try await events.requestFullAccessToEvents() else { throw AppError.message("Geen agendatoegang") }; return events.events(matching: events.predicateForEvents(withStart:start,end:end,calendars:nil)).map { "\($0.startDate.formatted()): \($0.title ?? "")" }.joined(separator:"\n") } }
                TextField("Titel afspraak",text:$title)
                Button("Voeg afspraak toe") { confirmEvent=true }.disabled(title.isEmpty || end<=start)
                Button("Lees open herinneringen") { run { guard try await events.requestFullAccessToReminders() else{throw AppError.message("Geen toegang tot herinneringen")}; let list:[EKReminder] = await withCheckedContinuation { c in events.fetchReminders(matching:events.predicateForIncompleteReminders(withDueDateStarting:nil,ending:nil,calendars:nil)){c.resume(returning:$0 ?? [])} }; return list.map{$0.title ?? ""}.joined(separator:"\n") } }
            }
            Section("Contacten en kaarten") {
                TextField("Naam of locatie",text:$query)
                Button("Zoek contacten") { run { let store=CNContactStore(); guard try await store.requestAccess(for:.contacts) else { throw AppError.message("Geen contacttoegang") }; let keys:[CNKeyDescriptor]=[CNContactFormatter.descriptorForRequiredKeys(for:.fullName), CNContactPhoneNumbersKey as CNKeyDescriptor,CNContactEmailAddressesKey as CNKeyDescriptor]; return try store.unifiedContacts(matching:CNContact.predicateForContacts(matchingName:query),keysToFetch:keys).map { c in [CNContactFormatter.string(from:c,style:.fullName) ?? "", c.phoneNumbers.map{$0.value.stringValue}.joined(separator:", "),c.emailAddresses.map{$0.value as String}.joined(separator:", ")].joined(separator:" · ") }.joined(separator:"\n") } }.disabled(query.isEmpty)
                Button("Zoek op kaarten") { run { let r=MKLocalSearch.Request();r.naturalLanguageQuery=query;let result=try await MKLocalSearch(request:r).start();return result.mapItems.map{ "\($0.name ?? "") — \($0.placemark.title ?? "")" }.joined(separator:"\n") } }.disabled(query.isEmpty)
            }
            Section("Berichten") {
                Button("Stel e-mail op") { mail=true }.disabled(!MFMailComposeViewController.canSendMail())
                Button("Stel sms op") { sms=true }.disabled(!MFMessageComposeViewController.canSendText())
            }
            if busy { ProgressView() }
            Section("Resultaat") { Text(output.isEmpty ? "Nog geen resultaat":output).textSelection(.enabled);Button("Voeg toe aan chat") { state.attachment=Message(role:"user",text:output,source:"Native functie");dismiss() }.disabled(output.isEmpty) }
        }.navigationTitle("Functies").toolbar{ToolbarItem(placement:.cancellationAction){Button("Sluit"){dismiss()}}}
        .confirmationDialog("Afspraak daadwerkelijk toevoegen?",isPresented:$confirmEvent){Button("Toevoegen"){run{guard try await events.requestFullAccessToEvents(),let cal=events.defaultCalendarForNewEvents else{throw AppError.message("Geen schrijfbare agenda")};let e=EKEvent(eventStore:events);e.calendar=cal;e.title=title;e.startDate=start;e.endDate=end;try events.save(e,span:.thisEvent);return "Afspraak toegevoegd: \(title)"}}}
        .sheet(isPresented:$mail){MailCompose(bodyText:state.draft)}.sheet(isPresented:$sms){SMSCompose(bodyText:state.draft)}
        }
    }
    func run(_ work:@escaping @MainActor () async throws -> String){ guard !busy else{return};busy=true;Task{defer{busy=false};do{output=try await work();if output.isEmpty{output="Geen resultaten"}}catch{state.error=error.localizedDescription}} }
}
struct MailCompose:UIViewControllerRepresentable {
    var bodyText:String;@Environment(\.dismiss) private var dismiss
    func makeCoordinator()->Coordinator{Coordinator(dismiss:dismiss)}
    func makeUIViewController(context:Context)->MFMailComposeViewController{let c=MFMailComposeViewController();c.mailComposeDelegate=context.coordinator;c.setMessageBody(bodyText,isHTML:false);return c}
    func updateUIViewController(_ c:MFMailComposeViewController,context:Context){}
    final class Coordinator:NSObject,MFMailComposeViewControllerDelegate { let dismiss:DismissAction;init(dismiss:DismissAction){self.dismiss=dismiss};func mailComposeController(_ controller:MFMailComposeViewController,didFinishWith result:MFMailComposeResult,error:Error?){dismiss()} }
}
struct SMSCompose:UIViewControllerRepresentable {
    var bodyText:String;@Environment(\.dismiss) private var dismiss
    func makeCoordinator()->Coordinator{Coordinator(dismiss:dismiss)}
    func makeUIViewController(context:Context)->MFMessageComposeViewController{let c=MFMessageComposeViewController();c.messageComposeDelegate=context.coordinator;c.body=bodyText;return c}
    func updateUIViewController(_ c:MFMessageComposeViewController,context:Context){}
    final class Coordinator:NSObject,MFMessageComposeViewControllerDelegate { let dismiss:DismissAction;init(dismiss:DismissAction){self.dismiss=dismiss};func messageComposeViewController(_ controller:MFMessageComposeViewController,didFinishWith result:MessageComposeResult){dismiss()} }
}
