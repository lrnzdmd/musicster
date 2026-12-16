# Guida Utente di Musicster

Benvenuto in **Musicster**! Musicster è un party game musicale competitivo a quiz ispirato a Hitster e tematizzato con l'estetica retrò stile Balatro. Metti alla prova le tue conoscenze musicali ordinando cronologicamente i brani ascoltati lungo la tua timeline.

---

## 1. Come Avviare il Gioco

1. Scarica o apri l'eseguibile di **Godot 4.7** (o la build compilata di Musicster).
2. Seleziona ed esegui la cartella di progetto `godot/` (scena principale: `res://scenes/app/Main.tscn`).
3. Goditi la sequenza introduttiva cinematografica retrò (*Berlusconizard*) oppure premi **SPAZIO** / **INVIO** per saltare direttamente al menu principale.

---

## 2. Modalità di Gioco

### Musicabanda e Musicabanda Hardcore

Seleziona la modalità nel menu della partita o nella sala d'attesa. Si giocano
**3 round**: in ciascuno ogni partecipante ha **30 secondi di ascolto**. In
Musicabanda clicca il brano corretto fra sei carte: guadagni **1 punto**. Un errore
vale **−1 punto** e scarta la canzone. Dopo ogni risposta arriva un nuovo brano,
senza ripristinare il tempo del turno. **SALTA** costa 1 gettone e **3 secondi** del turno
(regolabile, 0–10). Quando il tempo del turno finisce, il brano in corso viene comunque
svelato (**TEMPO SCADUTO!**) prima che tocchi al giocatore successivo.

Il tempo del turno parte solo quando il brano suona davvero per chi è di turno: mentre si
carica, l'orologio dice **CARICAMENTO** e tutto resta fermo (risposte e poteri compresi). Il
brano successivo si carica in anticipo mentre ascolti quello attuale, quindi di solito parte
subito. Se un brano non si carica entro 10 secondi viene sostituito, senza perdere tempo né
gettoni.

In **Hardcore** ascolta senza vedere le carte e premi **INDOVINA** quando sei pronto:
la musica e il timer del turno si fermano e hai **20 secondi** per scrivere artista
e titolo. Uno solo corretto vale **1 punto**, entrambi **3 punti**, nessuno **−1**.
Premi **RISPONDI** oppure attendi la scadenza: il gioco valuta ciò che hai scritto,
scarta il brano e riparte con il tempo d'ascolto rimasto. Puoi regolare la tolleranza
di riconoscimento nelle regole, come nella modalità Classic.

Il primo round tutti partono con **10 gettoni** (massimo 10). Dal secondo round in poi i
gettoni si ricaricano **in base alla classifica**: chi è ultimo torna a 10, chi è primo a 2,
gli altri in mezzo (in quattro: 10, 7, 5, 2). Chi è pari in classifica riceve lo stesso.
Le due cifre si cambiano nelle regole. Vince chi totalizza più punti dopo tutti i round.
I poteri sono di due tipi e si trovano nella barra in basso:

- **DISTURBI**: li lanciano gli avversari contro il giocatore di turno. Tutti sentono
  gli effetti, incluso chi li attiva.
- **AIUTI**: li usa il giocatore di turno su se stesso, accanto al tasto **SALTA**.

**Disturbi**

| Disturbo | Gettoni | Durata | Ricarica | Effetto |
| :--- | :---: | :---: | :---: | :--- |
| **TONALITÀ** | 2 | 2 s | 3 s | la canzone cambia tonalità |
| **RALLENTA** | 4 | 2 s | 5 s | la canzone rallenta |
| **VUVUZELA** | 5 | 5 s | 8 s | una vuvuzela suona forte e abbassa leggermente la musica |
| **NASCONDI TITOLI** | 2 | 2 s | 4 s | nasconde i titoli, anche nei tooltip |
| **NASCONDI ARTISTI** | 2 | 2 s | 4 s | nasconde gli artisti, anche nei tooltip |
| **CRAZY** | 3 | 5 s | 10 s | le carte pulsano |
| **FURTO DI TEMPO** | 3 | istantaneo | 15 s | toglie 5 s al tempo di chi risponde, mai sotto i 3 s |
| **NASTRO INCEPPATO** | 3 | 3 s | 8 s | il brano salta avanti e indietro |
| **MESCOLATA** | 2 | 6 s | 8 s | le carte cambiano posto (il clic vale per la carta che clicchi) |
| **BLACKOUT** | 4 | 4 s | 10 s | l'audio si interrompe a tratti |
| **COPERTINE AL BUIO** | 2 | 6 s | 6 s | le copertine spariscono (resta il vinile) |

La ricarica di un disturbo è condivisa da tutti gli avversari: due giocatori non
possono accumulare lo stesso disturbo.

**Aiuti**

- **PARAORECCHIE** (4 gettoni, durata 8 s, ricarica 15 s): i disturbi audio (Tonalità,
  Rallenta, Vuvuzela, Nastro Inceppato, Blackout) non ti toccano. Chi te li lancia vede
  "PARATO" e spende comunque i gettoni. Non ferma Furto di Tempo.
- **50 E 50** (5 gettoni, ricarica 20 s): toglie metà delle risposte sbagliate
  (arrotondato per difetto). Solo tu lo vedi.
- **INDIZIO DEL DECENNIO** (4 gettoni, ricarica 20 s): ti dice il decennio giusto, solo a te.
- **BIS** (3 gettoni, ricarica 15 s): il brano riparte e guadagni 5 s.
- **RADDOPPIO** (3 gettoni, una volta per turno): la prossima risposta vale doppio, in
  positivo e in negativo. Tutti lo vedono sul tuo badge ("RADDOPPIO!").

I prezzi dei poteri si cambiano da **MODIFICA REGOLE**; durate e ricariche sono fisse.

**Musicabanda Hardcore** non usa i poteri che richiedono carte visibili: **NASCONDI
TITOLI**, **NASCONDI ARTISTI**, **CRAZY**, **MESCOLATA**, **COPERTINE AL BUIO** e **50 E 50**
non ci sono. Durante la scrittura Hardcore i disturbi sono sospesi.

La barra dei poteri mostra **6 carte alla volta**; le frecce **◀ ▶** fanno scorrere le altre.
I poteri si possono combinare, e i disturbi attivi compaiono sotto il banner centrale,
con chi li ha lanciati e i secondi che mancano. Il banner al centro dice sempre di chi è
il turno e cosa fare. Dopo la risposta, un contorno luminoso verde o rosso si espande
intorno alla carta scelta, accompagnato da suono e punti animati. In Hardcore i due campi
si illuminano separatamente in base alla loro correttezza. Il verdetto resta visibile per
un breve istante prima del brano successivo.

### MusicQuiz

Anche MusicQuiz usa contorni luminosi sulle carte, punti animati e suoni di risposta:
la correttezza viene mostrata soltanto quando tutte le risposte sono state raccolte
o il tempo è scaduto. Anteprime e invio delle scelte hanno un piccolo feedback.

Seleziona **MusicQuiz** nel menu della modalità, in una partita **Con Bot** o nella
sala d'attesa multiplayer. Servono almeno due partecipanti, contando anche i bot.
Ogni turno mostra a tutti cinque carte scoperte: il giocatore di turno sceglie un
brano dopo aver ascoltato le anteprime con **▶** sotto ciascuna carta (o cliccando la
carta; **■** interrompe l'anteprima). Per confermare il brano premi **SCEGLI**.
Gli altri lo ascoltano e inviano una sola risposta con **È QUESTA!** o cliccando la
carta. Le risposte restano segrete fino ai risultati, ma i badge mostrano chi ha già
risposto. Ai risultati, sotto ogni carta compare chi l'ha votata.

Hai normalmente **30 secondi** per rispondere. Il punteggio segue la regola del
narratore di *Dixit*: conviene scegliere un brano che **qualcuno** conosce, ma non tutti.

- **Con 3 o più giocatori**:
  - se lo indovina **qualcuno ma non tutti**, chi ha scelto e ogni giocatore che ha
    indovinato prendono **3 punti**; chi ha sbagliato non prende nulla;
  - se lo indovinano **tutti** (troppo facile) o **nessuno** (troppo difficile), chi ha
    scelto prende **0** e ogni giocatore che ha risposto prende **2 punti**. Chi non ha
    risposto non prende nulla.
- **In due** la regola diventa un duello: se l'avversario indovina prende **2 punti**,
  se sbaglia (o non risponde) i **2 punti** vanno a chi ha scelto.
- **Bonus velocità**: una risposta giusta data nella **prima metà del tempo** vale
  **+1 punto**. Il tempo lo misura l'host.

Vince chi raggiunge il traguardo (normalmente **10 punti**); più giocatori possono
raggiungerlo insieme.

Da **REGOLE** puoi cambiare il traguardo, il numero di alternative (2–5), il timer
(5–120 secondi), i due premi (1–10 punti) e il bonus velocità (0 = spento). Se chi deve
scegliere lascia scadere il timer, il gioco sceglie automaticamente. Nei risultati, l'host
o il giocatore di turno può premere **CONTINUA**; altrimenti il gioco prosegue da solo dopo
il conto alla rovescia del banner.

Si risponde solo quando il brano è partito: durante l'attacco della cassetta i pulsanti
di risposta sono spenti. Se tutti i giocatori umani hanno risposto, i bot rispondono entro un
secondo, invece di farvi aspettare (vale anche per Bersaglio, Re della Decade, Prima o Dopo e
Ordina la Mano).

**Da tastiera**: i tasti da **1** a **5** valgono un clic sulla carta corrispondente
(chi sceglie ascolta l'anteprima, chi risponde dà la risposta). Chi sceglie preme **INVIO**
per confermare il brano che sta ascoltando; nei risultati **INVIO** vale **CONTINUA**. I
tasti non fanno nulla mentre scrivi in chat.

#### Gettoni e poteri

In MusicQuiz i gettoni servono ai poteri, come in Musicabanda (vedi sopra per costi,
durate e ricariche):

- Tutti partono con **4 gettoni** (massimo **8**).
- I gettoni seguono i punti: chi prende i 3 punti (qualcuno ha indovinato) guadagna
  **+2 gettoni**, chi prende i 2 punti (tutti o nessuno, o il duello) **+1 gettone**.
- **A fine giro** (quando tutti hanno scelto un brano una volta) ognuno riceve gettoni **in
  base alla classifica**: chi è ultimo ne prende di più (**6**), chi è primo di meno (**2**),
  sempre entro il massimo. Le due cifre si cambiano nelle regole.
- Durante la fase di risposta, chi ha scelto il brano e chi risponde possono lanciare i
  5 nuovi disturbi: **FURTO DI TEMPO**, **NASTRO INCEPPATO**, **MESCOLATA**, **BLACKOUT**
  e **COPERTINE AL BUIO**. Un disturbo colpisce ogni giocatore che sta ancora
  rispondendo, tranne chi lo lancia, e per questo **costa di più quando colpisce di più**:
  il prezzo base fino a 2 bersagli, **+1 gettone** ogni 2 bersagli in più (3–4 bersagli +1,
  5–6 +2, 7 +3). La carta del potere mostra sempre il prezzo di quel momento. Nelle regole,
  "Disturbo: +1 gettone ogni N bersagli in più" cambia il passo (0 = prezzo fisso).
- Chi sta ancora rispondendo può usare su se stesso i 5 aiuti: **PARAORECCHIE**,
  **50 E 50**, **INDIZIO DEL DECENNIO**, **BIS** e **RADDOPPIO**. In MusicQuiz il
  **50 E 50** si può usare una sola volta per partita.
- **FURTO DI TEMPO** e **BIS** agiscono solo sull'orologio del giocatore interessato:
  l'orologio in alto mostra il tuo tempo.
- **RADDOPPIO**: una risposta giusta conta il doppio (bonus velocità compreso); una
  sbagliata (o nessuna risposta) costa i punti di una risposta giusta: **-3**, o **-2** nel
  duello a due.

### Bersaglio

- **Idea**: indovinare l'anno di uscita del brano il più vicino possibile.
- **Giocatori**: da 1 a 8.
- **Come si gioca**: viene riprodotto un brano. Tutti scelgono l'anno con lo slider,
  usando i tasti **-10**, **-1**, **+1** e **+10**, e premono **BLOCCA L'ANNO** entro
  **20 secondi**. Se hai mosso l'anno ma non l'hai bloccato, allo scadere vale l'anno
  che hai scelto; se non l'hai mai toccato, non hai risposto. Le risposte restano segrete
  fino alla rivelazione, che mostra un righello con l'anno giusto e la risposta di ciascuno.
- **Punteggio**: esatto **5 punti**, poi **un punto in meno per ogni anno** di distanza:
  1 anno **4**, 2 anni **3**, 3 anni **2**, 4 anni **1**, da 5 anni in su **0**.
- **Fine partita**: dopo **10 round**. In caso di pareggio vince chi ha la distanza
  totale minore dagli anni giusti. Un round senza risposta conta come la risposta più
  lontana di quel round, più un anno: non rispondere non fa mai vincere un pareggio.
- **Regola "Anni di distanza per punto perso"**: al 100% si perde un punto ogni anno; al
  200% ogni due anni (più generoso, utile con mazzi tutti dello stesso decennio); al 50%
  due punti ogni anno.
- **Brani con l'anno dubbio**: le carte segnate con **!** nel creatore di mazzi (titoli da
  ristampa come "Remastered" o "Live" il cui anno non è stato corretto) non escono in
  Bersaglio, perché qui conta l'anno esatto. Correggi l'anno nel creatore di mazzi e la
  carta torna in gioco. Se il mazzo ne ha troppe, si gioca comunque con tutte.

### Re della Decade

- **Idea**: riconoscere solo il decennio del brano.
- **Giocatori**: da 1 a 8.
- **Come si gioca**: ogni round dà **8 secondi** per scegliere il decennio.
- **Punteggio**: **1 punto** per ogni decennio giusto; a partire dalla terza risposta
  giusta di fila, ogni decennio giusto vale **2 punti**.
- **A cavallo di due decenni**: un brano dei **2 anni** prima o dopo il cambio di decennio
  vale per entrambi. Un brano del 1979 (o del 1978) è giusto sia come anni '70 sia come
  anni '80, e così uno del 1980 o del 1981. Alla rivelazione si illuminano tutti e due.
  Nelle regole puoi portare la tolleranza da 0 (spenta) a 4 anni.
- **Fine partita**: dopo **15 round**. Vince chi ha più punti.

### Prima o Dopo

- **Idea**: capire quale di due brani è uscito prima.
- **Giocatori**: da 1 a 8.
- **Come si gioca**: il brano A viene riprodotto per **10 secondi**, poi parte il brano B.
  Dall'inizio del brano B hai tempo fino a **5 secondi dopo la sua fine** per scegliere
  quale dei due è uscito prima. Non compaiono mai due brani dello stesso anno.
- **Riascolta A**: una volta per round, mentre suona il brano B, puoi premere
  **RIASCOLTA A**: senti di nuovo il brano A (al massimo per la sua durata), poi il brano B
  riparte da capo. Lo senti solo tu e il tempo per rispondere non si ferma.
- **Difficoltà che sale**: le coppie non sono più a caso. Al primo round i due brani sono
  usciti a **3–15 anni** di distanza, all'ultimo a **1–5 anni**; in mezzo la distanza si
  restringe poco a poco. Se il mazzo non ha una coppia giusta, esce quella che ci va più
  vicino. I quattro limiti si cambiano nelle regole.
- **Punteggio**: **2 punti** per risposta giusta; dalla terza risposta giusta di fila
  **3 punti** (x1,5), dalla sesta **4 punti** (x2).
- **Fine partita**: dopo **10 coppie** di brani. Vince chi ha più punti.

### Sopravvivenza

- **Idea**: il Classic in cui si gioca con le vite invece che con i punti.
- **Giocatori**: da 1 a 8. Da soli si gioca finché si hanno vite.
- **Come si gioca**: si gioca il Classic con **3 vite** (numero regolabile nelle regole).
  Piazzare la carta nel posto sbagliato, o non piazzarla in tempo, costa una vita, anche
  se un avversario ti ruba la carta. Chi **ruba** una carta recupera **1 vita** (regolabile,
  0–3, mai oltre le vite iniziali): anche chi è **eliminato** può ancora scommettere e, con
  il furto giusto, rientrare in partita. Il badge mostra le vite al posto delle carte.
  Non c'è SCAMBIA: comprare una carta non salva una vita.
- **Punteggio**: non ci sono punti; conta solo quante vite restano.
- **Fine partita**: vince l'ultimo giocatore in piedi. Se finisce il mazzo, vince chi ha
  più vite e, a parità, la linea del tempo più lunga.

### Timeline Condivisa

- **Idea**: una sola linea del tempo per tutti.
- **Giocatori**: da 2 a 8.
- **Come si gioca**: ognuno, a turno, aggiunge una carta alla stessa linea del tempo. Gli
  altri possono scommettere (1 gettone) sul posto giusto, ma non rubano la carta. Niente
  SCAMBIA: una carta comprata sarebbe un punto comprato.
- **Punteggio**: carta giusta = **1 punto** a chi l'ha giocata; carta sbagliata = la carta
  viene scartata e **1 punto** a ciascuno degli altri giocatori, più **1 punto** a chi aveva
  scommesso sul posto giusto.
- **Fine partita**: quando la linea arriva a **15 carte** (numero regolabile) o quando
  finisce il mazzo.

### Contro il Tempo

- **Idea**: piazzare più carte giuste possibili nel tempo a disposizione.
- **Giocatori**: solo 1 giocatore.
- **Come si gioca**: hai **3 minuti** per piazzare più carte giuste possibile. Ogni errore
  toglie **10 secondi**. La carta successiva arriva subito, senza CONTINUA. Il tempo parte
  quando parte la musica (l'attacco della cassetta non conta) e non si ferma mentre scrivi
  titolo e artista. Niente SCAMBIA: il punteggio sono le carte giuste, non comprate.
- **Punteggio**: il numero di carte giuste piazzate.
- **Fine partita**: allo scadere dei 3 minuti. Il record di ogni mazzo viene salvato e
  mostrato sul podio.

### Scelta del Nemico

- **Idea**: l'avversario sceglie la carta che dovrai piazzare.
- **Giocatori**: da 2 a 8.
- **Come si gioca**: prima del tuo turno, il giocatore dopo di te vede tre carte scoperte
  e ne sceglie una: quella che dovrai piazzare. Può **ascoltare ognuna delle tre carte**
  con il tasto ASCOLTA e ha **45 secondi** (da 10 a 120 nelle regole); allo scadere il gioco
  sceglie a caso. Chi sceglie non può scommettere su quella carta.
- **Punteggio**: chi ha scelto guadagna **1 gettone** se la carta viene piazzata
  sbagliata. Al verdetto il banner mostra gli anni delle carte **scartate**, così tutti vedono
  quanto è stata cattiva la scelta. SALTA fa scegliere di nuovo una carta all'avversario
  (non ne pesca una a caso). Per il resto è il Classic.
- **Fine partita**: come nel Classic.

### A Squadre

- **Idea**: due squadre che giocano a turni, con una linea del tempo per squadra.
- **Giocatori**: 4, 6 o 8 (numero pari). Le squadre si formano a posti alternati: sul
  badge compare "SQ. A" o "SQ. B".
- **Come si gioca**: i turni si alternano tra le squadre. Scommettono solo i giocatori
  della squadra avversaria; una carta rubata va alla squadra di chi la ruba. La chat è
  solo di squadra.
- **Punteggio**: si contano le carte in linea del tempo.
- **Fine partita**: vince la prima squadra a **10 carte**. Se qualcuno esce, i turni
  continuano ad alternarsi tra le squadre; se una squadra resta senza giocatori, la partita
  finisce lì.

### Ordina la Mano

- **Idea**: tutti ordinano la stessa mano nello stesso momento.
- **Giocatori**: da 1 a 8.
- **Come si gioca**: tutti ricevono **le stesse 5 carte coperte**, indicate con le lettere da A a E.
  Può ascoltarle con il tasto nota, poi le mette in ordine dalla più vecchia alla più
  recente, trascinandole una sull'altra oppure con le frecce. Premi **CONFERMA L'ORDINE**
  entro **90 secondi**; allo scadere vale l'ordine com'è. Tutti i brani della mano si
  caricano all'inizio, così riascoltare una carta è immediato.
- **Note sulle carte**: sotto ogni carta c'è un campo **nota...**. Cliccando la carta ci scrivi
  cosa ti ricorda il brano ("Queen?", "lenta", "'80"), e la nota segue la carta quando la
  sposti. La vedi solo tu.
- **Punteggio**: **1 punto** per ogni carta della **serie più lunga già in ordine**, anche
  con buchi in mezzo, e **+2 punti** per la mano perfetta. Così una sola carta fuori posto
  costa un punto, non tutta la mano: l'ordine **B C D E A** (con A la più vecchia) vale
  **4 punti**. Alla rivelazione le carte della serie si illuminano di verde, le altre di
  rosso. Due carte dello stesso anno contano sempre come in ordine.
- **Rivelazione**: sotto le tue carte compare una tabella con l'**ordine giusto** e l'ordine
  scelto da **ogni giocatore**, carta per carta (la lettera è la stessa canzone per tutti),
  con una spunta o una croce: si vede subito chi ha sbagliato cosa. Hai 15 secondi per leggerla.
- **Fine partita**: dopo **3 mani**. Vince chi ha più punti.

### Intro Flash

- **Idea**: riconoscere il brano il prima possibile.
- **Giocatori**: da 1 a 8.
- **Come si gioca**: il brano parte una volta sola e scorre per **30 secondi** (da 15 a 60
  nelle regole), senza ripartire. In qualsiasi momento chiunque può **PRENOTARE** con il
  pulsante o con **SPAZIO**: vince chi ha premuto per primo sul proprio orologio. Il brano
  si ferma, chi prenota ha **10 secondi** per scrivere il titolo **o** l'artista (sono
  tollerati piccoli errori). Sbagliando sei fuori per quel brano e la musica riprende dal
  punto in cui si era fermata, per gli altri.
- **Punteggio**: una risposta giusta vale **4, 3, 2 o 1 punto** a seconda di *quando hai
  prenotato*, non di quando hai finito di scrivere: 4 nei primi 5 secondi, 3 fino a 10, 2 fino
  a 20, 1 fino a 30 (le fasce si adattano se cambi la durata). Le chip sopra la carta
  mostrano in quale fascia sei. Sbagliare nelle prime due fasce costa un punto.
- **Fine partita**: vince chi arriva a **12 punti**; la partita dura al massimo **10 brani**.

### Giocatore Singolo (Single Player & Bot AI)
- Nel menu principale seleziona **GIOCATORE SINGOLO**.
- La lista delle modalità scorre: scorri per vedere tutte le modalità disponibili.
- **Contro il Tempo** è solo per un giocatore: il pulsante **CONTRO I BOT** è disattivato.
  **MusicQuiz**, **Timeline Condivisa** e **Scelta del Nemico** richiedono avversari;
  **A Squadre** richiede un numero pari di giocatori, almeno 4.
- Scegli la tipologia di partita desiderata:
  - **In Solitario**: gioca da solo contro il tempo, posizionando le carte sulla tua timeline per completare la sfida senza avversari.
  - **Con Bot**: sfida da 1 a 7 avversari virtuali pilotati dal computer.
- **Configurazione Bot**:
  - Puoi aggiungere avversari con **+ AGGIUNGI BOT**, modificare il loro nome o rimuoverli.
  - Per ciascun bot puoi selezionare uno dei **4 livelli di difficoltà**:
    - **Facile**: accuratezza base (30–50%), margini di errore cronologico ampi, scommesse conservative.
    - **Medio**: accuratezza equilibrata (50–65%), scommesse moderate, tenta sporadicamente di indovinare titolo/artista.
    - **Difficile**: accuratezza avanzata (65–80%), errori minimi (entro 1 slot), scommette regolarmente per rubare carte.
    - **Esperto**: massima competenza (>80%), grandissima aggressività sulle scommesse e conoscenza brani eccellente.
  - *Filosofia Anti-RNG*: i bot non si affidano a "pura casualità grezza", bensì a un sistema a sacchetto bilanciato (*bag distribution*) ed euristiche di prossimità che simulano fedelmente gli errori umani e i tempi di riflessione/ascolto.
  - In tutte le modalità i bot aspettano prima di agire: Facile 8–12 secondi,
    Medio 7–11, Difficile 6–10, Esperto 5–9. In Hardcore impiegano tempo anche
    per scrivere la risposta, lasciando agli umani spazio per essere più rapidi.
- **Personalizzazione Regole (`⚙ REGOLE`)**:
  - Premi il pulsante **REGOLE** per aprire la schermata di regolazione.
  - Puoi personalizzare: lunghezza della timeline (carte per vincere), gettoni iniziali/massimi, costo del Salta brano, costo dello Scambia carta, carte ancora di partenza, timer di ascolto (15–180 s, 60 s di base) e tolleranza testuale (*Fuzzy Matcher*).

### Multigiocatore Online (Steam)
Con **Steam aperto** il multiplayer è online: niente IP, niente porte da aprire sul router. Steam
trova le stanze e fa passare la connessione dai suoi server, anche se tu o i tuoi amici siete dietro
un router "difficile".

- Nel menu principale seleziona **MULTIPLAYER**.
- **Creare una stanza**: premi **CREA STANZA (HOST)**. Se vuoi che entri solo chi conosci, scrivi una
  **password** nel campo sopra il pulsante (vuota = stanza aperta a tutti). La password resta sul tuo
  computer: nell'elenco degli altri la stanza appare solo come **CON PASSWORD**.
- **Invitare gli amici**: nella sala d'attesa premi **INVITA**. Se il gioco non è stato avviato da
  Steam l'overlay non c'è e il gioco te lo dice: apri la lista amici di Steam, clic destro su un amico
  e scegli **Invita a giocare**. Chi accetta l'invito entra direttamente nella tua sala d'attesa (deve
  avere Musicster già aperto); se la stanza ha una password, gliela chiede.
- **Entrare in una stanza**: l'elenco **STANZE ONLINE** mostra le stanze aperte (host, modalità, mazzo,
  posti). **SOLO AMICI** lascia solo quelle dei tuoi amici Steam, **AGGIORNA** ricarica l'elenco (si
  aggiorna anche da solo). Premi **ENTRA**; per una stanza **CON PASSWORD** ti viene chiesta.
- **Entrare con il codice**: ogni stanza ha un **codice** di 4 caratteri (lo vedi nel badge della
  sala d'attesa, anche come ospite). Scrivilo nel campo **CODICE** sotto l'elenco e premi **ENTRA**.
- Le stanze con una partita in corso non compaiono: si può entrare solo dalla sala d'attesa.

**Nella sala d'attesa l'Host può espellere un giocatore** con la **X** accanto al suo nome: chi viene
espulso non può rientrare finché la stanza resta aperta.

### Multigiocatore Locale (LAN) & Connessione Diretta
- Con Steam aperto, la rete locale è la sezione **RETE LOCALE** della finestra MULTIPLAYER e la stanza
  si crea con **CREA IN RETE LOCALE**. Senza Steam il gioco funziona solo così, e lo dice: **CREA
  STANZA (HOST)** crea una stanza in rete locale.
- Musicster dispone dell'**Auto-Discovery LAN**: le stanze create sulla stessa rete appaiono
  automaticamente nell'elenco (basta cliccare **ENTRA**).
- È sempre possibile aprire **CONNESSIONE MANUALE**, inserire l'IP locale dell'host e il codice
  stanza e cliccare **CONNETTI**.

> **Nota avanzata: giocare fuori casa senza Steam.** Senza Steam, la stanza in rete locale prova ad
> **inoltrare da solo la porta UDP 7777 sul router** (UPnP) e il badge mostra l'indirizzo pubblico da
> passare agli amici (**STANZA: K4TP · 203.0.113.5:7777**). Se non ci riesce il badge lo dice, e serve
> un **port forwarding UDP 7777** verso l'IP locale dell'host; non funziona dietro *doppio NAT* o
> *CGNAT*. Con Steam aperto il gioco non tocca mai il router: per giocare fuori casa usa le stanze
> online.

Il **codice stanza** è obbligatorio per entrare in una stanza in rete locale: chi conosce l'indirizzo
ma non il codice viene scollegato. Gli amici sulla stessa rete non devono digitarlo, perché arriva da
solo con l'auto-discovery.

### Se non riesci a entrare
La finestra MULTIPLAYER (o un messaggio, se entravi da un invito) ti dice sempre il motivo:

| Messaggio | Cosa fare |
| :--- | :--- |
| Steam non è attivo | Apri Steam, accedi e riapri il gioco. Senza Steam restano rete locale e IP. |
| La stanza è piena | Gli 8 posti sono occupati. |
| La partita è già iniziata | Aspetta che l'Host torni in sala d'attesa e riprova. |
| La stanza non esiste più | L'Host l'ha chiusa: aggiorna l'elenco. |
| Password errata | Chiedi la password all'Host. |
| Nessuna stanza aperta con questo codice | Controlla il codice; premi AGGIORNA se la stanza è appena nata. |
| Versione del gioco diversa | Aggiornate entrambi alla stessa versione (la vedi in basso nella schermata iniziale). |
| L'host ti ha rimosso dalla stanza | Sei stato espulso: non puoi rientrare finché la stanza resta aperta. |
| La stanza non ha risposto in tempo | Riprova; se si ripete, l'Host riapra la stanza. |

Se l'Host chiude la stanza mentre sei in sala d'attesa, torni al menu con il messaggio **CONNESSIONE
PERSA**.

---

## 3. Sala d'Attesa (Waiting Room)

Nella sala d'attesa puoi:
- Visualizzare i giocatori connessi al tavolo (fino a 8 giocatori complessivi).
- **Aggiungere Bot**: l'Host può premere **`+ AGGIUNGI BOT`** per riempire i posti liberi con avversari virtuali, personalizzandone la difficoltà e sincronizzandoli con tutti i partecipanti.
- Selezionare il mazzo musicale desiderato (*Megamix*, *Italian Hits*, *Rock Classics*, ecc.).
- Personalizzare le regole della partita tramite il pulsante **`⚙ REGOLE`** (le regole impostate dall'Host si sincronizzano automaticamente sui dispositivi dei partecipanti).
- Segnalare il tuo stato con il pulsante **PRONTO** (i bot risultano sempre pronti di default).
- L'Host potrà cliccare **INIZIA PARTITA ▶** non appena tutti i partecipanti sono pronti.
- Con Steam: **INVITA** apre l'invito agli amici Steam, e l'Host può **espellere** un giocatore con la
  **X** accanto al suo nome (vedi [Multigiocatore Online](#multigiocatore-online-steam)).

---

## 4. Regole del Gioco

1. **La Carta Ancora Iniziale**: Ogni giocatore comincia con 1 carta scoperta posizionata sulla propria timeline.
2. **Il Turno d'Ascolto**:
   - **L'annuncio del turno** (in tutte le modalità): quando tocca a te compare il banner grande **TOCCA A TE!** con il tavolo scurito, il tempo per leggerlo e un count-in di tre note. Quando tocca a un altro vedi un banner più piccolo, **TURNO DI ...**, che alla partenza vola sul posto di quel giocatore: il suo posto resta evidenziato per tutto il turno.
   - **Il tempo parte con la musica**: durante l'annuncio l'orologio resta pieno e scrive **PRONTI**, mentre il brano si carica per tutti. Tempo e musica partono insieme, nello stesso istante su ogni schermo, e nessuno perde secondi se la rete è lenta. Se hai fretta, un clic (o un tasto) quando tocca a te fa partire subito.
   - A ogni turno, la cassetta riproduce in loop l'anteprima audio di un brano misterioso: il giocatore di turno ha **60 secondi** (l'host può cambiarli fra 15 e 180 da **REGOLE**, riga *Timer di ascolto*).
   - Nessun titolo o anno viene mostrato a schermo per evitare spoiler.
   - Il giocatore di turno deve posizionare la carta misteriosa lungo la propria timeline: prima, in mezzo o dopo le carte già presenti, in ordine cronologico d'uscita.
   - È possibile posizionare la carta cliccando direttamente su uno dei pulsanti slot `[ + ]` disponibili lungo la timeline.
   - **Cambio Posizionamento**: finché non rivela, il giocatore attivo può cliccare su un qualsiasi altro slot per spostarvi la carta.
   - **Riprendere la Carta**: premendo **RIPRENDI CARTA** (o facendo clic destro sulla carta piazzata) la carta torna sul palco. Il tempo continua a scorrere.
   - **Indovina il Brano**: disponibile in qualunque momento prima della rivelazione, anche con la carta già posizionata. Mentre scrivi titolo e artista il tempo e la musica si fermano per tutti: hai tutto il tempo che vuoi.
   - Se il tempo scade con la carta posizionata, la posizione diventa definitiva e si passa alla fase scommesse; se scade senza carta, il brano viene scartato (*TEMPO SCADUTO*).
3. **Fase Scommesse (Rubare le Carte)**:
   - Il giocatore attivo preme **RIVELA LA CARTA** (o clicca sulla carta piazzata): la posizione diventa **definitiva** e si aprono **10 secondi di fase scommesse**.
   - Gli avversari con gettoni disponibili possono spendere 1 gettone per scommettere su uno slot differente in cui ritengono che la carta appartenga davvero.
   - **Spostare la Scommessa**: chi ha piazzato una scommessa può cliccare un altro slot libero per spostarla, senza costi e senza perdere la precedenza.
   - **Ritiro Scommessa**: finché non hai confermato, puoi ritirare la tua scommessa con il pulsante **RITIRA SCOMMESSA (+1 🪙)**, recuperando il gettone.
   - **Conferma Scommessa**: quando sei soddisfatto dello slot scelto, premi **CONFERMA SCOMMESSA** per bloccare la tua puntata.
   - **Non Scommetto**: chi ha gettoni ma non vuole scommettere preme **NON SCOMMETTO**.
   - **Fine anticipata**: appena tutti gli avversari hanno confermato la scommessa, detto che non scommettono, sono senza gettoni, oppure quando tutti gli slot disponibili per scommettere sono occupati da scommesse confermate, la fase si chiude senza aspettare i 10 secondi. Se nessuno può scommettere, o se giochi da solo, la fase scommesse non c'è proprio e si passa subito al verdetto.
   - **Il registro "SCOMMESSE"**: a sinistra del tavolo compare la lista delle puntate, nell'ordine in cui ruberebbero (la prima in alto), con il gettone colorato e il numero di chi ha puntato, dove ("tra il 1972 e il 1983") e se è ancora spostabile o confermata; sotto, chi passa, chi è senza gettoni e chi ci sta pensando. Anche una puntata fatta con l'ultimo gettone resta spostabile finché non la confermi. Al verdetto la puntata che ruba si accende (**HA RUBATO!**), le altre dicono **MANCATA** o **GIUSTA, MA DOPO**.
   - **Rivelazione e Furto**: allo scadere dei 10 secondi (o prima, vedi sopra) la carta viene scoperta. Se il piazzamento è errato, il primo avversario che ha scommesso sullo slot corretto **ruba la carta**, la quale viene inserita automaticamente nella sua timeline in perfetto ordine cronologico!
4. **Economia dei Gettoni**:
   - Inizi la partita con **2 gettoni** (fino a un massimo di 5).
   - **INDOVINA BRANO (+1)**: Prova a digitare il titolo e l'artista del brano in riproduzione; se indovini, guadagni +1 gettone bonus! Quando invii compare per un attimo «RISPOSTA INVIATA» sul tuo posto; all'apertura del verdetto un secondo annuncio, sul posto di chi ha risposto e visibile a tutti, dice l'esito (titolo e artista giusti, solo uno dei due, sbagliata) e mostra cosa avevi scritto.
   - **SALTA (1 GETTONE)**: Salta la canzone attuale e pescane una nuova.
   - **SCAMBIA (3 GETTONI)**: Piazza automaticamente la carta nella posizione corretta saltando il turno successivo (non utilizzabile per acquistare la 10ª carta vincente).
5. **Condizione di Vittoria**:
   - Il primo giocatore che accumula **10 carte ordinate correttamente** nella propria timeline vince la partita e sale sul podio dei vincitori!

### Il podio: com'è andata (tutti i modi)

- **Brani della partita**: accanto alla classifica c'è l'elenco dei brani usciti in partita, nell'ordine in cui
  sono stati svelati, con copertina, anno, titolo e artista. Per ognuno c'è chi l'ha indovinato (o «Rubata da…»
  se un avversario l'ha rubata, «nominata da…» se qualcuno ha detto titolo e artista, «Nessuno» se nessuno l'ha
  presa) e un dischetto con **spunta** (qualcuno l'ha presa) o **croce** (nessuno). Ci sono solo carte già
  svelate: niente spoiler. È il momento per scoprire i brani che non conoscevi.
- **Le menzioni**: sotto al vincitore, una o due righe divertenti prese dalla partita: **più furti**, **serie più
  lunga** (almeno 3 giuste di fila), **più brani nominati**, **più veloce** (Intro Flash: chi ha indovinato
  ascoltando meno). Compaiono solo quando la partita le ha davvero.
- **GIOCA ANCORA** rifà la partita subito, con gli stessi giocatori e le stesse regole (lo preme l'host; gli
  altri vedono «IN ATTESA DELL'HOST»). **ESCI AL MENU** torna alla lobby.
- **Verdetto anche per chi non distingue i colori**: in tutti i modi, quando una carta è giusta o sbagliata,
  oltre al colore del banner compare una **spunta** o una **croce**.

---

## 5. Controlli & Scorciatoie

- **Mouse**: Clic per interagire con pulsanti, carte e slot; Drag & Drop per trascinare la carta misteriosa.
- **Rotellina / Trascina Mouse**: Scorrimento orizzontale della timeline delle carte.
- **Tastiera**: 
  - Frecce / Tab per navigare i menu; Spazio o Invio per confermare.
  - Tasto **ESC**: Chiude i modal aperti o apre la schermata di conferma per mettere in pausa e uscire dal gioco.

---

## 6. Collezione, Creatore di Mazzi & Libreria Canzoni

### La collezione
Dalla schermata **MAZZI** vedi tutti i tuoi mazzi come tessere (copertine, numero di carte, giocatori, decadi).
Selezionane uno per vederne il dettaglio, poi:

- **SCEGLI MAZZO**: è il mazzo della prossima partita (porta il badge **ATTIVO**).
- **MODIFICA**: lo apre nel creatore. **VISUALIZZA CARTE**: lo sfogli carta per carta.
- **DUPLICA**: ne crea una copia, «Nome (copia)», da modificare senza toccare l'originale.
- **ESPORTA**: copia il mazzo negli appunti. Incollalo in una chat: chi lo riceve copia tutto il testo e preme
  **IMPORTA** nella sua collezione, e il mazzo compare come mazzo nuovo.
- **ELIMINA**: chiede conferma prima di cancellare il mazzo (i brani restano nella libreria).
- **+ NUOVO MAZZO**: apre il creatore su un mazzo vuoto.

### Il creatore di mazzi
A sinistra scegli i brani, a destra c'è il mazzo che stai costruendo.

- **LIBRERIA GLOBALE**: tutti i brani che hai già raccolto. Filtra per titolo/artista e per decade
  (`TUTTE`, `'50` … `'20`), ascolta l'anteprima con `▶`, aggiungi con **+ AGGIUNGI** o tutti insieme con
  **+ AGGIUNGI TUTTI (n)**. Passando su una riga compare una **×** per togliere quel brano dalla libreria (chiede
  conferma; i mazzi che lo contengono lo conservano).
- **I MIEI FILE**: importa i tuoi MP3. Come funziona è spiegato più sotto, in [I tuoi MP3](#i-tuoi-mp3).
- **CERCA**: cerca su Apple Music un brano o un artista (scrivi il nome esatto dell'artista per avere tutto il suo
  catalogo). Accetta anche un **link Apple Music** (artista, album o brano) o un **id numerico**. Se non trovi
  quello che cercavi, il pulsante **«Non hai trovato quello che cercavi?»** prova a riconoscere l'artista sul web.
  Un brano aggiunto da qui entra anche nella libreria.
- **INCOLLA TESTO**: incolla un elenco, una riga per brano:
  ```text
  Artista - Titolo
  Artista - Titolo - Anno
  ```
  I nomi col trattino (Jay-Z, a-ha) vanno bene: conta il trattino con gli spazi intorno. Alla fine le righe non
  trovate restano nella casella (premi di nuovo il pulsante per riprovarle) e sono elencate con un pulsante
  **CERCA** che le cerca a mano.

Il pannello del mazzo:

- **INDIETRO / AVANTI** annullano e ripristinano l'ultima modifica (anche con **Ctrl+Z** / **Ctrl+Y**): aggiunte,
  rimozioni, svuotamenti, mazzi casuali, anni corretti.
- La barra di giocabilità dice per quanti giocatori basta il mazzo; l'istogramma mostra le decadi.
- **Cerca nel mazzo** e il menu d'ordine (inserimento, anno, artista, titolo) aiutano a ritrovare una carta;
  l'ordine salvato resta quello d'inserimento.
- **Correggere l'anno**: clicca sull'anno di una carta del mazzo. iTunes a volte indica l'anno di una ristampa o di
  una raccolta (succede spesso con i titoli «Live» o «Remastered», segnati con un **!**): imposta l'anno di uscita
  originale e conferma. L'anno corretto diventa verde e viene salvato anche nella libreria. Per i tuoi MP3
  vale un'altra regola: vedi [I tuoi MP3](#i-tuoi-mp3).
- **CASUALE…**: genera un mazzo bilanciato tra le decadi. Scegli quante carte (25–300), da quali decadi e se
  **sostituire** il mazzo o **aggiungere** al mazzo.
- **DA UN MAZZO ▼**: aggiunge tutti i brani di un altro tuo mazzo.
- **VERIFICA AUDIO**: controlla che ogni anteprima funzioni ancora. Quelle scadute vengono cercate di nuovo e
  aggiornate; quelle introvabili sono segnate con un **!**.
- **SVUOTA MAZZO** chiede conferma (e si può annullare con INDIETRO).
- Uscire con modifiche non salvate (× in alto, **ANNULLA** o **ESC**) chiede conferma.

**Avvisi di bilanciamento (consigli, mai blocchi):** un **!** ambra accanto a un brano dice che il mazzo ha già 3 o
più canzoni dello stesso anno, che la sua decade supera il 40% del mazzo (con almeno 10 carte), o che è una
ristampa da controllare. Passandoci sopra leggi il motivo; puoi aggiungere comunque.

**Difficoltà delle carte:** il gioco ricorda, su questo computer, quante volte ogni brano è uscito in partita e
quante volte è stato indovinato (contano le risposte delle persone, non dei bot). Dopo qualche risposta, accanto
al brano compaiono da **♪** (facile) a **♪♪♪** (difficile); passandoci sopra leggi «indovinata 3 volte su 10».
Se un brano è uscito almeno **5 volte** ed è stato indovinato meno del **20%** delle volte, il **!** ambra ti
avvisa che è **troppo difficile**: pochi lo conoscono, valuta se tenerlo. È solo un consiglio.

### I tuoi MP3
Puoi giocare con la tua musica: i brani che importi diventano carte come le altre.

**Importare.** Nella scheda **I MIEI FILE** premi **SCEGLI CARTELLA** e indica una cartella con i tuoi MP3
(vanno bene anche le sottocartelle). Per ora il gioco legge solo gli **MP3**.
- Titolo, artista, anno e copertina vengono dai tag del file. Un file senza tag prende artista e titolo dal
  nome (`Artista - Titolo.mp3`); se il nome non ha il trattino, l'artista è la cartella in cui si trova.
- I brani trovati compaiono nell'elenco: aggiungili uno per uno o tutti insieme. Entrano anche nella libreria
  globale.
- Se lo stesso brano c'era già da Apple Music, **vince il tuo file**, anche nel mazzo aperto.

**L'anno.** Finita la lettura, il gioco controlla l'anno di ogni brano su **MusicBrainz**, un archivio libero di
musica. Spesso il tag di un MP3 dice l'anno della raccolta o della ristampa; MusicBrainz conosce quello della
prima uscita.
- Va un brano al secondo: per una cartella grande ci vuole qualche minuto, ma puoi già usare i brani nel
  frattempo. Puoi anche interrompere il controllo.
- Gli anni trovati vengono ricordati, quindi rileggere la stessa cartella è immediato.
- Senza connessione restano gli anni scritti nei file.
- **La copertina.** Se un MP3 non ha la copertina dentro il file, il gioco la cerca durante lo stesso controllo
  nel **Cover Art Archive** (l'archivio di copertine di MusicBrainz) e prende quella dell'album originale. La
  copertina del file, se c'è, vince sempre. Senza connessione, o se l'archivio non ce l'ha, resta il disegno
  vuoto.

**Brani riconosciuti e brani da descrivere.**
- **Un brano che MusicBrainz riconosce non si può modificare**: titolo, artista e anno restano quelli trovati.
- Un brano che MusicBrainz non conosce (un vocale, una demo, un pezzo che l'archivio non ha) lo descrivi tu.
  Clicca il suo anno (in libreria, in I MIEI FILE o nel mazzo) e scrivi titolo, artista e anno. Un brano senza
  anno ha un avviso **!** che ti ricorda di farlo.
- La tua descrizione resta anche se rileggi la cartella.

**Il pezzo che suona.** In partita non suona tutto il brano, ma uno spezzone di 30 secondi preso attorno a metà
brano, ogni volta un po' spostato. Per sceglierlo tu:
1. nel mazzo, accanto all'anno del brano, clicca il chip **AUTO**;
2. trascina il riquadro sulla barra del brano (o usa le frecce **←** e **→**, un secondo alla volta); la zona
   più chiara ai lati è quanto può spostarsi a caso;
3. premi **ASCOLTA** per sentirlo, poi **CONFERMA**.

Il chip mostra il punto scelto (per esempio `1:45`); **AUTOMATICO** torna alla scelta del gioco. Si annulla con
INDIETRO e, quando salvi, vale anche nella libreria.

**In partita.** I file servono **solo a chi ospita la partita**. Agli altri giocatori arriva lo spezzone, via
rete, sulla stessa connessione della partita (nessuna porta in più da aprire). Lo spezzone non contiene titolo,
artista, nome del file né tag: niente spoiler, e la copertina arriva solo quando la carta viene rivelata.

**Se qualcosa non va:**
- **«File non trovato»** su una carta: hai spostato o rinominato il file. Quelle carte non contano per la
  giocabilità; rileggi la nuova cartella con **SCEGLI CARTELLA** e tornano a posto. In partita, un brano il cui
  file manca viene saltato.
- **Un brano descritto torna con i vecchi dati**: la descrizione è legata al percorso del file; se lo sposti in
  un'altra cartella va descritto di nuovo.
- **L'anno non cambia dopo il controllo**: MusicBrainz non ha trovato il brano, oppure non c'era connessione.
  Nel primo caso descrivilo tu; nel secondo rileggi la cartella quando sei di nuovo in rete.
- **Un file non compare nell'elenco**: non è un MP3, oppure è rovinato. Il gioco dice quanti file non è
  riuscito a leggere.

### Il visualizzatore
Cerca per titolo, artista o anno, filtra per decade (ogni chip dice quante carte ha; le decadi vuote sono spente),
scorri con le frecce **↑ ↓** e ascolta con **Spazio** o **Invio**. Sotto la carta trovi le statistiche del mazzo:
anni, artisti, l'artista più presente e le carte senza audio.

**Carte foil.** Sotto l'anteprima c'è **FOIL ◀ … ▶**: con le frecce (o i tasti **← →**) scegli il pattern
olografico della carta, da **Nessuno** a uno dei pattern disponibili (Arcobaleno, Galassia, Prisma segreto…),
e l'anteprima lo mostra subito. Puoi rendere foil fino a **10 carte per mazzo** (il contatore dice quante ne
hai): arrivato a 10, per una nuova toglila prima da un'altra. Nell'elenco le carte foil hanno l'etichetta
dorata **FOIL**. La scelta è tua, non del mazzo: resta anche se il mazzo viene ricostruito, e in partita
vale quella di chi ospita, cioè tutti al tavolo vedono brillare le carte dell'host quando vengono svelate.
In futuro i pattern e qualche carta foil in più si sbloccheranno giocando.

### Regole di giocabilità
- Ogni partita richiede **almeno 25 carte per giocatore**: sotto le 25 carte il mazzo è **IN COSTRUZIONE** e non
  si può scegliere. 25 carte bastano per giocare da soli, 50 per 2 giocatori, 200 per il tavolo pieno da 8.
- Non c'è un limite massimo di carte.

### Dove finiscono i mazzi
I mazzi e la libreria stanno nella cartella **`decks`** dei dati del gioco,
`%APPDATA%\Godot\app_userdata\Musicster\decks` (un file per mazzo più `library.json`), e sono subito
disponibili nella collezione, nel Giocatore Singolo e nelle sale d'attesa multigiocatore. Restano lì anche se
disinstalli o aggiorni il gioco. Un mazzo nuovo non sovrascrive mai un mazzo esistente con lo stesso nome.

Le versioni fino alla 0.4 tenevano i mazzi nella cartella `decks` accanto al gioco: al primo avvio di una
versione nuova vengono copiati da soli nella cartella nuova (la vecchia resta dov'era, puoi cancellarla tu).

---

## 6b. Trofei (obiettivi)

Il pulsante **TROFEI** in basso a destra nel menu apre l'elenco degli obiettivi: ogni carta giusta, furto,
partita vinta o stanza aperta fa avanzare una barra, e quando la completi appare un cartello **TROFEO
SBLOCCATO** in alto a destra. Alla fine della partita il podio elenca quelle sbloccate. Alcune sono
**Ghost Track**: restano nascoste finché non le trovi. I progressi sono solo tuoi, restano su questo PC
(`progression.json`) e valgono anche nelle partite contro i bot. Per ora i Trofei non cambiano nulla nel
gioco: i premi (aspetti delle carte, foil, temi) arriveranno in un aggiornamento.

---

## 7. Impostazioni & Lingua

Apri **`IMPOSTAZIONI`** dal menu principale o dalla sala d'attesa per modificare:

- **Volume Musica** (0–100%): livello della traccia musicale in riproduzione.
  Nella **sala d'attesa** suona una musica di sottofondo (jazz o elettronica, scelta a caso da chi crea la
  stanza: per tutti è la stessa): segue questo volume ma resta circa 6 dB più bassa di quella del menu.
- **Volume Effetti (SFX)** (0–100%): livello dei suoni d'interfaccia (click, flip carte, vuvuzela, ecc.).
- **Normalizza volume** (attivo di base): ogni brano, anteprima iTunes o tuo MP3, suona più o meno
  allo stesso livello, così una canzone registrata piano non sparisce dopo una molto forte. La
  correzione va da −12 a +6 dB e si somma al tuo volume musica; i disturbi audio di Musicabanda
  (vuvuzela compresa) funzionano come prima. Spento, ogni brano suona al suo livello originale.
- **Schermo Intero**: attiva/disattiva la modalità fullscreen.
- **Tema Interfaccia**: scegli tra **Neo Dark** (predefinito, stile Neo Punk scuro) e **Neo Light** (variante chiara su carta crema).
- **Aspetto Carte**: lo stile delle tue carte, indipendente dal tema: **Neo Punk** (predefinito) o **Vintage** (busta anni '70 invecchiata). In partita online gli altri vedono la tua timeline con il tuo stile, e tu vedi la loro con il loro. Se lo cambi a partita in corso, le carte cambiano subito, anche sugli schermi degli altri.
- **Lingua**: **Italiano** (predefinito), **English** o **Español** (castigliano). La scelta persiste tra i riavvii e cambia anche lo store iTunes usato per la ricerca brani (Italia per italiano, USA per inglese, Spagna per spagnolo).
- **CRT Effect**: attiva/disattiva l'effetto scanline/retrò sui bordi schermo.
- **Nome Giocatore**: il tuo nome visualizzato in partita e in lobby (predefinito: `Dr. GanjaWeed`).
- **Tutorial e Suggerimenti**: attiva/disattiva i tutorial guidati raccontati dagli avatar musicali. Con il tasto **Rivedi i tutorial** puoi resettare lo stato visto e rivederli tutti alla prima apertura. Durante una partita puoi sempre cliccare **COME SI GIOCA** nel menu di pausa o nelle regole per riaprire la guida della modalità attiva. Completare tutti i 25 tutorial sblocca il trofeo **Studente Modello**!

Premi **`SALVA ED ESCI`** per confermare le modifiche, oppure **`ANNULLA`** per ripristinare i valori precedenti. Il tasto **ESC** chiude il modal e annulla le modifiche non salvate.

---
