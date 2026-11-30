# RoChess UCI bridge

Run the bridge on the same computer as the Lua client. It requires Node.js 20 or later.

```powershell
npm ci --ignore-scripts
npm start
```

In the Lua menu, open **Engine**, select **Stockfish**, and use **Check engine bridge** to run a short search. Under **Custom UCI**, enter the ID you registered for the engine and run the same check. To change the default port, pass **--port 39128** to the bridge and set **Local bridge port** to the same number in the menu.

The **Search** and **UCI Options** controls configure the selected engine. The move search time remains a time cap in **Depth** mode, and preview searches use their own time limit. The **Use Vortex if bridge fails** toggle is optional.

The Lua client uses `http://127.0.0.1:39127` to discover engines and request moves. Keep the terminal running while using a UCI engine. The optional Stockfish package supplies Stockfish 19 Lite by default.

To use a native Stockfish build or register another UCI-compatible engine, give each executable its own engine ID.

```powershell
npm ci --ignore-scripts --omit=optional
node uci-bridge.mjs --engine "stockfish=C:\Chess\stockfish\stockfish.exe" --engine "lc0=C:\Chess\lc0\lc0.exe"
```

With the optional package omitted and no explicit Stockfish override, the bridge looks for `stockfish` on PATH. For an engine that takes startup arguments, configure the command and arguments as local settings.

```powershell
$env:ROCHESS_UCI_ENGINES = '{"lc0":{"command":"C:\\Chess\\lc0\\lc0.exe","args":["--weights=network.pb.gz"]}}'
node uci-bridge.mjs
```

The bridge listens on IPv4 loopback. The client discovers engines at `GET /v1/engines` and requests a move at `POST /v1/move` with a JSON engine ID, standard FEN or `startpos`, and a UCI move array. The client can specify search time, depth, skill, Elo, threads, and hash. Strength and resource options apply when the selected engine advertises them. Depth and move time both limit the search.
