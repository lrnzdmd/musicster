# Piano di Implementazione Fase 2: Sistema Bot e Livelli di Difficoltà

> **Stato:** COMPLETATO E VERIFICATO  
> **Autori:** Dr. GanjaWeed & Antigravity  

Questo documento definisce l'architettura, le regole di bilanciamento, la gestione della pseudo-randomicità e l'integrazione UI/motore per la **Fase 2: Partita con Bot**.

---

## 1. Visione & Obiettivi

1. **Bot credibili e "Umani"**:
   - I bot non devono comportarsi come semplici generatori di numeri casuali, né prendere decisioni istantanee da computer (0ms).
   - Introduzione di un tempo di riflessione e ascolto simulato (1.5s – 4.5s) con feedback visivo.
   - Nessuna "vera casualità brutale" (*raw PRNG*): adozione di sistemi a sacchetto bilanciato (*bag distribution / streak dampening*) e distanze di errore plausibili (sbagliare di pochi anni/slot rispetto all'epoca corretta, anziché finire a casaccio a 50 anni di distanza).

2. **Livelli di Difficoltà Selezionabili**:
   - **Facile**: Accuratezza 30% – 50%, errori grossolani (2-3 slot di scarto), raramente scommette gettoni, conoscenza brani minima.
   - **Medio**: Accuratezza 50% – 65%, errori vicini (1-2 slot), aggressività moderata sulle scommesse, indovina saltuariamente titolo/artista.
   - **Difficile**: Accuratezza 65% – 80%, errori di precisione (1 slot di scarto), scommette regolarmente quando ha gettoni a sufficienza.
   - **Esperto**: Accuratezza > 80% (85% – 95%), quasi infallibile sull'epoca, molto aggressivo nel rubare carte sui turni errati altrui, conoscenza brani eccellente.

3. **Configurabilità Completa per lo Sviluppatore**:
   - Tutti i parametri per ciascun livello sono definiti in risorse Godot esportate (`@export`), modificabili comodamente nell'editor (Inspector) da Dr. GanjaWeed.
   - Per l'utente finale l'interfaccia rimane pulita: sceglie solo il nome del bot e il livello di difficoltà dal menu a tendina.

---

## 2. Nuova Interfaccia: Roster Bot in `SinglePlayerModal`

Attualmente `SinglePlayerModal` presenta uno slider numerico grezzo.  
Nella Fase 2 lo slider viene sostituito da un vero e proprio **Roster dei Bot**:

```
+-----------------------------------------------------------------+
|                    PARTITA GIOCATORE SINGOLO                [X] |
+-----------------------------------------------------------------+
|                                                                 |
|   Tipo di partita:    ( ) In Solitario    (*) Con Bot           |
|                                                                 |
|   AVVERSARI BOT (1 - 7):                                        |
|   +-----------------------------------------------------------+ |
|   | 1. [ Bot Cassette   ]   [ Difficoltà: Medio    ▼ ]   [ ✕ ]| |
|   | 2. [ VinylVibe      ]   [ Difficoltà: Difficile▼ ]   [ ✕ ]| |
|   | 3. [ SynthPop       ]   [ Difficoltà: Esperto  ▼ ]   [ ✕ ]| |
|   +-----------------------------------------------------------+ |
|   [ + AGGIUNGI BOT ]  (Disabilitato se raggiunti 7 bot)         |
|                                                                 |
|   Modalità di gioco:  [ Musicster Classic     ▼ ]  [⚙ REGOLE]   |
|   Mazzo di carte:     [ Megamix 1 (Hitster IT)▼ ]               |
|                                                                 |
|   [ ANNULLA ]                                     [ AVVIA PARTITA ]
+-----------------------------------------------------------------+
```

### Componenti dell'interfaccia:
- **Lista dinamica dei Bot** (`ScrollContainer` + `VBoxContainer`):
  - **Nome del Bot** (`LineEdit`): Pre-compilato con un nome musicale a rotazione casuale/predefinito (es. *CassetteBot*, *VinylVibe*, *RetroWave*, *DiscoDave*, *Ringo*, *Jukebox*, *SynthPop*), ma liberamente rinominabile.
  - **Difficoltà** (`OptionButton`): Scelta rapida tra `Facile`, `Medio`, `Difficile`, `Esperto`.
  - **Pulsante Rimuovi** (`Button` [✕]): Elimina il bot dalla lista (minimo 1 bot quando "Con Bot" è attivo).
- **Pulsante Aggiungi Bot**: Inserisce una nuova riga (fino a 7 bot, per un totale di 8 posti al tavolo compreso il giocatore umano).

---

## 3. Modello Dati e Profili di Difficoltà (`BotDifficultyProfile.gd`)

Creazione di una risorsa dedicata in `godot/data/models/BotDifficultyProfile.gd`:

```gdscript
class_name BotDifficultyProfile
extends Resource

enum DifficultyLevel {
    FACILE,
    MEDIO,
    DIFFICILE,
    ESPERTO
}

@export var level: DifficultyLevel = DifficultyLevel.MEDIO
@export var display_name: String = "Medio"

## Frequenza teorica di posizionamento esatto (percentuale target)
@export_range(0.2, 1.0, 0.05) var placement_accuracy: float = 0.60

## Dimensione del sacchetto di bilanciamento per evitare streak casuali
@export_range(3, 10) var decision_bag_size: int = 5

## Massimo scarto di slot quando il bot sbaglia (errore umano plausibile)
@export_range(1, 4) var max_slot_error: int = 2

## Propensione a scommettere per rubare su timeline altrui (0.0 mai, 1.0 sempre se ha gettoni)
@export_range(0.0, 1.0, 0.05) var challenge_aggressiveness: float = 0.50

## Soglia minima di gettoni che il bot preferisce tenere in riserva prima di scommettere
@export_range(0, 4) var token_safety_reserve: int = 1

## Probabilità che il bot indovini titolo e artista per guadagnare il gettone bonus
@export_range(0.0, 1.0, 0.05) var naming_knowledge: float = 0.35

## Tempo di simulazione "ascolto e riflessione" in secondi (min, max)
@export var think_time_min: float = 2.0
@export var think_time_max: float = 4.0
```

### Valori di Default per i 4 Livelli:

| Parametro | Facile | Medio | Difficile | Esperto |
| :--- | :--- | :--- | :--- | :--- |
| **`placement_accuracy`** | **40%** (0.40) | **60%** (0.60) | **75%** (0.75) | **90%** (0.90) |
| **`decision_bag_size`** | 5 (2 ok / 3 err) | 5 (3 ok / 2 err) | 4 (3 ok / 1 err) | 10 (9 ok / 1 err) |
| **`max_slot_error`** | 3 slot | 2 slot | 1 slot | 1 slot |
| **`challenge_aggressiveness`** | 20% (0.20) | 45% (0.45) | 70% (0.70) | 85% (0.85) |
| **`token_safety_reserve`** | 2 gettoni | 1 gettone | 1 gettone | 0 gettoni |
| **`naming_knowledge`** | 15% (0.15) | 35% (0.35) | 65% (0.65) | 85% (0.85) |
| **`think_time` (sec)** | 2.5s – 4.5s | 2.0s – 3.8s | 1.8s – 3.2s | 1.2s – 2.5s |

---

## 4. Sistema di Decisione: Perché "No Vera Randomness" e Come Funziona

I giocatori odiano la pura casualità (`randf() < accuracy`) per due ragioni fondamentali:
1. **Streak innaturali**: Una serie di 5 colpi giusti di un bot "Facile" o 6 errori consecutivi di un bot "Esperto" distruggono l'illusione di intelligenza e risultano frustranti.
2. **Errori disumani**: Mettere un brano dance del 2010 tra il 1950 e il 1960 non sembra un errore umano, sembra un bug.

### Le Soluzioni Anti-RNG Adottate:

1. **Bag Distribution (Distribuzione a Sacchetto)**:
   - Ogni bot possiede una "coda/sacchetto" di decisioni generata in base all'accuratezza impostata (es. Livello Facile con 40% = sacchetto con 2 `TRUE` e 3 `FALSE` mescolati).
   - Quando il bot deve posizionare una carta, pesca dal sacchetto. Quando il sacchetto si svuota, viene rigenerato e rimescolato.
   - **Risultato**: Il bot rispetta matematicamente la percentuale di successo senza mai incappare in serie fortunate o sfortunate assurde.

2. **Distanza di Errore Plausibile (Heuristic Slot Proximity)**:
   - Se il sacchetto decreta un errore (`FALSE`), il bot calcola lo slot cronologicamente corretto e applica un offset direzionale compreso tra `1` e `max_slot_error` (es. sbagliare di un solo slot a sinistra o a destra).
   - Non sceglierà mai uno slot completamente assurdo, simulando un umano che ha confuso l'anno di pochi anni ("pensavo fosse inizio anni '80 invece era fine anni '70").

3. **Aggressività Dinamica per il Furto (Theft & Challenge)**:
   - Quando un avversario ha posizionato una carta (fase di sfida):
     - Il bot valuta se i suoi gettoni superano la `token_safety_reserve`.
     - Se la scommessa ha luogo, la scelta dello slot scommesso sfrutta la stessa conoscenza proporzionale: un bot Esperto scommetterà con alta probabilità sullo slot corretto per rubare la carta; un bot Facile potrebbe scommettere su uno slot sbagliato o decidere di non rischiare.

4. **Stima Titolo & Artista (Conoscenza Umana)**:
   - Se `naming_knowledge` ha esito positivo (tramite sacchetto dedicato), il bot invia la stima corretta (`server_live_card.title` e `artist`), incassando il gettone bonus da `GameRules.active_mode.naming_reward_tokens`.

---

## 5. Architettura Motore & Flusso in `GameScene`

I bot vengono trattati come peer locali gestiti direttamente dal server di gioco (`peer_id` da 2 a 8 con prefisso interno `is_bot = true`).

```
                              [GameScene (Host Authority)]
                                           │
             ┌─────────────────────────────┴─────────────────────────────┐
             ▼                                                           ▼
     [Giocatore Umano]                                            [BotController]
   (Input UI, Click mouse)                                 (Gestore IA per ogni bot attivo)
                                                                         │
                                       ┌─────────────────────────────────┼─────────────────────────────────┐
                                       ▼                                 ▼                                 ▼
                                  [Fase Turno]                     [Fase Sfida]                     [Gestione Gettoni]
                               - Attesa think_time              - Valuta scommessa furto         - Compra carte (Trade)
                               - Posiziona su slot               su timeline attiva                se tokens >= trade_cost
                               - Rivela carta                   - Sceglie slot scommessa           e carte < target - 1
```

### Ciclo di Vita del Turno Bot:
1. **Inizio Turno Bot**:
   - `GameScene` avvia il turno del bot.
   - Viene mostrato il banner di stato (es. *"TURNO: CASSETTEBOT (ASCOLTO IN CORSO...)"*).
   - Viene avviato un timer di riflessione simulato (`think_time`).
   - Se il bot supera il controllo conoscenza titolo, registra la sua stima.
2. **Posizionamento Carta**:
   - Allo scadere del tempo di ascolto, il bot seleziona lo slot (corretto o vicino in base al sacchetto).
   - Esegue il posizionamento sulla propria timeline (animando la carta nel dock/slot).
3. **Fase di Conferma e Sfida**:
   - Si apre la finestra di sfida per 5-10 secondi (il giocatore umano ha tempo di piazzare una scommessa furto).
   - Gli altri bot al tavolo decidono a loro volta se piazzare una scommessa furto.
4. **Rivelazione e Risoluzione**:
   - La carta viene scoperta, la validità viene verificata dalle regole ufficiali (`GameRules.is_placement_valid`) e il turno si conclude normalmente.

---

## 6. Passaggi di Realizzazione

- [ ] **2.1 Modello Dati e Profili (`BotDifficultyProfile.gd`, `BotPlayer.gd`)**:
  - Implementare la classe `BotDifficultyProfile` con tutti i parametri esportati e preimpostati per i 4 livelli.
  - Creare il generatore di nomi casuali a tema musicale.
- [ ] **2.2 Interfaccia Roster Bot in `SinglePlayerModal`**:
  - Sostituire lo slider con la lista dinamica bot (Nome, Livello, Rimuovi, Aggiungi).
  - Collegare i dati del roster alla sessione (`GameSession.bots_roster`).
- [ ] **2.3 Motore Logico Bot (`BotBrain.gd` / `BotController.gd`)**:
  - Implementare il gestore del sacchetto di decisioni (*bag distribution*).
  - Implementare il calcolo di prossimità slot (euristica errore plausibile).
  - Implementare la decisione di sfida/scommessa e stima titolo.
- [ ] **2.4 Integrazione Turni in `GameScene.gd`**:
  - Collegare la macchina a stati di `GameScene` per gestire i turni in cui `active_peer_id` appartiene a un bot.
  - Implementare il delay di pensiero asincrono con animazione/HUD.
  - Gestire la scommessa furto bot durante i turni umani.
- [ ] **2.5 Verifica e Test Automatizzati**:
  - Creare `test_bot_simulation.gd` per verificare statisticamente che l'accuratezza dei 4 livelli converga alle percentuali stabilite senza streak estreme.
  - Verificare l'esecuzione headless pulita e fluida dell'intera partita con 1, 3 e 7 bot.
