<div align="center">

<img src=".github/assets/icon.png" width="128" height="128" alt="Icona di GassMaps">

# GassMaps

**Il mondo reale in stile videogioco, con le funzioni di un navigatore vero.**

Mappa reale in 13 temi ispirati ai videogiochi · navigazione svolta per svolta · guida vocale in italiano · Liquid Glass · CarPlay

<br>

[![Build](https://github.com/iamgasgass/GassMaps/actions/workflows/build.yml/badge.svg?branch=main)](https://github.com/iamgasgass/GassMaps/actions/workflows/build.yml)
[![Ultimo commit](https://img.shields.io/github/last-commit/iamgasgass/GassMaps?label=ultimo%20commit&color=6E40C9)](https://github.com/iamgasgass/GassMaps/commits/main)
![Versione](https://img.shields.io/badge/versione-1.0.0-6E40C9)

![Piattaforma](https://img.shields.io/badge/piattaforma-iOS%2026%2B-000000?logo=apple&logoColor=white)
![Dispositivo](https://img.shields.io/badge/dispositivo-iPhone-000000?logo=apple&logoColor=white)
![Swift](https://img.shields.io/badge/Swift-5-F05138?logo=swift&logoColor=white)
![SwiftUI](https://img.shields.io/badge/SwiftUI-Liquid%20Glass-0A84FF?logo=swift&logoColor=white)
![Xcode](https://img.shields.io/badge/Xcode-27-147EFB?logo=xcode&logoColor=white)

![MapLibre](https://img.shields.io/badge/mappa-MapLibre%20Native%206.8%2B-396CB2?logo=maplibre&logoColor=white)
![MapKit](https://img.shields.io/badge/ricerca%20e%20percorsi-Apple%20MapKit-34C759?logo=apple&logoColor=white)
![OpenStreetMap](https://img.shields.io/badge/dati-OpenStreetMap-7EBC6F?logo=openstreetmap&logoColor=white)
![XcodeGen](https://img.shields.io/badge/progetto-XcodeGen-1F6FEB)
![IPA](https://img.shields.io/badge/IPA-non%20firmata-8A2BE2)
![Lingua](https://img.shields.io/badge/lingua-italiano-009246)
![CarPlay](https://img.shields.io/badge/CarPlay-navigazione-000000?logo=apple&logoColor=white)

[Installazione](#-installazione) ·
[Temi](#-temi) ·
[Funzioni](#-funzioni) ·
[Navigazione](#-navigazione-e-guida-vocale) ·
[CarPlay](#-carplay) ·
[Compilazione](#-compilazione) ·
[Struttura](#%EF%B8%8F-struttura-del-progetto)

</div>

---

## 📖 Indice

- [Panoramica](#-panoramica)
- [Requisiti](#-requisiti)
- [Installazione](#-installazione)
- [Temi](#-temi)
- [Funzioni](#-funzioni)
- [Navigazione e guida vocale](#-navigazione-e-guida-vocale)
- [Impostazioni](#%EF%B8%8F-impostazioni)
- [Permessi e privacy](#-permessi-e-privacy)
- [CarPlay](#-carplay)
- [Compilazione](#-compilazione)
- [Struttura del progetto](#%EF%B8%8F-struttura-del-progetto)
- [Personalizzazione](#%EF%B8%8F-personalizzazione)
- [Font della splash](#-font-della-splash)
- [Dati, licenze e limiti](#-dati-licenze-e-limiti)

---

## 🌍 Panoramica

GassMaps è un'app iOS scritta in **SwiftUI** che mostra la mappa reale come in un videogioco: ogni tema ha la sua
mappa, le sue icone dei luoghi, il suo globo 3D e la sua schermata d'avvio. Sotto la grafica c'è un navigatore
completo: ricerca, schede dei luoghi, percorsi alternativi, navigazione svolta per svolta con le istruzioni di
Apple Maps e guida vocale in italiano.

| | |
|---|---|
| **Mappa** | [MapLibre Native](https://maplibre.org) con stili generati per ogni tema, tile vettoriali [OpenFreeMap](https://openfreemap.org) |
| **Ricerca, indirizzi, percorsi** | Apple MapKit (`MKLocalSearch`, `MKDirections`, `CLGeocoder`) |
| **Posizione** | Core Location alla massima precisione, con filtro di Kalman contro i salti del GPS |
| **Interfaccia** | SwiftUI con il **Liquid Glass** nativo di iOS 26, in verticale e in orizzontale |
| **CarPlay** | lo schermo dell'auto mostra la stessa interfaccia orizzontale, con tutti i comandi dell'app |
| **Progetto** | generato con [XcodeGen](https://github.com/yonaskolb/XcodeGen) da `project.yml`, IPA compilata da GitHub Actions |

---

## 📋 Requisiti

| Uso | Requisiti |
|---|---|
| Installare l'app | iPhone con **iOS 26** o successivo, uno strumento di sideload o un certificato |
| Compilare in locale | Mac con **Xcode 27** (consigliato; minimo Xcode 26), [Homebrew](https://brew.sh) e XcodeGen |
| Compilare con GitHub Actions | nessuno: il workflow usa il runner `xcode-27` con l'ultima versione stabile di Xcode |

L'app è solo per iPhone (`TARGETED_DEVICE_FAMILY = 1`) e funziona in verticale e in orizzontale.

---

## 📲 Installazione

1. Apri **[Actions → Build unsigned IPA](https://github.com/iamgasgass/GassMaps/actions/workflows/build.yml)**
   e scegli l'ultima esecuzione riuscita su `main` (serve aver fatto l'accesso a GitHub).
2. In fondo alla pagina scarica l'artifact **`GassMaps-unsigned-ipa`**: contiene `GassMaps-unsigned.ipa`.
3. Firma e installa l'IPA con il tuo strumento:
   [Sideloadly](https://sideloadly.io), [AltStore](https://altstore.io), [SideStore](https://sidestore.io),
   Feather, ESign oppure TrollStore.

> [!NOTE]
> L'IPA è **non firmata**: lo strumento di installazione la firma con il tuo certificato.
> Con un Apple ID gratuito l'app va reinstallata ogni 7 giorni.

Quando viene pubblicato un tag `v*` (per esempio `v1.0.0`), l'IPA compare anche nelle
[**Releases**](https://github.com/iamgasgass/GassMaps/releases).

---

## 🎨 Temi

Si scelgono dal **globo 3D** (pulsante 🌍 in alto a sinistra) o da *Impostazioni → App e display → Tema della mappa*.
Ogni tema ha mappa, icone dei luoghi, globo, inclinazione 3D, colore del percorso e freccia di posizione propri.

| # | Tema | Stile |
|:-:|---|---|
| 1 | Dust Valley | pergamena seppia western, edifici a inchiostro |
| 2 | **Vice Noir** *(predefinito)* | noir urbano scuro, strade a doppia linea, icone nere con contorno bianco |
| 3 | Bunker OS | terminale verde fosforescente, icone esagonali |
| 4 | Pixel Land | mondo a blocchi: erba, acqua e tetti pixelati, icone pixel art, freccia a blocchi |
| 5 | Neon District | nero con strade ciano, edifici 3D cremisi, icone esagonali |
| 6 | Palm Coast | campagna verde, città grigie, strade nere, icone colorate |
| 7 | Street Heat | satellite tinto di viola, strade grigio-azzurre |
| 8 | Old Kingdom | medievale, tetti di coppi in 3D |
| 9 | Silent Contract | mappa tattica grigia, icone quadrate nere |
| 10 | Storm Isle | isola cartoon: prati, boschi, fiumi con schiuma, sentieri di sabbia |
| 11 | Midnight Route | guida notturna indaco, edifici 3D blu, luoghi colorati per tipo |
| 12 | Crimson Heat | fondo antracite, quartieri a pennellate rosse bordati di nero, edifici 3D, strade e icone di Vice Noir |
| 13 | Canyon Run | notte da corse: quartieri a mimetico turchese bordati di nero, edifici 3D, icone gialle/blu/rosse |

> Gli stili sono ispirati ai videogiochi ma **disegnati da zero**: nessuna mappa, icona o grafica originale è inclusa.

### Icone dell'app

<table>
  <tr>
    <td align="center"><img src=".github/assets/icon.png" width="88" alt="Icona Classica"><br><b>Classica</b></td>
    <td align="center"><img src=".github/assets/icon-light.png" width="88" alt="Icona Chiara"><br><b>Chiara</b></td>
    <td align="center"><img src=".github/assets/icon-neon.png" width="88" alt="Icona Neon"><br><b>Neon</b></td>
  </tr>
</table>

Si cambiano da *Impostazioni → App e display → Icona app*.

---

## ✨ Funzioni

<details open>
<summary><b>🗺️ Mappa</b></summary>

- **Verticale e orizzontale**: in orizzontale ricerca, schede e navigazione stanno in una colonna a sinistra
  e la mappa si centra nello spazio libero a destra
- Vista 3D inclinata (propria di ogni tema), nomi delle vie, sensi unici, numeri civici, sigle stradali (SS18…)
- **Freccia della posizione** che segue la bussola da ferma e la direzione di marcia in movimento, con cono di precisione
- **Bussola** sotto *Livelli*: tacche, nord in rosso e lettera N / E / S / O; toccala per tornare col nord in alto
- **Livelli**: tema o satellite, trasporti pubblici, piste ciclabili
- **Pulsante posizione**: centra → modalità bussola → nord in alto
- **Segnaposto blu** per fissare il punto al centro della mappa, pressione prolungata per fissare un punto qualsiasi

</details>

<details open>
<summary><b>🔎 Ricerca</b></summary>

- Suggerimenti in tempo reale, cronologia, Casa e Lavoro, *Trova nelle vicinanze*
- Chip rapidi sotto la barra: Ristoranti, Benzina (Ricarica elettrica con auto elettrica o plug-in), Caffè,
  Supermercati, Hotel, Farmacie, Parcheggi, Bancomat, Ospedali
- **Ricerca vocale** in italiano e **ricerca per coordinate** (es. `40.85, 14.26`)
- Le ricerche generiche (es. "pizzeria") aprono l'elenco sulla mappa, gli indirizzi la scheda del luogo
- *Cerca in questa zona* quando sposti la mappa sui risultati

</details>

<details open>
<summary><b>📍 Luoghi</b></summary>

- Scheda del luogo: categoria, indirizzo, **Plus Code**, tempi in auto e a piedi, distanza, chiama, sito web, condividi
- Menu **•••**: imposta come Casa, Lavoro o **parcheggio auto**, salva in un elenco, **note personali**,
  **misura distanza**, copia Plus Code, coordinate o indirizzo
- **Elenchi** *Preferiti*, *Da visitare*, *Luoghi speciali* con filtri
- Tocco sulla freccia → **La tua posizione**: indirizzo, coordinate, precisione, salva parcheggio,
  condividi, calibra la bussola, luoghi nelle vicinanze
- **Luoghi esplorati**: la scheda ti dice se sei stato il primo ad arrivarci

</details>

<details open>
<summary><b>🧭 Indicazioni</b></summary>

- Auto, a piedi, mezzi pubblici (con il tempo di ogni modalità) e **percorsi alternativi**
  con durata, distanza, pedaggi, autostrade e orario d'arrivo
- Partenza diversa dalla tua posizione, **inversione** partenza/destinazione, **tappa intermedia**, **orario di partenza**
- Evita pedaggi, evita autostrade, elenco dei **passaggi**
- Mezzi pubblici: tempo stimato e apertura di linee e orari in Mappe di Apple

</details>

---

## 🔊 Navigazione e guida vocale

Le indicazioni **partono dalla tua posizione reale** e riportano **esattamente il testo di Apple Maps**: le frecce
derivano dallo stesso testo, quindi freccia e istruzione dicono sempre la stessa cosa.

| Momento | Cosa vedi e senti |
|---|---|
| Avvio | *"Procedi verso nord su Via Roma in direzione di Via Verdi"*: direzione misurata sul percorso, via ricavata dalla tua posizione |
| Avvicinamento | *"Tra 300 metri, gira a destra su Via Verdi"*: avvisi in base alla velocità, distanze in cifre tonde |
| Manovre ravvicinate | *"Gira a destra su Via Verdi, poi gira a sinistra su Via Bianchi"* e il riquadro **Poi** sotto il banner |
| Dopo una svolta | *"Prosegui su Via Verdi per 3 chilometri"* quando la manovra successiva è lontana |
| Arrivo | *"La destinazione è sulla destra"* (o sinistra), oppure *"Sei arrivato a destinazione"* |

- Se all'avvio sei a pochi metri dalla strada (es. in un parcheggio), il percorso viene allungato fino a te;
  se ti sei spostato, si ricalcola dal punto in cui sei
- **Ricalcolo automatico** fuori percorso, a una svolta mancata o in contromano; il nuovo percorso privilegia
  la direzione in cui stai già andando
- Vista con molta strada davanti, tratto percorso che sparisce, **zoom secondo la velocità**, tachimetro
- **Vista dall'alto**, **Riposiziona** e **percorsi alternativi durante la guida** ("4 min in più", "Durata simile")
- Cerca lungo il percorso (benzinai, ricarica, ristoranti…) e aggiungi una tappa, condividi l'orario di arrivo
- Funziona anche **a schermo spento**: posizione e voce continuano in background
- **Avatar di guida**: *Default* (freccia del tema) o *Alternative* (disco blu con freccia bianca)

---

## ⚙️ Impostazioni

| Sezione | Contenuto |
|---|---|
| App e display | tema della mappa, icona app, unità di distanza, bussola, scala, vista 3D, feedback aptico, accessibilità |
| Navigazione | indicazioni vocali, volume e velocità della voce, prova la voce, evita autostrade/pedaggi, tachimetro, schermo acceso, modalità predefinita |
| I tuoi veicoli | tipo di motore (con elettrico o plug-in propone la ricarica), avatar di guida |
| Posizione e privacy | accesso alla posizione, luoghi esplorati, parcheggio, cronologia, Casa/Lavoro, cancella i miei dati |
| Mappe offline | scarica la zona visibile, aggiorna, elimina, svuota la cache |
| Notifiche | promemoria del parcheggio (da 1 a 8 ore), consigli settimanali per esplorare |
| Informazioni e termini | versione, termini, privacy, note legali, valuta l'app, condividi, community Discord, contatti, ripristina acquisti |

---

## 🔒 Permessi e privacy

| Permesso | A cosa serve |
|---|---|
| Posizione (mentre usi l'app / sempre) | mappa, percorsi, luoghi vicini, navigazione a schermo spento |
| Posizione precisa (temporanea) | navigazione, se è attiva solo la posizione approssimativa |
| Microfono e riconoscimento vocale | ricerca vocale |
| Notifiche *(facoltative)* | promemoria del parcheggio e consigli |

GassMaps **non ha un server** e non raccoglie dati: luoghi salvati, cronologia, Casa/Lavoro e impostazioni restano
sull'iPhone. Le richieste di rete vanno solo ai servizi della mappa: Apple (ricerca, indirizzi, percorsi),
OpenFreeMap (tile della mappa) ed Esri (immagini satellitari, solo con il tema Street Heat o il livello *Satellite*).

Modalità in background usate: `location` (navigazione a schermo spento e CarPlay a telefono bloccato) e `audio` (guida vocale).

---

## 🚗 CarPlay

**Sullo schermo dell'auto c'è la schermata principale di GassMaps in orizzontale, sincronizzata col telefono** (stessa vista
`MainMapScreen`, con una seconda mappa che riceve le stesse azioni di quella del telefono) e **tutti i pulsanti dell'app,
con lo stesso nome, la stessa icona e la stessa funzione, in Liquid Glass e toccabili**.

Apple non consegna i tocchi alle viste disegnate dalle app sullo schermo dell'auto: *"CarPlay doesn't deliver tap or drag
events to the view controller you associate with a CPWindow object. All interactions with your map content occur through
the CPMapTemplate"* ([CPWindow](https://developer.apple.com/documentation/carplay/cpwindow)). I pulsanti che rispondono al
tocco sono quelli che disegna CarPlay, in Liquid Glass, come nelle app musicali. Per questo in auto **ogni pulsante dell'app
è un pulsante Liquid Glass di CarPlay, sempre visibile**, e l'app non disegna copie che non risponderebbero:

| Schermata | In alto | Sulla mappa (a destra) | Pannello (iOS 27+) |
|---|---|---|---|
| Mappa | Selezione mappa · Cerca · Impostazioni · ••• | Posizioni salvate · segnaposto blu · posizione · Sposta | — |
| Scheda del luogo | Chiudi · ••• (· Indicazioni · Avvia fino a iOS 26) | Sposta | nome, indirizzo, tempi · Indicazioni, Avvia, Chiama, Salva, Condividi… · menu ••• |
| Indicazioni | Chiudi · ••• (· Avvia fino a iOS 26) | Sposta | percorsi, Auto/A piedi/Mezzi, partenza/tappa/destinazione, orario, opzioni · **Avvia** con tempo e distanza |
| Guida | Cerca lungo il percorso · Condividi · Passaggi · Termina | voce · vista dall'alto · percorsi alternativi · bussola/riposiziona | — |
| Risultati | Chiudi · Cerca · Cerca in questa zona/Impostazioni · ••• | Sposta | i risultati, da toccare |
| Posizioni salvate | Chiudi · Cerca · Impostazioni · ••• | Sposta | Casa, Lavoro, parcheggio · elenchi |
| La tua posizione | Chiudi · Cerca · Impostazioni · ••• | Sposta | posizione · Salva parcheggio, Condividi, Calibra, Salva · nelle vicinanze |
| Misura distanza | Chiudi · Annulla · Aggiungi punto | Sposta | — |

Da **iOS 27** il pannello della schermata (scheda del luogo, indicazioni, risultati, posizioni salvate, la tua posizione)
è un **pannello Liquid Glass di CarPlay** (`CPMapPanel`) con righe e pulsanti rotondi toccabili, al posto di quello dell'app.
Fino a iOS 26 resta il pannello dell'app (solo da guardare) e i suoi pulsanti sono in alto e in **"•••"**, che in ogni
schermata apre tutti gli altri pulsanti, menu e fogli.

**Cerca** ha le stesse sezioni del telefono (tastiera con i suggerimenti, ricerca vocale, Casa/Lavoro, Cronologia,
Trova nelle vicinanze; scelta di partenza e tappa). **Impostazioni** ha tutte le pagine e le righe del telefono.
Ciò che sul telefono si fa toccando la mappa (un'icona, la freccia, un percorso alternativo, pressione prolungata) si fa
sul centro della mappa dell'auto, che si sposta con le frecce di CarPlay o col dito. Condividi e Valuta l'app si aprono
sull'iPhone, perché il foglio di condivisione esiste solo lì.

Anche: mappa nel widget della **Dashboard** di CarPlay (con scorciatoie Casa/Lavoro) e nel **quadro strumenti**.
Con CarPlay collegato la posizione continua ad aggiornarsi anche a telefono bloccato e la mappa continua a essere disegnata.

**Entitlement.** CarPlay mostra l'app solo se è firmata con `com.apple.developer.carplay-maps`
([`GassMaps.entitlements`](GassMaps.entitlements)). Il workflow lo incorpora nell'IPA con una firma ad hoc:

| Installazione | CarPlay |
|---|---|
| TrollStore | ✅ l'entitlement viene mantenuto |
| Feather / ESign con certificato il cui profilo include CarPlay | ✅ |
| Sideloadly / AltStore / SideStore con Apple ID gratuito, certificati enterprise comuni | ❌ il profilo non contiene l'entitlement: l'app funziona sul telefono ma non compare in CarPlay |

---

## 🔨 Compilazione

### Con GitHub Actions

Il workflow [`build.yml`](.github/workflows/build.yml) compila l'IPA non firmata sul runner `xcode-27` di GitHub (macOS 27)
con **l'ultima versione stabile di Xcode** installata (oggi Xcode 27.2, SDK di iOS 27.2); versione di Xcode e SDK
usate compaiono nel riepilogo di ogni build. L'app resta compatibile con iOS 26.

| Evento | Risultato |
|---|---|
| push su `main` o `master` | IPA nell'artifact **`GassMaps-unsigned-ipa`** |
| pull request | stessa compilazione, per verificare le modifiche |
| tag `v*` (es. `v1.0.0`) | IPA pubblicata anche nelle **Releases** |
| *Actions → Build unsigned IPA → Run workflow* | compilazione manuale |

Passaggi: XcodeGen genera il progetto, si risolvono i pacchetti Swift, `xcodebuild` compila senza firma,
si controlla che l'eseguibile esista e sia `arm64`, poi l'app viene firmata ad hoc con l'entitlement di CarPlay
([`GassMaps.entitlements`](GassMaps.entitlements)) e si crea `GassMaps-unsigned.ipa`.
Se la compilazione fallisce il workflow **si ferma** (nessuna IPA rotta) e mostra gli errori nel riepilogo;
il log completo è nell'artifact **`xcodebuild-log`**.

### In locale

```bash
brew install xcodegen          # una volta sola
xcodegen generate              # crea GassMaps.xcodeproj da project.yml
open GassMaps.xcodeproj        # poi scegli il tuo team in Signing & Capabilities
```

`GassMaps.xcodeproj` è generato e non va salvato nel repository (è in `.gitignore`).
Il pacchetto **MapLibre** (`maplibre-gl-native-distribution`, dalla 6.8.0) viene scaricato da Xcode alla prima apertura.

---

## 🗂️ Struttura del progetto

```
GassMaps/
├── App/              avvio, stato dell'app, configurazione, registrazione dei font
├── CarPlay/          schermo dell'auto, comandi di CarPlay, ricerca e impostazioni, Dashboard, quadro strumenti
├── Models/           temi, luoghi, percorsi, unità di misura
├── Services/         posizione, ricerca, percorsi, navigazione e guida vocale, ricerca vocale
├── Map/              mappa MapLibre, icone dei luoghi, texture, freccia, segnaposto
├── Globe/            globo 3D della selezione dei temi
├── Views/            schermate SwiftUI (mappa, pannelli, ricerca, impostazioni, selezione mappa, splash)
├── Styles/           stili MapLibre generati (uno per tema + uno per il globo)
├── Fonts/            qui va il font della splash (non incluso)
└── Assets.xcassets/  icone dell'app (Classica, Chiara, Neon) e colori
tools/
├── generate_styles.py   genera gli stili dei temi
└── generate_icons.py    genera le icone dell'app
project.yml              progetto XcodeGen (target, Info.plist, scene di CarPlay, permessi, pacchetti)
GassMaps.entitlements    entitlement di CarPlay (com.apple.developer.carplay-maps)
.github/workflows/       compilazione dell'IPA non firmata
```

---

## 🛠️ Personalizzazione

| Cosa | Dove |
|---|---|
| Link (Discord, privacy, termini, email) e testo di condivisione | `GassMaps/App/AppConfig.swift` |
| Colori e stile delle mappe | `tools/generate_styles.py`, poi `python3 tools/generate_styles.py` |
| Nomi, colori del globo, freccia e inclinazione dei temi | `GassMaps/Models/MapTheme.swift` |
| Icone dei luoghi per tema | `GassMaps/Map/MapIcons.swift` |
| Texture (pergamena, blocchi, mimetico…) | `GassMaps/Map/Textures.swift` |
| Icone dell'app | `tools/generate_icons.py` |
| Identificatore del bundle e versione | `project.yml` (`com.iamgasgass.GassMaps`, `MARKETING_VERSION`) |

---

## 🔤 Font della splash

La scritta **GassMaps** usa il font *Pricedown*, che per licenza non può stare nel repository.
Scaricalo gratis da [Typodermic](https://typodermicfonts.com/pricedown/) e copia il file `.ttf`/`.otf` in
`GassMaps/Fonts/`: l'app lo trova e lo registra da sola. Senza il file viene usato un font sostitutivo simile.

---

## 📄 Dati, licenze e limiti

| Componente | Fonte e licenza |
|---|---|
| Dati della mappa | © [OpenStreetMap](https://www.openstreetmap.org/copyright) contributors, licenza ODbL (attribuzione sempre visibile con il pulsante ⓘ) |
| Tile vettoriali | [OpenFreeMap](https://openfreemap.org), gratuiti |
| Rendering | [MapLibre Native](https://github.com/maplibre/maplibre-native), licenza BSD-2-Clause |
| Ricerca, indirizzi, percorsi | Apple MapKit |
| Satellite (Street Heat e livello *Satellite*) | Esri World Imagery © Esri, Maxar, Earthstar Geographics; per un uso commerciale verifica i termini Esri |

**Non disponibili**, perché i dati non sono accessibili gratuitamente: traffico in tempo reale, Street View,
corsie e limiti di velocità, orari, recensioni e foto dei luoghi, percorsi dettagliati dei mezzi pubblici,
condivisione della posizione in tempo reale. Le mappe offline mostrano la mappa senza rete,
ma ricerca e percorsi richiedono internet.

---

<div align="center">

<sub>GassMaps è un progetto indipendente e non è affiliato ai produttori dei giochi a cui si ispirano i temi,
né ad Apple, OpenStreetMap, OpenFreeMap, MapLibre o Esri.</sub>

</div>
