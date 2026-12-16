#!/usr/bin/env node
/**
 * Builds `deck.json` from a Spotify playlist tracklist.
 *
 * The playlist only carries title, artist and duration — but Hitster is played
 * on the *release year*, so that has to be sourced elsewhere and it has to be
 * right: a wrong year makes the card unplayable, because the timeline it sits in
 * is judged on it.
 *
 * Two lookups per card:
 *   year  — Apple's search API, which returns a real release date and needs no
 *           key. Reliable for singles, unreliable for film scores, classical and
 *           anything only ever reissued, so every card gets a confidence flag
 *           and the doubtful ones are reported rather than silently accepted.
 *   video — YouTube search, scored on how well the result matches artist+title
 *           instead of just taking whatever is first.
 *
 * Results are cached in `tools/.cache` so a re-run after fixing a title only
 * costs what changed.
 */
import { mkdirSync, readFileSync, writeFileSync, existsSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
const CACHE = resolve(here, '.cache');
mkdirSync(CACHE, { recursive: true });

const OUT = process.argv[2] ?? resolve(here, '../deck.json');
const report = [];
const log = (...a) => console.log(...a);

/** Artwork credits the playlist attached, not who actually recorded the song. */
const COVER_ARTISTS = new Set(['Geek Music', 'Vitamin String Quartet', 'Glee Cast', 'TV Sounds Unlimited']);

function cacheRead(name) {
  try {
    return JSON.parse(readFileSync(resolve(CACHE, name), 'utf8'));
  } catch {
    return null;
  }
}

function cacheWrite(name, value) {
  writeFileSync(resolve(CACHE, name), JSON.stringify(value, null, 1));
}

async function getJson(url, headers = {}) {
  for (let attempt = 0; attempt < 4; attempt += 1) {
    try {
      const res = await fetch(url, { headers: { 'User-Agent': 'Mozilla/5.0 CustomHitsterDeck/1.0', ...headers } });
      if (res.status === 429 || res.status >= 500) throw new Error(`status ${res.status}`);
      if (!res.ok) return null;
      return await res.json();
    } catch {
      await new Promise((r) => setTimeout(r, 800 * (attempt + 1)));
    }
  }
  return null;
}

async function getHtml(url, headers = {}) {
  for (let attempt = 0; attempt < 3; attempt += 1) {
    try {
      const res = await fetch(url, { headers: { 'User-Agent': 'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 Chrome/120 Safari/537.36', ...headers } });
      if (!res.ok) throw new Error(`status ${res.status}`);
      return await res.text();
    } catch {
      await new Promise((r) => setTimeout(r, 900 * (attempt + 1)));
    }
  }
  return '';
}

const stripDiacritics = (s) => s.normalize('NFD').replace(/[̀-ͯ]/g, '');
const norm = (s) => stripDiacritics(String(s).toLowerCase().replace(/[^\p{L}\p{N}]+/gu, ' ')).trim();

const tokens = (s) => norm(s).split(' ').filter((w) => w.length > 1 && !STOP.has(w));
const STOP = new Set(['the', 'and', 'of', 'a', 'an', 'to', 'in', 'on', 'for', 'from', 'with', 'original', 'soundtrack', 'remastered', 'remaster', 'cover']);

/**
 * Trims the noise the playlist bakes into titles.
 *
 * A card reads "name the title and the artist", so nobody should have to type
 * `- From "La La Land" Soundtrack` or `- 2017 Remaster` to be judged correct.
 */
/**
 * Titles the playlist spells differently from how anybody would actually say
 * them. Kept as data rather than grown into the regexes, because each one is a
 * judgement call about what the card is *called*, not a pattern.
 */
const TITLE_OVERRIDES = {
  'Sunflower - Spider-Man: Into the Spider-Verse': 'Sunflower',
  'Per un pugno di dollari - Titoli': 'Per un pugno di dollari',
  "I'm Always Here (Baywatch Theme)": "I'm Always Here",
  'My Heart Will Go On - Love Theme from "Titanic"': 'My Heart Will Go On',
};

function cleanTitle(raw) {
  if (TITLE_OVERRIDES[raw]) return TITLE_OVERRIDES[raw];
  let t = raw;
  t = t.replace(/\s*[-–]\s*from\s+(the\s+)?"[^"]*"(original motion picture)?\s*(soundtrack|score)?\s*$/i, '');
  t = t.replace(/\s*\((from|from the)\s+"[^"]*"\)(\s*soundtrack)?\s*$/i, '');
  t = t.replace(/\s*[-–]\s*from\s+the\s+.*$/i, '');
  t = t.replace(/\s*[-–]\s*(original album version|single remix|remastered\s*\d{0,4}|\d{4}\s*remaster(?:ed)?|remaster(?:ed)?)\s*$/i, '');
  t = t.replace(/\s*-\s*cover of\s+.*$/i, '');
  t = t.replace(/\s*[-–]\s*m[úu]sica original.*$/i, '');
  t = t.replace(/\s*\([^)]*\)\s*$/, (m) => (/\b(theme|love|title|main)\b/i.test(m) ? m : ''));
  return t.replace(/\s{2,}/g, ' ').trim();
}

function splitArtists(raw) {
  return raw
    .split(/,\s*|\s*&\s*|\s*\/\s*|\s+and\s+/)
    .map((a) => a.replace(/,?\s*(Wiener|London|Boston)\s+Philharmonic.*/i, '').trim())
    .filter(Boolean);
}

function artistMatch(given, candidate) {
  const want = tokens(given);
  const got = tokens(candidate);
  if (want.length === 0 || got.length === 0) return 0;
  const hit = want.filter((t) => got.includes(t)).length;
  return hit / want.length;
}


const WIKI_UA = { 'User-Agent': 'CustomHitsterDeckBuilder/1.0 (a build tool, contact the repo owner)' };

async function wikiApi(params) {
  return getJson(`https://en.wikipedia.org/w/api.php?${new URLSearchParams({ ...params, format: 'json' })}`, WIKI_UA);
}

/**
 * Release year from the song's own Wikipedia infobox.
 *
 * This is the primary source, and deliberately so: Apple's catalogue dates the
 * *release* of whatever version it happens to hold, so it answers 1966 for the
 * Star Wars main theme and 1990 for Jurassic Park. The infobox names the year
 * the work came out, which is what a timeline is judged on.
 */
async function wikiYear(title, artist) {
  const queries = [
    `${cleanTitle(title)} ${artist} song`,
    `${cleanTitle(title)} ${splitArtists(artist)[0] ?? artist}`,
    cleanTitle(title),
  ];

  for (const q of [...new Set(queries)]) {
    const search = await wikiApi({ action: 'query', list: 'search', srsearch: q, srlimit: '5' });
    const hits = (search?.query?.search ?? []).map((h) => h.title);
    if (hits.length === 0) continue;

    for (const hit of hits.slice(0, 3)) {
      const page = await wikiApi({
        action: 'query',
        prop: 'revisions',
        rvprop: 'content',
        rvslots: 'main',
        redirects: '1',
        titles: hit,
      });
      const pages = page?.query?.pages ?? {};
      const revision = Object.values(pages)[0]?.revisions?.[0];
      const text = revision?.slots?.main?.['*'] ?? '';
      if (!text) continue;
      if (!/\{\{\s*(Infobox single|Infobox song|Infobox film|Infobox album|Infobox musical artist)/i.test(text)) continue;

      const field = text.match(/\|\s*released\s*=\s*([\s\S]{0,300}?)(?=\n\||\}\})/i);
      if (!field) continue;
      const fragment = field[1].replace(/<ref[^>]*>[\s\S]*?<\/ref>/g, '').replace(/<ref[^>]*\/>/g, '');
      const years = (fragment.match(/\b(1[7-9]\d{2}|20\d{2})\b/g) ?? []).map(Number);
      if (years.length > 0) {
        await new Promise((r) => setTimeout(r, 150));
        return { year: Math.min(...years), source: `wikipedia:${hit}` };
      }
      await new Promise((r) => setTimeout(r, 150));
    }
    await new Promise((r) => setTimeout(r, 150));
  }
  return null;
}

/** Apple as a fallback, when there is no article to read. */

async function lookupYear(title, artist) {
  const key = `year2-${norm(`${title}|${artist}`).replace(/\s/g, '_')}.json`;
  const cached = cacheRead(key);
  if (cached) return cached;

  const wiki = await wikiYear(title, artist);

  const primary = splitArtists(artist)[0] ?? artist;
  const data = await getJson(
    `https://itunes.apple.com/search?${new URLSearchParams({ term: `${cleanTitle(title)} ${primary}`, entity: 'song', limit: '40' })}`,
  );
  const results = (data?.results ?? []).filter((r) => r.trackName && r.releaseDate);
  const same = results.filter((r) => artistMatch(primary, r.artistName) >= 0.6);
  const sameTitle = same.filter((r) => {
    const want = tokens(title);
    const got = tokens(r.trackName);
    return want.length > 0 && want.filter((t) => got.includes(t)).length / want.length >= 0.6;
  });
  const appleYears = [...new Set(sameTitle.map((r) => Number(r.releaseDate.slice(0, 4))))]
    .filter((y) => y >= 1700 && y < 2100)
    .sort((a, b) => a - b);
  const apple = appleYears[0] ?? null;
  await new Promise((r) => setTimeout(r, 150));

  let year = null;
  let confidence = 'none';
  let source = '';

  if (wiki && apple !== null) {
    if (wiki.year === apple) {
      year = wiki.year;
      confidence = 'high';
      source = wiki.source;
    } else {
      // Two sources disagree. The article names the work; the store dates one
      // particular pressing of it — so the article wins, but this needs eyes.
      year = wiki.year;
      confidence = 'review';
      source = `${wiki.source} vs apple ${apple}`;
    }
  } else if (wiki) {
    year = wiki.year;
    confidence = 'medium';
    source = wiki.source;
  } else if (apple !== null) {
    year = apple;
    confidence = appleYears.length === 1 ? 'medium' : 'review';
    source = `apple (${appleYears.join('/')})`;
  }

  const out = { year, confidence, source, apple: appleYears.slice(0, 6) };
  cacheWrite(key, out);
  return out;
}

/** Best YouTube result for a card, scored on artist+title overlap. */
async function lookupVideo(title, artist) {
  const key = `yt-${norm(`${title}|${artist}`).replace(/\s/g, '_')}.json`;
  const cached = cacheRead(key);
  if (cached) return cached;

  const primary = splitArtists(artist)[0] ?? artist;
  const html = await getHtml(
    `https://www.youtube.com/results?${new URLSearchParams({ search_query: `${primary} - ${title}` })}`,
    { 'Accept-Language': 'en-US,en;q=0.9' },
  );

  const ids = [...html.matchAll(/"videoId":"([\w-]{11})"/g)].map((m) => m[1]);
  const titles = [...html.matchAll(/"title":\{"runs":\[\{"text":"(.*?)"\}\]/g)].map((m) => m[1]);

  const seen = new Set();
  let best = null;
  let bestScore = 0;
  for (let i = 0; i < ids.length; i += 1) {
    const id = ids[i];
    if (seen.has(id)) continue;
    seen.add(id);
    const videoTitle = titles[i] ?? '';
    const wantT = tokens(title);
    const gotT = new Set(tokens(videoTitle));
    const titleScore = wantT.length ? wantT.filter((t) => gotT.has(t)).length / wantT.length : 0;
    const artistScore = artistMatch(primary, videoTitle);
    // Early results are better ranked, so let position break near-ties.
    const score = titleScore * 2 + artistScore * 2 + Math.max(0, 1 - i / 40) * 0.5;
    if (score > bestScore) {
      bestScore = score;
      best = { id, videoTitle, score: Number(score.toFixed(3)) };
    }
    if (i > 60) break;
  }

  const out = best ?? null;
  cacheWrite(key, out);
  await new Promise((r) => setTimeout(r, 700));
  return out;
}

async function main() {
  const rows = JSON.parse(readFileSync(resolve(here, 'tracks.json'), 'utf8'));
  const limit = Number(process.env.LIMIT ?? rows.length);
  const slice = rows.slice(0, limit);
  log(`reading ${slice.length} of ${rows.length} tracks\n`);

  const deck = [];
  for (const [i, row] of slice.entries()) {
    const title = cleanTitle(row.title);
    const isCover = COVER_ARTISTS.has(row.artist);
    const artist = row.artist;
    const n = String(i + 1).padStart(3, '0');

    const yt = await lookupVideo(title, artist);
    const y = await lookupYear(title, artist);

    const card = { id: `hit-${n}`, year: y.year ?? 0, artist, title, url: yt ? `https://youtu.be/${yt.id}` : '' };
    deck.push(card);

    const flags = [];
    if (y.confidence === 'none') flags.push('NO YEAR');
    if (y.confidence === 'review') flags.push(`year? ${y.source}`);
    if (!yt || yt.score < 1.2) flags.push(`video? ${yt ? yt.score : 'none'}`);
    if (isCover) flags.push('cover artist');
    if (flags.length) report.push({ n: i + 1, title, artist, year: y.year, flags, source: y.source, apple: y.apple, video: yt?.videoTitle });

    const yearStr = card.year ? card.year : '????';
    log(`  ${n} ${yearStr}  ${title.slice(0, 46).padEnd(46)} ${artist.slice(0, 26).padEnd(26)} ${flags.join(' · ')}`);
  }

  const usable = deck.filter((c) => c.year && c.url);
  log(`\n${usable.length}/${deck.length} cards have a year and a video`);
  const bad = deck.filter((c) => !c.year || !c.url);
  log(`${bad.length} still need work`);

  writeFileSync(OUT, JSON.stringify(deck, null, 2));
  writeFileSync(resolve(here, 'deck-report.json'), JSON.stringify(report, null, 2));
  log(`\nwrote ${OUT}`);
  log(`wrote ${resolve(here, 'deck-report.json')} (${report.length} flagged)`);
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
