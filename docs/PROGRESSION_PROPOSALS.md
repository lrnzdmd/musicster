# Progression proposals — unlockables, achievements and wild modes

Written 2026-10-18 · Status: **brainstorm, nothing implemented.** Nothing here is decided; the
owner picks what moves on to a plan.

This document collects 214 small proposals that make players come back (achievements,
collection, cosmetics, career, social, daily loops, juice, stats, decks, local music, powers) and
40 out-of-the-box game modes. Every number is a starting point to tune by playing. Names in
*italics* are UI strings and stay Italian in the game.

It has two rounds: §1-2 are the first brainstorm (114 proposals + 20 modes), §3-4 the second
(100 proposals + 20 modes). §5 says what data the wild modes need, §6 a suggested order, §7 the
open questions.

---

## 0. What every proposal must respect

From `AGENTS.md` and `docs/ARCHITECTURE.md`, not negotiable:

- **The host decides.** Anything that changes a match (scores, tokens, powers) is decided in the
  host's `_server_*` methods. Progression is the exception: it is personal, so each peer counts
  its own achievements and stats from events it already receives **after the verdict**. No new
  hidden information goes on the wire.
- **No spoilers, no hints.** A cosmetic or juice effect never reveals title, artist or year
  before the reveal (no slot that glows "right" on hover, no sound pitched by the year before the
  verdict).
- **Multiplayer unlocks are cosmetic only.** A level-50 player and a newcomer play the same
  rules. Gameplay unlocks (jokers, pedals, jolly) live only in single-player modes.
- **No paid loot boxes.** Crates and packs are earned by playing, never bought.
- **Patterns already in place.** Persistence follows `SettingsManager` (a new `ProfileManager`
  autoload writing `user://profile.json`); achievement and pack definitions are `.tres`
  resources in `data/` so an artist adds one without code; every animation number goes in
  `JuiceProfile`; every look in both themes; every string in `translations/strings.csv`; rows
  are scenes in `scenes/ui/components/`.
- **Musical pips, no emojis.** Shareable grids, reactions and badges use ♪ ♫ ♩ ♬ and theme
  icons, never emojis or playing-card suits.

---

## 1. First round — 114 proposals

### A. Achievements, 20

The secret achievements are *Ghost Track* and stay hidden until
unlocked, like the hidden song at the end of a CD.

1. *Prima Puntina* — place your first card.
2. *Lato B* — win after being 5 cards behind.
3. *Sincope* — place in the last second of the 30 s timer.
4. *Gemelli* — a correct placement thanks to the same-year rule.
5. *Rapina Perfetta* — 3 steals in one match.
6. *Archeologo* — a correct pre-1960 placement.
7. *Nativo Digitale* — 5 correct post-2015 cards in one match.
8. *Orecchio Assoluto* — 10 correct placements in a row.
9. *Sold Out* — reach the 5-token cap.
10. *Tutto in Nero* — win without spending a single token.
11. *Spendaccione* — spend 10 tokens in one match.
12. *Cappotto* — win while every opponent still holds only the anchor card.
13. *Ladro Gentiluomo* — steal from the player who just stole from you.
14. *Fuori Tempo Massimo* (ghost track) — three *TEMPO SCADUTO* in one match.
15. *Disco Rotto* (ghost track) — wrong three times in a row on the same decade.
16. *Giro del Mondo* — win in every mode.
17. *Decennio Pieno* — ten consecutive years in one timeline.
18. *Maratona* — three hours of play in one evening.
19. *DJ di Casa* — host 25 matches.
20. *Effetto Farfalla* — win with a steal on the tenth card.

### B. Collection, 10

21. *La Discoteca* — every correctly placed card enters your personal collection.
22. *Muro dei Dischi* — a cover mosaic in the lobby that fills up over time (`ArtCache` has the
    covers).
23. Editions — *Oro*, *Platino*, *Diamante* by how many times you placed the card right.
24. *Bootleg* — a very rare variant with a glitch shader.
25. *Prima Stampa* — the first player in the LAN to place a track gets the numbered copy #001.
26. *Album Completo* — all cards of an artist unlock an animated cover.
27. Decade shelves with a completion percentage.
28. *Carta Firmata* — after 25 hits on one card a procedural signature appears.
29. *Momenti* — save a mini replay of your best play.
30. LAN trades — swap duplicate editions with friends.

### C. Cosmetics, 12

31. Cassettes type I (*Ferro*), II (*Cromo*), IV (*Metal*) for the `CassettePlayer`.
32. Hand-written cassette labels with your name.
33. Card backs — punk fanzine, xerox photocopy, velvet. *(2026-10-18: the plumbing exists. Card skins are a
    catalogue independent of the theme (`data/card_skins/catalog.tres`, `CardSkins`): Neo Punk and Vintage, picked
    in Settings and shown to the other players on your timeline. Locking and unlock conditions are still to do.)*
34. Table cloths for `TableBackground` — '70s disco carpet, rehearsal-room linoleum.
35. Alternative pip sets — gothic, 8-bit pixel, chalk on blackboard.
36. Coloured or transparent reels.
37. Placement sound packs — vinyl scratch, tape, synth.
38. Victory animations — a rain of plectrums, magnetic-tape confetti.
39. Frames for the `PlayerSeat`.
40. Era themes (VHS, Game Boy, Neon Miami) as future unlockable themes.
41. Token skins — plectrums, jukebox coins, the SIP telephone *gettone*.
42. A turntable-needle cursor.

### D. Career, 10

43. *Carriera* — *Busker*, *Garage*, *Locale*, *Tour*, *Stadio*, *Hall of Fame*.
44. *Fan* as experience points.
45. *Reunion Tour* — a prestige reset that puts a star by your name.
46. Decade specialisations, e.g. *Maestro dei '70*.
47. *Contratto Discografico* — weekly goals from a fictional record label.
48. *Pausa Caffè* — more fans in the first match of the day.
49. Mode mastery — five stars per mode.
50. A cosmetic unlock tree; you choose which branch.
51. *Tessera del Fan Club* — a card that fills with stamps.
52. Personal Hall of Fame — the five tracks that won you the most matches.

### E. Social and LAN flex, 12

53. Titles on the seat, visible to opponents (*IL LADRO*, *ARCHEOLOGO*).
54. *Nemesi* — head-to-head record against every opponent.
55. A *RIVINCITA* button at the end of the match.
56. *Dedica* — dedicate a card to a friend; if it comes out and they place it right, both earn
    fans.
57. Quick reactions during the challenge phase — applause or whistle, as icons.
58. *Classifica della Casa* — the host keeps the evening's leaderboard.
59. *MVP della serata* — a final podium over the whole session.
60. Spectator predictions.
61. Spectator mode with a free view of the timelines.
62. *Il Vanto* — your own one-liner shown when you steal from someone.
63. *Duetto* — pair achievements in *A Squadre*.
64. Group portrait — a final "photo" with everyone's seats and the covers they won.

### F. Daily loops, 10

65. *Il 45 Giri del Giorno* — a deck seeded by the date, the same for everyone, no server.
66. A shareable grid made of pips (♪ right, ♬ steal, ♩ wrong), pasted into any chat.
67. *Rotazione Pesante* — a streak of days played, with a spare record that saves it once.
68. Theme weeks — Sanremo, the '80s, soundtracks.
69. *Accadde Oggi* — a track released on this date.
70. *Il Vinile Misterioso* — one track a week, one more clue every day.
71. Seasonal events — summer hits, a Christmas deck.
72. Asynchronous challenge — send a friend a seed with your score to beat.
73. *Cassetta del Lunedì* — a free cosmetic every week.
74. Three daily missions, e.g. "steal a card", "place a '60s track".

### G. In-match juice, 12

75. *Hot Streak* — three right in a row and the card catches fire (`assets/textures/vfx/flame_*`
    already exist), the VU meter goes into the red, the cassette speeds up.
76. Slow motion in the last 3 s of the timer.
77. The tape jams on a wrong verdict: the audio drops in pitch.
78. A suspense reveal when the placement was risky.
79. A cinematic steal — the card flies with a trail and a screen shake.
80. Twins glow on the same-year rule.
81. A virtual crowd whose applause grows with the streak.
82. A VU meter that dances to the track's BPM.
83. A Balatro-style multiplier with numbers that climb in steps.
84. A radio announcer in the toasts: *"LA RUBA ALL'ULTIMO SECONDO!"*.
85. Gamepad rumble on the big moments.
86. *Bis* — the winning track plays longer on the podium.

### H. Stats, 8

87. An ear radar per decade.
88. *Punto Cieco* — the decade that always fools you.
89. *Musicster Wrapped* — monthly and yearly.
90. Average error in years (e.g. ±3.2).
91. Average placement speed.
92. *Il tuo Anno Anima* — the year you are most precise on.
93. Match history with a text replay.
94. Side-by-side comparison with a friend.

### I. Decks and content, 8

95. Themed bonus decks unlocked by the career.
96. *Pacchetto Sfida* — a deck plus rules in one shareable file.
97. *Ripescaggio* — in solo, the cards you miss come back more often.
98. A bonus question at the end of the match on one of the cards played.
99. *Note di Copertina* — a fact about the track after the reveal.
100. *Mazzo delle Nemesi* — generated from the cards you miss.
101. *Mazzo del tuo Anno* — your birth year, plus or minus five.
102. Deck vote in the waiting room.

### J. Your own MP3s, 6

103. *Crate Digger* — import 500 files.
104. *Gusto Raffinato* — one of your tracks nobody ever places right.
105. *DJ della Serata* — a title for whoever brings the most of their own tracks.
106. *Hit della Serata* — everyone votes the best track somebody brought.
107. *Porta un Pezzo* — a mixed deck with three MP3s each.
108. *Archivista* — fans for describing files MusicBrainz does not know.

### K. Powers and economy, 6

109. *Gettone d'Oro* — rare, worth double.
110. Powers on a weekly rotation.
111. A power draft at the start of the match.
112. *Cassa del Jukebox* — tokens left at the end become fans.
113. Synergies between two powers.
114. Legendary powers — usable once per evening.

---

## 2. First round — 20 wild modes

1. ***Vinyl Clash*** (trading card game). Every track becomes a creature:
   - BPM = Attack, duration = Hit Points;
   - energy = Mana cost; the year is its "age": old tracks are cheaper but more fragile;
   - key = element: major (*Luce*) or minor (*Ombra*);
   - genre = type, with a weakness wheel (Rock beats Pop, Pop beats Electronic, Electronic
     beats Jazz, Jazz beats Rock);
   - genre abilities: *Punk = Rapido*, *Metal = Travolgere*, *Ballad = Cura*,
     *Disco = Evoca un ballerino*.

   Packs unlock by playing the classic mode; you build your deck from your collection. Casting a
   card plays its clip.
2. ***Battito*** (rhythm game). Tap on the beat while the reels pulse; accuracy is a multiplier
   for the placement that follows.
3. ***L'Impostore***. Everyone hears the same track except one, who hears another from the same
   decade. Discuss without naming it, then vote.
4. ***Poker del Vinile***. A five-card hand: consecutive years = straight, same artist = pair,
   same genre = flush, same decade = full house. Balatro-style scoring.
5. ***Radio Pirata***. The track arrives as an out-of-tune radio; turn a knob to clean the
   signal. The earlier you guess, the more points.
6. ***Al Contrario***. The clip plays backwards (trivial with the PCM already in RAM). Guess
   title and year.
7. ***Solo Basso***. First only the bass, then the mids, then the whole track; every filter level
   you "buy" costs points.
8. ***Spettrogramma***. First you see only the frequency picture, no audio; then the audio fades
   in.
9. ***DJ Battle***. Two tracks, one pitch fader: match the BPMs to mix them. The cleanest
   transition wins the card.
10. ***Il Mixtape Perfetto***. Draft in turns: everyone builds an 8-track cassette. The score
    rewards close BPMs between neighbours and compatible keys (the DJs' Camelot wheel).
11. ***Juke Defense*** (tower defense). Tracks march to your jukebox on decade lanes; stop them by
    building the right decade's turret.
12. ***Musicster Royale***. Eight players; the "zone" of valid years shrinks every turn. A wrong
    answer outside the zone eliminates you.
13. ***Sintonia*** (Wavelength-like). One player listens and gives a one-word clue; the others
    turn a dial to the year. The closer, the more points for everyone.
14. ***Bingo dello Stadio***. Cards with years, decades and genres; tracks play and you mark
    squares. For big evenings and small egos.
15. ***Macchina del Tempo*** (campaign). Repair a time machine travelling decade by decade; each
    era changes the look — CRT in the '80s, VHS in the '90s.
16. ***Borsa della Nostalgia***. Every decade is a stock: buy the ones you know; the price rises
    or crashes with who guesses right.
17. ***Fischietto***. One player hums into the microphone (Godot can record it) and the others
    guess. An embarrassing replay at the end, guaranteed.
18. ***Sinestesia***. The track's features paint a procedural picture — colour from the key,
    shapes from the BPM, density from the energy. Guess the track from the painting before you
    hear it.
19. ***La Band*** (co-op rhythm). Each player owns a frequency band (bass, drums, voice) and taps
    on its onsets; miss and your instrument drops out of the mix.
20. ***Autoradio*** (endless runner). Drive on a road shaped like the track's waveform; obstacles
    come on the beat; at every toll booth place the track on the timeline to refuel.

---

## 3. Second round — 100 proposals

### L. More achievements, 15

115. *Doppio Vinile* — two steals in a row from the same opponent.
116. *Cronometro Svizzero* — three correct placements within 3 s of the track starting.
117. *Silenzio in Sala* — a match where nobody bets a single challenge.
118. *Pacifista* — win without ever betting.
119. *Il Profeta* — five correct bets in one match.
120. *Boomer e Zoomer* — a pre-1970 and a post-2020 card right on consecutive turns.
121. *Ultimo Respiro* — win with zero tokens on the last turn.
122. *Tuttofare* — use every power at least once (lifetime).
123. *Tre Gemelli* — three cards of the same year in one timeline.
124. *Fedelissimo* — 50 matches with the same friend.
125. *Colpo di Testa* — a trade whose auto-placed card wins you the match.
126. *Muro del Suono* — a ten-card timeline all inside one decade.
127. *Salto nel Vuoto* — five correct placements at the far left, before the oldest card.
128. *Notturno* (ghost track) — finish a match after 3 a.m.
129. *Insonne* (ghost track) — seven days in a row played.

### M. Collection mechanics, 10

130. Earned crates — a cosmetic drop at every career level, opened with a cassette-eject
     animation. Never sold.
131. *Libretto* — collectible liner notes per decade that build a "history of music" booklet.
132. Master copy — completing a deck gives it a special frame in the deck list.
133. Rarity from the library — tracks seldom drawn count as rare in the collection.
134. *Album Figurine* — a Panini-style sticker album with *Ce l'ho / Mi manca*.
135. *Polvere di Vinile* — duplicates are shredded into a crafting currency.
136. Crafting — spend the dust on a specific cosmetic you want.
137. *Vetrina* — five favourite cards shown on your profile to the other players in the lobby.
138. Discography — your collection laid out as one huge scrollable timeline (`TimelineView`).
139. Artist medals — bronze, silver, gold per artist.

### N. Identity, 10

140. A band name plus a procedural logo for your profile.
141. Denim-jacket pins earned by achievements, shown on the seat.
142. Your seat's stage-light colour.
143. A personal victory sting.
144. Card fonts — typewriter, Dymo label maker.
145. A cassette-case insert drawn from your favourite cover.
146. Dymo-label name plates.
147. Animated table props — a lava lamp, a metronome ticking at the track's BPM.
148. Count-in packs — the drummer's *"uno, due, tre, quattro!"* before the listening phase.
149. Seasonal cassette reskins.

### O. Career, 10

150. *Tour d'Italia* — career nodes are cities (Milano, Bologna, Napoli, Palermo…).
151. Venues — each level unlocks a background: garage, pub, club, palasport, stadium.
152. Band mates — recruit virtual bassist and drummer who react at the table (cosmetic).
153. Gold and platinum records on your profile at fan thresholds.
154. Instrument mastery — one instrument icon per mode that levels up.
155. *Classifica* tiers — *Emergente*, *In Rotazione*, *Top 40*, *Numero Uno*.
156. Bot ladder — climb by beating each `BotDifficultyProfile`.
157. Ghost runs — race your own best in *Contro il Tempo*.
158. *Maestro* — fans when a newcomer you hosted wins their first match.
159. *Cimelio* — after a prestige reset, keep one cosmetic as a relic.

### P. Social and party, 12

160. *Gli Oscar della Serata* — automatic awards: the slowest, the biggest thief, the unluckiest.
161. Grudge-match marker when you meet your *Nemesi*.
162. Optional automatic handicap — more starting tokens for the lower career level.
163. Captains' draft for *A Squadre*.
164. *Torneo* — an eight-player bracket over one evening.
165. *Campionato* — a season league among friends, kept by the host.
166. *La Compagnia* — group achievements (the same four play 20 matches).
167. *Soprannome* — the group tags a track with an in-joke nickname, shown after the reveal.
168. Post-match stickers made of pips.
169. Bets on the host's own MP3s.
170. *Divano* — pass-and-play on one PC.
171. Phone as a controller — a web companion page on the LAN (a big one, far future).

### Q. Return loops, 10

172. *Il Disco Fuori Posto* — a daily timeline with one card wrong: find it.
173. Weekly boss — a critic with a twist rule.
174. Monthly theme deck.
175. Welcome-back bonus after a week away.
176. Player birthday — that day's daily deck is their birth year.
177. Album anniversary calendar.
178. Daily *Ordina* — five cards to sort, shareable grid.
179. New Year's Eve countdown — the hits of the year ending.
180. Streak shields earned by achievements.
181. *Diario* — a weekly journal of your highlights.

### R. Juice, 12

182. Vinyl crackle that grows with the length of the match.
183. Table lights dim during the listening phase.
184. After the verdict, the reveal sound is pitched by the card's year (older = lower).
185. Confetti in the genre's colours.
186. A tape-rewind sound when a card is relocated.
187. A steal alarm with spinning lights.
188. The winning card — everything freezes, then explodes.
189. Combo text — *DOPPIA!*, *TRIPLA!*, *EN PLEIN!*
190. Reels that spin faster as the timer runs out.
191. An *ON AIR* sign lit during the listening phase.
192. A crowd chant when someone reaches nine cards.
193. A heartbeat rumble in the last 5 s.

### S. Stats, 8

194. A heatmap of your accuracy per year.
195. The player you steal from most.
196. Your signature track.
197. Accuracy trend over the weeks.
198. Decade badge chart.
199. You versus the group average.
200. Performance by time of day.
201. A forecast — *"a questo ritmo completi gli anni '80 in 12 partite"*.

### T. Decks, 7

202. A legendary deck unlocked at *Hall of Fame*.
203. Deck remix — merge two decks.
204. Automatic decks by BPM range (needs §5).
205. Automatic decks by mood — key and energy (needs §5).
206. *One-Hit Wonder* deck.
207. *Cover* deck — original and cover as two cards with two years.
208. *Mazzo della Compagnia* — built from the cards the whole group missed.

### U. Local music and powers, 6

209. Power card skins.
210. *Pezzo Firmato* — your own MP3s show your name at the reveal.
211. Power *Lato B* — swap the clip to another section (local tracks, cut by `TrackRelay`).
212. A token jar that fills up visibly.
213. *Taglia* — a bounty token on one card: whoever places it takes the bounty.
214. *Jolly del DJ* — one wildcard per match from achievements, single player only.

---

## 4. Second round — 20 more wild modes

21. ***Cover Band***. Original and cover of the same song: place both, or guess which came first.
22. ***Festival***. Everyone brings an MP3, the tracks compete Sanremo-style with a
    *giuria demoscopica* of the other players, and *la serata delle cover*.
23. ***Catena***. The next track must link to the previous one (same artist initial, adjacent
    year, same genre); chain from the library under a timer.
24. ***Metronomo***. Tap the BPM you hear; the closest takes the card.
25. ***Minuto Esatto***. Guess where in the song the clip comes from (intro, chorus, finale),
    using its duration.
26. ***Speed Date***. Five seconds per track, swipe: before or after 1990? Rapid-fire, streaks
    multiply.
27. ***Colpo Grosso*** (co-op heist). The vault code is the years of the tracks; every correct
    placement cracks a digit before the guard (a bot) returns.
28. ***Sedie Musicali***. The music stops at a random moment; the last to click a chair answers
    to stay in.
29. ***Escape Room***. Puzzles whose answers are years, decades and track orders.
30. ***Gioco dell'Oca***. A board game where the dice is the track's BPM and the squares are
    decades.
31. ***L'Isola***. Players vote each other off; the eliminated become the jury of the final.
32. ***Alchimia***. Fuse two tracks: their genres and stats combine into a new creature for
    *Vinyl Clash*.
33. ***Golf del Tempo***. Nine holes; each hole's score is your distance in years; lowest total
    wins.
34. ***Mezzogiorno di Fuoco***. A duel: the clip cuts to silence, and the first to shoot exactly
    when the beat comes back wins (the beat grid is known).
35. ***Il Concerto***. Build a set list for a virtual crowd whose mood follows each track's
    energy; keep the crowd up all night.
36. ***Indovina Chi***. Each player secretly picks a track; yes/no questions on its stats
    (*"È in minore?"*, *"Più di 120 BPM?"*) flip down the candidates.
37. ***Mimo***. Offline party: one player mimes the track, the game keeps the timer and scores.
38. ***Rhythm Fighter***. A fighting game where combos are inputs on the beat; the track's BPM
    and energy set attack speed and power.
39. ***Il Drop***. Guess the second when the drop comes (the energy jump in the track).
40. ***Capsula del Tempo***. Asynchronous: each player seals a cassette of five tracks, opened a
    week later; the others guess who sealed it.

---

## 5. What the wild modes need

Most of the wild modes need numbers the decks do not carry today. They can all come from audio
the game already holds in RAM:

| Feature | Source | Used by |
| :--- | :--- | :--- |
| BPM, beat grid | onset detection + autocorrelation on the PCM `AacDecoder` returns | *Vinyl Clash*, *Battito*, *DJ Battle*, *Mixtape*, *La Band*, *Autoradio*, *Metronomo*, *Mezzogiorno di Fuoco* |
| Energy, drop | RMS over windows | *Vinyl Clash*, *Il Concerto*, *Il Drop*, mood decks |
| Brightness | spectral centroid (FFT) | *Sinestesia*, *Spettrogramma* |
| Key, major/minor | chroma vector against key profiles | *Vinyl Clash*, *Mixtape*, *Indovina Chi* |
| Genre | already on `Card` (`genre`): iTunes `primaryGenreName`; the most voted MusicBrainz genre for local files | *Vinyl Clash*, *Poker*, *Bingo* |
| Year, duration | already on `Card` | everywhere |

The features would be computed once per track, by a pure analyser in `data/models/`, and cached
in `library.json` next to the card. They are written only when present, like the local-music
fields. A preview is a 30 s clip, so the features describe the clip, not the whole song. For the
modes that matter, that is enough. Effects like reverse, filters and pitch use Godot's audio
buses (`AudioEffectFilter`, `AudioEffectPitchShift`) or the PCM in RAM. Nothing is written to
disk.

---

## 6. Suggested order

1. `ProfileManager` + stats + achievements + titles on the seat: the base everything else reads.
2. *Hot Streak* and the other juice items: cheap and immediately felt.
3. *Il 45 Giri del Giorno* with the shareable pip grid.
4. Collection and editions.
5. The feature analyser (§5), which opens *Vinyl Clash*, *Battito*, *DJ Battle*, *Mixtape* and
   *Sinestesia*.
6. A roguelite single-player run built on the pedals and jokers idea.

---

## 7. Open questions for the owner

1. Is progression per PC (one profile per install) or per player name?
2. Are achievements evaluated by each peer for itself, or does the host announce them (simpler to
   trust, one more RPC)?
3. Can unlockable decks be played in multiplayer by a player who has not unlocked them, if the
   host has?
4. Which wild mode deserves a prototype first?
