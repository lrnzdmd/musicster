# Musicster — Deck Builder

Strumento da riga di comando per generare automaticamente nuovi mazzi di carte per **Musicster** partendo da un semplice elenco di canzoni in formato testo (`.txt`).

Il generatore interroga le API di Apple iTunes per ricavare in automatico l'**anno originale di pubblicazione**, la copertina e il link diretto all'**anteprima audio di 30 secondi** (.m4a AAC) ad alta qualità, rendendo il mazzo pronto per essere giocato senza bisogno di download locali o estrazioni esterne.

---

## 1. Come preparare l'elenco delle canzoni

Crea un file di testo (es. `canzoni.txt`) o usa il template [`esempio-canzoni.txt`](./esempio-canzoni.txt).

### Sintassi supportata (una canzone per riga):

```text
Artista - Titolo
```
oppure, se desideri forzare manualmente l'anno di uscita (ad esempio per evitare che una rimasterizzazione recente falsi l'anno storico del brano):
```text
Artista - Titolo - Anno
```

### Regole ed esempi:
- **Separatore**: usa il trattino circondato da spazi (` - `).
- **Anno automatico**: se ometti l'anno, lo script utilizzerà la data di rilascio ufficiale fornita dal catalogo Apple.
- **Commenti e righe vuote**: le righe vuote o che iniziano con `#` vengono ignorate.

```text
# Rock Classico
Queen - Bohemian Rhapsody
Toto - Africa - 1982
AC/DC - Back in Black

# Pop Italiano
Vasco Rossi - Albachiara - 1979
883 - Hanno ucciso l'Uomo Ragno
Lucio Battisti - Il mio canto libero
```

---

## 2. Esecuzione dello script

Apri il terminale nella radice del progetto ed esegui il comando:

```powershell
node tools/deck-builder/create-deck.mjs <file_input.txt> [nome_mazzo]
```

### Esempi pratici:

1. **Specificando il nome del mazzo**:
   ```powershell
   node tools/deck-builder/create-deck.mjs tools/deck-builder/esempio-canzoni.txt rock-anni-80
   ```
   Genererà il mazzo con nome file `rock-anni-80.json`.

2. **Senza specificare il nome**:
   ```powershell
   node tools/deck-builder/create-deck.mjs mie-canzoni.txt
   ```
   Il file di output erediterà automaticamente il nome del file di testo: `mie-canzoni.json`.

---

## 3. Cosa fa il generatore durante l'elaborazione

Per ogni brano nell'elenco:
1. **Ricerca intelligente**: esegue una ricerca mirata su iTunes con fallback automatico (rimozione di diciture superflue come *(feat. ...)*, *Remastered*, versioni estese o punteggiatura complessa).
2. **Risoluzione dell'anno**: ricava l'anno solare originale di pubblicazione (a meno che tu non ne abbia specificato uno a mano).
3. **Estrazione audio**: preleva il link statico permanente all'anteprima audio di 30 secondi servito dalle CDN ufficiali di Apple.
4. **Doppio salvataggio automatico**:
   - Salva il file del mazzo in `decks/<nome_mazzo>.json` (tracciabile e modificabile).
   - Lo sincronizza immediatamente in `godot/data/decks/<nome_mazzo>.json`, la cartella da cui il gioco carica i mazzi (`res://data/decks`).

---

## 4. Utilizzo nel gioco

Non è richiesta alcuna ricompilazione: il mazzo viene scritto in `godot/data/decks/`.
1. Avvia il gioco:
   ```powershell
   Godot_v4.7.2-stable_win64.exe --path godot
   ```
2. Clicca su **`CREA STANZA`**.
3. Apri il menu a tendina **Mazzo**: il nuovo mazzo generato sarà già presente nell'elenco, con il conteggio esatto delle carte disponibili.

---

## 5. Suggerimenti utili

- **Esportare playlist da Spotify o YouTube**: se hai già una playlist, puoi utilizzare strumenti web gratuiti (come *Exportify* o *TuneMyMusic*) per esportare i titoli in formato testo/CSV, incollare i brani in un file `.txt` e passarli direttamente a questo script.
- **Risoluzione brani non trovati**: se al termine della generazione lo script segnala brani mancanti (*NOT FOUND*), verifica che non vi siano refusi nell'artista o nel titolo, correggi il file di testo e rilancia lo script.
- **Rate-limiting**: per rispettare i limiti di chiamate per minuto imposti dai server Apple, lo script include un throttling di sicurezza di default. Non interrompere il processo se noti brevi pause tra un brano e l'altro.
