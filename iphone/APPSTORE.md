# Min uge på App Store

Alt, du skal bruge for at sende appen til Apple. Tekster i kodeblokke kan kopieres direkte ind i App Store Connect. Tallet i parentes er Apples grænse for antal tegn.

## 1. Før du starter

- [ ] Ret-koden er merget til `main`, så https://dzenih.github.io/min-uge/privacy.html virker (tjek i Safari).
- [ ] Du er med i **Apple Developer Program** som *Individual* med dit private Apple-id (99 USD om året) – <https://developer.apple.com/programs/enroll/>. Godkendelsen kan tage op til 48 timer.
- [ ] I Xcode: *App → Signing & Capabilities → Team* = dit nye betalte team (ikke "Personal Team"). Bundle id er stadig `dk.dzenih.minuge`.

## 2. Opret appen i App Store Connect

<https://appstoreconnect.apple.com> → *Apps* → **+** → *Ny app*

| Felt | Værdi |
|---|---|
| Platform | iOS |
| Navn (30) | `Min uge` |
| Primært sprog | Dansk |
| Bundle-id | `dk.dzenih.minuge` |
| SKU | `minuge` (kun for dig, vises ikke) |
| Brugeradgang | Fuld adgang |

## 3. Appens oplysninger (*App-oplysninger*)

| Felt | Værdi |
|---|---|
| Undertitel (30) | `Mad, træning, søvn og cyklus` |
| Kategori | Sundhed og fitness (sekundær: Mad og drikke) |
| Indholdsrettigheder | *Ja, appen viser indhold fra tredjepart* – næringsdata fra Open Food Facts (Open Database License, må bruges frit med kildeangivelse – appen viser kilden). |
| Aldersgrænse | Se punkt 6 |

**Privatlivspolitik-URL** (under *App-privatliv*):

```
https://dzenih.github.io/min-uge/privacy.html
```

## 4. Versionen (1.0)

**Reklametekst** (170) – kan ændres når som helst uden ny gennemgang:

```
Planlæg ugens mad og træning, og se dine skridt, din søvn og din cyklus fra Apple Watch samme sted. Alt bliver på din telefon – ingen konto og ingen reklamer.
```

**Beskrivelse** (4000):

```
Min uge samler din mad, din træning og din krop i én rolig ugeplan.

MAD
• Se dagens mål for kalorier og protein, og log det, du spiser, med få tryk.
• Scan stregkoden på varen, eller søg i en stor dansk madliste.
• Sig, hvad du har spist, fx "2 æg og en skive rugbrød", i stedet for at skrive det.
• Tag et billede af maden og husk, hvad du spiste. Appen kan gætte maden fra billedet – direkte på telefonen, med Apple Intelligence, hvor den findes.

TRÆNING
• Følg ugens træningsplan med styrke, gang, løb og hvil.
• Se din styrkefremgang og dine seneste aktiviteter.
• Juster dagen efter, om du har kontordag, hjemmedag eller trænger til hvil.

APPLE SUNDHED
Med din tilladelse henter Min uge data fra Sundhed – også det, dit Apple Watch måler:
• Skridt, aktiv energi, hvileenergi, dagslys og aktivitetsringe
• Træninger med puls, pulszoner, anstrengelse og pulsfald – samlet til din træningsbelastning
• Søvn med søvnfaser og nattens målinger: puls, pulsvariabilitet, vejrtrækning, iltmætning og håndledstemperatur
• Kondital (VO₂ maks), hvilepuls og gangpuls
• Vægt, fedtprocent og fedtfri masse
• Mindfulness, sindstilstand og symptomer
• Cyklus: menstruation, ægløsningstests, udflåd og morgentemperatur
Min uge læser kun – den skriver aldrig i Sundhed.

DAGSFORM OG CYKLUS
• Fortæl hvordan du har det, og få en dagsform ud fra din søvn, dit humør og din cyklus.
• Se din cykluskalender og hvilken fase, du er i.

OVERBLIK
• Ugen i tal, vægt, talje og hofte, energibalance og progress-billeder.
• Dagens tjekliste og mærker, når du holder fast.

DINE DATA ER DINE
• Ingen konto, ingen reklamer, ingen sporing.
• Alt gemmes kun på din telefon. Data fra Sundhed forlader aldrig telefonen.
• Tag en backup-fil, når du vil, og gem den, hvor du vil.

Min uge er ikke medicinsk udstyr og kan ikke stille diagnoser. Cyklusvisningen er ikke prævention. Tal med din læge, hvis du er i tvivl om din sundhed.
```

**Søgeord** (100) – adskilt af komma uden mellemrum. Hold dig lidt under grænsen, fordi æ, ø og å kan tælle dobbelt:

```
kalorier,protein,kost,træningsplan,skridt,søvn,menstruation,cyklus,vægt,stregkode,motion
```

| Felt | Værdi |
|---|---|
| Support-URL | `https://github.com/Dzenih/min-uge/issues` |
| Marketing-URL | `https://dzenih.github.io/min-uge/` (valgfri) |
| Version | `1.0` |
| Copyright | `2026 <dit fulde navn>` |

**Skærmbilleder:** Apple kræver mindst ét billede i 6,9"-størrelse (1320 × 2868 eller 1290 × 2796 pixels). Skærmbilleder fra en iPhone 16 er for små. Den nemmeste vej er at køre appen i Xcode-simulatoren *iPhone 16 Pro Max* og trykke **⌘S** for hvert skærmbillede. Simulatoren har ingen sundhedsdata, så vis fx Kost, træningen og ugen i tal. Brug ikke billeder af rigtige personer eller dine egne helbredsdata.

## 5. App-privatliv (spørgeskemaet)

*App Store Connect → appen → App-privatliv → Kom i gang*

**Indsamler du eller dine tredjepartspartnere data fra denne app?** → **Nej**.

Intet bliver indsamlet, fordi det aldrig forlader telefonen eller kun sendes for at svare med det samme:

- Sundheds- og fitnessdata (fra Sundhed) – bliver på telefonen.
- Madbilleder – gemmes kun på telefonen. "Gæt mad fra billede" bruger Apple Intelligence eller Apples billedgenkendelse (Vision) på telefonen (Gemini findes kun i web-versionen).
- Tal til appen – Apples talegenkendelse gør talen til tekst, på telefonen når den kan, ellers hos Apple som ved diktering. Lyden gemmes ikke, og udvikleren får hverken lyd eller tekst.
- Stregkoder og søgeord til Open Food Facts – bruges kun til at slå varen op og er ikke knyttet til dig.
- Backup-filer – brugeren gemmer dem selv, udvikleren får dem aldrig.

Resultatet på App Store bliver: *Ingen data indsamlet*.

> Slår du senere Apple Private Cloud Compute til (se [README](README.md#apple-private-cloud-compute)), behandler Apples servere billedet uden at gemme det. Det tæller normalt ikke som indsamling, men læs spørgeskemaet igen, før du sender den version ind.

## 6. Aldersgrænse

Svar **Nej / Ingen** til alt om vold, sex, rusmidler, hasardspil, skræk, bandeord, brugerindhold, beskeder og ubegrænset webadgang (links åbner i Safari).

- *Medicinske oplysninger eller behandling:* **Nej**
- *Sundheds- eller wellness-emner:* **Ja**

Apple beregner selv aldersgrænsen ud fra svarene.

## 7. Pris og tilgængelighed

- Pris: **Gratis**
- Lande: **Danmark** (appen er kun på dansk). Du kan tilføje flere senere.

**EU – erhvervsdrivende (DSA):** Vælg **Ikke erhvervsdrivende**, når appen er gratis, uden reklamer og ikke en del af en virksomhed. Vælger du *erhvervsdrivende*, vises din adresse og dit telefonnummer offentligt på App Store.

**Eksport/kryptering:** Allerede klaret – `ITSAppUsesNonExemptEncryption = false` står i `Info.plist`, så Apple spørger ikke.

**Privatlivsmanifest:** Allerede klaret – `ios/App/App/PrivacyInfo.xcprivacy` siger, at appen ikke sporer eller indsamler noget, og forklarer, at den læser ledig plads for at vise den under *Gæt mad fra billede* (grund `85F4.1`). Uden filen afviser App Store Connect uploadet (ITMS-91053).

## 8. Upload fra Xcode

```sh
cd iphone
npm run ios
```

1. Vælg **Any iOS Device (arm64)** øverst i Xcode (ikke din telefon eller en simulator).
2. *Product → Archive*. Når den er færdig, åbner *Organizer*.
3. *Distribute App → App Store Connect → Upload*. Lad Xcode styre signeringen.
4. Efter 10–30 minutter dukker builden op i App Store Connect under *TestFlight*. Svar på eventuelle spørgsmål om kryptering (*Nej*).
5. Gå til version 1.0 → *Build* → **+** → vælg builden.

Hver ny upload skal have et højere build-nummer: Xcode → *App → General → Build* (1, 2, 3 …).

Test gerne selv via **TestFlight** på din telefon, før du sender til Apple.

## 9. Gennemgang (App Review)

**Log ind påkrævet:** Nej.

**Kontaktoplysninger:** dit navn, telefonnummer og e-mail (vises kun for Apple).

**Noter** – skriv på engelsk:

```
Min uge is a personal planner for meals, training, sleep and menstrual cycle. All content is bundled in the app and works offline; no account or login is needed.

HealthKit: the app only READS from Health (activity and energy, activity rings, workouts with heart rate and effort, heart rate, sleep and overnight vitals, resting heart rate, HRV, VO2 max, walking heart rate, heart rate recovery, body mass and composition, daylight, mindful minutes, state of mind, symptoms and cycle tracking data) and never writes. The data is used to fill in the user's days, sleep page, training load, fitness and body composition cards, readiness score and cycle calendar, and never leaves the device. A test device without Health data will simply show empty values; everything else works without Health. Health data can be refreshed under Settings (gear icon) > "Hent fra Sundhed nu".

Camera: used to scan barcodes (product lookup via the Open Food Facts API) and to take photos of meals, which are stored only on the device.

Microphone and speech recognition: only used when the user taps the microphone in "Tilføj mad" (or "Tal" on the Kost tab) to say what they ate, for example "2 æg og en skive rugbrød". Apple's Speech framework (SFSpeechRecognizer, Danish, on-device when supported) turns the speech into text, which fills the food search field. Nothing is added until the user taps "Tilføj". No audio is stored or sent to the developer.

Optional AI feature: "Gæt mad fra billede" uses Apple's Foundation Models framework (Apple Intelligence) on the device to suggest the foods in a meal photo. Nothing is sent to third parties. Where Apple Intelligence isn't available or ready, the app uses Apple's on-device Vision image classification (VNClassifyImageRequest) instead and suggests standard portions.

The app is not a medical device and makes no diagnoses; the cycle view states that it is not contraception.

Privacy policy: https://dzenih.github.io/min-uge/privacy.html
```

Tryk **Tilføj til gennemgang → Send til App Review**. Svaret kommer typisk inden for 1–3 dage. Afviser Apple, står grunden i *Beskeder* – ret og send igen.

## Hvis Apple afviser

| Grund | Hvad du gør |
|---|---|
| **2.5.1 / 27.x HealthKit** – brug af Sundhed er uklar | Henvis til noterne: appen viser Sundhed-data i dag-, søvn-, skridt-, trænings-, krop- og cyklusvisningerne, og beskrivelsen nævner Apple Sundhed. |
| **4.2 Minimum functionality** – "bare en hjemmeside" | Svar, at appen er offline og selvstændig, læser Sundhed direkte, scanner stregkoder med kameraet og gemmer data og backup lokalt via egen native kode. |
| **5.1.1 / 5.1.2 privatliv** | Tjek at privatlivspolitikken virker, og at spørgeskemaet i punkt 5 er udfyldt. |
| **2.1 Mangler information** | Svar i *Beskeder* med forklaringen fra noterne. |
