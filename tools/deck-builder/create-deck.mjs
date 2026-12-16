#!/usr/bin/env node
import fs from 'fs';
import path from 'path';
import { fileURLToPath } from 'url';

/**
 * CustomHitster - Deck Generator from text file using iTunes Search API.
 * Usage:
 *   node tools/deck-builder/create-deck.mjs <input_file.txt> [output_name]
 *
 * Input format (one song per line):
 *   Artista - Titolo
 *   oppure
 *   Artista - Titolo - Anno
 */

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);

// Trova la root del repository (due livelli sopra rispetto a tools/deck-builder)
function findRepoRoot() {
    let cur = __dirname;
    for (let i = 0; i < 4; i++) {
        if (fs.existsSync(path.join(cur, 'decks')) && fs.existsSync(path.join(cur, 'godot'))) {
            return cur;
        }
        cur = path.dirname(cur);
    }
    return process.cwd();
}

const REPO_ROOT = findRepoRoot();

function cleanString(str) {
    return str
        .replace(/\(feat\.[^)]*\)/gi, '')
        .replace(/\(with[^)]*\)/gi, '')
        .replace(/\(remaster[^)]*\)/gi, '')
        .replace(/\(version[^)]*\)/gi, '')
        .replace(/\[[^\]]*\]/g, '')
        .replace(/\s-\sremaster.*/gi, '')
        .replace(/,/g, ' ')
        .replace(/\s+/g, ' ')
        .trim();
}

async function searchTrack(artist, title) {
    const queries = [
        `${artist} ${title}`,
        `${cleanString(artist)} ${cleanString(title)}`,
        `${cleanString(title)} ${cleanString(artist).split(' ')[0]}`
    ];

    for (const q of queries) {
        const url = `https://itunes.apple.com/search?term=${encodeURIComponent(q)}&entity=song&limit=5`;
        for (let attempt = 0; attempt < 5; attempt++) {
            try {
                const res = await fetch(url, {
                    headers: { 'User-Agent': 'iTunes/12.11.3' }
                });
                if (res.status === 429 || res.status === 403) {
                    const waitSec = (attempt + 1) * 2;
                    process.stdout.write(`[Cooldown iTunes ${waitSec}s]... `);
                    await new Promise(r => setTimeout(r, waitSec * 1000));
                    continue;
                }
                if (!res.ok) break;
                const data = await res.json();
                if (data.results && data.results.length > 0) {
                    const match = data.results.find(r => r.previewUrl);
                    if (match) return match;
                }
                break;
            } catch {
                await new Promise(r => setTimeout(r, 1000));
            }
        }
        await new Promise(r => setTimeout(r, 300));
    }

    return null;
}

async function main() {
    const args = process.argv.slice(2);
    if (args.length === 0) {
        console.log(`
Uso:
  node tools/deck-builder/create-deck.mjs <file.txt> [nome_mazzo]

Esempio:
  node tools/deck-builder/create-deck.mjs tools/deck-builder/esempio-canzoni.txt mazzo-rock

Formato del file di testo (una canzone per riga):
  Artista - Titolo
  oppure
  Artista - Titolo - Anno
        `);
        process.exit(1);
    }

    const inputArg = args[0];
    const resolvedInput = path.isAbsolute(inputArg) ? inputArg : path.resolve(process.cwd(), inputArg);

    if (!fs.existsSync(resolvedInput)) {
        console.error(`Errore: File non trovato: ${resolvedInput}`);
        process.exit(1);
    }

    const deckBaseName = args[1] 
        ? (args[1].endsWith('.json') ? args[1] : `${args[1]}.json`)
        : `${path.basename(resolvedInput, path.extname(resolvedInput))}.json`;

    const outPath = path.join(REPO_ROOT, 'decks', deckBaseName);
    // Il gioco carica i mazzi da res://data/decks: sincronizza lì.
    const distPath = path.join(REPO_ROOT, 'godot', 'data', 'decks', deckBaseName);

    const lines = fs.readFileSync(resolvedInput, 'utf8')
        .split('\n')
        .map(l => l.trim())
        .filter(l => l.length > 0 && !l.startsWith('#'));

    console.log(`\n========================================`);
    console.log(`CustomHitster - Generazione Mazzo`);
    console.log(`File di input : ${resolvedInput}`);
    console.log(`Output mazzo  : ${outPath}`);
    console.log(`Brani totali  : ${lines.length}`);
    console.log(`========================================\n`);

    const deck = [];
    let foundCount = 0;
    let missCount = 0;

    for (let i = 0; i < lines.length; i++) {
        const line = lines[i];
        const parts = line.split('-').map(p => p.trim());
        if (parts.length < 2) {
            console.log(`[${i + 1}/${lines.length}] Riga ignorata (formato errato): "${line}"`);
            continue;
        }

        const artist = parts[0];
        const title = parts[1];
        let explicitYear = parts.length >= 3 ? parseInt(parts[2], 10) : null;
        if (isNaN(explicitYear)) explicitYear = null;

        process.stdout.write(`[${i + 1}/${lines.length}] ${artist} - ${title}... `);

        const match = await searchTrack(artist, title);
        if (match && match.previewUrl) {
            let year = explicitYear;
            if (!year && match.releaseDate) {
                year = new Date(match.releaseDate).getFullYear();
            }
            if (!year || isNaN(year)) {
                year = 2000;
            }

            const card = {
                id: `card-${String(deck.length + 1).padStart(3, '0')}`,
                year: year,
                artist: match.artistName || artist,
                title: match.trackName || title,
                url: match.previewUrl,
                artUrl: match.artworkUrl100 || ''
            };

            deck.push(card);
            foundCount++;
            console.log(`OK (Anno: ${year} | ${card.artist} - ${card.title})`);
        } else {
            missCount++;
            console.log(`NON TROVATA su iTunes!`);
        }

        await new Promise(r => setTimeout(r, 350));
    }

    // Salva in decks/
    fs.mkdirSync(path.dirname(outPath), { recursive: true });
    fs.writeFileSync(outPath, JSON.stringify(deck, null, 2), 'utf8');
    console.log(`\nSalvato in: ${outPath} (${foundCount} brani pronti, ${missCount} non trovati)`);

    // Sincronizza nella cartella del gioco (se presente)
    if (fs.existsSync(path.dirname(distPath))) {
        fs.writeFileSync(distPath, JSON.stringify(deck, null, 2), 'utf8');
        console.log(`Sincronizzato in: ${distPath}`);
    }

    console.log(`\nFatto! Il mazzo e' pronto e apparira' automaticamente all'avvio di customhitster.exe!\n`);
}

main().catch(err => {
    console.error('Errore fatale:', err);
    process.exit(1);
});
