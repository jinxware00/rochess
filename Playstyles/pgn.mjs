import { Chess } from 'chess.js';
import { describe } from './features.mjs';

const files = 'abcdefgh';
const pieces = { n: 320, b: 330, r: 500, q: 900 };
const tagPattern = /^\[([A-Za-z0-9_]+)\s+"((?:[^"\\]|\\.)*)"\]\s*$/gm;

export function headers(pgn) {
    return Object.fromEntries(Array.from(pgn.matchAll(tagPattern), match => [match[1], match[2].replace(/\\(["\\])/g, '$1')]));
}

function square(index) {
    return files[index & 7] + (8 - (index >> 4));
}

function tokens(pgn) {
    const notation = pgn.replace(tagPattern, '');
    const main = [];
    let variation = 0;
    for (const match of notation.matchAll(/\{[^}]*\}|;[^\r\n]*|\(|\)|[^\s(){};]+/g)) {
        const text = match[0];
        if (text === '(') { variation++; continue; }
        if (text === ')') { variation = Math.max(0, variation - 1); continue; }
        if (variation || /^[{;$%]/.test(text)) continue;
        const move = text.replace(/^\d+\.+/, '').replace(/\$\d+$/, '');
        if (move && !/^(?:\.+|1-0|0-1|1\/2-1\/2|\*|e\.p\.)$/.test(move)) main.push(move);
    }
    return main;
}

function resolve(position, san, legal) {
    const text = san.replace(/[+#!?]+$/g, '');
    if (/^[O0]-[O0](?:-[O0])?$/i.test(text)) {
        const step = text.length === 3 ? 2 : -2;
        return (legal ?? position._moves({ piece: 'k' })).find(move => move.piece === 'k' && move.to - move.from === step);
    }
    const match = text.match(/^([KQRBN])?([a-h1-8]{0,2})(x)?([a-h][1-8])(?:=?([QRBNqrbn]))?$/);
    if (!match) return undefined;
    const [, named, source, capture, destination, promotion] = match;
    const kind = named?.toLowerCase() ?? 'p';
    const candidates = (legal ?? position._moves({ piece: kind })).filter(move => {
        if (move.piece !== kind || square(move.to) !== destination || Boolean(move.captured) !== Boolean(capture)
            || move.promotion !== promotion?.toLowerCase()) return false;
        const from = square(move.from);
        return !source || (source.length === 2 ? source === from : from.includes(source));
    });
    return candidates.length === 1 ? candidates[0] : undefined;
}

function feature(position, move) {
    position._makeMove(move);
    const check = position.isCheck();
    position._undoMove();
    return describe({ ...move, from: square(move.from), to: square(move.to), san: check ? '+' : '' });
}

function gameRecords(pgn, tags, white, black, decisions, known) {
    const position = new Chess(tags.FEN);
    const startFen = position.fen();
    const first = position.turn();
    const main = known ?? tokens(pgn);
    const indices = [];
    for (let i = 0; i < main.length; i++) {
        const side = i % 2 ? (first === 'w' ? 'b' : 'w') : first;
        if (side === 'w' ? white : black) indices.push(i);
    }
    const sampled = new Set();
    const count = Math.min(indices.length, decisions);
    for (let k = 0; k < count; k++) sampled.add(indices[Math.floor((k + 0.5) * indices.length / count)]);
    const records = [];
    let material = 0;
    for (const piece of startFen.split(' ', 1)[0].toLowerCase()) material += pieces[piece] ?? 0;

    for (let index = 0; index < main.length; index++) {
        const legal = sampled.has(index) ? position._moves() : null;
        const move = known ? main[index] : resolve(position, main[index], legal);
        if (!move) throw new Error('Could not parse move ' + main[index]);
        const bucket = material <= 2500 ? 2 : (index < 20 ? 0 : 1);
        const a = square(move.from), b = square(move.to);
        const choices = legal?.length > 1 ? Uint16Array.from(legal, option => feature(position, option)) : null;
        position._makeMove(move);
        records.push({
            color: move.color, uci: a + b + (move.promotion ?? ''), bucket, choices,
            mask: describe({ ...move, from: a, to: b, san: position.isCheck() ? '+' : '' }),
        });
        material += (pieces[move.promotion] ?? 0) - (pieces[move.captured] ?? 0);
    }
    return { startFen, records };
}

// chess.js 1.4.0's internal 0x88 moves avoid generating SAN and FEN for every legal alternative.
export function decisionsFromPgn(pgn, tags, white, black, decisions) {
    try {
        return gameRecords(pgn, tags, white, black, decisions);
    } catch {
        const game = new Chess();
        game.loadPgn(pgn);
        return gameRecords(pgn, game.getHeaders(), white, black, decisions, game._history.map(entry => entry.move));
    }
}
