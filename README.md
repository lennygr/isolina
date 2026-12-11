# Isolina

Un pet carino che vive nella Dynamic Island.

## Stato

- **Fase 0**: progetto XcodeGen, package `PetCore`, CI su GitHub Actions (macOS) che produce `.ipa` non firmata e anteprime PNG/GIF.
- **Fase 1 (MVP)**: la gattina pixel **Nuvola**, Live Activity in tutte le presentazioni (compatta, minimale, espansa, schermata di blocco, StandBy, larghezza ridotta), animazione `TimerMaskAnimator`, avvio/stop, gestione delle 8 ore.
- **Fase 1-bis**: pet di nuovo visibile nell'isola (causa sotto), Diagnostica in app, protezione con pose ferma, anteprime animate dal codice, passeggiata intorno all'isola con l'app aperta.

## Struttura

| Percorso | Contenuto |
|---|---|
| `project.yml` | Progetto XcodeGen (il `.xcodeproj` è generato, mai modificato a mano) |
| `Packages/PetCore` | `PetCore` (modelli, codec sprite, logica, solo Foundation), `PetCoreUI` (animatori, viste), `PetPreviews` (anteprime CI) |
| `App/` | App iOS (SwiftUI) |
| `Widgets/` | Estensione widget: Live Activity |
| `Shared/` | Codice e risorse comuni ad app e widget (attributi Live Activity, App Group, String Catalog it/en) |
| `Tools/` | Generatori Python: pixel art, font maschera (fontTools), icona, suono; script CI |
| `Tests/IsolinaTests` | Test iOS (payload Live Activity ≤ 4 KB) |
| `Tests/IsolinaUITests` | Test UI per la CI: screenshot dell'isola vera nel simulatore e misura dell'isola |

## Build (solo CI)

Ogni push su `main` avvia `.github/workflows/ci.yml` su un runner macOS:
font maschera → `swift test` → anteprime → XcodeGen → test su simulatore → archive non firmato → `Isolina.ipa`.

L'`.ipa`, le anteprime e i log sono negli artifact del run e nel branch `ci-output`
(`ci-output/Isolina.ipa`, `ci-output/previews/README.md`). Gli screenshot del simulatore
(isola compatta, espansa, Centro Notifiche, Diagnostica) sono in `ci-output/sim`.
Il workflow `island-geometry` misura l'isola su ogni modello (branch `ci-geometry`).

## Installazione (Windows, Apple ID gratuito)

1. Scarica `Isolina.ipa` (artifact del run o branch `ci-output`).
2. Apri Sideloadly, collega l'iPhone, trascina l'`.ipa`, inserisci l'Apple ID, avvia.
3. Solo la prima volta: Impostazioni › Privacy e sicurezza › Modalità sviluppatore › attiva (l'iPhone si riavvia).
4. Sull'iPhone: Impostazioni › Generali › VPN e gestione dispositivi › autorizza lo sviluppatore.
5. Con un Apple ID gratuito l'app scade dopo 7 giorni: reinstallala con Sideloadly.

## Fase 1-bis: perché il pet era invisibile

Prove raccolte sul simulatore iOS 27.2 (iPhone 17 Pro) dalla CI, con la Diagnostica
dell'app e la riga di test sotto l'isola espansa:

1. **I font maschera sono a posto.** Nell'app e nell'estensione `UIFont(name:size:)`,
   CoreText, `UIFont.familyNames` e i glifi rispondono giusto; la registrazione esplicita
   con CoreText dà l'errore 105 («già registrato» da `UIAppFonts`). I file passano anche
   OTS. Ipotesi (a) esclusa.
2. **Isola vuota = maschera della versione 1.** Nel renderer di sistema della Live
   Activity la maschera v1 (`Text(timerInterval:)` con `.fixedSize()`, cornice di una cella,
   `locale` e `contentTransition` forzati) non disegna nulla: il test C resta sempre vuoto.
   La maschera v2, con lo schema di WidgetAnimation di Bryce Bostwick (MIT):
   `Text(date, style: .timer)` in una cornice larga 9 celle, allineata a destra e spostata
   dentro un `GeometryReader` ritagliato, lampeggia (test D), come il timer senza maschera
   (A e B). Con la v2 Nuvola si vede e si anima in compatta, espansa e schermata di blocco.
   Ipotesi (c) confermata per la v1.
3. **Cifre nelle anteprime in app = iOS ignora il font nei timer dell'app.** Dentro l'app,
   con il font registrato, `Text(timerInterval:)` e `Text(date, style: .timer)` escono col
   font di sistema con `Font.custom`, `Font(CTFont)`, `Font(UIFont)` e `.monospacedDigit()`
   (test A–F della Diagnostica). Ipotesi (b) vera, ma solo nel processo dell'app. Le anteprime
   in app ora animano gli stessi fotogrammi con `TimelineView`, agli stessi secondi dell'isola.

Protezioni: se un processo non trova i font, il pet usa una posa ferma («fermo è meglio che
invisibile») e le Impostazioni lo dicono. Limite: il controllo vede se il font manca, non se
un futuro iOS lo ignorasse anche nell'isola; per questo con «Mostra da dove arrivano i pixel»
l'isola espansa mostra i test A–D.

L'attività «in attesa» è voluta: è il pet successivo, programmato per quando quella attuale
arriva a 8 ore.

### Passeggiata: misure dell'isola

Con l'app aperta iOS nasconde la nostra Live Activity, quindi il pet esce dall'isola vera,
si siede accanto, passa sotto e si nasconde dall'altra parte (60 fps). Non esiste un'API per
la posizione dell'isola: il workflow `island-geometry` la misura nel simulatore iOS 27.2.
Il simulatore disegna l'isola solo mentre ospita un'attività: la sonda ne avvia una con le
viste compatte vuote. Altezza e distanza dall'alto sono misurate su ogni modello. La larghezza
a riposo (376 px) è stata colta su iPhone 17 Pro e 17 Pro Max un attimo prima che l'attività
allargasse l'isola a 418 px; sugli altri modelli è dedotta togliendo gli stessi 42 px alla
larghezza assestata, e la passeggiata tiene un margine.

| Modello | Isola a riposo (px @3x) | Dall'alto (px) |
|---|---|---|
| iPhone 17 Pro, 17 Pro Max | 376 × 110 (osservata) | 42 |
| iPhone 16 Pro, 16 Pro Max, 17 | 376 × 110 (dedotta) | 42 |
| iPhone 16, 16 Plus | 375–376 × 110 (dedotta) | 34 |
| iPhone Air | 376 × 110 (dedotta) | 60 |
| iPhone 18 Pro, 18 Pro Max | 284 × 110 (dedotta) | 42 |

iPhone 14 Pro/15/15 Pro (e Max/Plus) usano i valori di 16/16 Plus (stesso schermo, non
misurati: il simulatore iOS 27 non li ha). iPhone Duo non è misurato: niente passeggiata.

## Note tecniche

- Nessuna API privata nella build: `ArcMaskAnimator` esiste solo con il flag `SMOOTH_PRIVATE_API` (spento; `clockHandRotationEffect` non è nell'SDK pubblico).
- La grafica del pet arriva al widget dal codice integrato, dall'App Group o, se la firma gratuita rompe l'App Group, dentro i dati della Live Activity (sprite a palette 16 colori, RLE, < 3 KB).
