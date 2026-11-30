import { spawn } from "node:child_process";
import { createServer } from "node:http";
import { createRequire } from "node:module";
import { dirname, join, resolve } from "node:path";
import { createInterface } from "node:readline";
import { fileURLToPath } from "node:url";
import { Chess } from "chess.js";

const HOST = "127.0.0.1";
const DEFAULT_PORT = 39127;
const MAX_BODY_BYTES = 32 * 1024;
const MAX_HISTORY = 4096;
const MAX_SEARCHES = 2;
const UCI_MOVE = /^([a-h][1-8])([a-h][1-8])([qrbn]?)$/;
const ENGINE_ID = /^[a-z0-9][a-z0-9_-]{0,31}$/;
const STANDARD_FEN = /^[1-8prnbqkPRNBQK/]+ [wb] (?:-|(?=[KQkq])K?Q?k?q?) (?:-|[a-h][36]) (?:0|[1-9]\d{0,3}) [1-9]\d{0,4}$/;
const CASTLING_SQUARES = [
    ["K", "w", "e1", "h1"], ["Q", "w", "e1", "a1"],
    ["k", "b", "e8", "h8"], ["q", "b", "e8", "a8"],
];
const require = createRequire(import.meta.url);

class HttpError extends Error {
    constructor(status, message) {
        super(message);
        this.status = status;
    }
}

function engineConfiguration(command, args = []) {
    if (typeof command !== "string" || !command || !Array.isArray(args)
        || args.some((arg) => typeof arg !== "string")) {
        throw new Error("Each engine requires a command and optional string arguments.");
    }
    const hasPath = /[\\/]/.test(command);
    const executable = hasPath ? resolve(command) : command;
    return { executable, args, cwd: hasPath ? dirname(executable) : undefined };
}

function defaultStockfish() {
    try {
        const packageFile = require.resolve("stockfish/package.json");
        const findEngine = require(join(dirname(packageFile), "scripts", "findEngine.js"));
        return engineConfiguration(process.execPath, [findEngine("lite")]);
    } catch (error) {
        if (error.code !== "MODULE_NOT_FOUND") throw error;
    }
    return engineConfiguration("stockfish");
}

function readConfiguration(argv, env) {
    const engines = new Map();
    const setEngine = (id, specification) => {
        if (!ENGINE_ID.test(id)) throw new Error("Engine IDs must be lowercase letters, digits, dashes or underscores.");
        const options = typeof specification === "string" ? { command: specification } : specification;
        if (!options || typeof options !== "object") throw new Error("Invalid engine configuration.");
        engines.set(id, engineConfiguration(options.command, options.args));
    };
    if (env.ROCHESS_UCI_ENGINES) {
        const configured = JSON.parse(env.ROCHESS_UCI_ENGINES);
        if (typeof configured !== "object" || !configured || Array.isArray(configured)) {
            throw new Error("ROCHESS_UCI_ENGINES must be a JSON object.");
        }
        for (const [id, specification] of Object.entries(configured)) setEngine(id, specification);
    }
    let port = DEFAULT_PORT;
    for (let index = 0; index < argv.length; index += 2) {
        const flag = argv[index];
        const value = argv[index + 1] ?? "";
        if (flag === "--port" && /^\d+$/.test(value) && Number(value) >= 1024 && Number(value) <= 65535) {
            port = Number(value);
        } else if (flag === "--engine" && value.includes("=")) {
            const separator = value.indexOf("=");
            setEngine(value.slice(0, separator), value.slice(separator + 1));
        } else {
            throw new Error("Usage: node uci-bridge.mjs [--port 39127] [--engine id=path] …");
        }
    }
    if (!engines.has("stockfish")) engines.set("stockfish", defaultStockfish());
    return { engines, port };
}

function boundedInt(value, name, min, max, fallback) {
    if (value === undefined) return fallback;
    if (!Number.isInteger(value) || value < min || value > max) {
        throw new HttpError(400, name + " must be an integer from " + min + " to " + max + ".");
    }
    return value;
}

function uciMove(text) {
    if (typeof text !== "string" || (text.length !== 4 && text.length !== 5)) return null;
    const parts = UCI_MOVE.exec(text);
    return parts ? { from: parts[1], to: parts[2], promotion: parts[3] || undefined } : null;
}

function validatePosition(chess, fen) {
    const turn = chess.turn();
    const counts = { w: { pieces: 0, pawns: 0 }, b: { pieces: 0, pawns: 0 } };
    for (const piece of chess.board().flat()) {
        if (!piece) continue;
        const count = counts[piece.color];
        count.pieces++;
        if (piece.type === "p") count.pawns++;
        if (count.pieces > 16 || count.pawns > 8) throw new Error("Too many pieces.");
        if (piece.type === "k" && piece.color !== turn && chess.isAttacked(piece.square, turn)) {
            throw new Error("The side that just moved is in check.");
        }
    }
    const rights = fen.split(" ")[2];
    for (const [right, color, kingSquare, rookSquare] of CASTLING_SQUARES) {
        if (!rights.includes(right)) continue;
        const king = chess.get(kingSquare);
        const rook = chess.get(rookSquare);
        if (king?.type !== "k" || king.color !== color || rook?.type !== "r" || rook.color !== color) {
            throw new Error("Castling rights do not match the position.");
        }
    }
}

function moveRequest(body, engines) {
    if (!body || typeof body !== "object" || Array.isArray(body)) {
        throw new HttpError(400, "The request must be a JSON object.");
    }
    const { engine, fen, moves = [] } = body;
    if (typeof engine !== "string" || !engines.has(engine)) {
        throw new HttpError(400, "Unknown engine ID.");
    }
    if (typeof fen !== "string" || fen.length > 200 || fen.trim() !== fen
        || (fen !== "startpos" && !STANDARD_FEN.test(fen))) {
        throw new HttpError(400, "Use a six-field standard FEN or startpos.");
    }
    if (!Array.isArray(moves) || moves.length > MAX_HISTORY) {
        throw new HttpError(400, "Provide an array of at most " + MAX_HISTORY + " UCI moves.");
    }
    let chess;
    try {
        chess = fen === "startpos" ? new Chess() : new Chess(fen);
        if (fen !== "startpos") validatePosition(chess, fen);
    } catch {
        throw new HttpError(400, "Invalid FEN.");
    }
    const position = fen === "startpos" ? "startpos" : "fen " + chess.fen({ forceEnpassantSquare: true });
    for (const [index, text] of moves.entries()) {
        const move = uciMove(text);
        try {
            if (!move || !chess.move(move)) throw new Error("Invalid move");
        } catch {
            throw new HttpError(400, "Illegal UCI move at index " + index + ".");
        }
    }
    return {
        engine,
        chess,
        position: moves.length ? position + " moves " + moves.join(" ") : position,
        moveTimeMs: boundedInt(body.moveTimeMs, "moveTimeMs", 50, 5000, 750),
        depth: boundedInt(body.depth, "depth", 1, 30),
        skillLevel: boundedInt(body.skillLevel, "skillLevel", 0, 20),
        elo: boundedInt(body.elo, "elo", 800, 4000),
        threads: boundedInt(body.threads, "threads", 1, 4),
        hashMb: boundedInt(body.hashMb, "hashMb", 16, 256),
    };
}

function runEngine(configuration, position, signal) {
    if (position.chess.moves().length === 0) return Promise.resolve(null);
    return new Promise((resolveMove, rejectMove) => {
        const { executable, args, cwd } = configuration;
        const child = spawn(executable, args, {
            cwd,
            shell: false,
            windowsHide: true,
            stdio: ["pipe", "pipe", "ignore"],
        });
        const lines = createInterface({ input: child.stdout });
        const options = new Map();
        let stage = "uci";
        let settled = false;
        let timer;

        function settle(error, move) {
            if (settled) return;
            settled = true;
            clearTimeout(timer);
            signal.removeEventListener("abort", abort);
            lines.close();
            child.stdin.destroy();
            child.stdout.destroy();
            child.kill();
            if (error) rejectMove(error);
            else resolveMove(move);
        }

        function abort() {
            settle(new HttpError(499, "Request closed."));
        }

        function timeout(delay, message) {
            clearTimeout(timer);
            timer = setTimeout(() => settle(new HttpError(504, message)), delay);
        }

        function send(line) {
            child.stdin.write(line + "\n");
        }

        function setOption(name, value) {
            const option = options.get(name);
            if (!option || value === undefined) return;
            if (typeof value === "number" && option.min !== undefined) {
                value = Math.max(option.min, Math.min(option.max, value));
            }
            send("setoption name " + option.name + " value " + value);
        }

        child.once("error", () => settle(new HttpError(502, "The configured engine could not be started.")));
        child.once("close", () => settle(new HttpError(502, "The engine exited before returning a move.")));
        child.stdin.on("error", () => settle(new HttpError(502, "Could not write to the engine.")));
        child.stdout.on("error", () => settle(new HttpError(502, "Could not read the engine response.")));
        if (signal.aborted) {
            abort();
            return;
        }
        signal.addEventListener("abort", abort, { once: true });
        timeout(5000, "The engine did not complete its UCI handshake.");

        lines.on("line", (raw) => {
            const line = raw.trim();
            if (stage === "uci") {
                const option = /^option name (.+?) type (spin|check)(?: .*)?$/.exec(line);
                if (option) {
                    const bounds = option[2] === "spin" && / min (-?\d+) max (-?\d+)(?: |$)/.exec(line);
                    options.set(option[1].toLowerCase(), {
                        name: option[1],
                        min: bounds ? Number(bounds[1]) : undefined,
                        max: bounds ? Number(bounds[2]) : undefined,
                    });
                }
                if (line !== "uciok") return;
                setOption("threads", position.threads);
                setOption("hash", position.hashMb);
                setOption("skill level", position.skillLevel);
                if (options.has("uci_elo") && options.has("uci_limitstrength")) {
                    setOption("uci_limitstrength", position.elo !== undefined);
                    setOption("uci_elo", position.elo);
                }
                stage = "ready";
                send("isready");
            } else if (stage === "ready" && line === "readyok") {
                stage = "search";
                timeout(position.moveTimeMs + 2500, "The engine exceeded its search timeout.");
                send("position " + position.position);
                send("go movetime " + position.moveTimeMs + (position.depth === undefined ? "" : " depth " + position.depth));
            } else if (stage === "search" && line.startsWith("bestmove ")) {
                const text = line.split(/\s+/)[1];
                const move = uciMove(text);
                try {
                    if (!move || !position.chess.move(move)) throw new Error("Invalid move");
                    settle(null, text);
                } catch {
                    settle(new HttpError(502, "The engine returned an invalid or illegal move."));
                }
            }
        });
        send("uci");
    });
}

function json(response, status, value) {
    if (response.destroyed) return;
    const body = JSON.stringify(value);
    response.writeHead(status, {
        "Content-Type": "application/json; charset=utf-8",
        "Content-Length": Buffer.byteLength(body),
        "Cache-Control": "no-store",
        "X-Content-Type-Options": "nosniff",
    });
    response.end(body);
}

async function readBody(request) {
    if (!/^application\/json(?:\s*;\s*charset=utf-8)?$/i.test(request.headers["content-type"] ?? "")) {
        throw new HttpError(415, "Content-Type must be application/json.");
    }
    if (Number(request.headers["content-length"]) > MAX_BODY_BYTES) {
        throw new HttpError(413, "Request body is too large.");
    }
    const buffers = [];
    let bytes = 0;
    for await (const buffer of request.iterator({ destroyOnReturn: false })) {
        bytes += buffer.length;
        if (bytes > MAX_BODY_BYTES) throw new HttpError(413, "Request body is too large.");
        buffers.push(buffer);
    }
    try {
        return JSON.parse(Buffer.concat(buffers).toString("utf8"));
    } catch {
        throw new HttpError(400, "Invalid JSON.");
    }
}

export function createBridge({ engines, port }) {
    let searches = 0;
    const server = createServer({ headersTimeout: 3000, requestTimeout: 5000 }, async (request, response) => {
        const validHost = request.headers.host === HOST + ":" + port || request.headers.host === "localhost:" + port;
        if (!validHost || request.headers.origin !== undefined) {
            response.setHeader("Connection", "close");
            json(response, 403, { error: "Only local requests without an Origin are accepted." });
            return;
        }
        if (request.method === "GET" && request.url === "/v1/engines") {
            json(response, 200, { engines: [...engines.keys()].map((id) => ({ id })) });
            return;
        }
        if (request.method !== "POST" || request.url !== "/v1/move") {
            json(response, 404, { error: "Unknown route." });
            return;
        }
        const abort = new AbortController();
        response.once("close", () => {
            if (!response.writableEnded) abort.abort();
        });
        try {
            const position = moveRequest(await readBody(request), engines);
            if (searches >= MAX_SEARCHES) throw new HttpError(429, "The engine bridge is busy.");
            searches++;
            try {
                const move = await runEngine(engines.get(position.engine), position, abort.signal);
                json(response, 200, { engine: position.engine, move });
            } finally {
                searches--;
            }
        } catch (error) {
            if (!request.readableEnded) {
                response.setHeader("Connection", "close");
                request.resume();
            }
            const status = error instanceof HttpError ? error.status : 500;
            json(response, status, { error: status === 500 ? "Unexpected bridge error." : error.message });
        }
    });
    server.maxConnections = 16;
    server.setTimeout(13000, (socket) => socket.destroy());
    return server;
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
    try {
        const configuration = readConfiguration(process.argv.slice(2), process.env);
        const server = createBridge(configuration);
        server.on("error", (error) => {
            console.error("Could not start the UCI bridge: " + error.message);
            process.exitCode = 1;
        });
        server.listen(configuration.port, HOST, () => {
            console.log("UCI bridge listening at http://" + HOST + ":" + configuration.port);
            console.log("Configured engines: " + [...configuration.engines.keys()].join(", "));
        });
    } catch (error) {
        console.error(error.message);
        process.exitCode = 1;
    }
}
