# Implementatiestatus 0.1.0

Status 'broncode' betekent: concrete implementatie geschreven, nog niet op iOS gecompileerd of getest. Het betekent niet dat de functie al bewezen werkt.

| Onderdeel | Status |
|---|---|
| Nieuwe broncode, goedgekeurd icoon, native schermvullende SwiftUI-chat | Broncode |
| Systeemlicht/donker, zijpaneel, modelkiezer, personaliseerbare composer | Broncode; native materialen, geen specifiek Liquid Glass maatwerk |
| Lokale GGUF-inference, streaming, native/ruwe/geïntegreerde mode | Broncode met echte llama.cpp-aanroepen; binary/build en inferencetest ontbreken |
| Modelimport, URL-download en Hugging Face zoeken | Broncode; HTTP-integratie niet runtime getest; pauze/hervatten, split-GGUF en gated-model authenticatie ontbreken |
| Profielen en sampling | Broncode; nog geen volledige sampler-, KV-type-, batch-, stopreeks- of RoPE-configuratie; geen modelmetadata-gedreven sampling defaults |
| Hardware | Broncode: gemeten RAM-budget, CPU, thermische status en Metal-apparaat; conservatieve KV-raming, geen bewijs feitelijke GPU-offload, geen persistente engine |
| Webbrowser | Broncode: WKWebView, echte zoekmachinepagina's, redirects via WebKit, geschiedenis, bladwijzers, tabbladen, zichtbare paginatekst naar chat |
| Automatisch door model geïnitieerd webzoeken, echte zoek-API, automatische broncitaten, browserdownloads en volledig netwerklog | Nog niet geïmplementeerd |
| Gesprekken, lokale notities/kennisbibliotheek, eenvoudige semantische/lexicale retrieval, vertakken, export | Broncode; automatische geheugenopslag, vectorindex en volledige herstelimport ontbreken |
| PDF/tekst/broncode/afbeelding-OCR, spraakherkenning op apparaat, TTS | Broncode; Word-extractie afhankelijk van iOS-ondersteuning; geen modelvision/projector, camera-opname, audio-/videoanalyse of live spraakgesprek |
| Native tools | Broncode: Agenda lezen/toevoegen, herinneringen lezen, contacten zoeken, kaarten zoeken, mail/sms opstellen; geen autonome functieaanroepen, overige mutaties, Shortcuts, weer, code-executie of volledige API-architectuur |
| Chatpresentatie | Broncode: standaard schermbreed antwoord, ballonnen, technisch, ruw; inline Markdown, geen volledige tabellen/formules/codeblokken, geen berichtbewerking, geen exacte tokencontinuatie |
| Gegevens | Broncode: lokale JSON, optionele systeemauthenticatie, export; geen volledige terugzetfunctie/iCloud, geen volledige app-privacytest |
| Engine Inspector | Broncode: prompt, bytes, token-ID's, template, metadata, importhash, stopreden, totale tijd, context, gekozen profiel in JSON; niet alle netwerk/engine-events, niet iedere werkelijke engineparameter |
| Codemagic | YAML- en shellconfiguratie; geen uitgevoerde cloudbuild; jouw eigen bundle-ID, certificaat en provisioning nodig |

## Uitgevoerde controles in de huidige Linux-omgeving

- Swift 6.2.1 parser over alle Swift-bestanden: geslaagd. Dit is syntaxis, geen iOS typechecking.
- Werkelijke compile/run van platformonafhankelijke Swift-domain tests: geslaagd (JSON-roundtrip, geselecteerd model en profiel, originele bytes, UTF-8 over tokenfragmenten).
- Bash-syntaxis van voorbereidingsscript: geslaagd.
- YAML parse voor beide configuraties: geslaagd.
- Assetcatalogus JSON en 1024×1024 RGB app-icoon: geslaagd.
- Apple SDK, Xcode, frameworkdownload/linking, C++ compile tegen echte upstream-bibliotheek, echte GGUF-inferentie, fysieke iPhone, Codemagic, signing, netwerk en native API runtime: niet uitgevoerd.

Er zijn bewust geen mock-GGUF-tests als bewijs van werkelijke inference gepresenteerd. Deze eerste ontwikkelversie is niet productie-gereed. De 21 goedgekeurde ontwerpstappen zijn het doel, niet een claim dat alle onderdelen al bestaan.
