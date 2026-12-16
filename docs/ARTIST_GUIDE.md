# Guida rapida per artisti

Vuoi cambiare come il gioco **si vede** o **si sente**? Sei nel posto giusto.
Niente codice. Solo l'editor di Godot.

---

## 0. Apri il progetto

1. Apri Godot 4.7.2.
2. Apri la cartella `godot/` (non quella sopra).
3. A sinistra c'è il pannello **FileSystem**. Tutto parte da lì.

> **Si comincia sempre da `tools/tuning_lab.tscn`** (§4): una scena con tutto, divisa in schede.
> A destra nell'editor, **sotto l'Inspector**, c'è anche il pannello **Musicster Tuning**: un
> pulsante per ogni file dell'aspetto (juice per dominio, pattern foil, look delle carte, colori,
> misure, sfondo).
>
> **Come si usa:** tieni aperto il Tuning Lab nell'editor (non serve F6) → nel pannello premi il
> pulsante del file → il file si apre nell'**Inspector, sopra il pannello** → lì cambi un numero →
> il Lab si aggiorna subito. Il pulsante da solo non cambia niente a schermo: apre solo il file.
>
> Non lo vedi? Project → Project Settings → Plugins → spunta "Musicster Tuning". È finito nel
> gruppo di schede dell'Inspector (e lo copre)? Trascina la sua scheda nella metà bassa del lato
> destro, oppure Editor → Editor Layout → Default.
>
> Regola d'oro: **apri il Tuning Lab → cambi un valore → lo vedi subito nell'editor**. Non ti
> piace? Ctrl+Z. Alcune cose (suoni, intro vera, cassetta) si sentono solo avviando la scena aperta
> con **F6**; **F5** avvia il gioco intero dal menu.

---

## 1. Animazioni e "feel" (velocità, rimbalzi, scosse)

**File:** `data/juice/default.tres` — oppure, per arrivare a **tutti** i file dell'aspetto da un
posto solo, `data/look/default.tres` (gruppi Feel, Cards, Colours, Shapes & Styles, Background,
Intro, Local music: ogni campo è il file vero che usa il gioco).

Doppio clic → si apre a destra nell'**Inspector**. Dentro trovi cartelle. Ogni voce è anche un
file a sé, più corto da aprire se sai già cosa cerchi:

| Cartella | Cosa cambia | File |
| :--- | :--- | :--- |
| **HUD** | sedie dei giocatori, gettoni, orologio, banner di fase, VU meter della cassetta, stinger, lista "ULTIMI BRANI", registro "SCOMMESSE" | `data/juice/hud/*.tres` |
| **Cards** | carte, carte potere, slot della timeline | `data/juice/cards/*.tres` |
| **Buttons** | hover e click dei bottoni (gioco e menu) | `data/juice/buttons.tres` |
| **Modals** | apertura/chiusura finestre, countdown, podio | `data/juice/modals.tres` |
| **Drag & Flight** | trascinare la carta, volo, errore | `data/juice/flight.tres` |
| **Table feel** | quanto sono storte le carte sul tavolo, il mazzo coperto (Classic) | `data/juice/table.tres` |
| **Powers** | quanto sono forti e veloci gli effetti dei poteri (Musicabanda, MusicQuiz) | `data/juice/powers.tres` |
| **Screens** | dissolvenza dello sfondo tra menu e tavolo, apertura della chat | `data/juice/screens.tres` |

In **Cards → card** trovi anche le carte-risposta di MusicQuiz e Musicabanda (gruppo **Quiz
options**: quanto si ingrandisce la carta giusta, quanto si spengono le altre, l'entrata delle carte
e il "clic") e l'anello con i punti (**Score beat**). In **Drag & Flight → Verdict beat** quanto
resta a schermo il verdetto prima che la carta voli o bruci.

Lo **stinger** (annuncio a schermo intero, "TOCCA A TE!", "SCOMMESSE APERTE!") è in **HUD →
stinger** (`data/juice/hud/stinger.tres`).

Non sai cosa fa un numero? Passa il mouse sul suo nome nell'Inspector: compare la spiegazione.

### Il "feel" della carta: dove sta cosa

La carta ha tre momenti, e ognuno ha il suo file:

| Momento | Cosa regoli | Dove |
| :--- | :--- | :--- |
| ferma o col mouse sopra | ingrandimento al passaggio (`hover`), ombra a riposo e sollevata (`shadow_*`), giro (`flip_*`), timbro del verdetto | `data/juice/cards/card.tres` |
| presa e trascinata | quanto insegue il mouse (`drag_follow`), quanto si inclina (`drag_tilt*`), schiacciamento e ingrandimento quando la prendi (`drag_lift_*`), il volo verso lo slot | `data/juice/flight.tres` |
| appoggiata sulla timeline | quanto è storta (`max_rotation_variation`, o `rotation_enabled` spento = dritte) | `data/juice/table.tres` |
| foil | ritmo globale e reazione al movimento (`foil_*`) | `data/juice/cards/card.tres` → **Foil** |

I numeri che contano:
- **duration** = quanto dura (secondi). Più basso = più scattante.
- **scale** / **punch** = quanto "gonfia". 1.0 = niente.
- **trans / ease** = il tipo di curva (ELASTIC = boing, CUBIC = morbido).

Vale per tutto il gioco, ovunque. Un file, fine.

### Il mazzo coperto sul tavolo (Classic)

Sotto la carta misteriosa c'è un mazzetto di carte coperte, un po' storte.
**Table feel → Deck pile**:

| Campo | Cosa fa |
| :--- | :--- |
| `deck_messiness` | **il fattore disordine, uno slider solo**: moltiplica spostamenti, inclinazioni e jitter. 0 = mazzo perfettamente in squadra, 1 = i valori sotto così come sono, 2 = il doppio sparpagliato |
| `deck_offsets` | dove sta ogni carta (pixel dal centro). Prima = in fondo, ultima = sotto la carta misteriosa. **Una riga = una carta**: aggiungi una riga e il mazzo ha una carta in più |
| `deck_angles` | quanto è storta ogni carta (gradi), stesso ordine di `deck_offsets`. Le due liste vanno tenute lunghe uguali |
| `deck_mirror_each_turn` | acceso = a turni alterni il mazzo si specchia, così non sembra mai uguale |
| `deck_jitter` / `deck_jitter_rotation` | lo "spostamento a caso" di ogni turno (pixel / gradi). 0 = sempre identico |
| `deck_shade_bottom` / `deck_shade_step` | quanto sono scure le carte sotto (1 = niente ombra) |

Per vederlo **senza giocare**: `tools/card_showcase.tscn` (si aggiorna mentre muovi lo slider), oppure apri `scenes/app/GameScene.tscn` → nodo `StageArea/DeckPile` →
**Editor Preview** → accendi la preview. Bottoni: **Next turn** (nuovo turno), **Take the top card**
(la carta di sopra va via). `preview_remaining` sotto 5 = il mazzo si assottiglia.

### Il VU meter della cassetta

Le barrette che ballano sulla cassetta mentre suona la musica. **HUD → vu_meter**:
- `speed` = quanto sono nervose.
- `loudness` = quanto saltano (1 = fino in cima).
- `loudest_bar` = quale barretta salta di più (0 = la prima a sinistra).
- `edge_falloff` = quanto calano le altre allontanandosi da quella.
- `min_height` / `idle_height` = altezza minima mentre suona / quando è ferma (pixel).

I colori delle barrette sono nel tema (tipo **VuMeter**: `bar_low`, `bar_mid`, `bar_peak`), vedi §3.

### I poteri (Musicabanda e MusicQuiz)

Quanto "si sente" un potere quando ti colpisce. **Powers**:

| Campo | Cosa fa |
| :--- | :--- |
| `pitch_scale` | *Tonalità*: quanto sale la voce (1 = normale) |
| `slowdown_rate` | *Rallenta*: velocità del brano (1 = normale) |
| `vuvuzela_gain_db` | *Vuvuzela*: quanto è più forte della musica |
| `tape_jam_interval` / `tape_jam_jump` | *Nastro Inceppato*: ogni quanti secondi salta e di quanto |
| `blackout_period` / `blackout_gap` | *Blackout*: ogni quanto si spegne l'audio e per quanto |
| `crazy_half_period_min` / `_max` | *Crazy*: velocità più lenta e più veloce delle carte che pulsano |
| `shuffle_interval` / `shuffle_fade` | *Mescolata*: ogni quanti secondi le carte cambiano posto, e la dissolvenza |

Prezzi, durate e ricariche **non** sono qui: sono regole di gioco (MODIFICA REGOLE in partita,
o `data/models/powers/PowerCatalog.gd` per i valori di partenza — chiedi a un dev).

### Il passaggio di turno (TurnStinger + tape drop)

L'annuncio che apre ogni turno ("TOCCA A TE!", "TURNO DI...", "SCOMMESSE APERTE!") e il
**tape drop**: l'istante in cui partono insieme il tempo e la musica. Finché il nastro non cade,
l'orologio resta pieno e scrive "PRONTI", la cassetta scrive "PRONTO" e il brano si carica.
Chi deve giocare vede il banner grande con il tavolo scurito e il count-in sulle note; chi guarda
vede un banner più piccolo, senza scurire niente, che al drop vola sul posto del giocatore di turno.
Un clic di chi deve giocare fa partire subito.

**Attenzione:** lettura + count-in sono anche il tempo per cui l'orologio di gioco resta fermo.
Allungarli rende il gioco più lento a ogni turno: prova sempre una partita intera.

**Stinger**:

| Gruppo / campo | Cosa fa |
| :--- | :--- |
| Entrance: `pop`, `fade_in`, `tilt_degrees` | comparsa del banner: punch, dissolvenza, leggera inclinazione |
| Reading: `turn_read_seconds` | secondi per leggere un nuovo turno prima del count-in |
| Reading: `phase_read_seconds` | lo stesso per una nuova fase (scommesse, risposte): più breve |
| Reading: `hold_seconds` | quanto resta un banner che non ha un nastro dietro |
| Reading: `skip_min_seconds` | per quanto il banner resta comunque a schermo prima che un clic possa farlo partire (evita i clic distratti) |
| Count-in: `count_in_beats`, `beat_seconds` | quante note e quanto dura ognuna (0,40 s = 150 BPM) |
| Count-in: `pip_dim_alpha`, `pip_punch` | nota spenta e salto della nota quando si accende |
| Count-in: `beat_bump` | il "colpo di cassa" del banner a ogni battuta |
| Count-in: `tick_pitch`, `tick_pitch_step` | il suono della bacchetta, che sale a ogni battuta |
| Waiting: `waiting_pulse`, `waiting_hint_delay` | il respiro del banner, e dopo quanto dice "CARICO IL NASTRO..." se un brano è lento |
| Waiting: `audio_wait_max_seconds` | l'attesa massima per il brano di un giocatore lento (regola di rete: chiedi a un dev) |
| Exit: `exit_tween`, `exit_scale` | l'uscita del banner di chi gioca |
| Spectator: `spectator_scale`, `spectator_offset`, `spectator_backdrop_alpha` | grandezza, posizione e oscuramento del banner di chi guarda |
| Spectator: `flight`, `flight_end_scale`, `land_pitch` | il volo sul posto del giocatore di turno, la scala d'arrivo, il clic d'atterraggio |
| Tape drop: `drop_punch`, `drop_clack_pitch`, `drop_clack_db` | il rimbalzo della cassetta e il clack profondo quando parte il nastro |
| Backdrop: `backdrop_alpha`, `backdrop_fade_in` / `_out` | l'oscuramento del tavolo dietro il banner di chi gioca |

Per provarlo nell'editor: apri `scenes/ui/TurnStinger.tscn` → nodo radice `TurnStinger` →
**Editor Preview** → accendi `preview_enabled`, scegli `preview_tier` (ACTOR = chi gioca,
SPECTATOR = chi guarda) e premi **Play Stinger**: con `preview_count_in` acceso suona tutto il
passaggio, lettura, count-in e drop, con i tempi veri.

---

## 2. Colori

**File:** `data/palettes/neo-dark.tres` (tema scuro) e `data/palettes/neo-light.tres` (tema chiaro).

1. Doppio clic sul file.
2. Nell'Inspector apri **tokens**: ogni colore ha un nome (`cyan`, `indigo`, `cream`…).
3. Cambia il colore col selettore.
4. Salva (Ctrl+S).
5. Nel pannello **Musicster Tuning** (a destra) premi **Applica le palette ai temi**: riscrive i
   temi con i tuoi colori e sotto il pulsante dice se è andata. Se l'editor non mostra subito i
   colori nuovi, chiudi e riapri la scena (o riavvia l'editor).

> Non cercare i colori dentro le scene. Si cambiano **solo** qui.
> Cambi il tema scuro? Ricordati anche quello chiaro.

---

## 3. Bottoni, pannelli, scritte (forme e stili)

**File:** `themes/neo-dark.tres` e `themes/neo-light.tres`

Doppio clic → in basso si apre l'**editor del Tema**. Lì cambi bordi, angoli, ombre, font.
Sempre su **tutti e due** i temi.

> Vietato cambiare colori/font direttamente su un nodo nella scena ("Theme Overrides"). I test si arrabbiano.

Gli stili arrivati di recente, da cercare nell'editor del Tema:

| Tipo nel tema | Cos'è |
| :--- | :--- |
| `CassetteChassis` | il telaio della cassetta in basso |
| `TokenWalletHeader` | la scatoletta dei gettoni sopra la cassetta |
| `WalletCaptionCompact`, `WalletCountCompact`, `WalletCountLossCompact`, `WalletPreviewCompact` | scritte della scatoletta gettoni (titolo, numero, numero quando perdi, "→ N") |
| `PhaseTitleSmall`, `PhaseTitleTiny` (+ `…LightSmall`, `…LightTiny`) | il titolo della pillola di fase in alto quando il testo è lungo: il gioco scala da `PhaseTitle` a `Small` a `Tiny` da solo. Cambia solo la grandezza del font |
| `NameField`, `NameFieldVerdict`, `FieldLabel` | i campi Artista/Titolo della console di Musicabanda Hardcore |
| `PlayerSeatAvatar`, `PlayerSeatInitial` | il dischetto con l'iniziale nel profilo della Lobby |
| `PowerTitleSmall`, `PowerTitleDimSmall` | il titolo di una carta potere quando una parola non ci sta ("PARAORECCHIE"): solo la grandezza del font |
| `TrackRemoveButton` | la "×" delle righe del creatore mazzi: grigia e discreta, si riempie di rosa al passaggio del mouse (nella libreria compare solo quando passi sulla riga) |
| `YearChipFixed` | l'etichetta dell'anno quando il giocatore l'ha corretto a mano (verde invece di viola) |
| `OptionDense` | il menu a tendina piccolo (font 14) dell'ordinamento nel creatore mazzi |
| `DecadeBar` (colori `bar`, `bar_dim`, `label`) | l'istogramma delle decadi nella collezione e nel creatore: nel tema scuro le barre sono viola, nel chiaro nere |

Le modalità nuove riusano stili che ci sono già, quindi cambiarli cambia anche loro:

| Pezzo | Dove si vede | Stili che usa |
| :--- | :--- | :--- |
| Barra dei poteri (`scenes/ui/components/PowerBar.tscn`) | Musicabanda, MusicQuiz | `LabelHudPurpleSmall` (titolo), `ActionDenseSecondary` (frecce ◀ ▶), le `PowerCard…` |
| Selettore dell'anno (`YearPicker`) | Bersaglio | `LabelDisplay` (l'anno grande), `ActionDenseSecondary`, `ActionGo` |
| Righello degli anni (`YearRuler`) | Bersaglio, rivelazione | `ProgressTrack`, `YearChip` + `YearChipText` (anno giusto), `SeatStatusGood` / `SeatStatusBad` (le risposte) |
| Decenni (`DecadePicker`) | Re della Decade | `Segment`, `ActionPrimary` (scelto), `ActionGo` / `ActionDanger` (giusto / sbagliato) |
| Brano A / B (`OrderPicker`) | Prima o Dopo | `LabelHeading`, `ActionPrimary` / `ActionGo` |
| La mano da ordinare (`SortableCardRow`) | Ordina la Mano | `LabelHeading` (lettera), `ActionDenseSecondary` (frecce e nota), `ActionGo` (in ascolto) |
| Segnaposto delle scommesse (`BetToken`, `scenes/ui/components/BetToken.tscn`) | Classic e varianti, sullo slot della linea del tempo | tipo **BetToken** del tema (`accent` = la piastra, `ink` = i contorni, `neutral` = scommessa senza colore), ruoli `BetTokenName` / `BetTokenSeq` per il testo. Il colore è quello del giocatore. Oggetto e finitura: `data/look/bet_token.tres` (vedi sotto) |
| Tabella della rivelazione (`HandOrderRecap`, `HandOrderRow`, `HandOrderChip`) | Ordina la Mano | `TrackRow` / `TrackRowSelected` (la tua riga), `YearChip` + `YearChipText` (lettera e anno), `LabelBody`, `VerdictMark` (spunta e croce): ogni pezzo è una scena in `scenes/ui/components/` |
| Le fasce di punteggio (`FragmentSteps`) | Intro Flash | `YearChip` + `YearChipText`, `Chip` + `LabelOnGold` (la fascia in cui è il brano) |
| Etichetta squadra sul badge | A Squadre | `SeatYouTag` + `SeatYouText` (come "TU") |
| Scelta della carta (`EnemyPickModal`) | Scelta del Nemico | `ModalShell`, `CornerMarksMoment`, `ActionPrimary`, `ActionDenseSecondary` / `ActionGo` (tasto ASCOLTA / in ascolto) |
| Chip delle decadi (`scenes/ui/components/DecadeChips.tscn`) | creatore mazzi, visualizzatore, mazzo casuale | `Segment` (giallo quando è scelto). Altezza (`CHIP_HEIGHT`) e quanto è largo "TUTTE" (`ALL_CHIP_STRETCH`) sono in cima a `DecadeChips.gd` |
| Tessera del mazzo (`scenes/ui/components/DeckTile.tscn`) | collezione | `DeckTile` / `DeckTileSelected`, `CoverFrame`, `LabelHeading`, `BadgeReady`, `DecadeBar`: la tessera è una scena, la sistemi aprendola nell'editor |
| Conferme (`ConfirmModal`) | elimina mazzo, svuota mazzo, esci senza salvare | `ModalShell`, `CornerMarksAlert` / `CornerMarksMoment`, `ActionDanger` (conferma), `ActionSecondary` (annulla) |
| Mazzo casuale (`RandomDeckModal`), Correggi l'anno (`YearEditModal`) | creatore mazzi | `Segment`, `FieldLabel`, `FieldHint`, `ActionPrimary`; l'anno usa il `YearPicker` di Bersaglio |
| Icone del genere (`scenes/ui/components/GenreIcons.tscn`) | righe del visualizzatore e del creatore mazzi | colori `ink` (grigio) e `ink_accent` (ciano) del tipo `GenreIcons` nei due temi; grandezza = `icon_size` sul nodo |
| Lista "ULTIMI BRANI" (`scenes/ui/components/RecentSongsPanel.tscn`) | a destra del tavolo: Classic e varianti, Bersaglio, Re della Decade, Prima o Dopo, Intro Flash | tipi **`RecentSongs`** (il riquadro: eredita da `TokenWallet`) e **`RecentSongsCaption`** (il titolo: eredita da `WalletCaption`) nei due temi; ogni brano è una `RecapRow`, la stessa riga del podio (`TrackRow`, `YearChip`, `VerdictMark`). Quante righe tiene: `max_rows` sul nodo (3 in Bersaglio & co., per non toccare il righello). L'entrata del brano nuovo (si gonfia e lampeggia): **HUD → recent_songs** (`data/juice/hud/recent_songs.tres`). Da provare nel Tuning Lab, riga **RecentSongsPanel**, tasto **Add song** |
| Registro "SCOMMESSE" (`scenes/ui/components/BetLedgerPanel.tscn` + `BetLedgerRow.tscn`) | a sinistra del tavolo Classic mentre le scommesse sono aperte e durante il verdetto | tipi **`BetLedger`** (riquadro, eredita da `TokenWallet`) e **`BetLedgerCaption`** (titolo, da `WalletCaption`); righe `TrackRow`, e `TrackRowSelected` per la scommessa che vince; stati `LabelMutedCaption` (può spostarla, mancata), `LabelWarning` (confermata), `LabelSuccess` (ha rubato). Il gettone piccolo è un `BetToken` con `compact` acceso: grandezza **`bet_ledger_token_size`** in `data/look/layout.tres`, numero col ruolo `BetTokenSeqCompact`. Righe massime: `max_rows` sul nodo (4 sul tavolo). Movimento: **HUD → bet_ledger** (`data/juice/hud/bet_ledger.tres`: comparsa, entrata della riga, colpo e lampo della vincente). Nel Tuning Lab, riga **BetLedgerPanel**: Add bet, Confirm all, Verdict |
| Scelta del foil (`scenes/ui/components/FoilPicker.tscn`) e etichetta FOIL delle righe | visualizzatore del mazzo, sotto l'anteprima | `FieldLabel` / `FieldHint` (titolo, contatore, avviso del limite), `ActionDenseSecondary` (frecce ◀ ▶), `LabelBody` (nome del pattern); l'etichetta nelle righe è `Chip` + `LabelOnGold`. I pattern sono i preset di `data/card_foil/` (Tuning → Foil); quanti foil per mazzo e quali pattern sono disponibili: `data/progression/foil_unlocks.tres` |
| Genere dominante (`scenes/ui/components/DominantGenre.tscn`) | riepilogo del visualizzatore, intestazione del creatore (versione `compact`) | `FieldHint` per la scritta, `GenreIcons` (accento) per l'icona |
| Filtro per genere (`scenes/ui/components/GenrePicker.tscn`) | libreria del creatore mazzi, accanto alla ricerca | `GenrePicker` (un `OptionDense`): `icon_*_color` = colore dell'icona sul bottone (come il testo), `item_icon` = colore delle icone nella lista aperta, `icon_max_width` = grandezza delle icone |

### Il segnaposto delle scommesse (il token)

- **Che cos'è:** un quadrato disegnato da uno shader (`assets/shaders/bet_token.gdshader`) che sostituisce il vecchio
  badge largo "SFIDA: nome #2". Sulla piastra al centro c'è il nome di chi ha scommesso e il suo ordine
  (chi scommette per primo ruba per primo).
- **La forma:** pannello **Musicster Tuning** → **Cards** → **bet_token** (cioè `data/look/bet_token.tres`), campo
  `shape`: sei oggetti musicali, **vinile** (quello di base, coi solchi), **plettro**, **CD** (iridescente),
  **cono di cassa** (con le viti), **rullante** visto dall'alto, **tamburello** (coi sonagli). Il colore del
  giocatore è sempre l'etichetta / il cono / il bordo. Gli altri campi: `border_width` (il contorno scuro),
  `shine_intensity` (il riflesso, 0 = opaco), `plate_radius` (la piastra del testo).
- **Vederli tutti:** nel **Tuning Lab** → scheda **HUD** (o `tools/juice_showcase.tscn`) c'è la riga **BetToken**
  con i sei oggetti affiancati: cambiando `bet_token.tres` si aggiornano subito. Un singolo token può
  avere un look suo nel gruppo **Look override (this node only)**.
- **La grandezza:** `data/look/layout.tres` → **Bets** → `bet_token_size` (di base 128 px, sotto la larghezza della carta).
- **L'animazione di comparsa:** `data/juice/cards/slot.tres` → **Bet token** → `bet_token_pop`.
- **I colori:** il giocatore decide il colore del token; la piastra e i contorni sono del tema, tipo **BetToken**
  (`accent`, `ink`, `neutral`) in `neo-dark.tres` e `neo-light.tres`. I testi: `BetTokenName`, `BetTokenSeq`.
- **Un oggetto nuovo:** si aggiunge nello shader (`shape_distance`, `face_color`) e in `BetTokenLook.Shape`; quanto
  spazio lascia la piastra e dove sta si dice in `BetToken.PLATE_FIT`.

### Le icone dei pulsanti (Lucide)

- **I disegni:** `assets/textures/ui/icons/*.svg`, prese da [Lucide](https://lucide.dev/icons/)
  (licenza ISC, il testo è in `LICENSE-lucide.txt` nella stessa cartella). Sono **bianche** (con
  tratto, non piene): è il tema a colorarle, per questo non cambiano da un tema all'altro.
- **Cambiare un'icona:** metti il nuovo SVG di Lucide nella cartella (cambia `currentColor` in
  `#ffffff`) e fallo puntare dal pulsante (`Icon` nell'Inspector del Button) o, se la sceglie il
  codice, da `scenes/ui/UiIcons.gd`.
- **Il colore:** lo decide il tema, `icon_normal_color` / `icon_hover_color` / `icon_pressed_color` del
  tipo del pulsante (`IconPrimary`, `IconSecondary`, `ActionGo`, `ModalClose`, `TrackPlayButton`, ... in
  `neo-dark.tres` e `neo-light.tres`). Un pulsante nuovo con icona usa una di queste varianti.
- **Fuori da Lucide, apposta:** la moneta e le note musicali (le icone dei generi sono Lucide, ma a parte: vedi sotto).

### Le icone dei generi

- **I disegni:** `assets/icons/genres/*.svg`, icone [Lucide](https://lucide.dev/icons/) (licenza ISC) **bianche e
  a tratto** (le colora il gioco), tutte nello stesso stile. Quale icona Lucide e perché è scritto in
  `assets/icons/genres/LICENSES.md` (rock = chitarra, metal = teschio, elettronica = le pastiglie del rave,
  jazz = il cocktail, country = il trattore, ...). Ne cambi una? Prendine un'altra da Lucide (cambia
  `currentColor` in `#ffffff`), tienila a tratto come le altre, e aggiorna `LICENSES.md`. Ogni file è
  importato con `svg/scale=5.333` (24 px × 5,333 = 128 px) perché resti nitido anche ingrandito: un file nuovo
  va importato allo stesso modo (Importa → `svg/scale`).
- **Quale icona per quale genere:** `data/genres/default.tres`, una voce per famiglia (rock, metal,
  pop, hiphop, … `modern`). `modern` è la famiglia della trap, drill, hyperpop e simili: l'icona è
  il diamante (il bling). Quale genere va in quale famiglia lo decide il codice
  (`GenreCatalog.gd`), non l'artista.
- **Sulla carta:** il dischetto sull'angolo in basso a destra della copertina (dentro la cornice, a qualche pixel dal bordo) si regola
  nel look di ogni skin (`data/card_looks/neo.tres`, `vintage.tres`, §10), gruppo **Genre Badge**:
  `genre_badge_rect` = dove sta (unità della carta larga 500; dimensione zero = niente dischetto),
  `genre_badge_color` = colore del disco, `genre_icon_color` = colore dell'icona,
  `genre_icon_inset` = quanto spazio tra bordo e icona. Le carte senza genere non lo mostrano.

### Il segno del verdetto (spunta e croce, per chi non distingue i colori)

Quando una carta è giusta o sbagliata, oltre al banner verde o rosa compare un dischetto con una
**spunta** (giusta) o una **croce** (sbagliata): così il verdetto si legge dalla forma, non solo dal
colore. È disegnato con linee, non è un carattere del font. Vale in tutti i modi, e anche nelle righe
dei "Brani della partita" sul podio.

- **Colori:** `themes/<tema>.tres` → tipo **VerdictMark**: `ok_fill` (verde), `ko_fill` (rosa),
  `glyph` (la spunta / croce, bianca), `outline` (il bordo, inchiostro). Sono i token `green`, `pink`,
  `white`, `ink` della palette.
- **Proporzioni:** sul nodo `VerdictMark` (`scenes/ui/components/VerdictMark.tscn`, e dentro
  `scenes/ui/Card.tscn`): `disc_ratio` (quanto è grande il disco), `outline_ratio` (bordo),
  `stroke_ratio` (spessore della spunta / croce), `cross_reach` (quanto sono lunghe le braccia della croce).
- **Dove sta sulla carta:** nel look di ogni skin, gruppo **Verdict Mark** → `verdict_mark_rect`
  (unità della carta larga 500; dimensione zero = niente segno). Neo: a destra del banner; Vintage: in alto
  a destra.
- **Il rimbalzo** è lo stesso del banner: `data/juice/default.tres` → **card → verdict_pop /
  verdict_from_scale**.
- **Vederlo:** `tools/card_showcase.tscn` (i bottoni "Verdict" delle carte, e i due segni da soli accanto
  al VU meter, con il bottone "Right / wrong").

---

## 4. Vedere i pezzi senza giocare: il Tuning Lab

**Apri `tools/tuning_lab.tscn`.** È una scena sola, divisa in schede:

| Scheda | Cosa ci trovi |
| :--- | :--- |
| **Inizia qui** | come funziona, globale o solo questo nodo, colori, intro |
| **HUD** | sedie, orologio, banner, gettoni, poteri, slot, clip, generi |
| **Carte e foil** | carte (fronte, retro, inclinata, titolo lungo, foil), mazzo coperto, riga di timeline, VU meter, bottoni, barra dei poteri |
| **Stinger** | il passaggio di turno, che riparte da solo ogni pochi secondi |
| **Misure** | una carta sul tavolo, uno slot aperto, una carta-risposta e le taglie delle finestre, alle misure di `data/look/layout.tres` |
| **Sfondo** | i file di forme, colori e feltro dello sfondo |

- **Cambiare scheda:** seleziona il nodo `Sections` e cambia `current_tab` nell'Inspector, oppure
  clicca il titolo della scheda.
- **Ogni scheda ha una nota in alto.** Dice quale file stai modificando e se vale per tutto il gioco
  (**GLOBALE**) o solo lì (**SOLO QUESTO NODO**). Seleziona la nota → Inspector → **Open in the
  editor**: il file giusto si apre nell'Inspector (una scena si apre nella sua scheda).
- Le schede HUD e Carte sono le vecchie `tools/juice_showcase.tscn` e `tools/card_showcase.tscn`:
  puoi ancora aprirle da sole.
- L'intro ha la sua scena (`scenes/app/IntroScene.tscn`, §5); la nota in **Inizia qui** la apre.

Nel Lab le preview sono già accese e lo sfondo è quello vero del tema scuro. Nelle scene **del
gioco** (come IntroScene) invece sono spente apposta: aprire la scena non mostra niente finché non
la accendi.

**Accendere una preview, passo per passo:**
1. Nella scena, seleziona il nodo (per esempio `TurnStinger`).
2. Nell'Inspector apri il gruppo **Editor Preview**.
3. Spunta `preview_enabled`.
4. Premi i bottoni che compaiono nel gruppo (Play Stinger, Flip, Hover…).
5. In una scena del gioco, **togli la spunta prima di salvare**.

**Tutto in tempo reale.** Apri `data/juice/default.tres` nell'Inspector (doppio clic nel
FileSystem) e cambia un numero: i componenti lo riprendono subito, anche le animazioni in loop
(respiro della sedia, impulso dei gettoni, orologio in pausa, inclinazione delle carte). Lo
sfondo segue `bg_mat.tres` e i colori di `data/look/background_dark.tres` (§7).

> **"Ho cambiato un numero e non succede niente."** Guarda in cima all'Inspector: se c'è il nome
> di un nodo, stai modificando quel nodo, non `default.tres`. Cliccare un nodo nella scena
> sostituisce la risorsa nell'Inspector; per tornarci usa la freccia **indietro** in cima
> all'Inspector, oppure di nuovo doppio clic sul file. Con l'Autoplay acceso non serve cliccare i
> nodi: le animazioni girano da sole.

**Globale o solo qui?** Un valore cambiato in un file `.tres` (juice, look, colori, misure) vale
**per tutto il gioco**. Nell'Inspector di un nodo, i gruppi che finiscono con **(this node only)**
o **(this card only)**, più **Editor Preview**, valgono **solo per quel nodo in quella scena** e
non arrivano mai in partita: servono per provare.

**Autoplay.** Il nodo `Autoplay` preme da solo i bottoni delle preview (Flip, Hover, Verdict,
Lift, Press, Punch, Next phase…) uno ogni `interval` secondi, così le animazioni girano sempre
mentre regoli. Una riga in alto nella scheda dice cosa sta facendo. **Si ferma da solo** quando
selezioni un nodo della sua scheda (e rimette i valori salvati di quel nodo, così l'Inspector
mostra quello che salvi) e quando la scheda è nascosta; deselezioni (Esc) e riparte. Per spegnerlo
del tutto: seleziona `Autoplay` e togli `preview_enabled`. `skip_buttons` = bottoni da saltare.

**Le carte** (`Cards` → `Card` in `default.tres`), gruppo **Flip & verdict**:
- `flip_squash` / `flip_open` / `flip_settle` = le tre fasi del giro (si schiaccia, si apre
  gonfiandosi di `flip_open_scale`, torna giù).
- `verdict_pop` = il timbro GIUSTO/SBAGLIATO che rimbalza, partendo da `verdict_from_scale`;
  `verdict_flip_wait` = quanto aspetta il giro prima di comparire; `verdict_blend` = la
  dissolvenza dell'anno.
- Sulla carta: `preview_year`, `preview_artist`, `preview_title` per provare testi lunghi,
  `preview_genre` per il dischetto del genere (vuoto = niente dischetto).

> Hai modificato uno **script** (`.gd`)? Scene → **Reload Saved Scene**, altrimenti l'editor usa
> la versione vecchia.
> Prima di salvare una scena **del gioco**, spegni la preview. Nella showcase puoi lasciarla accesa.

---

## 5. Intro (la testa, il fuoco, il titolo)

**File:** `data/intro/default.tres`

Gruppi: **Cues** (quando succede cosa, in secondi), **Head spin-in**, **Screen shake**, **Fire**, **Title**, **Subtitle**, **Ambient glow**.

Per vederla nell'editor: apri `scenes/app/IntroScene.tscn` → nodo radice → **Editor Preview**.

> Dopo un cambio all'intro, avvisa un dev: deve aggiornare il file di controllo dei test.

---

## 6. Oscillazioni (cose che ondeggiano piano)

Cerca nella scena un nodo **FloatSway**. Inspector:
- **Rotation** = quanto ruota
- **Horizontal / Vertical drift** = quanto si sposta
- **Editor Preview** = la vedi muoversi

---

## 7. Sfondo (forme, pattern, reazione alla musica)

Lo sfondo è fatto di **due parti**, così i due temi non possono più andare ognuno per conto suo:

| Cosa | File | Vale per |
| :--- | :--- | :--- |
| forme, movimento, pattern, reazione alla musica | `assets/materials/bg_mat.tres` | **entrambi** i temi |
| colori dei cunei, sfondo, contorni, ombre, retino | `data/look/background_dark.tres` | tema scuro |
| gli stessi, per il tema chiaro | `data/look/background_light.tres` | tema chiaro |
| il feltro verde dietro sala d'attesa e tavoli | `assets/materials/table_felt.tres` | entrambi |
| quanto pesa sulla GPU: risoluzione e ogni quanti frame si ridisegna | `data/look/background_perf.tres` | entrambi, solo nel gioco |

Nei file dei colori ogni voce ha la spiegazione (passa il mouse sul nome).

**Le forme:** doppio clic su `bg_mat.tres` → a destra nell'**Inspector** apri **Shader Parameters**:

| Gruppo | Cosa cambia |
| :--- | :--- |
| **Decade time machine** | `decade_preset`: 50 stili d'epoca pronti (50s diner, 80s synthwave, 90s rave…) o `0` per manuale |
| **Wedge layout** | `fg_style` (0..23): le cornici frontali (Mondrian, woofer, lava lamp, insegna Broadway, sipario di velluto, laser da concerto, skyline equalizzatore…) e `size_scale`. `size_*` e `react_*` per angolo, `fg_edge_roughness` e `fg_edge_roundness` funzionano su **tutti** gli stili |
| **Background pattern** | `bg_style` (0..23): il disegno sotto (onde, vinile, pulsar, spartito, piano roll, op-art, tie-dye, tunnel di casse, moiré, orizzonte Outrun, iperspazio…) e `bg_drift_speed`. Il commento di ogni slider nell'Inspector dice su quali stili ha effetto |
| **Juicing effects** | `flip_interval` (ogni quanti secondi parte l'evento camera), `flip_duration`, `wedge_wobble_amount`, ombre e retini |
| **Camera** | `camera_event_mode`: 0..6 i giri classici, 7..16 i movimenti speciali (dolly zoom Vertigo, terremoto, whip pan, lente d'ingrandimento vagante, specchio in frantumi, capriola 3D, pixel 8-bit, pendolo, gelatina, buco nero). `camera_event_strength` = quanto è forte. Lo sfondo li ignora se `bg_ignore_flip` è acceso |
| **Music response** | quanto balla con la musica (`reactivity`) e spinta dei bassi (`gain_bass`) |

**Il peso sulla GPU:** lo sfondo riempie tutto lo schermo a ogni frame, ed è la cosa più pesante del
gioco. In `background_perf.tres`, `redraw_every_frames` = 2 lo ridisegna un frame sì e uno no (metà
del lavoro, quasi invisibile). `render_shrink` = 2 lo disegna a metà risoluzione (un quarto dei
pixel) ma contorni neri e linee sottili diventano morbidi: lascialo a 1 se la GPU regge. Nell'editor
e nell'anteprima lo sfondo resta sempre a piena qualità.

> **Vederlo ballare nell'editor:** gruppo **Preview** → accendi `simulate_music`. Si muove da solo.
> ⚠️ **Spegni sempre `simulate_music` prima di salvare!**
> **Vederlo coi colori veri del tema:** in una showcase seleziona il nodo `MusicBackground` →
> **Editor Preview** → `preview_enabled`. Ogni modifica a `bg_mat.tres` o ai file dei colori si vede
> subito. I colori in **Shader Parameters → Colors** di `bg_mat.tres` non servono: in gioco vincono
> sempre i file dei colori del tema.

---

## 8. Quale pezzo di un MP3 suona in partita

**File:** `data/local_music/default_clip.tres` (un `LocalClipProfile`). Vale per i brani che i giocatori
importano da I MIEI FILE.

| Campo | Cosa fa |
| :--- | :--- |
| **Clip → clip_seconds** | quanto dura lo spezzone (30-45 s); un brano più corto suona intero |
| **Automatic window → jitter_seconds** | lo spezzone parte attorno a metà brano, spostato a caso fino a questi secondi avanti o indietro, ogni volta diverso (15-30 s) |
| **Hand-placed window → manual_jitter_seconds** | se nel creatore di mazzi il punto è stato scelto a mano, quanto può variare a caso (0 = sempre lo stesso momento) |

Per sentire la differenza serve una partita vera con i propri MP3. Per **vedere** quanto lontano arriva
`jitter_seconds`, apri la barra dello spezzone qui sotto: la zona `jitter` ai lati del riquadro è proprio quello
spostamento.

**La barra dello spezzone** (si apre dal chip AUTO / `1:45` di una riga del mazzo nel creatore di mazzi) è
il componente `scenes/ui/components/ClipTimeline.tscn`. I suoi colori sono nel tema, tipo **ClipTimeline**:
`track` (la barra), `tick` (le tacche dei minuti), `window` e `window_border` (il riquadro che suona),
`jitter` (la zona dove lo spostamento a caso può arrivare), `playhead` (la linea mentre ascolti). Per
vederla senza aprire un mazzo: `tools/juice_showcase.tscn`, oppure seleziona il nodo e accendi
**Editor Preview → preview_enabled**.

---

## 9. Puntatori del mouse

**Cartella:** `assets/cursors/`

| File | Quando si vede |
| :--- | :--- |
| `cursor_arrow.svg` | normale |
| `cursor_point.svg` (indice) | sopra qualcosa che si clicca: bottoni, slot, carte da scegliere |
| `cursor_grab.svg` (mano aperta) | sopra qualcosa che si trascina (la carta misteriosa) |
| `cursor_grabbing.svg` (mano chiusa) | mentre trascini |
| `cursor_forbidden.svg` | sopra un bottone disattivato |
| `cursor_text.svg` | sopra un campo di testo |

Sono SVG: aprili con Inkscape/Figma, **disegna sempre su una griglia 32×32** e salva con lo stesso
nome. Il gioco li ingrandisce da solo sugli schermi 4K, quindi restano nitidi.

> Il "punto che clicca" (la punta dell'indice, il centro della mano…) è scritto nel codice.
> Se sposti la punta del disegno, dillo a un dev: deve aggiornare `POINTERS` in `core/CursorManager.gd`.

---

## 10. Aspetto delle carte (gli skin)

L'aspetto delle carte **non dipende dal tema**: ogni giocatore sceglie il suo in Impostazioni
(**Aspetto Carte**), e in partita ogni timeline mostra lo skin di chi la possiede.

- **L'elenco degli skin:** `data/card_skins/catalog.tres`. Ogni voce ha un `id` (non cambiarlo mai
  a uno skin già uscito: viaggia nei salvataggi e in rete), il nome (`name_key`, una chiave di
  `translations/strings.csv`) e il `look`. **Il primo dell'elenco è quello predefinito.**
- **Ogni look:** `data/card_looks/neo.tres` (Neo Punk) e `data/card_looks/vintage.tres` (la busta
  anni '70 invecchiata). Lì cambi posizioni (copertina, anno, titolo, dischetto del genere), colori,
  scritte e i materiali dei due lati (clic sul materiale per i suoi parametri: usura, bande, nota…).
  Le due cornici colorate attorno alla copertina del Vintage sono nel suo materiale del fronte:
  `frame_outer_color` (rosso mattone), `frame_inner_color` (verde-acqua), `frame_line_width`
  (spessore), `frame_outer_radius` / `frame_inner_radius` (angoli). Quanto stanno distanti, e quanto
  si rimpicciolisce la copertina, è `cover_frame_thickness` nel look.
- **Uno skin nuovo:** duplica un look (`neo.tres` o `vintage.tres`), cambialo, poi aggiungi una voce
  in `catalog.tres` con un `id` nuovo e chiedi a un dev la chiave del nome in `strings.csv`.
- **Vederlo:** apri `tools/card_showcase.tscn`, seleziona una carta e trascina il look nel suo
  campo `card_look`. Vale solo per quella carta (è una prova): le modifiche al look le fai nel
  file del look.

> Per ora tutti gli skin sono disponibili a tutti: lo sblocco arriverà con la progressione.

### Gli avatar (gli sticker dei giocatori)

Ogni giocatore sceglie un personaggio cliccando l'avatar nel profilo in basso a sinistra della
schermata principale. In partita il personaggio sta "attaccato" sul posto del giocatore come uno
sticker, e cambia posa da solo.

- **L'elenco:** `data/avatars/catalog.tres`. Ogni voce ha un `id` (non cambiarlo mai: viaggia nei
  salvataggi e in rete), il nome (`name_key`, una chiave di `translations/strings.csv`) e i `frames`,
  le pose in ordine. **Il primo dell'elenco è quello predefinito.**
- **Le immagini:** `assets/avatars/<id>/`, PNG trasparenti 512×512 con il bordo bianco da sticker già
  disegnato. Ogni personaggio ha 4 pose: in piedi, salto, indica, in ginocchio.
- **Quale posa quando:** nel catalogo, gruppo **Poses**. `idle_frame` è chi aspetta, `turn_frame`
  chi è di turno, `cheer_frame` chi ha appena puntato, `win_frame` chi ha vinto. Il numero è la
  posizione nei `frames` (0 = la prima).
- **Un personaggio nuovo:** metti i PNG in `assets/avatars/<id>/`, aggiungi una voce `AvatarDef` nel
  catalogo con i frame nello stesso ordine, e chiedi a un dev la chiave del nome.
- **Quanto è grande e storto:** la grandezza dello sticker rispetto al suo spazio è `overflow`, sul
  nodo `Avatar` di `scenes/ui/PlayerSeat.tscn` (in partita) e di `scenes/app/LobbyScene.tscn` (il
  profilo), `scenes/ui/components/AvatarTile.tscn` (la scelta). Sul podio sono le costanti `WINNER_AVATAR`,
  `STEP_AVATAR` e `ROW_AVATAR` in `scenes/overlays/GameOverPodium.gd` (chiedi a un dev). L'inclinazione (`sticker_tilt`),
  il "pop" quando cambia posa (`sticker_pose_pop`) e lo scostamento orizzontale/verticale (`sticker_offset`, con X negativa
  per spostarlo a sinistra nei PlayerSeat e liberare i punti dal coprimento) sono in
  `data/juice/hud/seat.tres`, gruppo **Avatar sticker**.
- **La faccia nel cerchio:** nelle righe della sala d'attesa e dei bot si vede solo la faccia. È il
  riquadro `face_region` di ogni personaggio nel catalogo (x, y, larghezza, altezza in pixel della prima
  posa): se una faccia è tagliata male, sposta lì il riquadro.
- **Le reazioni:** quando una carta è giusta il personaggio salta, quando è sbagliata o rubata si
  "affloscia" (posa `sad_frame` nel catalogo, più storto e più scuro: `sticker_sad_tilt` e `sticker_sad_tint`
  in `data/juice/hud/seat.tres`). Quanto dura una reazione: `sticker_react_hold`. Lo sticker compare anche sul
  banner del turno (`scenes/ui/TurnStinger.tscn`, nodo `Avatar`) e nella band della sala d'attesa
  (`scenes/ui/components/AvatarBand.tscn`: `slot_size`, `sticker_overflow`).
- **Il personaggio che passa nel menu:** `scenes/ui/components/AvatarCameo.tscn` (nodo `Sticker`: grandezza e altezza);
  ogni quanto passa e come entra/esce è in `data/juice/screens.tres`, gruppo **Lobby cameo**.
- **Sul token delle scommesse:** al centro c'è la faccia di chi ha scommesso (lo stesso `face_region`), il
  nome e il numero stanno nell'etichetta sotto il token: stile `BetTokenTag` e testo `BetTokenTagText` nei temi.
- **Il personaggio bloccato:** nella scelta si vede solo la sagoma scura con un "?". Il colore della
  sagoma è `AvatarSticker → silhouette` nei due temi.
- **Quali sono bloccati:** i liberi sono `base_avatars` in `data/progression/config.tres`, gli altri
  si sbloccano con i trofei (una ricompensa `AvatarReward` in `data/progression/achievements.tres`).
  Finché lo sblocco non è attivo (`enforce_unlocks`), sono tutti liberi.
- **Vederlo:** apri `scenes/ui/components/AvatarSticker.tscn`, accendi **Editor Preview**, trascina un
  personaggio nel campo `preview_avatar` e premi **Next pose**.

---

## 11. Effetti Foil Multi-Strato per le Carte (TCG Holo)

Vuoi una carta olografica che brilla davvero come una carta fisica da collezione, in cui il foil passa **sotto** le ombre nette e i contorni d'inchiostro nero, i solchi del vinile riflettono coni di luce anisotropica e il testo ha la lamina stampata a caldo (*hot-stamped foil*)?
Il sistema foil di Musicster è integrato direttamente negli shader della carta (`card_neo.gdshader`, `card_front_vintage.gdshader` e `card_text_foil.gdshader`) e include 10 pattern leggendari ispirati a Magic: The Gathering, Pokémon e Yu-Gi-Oh.

### Come provarli nell'editor (`tools/card_showcase.tscn`)
1. Apri `tools/card_showcase.tscn`: trovi già **4 carte foil** fianco a fianco pronte da confrontare dal vivo (`CardFoil` Cosmos Galaxy, `CardFoilSecret` Secret Prismatic con testo foil, `CardFoilReverse` Reverse Pillar sotto le ombre, `CardFoilGold` Gold Star Glitter).
2. Seleziona una qualsiasi carta (`Card`).
3. Nell'**Inspector**, gruppo **Foil**:
   - Accendi `foil_enabled` (oppure usa `preview_foil` nel gruppo **Editor Preview** e il pulsante **"Cycle Foil Pattern"**).
   - Scegli `foil_pattern` (0..9): ogni pattern carica automaticamente il proprio preset ottimale di pesi per strato.
   - Regola `foil_intensity` e `foil_sparkle`: **moltiplicano** il preset (1 = come il preset).
   - `foil_shimmer_speed` e `foil_light_speed` cambiano il ritmo di questa carta (`-1` = quello di
     `data/juice/cards/card.tres`).

> Questi valori sono **della singola carta della showcase**: servono per provare e non arrivano in
> partita.

### Cambiare il foil nel gioco: i preset

Ogni pattern è **un file**: `data/card_foil/0_rainbow_sheen.tres` … `9_oil_slick_raised.tres`.
Aprilo (doppio clic) e cambi quel pattern **su tutte le carte, di tutti gli skin**. La carta della
showcase che lo indossa si aggiorna subito.

Nel file trovi:
- **Pattern:** `intensity`, `sparkle`, `pattern_scale`, e la velocità *propria* del pattern
  (`pattern_speed`, `shimmer_speed`: più alta = questo pattern corre più degli altri).
- **Card Layers:** quanto foil riceve ogni strato della carta (`0` = niente, `1` = pieno):
  - `paper_foil`: carta di fondo.
  - `wedge_foil`: cunei diagonali / bande decorative (il foil resta **sotto** l'ombra del riquadro
    cover e del banner dell'anno).
  - `banner_foil`: interno del banner dell'anno (dentro il contorno nero).
  - `art_foil`: copertina e vinile procedurale (sul vinile nero due lobi conici di diffrazione che
    ruotano con l'inclinazione).
  - `rim_foil`: bisello metallico lungo il bordo interno della cornice.
  - `text_foil`: lamina stampata a caldo dentro le lettere di Anno, Titolo e Artista.
  - `over_glint`: micro-bagliori stellari in superficie.
- **Colors & Blending:** come si mescola (`blend_mode`), tinta, colore dei bagliori, saturazione
  dell'arcobaleno, contrasto.

**Un pattern diverso solo per uno skin?** Nel look (`data/card_looks/vintage.tres` → **Default
Foil** → `foil_presets`) clic destro sulla voce → **Make Unique**, poi salvala come file nuovo.
**Reset Foil Presets** rimette tutte le voci sui file condivisi.

### I 10 Pattern Olografici Multi-Strato
| Indice | Nome | Ispirazione TCG | Anatomia & Effetto Visivo |
| :--- | :--- | :--- | :--- |
| **0** | **Rainbow Sheen** | MTG Traditional Foil | Lamina metallica fluida su carta, cunei e arte con riflesso conico sui solchi del vinile |
| **1** | **Cosmos Galaxy** | Pokémon WotC Holo Rare | Dischi bokeh olografici a 2 ottave di parallasse, stelle a 4 punte e nebulosa nell'arte + cunei satinati |
| **2** | **Secret Prismatic** | Yu-Gi-Oh 1st Ed. Secret Rare | Micro-fenditure laser diagonali a 45° a bande prismatiche sull'arte + **testo e bordo stampati a caldo** |
| **3** | **Starlight Crosshatch** | Yu-Gi-Oh Starlight / QCSR | Trama metallica intrecciata orizzontale/verticale su tutta la carta + **testo foil prismatico** |
| **4** | **Etched Relief** | MTG Modern Horizons 2 Etched | Sabbiatura metallica micro-incisa oro/bronzo su cornice, cunei, bordo e **testo**; copertina opaca pulita |
| **5** | **Reverse Pillar** | Pokémon EX Reverse Holo | Colonne di luce rifrattiva su carta, cunei e banner **sotto l'ombra netta** della copertina opaca |
| **6** | **Ghost Ethereal** | Yu-Gi-Oh Ghost Rare | Bassorilievo spettrale argento-cromo 3D con distorsione parallasse UV sull'arte + **testo platino** |
| **7** | **Mosaic Duel** | Yu-Gi-Oh Shatterfoil / Duel Terminal | Frammenti cristallini poligonali Voronoi ("ghiaccio incrinato") con normali 3D indipendenti |
| **8** | **Gold Star Glitter** | Pokémon Gold Star / Hyper Rare | Lamina oro imperiale 24k su cornice, cunei, banner, bordo e **testo** + polvere di diamante scintillante |
| **9** | **Oil Slick Raised** | MTG Phyrexia Oil Slick Raised | Lacca ossidiana scura con creste fluide di interferenza a film sottile in rilievo + **testo e bordi foil** |

### Reattività e Fisica del Movimento
Il foil ha un movimento della luce **completamente disaccoppiato dal mouse**:
- A riposo, la sorgente di luce scivola sempre lentamente con una traiettoria fluida e armonica (orbita di Lissajous), garantendo un riflesso naturale senza scatti o tremolii innaturali.
- Quando la carta si muove (distribuzione, volo sul tavolo) o viene **draggata**, la luce e lo sbrilluccichio si muovono un po' di più proporzionalmente alla velocità e all'inerzia (`foil_drag_boost`).

I parametri globali (il ritmo di **tutte** le carte foil) si regolano in
**`data/juice/cards/card.tres`** → gruppo **Foil**:
- `foil_idle_shimmer_speed`: velocità dello sbrilluccichio iridescente e dei bagliori interni quando la carta è a riposo (default: `0.35`).
- `foil_light_speed`: velocità con cui la luce attraversa la carta nella sua orbita (default: `0.30`).
- `foil_drag_boost`: moltiplicatore di velocità e scorrimento della luce quando la carta si sposta o viene draggata (default: `1.6`).
- `foil_motion_reactivity`: quanto la velocità fisica devia la sorgente di luce e la fase di diffrazione.
- `foil_tilt_reactivity`: quanto l'inclinazione (organica sul tavolo o in volo) ruota l'angolo di incidenza della luce e i coni del vinile.
- `foil_light_follow_speed`: velocità di smorzamento/inseguimento della luce verso la nuova traiettoria.

---

## 12. Dimensioni (carte, slot, finestre)

**File:** `data/look/layout.tres` (anche da `data/look/default.tres` → **Sizes**).

| Gruppo | Voce | Cosa cambia |
| :--- | :--- | :--- |
| **Cards** | `table_card_width` | la carta sul tavolo Classic: timeline, carta misteriosa, mazzo. Anche lo slot aperto è grande così |
| **Cards** | `option_card_width` | le carte-risposta di MusicQuiz e Musicabanda (prima che la fila le adatti allo schermo) |
| **Modals** | `modal_compact_width` … `modal_wide_width` | la larghezza delle finestre, per taglia (il menu di pausa, le conferme, le impostazioni, le regole, l'avvio partita) |

- Le carte sono **sempre 2:3**: cambi la larghezza, l'altezza segue da sola. Copertina, anno e
  testi sono disegnati per quella forma.
- Le misure sono la **base**: se non c'è spazio, timeline e file di carte rimpiccioliscono le carte
  da sole. Con carte molto grandi una timeline piena si vede più piccola.
- Quale taglia usa una finestra: aprila (`scenes/overlays/<nome>.tscn`), seleziona il nodo radice →
  `size_class`. **Custom** = la finestra decide da sé (i browser a tutto schermo).
- Nell'editor una finestra appare stretta come il suo contenuto: la larghezza vera si vede in gioco.
- I bottoni non sono qui: la loro misura viene da font e margini del tema (§3).

> Cambi le misure? Prova una partita Classic con tante carte e una MusicQuiz: le carte devono
> ancora entrare.

---

## 13. Suoni (gli effetti sonori)

**File:** `data/sfx/default.tres` (anche da `data/look/default.tres` → **Sound**, e dal pannello
**Musicster Tuning** → **Sound** → *Sfx*). Una voce per effetto.

| Campo | Cosa cambia |
| :--- | :--- |
| `enabled` | **spento = l'effetto non suona mai**; il gioco non se ne accorge e funziona uguale |
| `stream` | il file: trascina un altro `.wav` / `.ogg` per sostituirlo |
| `volume_db` | quanto è forte rispetto agli altri (sopra il volume SFX del giocatore) |
| `pitch_rand` | una leggera variazione di tono a ogni volta, perché non suoni "registrato" |
| `max_voices` / `cooldown` | quante copie insieme, e quanti secondi prima che possa ripartire |
| **Play** (nel gruppo *Editor Preview*) | lo ascolti subito nell'editor, col suo volume |

Gli effetti nuovi (finestre che si aprono e si chiudono, avvisi, messaggio in chat, entra/esce un
giocatore, PRONTO, inizio partita, tocca a te, ultimi secondi del timer, podio, interruttori e
cursori delle impostazioni) sono suoni **CC0 di Kenney** in `audio/sfx/`; i crediti sono in
`audio/CREDITS.txt`. La nota di ogni voce dice quando suona.

- Non ti piace un suono? Spegni `enabled`, oppure cambia `stream`: nessun codice da toccare.
- Si sente solo in gioco (nel Tuning Lab e nell'editor i suoni del gioco non partono): usa **Play**.
- Un effetto nuovo si aggiunge con un dev: serve la riga di codice che lo chiama.

---

## 14. Trofei (gli obiettivi)

**File:** `data/progression/achievements.tres` (aprilo e vedi l'elenco `achievements`; ogni voce è un
*Trofeo*). Il nome e la descrizione sono chiavi di `translations/strings.csv` (`ACHIEVEMENT_<ID>` e
`ACHIEVEMENT_<ID>_DESC`).

| Campo di un Trofeo | Cosa cambia |
| :--- | :--- |
| `icon` | l'icona nella lista; vuota = la nota della categoria (♪ ♫ ♩ ♬) |
| `category` / `order` | in quale gruppo del menu *TROFEI* sta e in che posizione |
| `secret` | **Ghost Track**: nome e descrizione restano nascosti finché non la sblocchi |
| `enabled` | spento = il Trofeo non esiste (non si sblocca, non si vede), senza cancellarlo |
| `condition` | cosa serve: una soglia (`StatAtLeast`), un evento (`EventMatches`), una partita (`MatchEnd`)... |
| `rewards` | cosa regala (riga "Sblocca: ..."): un aspetto delle carte, foil, tema |

- **Gli id non si cambiano mai** (sono salvati sul PC dei giocatori).
- **Il tema** ha tre ruoli: `AchievementToast` (il cartello che appare), `AchievementRow` (riga da fare) e
  `AchievementRowDone` (riga fatta), in `themes/neo-dark.tres` e `neo-light.tres`.
- **Il movimento del cartello** (da dove scende, quanto resta, come svanisce) è `data/juice/progression.tres`;
  nell'editor accendi **Editor Preview** su `AchievementToast` e premi **Show**.
- **Il suono** è la voce `achievement_unlocked` di `data/sfx/default.tres`.
- Le ricompense sono **disattivate**: finché `data/progression/config.tres` ha `enforce_unlocks` spento,
  tutto resta sbloccato come prima.

---

## 15. Tutorial (il musicista che spiega)

**File:** `data/tutorials/catalog.tres` (l'elenco `tutorials`; ogni voce è un tutorial). Ogni tutorial
ha un `guide` (l'id del musicista che lo racconta, solo tra quelli liberi dall'inizio) e delle `pages`.

| Campo di una pagina | Cosa cambia |
| :--- | :--- |
| `title_key` / `body_key` | titolo e una o due righe della nuvoletta (chiavi di `translations/strings.csv`) |
| `pose` | cosa fa il musicista: IDLE fermo, TURN indica, CHEER salta, WIN in ginocchio, SAD abbattuto |
| `spotlight` | il nome unico di un pulsante da illuminare (arriva in una fase successiva) |
| `diorama` | una piccola scena animata sotto la nuvoletta (arriva in una fase successiva) |

- **Gli id non si cambiano mai** (chi spunta "Non mostrare più" li salva sul PC).
- **Il movimento** (da dove entra il musicista, il pop della nuvoletta, la velocità con cui si scrive
  il testo, il pop dei pallini ♪) è `data/juice/tutorial.tres`.
- **Il tema** ha i ruoli `TutorialBubble` (la nuvoletta), `TutorialBubbleTitle`, `TutorialBubbleText`,
  `TutorialGuideName`, `TutorialKicker` e `TutorialPip`, in `themes/neo-dark.tres` e `neo-light.tres`.
- **Anteprima nell'editor:** accendi **Editor Preview** su `TutorialBubble` (e **Say it again**) o su
  `PagePips`; il musicista è un normale `AvatarSticker`. La finestra intera si vede con
  `tools/dev/ui_render.gd` (scatti `TutorialModal` e `TutorialModal_last`).

---

## Cheat sheet

| Voglio cambiare… | Apro… |
| :--- | :--- |
| tutti i file dell'aspetto da un posto solo | `data/look/default.tres` |
| grandezza di carte, slot e finestre | `data/look/layout.tres` |
| velocità / rimbalzi / scosse | `data/juice/default.tres` (o il file del dominio in `data/juice/`) |
| un pattern olografico (in tutto il gioco) | `data/card_foil/<n>_<nome>.tres` |
| reattività fisica del foil | `data/juice/cards/card.tres` → **Foil** |
| un colore | `data/palettes/<tema>.tres` |
| i colori dei giocatori | `data/look/player_colors.tres` (uguali nei due temi) |
| forma di bottoni e pannelli | `themes/<tema>.tres` |
| l'intro | `data/intro/default.tres` |
| qualcosa che ondeggia | il nodo `FloatSway` nella scena |
| lo sfondo: forme e movimento (entrambi i temi) | `assets/materials/bg_mat.tres` |
| lo sfondo: colori | `data/look/background_dark.tres` / `background_light.tres` |
| il feltro verde del tavolo | `assets/materials/table_felt.tres` |
| il mazzo coperto (Classic) | `data/juice/default.tres` → **Table feel → Deck pile** |
| le barrette della cassetta | `data/juice/default.tres` → **HUD → vu_meter** |
| quanto "picchiano" i poteri | `data/juice/default.tres` → **Powers** |
| i puntatori del mouse | `assets/cursors/*.svg` |
| quanto dura il pezzo dei propri MP3 | `data/local_music/default_clip.tres` |
| i colori della barra dello spezzone | `themes/<tema>.tres` → tipo **ClipTimeline** |
| l'aspetto delle carte (gli skin) | `data/card_skins/catalog.tres` e `data/card_looks/*.tres` |
| gli avatar (personaggi, pose, sticker) | `data/avatars/catalog.tres`, `assets/avatars/`, `data/juice/hud/seat.tres` |
| la spunta / croce del verdetto | `themes/<tema>.tres` → tipo **VerdictMark**; posto: look → **Verdict Mark** |
| un effetto sonoro: volume, file, spegnerlo | `data/sfx/default.tres` |
| vedere e provare tutto | `tools/tuning_lab.tscn` |
| aprire un file dell'aspetto senza cercarlo | pannello **Musicster Tuning** (a destra nell'editor) |
| far entrare nei temi un colore cambiato nella palette | pannello **Musicster Tuning** → **Applica le palette ai temi** |

**Hai finito?** Dillo a un dev: lancia i test e fa il commit. Tu non toccare `git`.
