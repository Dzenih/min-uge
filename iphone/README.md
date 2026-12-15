# Min uge som iPhone-app

Den samme app som på GitHub Pages (`../index.html`), men pakket som en rigtig iPhone-app, så den kan læse fra **Sundhed** – og dermed fra dit Apple Watch:

- skridt, aktiv energi, træningsminutter og træninger (med distance)
- søvn (med faser, hvis uret har målt dem) – vises på søvnkortet på I dag, på søvnsiden (søvnscore, aftenen før og afslapning) og i ugeoversigten, ligesom fra søvn-genvejen, men uden genvej. Søvn, du selv skriver ind, overskrives ikke
- hvilepuls og pulsvariabilitet
- vægt
- cyklus: menstruation, pletblødning, ægløsningstests, udflåd, morgentemperatur og håndledstemperatur (kun når cyklus er slået til i appen)

Appen **læser kun** – den skriver ikke noget til Sundhed, og intet sendes nogen steder hen. Den henter automatisk, når du åbner den (højst hvert 5. minut), og du kan altid trykke **↻ Hent nu**.

Du skal ikke lave en Apple Watch-app: uret synker selv til Sundhed på iPhonen, og det er derfra Min uge læser.

## Det skal du bruge

- En Mac med **Xcode** (gratis i App Store, kræver plads – ca. 15 GB)
- **Node.js** (fx `brew install node`)
- En iPhone med iOS 16 eller nyere og et kabel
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

## Hvad ligger hvor

| Fil | Hvad |
|---|---|
| `ios/App/App/MinUgePlugin.swift` | Læser fra Sundhed, gemmer en kopi af dine data og deler backupfiler |
| `ios/App/App/Info.plist` | Teksten, Sundhed viser, når den spørger om adgang, og at appen ikke bruger særlig kryptering |
| `ios/App/App/App.entitlements` | Slår HealthKit til |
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
