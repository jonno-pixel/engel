# ChatEN — eerste ontwikkelversie 0.1.0

Native Swift/SwiftUI-app voor iPhone en iPad (iOS 17+), onafhankelijk geschreven. Dit pakket bevat nieuwe broncode, niet de vorige applicatie. Het goedgekeurde ChatEN-icoon is opgenomen in de assetcatalogus (1024×1024, RGB). De app volgt de systeemweergave licht/donker. De interface gebruikt native navigatie, SF Symbols en systeemmaterialen; specifiek iOS 26 Liquid Glass maatwerk is nog niet gerealiseerd.

**Status: broncode-MVP, niet een volledig geverifieerde implementatie van alle 21 ontwerpstappen.** De app is in deze omgeving niet met de Apple SDK gebouwd en niet op een echte iPhone uitgevoerd. Er is geen IPA bijgevoegd. De app bevat geen vooraf geschreven modelantwoorden of dummy-inference. Een enginefout wordt gemeld in plaats van door een nepantwoord vervangen.

## Codemagic

1. Pak de ZIP uit en zet de inhoud van de map `ChatEN` in de root van een nieuwe Git-repository. `codemagic.yaml`, `project.yml`, `Sources` en `scripts` moeten op dat niveau staan.
2. Verbind de repository met Codemagic. Draai eerst workflow `ChatEN - unsigned compile check`. Die bouwt een echte iOS-target zonder certificaat; dit is geen installeerbare IPA.
3. Voor de privébuild: wijzig de voorbeeld-bundle-ID `nl.chaten.private` in zowel `project.yml` als `codemagic.yaml` naar jouw geregistreerde identifier. De workflow kiest nu **Ad Hoc**; gebruik een passende distributiemethode en provisioning profile voor jouw apparaten. Voeg je eigen certificaat en provisioning profile toe in Codemagic > Code signing identities. Het profiel moet de betreffende iPhones bevatten.
4. Draai `ChatEN - private Ad Hoc IPA`. Codemagic past jouw signing identities toe en bouwt/exporteert de IPA. Er zijn geen certificaten, sleutels of tokens in de ZIP.
5. Bij een compileerfout: deel de volledige relevante foutmelding en log. Een compileerreparatie is geen reden voor ongemerkte functionele wijzigingen.

`prepare.sh` haalt een vastgelegde publieke upstream-release van llama.cpp op (`b5046`) en genereert de Xcode-bouwmetadata met XcodeGen. De .xcodeproj is geen tweede applicatie en wordt niet in de bronrepository opgeslagen. De Swift-broncode is de basis. De C++-bridge is een noodzakelijke technische koppeling naar de C-API van llama.cpp. De release is een bewuste, oudere pin waarvan de API is geraadpleegd; recente GGUF-architecturen en algemene Jinja-templates kunnen hierdoor ontbreken. De XCFramework-download en linking zijn hier niet getest en het upstream-binary is niet meegeleverd. XcodeGen wordt zo nodig met Homebrew geïnstalleerd; de versie daarvan is nog niet vastgepind. Voor reproductieve productiebouw moeten beide dependencies met hashes/versies worden vastgelegd.

Bronnen voor build en API:
- https://docs.codemagic.io/yaml-quick-start/building-a-native-ios-app/
- https://docs.codemagic.io/yaml-code-signing/signing-ios/
- https://github.com/ggml-org/llama.cpp/blob/b5046/include/llama.h
- https://github.com/ggml-org/llama.cpp/releases/tag/b5046
- https://github.com/ggml-org/llama.cpp/blob/master/docs/xcframework.md

## Werkelijke GGUF-route

`Sources/Views/Root.swift` → `Sources/App/State.swift` → `Sources/Engine/Engine.swift` → `Sources/Engine/ChatENBridge.cpp` → upstream llama.cpp.

- De bibliotheek kopieert het gekozen GGUF-bestand naar appopslag, controleert de GGUF-magic en berekent SHA-256 bij import. De inspector toont de importhash (niet een nieuwe hash van het bestand bij iedere generatie).
- De engine laadt precies het pad van het geselecteerde model. Er is geen cloudmodel-fallback.
- Native modus gebruikt de GGUF-template of jouw expliciet gekozen template. De C-API van deze upstream-versie ondersteunt een vaste groep templates; een negatieve template-uitkomst wordt zichtbaar als fout, niet stilzwijgend vervangen. De inspector toont de werkelijk gerenderde prompt. De native template-implementatie is geen algemene Jinja-runtime.
- Geïntegreerde modus voegt relevante lokale kennis en door jou gekozen broninhoud toe. Bronnen worden zichtbaar opgeslagen in de chat; aangrenzende user-berichten worden voor compatibiliteit samengevoegd. Automatische modeltool-calls zijn nog niet geïmplementeerd.
- Ruwe modus stuurt je huidige prompt (en gekozen bijlage) zonder chattemplate, maar de tokenizer kan de door het model voorgeschreven speciale tokens toevoegen. De mode gebruikt geen gesprekshistorie of systeemtekst. De exacte string staat in de inspector.
- Sampling gebruikt instelbare temperatuur, top K, top P, herhalingsfactor en seed. De oorspronkelijke bytes en token-ID's (niet het EOG-token; dat wordt apart gelogd) worden geregistreerd. De zichtbare tekst decodeert UTF-8 incrementeel, inclusief tokenoverstijgende tekens. Er is geen aparte inhoudsfiltering of automatische hergeneratie.
- Generatie stopt bij model-EOG, volle feitelijke context, eigen stop, technische fout, geheugenwaarschuwing, kritieke thermische status of app-achtergrond. Er is geen vast maximum aantal antwoordtokens. Een context wordt niet stilzwijgend afgekapt.
- De engine vraagt alle GPU-lagen aan bij auto, gebruikt beschikbare CPU-threads en raamt KV-cache-geheugen op basis van modelmetadata en `os_proc_available_memory()`. De automatische context gebruikt maximaal de getrainde context en een conservatief geraamd budget (de helft van het beschikbare procesgeheugen na model laden, voor buffers en overhead). Handmatige context wordt getoetst aan het volledige actuele budget. Ook modelbestandsgrootte wordt voor het laden conservatief vergeleken met procesbudget. Dit zijn zichtbare **softwarematige veiligheidsramingen**, niet bewezen exacte hardwaregrenzen; ze kunnen te voorzichtig zijn en garanderen niet dat iOS nooit een proces beëindigt. Een preciezere allocator en meting van werkelijke Metal-offload zijn vervolgwerk. Modellen worden per generatie geladen/ontladen; persistent engine- en KV-cachebeheer is nog niet geïmplementeerd.
- De app bevat geen verborgen standaard-systeemprompt. De standaard samplingparameters zijn ChatEN-startwaarden (niet automatisch uit modelmetadata); ze zijn per model wijzigbaar.

## Eerste iPhone-acceptatietest

1. Start de app, test licht/donker, het welkomstscherm en de zijbalk.
2. Importeer een klein, betrouwbaar decoder-GGUF-model met een bekende, door b5046 ondersteunde chattemplate. Er worden geen modelgewichten meegeleverd. Begin met een model dat ruim in het procesgeheugen past.
3. Kies het model en start in native modus. Controleer in Engine Inspector de bestandsnaam, importhash, metadata, prompt, context, tokens, duur en stopreden.
4. Herhaal met een ander model; controleer dat pad en metadata wisselen. Schakel naar ruwe modus en controleer de prompt. Test niet alleen de tekst maar ook de bijbehorende trace.
5. Open Web, zoek op internet, volg een link en kies 'Gebruik deze pagina in chat'. Verstuur een vraag, controleer de bron in de chat en de werkelijke prompt in de inspector. De site kan captcha's, login of andere eigen beperkingen hebben; er is geen omzeiling daarvan.
6. Stop een generatie handmatig. Controleer dat de al gegenereerde tekst behouden blijft. Probeer opnieuw genereren uitsluitend via de knop. Test contextoverschrijding, model-load-fout en terugkeer vanuit de achtergrond.
7. Test import/export van gesprekdata, OCR van een afbeelding, PDF-tekst, lokaal spraak dicteren, voorlezen, agenda en andere ondersteunde acties. Test iOS-toestemming weigeren en toestaan.

Zie `STATUS.md` voor de functionele inventaris en de nog niet uitgevoerde controles.
