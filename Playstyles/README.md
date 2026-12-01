# RoChess playstyles

The training scripts fit move preferences from public standard-chess PGNs. Magnus and Levy include their public Chess.com archive months. Magnus also uses the PGN Mentor collection. Hikaru, Kasparov, Karpov, Tal, and Capablanca use PGN Mentor. The list of sources and accepted player spellings is in sources.json. Private, unpublished, and unlisted accounts are outside these archives.

The trainer reads the entire available game mainline, deduplicates identical games, counts opening prefixes and move features, and samples up to five of the target player's decisions across each game for the legal-choice fit. Ten percent of games, assigned by a deterministic game hash, provide a held-out set for temperature tuning. Opening counts and style weights are fitted on the training split. The statistics in trained.json include coverage, filtered games, tuning-set log loss versus a uniform legal-move guess, and checksums for each source file. Private game files and downloaded archives stay in .data and are never included in the generated runtime.

## Rebuild

Use Node.js 20 or later, curl, and tar. From this directory run:

```sh
npm ci --ignore-scripts
npm run fetch
npm run train
npm test
```

Run node fetch.mjs --refresh to refresh the archive lists and the latest month. The archive download is serial per account. If a source fails, fetch records its URL in a local manifest and exits with a nonzero status. You can add authorized standard PGNs to .data/<profile-id>/ and add matching player names in sources.json. For independent training jobs, run node train.mjs --shard <profile-id> and then node train.mjs --pack to rebuild the runtime from the resulting fits.

train.mjs generates Profiles.lua and trained.json. ProfileModel.lua is the editable Luau scoring code. The move features are mirrored in features.mjs and ProfileModel.lua. With a Luau CLI available, run luau test/profile.test.luau to exercise the scorer.

## Ranking and forecasts

- The selected engine supplies the anchor move. The online Stockfish API and Vortex each return one move to this client, so alternative ranks use the profile and a local positional estimate. The estimate includes material, piece activity, king cover, and pawn structure.
- A Custom API may additionally return candidates as an array of objects with move and cp keys. Scores are in centipawns from the side-to-move perspective. When it supplies a score for the anchor and the active profile has preferences, the profile may reorder scored moves within 35 centipawns of the anchor. Book frequencies, position phase, and learned features affect the ranking. A reported mate disables this reranking. The existing single-move reply format still works.
- Reply odds are normalized across all legal moves after the primary suggestion. These are model estimates. In Auto from moves, the model updates its mixture of known styles using the opponent's visible moves so far. Selecting a named profile instead uses that profile's published-game tendencies as a study preset. The percentages do not identify a particular human or guarantee what they will play.
- Strategy-only presets use editable weights. The seven player profiles use the fitted phase, move, and repertoire data. Custom slots can choose a strategy and retain an editable opening line.
