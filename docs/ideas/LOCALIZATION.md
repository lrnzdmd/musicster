# Localization (idea / todo)

> **Stato:** idea, non iniziata
> **Registrata:** 2026-10-12, su richiesta del owner (Dr. GanjaWeed)

## Cosa fare

Implementare la localizzazione del gioco: le stringhe UI (oggi solo
italiano, per regola del repo — vedi `AGENTS.md`, "Italian in the UI,
English everywhere else") dovranno seguire una lingua impostata dal
giocatore, persistita in `SettingsManager` (`settings.json`).

## Impatto sulla ricerca iTunes (obbligatorio alla realizzazione)

`core/ItunesClient.gd` cerca oggi con **`country=IT` fisso**
(`DEFAULT_COUNTRY`, default temporaneo scelto dal owner il
2026-10-12). Al momento dell'implementazione della localizzazione:

- il `country` della iTunes Search API dovrà essere scelto in base
  alla **lingua impostata del gioco** (es. IT → `country=IT`,
  EN → `country=US`, ...), non più hardcoded;
- tenere presente che il country cambia **disponibilità e ranking**
  dei brani: verificato dal vivo che "Acqua azzurra, acqua chiara"
  e "Fiori rosa, fiori di pesco" di Lucio Battisti escono **solo**
  con `country=IT`, mentre con il default (nessun country → store
  USA) no;
- le anteprime audio (`previewUrl`) sono legate allo store: un brano
  può esistere in un paese e non avere anteprima in un altro
  (l'import batch e la ricerca scartano i risultati senza preview).

## Note tecniche

- L'API iTunes Search accetta codici ISO 3166-1 alpha-2 in `country`.
- Il limite risultati è già generoso (50 nella ricerca, 25 nel batch
  resolution) — vedere `docs/HANDOUT.md`, entry 2026-10-12 18:20.
- `resolve_single_track` (import batch) e `search_tracks` (ricerca
  libera) devono restare coerenti sullo stesso country.
