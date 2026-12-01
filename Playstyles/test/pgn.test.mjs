import assert from 'node:assert/strict';
import test from 'node:test';
import { Chess } from 'chess.js';
import { describe, names, uci } from '../features.mjs';
import { decisionsFromPgn, headers } from '../pgn.mjs';

test('annotated mainline and every sampled choice match chess.js', () => {
    const pgn = [
        '[Event "Fixture"]', '[White "Carlsen,M"]', '[Black "Opponent"]', '',
        '1. e4 {comment} e5 2. Nf3 (2. Bc4 (2. Nc3) Nc6) Nc6 3. Bc4 Nf6',
        '4. O-O Be7 5. Re1 O-O 6. d4 exd4 7. Nxd4 Nxd4 8. Qxd4 *',
    ].join('\r\n');
    const tags = headers(pgn);
    assert.equal(tags.White, 'Carlsen,M');
    const { records } = decisionsFromPgn(pgn, tags, true, true, 30);
    const reference = new Chess();
    reference.loadPgn(pgn);
    const history = reference.history({ verbose: true });
    assert.deepEqual(records.map(move => move.uci), history.map(uci));
    assert.deepEqual(records.map(move => move.mask), history.map(describe));
    for (const [index, record] of records.entries()) {
        const legal = new Chess(history[index].before).moves({ verbose: true }).map(describe).sort((a, b) => a - b);
        assert.deepEqual([...record.choices].sort((a, b) => a - b), legal);
    }
    assert.ok(records[6].mask & (1 << names.indexOf('castle')));
});

test('underpromotion and a setup position keep their real phase', () => {
    const pgn = '[Event "Promotion"]\n[SetUp "1"]\n[FEN "7k/P7/8/8/8/8/8/4K3 w - - 0 1"]\n\n1. a8=N *';
    const { records } = decisionsFromPgn(pgn, headers(pgn), true, false, 5);
    assert.equal(records[0].uci, 'a7a8n');
    assert.equal(records[0].bucket, 2);
    assert.ok(records[0].mask & (1 << names.indexOf('pawnLeap')));
});
