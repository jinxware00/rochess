export const names = [
    'capture', 'check', 'castle', 'center', 'develop', 'pawn', 'queen',
    'equalTrade', 'flank', 'fianchetto', 'king', 'pawnLeap', 'forward',
];
const values = { n: 320, b: 330, r: 500, q: 900 };

export function phase(fen, ply) {
    let nonPawnMaterial = 0;
    for (const piece of fen.split(' ', 1)[0].toLowerCase()) {
        nonPawnMaterial += values[piece] ?? 0;
    }
    if (nonPawnMaterial <= 2500) return 2;
    return ply < 20 ? 0 : 1;
}

export function uci(move) {
    return move.from + move.to + (move.promotion ?? '');
}

export function describe(move) {
    const { from, to, color, piece, captured, san, promotion } = move;
    const file = to.charCodeAt(0);
    const rank = Number(to[1]);
    const home = color === 'w' ? '1' : '8';
    const next = color === 'w' ? '2' : '7';
    const checks = [
        Boolean(captured), /[+#]$/.test(san), piece === 'k' && Math.abs(file - from.charCodeAt(0)) === 2,
        to[0] >= 'c' && to[0] <= 'f' && rank >= 3 && rank <= 6,
        (piece === 'n' || piece === 'b') && from[1] === home && to[1] !== home,
        piece === 'p', piece === 'q', captured === piece,
        to[0] <= 'b' || to[0] >= 'g',
        piece === 'b' && from[1] === home && to[1] === next && (to[0] === 'b' || to[0] === 'g'),
        piece === 'k', piece === 'p' && (Math.abs(rank - Number(from[1])) === 2 || Boolean(promotion)),
        color === 'w' ? rank >= 5 : rank <= 4,
    ];
    return checks.reduce((mask, value, index) => mask | (Number(value) << index), 0);
}
