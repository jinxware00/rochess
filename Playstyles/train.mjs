import { Chess } from 'chess.js';
import { createHash } from 'node:crypto';
import { spawnSync } from 'node:child_process';
import { readFile, readdir, writeFile } from 'node:fs/promises';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { names } from './features.mjs';
import { decisionsFromPgn, headers } from './pgn.mjs';

const base = fileURLToPath(new URL('./', import.meta.url));
const sources = JSON.parse(await readFile(join(base, 'sources.json'), 'utf8'));
const args = process.argv.slice(2);
const selected = args.filter(arg => !arg.startsWith('--'));
const profiles = selected.length ? selected : Object.keys(sources);
const startFen = new Chess().fen();
const featureCount = names.length;
const decisionsPerGame = 5;

function normalize(name) {
    return (name ?? '').normalize('NFD').toLowerCase().replace(/[^a-z0-9]/g, '');
}
function hash(value) {
    return createHash('sha256').update(value).digest('hex');
}
function round(value) {
    return Math.round(value * 10000) / 10000;
}

function scoreTable(weights) {
    const scores = new Float64Array(1 << featureCount);
    for (let mask = 1; mask < scores.length; mask++) {
        const bit = mask & -mask;
        scores[mask] = scores[mask ^ bit] + weights[31 - Math.clz32(bit)];
    }
    return scores;
}

function fit(samples) {
    const weights = Array(featureCount).fill(0);
    if (!samples.length) return weights;
    const expected = new Float64Array(featureCount);
    const rate = Math.min(0.65, 0.18 + Math.sqrt(samples.length) / 180);
    for (let epoch = 0; epoch < 24; epoch++) {
        const scores = scoreTable(weights);
        const exp = scores.map(value => Math.exp(value));
        expected.fill(0);
        for (const sample of samples) {
            let denominator = 0;
            for (const mask of sample.choices) denominator += exp[mask];
            for (const mask of sample.choices) {
                const probability = exp[mask] / denominator;
                for (let bits = mask; bits; bits &= bits - 1) {
                    expected[31 - Math.clz32(bits & -bits)] += probability;
                }
            }
            for (let bits = sample.pick; bits; bits &= bits - 1) {
                expected[31 - Math.clz32(bits & -bits)] -= 1;
            }
        }
        const regularization = 0.025 + 6 / (samples.length + 20);
        for (let i = 0; i < weights.length; i++) {
            weights[i] -= rate * (expected[i] / samples.length + regularization * weights[i]);
        }
    }
    return weights.map(round);
}

function calibrate(weights, heldOut) {
    if (!heldOut.length) return { temperature: 1.2, validationLogLoss: null, uniformLogLoss: null };
    const scores = scoreTable(weights);
    let result;
    const baseLoss = heldOut.reduce((sum, sample) => sum + Math.log(sample.choices.length), 0) / heldOut.length;
    for (const temperature of [0.8, 1, 1.2, 1.5, 2, 3]) {
        const exp = scores.map(value => Math.exp(value / temperature));
        let loss = 0;
        for (const sample of heldOut) {
            let denominator = 0;
            for (const mask of sample.choices) denominator += exp[mask];
            loss += Math.log(denominator) - scores[sample.pick] / temperature;
        }
        loss /= heldOut.length;
        if (!result || loss < result.validationLogLoss) {
            result = { temperature, validationLogLoss: loss, uniformLogLoss: baseLoss };
        }
    }
    result.validationLogLoss = round(result.validationLogLoss);
    result.uniformLogLoss = round(result.uniformLogLoss);
    return result;
}

function readArchive(path) {
    const result = spawnSync('tar', ['-xOf', path], {
        encoding: 'utf8', maxBuffer: 128 * 1024 * 1024, windowsHide: true,
    });
    if (result.status !== 0) throw new Error(result.error?.message || result.stderr);
    return result.stdout;
}

async function train(id, definition) {
    const folder = join(base, '.data', id);
    const fileNames = (await readdir(folder)).filter(name => /\.(pgn|zip)$/i.test(name)).sort();
    if (!fileNames.length) throw new Error('No PGNs found for ' + id);
    const aliases = new Set([...definition.aliases, definition.chesscom].map(normalize).filter(Boolean));
    const trainByPhase = [[], [], []];
    const testByPhase = [[], [], []];
    const observed = Array.from({ length: 3 }, () => new Uint32Array(featureCount));
    const phaseCounts = [0, 0, 0];
    const opening = new Map();
    const seen = new Set();
    const hashes = {};
    let games = 0;
    let plies = 0;
    let skipped = 0;
    let unmatched = 0;
    let duplicates = 0;

    for (const file of fileNames) {
        const path = join(folder, file);
        const text = file.endsWith('.zip') ? readArchive(path) : await readFile(path, 'utf8');
        hashes[file] = hash(text).slice(0, 16);
        for (const pgn of text.split(/(?=^\[Event\s)/m)) {
            if (!pgn.trim()) continue;
            const tags = headers(pgn);
            const white = aliases.has(normalize(tags.White));
            const black = aliases.has(normalize(tags.Black));
            if (!white && !black) { unmatched++; continue; }
            let parsed;
            try {
                parsed = decisionsFromPgn(pgn, tags, white, black, decisionsPerGame);
            } catch {
                skipped++;
                continue;
            }
            const { startFen: startingPosition, records: moves } = parsed;
            if (!moves.length) { skipped++; continue; }
            const identity = hash([startingPosition, tags.White, tags.Black, tags.UTCDate || tags.Date,
                moves.map(move => move.uci).join(' ')].join('|'));
            if (seen.has(identity)) { duplicates++; continue; }
            seen.add(identity);
            const holdout = parseInt(identity.slice(0, 4), 16) % 10 === 0;
            games++;

            const prefix = [];
            const standardStart = startingPosition === startFen;
            for (let index = 0; index < moves.length; index++) {
                const move = moves[index];
                const owned = move.color === 'w' ? white : black;
                if (owned) {
                    plies++;
                    const { bucket, mask, choices } = move;
                    if (choices) (holdout ? testByPhase : trainByPhase)[bucket].push({ pick: mask, choices });
                    if (!holdout) {
                        phaseCounts[bucket]++;
                        for (let bits = mask; bits; bits &= bits - 1) observed[bucket][31 - Math.clz32(bits & -bits)]++;
                        if (standardStart && index < 12) {
                            const key = prefix.join(' ');
                            if (!opening.has(key)) opening.set(key, new Map());
                            const counts = opening.get(key);
                            const moveUci = move.uci;
                            counts.set(moveUci, (counts.get(moveUci) ?? 0) + 1);
                        }
                    }
                }
                if (index < 12) prefix.push(move.uci);
            }
            if (games % 2000 === 0) console.log(id + ': ' + games + ' games parsed');
        }
    }
    if (!games) throw new Error('No matching standard chess games were parsed for ' + id);

    const phases = trainByPhase.map((samples, index) => {
        const weights = fit(samples);
        return {
            weights, rates: Array.from(observed[index], count => round((count + 5) / (phaseCounts[index] + 10))),
            samples: samples.length, heldOut: testByPhase[index].length, ...calibrate(weights, testByPhase[index]),
        };
    });
    const openings = Object.fromEntries(Array.from(opening, ([key, counts]) => [
        key, Object.fromEntries(Array.from(counts).sort((a, b) => b[1] - a[1] || a[0].localeCompare(b[0])).slice(0, 8)),
        Array.from(counts.values()).reduce((a, b) => a + b, 0),
    ]).filter(([, , count]) => count >= 6)
        .sort((a, b) => b[2] - a[2] || a[0].localeCompare(b[0])).slice(0, 144).map(([key, counts]) => [key, counts]));
    const manifest = await readFile(join(folder, 'manifest.json'), 'utf8').then(JSON.parse).catch(() => null);
    const output = {
        name: definition.name, games, plies, skipped, unmatched, duplicates, files: fileNames.length,
        missing: manifest?.missing.map(entry => entry.url) ?? [],
        sourceHashes: hashes, phases, openings,
    };
    console.log(id + ': ' + games + ' games, ' + plies + ' player moves, ' + trainByPhase.flat().length + ' fitted decisions');
    return output;
}

function lua(value, indent = '') {
    if (value === null) return 'nil';
    if (typeof value === 'string') return JSON.stringify(value);
    if (typeof value !== 'object') return String(value);
    if (Array.isArray(value)) return '{' + value.map(item => lua(item, indent)).join(', ') + '}';
    const entries = Object.entries(value);
    if (!entries.length) return '{}';
    const next = indent + '    ';
    return '{\n' + entries.map(([key, item]) => next + '[' + lua(key) + '] = ' + lua(item, next) + ',').join('\n') + '\n' + indent + '}';
}

const path = join(base, 'trained.json');
const profileFile = id => join(base, '.data', id, 'model.json');
if (!args.includes('--pack')) {
    for (const id of profiles) {
        if (!sources[id]) throw new Error('Unknown profile ' + id);
        await writeFile(profileFile(id), JSON.stringify(await train(id, sources[id])));
    }
}
if (args.includes('--shard')) process.exit(0);
const earlier = JSON.parse(await readFile(path, 'utf8').catch(() => '{"profiles":{}}')).profiles;
const trained = {};
for (const id of Object.keys(sources)) {
    try {
        trained[id] = JSON.parse(await readFile(profileFile(id), 'utf8'));
    } catch (error) {
        if (earlier[id]) trained[id] = earlier[id];
        if (error.code !== 'ENOENT') throw error;
    }
}
if (!Object.keys(trained).length) throw new Error('No trained profiles to package');
await writeFile(path, JSON.stringify({ schema: 1, featureNames: names, profiles: trained, decisionsPerGame }, null, 2) + '\n');
const source = await readFile(join(base, 'ProfileModel.lua'), 'utf8');
const runtime = Object.fromEntries(Object.entries(trained).map(([id, profile]) => [id, {
    name: profile.name, games: profile.games,
    phases: profile.phases.map(({ weights, rates, temperature }) => ({ weights, rates, temperature })),
    openings: profile.openings,
}]));
await writeFile(join(base, 'Profiles.lua'),
    '-- Generated with node train.mjs using Playstyles sources. Edit ProfileModel.lua for scoring changes.\nlocal Build = (function()\n' +
    source + '\nend)()\nreturn Build(' + lua(runtime) + ')\n');
