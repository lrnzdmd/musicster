# Local music plan: bring your own MP3s

Branch: `agents/local-music-import` · Written 2026-10-18 · Status: **Phases 1-4 and 6 done (2026-10-18)**; Phase 5 postponed by the owner

The commercial release ships no music. Players import their own MP3 files; the host of a match
streams a short, tag-free clip of each track to the other peers over the ENet connection the
match already uses, so nobody but the host needs the files. The iTunes path stays in the code for
the owner's private testing builds and is excluded from the commercial export (Phase 5).

Decisions taken by the owner (2026-10-18):

| Question | Decision |
| :--- | :--- |
| Formats | **MP3 only** for now. FLAC/M4A/WAV are a later phase through the `aac_audio` extension. |
| Transport | **ENet** (UDP 7777). No new port: an extra port is a problem for players. |
| Which part of the song | Default: a 30-45 s clip around the **middle** of the song, shifted by a random ±15-30 s each time it is drawn. The deck builder lets the player move the window on a per-song timeline. |
| Local tracks and the library | They **enter the global library** (`decks/library.json`). At the commercial release they are the only tracks. |
| Duplicates | When the same song exists from iTunes and locally, **the local one wins** by default. |

Nothing here changes a game rule: the server stays the sole authority (`AGENTS.md`, invariant 1).

---

## 0. What the code does today (measured 2026-10-18)

- Every mode sends the client **one URL string** per track and nothing else:
  `GameScene._client_start_turn(peer, track_url, …)`, `MusicQuizScene._client_preview(url, …)` /
  `_client_guessing(stream_url, …)`, `HandSortScene._client_hand(urls, …)`,
  `IntroFlashScene._client_track(url, …)`, `AnswerRoundScene._client_round(url, …)` /
  `_client_second_track`, `MusicabandaScene._client_question(options, url, …)`.
- The client hands that URL to `AudioDirector` (`play_stream_url`), which downloads it with
  `HTTPRequest` (`_download_track`, `AudioDirector.gd:199`), decodes it with
  `AacDecoder.decode_m4a` on a thread and plays an `AudioStreamWAV`.
- The six mode scenes each load the match deck with the same line,
  `Deck.load_json(GameSession.selected_deck_path)` (`GameScene.gd:362`, `MusicQuizScene.gd:202`,
  `MusicabandaScene.gd:269`, `AnswerRoundScene.gd:128`, `HandSortScene.gd:119`,
  `IntroFlashScene.gd:130`).
- `ItunesClient` is an autoload; outside the tests only `DeckBuilderModal.gd` calls it (23 calls).

**Consequence, and the core idea of this plan:** a local track gets a URL of its own scheme,
`relay://<token>`. `AudioDirector` recognises the scheme and asks the host for the bytes over
ENet instead of HTTP. **No mode scene changes its wire protocol**, and every future mode gets
local music for free.

---

## 1. Design principles

1. **The URL stays the only thing a client gets before the reveal.** A `relay://` token is
   random, minted **per match**, and never derived from the file name, the path or the tags. A
   token stable across matches would let a client learn "token X is song Y" once and recognise
   it the next time.
2. **The clip carries audio only.** ID3v2, ID3v1, APE tags and the Xing/LAME info frame are
   stripped before a byte leaves the host. The cover art travels only at the verdict.
3. **The host path never leaves the host.** `Card.local_path` is not part of any RPC; a test
   checks it (§4).
4. **Follow the patterns already in place** (`AGENTS.md`, "A new feature follows the design
   patterns"): rows are `TrackRow` instances, text is `strings.csv` keys, new looks are
   `theme_type_variation`s in both themes, edits are `DeckDraft` undo steps, tunable numbers
   live in a Resource, not in `const`s.
5. **Pure logic in data classes, I/O in autoloads.** The tag reader, the MP3 frame walker, the
   clip picker and the year resolver are file-free static code that tests call directly.

---

## Phase 1 — Import: tags, files, cards

1. **`data/models/local_music/Mp3File.gd`** (pure): walks the ID3v2 header, the MPEG frames and
   the ID3v1/APE trailer of a `PackedByteArray`. Gives the duration (Xing/VBRI frame count when
   present, a full frame walk otherwise), the byte offset of the audio frames, and the frame
   index for cutting (Phase 3).
2. **`data/models/local_music/AudioTagReader.gd`** (pure): ID3v2.3/2.4 and ID3v1 —
   `TIT2` title, `TPE1` artist, `TDRC`/`TYER` year, `TDOR`/`TORY` original release year,
   `TSRC` ISRC, `APIC` cover. Without tags, artist and title come from the file name through
   **`ItunesClient.parse_batch_line()`** — the one line-splitting rule, moved to a pure helper so
   the commercial build keeps it without `ItunesClient` (see Phase 5).
3. **Folder scan** (`core/LocalMusicLibrary.gd`, autoload): the native folder dialog, recursive
   walk, on a `Thread` like the decode in `AudioDirector`, with progress / done / cancelled
   signals in the style of `ItunesClient.batch_*`. Reads only the head and tail of each file for
   the tags; the full file is read only when a clip is cut.
4. **`Card` gains, without breaking existing decks** (old JSON loads with the defaults):
   - `source`: `"itunes"` (default) or `"local"`;
   - `local_path`: absolute path of the file — host-only;
   - `duration_ms`: from `Mp3File`;
   - `clip_start_ms`: `-1` = automatic (Phase 3), otherwise the start chosen by hand;
   - `year_source`, `year_confidence`: for Phase 2.
5. **Library and duplicates:** local cards enter `decks/library.json`. `SongLibrary._merge` learns
   the owner's rule: for the same `Card.song_key`, the **local** card wins over an iTunes one,
   while a `year_fixed` still wins over any year (today's rule, unchanged).
6. **Missing files:** a deck or library entry whose file is gone gets the existing warning badge
   (`_deck_row_warning`) and does not count towards playability; a deck below the threshold is
   `[IN COSTRUZIONE]` like today. A "relink folder" action re-matches moved files by
   size + `song_key`.
7. **UI:** a new **I MIEI FILE** tab in `DeckBuilderModal` beside LIBRERIA / CERCA / INCOLLA TESTO:
   choose folder, progress (`PulsePips`), `TrackRow` results, add one / add all as **one**
   `DeckDraft` step.

**Tests (`test_local_import`):** tags of small CC0 or silent MP3 fixtures in `tests/fixtures/`
(v2.3, v2.4, v1 only, no tags), file-name fallback, duration of CBR and VBR files, scan with a
corrupt file, old deck JSON still loads, local-wins merge, missing-file badge.

**As built (2026-10-18), where it differs from the list above:**
- The fixtures are **synthesised by the test** (silent Layer III frames with hand-built ID3 tags), not
  files in `tests/fixtures/`: no binary in the repo and no licence to check. Godot's `AudioStreamMP3`
  accepts them, so Phase 3 can reuse the builders.
- The helper is `TrackLineParser` (`data/models/TrackLineParser.gd`): `parse()` is the former
  `ItunesClient.parse_batch_line()`, removed from the client; `from_file_name()` is the fallback. A file
  name without a dash takes its artist from the folder it sits in.
- The scan reads the head (ID3v2 tag + 64 KB) and the last 4 KB. The duration is exact with a Xing/VBRI
  header and a CBR estimate without one; `Mp3File.parse()` (whole file) is exact and indexes the frames.
- Progress is a `ProgressBar` like INCOLLA TESTO, not `PulsePips`: the total is known.
- **Relink** has no button of its own: scanning the new folder replaces the library entries (a newer
  local card beats an older one) and, in the open deck, both the iTunes copies of the found songs and the
  local cards whose file is gone (one undo step). Matching by size was not needed. Other saved decks keep
  their old paths until opened and rescanned; Phase 3's `load_match_deck()` should look the path up in
  the library by `song_key` before declaring a file missing.
- Covers are kept by `ArtCache.store_local_art()` as `localart://<md5>` in the art disk cache. A client
  does not have that file: Phase 3 must send the cover bytes at the verdict.
- A local card has an **empty `url`**. Until Phase 3, a match with local cards plays them silent.
- A local card without a year gets a badge (`DB_WARN_NO_YEAR`); the deck's year chip fixes it.

## Phase 2 — The right year: MusicBrainz

1. **`core/MusicBrainzClient.gd`** in the style of `ItunesClient`: ISRC lookup when the tag has
   one, otherwise a recording search by artist + title; the answer is the earliest
   `first-release-date` of the matched recording. MusicBrainz asks for **one request per
   second** and an identifying `User-Agent` (`Musicster/<version> (<contact>)`); both are
   enforced by the client, and answers are cached in `user://musicbrainz_cache.json` like the
   artist-id cache.
2. **`data/models/local_music/YearResolver.gd`** (pure), in order:
   `year_fixed` (hand-corrected) → MusicBrainz on a confident match → original-year tag
   (`TDOR`/`TORY`) → year tag. It returns the year, its source and a confidence.
3. **Conflicts:** tag and MusicBrainz more than one year apart → the existing warning badge on
   the row; a click opens the existing `YearEditModal`. No new UI.
4. Commercial use of the MusicBrainz API: check MetaBrainz's terms for commercial users before
   the release (the data is CC0, the live API asks commercial users to support it).

**Tests (`test_year_resolver`):** precedence, conflict threshold, parsing of saved MusicBrainz
answers in `tests/fixtures/` (no network in tests), rate limiter timing.

**As built (2026-10-18), where it differs from the list above:**
- **The earliest answer, not the first.** Measured on the live API: a recording search for "Bohemian Rhapsody"
  by Queen gives 227 recordings, all scored 100, and the 1975 original is not in the first 100. Filtering
  compilations out drops it too (it is also on compilations). So the client reads 100 recordings **and** a
  release-group search (the song's own Single/EP, no compilation/live/remix secondary type), and the year is the
  earliest confident first release among them: live/demo/remix disambiguations and recordings more than 15% off
  the file's length are dropped. With an ISRC, the ISRC lookup replaces the recording search. Two requests a song
  (three when an ISRC finds nothing). Checked by hand on the live API: Bohemian Rhapsody 1975 (also with a
  "(Remastered 2011)" title), Smells Like Teen Spirit 1991, Billie Jean 1982, Emozioni 1970.
- `Card` gains **`tag_year`** (the tags' year, kept after MusicBrainz replaces it, for the conflict badge) and
  **`isrc`**. The conflict is `YearResolver.is_conflict(card)`; confirming the year with the deck's year chip
  (`year_fixed`) clears it. The badge is a new key, `DB_WARN_YEAR_CONFLICT`, in the existing row warning.
- The check is a **second stage after the scan** (`LocalMusicLibrary.check_years`, same progress bar and cancel
  button), because one second a song makes a large folder take minutes; the cards are usable meanwhile. Cached
  years are applied when the scan ends, so a rescan never puts the tag years back. Closing the builder cancels
  the check; what was answered is cached.
- `WebArtistResolver` used to ask MusicBrainz with its own timer, and its MusicBrainz step never worked
  (`_http_get` always returned `json: null`, and the query was not URL-encoded). It now goes through
  `MusicBrainzClient.get_json`, so the whole game shares one rate limit and one User-Agent
  (`Musicster/<version> ( https://github.com/lrnzdmd/musicster )`).
- Still open (point 4): MetaBrainz's terms for commercial users, before the release.
- **Changed after Phase 4 (owner's rule, 2026-10-18):** a song MusicBrainz recognised is **locked** (no title,
  artist or year change, not even the year chip); every other local song the player **describes** (title,
  artist, year) in `TrackInfoModal`, from its year chip in any list of the builder. The description is
  `year_source = "user"` + `year_fixed`, replaces the old card in deck and library (its key changes), and a
  rescan restores it by file path (`SongLibrary.described_files()`). With nothing left to confirm, the conflict
  badge above (`YearResolver.is_conflict`, `DB_WARN_YEAR_CONFLICT`) was removed; `Card.tag_year` stays as data.
- **Added later (owner's request, 2026-10-18): the genre.** A recognised song also gets its most voted
  MusicBrainz genre (`Card.genre`, `GenreResolver`), at the cost of one more request (the recording lookup with
  `inc=genres+artist-credits`), so three requests a song (four when an ISRC finds nothing). Data only, no UI;
  the ID3 `TCON` frame is not read. Details in `docs/ARCHITECTURE.md`, "The genre".
- **Added later (owner's question, 2026-10-18): missing covers.**
  - A file without an embedded `APIC` cover gets the front of its release group from the **Cover Art Archive**,
    during the same check.
  - The recording lookup also lists the releases (`+releases+release-groups`, no extra request), and
    `CoverResolver` picks the original album.
  - The image is kept as a `localart://` cover, so Phase 3's relay sends it at the verdict like an embedded one.
  - Only cards without a cover ask, and the group is cached.
  - Details in `docs/ARCHITECTURE.md`, "Covers from the Cover Art Archive".
  - Checked on the live API: Baker Street gets *City to City* (27 KB, about 3 s).
  - The Cover Art Archive's images are not all CC0: as with the API itself (point 4), check the terms before a
    commercial release.

## Phase 3 — The clip and the ENet relay

1. **`data/models/local_music/ClipPicker.gd`** (pure). The automatic window:
   - length: `clip_seconds` (default 30, range 30-45);
   - centre: the middle of the song, shifted by a random offset in `±jitter_seconds`
     (default 20, range 15-30), drawn again every time the card is drawn;
   - a hand-placed `clip_start_ms` replaces the automatic centre (a small `manual_jitter_seconds`,
     default 0, can still vary it);
   - always clamped inside the song; a song shorter than the clip plays whole.
   The numbers live in a Resource, **`data/local_music/default_clip.tres`** (`LocalClipProfile`,
   `@tool`, inspector groups), not in `const`s.
2. **`core/TrackRelay.gd`** (autoload):
   - **Host, match start:** one shared function, `GameSession.load_match_deck()`, replaces the
     six identical `Deck.load_json(GameSession.selected_deck_path)` lines. On the host it loads
     the deck and gives every local card of the **in-memory copy** a fresh `relay://<token>`
     URL; the token → card map lives in `TrackRelay` for the match only.
   - **Host, on request:** reads the file, cuts the window at **MPEG frame boundaries** with
     `Mp3File` (no re-encode), drops every tag and the info frame, keeps the clip in RAM for the
     match. About 0.7-1.2 MB for 30 s at 192-320 kbps.
   - **Transfer:** the client asks once (`any_peer` RPC with the token); the host checks the
     token belongs to the current match and sends the clip in 64 KB chunks on a **dedicated
     reliable ENet channel**, so the chunks never delay the match RPCs. It is a **window, not a
     burst** (Steam drops reliable messages queued beyond ~512 KB per connection): at most 3
     chunks of a transfer and 256 KB per peer are unacknowledged at once; the client acks each
     chunk it accepted and the ack triggers the next. A client that gives up cancels the transfer
     (`_cancel`), and asking again restarts it. The host drops a peer's transfers when it
     disconnects. The first chunk carries the total size and a checksum; the client checks
     both, and gives up only after 20 s without progress. A stale transfer is
     dropped with the same generation counter `AudioDirector.stop_stream()` already bumps.
   - **Only the host answers**, only for tokens of the running match, only to peers of the
     match.
   - **Solo and bots:** the host reads its own clip directly, no network.
   - **Match end:** every token and clip is forgotten.
3. **`AudioDirector`:** `_download_track` gets a `relay://` branch → `TrackRelay.fetch(token)`.
   MP3 bytes become an `AudioStreamMP3` (Godot decodes MP3 natively, the client needs no
   extension). To verify: looping, `seek`, `get_playback_position` and `get_track_length` on
   `AudioStreamMP3`, which the powers and Intro Flash use.
4. **Cover art at the verdict:** the host sends the `APIC` image through the same relay
   (`relay://` image token, minted at the verdict); `ArtCache` learns the scheme.
5. **To verify before writing:** that clients never load the match deck themselves (a local
   deck exists only on the host's disk), and the channel count `NetworkManager` opens the ENet
   peer with.

**Tests:**
- `test_mp3_clip`: window length and clamping, no `ID3`/`TAG`/`APETAGEX`/`Xing`/`Info` bytes
  left, the clip loads as an `AudioStreamMP3`, the jitter stays in range.
- **`test_track_relay`**: two ENet processes like `test_classic_network`, registered in the
  `MULTI_PROCESS` table of `run_all`. The client receives a playable clip; a token of another
  match is refused; **the bytes a client receives never contain the title, the artist, the file
  name or the path** — the anti-spoiler test.

**As built (2026-10-18), where it differs from the list above:**
- **Verified first (point 5):** the six deck loads all run on the host only; clients never load a match deck.
  `NetworkManager` creates its peer with the default channel count, which already has channel 3: the relay
  test sends a ~480 KB clip in 8 chunks on it.
- **The cards on the wire were the real risk.** Match RPCs send whole `card.to_dict()`s (the verdict, the
  anchor cards, Intro Flash's reveal, EnemyChoice, Answer Round), which for a local card would have carried
  `localPath`, `isrc`, `tagYear`. Instead of changing those RPCs, `begin_match` puts a `Card.public_copy`
  (year, artist, title, url, art_url) in the match deck, and the file path lives only in TrackRelay's token
  map. No mode scene changed beyond the one `load_match_deck()` line.
- The cover is minted with the clip at `begin_match`, not at the verdict: its token is unrelated to the clip's
  and reaches a client only inside a revealed card, so it gives nothing away earlier. Covers stay in memory
  (`ArtCache.forget_prefix` at the match end).
- The clip is cut on the main thread the first time it is asked (a full `Mp3File.parse`); fast enough for
  the files tried, not measured on a long real file. The window is drawn when the clip is cut, i.e. once per
  match per card, as planned.
- `GameScene._has_playable_selected_deck` still reads the deck with `Deck.load_json`: it only validates, and
  going through `begin_match` would have forgotten the tokens of the match in progress.
- The synthetic MP3 builders moved to `tests/mp3_fixtures.gd`, shared by the three local music suites.
- `AudioStreamMP3`: looping, `seek` and `get_length` checked; `get_playback_position` under the headless
  dummy audio driver was not checked.

## Phase 4 — The preview window in the editor

1. A **clip timeline** in the deck builder: the song length as a bar, the clip window as a
   draggable block (snapped to seconds), the jitter range shaded on both sides, a play button
   that auditions from the window start (`AudioStreamMP3` + `seek`, local only). A reusable
   widget in `scenes/ui/components/` (`ClipTimeline`), `@tool` with an "Editor Preview" group,
   colours as theme items of its own type in both themes.
2. Moving the window is one `DeckDraft` undo step (`Card.with_clip_start()`, a copy, like
   `with_year()`); "AUTOMATICO" resets it to `-1`. The saved value goes to the library as well,
   like a corrected year.
3. **Where a better default could come from** (answer to the owner's question): there is no
   public archive of "the preview moment" of every song. Apple and Deezer choose their preview
   offsets internally and do not publish them. Two options for later, neither in this phase:
   - **Chorus detection** on the host: the loudest/most repeated 30 s of the song (energy +
     self-similarity). Needs PCM, so it waits for the decode function of the extension.
   - **Private builds only:** align the iTunes preview with the local file by
     cross-correlation to find Apple's offset, and save it as `clip_start_ms`. It depends on
     iTunes, so it can never ship in the commercial build.

**Tests:** `ClipTimeline` in `test_overlay_widgets` and `test_editor_previews`; the undo step in
`test_deck_draft`.

**As built (2026-10-18), where it differs from the list above:**
- The timeline lives in a modal, `ClipEditModal`, opened from a **clip chip** on the deck row of a local card
  (next to the year chip, the same way the year chip opens `YearEditModal`). The chip shows AUTO or the start
  (`1:45`) and borrows the year chip's two looks (automatic / set by hand), so no new theme role. A deck row
  keeps the chip's slot for iTunes cards too (transparent, not clickable), so the titles line up.
- `ClipTimeline` has no animation (the window follows the mouse), so it needs no `JuiceProfile` field. It also
  takes the left/right arrows (one second). Its colours are the `ClipTimeline` theme type, all on existing
  palette tokens (the off-palette budget is unchanged), listed in `test_theme_colours`; the showcase has one.
- The modal measures the song from the file (`AudioStreamMP3.get_length()`): the scan's duration is only an
  estimate. The play button auditions through the modal's own `PreviewPlayer`; the builder stops its row
  preview before opening it.
- **Three ways a placed clip could have been lost**, each closed: `DeckDraft._swap_in` (a rescan or a
  MusicBrainz year swaps the card) and `SongLibrary._merge` (a rescan into the library) keep it; saving a deck
  writes the clips onto the library with `SongLibrary.set_clip_starts()`, outside `_merge`, so setting a song back
  to AUTOMATICO also reaches the library.
- `ClipPicker` gained `automatic_start`, `clip_length_ms` and `reach_ms`, shared by the relay and the modal.
- Not done: the playhead is drawn only while listening (it follows `AudioDirector.get_playback_position()`).
- While verifying this, `test_deck_builder` started failing on the developer's own library (31 imported files
  without a year sort first): its badge check read the real library. It now plants its seed again and uses
  1950 songs, so the developer's imports cannot decide it.

## Phase 5 — Two editions: commercial and private

> **Postponed (owner's decision, 2026-10-18):** the split comes much later. Until then there is one
> export preset and every build has both sources. What a survey found when the phase was planned:
> outside the tests only `DeckBuilderModal.gd` calls `ItunesClient` (22 references), and only
> `ItunesClient` uses `WebArtistResolver` (the other mentions are comments); the iTunes data is
> `decks/megamix-*.json`, `data/decks/` (the fixture library and `lists/`) and
> `DecksManager.dev_seed_from_fixture()`. The first commercial start would have no deck at all, which
> the waiting room and Single Player must handle with a hint towards I MIEI FILE.

1. **Feature tag `itunes`** set only in a private export preset of `export_presets.cfg`.
2. `ItunesClient` stops being an autoload. A small `core/TrackSources.gd` registry loads
   `res://core/sources/ItunesClient.gd` only if the file exists (`ResourceLoader.exists`), and
   `DeckBuilderModal` shows the CERCA / INCOLLA TESTO tabs only when the source is there.
3. The commercial preset **excludes the files** with its export filters: the iTunes client, the
   web resolver scene, the `megamix-*.json` decks and the iTunes fixture library. Not a disabled
   flag: the code is not in the `.pck`.
4. A check (`test_editions`) that the commercial filter list covers every iTunes file and that
   nothing outside the registry names `ItunesClient`.

## Phase 6 — Docs

`docs/ARCHITECTURE.md` §2 (the `relay://` audio path), §3 (the relay in the turn), §8 (track
sources, local decks, editions); `docs/USER_GUIDE.md` (importing your music, in Italian);
`docs/ARTIST_GUIDE.md` (`LocalClipProfile` and the clip timeline look); `docs/DEVELOPER_GUIDE.md`
(the two export presets); a `docs/HANDOUT.md` entry per phase.

**As built (2026-10-18):** most of it was written with each phase. This phase closed the gaps:
ARCHITECTURE §2 (the new autoloads in the diagram) and §3 (the relay in the turn); §8 says the editions
are not split yet. USER_GUIDE has a section of its own, "I tuoi MP3" (import, year, locked and described
songs, the clip, the match, troubleshooting), instead of one long bullet. DEVELOPER_GUIDE lists the new
files, the local music suites (synthetic fixtures, no network) and says there is one preset until
Phase 5, instead of describing two.

---

## Later, not in this plan

- FLAC / M4A / WAV: `decode_audio(bytes)` and `encode_m4a(pcm, …)` in `aac_audio` (Media
  Foundation and AudioToolbox read those formats and have an AAC encoder); the host re-encodes
  the clip to AAC and the client keeps today's `decode_m4a`. MP4 atoms and FLAC Vorbis comments
  in the tag reader. OGG stays out (no Media Foundation support).
- **Our own year database (owner's idea, 2026-10-18)**, in case MusicBrainz's live API cannot be used
  commercially, or so that the game never contacts MusicBrainz at all. MusicBrainz's core data is CC0 and
  published as full dumps: `mbdump.tar.bz2` was 7 GB on 2026-10-17
  (`data.metabrainz.org/pub/musicbrainz/data/fullexport/`); `mbdump-derived` (tags, ratings) is not CC0 and
  stays out. A one-off tool on the developer's machine reads the dump's tables, applies the `YearResolver`
  rules (earliest first release, no live/compilation versions), and writes one row per song (artist, title,
  year). The owner's target: **about 300 MB compressed, about 40% of MusicBrainz** (the best-known songs first),
  shipped with the game or hosted on our own server. `YearResolver` stays; only where the answers come from
  changes. Row counts and sizes are estimates until a prototype measures them on a real dump.
- AcoustID fingerprints for files without usable tags (needs Chromaprint; commercial use needs a
  paid AcoustID plan).
- Note on today's iTunes path: preview URLs are stable across matches, so they identify a song
  from one match to the next. The per-match relay token is stronger; the iTunes path is not
  changed by this plan.
