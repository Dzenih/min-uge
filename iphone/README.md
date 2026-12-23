# Min uge som iPhone-app

Den samme app som på GitHub Pages (`../index.html`), men pakket som en rigtig iPhone-app, så den kan læse fra **Sundhed** – og dermed fra dit Apple Watch:

- skridt, aktiv energi, hvileenergi, træningsminutter, etager, dagslys og aktivitetsringene
- træninger med distance, puls, maks-puls, stigning, anstrengelse (din egen eller urets skøn), pulsfald efter 1 min og minutter i pulszoner – samlet til **Træningsbelastning** under Fremgang → Uge
- søvn (med faser, hvis uret har målt dem) – vises på søvnkortet på I dag, på søvnsiden (søvnscore, aftenen før og afslapning) og i ugeoversigten, ligesom fra søvn-genvejen, men uden genvej. Søvn, du selv skriver ind, overskrives ikke
- nattens målinger: puls i søvn, pulsvariabilitet, vejrtrækning, iltmætning, håndledstemperatur og vejrtrækningsforstyrrelser – sammenlignet med dine egne sidste 4 uger på søvnsiden
- hvilepuls, kondital (VO₂ maks), gangpuls og pulsfald efter træning – kortet **Kondition og puls** under Fremgang → Krop
- vægt, fedtprocent og fedtfri masse (kræver en smartvægt eller en anden app, der gemmer i Sundhed) – kortet **Kropssammensætning**
- mindfulness og sindstilstand (iOS 18) – bruges i »Aftenen før« og som humør i ugeoversigten, når du ikke har lavet check-in
- symptomer logget i Sundhed – vises på cyklusdagen og under dagsform
- cyklus: menstruation, pletblødning, ægløsningstests, udflåd og morgentemperatur (kun når cyklus er slået til i appen). Håndledstemperaturen bruges også til ægløsning, når cyklus er slået til

Rå puls gemmes ikke – appen spørger kun om opsummeringer: nattens gennemsnit og laveste puls samt minutter i pulszoner for hver træning.

Appen **læser kun** – den skriver ikke noget til Sundhed, og intet sendes nogen steder hen. Den henter automatisk, når du åbner den (højst hvert 5. minut), og du kan altid trykke **↻ Hent nu**.

Du skal ikke lave en Apple Watch-app: uret synker selv til Sundhed på iPhonen, og det er derfra Min uge læser.

## Det skal du bruge

- En Mac med **Xcode** med iOS 27 SDK eller nyere (gratis i App Store, kræver plads – ca. 15 GB)
- **Node.js** (fx `brew install node`)
- En iPhone med iOS 16 eller nyere og et kabel. *Gæt mad fra billede* gætter bedst med iOS 27 og Apple Intelligence (iPhone 15 Pro eller nyere)
- Et Apple-id. Det gratis er nok – HealthKit virker også uden det betalte Developer Program

## Første gang (ca. 15 minutter)

1. Åbn Xcode én gang, godkend licensen og lad den installere iOS-delen.
2. Kør i Terminal fra denne mappe:
   ```sh
   cd iphone
   npm install
   npm run ios
   ```
   Det kopierer `index.html` ind i appen og åbner projektet i Xcode.
3. I Xcode: klik på **App** øverst i venstre side → fanen **Signing & Capabilities** → vælg dit **Team**. Har du ikke et, så vælg *Add an Account…* og log ind med dit Apple-id – så hedder det "Dit navn (Personal Team)".
   - Siger Xcode, at *bundle identifier* er optaget, så ret `dk.dzenih.minuge` til noget andet unikt, fx `dk.ditnavn.minuge`.
   - HealthKit er allerede slået til (det ligger i `App.entitlements`).
4. Sæt iPhonen til Macen med kablet og tryk **Stol på** på telefonen.
5. Slå **Udviklertilstand** til på iPhonen: *Indstillinger → Anonymitet & sikkerhed → Udviklertilstand* (punktet dukker først op, efter at telefonen har været tilsluttet Xcode). Telefonen genstarter.
6. Vælg din iPhone i feltet øverst i Xcode og tryk **▶** (eller ⌘R).
7. Første gang skal telefonen stole på dig som udvikler: *Indstillinger → Generelt → VPN & enhedsadministration →* dit Apple-id *→ Stol på*. Tryk ▶ igen.
8. Åbn appen, gå gennem introduktionen og **slå alle typer til**, når Sundhed spørger om adgang.

Du kan altid ændre adgangen senere i *Sundhed → dit profilbillede → Apps → Min uge*.

## Flyt dine data fra web-versionen

Appen har sin egen hukommelse, så dine data fra Safari/hjemmeskærmen kommer ikke med af sig selv:

1. I web-versionen: *Indstillinger → Dine data → ⬇️ Gem backup* (gem fx i iCloud Drive).
2. I appen: *Indstillinger → Dine data → ⬆️ Gendan fra backup* og vælg filen.

Fotos af måltider følger med backuppen.

I appen gemmes alt både i appen og i en ekstra fil på telefonen, så det overlever genstarter og opdateringer. Det forsvinder kun, hvis du sletter appen – så tag en backup ind imellem.

## Hver 7. dag (gratis Apple-id)

Med et gratis Apple-id udløber appen efter 7 dage og vil ikke åbne. Sæt telefonen til, åbn Xcode (`npm run ios`) og tryk ▶ igen. **Dine data bliver liggende.**

Vil du slippe for det, kræver det Apple Developer Program (99 USD om året). Så kan du enten:

- installere fra Xcode som nu – så holder appen et år, eller
- uploade til **TestFlight** og installere via TestFlight-appen uden kabel. Opret appen i App Store Connect med samme bundle id, og vælg i Xcode *Product → Archive → Distribute App → TestFlight Internal Only*. Hver version holder 90 dage.

App Store er ikke nødvendigt for at bruge appen selv. Vil du lægge den på App Store, så alle kan hente den, står hele vejen – tekster, privatlivsskema og upload – i [APPSTORE.md](APPSTORE.md).

## Når du ændrer i appen

Al logikken ligger stadig i `../index.html`. Efter en ændring:

```sh
cd iphone
npm run ios      # kopierer index.html, icon.png og vendor/ ind og åbner Xcode
```

Tryk derefter ▶ i Xcode. (`npm run sync` gør det samme uden at åbne Xcode.)

Web-versionen virker som før, og Genvejen (`Min uge sundhed.shortcut`) kan stadig bruges dér. I iPhone-appen skjules genvejen, fordi appen selv henter fra Sundhed.

## Gæt mad fra billede

Appen bruger Apple Intelligence direkte på telefonen (Apples *Foundation Models*) til at gætte maden på et billede. Det er gratis, kræver ingen nøgle, og billedet forlader ikke telefonen. Madvarer, som appen kender, får appens egne næringstal – resten er modellens skøn.

Er Apple Intelligence ikke klar (ældre iPhone, iOS før 27, slået fra eller ikke hentet endnu), bruger appen Apples indbyggede billedgenkendelse (*Vision*, `foodLabels`), som findes på alle iPhones. Den svarer med engelske ord som *pizza* eller *banana*, som `VIS_FOOD` i `index.html` oversætter til appens madvarer. Den kan ikke se mængder, så hvert forslag får madvarens almindelige portion, og usikre gæt er fravalgt, til man vælger dem.

Lige efter Apple Intelligence er slået til (og efter nogle iOS-opdateringer), henter iOS selv modellen – helst på wi-fi, mens telefonen lader, og når der er ledig plads (omkring 7 GB). Indtil da står der »iPhonen henter stadig Apple Intelligence« i *Indstillinger → Gæt mad fra billede*, og med under 10 GB ledig plads også hvor meget der er. Appen kan ikke sætte det i gang, men skifter selv til Apple Intelligence, når modellen er klar. Web-versionen bruger stadig Google Gemini med egen nøgle.

Test på en rigtig iPhone – simulatoren og Mac'er uden Apple Intelligence har ikke modellen, og Vision-billedgenkendelsen virker ikke altid i simulatoren.

### Apple Private Cloud Compute

Apples større model på deres egne servere gætter som regel bedre, og billedet bliver ikke gemt. Appen er klar til den, men den er slået fra, fordi den kræver en tilladelse fra Apple:

1. Meld dig ind i det betalte **Apple Developer Program**.
2. Tilmeld dig **App Store Small Business Program** – så er Private Cloud Compute gratis, så længe appen har under 2 mio. førstegangs-downloads.
3. Søg om tilladelsen på [developer.apple.com/contact/request/private-cloud-compute](https://developer.apple.com/contact/request/private-cloud-compute/).
4. Når Apple har sagt ja: Xcode → **App** → **Signing & Capabilities** → **+ Capability** → *Private Cloud Compute*. Det tilføjer `com.apple.developer.private-cloud-compute` i `App.entitlements`.
5. Sæt `MinUgeCloudAI` til **YES** i `ios/App/App/Info.plist`.

Gør trin 5 **kun** efter trin 4 – uden tilladelsen går appen ned, når den prøver at bruge Apples servere. Når det er slået til, gætter appen hos Apple og bruger telefonens egen model, hvis der ikke er net, eller dagens kvote er brugt. Læs også App-privatliv i [APPSTORE.md](APPSTORE.md) igen, før du sender versionen ind. Du kan teste via TestFlight.

## Tal til appen

Tryk på mikrofonen i søgefeltet under *Tilføj mad* (eller **Tal** på Kost), og sig, hvad du har spist, fx »2 æg og en skive rugbrød«. Det, du siger, lander i søgefeltet, som forstår hele måltider. Intet tilføjes, før du selv trykker **Tilføj**. Mikrofonen stopper selv, når du holder en pause, eller når du trykker på den igen.

iPhone-appen bruger Apples talegenkendelse (*Speech*, `listen` og `listenStop` i `MinUgePlugin.swift`) på dansk. Første gang spørger iOS om lov til mikrofonen og talegenkendelsen. Talen bliver på telefonen, når din iPhone kan genkende dansk selv – ellers sendes lyden til Apple som ved diktering. Lyden gemmes ikke. Har du sagt nej, slår du det til igen under *Indstillinger → Min uge*.

Web-versionen bruger browserens talegenkendelse (Chrome, Edge og Safari – ikke Firefox). Mikrofonen vises kun, hvor browseren kan.

Simulatoren kan godt bruge Mac'ens mikrofon, men test helst på en rigtig iPhone.

## Hvad ligger hvor

| Fil | Hvad |
|---|---|
| `ios/App/App/MinUgePlugin.swift` | Læser fra Sundhed, gemmer en kopi af dine data, deler backupfiler, gætter mad fra billeder med Apple Intelligence eller Vision og gør tale til tekst |
| `ios/App/App/Info.plist` | Teksten, Sundhed, mikrofonen og talegenkendelsen viser, når de spørger om adgang, at appen ikke bruger særlig kryptering, og om Apple Private Cloud Compute er slået til (`MinUgeCloudAI`) |
| `ios/App/App/App.entitlements` | Slår HealthKit til |
| `ios/App/App/PrivacyInfo.xcprivacy` | Apples privatlivsmanifest: ingen sporing, intet indsamlet, og hvorfor appen læser ledig plads. Bruger `MinUgePlugin.swift` en ny af Apples [»required reason«-API'er](https://developer.apple.com/documentation/bundleresources/describing-use-of-required-reason-api) (fx `UserDefaults` eller filernes datoer), skal den skrives ind her |
| `capacitor.config.json` | App-navn og bundle id |
| `../vendor/zxing.js` | Stregkodelæseren – ligger i appen, så intet hentes fra nettet |
| `../privacy.html` | Privatlivspolitikken, som App Store linker til |
| `APPSTORE.md` | Tekster og svar til App Store Connect |
| `www/`, `ios/App/App/public/` | Kopier af `index.html`, `icon.png` og `vendor/` – laves af `npm run sync`, ligger ikke i git |

## Hvis noget driller

- **"No such module 'Capacitor'" eller manglende pakker:** kør `npm install` og derefter `npm run sync`.
- **Ingen data i appen:** tjek adgangen i *Sundhed → profilbillede → Apps → Min uge*, og tryk *Indstillinger → ↻ Hent fra Sundhed nu*.
- **Ingen håndledstemperatur:** kræver Apple Watch Series 8 / Ultra eller nyere, at Søvn er sat op med en søvnplan, og at uret bæres om natten. De første værdier kommer efter ca. 5 nætter.
- **Simulatoren:** appen kan køre i iPhone-simulatoren, men der er ingen sundhedsdata. Brug en rigtig telefon.
