local Build = require("../ProfileModel")
local Model = Build({})
local Context = { phase = 1 }
local Center = bit32.lshift(1, 3)
local Candidates = {
    { move = "h2h3", mask = 0, quality = 0 },
    { move = "e2e4", mask = Center, quality = 0 },
    { move = "a2a4", mask = 0, quality = -350 },
    { move = "g1f3", mask = 0, quality = 0 },
}
local EngineOnly = Model.Rank(Candidates, "h2h3", "central", Context)
assert(EngineOnly[1].move == "h2h3")
assert(EngineOnly[2].move == "e2e4" and EngineOnly[2].source == "profile")

local Scores = { h2h3 = 0, e2e4 = -5, a2a4 = -60 }
local Styled = Model.Rank(Candidates, "h2h3", "central", Context, Scores)
assert(Styled[1].move == "e2e4" and Styled[1].source == "engine + profile")
local Neutral = Model.Rank(Candidates, "h2h3", "neutral", Context, Scores)
assert(Neutral[1].move == "h2h3" and Neutral[2].source == "engine")

local Forecast = Model.Predict(Candidates, "central", {}, Context)
local Total = 0
for _, Entry in ipairs(Forecast) do Total += Entry.probability end
assert(#Forecast == 4 and Forecast[1].move == "e2e4")
assert(math.abs(Total - 1) < 1e-12)
assert(Forecast[1].probability + Forecast[2].probability + Forecast[3].probability < 1)
assert(#Model.Predict({}, "auto", {}, Context) == 0)
print("PASS single-move anchors, bounded MultiPV style reranking, and normalized reply probabilities")
