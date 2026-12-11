# Isolina

Un pet carino che vive nella Dynamic Island.

## Stato

- **Fase 0**: progetto XcodeGen, package `PetCore`, CI su GitHub Actions (macOS) che produce `.ipa` non firmata e anteprime PNG/GIF.
- **Fase 1 (MVP)**: la gattina pixel **Nuvola**, Live Activity in tutte le presentazioni (compatta, minimale, espansa, schermata di blocco, StandBy, larghezza ridotta), animazione `TimerMaskAnimator`, avvio/stop, gestione delle 8 ore.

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

## Build (solo CI)

Ogni push su `main` avvia `.github/workflows/ci.yml` su un runner macOS:
font maschera → `swift test` → anteprime → XcodeGen → test su simulatore → archive non firmato → `Isolina.ipa`.

L'`.ipa`, le anteprime e i log sono negli artifact del run e nel branch `ci-output`
(`ci-output/Isolina.ipa`, `ci-output/previews/README.md`).

## Installazione (Windows, Apple ID gratuito)

1. Scarica `Isolina.ipa` (artifact del run o branch `ci-output`).
2. Apri Sideloadly, collega l'iPhone, trascina l'`.ipa`, inserisci l'Apple ID, avvia.
3. Solo la prima volta: Impostazioni › Privacy e sicurezza › Modalità sviluppatore › attiva (l'iPhone si riavvia).
4. Sull'iPhone: Impostazioni › Generali › VPN e gestione dispositivi › autorizza lo sviluppatore.
5. Con un Apple ID gratuito l'app scade dopo 7 giorni: reinstallala con Sideloadly.

## Note tecniche

- Nessuna API privata nella build: `ArcMaskAnimator` esiste solo con il flag `SMOOTH_PRIVATE_API` (spento; `clockHandRotationEffect` non è nell'SDK pubblico).
- La grafica del pet arriva al widget dal codice integrato, dall'App Group o, se la firma gratuita rompe l'App Group, dentro i dati della Live Activity (sprite a palette 16 colori, RLE, < 3 KB).
