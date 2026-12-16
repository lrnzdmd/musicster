# Piano di Implementazione: Deck Builder Nativo & Libreria Canzoni Globale

> **Stato:** Proposta di Piano (In Attesa di Approvazione)  
> **Autore:** Dr. GanjaWeed & Antigravity  
> **Target Scope:** `godot/core/ItunesClient.gd` (nuovo), `godot/core/SongLibrary.gd` (nuovo), `godot/data/models/DeckManager.gd`, `godot/scenes/overlays/CollectionModal.*`, `godot/scenes/overlays/DeckBuilderModal.*` (nuovo), `godot/tests/test_deck_builder.*` (nuovo)

---

## 1. Visione & Obiettivi

Attualmente la creazione di nuovi mazzi musicali avviene tramite uno script Node.js esterno (`tools/deck-builder/create-deck.mjs`), che richiede Node.js, riga di comando e sincronizzazione manuale dei file JSON.

L'obiettivo di questa impresa è portare il **Deck Builder direttamente all'interno del gioco**, trasformandolo in uno strumento creativo nativo in perfetto stile Balatro/retro-casino, completamente integrato nell'interfaccia di Musicster.

### Punti Chiave:
1. **Accessibilità Integrata (In-Game)**:
   - Nella schermata **Visualizza Mazzi** (`CollectionModal`) compare il pulsante **`+ NUOVO MAZZO`**.
   - Apertura di una schermata dedicata per configurare nome, descrizione, brani inclusi e opzioni.
2. **Architettura a Due Livelli (Libreria Globale + Mazzi)**:
   - **Libreria Canzoni Globale (`SongLibrary`)**: catalogo persistente (`user://song_library.json`) contenente tutte le canzoni conosciute (pre-caricato con tutti i brani unici dei 4 Megamix esistenti).
   - **Mazzi Personalizzati (`user://decks/*.json`)**: collezioni curate di canzoni selezionate dalla libreria globale o importate al volo.
3. **Importazione Massiva da Testo (Batch Paste)**:
   - Un'area di testo (`TextEdit`) dove l'utente incolla semplicemente una lista di brani (es. copia-incollando file di testo come quelli storici delle espansioni):
     ```text
     Artista - Titolo
     oppure
     Artista - Titolo - Anno
     ```
   - Il motore risolve automaticamente e in background i metadati e i 30s di anteprima audio ufficiale via **iTunes Search API** nativa in Godot.
4. **Ricerca Singola iTunes**:
   - Campo di ricerca rapido "Titolo / Artista" con risoluzione istantanea, anteprima audio ascoltabile in tempo reale nel builder e aggiunta con un clic.
5. **Generatore di Mazzi Casuali Bilanciati ("Crea Mazzo Random")**:
   - Generazione automatica di mazzi calibrati su 4 formati standard:
     - **Mini**: 50 carte (supporta fino a 2 giocatori).
     - **Piccolo**: 100 carte (supporta fino a 4 giocatori).
     - **Medio**: 200 carte (supporta fino a 8 giocatori).
     - **Large**: 300 carte (supporta fino a 8+ giocatori, bilanciato tra 300 e 350 carte).
   - Distribuzione perfettamente equa tra tutte le epoche/decadi storiche ('50, '60, '70, '80, '90, '00, '10, '20).
6. **Soglie di Giocabilità & Stato "In Costruzione"**:
   - Per essere considerato "giocabile", un mazzo deve contenere **almeno 25 carte per giocatore** (`CARDS_PER_PLAYER = 25`).
   - Se un mazzo ha meno di 25 carte, viene etichettato come **`[IN COSTRUZIONE]`** e non può essere selezionato per avviare una partita.
   - Ogni incremento di 25 carte sblocca il supporto per un giocatore aggiuntivo:
     - 25+ carte: fino a 1 giocatore (solitario).
     - 50+ carte: fino a 2 giocatori.
     - 75+ carte: fino a 3 giocatori.
     - 100+ carte: fino a 4 giocatori.
     - 200+ carte: fino a 8 giocatori (cap massimo del tavolo).
   - I mazzi non hanno alcun tetto massimo di carte.
7. **Modifica ed Eliminazione Universale**:
   - Qualsiasi mazzo presente (inclusi i mazzi Megamix ufficiali) può essere aperto in modifica nel Deck Builder o eliminato.
   - I mazzi creati vengono salvati in formato JSON standard e risultano subito giocabili sia in **Single Player / Bot** che in **Multiplayer Sala d'Attesa**.

---

## 2. Architettura dei Dati

```mermaid
flowchart TD
    subgraph UI ["Interfaccia Utente"]
        CollectionModal["CollectionModal.tscn"]
        DeckBuilder["DeckBuilderModal.tscn"]
        SinglePlayer["SinglePlayerModal.tscn"]
        WaitingRoom["WaitingRoomScene.tscn"]
    end

    subgraph Core ["Logica & Risoluzione"]
        DeckManager["DeckManager.gd (Discovery & Serializzazione)"]
        SongLibrary["SongLibrary.gd (Catalogo Globale Persistente)"]
        ItunesClient["ItunesClient.gd (API Client Asincrono con Rate-Limiting)"]
    end

    subgraph Storage ["File System"]
        BuiltinDecks["res://data/decks/*.json (Megamix 1-4)"]
        UserDecks["user://decks/*.json (Mazzi Utente)"]
        UserLib["user://song_library.json (Pool Globale)"]
    end

    CollectionModal -->|Apre| DeckBuilder
    DeckBuilder -->|Crea / Modifica| DeckManager
    DeckBuilder -->|Ricerca / Importa| ItunesClient
    DeckBuilder -->|Seleziona Brani| SongLibrary

    SongLibrary <-->|Legge / Scrive| UserLib
    SongLibrary <-->|Importa iniziale| BuiltinDecks
    DeckManager <-->|Scansiona & Carica| BuiltinDecks
    DeckManager <-->|Scansiona, Salva, Elimina| UserDecks

    SinglePlayer -->|Legge Mazzi| DeckManager
    WaitingRoom -->|Legge Mazzi| DeckManager
```

### 2.1. `SongLibrary.gd` (Catalogo Globale Canzoni)
- File di persistenza: `user://song_library.json`.
- Struttura dati:
  ```json
  {
    "version": 1,
    "songs": {
      "card-track-hash": {
        "id": "card-001",
        "title": "Unforgettable",
        "artist": "Nat King Cole",
        "year": 1951,
        "spotifyUrl": "https://audio-ssl.itunes.apple.com/...",
        "artUrl": "https://is1-ssl.mzstatic.com/..."
      }
    }
  }
  ```
- **Inizializzazione intelligente**:
  - Al primo avvio, se `user://song_library.json` non esiste, viene popolato automaticamente importando tutti i brani unici da `res://data/decks/megamix-*.json` (~600 brani già pronti e verificati).
  - Fornisce metodi:
    - `add_song(card: Card) -> bool`
    - `add_songs(cards: Array[Card]) -> int`
    - `search_songs(query: String, decade_filter: int = -1) -> Array[Card]`
    - `get_random_balanced_selection(target_count: int, decades: Array[int] = []) -> Array[Card]`
    - `get_total_count() -> int`

### 2.2. Estensione di `DeckManager.gd`
- **Scansione dinamica mazzi**:
  `get_available_deck_paths() -> Dictionary`:
  Scansiona sia `res://data/decks/` (mazzi ufficiali di gioco) sia `user://decks/` (mazzi creati dall'utente).
- **Salvataggio su disco**:
  `save_deck_to_json(deck: Deck, file_name: String) -> Error`:
  Serializza e scrive `user://decks/<file_name>.json`.
- **Eliminazione mazzi personalizzati**:
  `delete_custom_deck(file_path: String) -> Error`:
  Rimuove il file se risiede in `user://decks/` (i mazzi built-in in `res://` sono protetti).

### 2.3. Client iTunes Integrato (`ItunesClient.gd`)
- Node / Autoload leggero o classe helper che utilizza un `HTTPRequest` interno a Godot.
- Endpoint:
  `https://itunes.apple.com/search?term=<QUERY>&entity=song&limit=5`
- Funzionalità:
  - Pulizia query (rimozione parentesi remaster, live, versioni, feat).
  - Parsing release year da `releaseDate` o conservazione dell'anno esplicito fornito dall'utente.
  - Rate-limit throttling automatico (intervallo di 200–350ms tra richieste consecutive per evitare codici HTTP 429).
  - Coda di importazione batch asincrona con segnali di avanzamento:
    - `signal track_resolved(track_data: Dictionary, current: int, total: int)`
    - `signal track_failed(raw_query: String, current: int, total: int)`
    - `signal batch_completed(success_count: int, fail_count: int)`
    - `signal batch_cancelled`

---

## 3. Design Interfaccia Utente (UI / UX)

L'interfaccia utilizzerà il tema consolidato **Balatro / Casinò Retrò** (`classic.tres`), palette feltrata scura con accenti oro, cyan e smeraldo.

### 3.1. Punto di Ingresso: `CollectionModal`
Nella schermata di visualizzazione mazzi:
- Nella barra comandi laterale/inferiore:
  - Nuovo pulsante: **`+ NUOVO MAZZO`** (`theme_type_variation = "ActionGuess"`).
  - Se il mazzo selezionato è un mazzo personalizzato (`user://decks/`): compaiono anche i pulsanti **`MODIFICA`** ed **`ELIMINA`** (con conferma Balatro `ExitConfirmModal`).

### 3.2. Schermata Principale: `DeckBuilderModal`
Un modal ampio (es. 1280x800) a 2 colonne funzionali:

```
+-------------------------------------------------------------------------------------------------+
|                                 CREATORE DI MAZZI (DECK BUILDER)                            [X] |
+-------------------------------------------------------------------------------------------------+
| NOME MAZZO: [ I Miei Grandi Classici            ]   DESCRIZIONE: [ Canzoni preferite anni 70-90] |
+-------------------------------------------------------------------------------------------------+
| [ TAB: LIBRERIA BRANI ]   [ TAB: RICERCA ITUNES ]   [ TAB: INCOLLA LISTA ]   [ 🎲 MAZZO RANDOM ]|
+-------------------------------------------------------------------------------------------------+
| (COLONNA SINISTRA: FONTE BRANI)              | (COLONNA DESTRA: IL TUO MAZZO)                   |
|                                              |                                                  |
| Cerca: [ queen____________________ ]         | CARTE NEL MAZZO: 42 carte                        |
| Filtro epoca: [ Tutti gli anni ▼ ]           | Distribuzione: '70(12)  '80(18)  '90(12)         |
|                                              |                                                  |
| LISTA BRANI DISPONIBILI:                     | BRANI ATTUALMENTE INCLUSI:                       |
| +------------------------------------------+ | +----------------------------------------------+ |
| | [▶] Queen - Bohemian Rhapsody (1975) [+] | | | 1975 • Queen - Bohemian Rhapsody        [✕] | |
| | [▶] Queen - Don't Stop Me Now (1978) [+] | | | 1978 • Queen - Don't Stop Me Now        [✕] | |
| | [▶] Queen - Radio Ga Ga (1984)       [+] | | | 1980 • Queen - Another One Bites the... [✕] | |
| | [▶] Queen - The Show Must Go On (1991)[+]| | | ...                                          | |
| +------------------------------------------+ | +----------------------------------------------+ |
|                                              |                                                  |
+-------------------------------------------------------------------------------------------------+
| [ ANNULLA ]                  [ SVUOTA MAZZO ]                           [ SALVA MAZZO NEL GIOCO]|
+-------------------------------------------------------------------------------------------------+
```

### 3.3. Dettaglio delle Modalità d'Inserimento

#### A. Tab "Libreria Brani"
- Mostra l'intero catalogo globale (`SongLibrary`).
- Filtri veloci per decadi ('50, '60, '70, '80, '90, '00, '10, '20).
- Ricerca istantanea testuale con debounce.
- Clic su `[▶]` avvia l'anteprima audio da 30s tramite `AudioDirector`.
- Clic su `[+]` sposta la carta nel mazzo (disabilitato o con spunta verde se già presente).

#### B. Tab "Ricerca iTunes"
- Due campi veloci: `Artista` e `Titolo` (o campo unificato).
- Pulsante `CERCA SU ITUNES`.
- Visualizza i primi 5 risultati con copertina album, anno reale, titolo e artista ufficiale.
- Pulsante `AGGIUNGI AL MAZZO E ALLA LIBRERIA`.

#### C. Tab "Incolla Lista (Batch Import)"
- Ampia casella di testo multiriga con istruzioni ed esempi:
  ```text
  Battisti - Emozioni - 1970
  Dalla - Caruso - 1986
  Vasco Rossi - Albachiara
  Rino Gaetano - Gianna - 1978
  ```
- Pulsante **`RISOLVI E IMPORTA BRANI`**:
  - Mostra pannello overlay di avanzamento: `Risoluzione brano 14 di 50...`
  - Barra di progresso verde.
  - Resoconto finale: *48 brani importati con successo, 2 brani non trovati*.
  - I brani non trovati restano editabili per correggere eventuali refusi.

#### D. Strumento "Mazzo Casuale Bilanciato" (Menu Rapido nel Deck Builder)
- Offre 4 formati predefiniti bilanciati per decadi:
  - **Mini (50 Carte)**: ideale per partite fino a 2 giocatori.
  - **Piccolo (100 Carte)**: ideale per partite fino a 4 giocatori.
  - **Medio (200 Carte)**: ideale per il tavolo pieno fino a 8 giocatori.
  - **Large (300 Carte)**: mazzo maxi per sessioni lunghe e 8+ giocatori (non oltre 350 carte).
- Algoritmo che estrae un numero proporzionato di brani da ciascuna decade ('50, '60, '70, '80, '90, '00, '10, '20) attingendo da `SongLibrary`.
- Riempie istantaneamente la colonna del mazzo con un clic!

---

## 4. Piano di Esecuzione a Fasi

### Fase 1: Motore Dati & Persistenza Mazzi
- [x] Creare cartella `user://decks/`.
- [x] Aggiornare `DeckManager.gd` per scansionare sia `res://data/decks/` che `user://decks/`.
- [x] Implementare `DeckManager.save_deck_to_json(deck, filename)`.
- [x] Implementare `DeckManager.delete_deck(filepath)` estendendo la cancellazione a qualsiasi mazzo.
- [x] Creare `godot/core/SongLibrary.gd` per gestire il catalogo globale canzoni in `user://song_library.json`, con import iniziale automatico dai 4 Megamix built-in.
- [x] Definire in `Deck.gd` le costanti e regole di giocabilità (`CARDS_PER_PLAYER = 25`, `MIN_PLAYABLE_CARDS = 25`, `is_under_construction()`, `get_max_players_supported()`, `is_playable_for_players(p)`).

### Fase 2: Client Risoluzione iTunes In-Game
- [x] Creare `godot/core/ItunesClient.gd` estendendo `Node` (con nodo `HTTPRequest`).
- [x] Implementare `search_track(artist: String, title: String) -> Dictionary`.
- [x] Implementare `batch_resolve_text_list(raw_text: String) -> void` con code asincrone, intervallo anti-429 e segnali di progresso.
- [x] Integrazione testuale: pulizia stringhe e tolleranza anno.

### Fase 3: Interfaccia Utente Deck Builder (`DeckBuilderModal`)
- [x] Creare `godot/scenes/overlays/DeckBuilderModal.tscn` e `.gd` conforme alle specifiche Balatro (`classic.tres`, 1080p canvas, layout pulito).
- [x] Implementare gestione metadati mazzo (nome, descrizione).
- [x] Implementare lista Libreria Globale (sinistra) e lista Mazzo Attivo (destra) con aggiunta/rimozione.
- [x] Integrare anteprima audio tramite `AudioDirector.play_stream_url(url)`.
- [x] Implementare Tab Ricerca iTunes live.
- [x] Implementare Tab Incolla Lista con barra di progresso e riepilogo.
- [x] Implementare selettore 4 formati mazzo casuale bilanciato (Mini 50, Piccolo 100, Medio 200, Large 300).
- [x] Mostrare indicatore dinamico di stato giocabilità (`[IN COSTRUZIONE]` vs `[GIOCABILE 1-N GIOCATORI]`).

### Fase 4: Integrazione nei Menu di Gioco & Controlli Giocabilità
- [x] Modificare `CollectionModal.tscn` e `.gd` aggiungendo il pulsante **`+ NUOVO MAZZO`**, **`MODIFICA`** ed **`ELIMINA`** per tutti i mazzi.
- [x] Aggiungere badge `[IN COSTRUZIONE]` e disabilitare il pulsante `SCEGLI MAZZO ▶` per mazzi con meno di 25 carte in `CollectionModal`.
- [x] Verificare che i mazzi salvati appaiano istantaneamente in:
  - `CollectionModal` e `DeckViewModal`
  - Selettore mazzo di `WaitingRoomScene` (multiplayer)
  - Selettore mazzo di `SinglePlayerModal` (single player)
- [x] Bloccare l'avvio partita in `SinglePlayerModal` e `WaitingRoomScene` se il mazzo selezionato non soddisfa la soglia di 25 carte per giocatore.

### Fase 5: Suite di Test & Documentazione
- [x] Creare scena di test `godot/tests/test_deck_builder.tscn` e script `.gd`:
  - Test parsing liste testuali (con e senza anno).
  - Test salvataggio/caricamento mazzi da `user://decks/`.
  - Test bilanciamento decadi della generazione casuale.
  - Test soglie di giocabilità `Deck.is_under_construction()`, `Deck.get_max_players_supported()`, `Deck.is_playable_for_players()`.
- [x] Eseguire verifica Godot headless (`--headless --quit`) con codice 0.
- [x] Aggiornare `docs/USER_GUIDE.md`, `docs/ARCHITECTURE.md` e `docs/DEVELOPER_GUIDE.md`.

---

## 5. Invarianti e Convenzioni

1. **Audio Safety**:
   - Nessun file MP3/AAC viene scaricato su disco; i brani memorizzano l'URL di streaming iTunes a 256kbps / 128kbps AAC che `AudioDirector.gd` e `aac_audio` decodificano al volo in RAM.
2. **Formato JSON Standard**:
   - Compatibilità 1:1 con il formato mazzi esistente:
     `[ { "id": "card-001", "year": 1980, "artist": "...", "title": "...", "spotifyUrl": "...", "artUrl": "..." } ]`
     e il formato arricchito con `name` e `description`.
3. **Stile Grafico & Temi**:
   - Zero stili o font inline negli `.tscn`; ogni Control utilizza una `theme_type_variation` dichiarata in `themes/classic.tres`.
   - Testi UI esclusivamente in **Italiano**; codice e documentazione tecnica in **Inglese**.
4. **Indentazione Godot**:
   - File `.gd`: tabulazioni (Godot tabs standard).
