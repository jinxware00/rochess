-- Generated with node train.mjs using Playstyles sources. Edit ProfileModel.lua for scoring changes.
local Build = (function()
return function(Trained)
    local Model = {}
    local Values = { p = 100, n = 320, b = 330, r = 500, q = 900, k = 0 }
    local Files = "abcdefgh"
    local StrategyWeights = {
        tactical = {0.8, 1.4, 0.0, 0.25, 0.35, -0.25, 0.1, -0.1, -0.1, 0.0, -0.25, 0.35, 0.85},
        positional = {-0.25, -0.25, 0.45, 1.0, 0.65, 0.1, -0.55, -0.35, 0.05, 0.65, 0.0, 0.2, 0.15},
        solid = {0.0, -0.3, 1.35, 0.4, 0.7, 0.0, -0.8, 0.65, 0.0, 0.6, -0.2, 0.0, -0.25},
        endgame = {0.85, -0.25, 0.1, 0.35, 0.15, 0.5, -0.65, 1.15, -0.15, 0.0, 0.75, 0.6, 0.35},
        counterattack = {0.55, 0.65, 0.4, 0.55, 0.6, 0.2, -0.25, -0.25, -0.1, 0.45, -0.15, 0.35, 0.45},
        gambit = {0.1, 0.95, 0.25, 0.8, 1.1, 0.3, -0.45, -0.6, -0.2, 0.05, -0.35, 0.8, 0.7},
        flank = {-0.1, 0.1, 0.65, 0.05, 0.45, 0.4, -0.2, -0.15, 0.95, 1.35, -0.2, 0.3, 0.2},
        central = {0.1, 0.25, 0.55, 1.45, 0.8, 0.2, -0.4, 0.15, -0.45, 0.15, -0.1, 0.5, 0.25},
    }
    local TrainedIds = {}
    for Id in pairs(Trained) do table.insert(TrainedIds, Id) end
    table.sort(TrainedIds)

    local function SideOf(Piece)
        return Piece == Piece:upper() and "w" or "b"
    end

    function Model.Phase(Board, Ply)
        local NonPawnMaterial = 0
        for _, Piece in pairs(Board) do
            local Kind = Piece:lower()
            if Kind ~= "p" then NonPawnMaterial += Values[Kind] end
        end
        if NonPawnMaterial <= 2500 then return 3 end
        return Ply < 20 and 1 or 2
    end

    function Model.Describe(Board, Uci, Side, Check)
        local From, To = Uci:sub(1, 2), Uci:sub(3, 4)
        local Kind = Board[From]:lower()
        local Taken = Board[To]
        if not Taken and Kind == "p" and From:byte(1) ~= To:byte(1) then Taken = "p" end
        local File, Rank = To:sub(1, 1), tonumber(To:sub(2, 2))
        local Home = Side == "w" and "1" or "8"
        local Next = Side == "w" and "2" or "7"
        local Flags = {
            Taken ~= nil, Check, Kind == "k" and math.abs(To:byte(1) - From:byte(1)) == 2,
            File >= "c" and File <= "f" and Rank >= 3 and Rank <= 6,
            (Kind == "n" or Kind == "b") and From:sub(2) == Home and To:sub(2) ~= Home,
            Kind == "p", Kind == "q", Taken ~= nil and Taken:lower() == Kind,
            File <= "b" or File >= "g",
            Kind == "b" and From:sub(2) == Home and To:sub(2) == Next and (File == "b" or File == "g"),
            Kind == "k", Kind == "p" and (math.abs(Rank - tonumber(From:sub(2, 2))) == 2 or #Uci == 5),
            (Side == "w" and Rank >= 5) or (Side == "b" and Rank <= 4),
        }
        local Mask = 0
        for Index, Enabled in ipairs(Flags) do
            if Enabled then Mask = bit32.bor(Mask, bit32.lshift(1, Index - 1)) end
        end
        return Mask
    end

    -- Centipawn-scale positional estimate for engines that return a single move.
    function Model.Evaluate(Board, Side, Phase, Destination, Exposed)
        local Total = { w = 0, b = 0 }
        local Bishops = { w = 0, b = 0 }
        local Pawns = { w = {}, b = {} }
        for Square, Piece in pairs(Board) do
            if Piece:lower() == "p" then
                local File, Rank = Square:byte(1) - 96, Square:byte(2) - 48
                local SidePawns = Pawns[SideOf(Piece)]
                local Column = SidePawns[File]
                if not Column then Column = {}; SidePawns[File] = Column end
                table.insert(Column, Rank)
            end
        end
        for Square, Piece in pairs(Board) do
            local Color, Kind = SideOf(Piece), Piece:lower()
            local Enemy = Color == "w" and "b" or "w"
            local File, Rank = Square:byte(1) - 96, Square:byte(2) - 48
            local Progress = Color == "w" and Rank - 2 or 7 - Rank
            local Center = 7 - math.abs(File - 4.5) - math.abs(Rank - 4.5)
            local Score = Values[Kind]
            if Kind == "n" then
                Score += Center * 8
            elseif Kind == "b" then
                Bishops[Color] += 1
                Score += Center * 4
            elseif Kind == "r" then
                if not Pawns[Color][File] then Score += Pawns[Enemy][File] and 10 or 22 end
                if Progress == 5 then Score += 15 end
            elseif Kind == "q" then
                Score += Center * (Phase == 1 and -2 or 2)
            elseif Kind == "k" then
                if Phase == 3 then
                    Score += Center * 8
                else
                    for Near = math.max(1, File - 1), math.min(8, File + 1) do
                        local PawnSquare = Files:sub(Near, Near) .. (Rank + (Color == "w" and 1 or -1))
                        if Board[PawnSquare] == (Color == "w" and "P" or "p") then Score += 10 end
                    end
                end
            else
                Score += 3 * Progress
                if #Pawns[Color][File] > 1 then Score -= 11 end
                if not Pawns[Color][File - 1] and not Pawns[Color][File + 1] then Score -= 13 end
                local Passed = true
                for Near = File - 1, File + 1 do
                    for _, OppRank in ipairs(Pawns[Enemy][Near] or {}) do
                        if (Color == "w" and OppRank > Rank) or (Color == "b" and OppRank < Rank) then
                            Passed = false
                        end
                    end
                end
                if Passed then Score += 12 + math.max(0, Progress) ^ 2 * (Phase == 3 and 4 or 2) end
            end
            Total[Color] += Score
        end
        if Bishops.w >= 2 then Total.w += 24 end
        if Bishops.b >= 2 then Total.b += 24 end
        local Score = Side == "w" and Total.w - Total.b or Total.b - Total.w
        if Exposed and Board[Destination] then Score -= Values[Board[Destination]:lower()] * 0.68 end
        return Score
    end

    local function Style(Id, Phase)
        local Profile = Trained[Id]
        if Profile then return Profile.phases[Phase], Profile end
        local Weights = StrategyWeights[Id]
        if Weights then return { weights = Weights, temperature = 1.2 } end
        return nil
    end

    local function StyleScore(Id, Candidate, Context, Count)
        local Phase, Profile = Style(Id, Context.phase)
        if not Phase then return 0 end
        local Score = 0
        for Index, Weight in ipairs(Phase.weights) do
            if bit32.btest(Candidate.mask, bit32.lshift(1, Index - 1)) then Score += Weight end
        end
        Score /= Phase.temperature
        local Book = Profile and Context.prefix and Profile.openings[Context.prefix]
        if Book then
            local Visits = 0
            for _, Frequency in pairs(Book) do Visits += Frequency end
            local Probability = ((Book[Candidate.move] or 0) + 2) / (Visits + 2 * Count)
            Score += math.clamp(math.log(Probability * Count), -1.25, 1.5) * 0.7
        end
        return Score
    end

    function Model.Rank(Candidates, EngineMove, ProfileId, Context, EngineScores)
        local Count = #Candidates
        local EngineReference = EngineScores and EngineScores[EngineMove]
        local Styled = Style(ProfileId, Context.phase) ~= nil
        local Ranked = {}
        for _, Candidate in ipairs(Candidates) do
            local StyleBias = math.clamp(StyleScore(ProfileId, Candidate, Context, Count) * 22, -32, 32)
            local Centipawns = EngineScores and EngineScores[Candidate.move]
            local Quality = Centipawns or Candidate.quality
            local Tier
            if Candidate.move == EngineMove and (not EngineReference or not Styled) then
                Tier = 3
            elseif Centipawns ~= nil then
                Tier = EngineReference and Centipawns >= EngineReference - 35 and 2 or 1
            else
                Tier = 0
            end
            table.insert(Ranked, {
                move = Candidate.move, score = Quality + StyleBias, tier = Tier,
                source = Centipawns ~= nil and (Styled and "engine + profile" or "engine")
                    or (Candidate.move == EngineMove and "engine" or "profile"),
            })
        end
        table.sort(Ranked, function(A, B)
            if A.tier ~= B.tier then return A.tier > B.tier end
            if A.score ~= B.score then return A.score > B.score end
            return A.move < B.move
        end)
        return Ranked
    end

    local function Normalize(Logits)
        local Peak = -math.huge
        for _, Logit in ipairs(Logits) do Peak = math.max(Peak, Logit) end
        local Total = 0
        for Index, Logit in ipairs(Logits) do
            local Value = math.exp(Logit - Peak)
            Logits[Index] = Value
            Total += Value
        end
        for Index, Value in ipairs(Logits) do Logits[Index] = Value / Total end
        return Logits
    end

    local function ProfileProbabilities(Evidence)
        local Logits = {}
        local Count = #Evidence
        for Index, Id in ipairs(TrainedIds) do
            local LogLikelihood = 0
            for _, Observation in ipairs(Evidence) do
                local Rates = Trained[Id].phases[Observation.phase].rates
                for Feature, Rate in ipairs(Rates) do
                    local Seen = bit32.btest(Observation.mask, bit32.lshift(1, Feature - 1))
                    LogLikelihood += math.log(math.clamp(Seen and Rate or (1 - Rate), 0.025, 0.975))
                end
            end
            Logits[Index] = LogLikelihood / math.max(8, math.sqrt(Count) * 2.5)
        end
        return Normalize(Logits)
    end

    function Model.Predict(Candidates, ProfileId, Evidence, Context)
        local Peak = -math.huge
        for _, Candidate in ipairs(Candidates) do Peak = math.max(Peak, Candidate.quality) end
        local function Distribution(Id)
            local Logits = {}
            for Index, Candidate in ipairs(Candidates) do
                Logits[Index] = StyleScore(Id, Candidate, Context, #Candidates)
                    + math.clamp((Candidate.quality - Peak) / 180, -5, 0)
            end
            return Normalize(Logits)
        end

        local Probabilities
        if ProfileId == "auto" and #TrainedIds > 0 then
            local Mixture = ProfileProbabilities(Evidence)
            local Strength = math.min(0.8, 0.35 + #Evidence * 0.03)
            Probabilities = Distribution("neutral")
            for Index, Chance in ipairs(Probabilities) do Probabilities[Index] = Chance * (1 - Strength) end
            for ProfileIndex, Id in ipairs(TrainedIds) do
                for Index, Chance in ipairs(Distribution(Id)) do
                    Probabilities[Index] += Chance * Strength * Mixture[ProfileIndex]
                end
            end
        else
            Probabilities = Distribution(ProfileId)
        end
        local Ranked = {}
        for Index, Candidate in ipairs(Candidates) do
            Ranked[Index] = { move = Candidate.move, probability = Probabilities[Index] }
        end
        table.sort(Ranked, function(A, B)
            if A.probability ~= B.probability then return A.probability > B.probability end
            return A.move < B.move
        end)
        return Ranked
    end

    function Model.GameCount(Id)
        return Trained[Id] and Trained[Id].games or 0
    end

    return Model
end

end)()
return Build({
    ["magnus"] = {
        ["name"] = "Magnus Carlsen",
        ["games"] = 17677,
        ["phases"] = {{
            ["weights"] = {0.8933, 0.0609, 0.8045, 0.6678, 0.8644, 0.3968, -0.3399, 0.6119, -0.1733, 0.5365, 0.3495, -0.1524, -0.33},
            ["rates"] = {0.1294, 0.0114, 0.0568, 0.5945, 0.311, 0.4514, 0.0471, 0.0687, 0.2955, 0.0409, 0.0608, 0.1865, 0.1244},
            ["temperature"] = 0.8,
        }, {
            ["weights"] = {1.1625, 0.2331, 0.152, 0.2085, 0.2959, 0.3483, -0.2132, 0.7911, -0.2395, 0.0356, -0.0207, -0.1345, 0.0638},
            ["rates"] = {0.2773, 0.0534, 0.0135, 0.4009, 0.0536, 0.227, 0.1728, 0.1076, 0.3586, 0.0048, 0.071, 0.0389, 0.3261},
            ["temperature"] = 0.8,
        }, {
            ["weights"] = {0.9745, 0.5212, 0.0009, 0.3034, 0.0464, 0.4187, -0.0611, 0.4108, -0.06, 0, 0.1596, -0.0502, 0.2843},
            ["rates"] = {0.1671, 0.1251, 0.0001, 0.3941, 0.0139, 0.1991, 0.0588, 0.0461, 0.4087, 0.0008, 0.2842, 0.0308, 0.4621},
            ["temperature"] = 0.8,
        }},
        ["openings"] = {
            [""] = {
                ["e2e4"] = 3658,
                ["d2d4"] = 2344,
                ["g1f3"] = 721,
                ["c2c4"] = 534,
                ["b2b3"] = 158,
                ["g2g3"] = 142,
                ["f2f4"] = 60,
                ["h2h4"] = 60,
            },
            ["e2e4"] = {
                ["c7c5"] = 1308,
                ["e7e5"] = 910,
                ["e7e6"] = 315,
                ["g7g6"] = 311,
                ["c7c6"] = 301,
                ["d7d5"] = 172,
                ["g8f6"] = 131,
                ["d7d6"] = 113,
            },
            ["d2d4"] = {
                ["g8f6"] = 1387,
                ["d7d5"] = 795,
                ["g7g6"] = 151,
                ["f7f5"] = 81,
                ["e7e6"] = 69,
                ["d7d6"] = 67,
                ["c7c5"] = 45,
                ["b8c6"] = 39,
            },
            ["d2d4 g8f6"] = {
                ["c2c4"] = 1072,
                ["g1f3"] = 203,
                ["c1f4"] = 148,
                ["b1c3"] = 139,
                ["c1g5"] = 48,
                ["c2c3"] = 22,
                ["g2g4"] = 6,
                ["g2g3"] = 3,
            },
            ["e2e4 c7c5"] = {
                ["g1f3"] = 1029,
                ["b1c3"] = 198,
                ["c2c3"] = 66,
                ["a2a3"] = 27,
                ["g1e2"] = 15,
                ["b2b3"] = 14,
                ["h2h3"] = 14,
                ["d1h5"] = 10,
            },
            ["e2e4 e7e5"] = {
                ["g1f3"] = 1024,
                ["f2f4"] = 111,
                ["b1c3"] = 100,
                ["f1c4"] = 50,
                ["d2d4"] = 25,
                ["d1h5"] = 9,
                ["d2d3"] = 5,
                ["g1e2"] = 5,
            },
            ["e2e4 c7c5 g1f3"] = {
                ["d7d6"] = 363,
                ["b8c6"] = 362,
                ["e7e6"] = 262,
                ["a7a6"] = 34,
                ["g7g6"] = 21,
                ["b7b6"] = 12,
                ["g8f6"] = 2,
            },
            ["d2d4 g8f6 c2c4"] = {
                ["e7e6"] = 592,
                ["g7g6"] = 282,
                ["c7c5"] = 69,
                ["b7b6"] = 30,
                ["d7d6"] = 12,
                ["c7c6"] = 10,
                ["b8c6"] = 3,
                ["b7b5"] = 2,
            },
            ["e2e4 e7e5 g1f3 b8c6"] = {
                ["f1b5"] = 566,
                ["f1c4"] = 196,
                ["b1c3"] = 58,
                ["d2d4"] = 56,
                ["c2c3"] = 4,
                ["d2d3"] = 3,
                ["g2g3"] = 3,
            },
            ["e2e4 e7e5 g1f3"] = {
                ["b8c6"] = 776,
                ["d7d6"] = 30,
                ["g8f6"] = 16,
                ["d7d5"] = 2,
                ["f7f5"] = 1,
            },
            ["g1f3"] = {
                ["g8f6"] = 254,
                ["d7d5"] = 181,
                ["g7g6"] = 92,
                ["c7c5"] = 61,
                ["b7b6"] = 34,
                ["e7e6"] = 22,
                ["f7f5"] = 18,
                ["d7d6"] = 13,
            },
            ["d2d4 g8f6 c2c4 e7e6"] = {
                ["g1f3"] = 367,
                ["b1c3"] = 308,
                ["g2g3"] = 18,
                ["c1f4"] = 3,
                ["e2e3"] = 1,
                ["f2f3"] = 1,
                ["g2g4"] = 1,
            },
            ["e2e4 c7c5 g1f3 d7d6"] = {
                ["d2d4"] = 304,
                ["f1b5"] = 94,
                ["f1c4"] = 94,
                ["b1c3"] = 20,
                ["c2c3"] = 19,
                ["f1e2"] = 2,
                ["b2b4"] = 1,
                ["g2g3"] = 1,
            },
            ["d2d4 d7d5"] = {
                ["c2c4"] = 370,
                ["g1f3"] = 57,
                ["c1f4"] = 49,
                ["b1c3"] = 40,
                ["c2c3"] = 7,
                ["c1g5"] = 5,
                ["f2f3"] = 2,
                ["e2e3"] = 1,
            },
            ["d2d4 d7d5 c2c4"] = {
                ["e7e6"] = 267,
                ["c7c6"] = 142,
                ["d5c4"] = 43,
                ["c7c5"] = 15,
                ["e7e5"] = 14,
                ["g8f6"] = 13,
                ["c8f5"] = 6,
                ["b8c6"] = 1,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1b5"] = {
                ["a7a6"] = 269,
                ["g8f6"] = 139,
                ["g8e7"] = 20,
                ["g7g6"] = 11,
                ["f8b4"] = 10,
                ["f7f5"] = 5,
                ["f8c5"] = 4,
                ["a7a5"] = 2,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1b5 a7a6"] = {
                ["b5a4"] = 334,
                ["b5c6"] = 10,
            },
            ["d2d4 g8f6 c2c4 e7e6 g1f3"] = {
                ["d7d5"] = 181,
                ["b7b6"] = 98,
                ["f8b4"] = 59,
                ["a7a6"] = 2,
                ["c7c5"] = 2,
                ["h7h6"] = 1,
            },
            ["c2c4"] = {
                ["e7e5"] = 109,
                ["c7c5"] = 47,
                ["g8f6"] = 47,
                ["g7g6"] = 43,
                ["e7e6"] = 18,
                ["g7g5"] = 13,
                ["b7b6"] = 11,
                ["c7c6"] = 10,
            },
            ["d2d4 g8f6 c2c4 g7g6"] = {
                ["b1c3"] = 258,
                ["g2g3"] = 22,
                ["g1f3"] = 21,
                ["h2h4"] = 7,
                ["f2f3"] = 5,
            },
            ["e2e4 c7c5 g1f3 d7d6 d2d4 c5d4"] = {
                ["f3d4"] = 270,
                ["d1d4"] = 28,
                ["d1d3"] = 1,
                ["f1b5"] = 1,
            },
            ["g1f3 g8f6"] = {
                ["g2g3"] = 182,
                ["c2c4"] = 79,
                ["d2d4"] = 13,
                ["b2b3"] = 12,
                ["d2d3"] = 3,
                ["b1c3"] = 2,
                ["b2b4"] = 1,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1b5 a7a6 b5a4 g8f6"] = {
                ["e1g1"] = 197,
                ["d2d3"] = 75,
                ["b1c3"] = 7,
            },
            ["d2d4 g8f6 c2c4 e7e6 g1f3 d7d5"] = {
                ["b1c3"] = 162,
                ["g2g3"] = 91,
                ["c4d5"] = 11,
                ["e2e3"] = 8,
                ["c1g5"] = 2,
                ["a2a3"] = 1,
            },
            ["g1f3 d7d5"] = {
                ["g2g3"] = 201,
                ["c2c4"] = 19,
                ["b2b3"] = 18,
                ["d2d4"] = 16,
                ["e2e3"] = 12,
                ["d2d3"] = 4,
                ["b1c3"] = 3,
                ["b1a3"] = 2,
            },
            ["e2e4 e7e6"] = {
                ["d2d4"] = 172,
                ["g1f3"] = 25,
                ["b2b3"] = 18,
                ["b1c3"] = 16,
                ["d2d3"] = 12,
                ["f2f4"] = 9,
                ["d1e2"] = 8,
                ["g2g3"] = 6,
            },
            ["e2e4 c7c5 g1f3 d7d6 d2d4 c5d4 f3d4 g8f6"] = {
                ["b1c3"] = 253,
                ["f2f3"] = 7,
                ["d1e2"] = 2,
                ["f1c4"] = 2,
                ["f1d3"] = 2,
            },
            ["e2e4 e7e6 d2d4"] = {
                ["d7d5"] = 249,
                ["a7a6"] = 8,
                ["b7b6"] = 3,
                ["e8e7"] = 3,
                ["d7d6"] = 2,
                ["c7c5"] = 1,
            },
            ["e2e4 g7g6 d2d4"] = {
                ["f8g7"] = 140,
                ["d7d6"] = 100,
                ["g8f6"] = 22,
                ["c7c6"] = 1,
                ["d7d5"] = 1,
                ["e7e6"] = 1,
            },
            ["d2d4 g8f6 g1f3"] = {
                ["g7g6"] = 64,
                ["e7e6"] = 56,
                ["b7b6"] = 49,
                ["d7d5"] = 41,
                ["d7d6"] = 25,
                ["c7c5"] = 20,
                ["b7b5"] = 5,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1b5 a7a6 b5a4"] = {
                ["g8f6"] = 244,
                ["d7d6"] = 8,
                ["g7g6"] = 2,
            },
            ["e2e4 c7c5 g1f3 d7d6 d2d4"] = {
                ["c5d4"] = 247,
                ["g8f6"] = 3,
            },
            ["e2e4 c7c6"] = {
                ["d2d4"] = 132,
                ["g1f3"] = 62,
                ["f1c4"] = 24,
                ["b1c3"] = 14,
                ["c2c4"] = 7,
                ["d2d3"] = 5,
                ["e4e5"] = 2,
                ["g1e2"] = 2,
            },
            ["d2d4 g8f6 c2c4 e7e6 b1c3 f8b4"] = {
                ["e2e3"] = 55,
                ["g1f3"] = 53,
                ["a2a3"] = 49,
                ["f2f3"] = 30,
                ["d1c2"] = 27,
                ["g2g3"] = 4,
                ["c1d2"] = 3,
                ["c1g5"] = 3,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1c4"] = {
                ["g8f6"] = 120,
                ["f8c5"] = 101,
                ["f8e7"] = 4,
                ["d7d6"] = 3,
            },
            ["e2e4 c7c5 g1f3 b8c6"] = {
                ["f1b5"] = 119,
                ["d2d4"] = 47,
                ["f1c4"] = 26,
                ["b1c3"] = 24,
                ["b2b4"] = 6,
                ["c2c3"] = 3,
                ["d2d3"] = 1,
                ["f1d3"] = 1,
            },
            ["e2e4 c7c5 g1f3 d7d6 d2d4 c5d4 f3d4"] = {
                ["g8f6"] = 225,
            },
            ["e2e4 c7c5 g1f3 d7d6 d2d4 c5d4 f3d4 g8f6 b1c3"] = {
                ["a7a6"] = 138,
                ["g7g6"] = 48,
                ["c8d7"] = 19,
                ["b8c6"] = 8,
                ["e7e6"] = 7,
                ["e7e5"] = 1,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1b5 a7a6 b5a4 g8f6 e1g1"] = {
                ["f8e7"] = 175,
                ["b7b5"] = 26,
                ["f6e4"] = 12,
                ["f8c5"] = 7,
                ["d7d6"] = 1,
            },
            ["d2d4 g8f6 c2c4 g7g6 b1c3"] = {
                ["f8g7"] = 171,
                ["d7d5"] = 44,
                ["d7d6"] = 2,
            },
            ["d2d4 g8f6 c2c4 e7e6 b1c3"] = {
                ["f8b4"] = 165,
                ["d7d5"] = 44,
                ["c7c5"] = 2,
            },
            ["e2e4 c7c5 g1f3 d7d6 d2d4 c5d4 f3d4 g8f6 b1c3 a7a6"] = {
                ["c1e3"] = 47,
                ["f1e2"] = 39,
                ["h1g1"] = 21,
                ["h2h3"] = 18,
                ["a2a4"] = 14,
                ["f2f3"] = 14,
                ["g2g3"] = 12,
                ["a2a3"] = 9,
            },
            ["e2e4 c7c5 g1f3 e7e6"] = {
                ["d2d4"] = 82,
                ["g2g3"] = 24,
                ["b2b3"] = 21,
                ["c2c3"] = 20,
                ["d2d3"] = 15,
                ["f1d3"] = 11,
                ["a2a3"] = 9,
                ["b1c3"] = 8,
            },
            ["e2e4 c7c6 d2d4"] = {
                ["d7d5"] = 175,
                ["b8a6"] = 9,
                ["g7g6"] = 7,
                ["a7a6"] = 1,
                ["d7d6"] = 1,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1b5 g8f6"] = {
                ["d2d3"] = 95,
                ["e1g1"] = 81,
                ["b1c3"] = 7,
                ["d1e2"] = 4,
                ["d2d4"] = 4,
            },
            ["e2e4 c7c5 g1f3 b8c6 f1b5"] = {
                ["g7g6"] = 69,
                ["e7e6"] = 55,
                ["e7e5"] = 25,
                ["g8f6"] = 19,
                ["g7g5"] = 12,
                ["d7d6"] = 2,
                ["f7f6"] = 2,
                ["d8b6"] = 1,
            },
            ["e2e4 e7e6 d2d4 d7d5"] = {
                ["b1c3"] = 71,
                ["e4d5"] = 43,
                ["e4e5"] = 31,
                ["b1d2"] = 22,
                ["f1d3"] = 5,
            },
            ["d2d4 d7d5 c2c4 e7e6"] = {
                ["b1c3"] = 99,
                ["g1f3"] = 53,
                ["c4d5"] = 14,
                ["g2g3"] = 1,
            },
            ["d2d4 g8f6 c2c4 g7g6 b1c3 f8g7"] = {
                ["e2e4"] = 159,
                ["g1f3"] = 6,
                ["g2g3"] = 1,
            },
            ["d2d4 g8f6 c2c4 g7g6 b1c3 f8g7 e2e4"] = {
                ["d7d6"] = 140,
                ["e8g8"] = 18,
            },
            ["e2e4 c7c5 g1f3 e7e6 d2d4"] = {
                ["c5d4"] = 157,
                ["g8f6"] = 1,
            },
            ["e2e4 d7d5 e4d5"] = {
                ["d8d5"] = 133,
                ["g8f6"] = 19,
                ["e7e6"] = 4,
                ["d8d6"] = 1,
            },
            ["d2d4 d7d5 g1f3"] = {
                ["g8f6"] = 86,
                ["c8f5"] = 41,
                ["c7c5"] = 9,
                ["e7e6"] = 7,
                ["a7a6"] = 4,
                ["b8c6"] = 4,
                ["c7c6"] = 4,
                ["c8g4"] = 1,
            },
            ["c2c4 g8f6"] = {
                ["b1c3"] = 93,
                ["g2g3"] = 37,
                ["g1f3"] = 15,
                ["d2d4"] = 7,
                ["b2b3"] = 1,
            },
            ["e2e4 c7c5 g1f3 e7e6 d2d4 c5d4 f3d4"] = {
                ["a7a6"] = 104,
                ["b8c6"] = 34,
                ["g8f6"] = 15,
            },
            ["d2d4 g8f6 c2c4 g7g6 b1c3 f8g7 e2e4 d7d6"] = {
                ["g1f3"] = 56,
                ["f1e2"] = 31,
                ["f2f3"] = 25,
                ["c1e3"] = 11,
                ["f2f4"] = 10,
                ["h2h3"] = 7,
                ["c1g5"] = 4,
                ["g1e2"] = 2,
            },
            ["d2d4 d7d5 c2c4 c7c6"] = {
                ["g1f3"] = 106,
                ["b1c3"] = 25,
                ["c4d5"] = 8,
                ["e2e3"] = 5,
            },
            ["d2d4 d7d5 c2c4 e7e6 g1f3"] = {
                ["g8f6"] = 79,
                ["a7a6"] = 31,
                ["c7c6"] = 16,
                ["d5c4"] = 5,
                ["c7c5"] = 4,
                ["f8e7"] = 3,
                ["h7h6"] = 3,
                ["b8d7"] = 1,
            },
            ["c2c4 e7e5"] = {
                ["g2g3"] = 70,
                ["b1c3"] = 50,
                ["e2e3"] = 7,
                ["b2b3"] = 2,
                ["d2d3"] = 2,
                ["h2h4"] = 2,
                ["d2d4"] = 1,
                ["g1f3"] = 1,
            },
            ["e2e4 e7e5 g1f3 g8f6"] = {
                ["f3e5"] = 108,
                ["d2d3"] = 12,
                ["b1c3"] = 7,
                ["d2d4"] = 5,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1b5 a7a6 b5a4 g8f6 e1g1 f8e7"] = {
                ["f1e1"] = 72,
                ["d2d3"] = 54,
                ["b1c3"] = 2,
                ["d1e2"] = 2,
                ["a4c6"] = 1,
            },
            ["e2e4 c7c6 d2d4 d7d5"] = {
                ["e4d5"] = 75,
                ["e4e5"] = 32,
                ["b1c3"] = 13,
                ["b1d2"] = 8,
                ["f2f3"] = 2,
            },
            ["d2d4 g8f6 c2c4 e7e6 g1f3 d7d5 b1c3"] = {
                ["f8e7"] = 30,
                ["c7c6"] = 22,
                ["f8b4"] = 20,
                ["a7a6"] = 18,
                ["b8d7"] = 13,
                ["c7c5"] = 12,
                ["h7h6"] = 7,
                ["d5c4"] = 2,
            },
            ["d2d4 d7d5 c2c4 e7e6 b1c3"] = {
                ["g8f6"] = 47,
                ["a7a6"] = 25,
                ["f8b4"] = 12,
                ["c7c6"] = 11,
                ["c7c5"] = 10,
                ["f8e7"] = 9,
                ["h7h6"] = 7,
                ["d5c4"] = 1,
            },
            ["e2e4 d7d5 e4d5 d8d5 b1c3"] = {
                ["d5d6"] = 78,
                ["d5a5"] = 21,
                ["d5e5"] = 7,
                ["d5e6"] = 7,
                ["d5d8"] = 6,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1b5 a7a6 b5a4 g8f6 e1g1 f8e7 f1e1"] = {
                ["b7b5"] = 118,
                ["d7d6"] = 1,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1c4 g8f6"] = {
                ["d2d3"] = 109,
                ["d2d4"] = 5,
                ["f3g5"] = 1,
            },
            ["b2b3"] = {
                ["e7e5"] = 36,
                ["g7g6"] = 21,
                ["g8f6"] = 18,
                ["d7d5"] = 10,
                ["c7c5"] = 8,
                ["a7a5"] = 6,
                ["b7b5"] = 2,
                ["b7b6"] = 2,
            },
            ["c2c4 e7e6"] = {
                ["g2g3"] = 55,
                ["b1c3"] = 37,
                ["e2e4"] = 8,
                ["g1f3"] = 4,
                ["d2d4"] = 2,
                ["b2b3"] = 1,
                ["e2e3"] = 1,
            },
            ["e2e4 c7c5 g1f3 b8c6 d2d4"] = {
                ["c5d4"] = 105,
            },
            ["e2e4 c7c5 g1f3 b8c6 d2d4 c5d4 f3d4"] = {
                ["g8f6"] = 72,
                ["g7g6"] = 13,
                ["e7e6"] = 12,
                ["e7e5"] = 8,
            },
            ["g1f3 g8f6 c2c4"] = {
                ["e7e6"] = 29,
                ["b7b6"] = 26,
                ["g7g6"] = 21,
                ["c7c5"] = 14,
                ["c7c6"] = 12,
                ["a7a5"] = 2,
                ["d7d5"] = 1,
            },
            ["d2d4 d7d5 c2c4 c7c6 g1f3 g8f6"] = {
                ["b1c3"] = 64,
                ["e2e3"] = 24,
                ["g2g3"] = 13,
                ["c4d5"] = 2,
                ["b1d2"] = 1,
            },
            ["e2e4 d7d6 d2d4"] = {
                ["g8f6"] = 76,
                ["g7g6"] = 23,
                ["c7c6"] = 3,
            },
            ["d2d4 g8f6 b1c3 d7d5"] = {
                ["c1f4"] = 101,
            },
            ["e2e4 e7e6 d2d4 d7d5 b1c3"] = {
                ["g8f6"] = 36,
                ["f8b4"] = 27,
                ["h7h6"] = 21,
                ["b8c6"] = 6,
                ["d5e4"] = 5,
                ["a7a6"] = 3,
                ["b7b6"] = 1,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1c4 g8f6 d2d3"] = {
                ["f8e7"] = 45,
                ["f8c5"] = 36,
                ["h7h6"] = 10,
                ["c6a5"] = 2,
                ["d7d5"] = 2,
                ["d8e7"] = 1,
            },
            ["e2e4 e7e5 g1f3 g8f6 f3e5 d7d6"] = {
                ["e5f3"] = 76,
                ["e5d3"] = 11,
                ["e5c4"] = 8,
                ["e5f7"] = 1,
            },
            ["e2e4 g8f6 e4e5"] = {
                ["f6d5"] = 67,
                ["f6g8"] = 28,
            },
            ["g1f3 g8f6 g2g3 g7g6"] = {
                ["f1g2"] = 67,
                ["b2b3"] = 23,
                ["b2b4"] = 4,
                ["c2c4"] = 1,
            },
            ["e2e4 c7c6 d2d4 d7d5 e4e5"] = {
                ["c8f5"] = 82,
                ["c6c5"] = 8,
                ["g8h6"] = 4,
            },
            ["e2e4 g7g6"] = {
                ["d2d4"] = 66,
                ["b1c3"] = 11,
                ["g1f3"] = 10,
                ["d2d3"] = 2,
                ["f1c4"] = 2,
                ["h2h4"] = 2,
                ["b2b3"] = 1,
            },
            ["e2e4 c7c5 c2c3"] = {
                ["d7d5"] = 56,
                ["g8f6"] = 13,
                ["e7e6"] = 9,
                ["d7d6"] = 4,
                ["e7e5"] = 4,
                ["g7g6"] = 4,
                ["d8a5"] = 3,
            },
            ["e2e4 g7g6 d2d4 f8g7 b1c3"] = {
                ["d7d6"] = 73,
                ["c7c6"] = 8,
                ["c7c5"] = 3,
                ["d7d5"] = 3,
                ["e7e6"] = 3,
                ["a7a6"] = 1,
            },
            ["e2e4 d7d6"] = {
                ["d2d4"] = 68,
                ["b1c3"] = 10,
                ["f2f4"] = 5,
                ["g1f3"] = 3,
                ["f1c4"] = 2,
                ["e4e5"] = 1,
                ["g1e2"] = 1,
            },
            ["e2e4 g8f6"] = {
                ["e4e5"] = 76,
                ["b1c3"] = 13,
                ["g1f3"] = 1,
            },
            ["d2d4 d7d5 c2c4 c7c6 g1f3"] = {
                ["g8f6"] = 73,
                ["e7e6"] = 14,
                ["a7a6"] = 1,
                ["f7f6"] = 1,
            },
            ["d2d4 g8f6 c2c4 g7g6 b1c3 d7d5"] = {
                ["c4d5"] = 62,
                ["g1f3"] = 20,
                ["d1b3"] = 2,
                ["c1d2"] = 1,
                ["c1g5"] = 1,
                ["h2h4"] = 1,
            },
            ["d2d4 g8f6 g1f3 g7g6"] = {
                ["b1d2"] = 19,
                ["g2g3"] = 16,
                ["c2c4"] = 14,
                ["b1c3"] = 13,
                ["c1f4"] = 11,
                ["c1g5"] = 11,
                ["e2e3"] = 2,
            },
            ["d2d4 d7d5 b1c3"] = {
                ["g8f6"] = 34,
                ["c8f5"] = 28,
                ["b8c6"] = 11,
                ["e7e6"] = 8,
                ["c7c5"] = 2,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1b5 g8f6 d2d3 f8c5"] = {
                ["b5c6"] = 39,
                ["c2c3"] = 23,
                ["b5a4"] = 8,
                ["e1g1"] = 6,
                ["b1c3"] = 5,
                ["b1d2"] = 1,
                ["c1g5"] = 1,
            },
            ["d2d4 g8f6 g1f3 d7d5"] = {
                ["c1f4"] = 28,
                ["c2c4"] = 17,
                ["g2g3"] = 14,
                ["a2a3"] = 13,
                ["e2e3"] = 6,
                ["c1g5"] = 3,
            },
            ["e2e4 c7c5 b1c3 b8c6"] = {
                ["f2f4"] = 26,
                ["f1b5"] = 25,
                ["g2g3"] = 15,
                ["g1f3"] = 11,
                ["g1e2"] = 2,
                ["b2b3"] = 1,
                ["f1c4"] = 1,
            },
            ["e2e4 c7c5 g1f3 e7e6 d2d4 c5d4"] = {
                ["f3d4"] = 80,
                ["d1d4"] = 1,
            },
            ["d2d4 g8f6 c2c4 e7e6 g1f3 b7b6 g2g3"] = {
                ["c8a6"] = 53,
                ["c8b7"] = 25,
                ["f8b4"] = 2,
            },
            ["e2e4 c7c5 g1f3 d7d6 f1c4 g8f6"] = {
                ["d2d3"] = 64,
                ["b1c3"] = 15,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1b5 g8f6 e1g1 f6e4"] = {
                ["f1e1"] = 59,
                ["d2d4"] = 20,
            },
            ["b2b3 d7d5"] = {
                ["c1b2"] = 60,
                ["g1f3"] = 15,
                ["b1c3"] = 2,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1c4 f8c5"] = {
                ["e1g1"] = 39,
                ["c2c3"] = 29,
                ["d2d3"] = 6,
                ["b2b4"] = 2,
                ["d2d4"] = 1,
            },
            ["d2d4 g8f6 c2c4 e7e6 b1c3 d7d5"] = {
                ["c4d5"] = 68,
                ["g1f3"] = 5,
                ["e2e3"] = 3,
            },
            ["e2e4 e7e5 g1f3 g8f6 f3e5 d7d6 e5f3 f6e4"] = {
                ["d2d3"] = 22,
                ["d2d4"] = 21,
                ["b1c3"] = 10,
                ["f1d3"] = 9,
                ["d1e2"] = 8,
                ["h2h3"] = 6,
            },
            ["e2e4 g8f6 e4e5 f6d5"] = {
                ["c2c4"] = 38,
                ["d2d4"] = 31,
                ["g1f3"] = 6,
                ["g2g3"] = 1,
            },
            ["e2e4 c7c5 g1f3 d7d6 f1b5"] = {
                ["b8d7"] = 46,
                ["c8d7"] = 24,
                ["b8c6"] = 5,
            },
            ["e2e4 c7c6 d2d4 d7d5 e4d5 c6d5"] = {
                ["f1d3"] = 57,
                ["g1f3"] = 7,
                ["c2c3"] = 4,
                ["c2c4"] = 4,
                ["c1f4"] = 2,
                ["h2h3"] = 1,
            },
            ["g1f3 g8f6 g2g3"] = {
                ["g7g6"] = 25,
                ["b7b6"] = 23,
                ["b7b5"] = 13,
                ["c7c5"] = 6,
                ["d7d5"] = 5,
                ["h7h5"] = 1,
            },
            ["e2e4 c7c5 g1f3 b8c6 d2d4 c5d4 f3d4 g8f6 b1c3"] = {
                ["e7e5"] = 64,
                ["d7d6"] = 4,
                ["h7h5"] = 4,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1b5 g8f6 e1g1"] = {
                ["f6e4"] = 67,
                ["f8c5"] = 5,
            },
            ["e2e4 c7c5 b1c3"] = {
                ["b8c6"] = 32,
                ["e7e6"] = 15,
                ["a7a6"] = 13,
                ["d7d6"] = 7,
                ["g7g6"] = 3,
                ["h7h5"] = 1,
            },
            ["e2e4 d7d6 d2d4 g8f6 b1c3"] = {
                ["e7e5"] = 41,
                ["g7g6"] = 29,
            },
            ["g1f3 d7d5 g2g3 g8f6"] = {
                ["f1g2"] = 70,
            },
            ["e2e4 g7g6 d2d4 d7d6 b1c3"] = {
                ["f8g7"] = 41,
                ["c7c6"] = 26,
                ["g8f6"] = 2,
            },
            ["g1f3 g8f6 g2g3 g7g6 f1g2 f8g7"] = {
                ["e1g1"] = 63,
                ["b2b3"] = 2,
                ["c2c4"] = 1,
                ["e1f1"] = 1,
            },
            ["e2e4 a7a6 d2d4"] = {
                ["c7c6"] = 27,
                ["e7e6"] = 26,
                ["h7h6"] = 7,
                ["b8c6"] = 4,
                ["b7b6"] = 1,
                ["g7g6"] = 1,
            },
            ["g1f3 d7d5 g2g3"] = {
                ["g7g6"] = 22,
                ["b8c6"] = 13,
                ["c8g4"] = 9,
                ["c7c6"] = 6,
                ["b8d7"] = 5,
                ["c8f5"] = 4,
                ["b7b6"] = 3,
                ["c7c5"] = 2,
            },
            ["g2g3 d7d5"] = {
                ["f1g2"] = 44,
                ["g1f3"] = 20,
                ["d2d4"] = 2,
            },
            ["d2d4 g8f6 c2c4 e7e6 b1c3 f8b4 e2e3"] = {
                ["e8g8"] = 42,
                ["b7b6"] = 14,
                ["c7c5"] = 4,
                ["d7d5"] = 4,
                ["b4c3"] = 1,
            },
            ["g1f3 c7c5"] = {
                ["g2g3"] = 23,
                ["e2e4"] = 15,
                ["e2e3"] = 12,
                ["b2b3"] = 6,
                ["c2c4"] = 5,
                ["c2c3"] = 4,
            },
            ["e2e4 c7c5 b1c3 d7d6"] = {
                ["f2f4"] = 24,
                ["d2d4"] = 18,
                ["g2g3"] = 15,
                ["f2f3"] = 3,
                ["g1e2"] = 3,
                ["f1b5"] = 1,
            },
            ["e2e4 e7e5 b1c3 g8f6"] = {
                ["g2g3"] = 17,
                ["f2f4"] = 15,
                ["g1f3"] = 15,
                ["f1c4"] = 7,
                ["a2a3"] = 4,
                ["d2d4"] = 4,
                ["d2d3"] = 2,
            },
            ["d2d4 g8f6 c1f4 d7d5"] = {
                ["e2e3"] = 59,
                ["b1c3"] = 4,
            },
            ["d2d4 g8f6 c2c4 c7c5 d4d5"] = {
                ["b7b5"] = 37,
                ["g7g6"] = 21,
                ["e7e5"] = 3,
                ["d7d6"] = 1,
                ["e7e6"] = 1,
            },
            ["d2d4 g8f6 c2c4 g7g6 b1c3 d7d5 c4d5 f6d5"] = {
                ["e2e4"] = 59,
                ["c1d2"] = 3,
            },
            ["e2e4 d7d5"] = {
                ["e4d5"] = 54,
                ["b1c3"] = 8,
            },
            ["e2e4 g7g6 d2d4 f8g7"] = {
                ["g1f3"] = 35,
                ["b1c3"] = 26,
                ["c2c4"] = 1,
            },
            ["d2d4 g8f6 c2c4 e7e6 b1c3 d7d5 c4d5 e6d5"] = {
                ["c1g5"] = 45,
                ["c1f4"] = 14,
                ["f2f3"] = 2,
            },
            ["e2e4 c7c5 g1f3 b8c6 d2d4 c5d4 f3d4 g8f6 b1c3 e7e5 d4b5"] = {
                ["d7d6"] = 61,
            },
            ["e2e4 c7c6 g1f3 d7d5"] = {
                ["d2d3"] = 53,
                ["b1c3"] = 4,
                ["e4d5"] = 4,
            },
            ["e2e4 d7d5 e4d5 d8d5 b1c3 d5d6 d2d4"] = {
                ["g8f6"] = 61,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1b5 g8f6 d2d3"] = {
                ["f8c5"] = 41,
                ["d7d6"] = 20,
            },
            ["e2e4 c7c5 g1f3 b8c6 f1b5 e7e6"] = {
                ["e1g1"] = 31,
                ["b5c6"] = 21,
                ["c2c3"] = 8,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1c4 g8f6 d2d3 f8c5"] = {
                ["e1g1"] = 43,
                ["c2c3"] = 7,
                ["b1c3"] = 5,
                ["c1e3"] = 2,
                ["a2a4"] = 1,
                ["c1g5"] = 1,
                ["e1f1"] = 1,
            },
            ["d2d4 g8f6 c2c4 g7g6 b1c3 d7d5 c4d5 f6d5 e2e4 d5c3"] = {
                ["b2c3"] = 59,
            },
            ["d2d4 g8f6 c2c4 g7g6 b1c3 f8g7 e2e4 d7d6 f1e2"] = {
                ["e8g8"] = 32,
                ["b8d7"] = 10,
                ["e7e5"] = 10,
                ["b8a6"] = 4,
                ["a7a5"] = 2,
                ["c7c5"] = 1,
            },
            ["g1f3 d7d5 g2g3 g7g6"] = {
                ["f1g2"] = 53,
                ["c2c4"] = 6,
            },
            ["e2e4 b8c6 g1f3"] = {
                ["d7d6"] = 23,
                ["f7f5"] = 23,
                ["e7e5"] = 7,
                ["d7d5"] = 2,
                ["g7g6"] = 2,
                ["e7e6"] = 1,
            },
            ["e2e4 c7c6 g1f3"] = {
                ["d7d5"] = 51,
                ["d7d6"] = 5,
                ["b8a6"] = 2,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1b5 g8f6 e1g1 f6e4 f1e1 e4d6"] = {
                ["f3e5"] = 53,
                ["a2a4"] = 4,
                ["c2c4"] = 1,
            },
            ["g1f3 g8f6 g2g3 g7g6 f1g2 f8g7 e1g1 e8g8"] = {
                ["c2c4"] = 36,
                ["d2d4"] = 11,
                ["b2b3"] = 6,
                ["d2d3"] = 4,
                ["a2a4"] = 1,
            },
            ["e2e4 e7e6 d2d4 d7d5 e4e5"] = {
                ["c7c5"] = 56,
                ["c8d7"] = 1,
            },
            ["c2c4 e7e5 b1c3"] = {
                ["g8f6"] = 25,
                ["f8b4"] = 22,
                ["b8c6"] = 7,
                ["a7a5"] = 2,
            },
            ["d2d4 g7g6 c2c4"] = {
                ["f8g7"] = 53,
                ["c7c5"] = 1,
                ["d7d6"] = 1,
                ["g8f6"] = 1,
            },
            ["d2d4 g8f6 c2c4 g7g6 b1c3 f8g7 e2e4 d7d6 g1f3 e8g8"] = {
                ["f1e2"] = 45,
                ["h2h3"] = 8,
                ["f1d3"] = 3,
            },
            ["e2e4 e7e5 g1f3 b8c6 b1c3 g8f6"] = {
                ["d2d4"] = 20,
                ["f1b5"] = 15,
                ["h2h3"] = 12,
                ["a2a3"] = 8,
                ["g2g3"] = 1,
            },
            ["c2c4 c7c5"] = {
                ["g1f3"] = 23,
                ["g2g3"] = 23,
                ["b1c3"] = 9,
            },
        },
    },
    ["levy"] = {
        ["name"] = "Levy Rozman",
        ["games"] = 34313,
        ["phases"] = {{
            ["weights"] = {0.8926, 0.0906, 0.4888, 0.6555, 0.8284, 0.4464, -0.3508, 0.5755, -0.1238, 0.5072, 0.1273, 0.0027, 0.1003},
            ["rates"] = {0.1411, 0.0147, 0.0411, 0.5855, 0.2985, 0.475, 0.0568, 0.0674, 0.3211, 0.0436, 0.0458, 0.1916, 0.1723},
            ["temperature"] = 0.8,
        }, {
            ["weights"] = {1.1818, 0.3821, 0.2144, 0.2752, 0.3469, 0.3113, -0.1738, 0.6909, -0.1517, 0.0268, 0.0289, -0.1101, 0.1195},
            ["rates"] = {0.2838, 0.0744, 0.0188, 0.4014, 0.0592, 0.2242, 0.1869, 0.0965, 0.3654, 0.0042, 0.0843, 0.0392, 0.3284},
            ["temperature"] = 0.8,
        }, {
            ["weights"] = {1.0508, 0.5378, 0.0026, 0.2777, 0.0257, 0.398, -0.0463, 0.4162, -0.1205, 0.0005, 0.1189, -0.0664, 0.3601},
            ["rates"] = {0.1748, 0.1341, 0.0002, 0.3781, 0.0124, 0.2026, 0.0606, 0.0477, 0.4034, 0.0008, 0.305, 0.0327, 0.4607},
            ["temperature"] = 0.8,
        }},
        ["openings"] = {
            [""] = {
                ["d2d4"] = 5283,
                ["e2e4"] = 4541,
                ["b2b3"] = 1816,
                ["c2c4"] = 1584,
                ["g1f3"] = 489,
                ["b1a3"] = 405,
                ["b1c3"] = 271,
                ["g2g3"] = 217,
            },
            ["e2e4"] = {
                ["c7c6"] = 1806,
                ["e7e6"] = 1567,
                ["d7d5"] = 1153,
                ["e7e5"] = 404,
                ["g7g6"] = 321,
                ["d7d6"] = 315,
                ["b8c6"] = 232,
                ["b7b6"] = 179,
            },
            ["d2d4"] = {
                ["d7d5"] = 1206,
                ["g8f6"] = 927,
                ["g7g6"] = 630,
                ["f7f5"] = 370,
                ["b7b6"] = 357,
                ["e7e6"] = 258,
                ["b8a6"] = 196,
                ["e7e5"] = 174,
            },
            ["d2d4 g8f6"] = {
                ["c1g5"] = 1825,
                ["c2c4"] = 187,
                ["c1f4"] = 142,
                ["b1c3"] = 81,
                ["g1f3"] = 44,
                ["g2g4"] = 37,
                ["e2e3"] = 22,
                ["g2g3"] = 15,
            },
            ["g1f3"] = {
                ["g7g6"] = 511,
                ["d7d5"] = 253,
                ["f7f5"] = 227,
                ["g7g5"] = 210,
                ["e7e6"] = 146,
                ["b7b6"] = 132,
                ["b8c6"] = 93,
                ["c7c6"] = 69,
            },
            ["e2e4 c7c5"] = {
                ["a2a3"] = 821,
                ["b1c3"] = 302,
                ["b2b3"] = 172,
                ["g1f3"] = 92,
                ["d2d4"] = 49,
                ["c2c3"] = 17,
                ["e1e2"] = 8,
                ["b2b4"] = 6,
            },
            ["d2d4 d7d5"] = {
                ["c1g5"] = 376,
                ["c1f4"] = 301,
                ["c2c4"] = 292,
                ["g1f3"] = 188,
                ["b1c3"] = 29,
                ["e2e4"] = 25,
                ["c2c3"] = 21,
                ["e2e3"] = 8,
            },
            ["e2e4 e7e6 d2d4"] = {
                ["d7d5"] = 952,
                ["b7b6"] = 121,
                ["a7a6"] = 2,
                ["c7c5"] = 2,
                ["d7d6"] = 2,
                ["e8e7"] = 2,
                ["f7f6"] = 1,
                ["g7g6"] = 1,
            },
            ["e2e4 c7c6 d2d4"] = {
                ["d7d5"] = 938,
                ["b8a6"] = 90,
                ["d7d6"] = 18,
                ["a7a6"] = 16,
                ["g7g6"] = 5,
                ["f7f6"] = 1,
                ["h7h5"] = 1,
            },
            ["e2e4 d7d5 e4d5"] = {
                ["d8d5"] = 489,
                ["g8f6"] = 479,
                ["c7c6"] = 26,
                ["e7e6"] = 4,
                ["g7g6"] = 2,
            },
            ["e2e4 e7e5"] = {
                ["b1c3"] = 612,
                ["g1f3"] = 240,
                ["d2d4"] = 61,
                ["f2f4"] = 50,
                ["f1c4"] = 9,
                ["d1h5"] = 4,
                ["e1e2"] = 3,
                ["a2a3"] = 1,
            },
            ["e2e4 c7c6"] = {
                ["d2d4"] = 557,
                ["b1c3"] = 113,
                ["e4e5"] = 18,
                ["g1f3"] = 9,
                ["b2b3"] = 5,
                ["d2d3"] = 5,
                ["f1c4"] = 4,
                ["c2c4"] = 3,
            },
            ["c2c4"] = {
                ["b7b6"] = 166,
                ["e7e5"] = 165,
                ["g7g6"] = 127,
                ["b8c6"] = 34,
                ["e7e6"] = 32,
                ["g8f6"] = 28,
                ["f7f5"] = 23,
                ["c7c6"] = 20,
            },
            ["b2b3"] = {
                ["e7e5"] = 169,
                ["d7d5"] = 134,
                ["b7b6"] = 81,
                ["g8f6"] = 51,
                ["c7c5"] = 39,
                ["c7c6"] = 37,
                ["g7g6"] = 34,
                ["b8a6"] = 23,
            },
            ["d2d4 d7d5 c2c4"] = {
                ["d5c4"] = 295,
                ["e7e5"] = 108,
                ["e7e6"] = 105,
                ["b8c6"] = 32,
                ["g8f6"] = 7,
                ["c7c5"] = 2,
                ["c7c6"] = 2,
            },
            ["e2e4 c7c6 d2d4 d7d5"] = {
                ["e4e5"] = 392,
                ["f2f3"] = 97,
                ["b1c3"] = 25,
                ["b1d2"] = 12,
                ["e4d5"] = 7,
            },
            ["e2e4 e7e6"] = {
                ["b2b3"] = 222,
                ["c2c4"] = 83,
                ["d2d4"] = 81,
                ["b1c3"] = 57,
                ["g1f3"] = 24,
                ["e4e5"] = 19,
                ["d2d3"] = 4,
                ["e1e2"] = 2,
            },
            ["g2g3"] = {
                ["f7f5"] = 91,
                ["h7h5"] = 89,
                ["g7g6"] = 63,
                ["d7d5"] = 52,
                ["e7e5"] = 37,
                ["c7c6"] = 34,
                ["b8a6"] = 25,
                ["e7e6"] = 20,
            },
            ["d2d4 g8f6 c1g5 e7e6"] = {
                ["b1d2"] = 340,
                ["e2e4"] = 84,
                ["g5f6"] = 14,
                ["e2e3"] = 3,
            },
            ["d2d4 g8f6 c2c4"] = {
                ["e7e6"] = 151,
                ["b7b6"] = 104,
                ["e7e5"] = 68,
                ["c7c5"] = 41,
                ["b8c6"] = 31,
                ["g7g6"] = 17,
                ["d7d5"] = 4,
                ["b8a6"] = 2,
            },
            ["d2d4 g8f6 c1g5 f6e4"] = {
                ["h2h4"] = 401,
                ["g5f4"] = 11,
                ["h2h3"] = 2,
            },
            ["d2d4 g8f6 c1g5 d7d5"] = {
                ["e2e3"] = 180,
                ["b1d2"] = 162,
                ["g5f6"] = 63,
                ["b1c3"] = 1,
            },
            ["b2b3 e7e5"] = {
                ["c1b2"] = 400,
                ["e2e3"] = 1,
            },
            ["e2e4 d7d5 e4d5 d8d5 b1c3"] = {
                ["d5a5"] = 333,
                ["d5d8"] = 49,
                ["d5d6"] = 8,
                ["d5e5"] = 1,
                ["d5g2"] = 1,
            },
            ["e2e4 e7e6 d2d4 d7d5 b1c3"] = {
                ["d5e4"] = 330,
                ["f8b4"] = 20,
                ["g8f6"] = 19,
                ["b8c6"] = 4,
                ["a7a6"] = 1,
                ["c7c5"] = 1,
            },
            ["e2e4 c7c6 d2d4 d7d5 e4e5"] = {
                ["c8f5"] = 236,
                ["c6c5"] = 120,
                ["b8a6"] = 2,
                ["c8g4"] = 2,
            },
            ["c2c4 g8f6"] = {
                ["b1c3"] = 261,
                ["g2g3"] = 26,
                ["g2g4"] = 25,
                ["e2e3"] = 22,
                ["g1f3"] = 11,
                ["d2d4"] = 4,
                ["b2b3"] = 1,
                ["d2d3"] = 1,
            },
            ["d2d4 g7g6"] = {
                ["h2h4"] = 139,
                ["c1h6"] = 43,
                ["c1f4"] = 28,
                ["c2c4"] = 27,
                ["g1f3"] = 26,
                ["e2e4"] = 24,
                ["b1c3"] = 20,
                ["c2c3"] = 18,
            },
            ["b2b3 g8f6"] = {
                ["c1b2"] = 330,
                ["e2e3"] = 1,
            },
            ["e2e4 e7e6 d2d4 d7d5 b1c3 d5e4 c3e4"] = {
                ["g8f6"] = 324,
                ["b8d7"] = 1,
                ["c8d7"] = 1,
                ["f7f6"] = 1,
            },
            ["b2b3 d7d5"] = {
                ["c1b2"] = 320,
                ["g1f3"] = 2,
                ["c1a3"] = 1,
            },
            ["e2e4 e7e5 b1c3 g8f6"] = {
                ["f2f4"] = 287,
                ["f1c4"] = 19,
                ["d2d4"] = 7,
                ["g2g3"] = 5,
                ["g1f3"] = 3,
            },
            ["d2d4 d7d5 g1f3"] = {
                ["g8f6"] = 232,
                ["b8c6"] = 43,
                ["e7e6"] = 19,
                ["c7c5"] = 12,
                ["c8g4"] = 4,
                ["e7e5"] = 4,
                ["g7g6"] = 2,
                ["e8d7"] = 1,
            },
            ["e2e4 e7e5 g1f3"] = {
                ["b8c6"] = 171,
                ["g8f6"] = 67,
                ["f7f5"] = 47,
                ["c7c5"] = 14,
                ["d7d6"] = 13,
                ["d7d5"] = 3,
                ["f7f6"] = 2,
            },
            ["b2b3 e7e5 c1b2 b8c6"] = {
                ["e2e3"] = 284,
                ["c2c4"] = 5,
                ["g1f3"] = 5,
                ["d2d4"] = 3,
                ["d2d3"] = 1,
                ["e2e4"] = 1,
                ["h2h3"] = 1,
            },
            ["c2c4 e7e5"] = {
                ["b1c3"] = 165,
                ["g2g3"] = 56,
                ["g1f3"] = 35,
                ["e2e3"] = 15,
                ["f2f4"] = 10,
                ["d2d4"] = 5,
                ["b2b3"] = 1,
            },
            ["d2d4 e7e6"] = {
                ["g1f3"] = 156,
                ["c1f4"] = 49,
                ["c2c4"] = 18,
                ["c1g5"] = 17,
                ["g2g3"] = 12,
                ["e2e4"] = 9,
                ["e2e3"] = 7,
                ["b1c3"] = 6,
            },
            ["e2e4 c7c6 b1c3"] = {
                ["d7d5"] = 225,
                ["b8a6"] = 34,
                ["a7a6"] = 9,
                ["d7d6"] = 5,
                ["g7g6"] = 2,
            },
            ["e2e4 c7c6 g1f3"] = {
                ["d7d5"] = 229,
                ["b8a6"] = 23,
                ["a7a6"] = 10,
                ["d7d6"] = 10,
                ["g7g6"] = 2,
                ["d8b6"] = 1,
            },
            ["e2e4 c7c6 d2d4 d7d5 e4e5 c8f5"] = {
                ["h2h4"] = 267,
                ["g1f3"] = 5,
                ["b1c3"] = 2,
            },
            ["e2e4 e7e6 d2d4 d7d5 b1d2"] = {
                ["d5e4"] = 235,
                ["h7h6"] = 14,
                ["c7c5"] = 13,
                ["g8f6"] = 3,
                ["b8c6"] = 2,
                ["a7a5"] = 1,
                ["a7a6"] = 1,
                ["b7b6"] = 1,
            },
            ["d2d4 c7c5"] = {
                ["d4d5"] = 114,
                ["e2e4"] = 78,
                ["b1c3"] = 27,
                ["g1f3"] = 16,
                ["c2c3"] = 8,
                ["d4c5"] = 7,
                ["e2e3"] = 6,
                ["c2c4"] = 3,
            },
            ["d2d4 g8f6 c1g5 g7g6"] = {
                ["g5f6"] = 135,
                ["b1c3"] = 90,
                ["b1d2"] = 6,
                ["e2e3"] = 6,
                ["h2h4"] = 5,
                ["c2c3"] = 1,
            },
            ["e2e4 e7e5 b1c3 g8f6 f2f4 d7d5"] = {
                ["f4e5"] = 242,
            },
            ["e2e4 e7e5 b1c3 g8f6 f2f4 d7d5 f4e5 f6e4"] = {
                ["d1f3"] = 240,
                ["g1f3"] = 2,
            },
            ["c2c4 e7e6"] = {
                ["b1c3"] = 144,
                ["g1f3"] = 44,
                ["g2g3"] = 28,
                ["e2e3"] = 12,
                ["d2d4"] = 5,
                ["e2e4"] = 5,
                ["b2b3"] = 1,
                ["g2g4"] = 1,
            },
            ["d2d4 g8f6 c1g5 c7c5"] = {
                ["d4d5"] = 186,
                ["b1c3"] = 44,
                ["g5f6"] = 6,
            },
            ["e2e4 c7c5 a2a3 g7g6"] = {
                ["b1c3"] = 231,
                ["b2b4"] = 5,
            },
            ["e2e4 e7e5 b1c3 b8c6"] = {
                ["f1c4"] = 215,
                ["f2f4"] = 11,
                ["g2g3"] = 7,
                ["f1b5"] = 1,
                ["g1f3"] = 1,
            },
            ["e2e4 e7e6 d2d4 d7d5 b1d2 d5e4 d2e4"] = {
                ["g8f6"] = 235,
            },
            ["d2d4 g8f6 g1f3"] = {
                ["b7b6"] = 68,
                ["d7d5"] = 65,
                ["e7e6"] = 48,
                ["c7c5"] = 24,
                ["g7g6"] = 9,
                ["d7d6"] = 4,
                ["b8c6"] = 3,
                ["b7b5"] = 2,
            },
            ["e2e4 c7c6 d2d4 d7d5 b1c3"] = {
                ["a7a6"] = 131,
                ["d5e4"] = 93,
                ["e7e5"] = 1,
                ["g7g6"] = 1,
            },
            ["e2e4 d7d5"] = {
                ["e4d5"] = 165,
                ["g1f3"] = 26,
                ["b1c3"] = 15,
                ["e4e5"] = 12,
                ["d2d3"] = 4,
                ["d2d4"] = 1,
                ["e1e2"] = 1,
            },
            ["e2e4 g7g6"] = {
                ["f1c4"] = 96,
                ["d2d4"] = 60,
                ["h2h4"] = 31,
                ["b1c3"] = 24,
                ["e4e5"] = 7,
                ["d2d3"] = 3,
                ["g1f3"] = 2,
                ["f2f4"] = 1,
            },
            ["e2e4 c7c5 a2a3 g7g6 b1c3 f8g7"] = {
                ["f1c4"] = 219,
                ["h2h4"] = 4,
            },
            ["e2e4 e7e6 d2d4 d7d5 b1c3 d5e4 c3e4 g8f6 e4f6"] = {
                ["g7f6"] = 219,
            },
            ["e2e4 c7c6 d2d4 d7d5 e4d5"] = {
                ["c6d5"] = 213,
                ["g8f6"] = 4,
                ["c8f5"] = 1,
            },
            ["d2d4 d7d6"] = {
                ["e2e4"] = 70,
                ["c1g5"] = 61,
                ["b1c3"] = 28,
                ["g1f3"] = 14,
                ["g2g3"] = 10,
                ["c1f4"] = 9,
                ["c2c3"] = 8,
                ["c2c4"] = 7,
            },
            ["e2e4 d7d6 d2d4"] = {
                ["g8f6"] = 181,
                ["g7g6"] = 14,
                ["c7c6"] = 13,
                ["a7a6"] = 2,
                ["b8d7"] = 2,
                ["b8c6"] = 1,
                ["e8d7"] = 1,
                ["h7h6"] = 1,
            },
            ["d2d4 g7g6 c2c4"] = {
                ["f8g7"] = 195,
                ["d7d6"] = 3,
                ["a7a6"] = 2,
                ["c7c5"] = 2,
                ["f7f5"] = 2,
                ["c7c6"] = 1,
            },
            ["e2e4 g7g6 d2d4"] = {
                ["f8g7"] = 155,
                ["c7c6"] = 36,
                ["d7d5"] = 5,
                ["a7a6"] = 4,
                ["d7d6"] = 2,
                ["b7b6"] = 1,
            },
            ["e2e3"] = {
                ["d7d5"] = 62,
                ["g7g6"] = 19,
                ["e7e6"] = 18,
                ["c7c6"] = 17,
                ["e7e5"] = 17,
                ["f7f5"] = 16,
                ["b7b6"] = 15,
                ["b8a6"] = 7,
            },
            ["g1f3 g7g6 g2g3"] = {
                ["f8g7"] = 185,
                ["c7c6"] = 13,
                ["e7e5"] = 1,
            },
            ["e2e4 e7e5 g1f3 b8c6"] = {
                ["c2c3"] = 76,
                ["f1c4"] = 72,
                ["d2d4"] = 36,
                ["b1c3"] = 5,
                ["f1b5"] = 5,
                ["c2c4"] = 1,
                ["d2d3"] = 1,
                ["f1e2"] = 1,
            },
            ["e2e4 d7d5 e4d5 d8d5 b1c3 d5a5 d2d4"] = {
                ["g8f6"] = 185,
                ["c7c6"] = 7,
                ["c8f5"] = 1,
            },
            ["e2e4 e7e6 b2b3 d7d5"] = {
                ["c1b2"] = 189,
                ["g1f3"] = 1,
            },
            ["d2d4 d7d5 c1f4"] = {
                ["g8f6"] = 112,
                ["c7c5"] = 49,
                ["b8c6"] = 19,
                ["e7e5"] = 2,
                ["c8f5"] = 1,
                ["c8g4"] = 1,
                ["e7e6"] = 1,
                ["e8d7"] = 1,
            },
            ["e2e4 d7d5 e4d5 g8f6 d2d4"] = {
                ["c8g4"] = 182,
                ["f6d5"] = 3,
                ["c7c6"] = 1,
            },
            ["b2b3 g8f6 c1b2 g7g6"] = {
                ["e2e3"] = 62,
                ["b2f6"] = 48,
                ["b1c3"] = 34,
                ["g1f3"] = 9,
                ["e2e4"] = 8,
                ["c2c4"] = 6,
                ["d2d4"] = 4,
                ["g2g3"] = 3,
            },
            ["c2c4 c7c5"] = {
                ["b1c3"] = 62,
                ["g1f3"] = 48,
                ["g2g3"] = 31,
                ["e2e3"] = 15,
                ["d2d4"] = 9,
                ["b2b3"] = 6,
                ["a2a3"] = 3,
                ["b1a3"] = 1,
            },
            ["e2e4 e7e6 d2d4 d7d5 b1d2 d5e4 d2e4 g8f6 e4f6"] = {
                ["g7f6"] = 169,
            },
            ["b2b3 e7e5 c1b2"] = {
                ["b8c6"] = 137,
                ["d7d6"] = 23,
                ["e5e4"] = 3,
                ["f7f6"] = 2,
                ["f8a3"] = 1,
                ["f8c5"] = 1,
                ["g8f6"] = 1,
            },
            ["e2e4 c7c5 a2a3 b8c6"] = {
                ["b2b4"] = 165,
                ["b1c3"] = 2,
            },
            ["e2e4 c7c6 d2d4 d7d5 e4e5 c8f5 h2h4 h7h5"] = {
                ["c1g5"] = 153,
                ["f1d3"] = 13,
            },
            ["e2e4 e7e6 d2d4 d7d5 b1c3 d5e4 c3e4 g8f6 e4f6 g7f6 g1f3"] = {
                ["b8c6"] = 164,
                ["b7b6"] = 1,
                ["f8e7"] = 1,
            },
            ["d2d3"] = {
                ["b7b6"] = 40,
                ["d7d5"] = 36,
                ["c7c6"] = 24,
                ["g7g6"] = 19,
                ["b8c6"] = 10,
                ["e7e6"] = 9,
                ["b8a6"] = 8,
                ["d7d6"] = 6,
            },
            ["e2e4 d7d6"] = {
                ["d2d4"] = 128,
                ["b1c3"] = 15,
                ["e4e5"] = 12,
                ["f1c4"] = 3,
                ["b2b3"] = 2,
                ["d2d3"] = 2,
                ["e1e2"] = 1,
                ["f1d3"] = 1,
            },
            ["e2e4 d7d6 d2d4 g8f6 b1c3"] = {
                ["g7g6"] = 159,
                ["c7c6"] = 5,
                ["b8c6"] = 1,
            },
            ["d2d4 g7g6 g1f3"] = {
                ["f8g7"] = 147,
                ["c7c5"] = 5,
                ["c7c6"] = 5,
                ["d7d6"] = 4,
                ["f7f5"] = 2,
                ["a7a6"] = 1,
            },
            ["d2d4 c7c6"] = {
                ["c1f4"] = 43,
                ["e2e4"] = 43,
                ["c2c4"] = 24,
                ["c1g5"] = 16,
                ["g1f3"] = 11,
                ["b1c3"] = 8,
                ["d4d5"] = 6,
                ["c2c3"] = 3,
            },
            ["e2e4 e7e6 g1f3"] = {
                ["d7d5"] = 125,
                ["b7b6"] = 27,
                ["d7d6"] = 4,
                ["a7a6"] = 2,
                ["c7c5"] = 1,
                ["e8e7"] = 1,
            },
            ["g1f3 g7g6 g2g3 f8g7 f1g2"] = {
                ["d7d6"] = 88,
                ["f7f5"] = 37,
                ["e7e5"] = 29,
                ["b7b6"] = 1,
                ["c7c6"] = 1,
                ["d7d5"] = 1,
                ["g8f6"] = 1,
                ["g8h6"] = 1,
            },
            ["b2b3 e7e5 c1b2 b8c6 e2e3 g8f6"] = {
                ["f1b5"] = 115,
                ["g1f3"] = 24,
                ["d2d4"] = 10,
                ["g2g3"] = 1,
            },
            ["d2d4 g8f6 c1g5 f6e4 h2h4 c7c5"] = {
                ["d4d5"] = 148,
            },
            ["c2c4 c7c6"] = {
                ["b1c3"] = 93,
                ["g1f3"] = 22,
                ["e2e3"] = 12,
                ["d2d4"] = 7,
                ["g2g3"] = 5,
                ["d1a4"] = 4,
                ["e2e4"] = 4,
            },
            ["d2d4 d7d5 c1f4 g8f6"] = {
                ["e2e3"] = 88,
                ["b1c3"] = 48,
                ["g1f3"] = 4,
                ["e2e4"] = 3,
                ["c2c4"] = 2,
                ["f4c7"] = 1,
            },
            ["d2d4 g8f6 c1g5 f6e4 h2h4 d7d5"] = {
                ["e2e3"] = 134,
                ["b1d2"] = 7,
            },
            ["e2e4 e7e5 b1c3 b8c6 f1c4 g8f6"] = {
                ["d2d3"] = 138,
                ["a2a3"] = 2,
                ["d1h5"] = 1,
            },
            ["b2b3 g7g6"] = {
                ["c1b2"] = 138,
            },
            ["e2e4 c7c5 a2a3 e7e6"] = {
                ["b2b4"] = 137,
                ["b1c3"] = 1,
            },
            ["e2e4 e7e6 d2d4 d7d5 e4e5"] = {
                ["c7c5"] = 101,
                ["g8e7"] = 28,
                ["b7b6"] = 7,
                ["c8d7"] = 1,
                ["g8f6"] = 1,
            },
            ["e2e4 e7e6 d2d4 d7d5 e4d5"] = {
                ["e6d5"] = 130,
                ["g8f6"] = 3,
                ["d8d5"] = 2,
            },
            ["d2d4 g7g6 e2e4"] = {
                ["f8g7"] = 127,
                ["c7c6"] = 6,
                ["c7c5"] = 1,
            },
            ["d2d4 g8f6 c1g5 g7g6 g5f6 e7f6"] = {
                ["e2e3"] = 70,
                ["c2c4"] = 40,
                ["h2h4"] = 20,
                ["g2g3"] = 2,
                ["b1c3"] = 1,
                ["c2c3"] = 1,
            },
            ["e2e4 e7e6 b1c3"] = {
                ["d7d5"] = 112,
                ["b7b6"] = 17,
                ["d7d6"] = 2,
                ["a7a6"] = 1,
                ["e8e7"] = 1,
            },
            ["b2b3 d7d5 c1b2"] = {
                ["c8g4"] = 46,
                ["g8f6"] = 29,
                ["c8f5"] = 24,
                ["c7c5"] = 12,
                ["b8c6"] = 6,
                ["e7e5"] = 4,
                ["c7c6"] = 3,
                ["d5d4"] = 3,
            },
            ["d2d4 g8f6 c1g5 e7e6 b1d2 h7h6"] = {
                ["g5h4"] = 126,
                ["g5f6"] = 4,
            },
            ["g1f3 d7d5"] = {
                ["e2e3"] = 34,
                ["g2g3"] = 34,
                ["c2c4"] = 25,
                ["e2e4"] = 16,
                ["d2d4"] = 9,
                ["b2b3"] = 7,
                ["h1g1"] = 2,
                ["b2b4"] = 1,
            },
            ["e2e4 c7c6 b1c3 d7d5 g1f3"] = {
                ["a7a6"] = 68,
                ["d5e4"] = 40,
                ["c8g4"] = 16,
                ["d5d4"] = 2,
                ["g8f6"] = 2,
                ["g7g6"] = 1,
            },
            ["e2e4 e7e6 d2d4 d7d5 b1d2 d5e4 d2e4 g8f6 e4f6 g7f6 g1f3"] = {
                ["b8c6"] = 124,
                ["b7b6"] = 3,
                ["c7c5"] = 2,
            },
            ["d2d4 e7e5 d4e5"] = {
                ["b8c6"] = 78,
                ["f8c5"] = 48,
                ["d8e7"] = 1,
                ["g8e7"] = 1,
            },
            ["c2c4 g7g6"] = {
                ["b1c3"] = 78,
                ["h2h4"] = 13,
                ["g2g3"] = 12,
                ["d2d4"] = 10,
                ["e2e3"] = 10,
                ["g1f3"] = 3,
                ["e2e4"] = 1,
            },
            ["d2d4 d7d5 c2c4 d5c4 g1f3"] = {
                ["g8f6"] = 100,
                ["a7a6"] = 26,
                ["e7e6"] = 1,
            },
            ["e2e4 e7e5 b1c3 g8f6 f2f4 d7d5 f4e5 f6e4 d1f3 e4c3"] = {
                ["b2c3"] = 125,
                ["d2c3"] = 1,
            },
            ["e2e4 c7c5 b1c3 b8c6"] = {
                ["f1b5"] = 108,
                ["g2g3"] = 13,
                ["f2f4"] = 4,
            },
            ["e2e4 c7c6 d2d4 d7d5 e4e5 c8f5 h2h4 h7h5 c1g5 d8b6"] = {
                ["f1d3"] = 124,
                ["g5h6"] = 1,
            },
            ["g1f3 g7g6 d2d4"] = {
                ["f8g7"] = 120,
                ["c7c6"] = 2,
                ["f7f5"] = 2,
                ["g8f6"] = 1,
            },
            ["d2d4 d7d5 g1f3 g8f6"] = {
                ["g2g3"] = 52,
                ["c1g5"] = 31,
                ["c2c4"] = 24,
                ["c1f4"] = 7,
                ["e2e3"] = 7,
                ["c2c3"] = 1,
            },
            ["e2e4 c7c5 a2a3 b8c6 b2b4 c5b4"] = {
                ["a3b4"] = 121,
            },
            ["b2b3 c7c5"] = {
                ["c1b2"] = 120,
            },
            ["d2d4 g8f6 c1f4"] = {
                ["d7d5"] = 40,
                ["e7e6"] = 23,
                ["c7c5"] = 22,
                ["b7b6"] = 17,
                ["g7g6"] = 6,
                ["d7d6"] = 3,
                ["f6h5"] = 3,
                ["c7c6"] = 2,
            },
            ["e2e4 c7c5 a2a3 g7g6 b1c3 f8g7 f1c4 b8c6"] = {
                ["d2d3"] = 111,
                ["h2h4"] = 8,
            },
            ["e2e4 d7d5 e4d5 d8d5 b1c3 d5a5 d2d4 g8f6 g1f3"] = {
                ["c8f5"] = 117,
                ["c8g4"] = 2,
            },
            ["e2e4 g8f6"] = {
                ["e4e5"] = 78,
                ["b1c3"] = 34,
                ["d2d3"] = 4,
                ["d1e2"] = 2,
                ["g1f3"] = 1,
            },
            ["d2d4 d7d5 c2c4 e7e6"] = {
                ["b1c3"] = 61,
                ["g1f3"] = 53,
                ["c4d5"] = 2,
                ["g2g3"] = 1,
            },
            ["d2d4 g8f6 c1g5 e7e6 b1d2 d7d5"] = {
                ["e2e3"] = 114,
                ["e2e4"] = 1,
                ["g5h4"] = 1,
            },
            ["g1f3 g8f6"] = {
                ["g2g3"] = 40,
                ["d2d4"] = 24,
                ["e2e3"] = 14,
                ["e2e4"] = 11,
                ["c2c4"] = 8,
                ["b2b3"] = 5,
                ["g2g4"] = 4,
                ["a2a4"] = 3,
            },
            ["e2e4 c7c6 d2d4 d7d5 e4d5 c6d5 f1d3"] = {
                ["b8c6"] = 99,
                ["g8f6"] = 10,
                ["g7g6"] = 5,
            },
            ["e2e4 c7c6 g1f3 d7d5 b1c3"] = {
                ["a7a6"] = 58,
                ["d5e4"] = 37,
                ["g7g6"] = 8,
                ["c8g4"] = 6,
                ["g8f6"] = 4,
                ["d5d4"] = 1,
            },
            ["b2b3 g7g6 c1b2 g8f6"] = {
                ["b2f6"] = 22,
                ["b1c3"] = 21,
                ["e2e4"] = 20,
                ["e2e3"] = 19,
                ["d2d4"] = 15,
                ["g1f3"] = 6,
                ["c2c4"] = 5,
                ["g2g4"] = 2,
            },
            ["d2d4 b7b6 e2e4"] = {
                ["c8b7"] = 104,
                ["e7e6"] = 7,
                ["g7g6"] = 1,
            },
            ["d2d4 d7d5 c2c4 c7c6"] = {
                ["b1c3"] = 60,
                ["g1f3"] = 45,
                ["c4d5"] = 5,
            },
            ["e2e4 e7e6 b2b3 d7d5 c1b2 d5e4"] = {
                ["b1c3"] = 109,
            },
            ["e2e4 b7b6 d2d4"] = {
                ["c8b7"] = 86,
                ["e7e6"] = 20,
                ["c8a6"] = 2,
            },
            ["e2e4 c7c5 g1f3"] = {
                ["b8c6"] = 49,
                ["e7e6"] = 30,
                ["d7d6"] = 11,
                ["a7a6"] = 7,
                ["e7e5"] = 4,
                ["g7g6"] = 3,
                ["d7d5"] = 2,
                ["a7a5"] = 1,
            },
            ["b2b3 e7e6"] = {
                ["c1b2"] = 104,
                ["c1a3"] = 1,
                ["e2e3"] = 1,
                ["g1f3"] = 1,
            },
            ["d2d4 f7f5"] = {
                ["e2e4"] = 67,
                ["d1d3"] = 24,
                ["g1f3"] = 5,
                ["c1g5"] = 3,
                ["b1c3"] = 2,
                ["g2g3"] = 2,
                ["g2g4"] = 2,
                ["c1f4"] = 1,
            },
            ["e2e4 b8c6 g1f3"] = {
                ["d7d6"] = 48,
                ["e7e5"] = 16,
                ["c6b4"] = 11,
                ["d7d5"] = 10,
                ["c6b8"] = 7,
                ["e7e6"] = 7,
                ["g8f6"] = 4,
                ["g7g6"] = 3,
            },
            ["e2e4 c7c6 d2d4 d7d5 e4e5 c6c5"] = {
                ["d4c5"] = 100,
                ["g1f3"] = 4,
                ["c2c3"] = 1,
                ["c2c4"] = 1,
            },
            ["c2c4 g8f6 b1c3 g7g6"] = {
                ["e2e4"] = 91,
                ["d2d4"] = 9,
                ["g1f3"] = 2,
                ["g2g4"] = 2,
                ["g2g3"] = 1,
            },
            ["e2e4 c7c6 b1c3 d7d5"] = {
                ["d1f3"] = 38,
                ["g1f3"] = 30,
                ["d1e2"] = 21,
                ["d2d4"] = 10,
                ["e4d5"] = 3,
                ["e4e5"] = 2,
                ["d2d3"] = 1,
            },
            ["e2e4 d7d5 e4d5 d8d5"] = {
                ["g1f3"] = 86,
                ["b1c3"] = 11,
                ["h2h3"] = 6,
            },
            ["d2d4 e7e5"] = {
                ["d4e5"] = 80,
                ["g1f3"] = 8,
                ["c1g5"] = 4,
                ["c2c3"] = 3,
                ["e2e4"] = 3,
                ["e2e3"] = 2,
                ["b1c3"] = 1,
                ["g2g3"] = 1,
            },
            ["d2d4 e7e6 c2c4"] = {
                ["b7b6"] = 74,
                ["d7d5"] = 8,
                ["g8f6"] = 7,
                ["c7c5"] = 4,
                ["f8b4"] = 3,
                ["f7f5"] = 2,
                ["g7g6"] = 2,
                ["a7a6"] = 1,
            },
            ["b2b3 c7c6"] = {
                ["c1b2"] = 100,
                ["e2e3"] = 1,
            },
            ["g1f3 d7d5 g2g3"] = {
                ["c8g4"] = 41,
                ["b8c6"] = 23,
                ["b8d7"] = 10,
                ["g8f6"] = 8,
                ["c8h3"] = 5,
                ["g7g6"] = 5,
                ["c7c5"] = 3,
                ["c7c6"] = 3,
            },
            ["b2b3 b7b6"] = {
                ["c1b2"] = 100,
            },
            ["c2c4 e7e6 b1c3 d7d5"] = {
                ["e2e3"] = 87,
                ["d2d4"] = 10,
                ["c4d5"] = 1,
                ["e2e4"] = 1,
                ["g1f3"] = 1,
            },
            ["e2e4 e7e6 b2b3 d7d5 c1b2 d5e4 b1c3 g8f6"] = {
                ["d1e2"] = 97,
                ["g2g4"] = 3,
            },
            ["b2b3 b7b6 c1b2 c8b7"] = {
                ["e2e3"] = 66,
                ["g1f3"] = 15,
                ["c2c4"] = 9,
                ["d2d4"] = 4,
                ["a2a4"] = 3,
                ["b1c3"] = 2,
            },
            ["d2d4 g8f6 c2c4 e7e6"] = {
                ["b1c3"] = 56,
                ["g1f3"] = 38,
                ["g2g3"] = 2,
                ["g2g4"] = 2,
                ["e2e4"] = 1,
            },
            ["e2e4 d7d5 e4d5 g8f6 g1f3"] = {
                ["c8g4"] = 93,
                ["d8d5"] = 2,
                ["f6d5"] = 2,
                ["c7c6"] = 1,
                ["g7g6"] = 1,
            },
            ["b1c3"] = {
                ["b7b6"] = 26,
                ["d7d5"] = 20,
                ["b8a6"] = 10,
                ["a7a6"] = 9,
                ["e7e6"] = 7,
                ["g7g6"] = 7,
                ["b7b5"] = 6,
                ["c7c6"] = 6,
            },
            ["e2e4 c7c6 d2d4 d7d5 e4d5 c6d5 f1d3 b8c6 c2c3"] = {
                ["g7g6"] = 44,
                ["d8c7"] = 38,
                ["g8f6"] = 11,
                ["f7f6"] = 2,
                ["e7e6"] = 1,
            },
        },
    },
    ["hikaru"] = {
        ["name"] = "Hikaru Nakamura",
        ["games"] = 10218,
        ["phases"] = {{
            ["weights"] = {0.8358, 0.0569, 0.7316, 0.6172, 0.8868, 0.4734, -0.3485, 0.5625, -0.218, 0.678, 0.2853, -0.0942, -0.2815},
            ["rates"] = {0.122, 0.0102, 0.0545, 0.5705, 0.3102, 0.4525, 0.0482, 0.0608, 0.3149, 0.054, 0.0585, 0.1725, 0.119},
            ["temperature"] = 0.8,
        }, {
            ["weights"] = {1.0725, 0.1806, 0.1585, 0.1322, 0.3091, 0.3031, -0.2154, 0.7932, -0.2307, 0.0554, -0.057, -0.1527, -0.014},
            ["rates"] = {0.2492, 0.045, 0.0131, 0.3797, 0.0565, 0.2191, 0.1713, 0.1008, 0.3602, 0.0054, 0.0703, 0.0346, 0.2801},
            ["temperature"] = 0.8,
        }, {
            ["weights"] = {0.8699, 0.4573, 0.001, 0.2443, 0.0524, 0.3272, -0.0448, 0.417, -0.0283, -0.0026, 0.1228, -0.0853, 0.221},
            ["rates"] = {0.1477, 0.1211, 0.0001, 0.3667, 0.0178, 0.1676, 0.0557, 0.0417, 0.415, 0.0009, 0.2789, 0.0229, 0.427},
            ["temperature"] = 0.8,
        }},
        ["openings"] = {
            [""] = {
                ["e2e4"] = 1410,
                ["g1f3"] = 1375,
                ["d2d4"] = 841,
                ["b2b3"] = 419,
                ["c2c4"] = 249,
                ["g2g3"] = 103,
                ["a2a3"] = 47,
                ["h2h4"] = 45,
            },
            ["e2e4"] = {
                ["e7e5"] = 789,
                ["c7c5"] = 464,
                ["g7g6"] = 348,
                ["c7c6"] = 184,
                ["d7d5"] = 112,
                ["a7a6"] = 92,
                ["e7e6"] = 87,
                ["g8f6"] = 34,
            },
            ["d2d4"] = {
                ["g8f6"] = 812,
                ["g7g6"] = 314,
                ["d7d5"] = 184,
                ["f7f5"] = 112,
                ["a7a6"] = 49,
                ["e7e6"] = 49,
                ["d7d6"] = 29,
                ["c7c5"] = 23,
            },
            ["e2e4 e7e5 g1f3"] = {
                ["b8c6"] = 726,
                ["g8f6"] = 16,
                ["d7d6"] = 1,
            },
            ["g1f3 d7d5"] = {
                ["e2e3"] = 263,
                ["b2b3"] = 148,
                ["g2g3"] = 144,
                ["d2d4"] = 61,
                ["c2c4"] = 9,
                ["d2d3"] = 2,
            },
            ["d2d4 g8f6 c2c4"] = {
                ["e7e6"] = 431,
                ["g7g6"] = 119,
                ["b7b6"] = 25,
                ["c7c5"] = 13,
                ["b8c6"] = 11,
                ["c7c6"] = 8,
                ["a7a6"] = 1,
            },
            ["d2d4 g8f6"] = {
                ["c2c4"] = 363,
                ["c1g5"] = 134,
                ["g1f3"] = 51,
                ["c1f4"] = 16,
                ["b1c3"] = 5,
                ["g2g3"] = 1,
            },
            ["g1f3 g8f6"] = {
                ["b2b3"] = 281,
                ["g2g3"] = 97,
                ["e2e3"] = 60,
                ["d2d4"] = 58,
                ["c2c4"] = 34,
                ["d2d3"] = 3,
                ["a2a3"] = 1,
                ["b2b4"] = 1,
            },
            ["e2e4 e7e5"] = {
                ["g1f3"] = 379,
                ["f1c4"] = 73,
                ["b1c3"] = 66,
                ["f2f4"] = 10,
                ["d2d3"] = 3,
                ["d1h5"] = 2,
                ["e1e2"] = 2,
                ["d2d4"] = 1,
            },
            ["e2e4 c7c5"] = {
                ["g1f3"] = 396,
                ["b1c3"] = 70,
                ["c2c3"] = 29,
                ["d2d4"] = 22,
                ["f2f4"] = 8,
                ["d1h5"] = 2,
                ["e1e2"] = 2,
                ["b2b3"] = 1,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1b5"] = {
                ["g8f6"] = 276,
                ["a7a6"] = 105,
                ["g8e7"] = 10,
                ["g7g6"] = 7,
                ["d7d6"] = 5,
                ["f7f5"] = 1,
            },
            ["g1f3"] = {
                ["d7d5"] = 171,
                ["g7g6"] = 99,
                ["g8f6"] = 81,
                ["f7f5"] = 9,
                ["b7b6"] = 8,
                ["e7e6"] = 5,
                ["a7a6"] = 4,
                ["c7c5"] = 4,
            },
            ["e2e4 c7c5 g1f3"] = {
                ["d7d6"] = 194,
                ["e7e6"] = 83,
                ["b8c6"] = 79,
                ["g7g6"] = 25,
                ["a7a6"] = 4,
                ["g8f6"] = 1,
            },
            ["e2e4 e7e5 g1f3 b8c6"] = {
                ["f1b5"] = 243,
                ["d2d4"] = 38,
                ["f1c4"] = 33,
                ["b1c3"] = 17,
                ["c2c3"] = 3,
            },
            ["e2e4 g7g6 d2d4"] = {
                ["f8g7"] = 222,
                ["c7c6"] = 66,
                ["d7d6"] = 8,
                ["c7c5"] = 6,
                ["a7a6"] = 1,
                ["g8f6"] = 1,
            },
            ["d2d4 g8f6 c2c4 e7e6 g1f3"] = {
                ["d7d5"] = 219,
                ["f8b4"] = 26,
                ["b7b6"] = 22,
                ["c7c5"] = 7,
                ["b8c6"] = 1,
            },
            ["c2c4"] = {
                ["e7e5"] = 99,
                ["g8f6"] = 86,
                ["g7g6"] = 34,
                ["e7e6"] = 27,
                ["f7f5"] = 6,
                ["c7c6"] = 3,
                ["a7a6"] = 2,
                ["b7b6"] = 2,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1c4"] = {
                ["f8c5"] = 169,
                ["g8f6"] = 85,
            },
            ["d2d4 g8f6 c2c4 e7e6"] = {
                ["g1f3"] = 128,
                ["b1c3"] = 98,
                ["g2g3"] = 10,
            },
            ["d2d4 d7d5"] = {
                ["c2c4"] = 157,
                ["g1f3"] = 29,
                ["c1g5"] = 14,
                ["b1c3"] = 8,
                ["c1f4"] = 6,
                ["e2e3"] = 2,
                ["b1d2"] = 1,
                ["f2f3"] = 1,
            },
            ["e2e4 c7c5 g1f3 d7d6"] = {
                ["d2d4"] = 104,
                ["f1b5"] = 57,
                ["c2c3"] = 29,
                ["b1c3"] = 16,
                ["f1c4"] = 11,
            },
            ["g1f3 d7d5 e2e3 g8f6"] = {
                ["c2c4"] = 150,
                ["b2b3"] = 38,
                ["d2d4"] = 6,
            },
            ["b2b3 d7d5"] = {
                ["c1b2"] = 154,
                ["g1f3"] = 2,
                ["e2e3"] = 1,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1b5 g8f6 e1g1"] = {
                ["f6e4"] = 153,
                ["f8c5"] = 1,
            },
            ["d2d4 d7d5 c2c4"] = {
                ["e7e6"] = 61,
                ["c7c6"] = 39,
                ["d5c4"] = 31,
                ["c7c5"] = 17,
                ["e7e5"] = 2,
                ["g8f6"] = 1,
            },
            ["d2d4 g8f6 c2c4 e7e6 g1f3 d7d5 b1c3"] = {
                ["f8e7"] = 128,
                ["d5c4"] = 7,
                ["a7a6"] = 4,
                ["b8d7"] = 3,
                ["c7c6"] = 3,
                ["c7c5"] = 1,
                ["f8b4"] = 1,
                ["h7h6"] = 1,
            },
            ["e2e4 c7c5 g1f3 d7d6 d2d4"] = {
                ["c5d4"] = 146,
                ["g8f6"] = 1,
            },
            ["d2d4 g8f6 g1f3"] = {
                ["e7e6"] = 51,
                ["d7d5"] = 49,
                ["g7g6"] = 28,
                ["b7b6"] = 7,
                ["c7c5"] = 4,
                ["b7b5"] = 3,
                ["h7h6"] = 1,
            },
            ["e2e4 c7c5 g1f3 d7d6 d2d4 c5d4 f3d4"] = {
                ["g8f6"] = 139,
            },
            ["d2d4 g7g6 c2c4"] = {
                ["f8g7"] = 134,
                ["f7f5"] = 2,
                ["d7d6"] = 1,
                ["g8f6"] = 1,
            },
            ["e2e4 g7g6 d2d4 f8g7 b1c3"] = {
                ["a7a6"] = 91,
                ["c7c6"] = 35,
                ["d7d6"] = 8,
                ["c7c5"] = 2,
            },
            ["d2d4 g8f6 c2c4 e7e6 b1c3"] = {
                ["f8b4"] = 130,
                ["d7d5"] = 5,
            },
            ["g1f3 g8f6 b2b3 g7g6"] = {
                ["c1b2"] = 104,
                ["d2d4"] = 28,
                ["e2e3"] = 2,
                ["c2c4"] = 1,
            },
            ["e2e4 c7c5 g1f3 d7d6 d2d4 c5d4 f3d4 g8f6 b1c3"] = {
                ["a7a6"] = 94,
                ["g7g6"] = 30,
                ["b8c6"] = 5,
                ["e7e5"] = 3,
                ["e7e6"] = 1,
            },
            ["e2e4 c7c6 d2d4"] = {
                ["d7d5"] = 118,
                ["g7g6"] = 7,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1b5 g8f6"] = {
                ["d2d3"] = 89,
                ["e1g1"] = 34,
                ["b5c6"] = 1,
            },
            ["e2e4 e7e6"] = {
                ["d2d4"] = 67,
                ["d2d3"] = 23,
                ["b1c3"] = 11,
                ["f2f4"] = 7,
                ["e1e2"] = 3,
                ["d1e2"] = 2,
                ["b2b3"] = 1,
                ["c2c4"] = 1,
            },
            ["e2e4 c7c6"] = {
                ["b1c3"] = 41,
                ["d2d4"] = 40,
                ["g1f3"] = 30,
                ["d2d3"] = 4,
                ["f1c4"] = 1,
            },
            ["g1f3 c7c5"] = {
                ["e2e4"] = 49,
                ["b2b3"] = 33,
                ["e2e3"] = 17,
                ["g2g3"] = 9,
                ["c2c4"] = 6,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1b5 g8f6 d2d3"] = {
                ["f8c5"] = 108,
                ["c6e7"] = 3,
                ["d7d6"] = 2,
            },
            ["b2b3 e7e5"] = {
                ["c1b2"] = 111,
            },
            ["d2d4 g8f6 c2c4 g7g6"] = {
                ["b1c3"] = 77,
                ["g1f3"] = 17,
                ["f2f3"] = 11,
                ["g2g3"] = 4,
            },
            ["e2e4 d7d5 e4d5"] = {
                ["d8d5"] = 107,
                ["g8f6"] = 1,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1b5 a7a6"] = {
                ["b5a4"] = 99,
                ["b5c6"] = 6,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1b5 a7a6 b5a4"] = {
                ["g7g6"] = 27,
                ["f8c5"] = 25,
                ["g8f6"] = 25,
                ["d7d6"] = 21,
                ["f7f5"] = 3,
                ["b7b5"] = 1,
                ["g8e7"] = 1,
            },
            ["g1f3 g8f6 b2b3 g7g6 c1b2 f8g7"] = {
                ["d2d4"] = 87,
                ["e2e3"] = 14,
                ["g2g3"] = 2,
            },
            ["b2b3 e7e5 c1b2 b8c6"] = {
                ["e2e3"] = 77,
                ["c2c4"] = 22,
                ["e2e4"] = 1,
            },
            ["d2d4 g7g6 e2e4"] = {
                ["f8g7"] = 85,
                ["c7c6"] = 6,
                ["d7d6"] = 5,
                ["c7c5"] = 4,
            },
            ["d2d4 g8f6 c2c4 e7e6 g1f3 d7d5 b1c3 f8e7 c1f4"] = {
                ["e8g8"] = 100,
            },
            ["e2e4 c7c5 g1f3 d7d6 d2d4 c5d4"] = {
                ["f3d4"] = 78,
                ["d1d4"] = 22,
            },
            ["g1f3 d7d5 e2e3 g8f6 c2c4 e7e6"] = {
                ["b2b3"] = 64,
                ["b1c3"] = 25,
                ["d2d4"] = 10,
                ["d1c2"] = 1,
            },
            ["b2b3 g8f6"] = {
                ["c1b2"] = 96,
            },
            ["d2d4 g8f6 c2c4 e7e6 g1f3 d7d5"] = {
                ["b1c3"] = 65,
                ["g2g3"] = 21,
                ["c1g5"] = 5,
                ["e2e3"] = 5,
            },
            ["d2d4 g8f6 c2c4 g7g6 b1c3"] = {
                ["f8g7"] = 80,
                ["d7d5"] = 16,
            },
            ["d2d4 g8f6 c2c4 e7e6 g1f3 d7d5 b1c3 f8e7 c1f4 e8g8 e2e3"] = {
                ["b8d7"] = 53,
                ["c7c5"] = 36,
                ["b7b6"] = 5,
            },
            ["e2e4 d7d5 e4d5 d8d5 b1c3"] = {
                ["d5a5"] = 78,
                ["d5d8"] = 12,
                ["d5d6"] = 4,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1b5 a7a6 b5a4 g8f6"] = {
                ["e1g1"] = 62,
                ["d2d3"] = 26,
                ["a4c6"] = 3,
            },
            ["d2d4 g8f6 c2c4 e7e6 b1c3 f8b4"] = {
                ["d1c2"] = 40,
                ["e2e3"] = 33,
                ["g1f3"] = 8,
                ["f2f3"] = 5,
                ["g2g3"] = 1,
            },
            ["g1f3 d7d5 g2g3"] = {
                ["g7g6"] = 57,
                ["g8f6"] = 16,
                ["c7c5"] = 3,
                ["c7c6"] = 3,
                ["b7b6"] = 2,
                ["b8c6"] = 2,
                ["c8g4"] = 2,
            },
            ["e2e4 c7c5 g1f3 b8c6"] = {
                ["d2d4"] = 25,
                ["b1c3"] = 18,
                ["c2c3"] = 18,
                ["f1b5"] = 17,
                ["f1c4"] = 5,
            },
            ["e2e4 e7e6 d2d4"] = {
                ["d7d5"] = 77,
                ["b7b6"] = 3,
                ["e8e7"] = 1,
                ["g7g6"] = 1,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1b5 g8f6 d2d3 f8c5"] = {
                ["b5c6"] = 44,
                ["c2c3"] = 19,
                ["e1g1"] = 12,
                ["b1d2"] = 3,
                ["c1e3"] = 1,
            },
            ["d2d4 d7d5 c2c4 c7c6"] = {
                ["g1f3"] = 46,
                ["b1c3"] = 27,
                ["c4d5"] = 4,
                ["e2e3"] = 1,
            },
            ["e2e4 c7c5 g1f3 e7e6"] = {
                ["d2d4"] = 46,
                ["c2c3"] = 24,
                ["g2g3"] = 7,
                ["b2b3"] = 1,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1b5 g8f6 e1g1 f6e4 f1e1"] = {
                ["e4d6"] = 78,
            },
            ["e2e4 c7c5 g1f3 d7d6 d2d4 c5d4 f3d4 g8f6"] = {
                ["b1c3"] = 74,
                ["f2f3"] = 3,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1c4 g8f6 d2d3"] = {
                ["f8c5"] = 47,
                ["h7h6"] = 17,
                ["f8e7"] = 13,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1b5 g8f6 e1g1 f6e4 f1e1 e4d6 f3e5"] = {
                ["f8e7"] = 74,
                ["c6e5"] = 2,
            },
            ["d2d4 g8f6 c2c4 g7g6 b1c3 f8g7 e2e4"] = {
                ["d7d6"] = 73,
                ["e8g8"] = 2,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1b5 g8f6 e1g1 f6e4 d2d4"] = {
                ["e4d6"] = 75,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1c4 f8c5 c2c3"] = {
                ["g8f6"] = 74,
            },
            ["e2e4 a7a6 d2d4"] = {
                ["e7e6"] = 37,
                ["c7c6"] = 31,
                ["b7b5"] = 2,
                ["h7h6"] = 1,
            },
            ["c2c4 g8f6"] = {
                ["b1c3"] = 59,
                ["g2g3"] = 4,
                ["g1f3"] = 3,
                ["d2d3"] = 2,
            },
            ["d2d4 d7d5 c2c4 e7e6"] = {
                ["b1c3"] = 41,
                ["g1f3"] = 25,
                ["c4d5"] = 1,
                ["g2g3"] = 1,
            },
            ["e2e4 e7e6 d2d4 d7d5"] = {
                ["b1c3"] = 31,
                ["b1d2"] = 17,
                ["e4d5"] = 11,
                ["e4e5"] = 8,
            },
            ["g1f3 g8f6 b2b3 g7g6 c1b2 f8g7 d2d4 e8g8"] = {
                ["e2e3"] = 66,
                ["g2g3"] = 1,
            },
            ["c2c4 e7e5"] = {
                ["b1c3"] = 41,
                ["a2a3"] = 14,
                ["g2g3"] = 10,
                ["d2d3"] = 1,
            },
            ["d2d4 g8f6 c2c4 e7e6 g1f3 d7d5 g2g3"] = {
                ["f8e7"] = 51,
                ["f8b4"] = 11,
                ["d5c4"] = 4,
            },
            ["e2e4 c7c6 d2d4 d7d5 e4e5"] = {
                ["c8f5"] = 64,
                ["c6c5"] = 1,
                ["g7g6"] = 1,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1c4 f8c5 e1g1"] = {
                ["g8f6"] = 66,
            },
            ["g1f3 d7d5 b2b3 g8f6"] = {
                ["c1b2"] = 55,
                ["e2e3"] = 9,
                ["c2c4"] = 1,
                ["g2g3"] = 1,
            },
            ["g1f3 g8f6 b2b3 d7d5"] = {
                ["c1b2"] = 50,
                ["e2e3"] = 9,
                ["c2c4"] = 5,
                ["g2g3"] = 2,
            },
            ["c2c4 g8f6 b1c3"] = {
                ["e7e5"] = 26,
                ["e7e6"] = 26,
                ["g7g6"] = 10,
                ["c7c6"] = 1,
                ["d7d5"] = 1,
            },
            ["e2e4 e7e5 f1c4 g8f6"] = {
                ["d2d3"] = 63,
                ["b1c3"] = 1,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1c4 f8c5 e1g1 g8f6 d2d3"] = {
                ["d7d6"] = 48,
                ["e8g8"] = 9,
                ["h7h6"] = 6,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1b5 g8f6 e1g1 f6e4 d2d4 e4d6 b5c6"] = {
                ["d7c6"] = 62,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1c4 f8c5 c2c3 g8f6 d2d3"] = {
                ["d7d6"] = 46,
                ["e8g8"] = 14,
                ["a7a6"] = 1,
            },
            ["g1f3 d7d5 d2d4 g8f6"] = {
                ["c2c4"] = 30,
                ["e2e3"] = 19,
                ["c1f4"] = 8,
                ["g2g3"] = 1,
                ["h2h3"] = 1,
            },
            ["c2c4 e7e5 b1c3"] = {
                ["g8f6"] = 47,
                ["b8c6"] = 10,
                ["f8b4"] = 1,
            },
            ["b2b3 g8f6 c1b2 g7g6"] = {
                ["e2e3"] = 16,
                ["b2f6"] = 13,
                ["d2d4"] = 11,
                ["g1f3"] = 11,
                ["e2e4"] = 5,
                ["g2g3"] = 1,
            },
            ["e2e4 c7c5 g1f3 d7d6 d2d4 c5d4 f3d4 g8f6 b1c3 a7a6"] = {
                ["c1e3"] = 17,
                ["f1e2"] = 9,
                ["c1g5"] = 8,
                ["h2h3"] = 5,
                ["f1d3"] = 4,
                ["f1c4"] = 3,
                ["f2f3"] = 3,
                ["d4b3"] = 2,
            },
            ["d2d4 g7g6 g1f3"] = {
                ["f8g7"] = 49,
                ["f7f5"] = 6,
                ["d7d6"] = 1,
            },
            ["d2d4 g8f6 c2c4 g7g6 b1c3 d7d5"] = {
                ["c4d5"] = 38,
                ["g1f3"] = 8,
                ["c1f4"] = 4,
                ["c1g5"] = 2,
                ["d1b3"] = 2,
                ["e2e3"] = 1,
                ["e2e4"] = 1,
            },
            ["d2d4 g7g6 c2c4 f8g7 b1c3"] = {
                ["c7c5"] = 39,
                ["d7d6"] = 14,
                ["g8f6"] = 2,
            },
            ["d2d4 g8f6 c1g5 d7d5"] = {
                ["e2e3"] = 39,
                ["b1d2"] = 6,
                ["g5f6"] = 5,
                ["b1c3"] = 4,
                ["g1f3"] = 1,
            },
            ["e2e4 g7g6 d2d4 f8g7 g1f3"] = {
                ["c7c6"] = 20,
                ["d7d6"] = 16,
                ["a7a6"] = 13,
                ["c7c5"] = 3,
                ["b7b6"] = 1,
                ["g8f6"] = 1,
            },
            ["d2d4 g8f6 c2c4 e7e6 b1c3 f8b4 e2e3"] = {
                ["e8g8"] = 47,
                ["b7b6"] = 5,
            },
            ["e2e4 d7d5 e4d5 d8d5 b1c3 d5a5 d2d4"] = {
                ["c7c6"] = 48,
                ["c8f5"] = 2,
                ["g8f6"] = 2,
            },
            ["c2c4 e7e6"] = {
                ["b1c3"] = 22,
                ["g1f3"] = 17,
                ["g2g3"] = 6,
                ["d2d4"] = 5,
                ["b2b3"] = 1,
            },
            ["d2d4 g8f6 c2c4 e7e6 g1f3 d7d5 g2g3 f8e7 f1g2"] = {
                ["e8g8"] = 50,
            },
            ["g2g3 d7d5"] = {
                ["f1g2"] = 41,
                ["g1f3"] = 7,
                ["d2d3"] = 1,
                ["f2f4"] = 1,
            },
            ["b2b3 d7d5 c1b2 g8f6"] = {
                ["d2d3"] = 21,
                ["g1f3"] = 18,
                ["g2g3"] = 6,
                ["e2e3"] = 4,
            },
            ["g1f3 d7d5 g2g3 g8f6"] = {
                ["f1g2"] = 48,
                ["d2d3"] = 1,
            },
            ["g1f3 g8f6 c2c4"] = {
                ["g7g6"] = 22,
                ["e7e6"] = 17,
                ["c7c6"] = 4,
                ["b8c6"] = 3,
                ["b7b6"] = 2,
                ["d7d6"] = 1,
            },
            ["e2e4 c7c5 g1f3 e7e6 d2d4"] = {
                ["c5d4"] = 48,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1b5 g8f6 d2d3 f8c5 b5c6"] = {
                ["d7c6"] = 47,
            },
            ["e2e4 c7c5 g1f3 e7e6 d2d4 c5d4"] = {
                ["f3d4"] = 46,
            },
            ["e2e4 c7c5 g1f3 e7e6 d2d4 c5d4 f3d4"] = {
                ["a7a6"] = 43,
                ["g8f6"] = 3,
            },
            ["d2d4 d7d5 c2c4 c7c6 g1f3 g8f6"] = {
                ["e2e3"] = 21,
                ["b1c3"] = 15,
                ["d1c2"] = 5,
                ["g2g3"] = 3,
                ["b1d2"] = 1,
            },
            ["d2d4 g7g6 c2c4 f8g7 g1f3"] = {
                ["d7d6"] = 29,
                ["c7c5"] = 6,
                ["f7f5"] = 5,
                ["b7b6"] = 3,
                ["c7c6"] = 1,
                ["g8f6"] = 1,
            },
            ["d2d4 g8f6 c2c4 e7e6 b1c3 f8b4 d1c2"] = {
                ["e8g8"] = 42,
                ["c7c5"] = 2,
                ["b7b6"] = 1,
            },
            ["e2e4 e7e5 b1c3 g8f6"] = {
                ["f1c4"] = 22,
                ["f2f4"] = 13,
                ["g2g3"] = 9,
                ["g1f3"] = 1,
            },
            ["e2e4 e7e5 g1f3 g8f6"] = {
                ["f3e5"] = 34,
                ["b1c3"] = 8,
                ["d2d4"] = 2,
                ["d2d3"] = 1,
            },
            ["g1f3 d7d5 e2e3 g8f6 c2c4 c7c6"] = {
                ["d2d4"] = 34,
                ["d1c2"] = 5,
                ["b1c3"] = 4,
                ["b2b3"] = 2,
            },
            ["g1f3 d7d5 g2g3 g7g6 f1g2"] = {
                ["f8g7"] = 45,
            },
            ["d2d4 g8f6 c2c4 e7e6 g1f3 d7d5 g2g3 f8e7 f1g2 e8g8 e1g1"] = {
                ["d5c4"] = 44,
            },
            ["e2e4 c7c5 g1f3 b8c6 f1b5"] = {
                ["g7g6"] = 13,
                ["g8f6"] = 11,
                ["d7d6"] = 9,
                ["e7e5"] = 6,
                ["e7e6"] = 5,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1b5 g8f6 d2d3 f8c5 b5c6 d7c6"] = {
                ["b1d2"] = 30,
                ["h2h3"] = 7,
                ["e1g1"] = 6,
                ["c1e3"] = 1,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1c4 f8c5 e1g1 g8f6 d2d3 d7d6 c2c3"] = {
                ["h7h6"] = 16,
                ["e8g8"] = 14,
                ["a7a6"] = 13,
                ["a7a5"] = 1,
            },
            ["d2d4 g7g6 e2e4 f8g7 b1c3"] = {
                ["a7a6"] = 30,
                ["c7c6"] = 8,
                ["d7d6"] = 4,
                ["c7c5"] = 1,
            },
            ["e2e4 e7e5 g1f3 b8c6 b1c3"] = {
                ["g8f6"] = 37,
                ["f8b4"] = 2,
                ["f7f5"] = 1,
                ["f8c5"] = 1,
                ["g7g6"] = 1,
                ["g8e7"] = 1,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1b5 a7a6 b5a4 g8f6 e1g1 f8e7"] = {
                ["f1e1"] = 36,
                ["d2d3"] = 6,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1c4 f8c5 c2c3 g8f6 d2d3 d7d6 e1g1"] = {
                ["h7h6"] = 18,
                ["e8g8"] = 11,
                ["a7a5"] = 6,
                ["a7a6"] = 6,
            },
            ["g1f3 d7d5 g2g3 g7g6"] = {
                ["f1g2"] = 25,
                ["d2d4"] = 13,
                ["c2c4"] = 2,
                ["c2c3"] = 1,
            },
            ["g1f3 g7g6"] = {
                ["e2e4"] = 34,
                ["b2b3"] = 3,
                ["d2d4"] = 2,
                ["d2d3"] = 1,
                ["e2e3"] = 1,
            },
            ["b2b3 e7e5 c1b2 b8c6 e2e3 g8f6"] = {
                ["f1b5"] = 36,
                ["c2c4"] = 3,
                ["g1f3"] = 1,
            },
            ["e2e4 c7c6 b1c3 d7d5"] = {
                ["g1f3"] = 40,
            },
            ["e2e4 c7c6 d2d4 d7d5"] = {
                ["e4e5"] = 26,
                ["e4d5"] = 11,
                ["b1c3"] = 3,
            },
            ["e2e4 e7e6 d2d4 d7d5 b1c3"] = {
                ["g8f6"] = 33,
                ["f8b4"] = 5,
                ["d5e4"] = 2,
            },
            ["c2c4 e7e5 b1c3 g8f6 g1f3"] = {
                ["b8c6"] = 39,
            },
            ["e2e4 g7g6 d2d4 c7c6 b1c3"] = {
                ["d7d5"] = 39,
            },
            ["g1f3 d7d5 d2d4"] = {
                ["g8f6"] = 27,
                ["c7c6"] = 4,
                ["e7e6"] = 3,
                ["b8c6"] = 2,
                ["c7c5"] = 2,
                ["g7g6"] = 1,
            },
            ["g1f3 d7d5 e2e3 c7c5"] = {
                ["b2b3"] = 36,
                ["d2d4"] = 3,
            },
            ["d2d4 g8f6 c2c4 g7g6 b1c3 d7d5 c4d5 f6d5"] = {
                ["e2e4"] = 35,
                ["c3a4"] = 2,
                ["d1a4"] = 1,
            },
            ["d2d4 g8f6 c2c4 g7g6 b1c3 f8g7 e2e4 d7d6 g1f3"] = {
                ["e8g8"] = 38,
            },
            ["e2e4 e7e5 g1f3 b8c6 d2d4 e5d4"] = {
                ["f3d4"] = 33,
                ["f1c4"] = 5,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1b5 g8f6 d2d3 f8c5 c2c3"] = {
                ["e8g8"] = 28,
                ["d7d5"] = 10,
            },
            ["g1f3 g7g6 g2g3"] = {
                ["f8g7"] = 34,
                ["d7d5"] = 3,
                ["d7d6"] = 1,
            },
            ["e2e4 c7c5 c2c3"] = {
                ["d7d5"] = 20,
                ["g8f6"] = 9,
                ["e7e6"] = 5,
                ["g7g6"] = 3,
            },
            ["e2e4 c7c5 g1f3 d7d6 f1b5 b8d7"] = {
                ["b5a4"] = 20,
                ["e1g1"] = 8,
                ["a2a4"] = 3,
                ["c2c4"] = 3,
                ["d2d4"] = 2,
                ["c2c3"] = 1,
            },
            ["e2e4 c7c6 g1f3"] = {
                ["d7d5"] = 36,
                ["g7g6"] = 1,
            },
            ["e2e4 d7d5 e4d5 d8d5 b1c3 d5a5 d2d4 c7c6 g1f3"] = {
                ["g8f6"] = 20,
                ["c8f5"] = 16,
            },
            ["g1f3 g8f6 g2g3 g7g6"] = {
                ["f1g2"] = 21,
                ["b2b3"] = 8,
                ["d2d3"] = 6,
                ["d2d4"] = 1,
            },
            ["c2c4 e7e5 g2g3"] = {
                ["g8f6"] = 28,
                ["g7g6"] = 3,
                ["c7c6"] = 2,
                ["b8c6"] = 1,
                ["f7f5"] = 1,
            },
        },
    },
    ["kasparov"] = {
        ["name"] = "Garry Kasparov",
        ["games"] = 2119,
        ["phases"] = {{
            ["weights"] = {0.7733, 0.0281, 0.6434, 0.727, 0.6658, 0.3471, -0.3734, 0.5638, -0.2502, 0.3867, 0.312, -0.1398, -0.1949},
            ["rates"] = {0.1313, 0.0086, 0.0595, 0.6083, 0.3032, 0.4647, 0.0483, 0.0763, 0.285, 0.0384, 0.0614, 0.2006, 0.1301},
            ["temperature"] = 0.8,
        }, {
            ["weights"] = {1.0836, 0.1823, 0.1582, 0.1973, 0.3262, 0.3599, -0.2497, 0.7777, -0.1934, 0.0448, -0.0776, -0.0839, 0.0594},
            ["rates"] = {0.2637, 0.0529, 0.0137, 0.3946, 0.0594, 0.228, 0.1687, 0.1047, 0.3665, 0.0072, 0.0562, 0.0426, 0.3263},
            ["temperature"] = 0.8,
        }, {
            ["weights"] = {0.7281, 0.3147, 0.0047, 0.183, 0.0303, 0.3413, -0.0113, 0.3493, -0.1187, 0.0051, 0.09, -0.0101, 0.3117},
            ["rates"] = {0.1798, 0.1131, 0.0006, 0.3849, 0.0164, 0.2194, 0.0516, 0.0565, 0.3946, 0.0015, 0.245, 0.0398, 0.4466},
            ["temperature"] = 0.8,
        }},
        ["openings"] = {
            [""] = {
                ["d2d4"] = 476,
                ["e2e4"] = 423,
                ["c2c4"] = 113,
                ["g1f3"] = 63,
                ["e2e3"] = 2,
                ["d2d3"] = 1,
                ["g2g3"] = 1,
            },
            ["d2d4"] = {
                ["g8f6"] = 278,
                ["d7d5"] = 67,
                ["d7d6"] = 2,
                ["g7g6"] = 2,
                ["c7c6"] = 1,
                ["e7e6"] = 1,
            },
            ["e2e4"] = {
                ["c7c5"] = 272,
                ["e7e5"] = 23,
                ["c7c6"] = 11,
                ["g7g6"] = 5,
                ["d7d6"] = 1,
                ["e7e6"] = 1,
            },
            ["d2d4 g8f6"] = {
                ["c2c4"] = 246,
                ["g1f3"] = 36,
                ["c1g5"] = 13,
            },
            ["e2e4 c7c5 g1f3"] = {
                ["d7d6"] = 179,
                ["e7e6"] = 43,
                ["b8c6"] = 20,
                ["a7a6"] = 1,
            },
            ["d2d4 g8f6 c2c4"] = {
                ["g7g6"] = 167,
                ["e7e6"] = 43,
                ["c7c5"] = 10,
            },
            ["d2d4 g8f6 c2c4 e7e6"] = {
                ["g1f3"] = 103,
                ["b1c3"] = 83,
                ["g2g3"] = 11,
            },
            ["e2e4 e7e5"] = {
                ["g1f3"] = 167,
                ["f1c4"] = 4,
                ["b1c3"] = 1,
                ["f2f4"] = 1,
            },
            ["e2e4 c7c5 g1f3 d7d6 d2d4"] = {
                ["c5d4"] = 157,
            },
            ["e2e4 c7c5 g1f3 d7d6 d2d4 c5d4 f3d4"] = {
                ["g8f6"] = 154,
            },
            ["e2e4 c7c5 g1f3 d7d6 d2d4 c5d4 f3d4 g8f6 b1c3"] = {
                ["a7a6"] = 141,
                ["b8c6"] = 5,
                ["e7e6"] = 4,
                ["g7g6"] = 4,
            },
            ["e2e4 c7c5"] = {
                ["g1f3"] = 129,
                ["b1c3"] = 9,
                ["c2c3"] = 1,
            },
            ["d2d4 d7d5"] = {
                ["c2c4"] = 121,
                ["g1f3"] = 15,
                ["c1f4"] = 2,
            },
            ["d2d4 g8f6 c2c4 g7g6 b1c3"] = {
                ["f8g7"] = 69,
                ["d7d5"] = 62,
            },
            ["e2e4 e7e5 g1f3 b8c6"] = {
                ["f1b5"] = 84,
                ["d2d4"] = 29,
                ["f1c4"] = 17,
            },
            ["g1f3"] = {
                ["g8f6"] = 57,
                ["d7d5"] = 33,
                ["c7c5"] = 9,
                ["g7g6"] = 6,
            },
            ["d2d4 g8f6 c2c4 e7e6 b1c3 f8b4"] = {
                ["d1c2"] = 41,
                ["e2e3"] = 18,
                ["g1f3"] = 11,
                ["a2a3"] = 1,
                ["f2f3"] = 1,
            },
            ["d2d4 g8f6 c2c4 g7g6 b1c3 f8g7 e2e4"] = {
                ["d7d6"] = 68,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1b5 a7a6"] = {
                ["b5a4"] = 64,
                ["b5c6"] = 2,
            },
            ["d2d4 g8f6 c2c4 e7e6 g1f3 b7b6"] = {
                ["a2a3"] = 22,
                ["b1c3"] = 22,
                ["g2g3"] = 16,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1b5 a7a6 b5a4 g8f6"] = {
                ["e1g1"] = 59,
                ["d2d3"] = 1,
            },
            ["d2d4 d7d5 c2c4"] = {
                ["e7e6"] = 23,
                ["c7c6"] = 21,
                ["d5c4"] = 12,
            },
            ["d2d4 d7d5 c2c4 c7c6"] = {
                ["g1f3"] = 36,
                ["b1c3"] = 18,
            },
            ["e2e4 c7c5 g1f3 d7d6"] = {
                ["d2d4"] = 32,
                ["f1b5"] = 11,
                ["c2c3"] = 10,
            },
            ["c2c4"] = {
                ["g7g6"] = 25,
                ["g8f6"] = 11,
                ["c7c5"] = 4,
                ["e7e5"] = 4,
                ["e7e6"] = 3,
                ["c7c6"] = 2,
                ["b7b6"] = 1,
            },
            ["d2d4 g8f6 g1f3"] = {
                ["g7g6"] = 35,
                ["e7e6"] = 7,
                ["d7d5"] = 6,
                ["c7c5"] = 1,
                ["c7c6"] = 1,
            },
            ["e2e4 e7e6"] = {
                ["d2d4"] = 44,
                ["d2d3"] = 4,
                ["d1e2"] = 2,
            },
            ["g1f3 g8f6 c2c4"] = {
                ["g7g6"] = 28,
                ["c7c5"] = 13,
                ["b7b6"] = 5,
                ["e7e6"] = 2,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1b5 a7a6 b5a4 g8f6 e1g1 f8e7"] = {
                ["f1e1"] = 42,
                ["a4c6"] = 3,
            },
            ["e2e4 e7e6 d2d4 d7d5"] = {
                ["b1c3"] = 24,
                ["b1d2"] = 15,
                ["e4d5"] = 4,
                ["e4e5"] = 1,
            },
            ["e2e4 c7c5 g1f3 b8c6"] = {
                ["f1b5"] = 20,
                ["d2d4"] = 14,
                ["b1c3"] = 8,
            },
            ["d2d4 d7d5 c2c4 e7e6"] = {
                ["b1c3"] = 35,
                ["g1f3"] = 6,
            },
            ["e2e4 c7c5 g1f3 d7d6 d2d4 c5d4 f3d4 g8f6 b1c3 a7a6 c1e3"] = {
                ["e7e6"] = 14,
                ["e7e5"] = 13,
                ["f6g4"] = 13,
            },
            ["e2e4 c7c5 g1f3 e7e6 d2d4"] = {
                ["c5d4"] = 38,
            },
            ["e2e4 c7c5 g1f3 e7e6 d2d4 c5d4 f3d4"] = {
                ["g8f6"] = 20,
                ["b8c6"] = 12,
                ["a7a6"] = 6,
            },
            ["g1f3 g8f6"] = {
                ["c2c4"] = 31,
                ["d2d4"] = 2,
                ["g2g3"] = 1,
            },
            ["c2c4 g8f6"] = {
                ["b1c3"] = 26,
                ["g1f3"] = 6,
                ["d2d4"] = 1,
            },
            ["d2d4 d7d5 c2c4 c7c6 g1f3 g8f6"] = {
                ["b1c3"] = 27,
                ["e2e3"] = 3,
                ["c4d5"] = 1,
                ["d1b3"] = 1,
                ["d1c2"] = 1,
            },
            ["e2e4 c7c5 g1f3 e7e6"] = {
                ["d2d4"] = 22,
                ["b2b3"] = 6,
                ["c2c3"] = 2,
                ["g2g3"] = 2,
            },
            ["e2e4 e7e5 g1f3 g8f6"] = {
                ["f3e5"] = 25,
                ["d2d4"] = 7,
            },
            ["g1f3 d7d5 d2d4"] = {
                ["g8f6"] = 31,
                ["e7e6"] = 1,
            },
            ["d2d4 g8f6 c2c4 g7g6"] = {
                ["b1c3"] = 21,
                ["g2g3"] = 8,
                ["g1f3"] = 2,
            },
            ["g1f3 d7d5 d2d4 g8f6 c2c4"] = {
                ["e7e6"] = 21,
                ["c7c6"] = 10,
            },
            ["e2e4 c7c5 g1f3 d7d6 d2d4 c5d4"] = {
                ["f3d4"] = 30,
            },
            ["e2e4 c7c5 g1f3 d7d6 d2d4 c5d4 f3d4 g8f6"] = {
                ["b1c3"] = 30,
            },
            ["e2e4 e7e5 g1f3 b8c6 d2d4 e5d4"] = {
                ["f3d4"] = 29,
            },
            ["e2e4 c7c5 g1f3 d7d6 d2d4 c5d4 f3d4 g8f6 b1c3 a7a6 f1e2"] = {
                ["e7e6"] = 22,
                ["e7e5"] = 6,
            },
            ["e2e4 c7c6"] = {
                ["d2d4"] = 28,
            },
            ["e2e4 c7c6 d2d4 d7d5"] = {
                ["b1d2"] = 15,
                ["e4e5"] = 9,
                ["b1c3"] = 3,
                ["e4d5"] = 1,
            },
            ["d2d4 g8f6 c2c4 g7g6 b1c3 d7d5 c4d5"] = {
                ["f6d5"] = 27,
            },
            ["d2d4 g8f6 c2c4 g7g6 b1c3 d7d5 g1f3"] = {
                ["f8g7"] = 27,
            },
            ["d2d4 g8f6 c2c4 g7g6 b1c3 f8g7 e2e4 d7d6 f2f3"] = {
                ["e8g8"] = 27,
            },
            ["d2d4 g8f6 c2c4 g7g6 b1c3 d7d5 c4d5 f6d5 e2e4"] = {
                ["d5c3"] = 26,
            },
            ["d2d4 g8f6 c2c4 g7g6 b1c3 d7d5 c4d5 f6d5 e2e4 d5c3 b2c3"] = {
                ["f8g7"] = 26,
            },
            ["e2e4 c7c5 g1f3 d7d6 d2d4 c5d4 f3d4 g8f6 b1c3 a7a6"] = {
                ["c1e3"] = 9,
                ["f1e2"] = 9,
                ["f1c4"] = 3,
                ["g2g3"] = 2,
                ["c1g5"] = 1,
                ["f2f4"] = 1,
            },
            ["e2e4 e7e5 g1f3 g8f6 f3e5 d7d6"] = {
                ["e5f3"] = 25,
            },
            ["e2e4 e7e5 g1f3 g8f6 f3e5 d7d6 e5f3 f6e4"] = {
                ["d2d4"] = 23,
                ["d2d3"] = 2,
            },
            ["c2c4 e7e6"] = {
                ["b1c3"] = 13,
                ["g2g3"] = 5,
                ["g1f3"] = 4,
                ["d2d4"] = 2,
            },
            ["d2d4 g8f6 c2c4 e7e6 g1f3 d7d5"] = {
                ["b1c3"] = 23,
            },
            ["e2e4 c7c5 g1f3 e7e6 d2d4 c5d4"] = {
                ["f3d4"] = 22,
            },
            ["e2e4 e7e5 g1f3 g8f6 f3e5 d7d6 e5f3 f6e4 d2d4 d6d5"] = {
                ["f1d3"] = 22,
            },
            ["c2c4 e7e5"] = {
                ["b1c3"] = 13,
                ["g2g3"] = 8,
            },
            ["d2d4 g8f6 c2c4 e7e6 b1c3"] = {
                ["f8b4"] = 19,
                ["c7c5"] = 2,
            },
            ["d2d4 g8f6 c2c4 e7e6 b1c3 f8b4 d1c2 e8g8"] = {
                ["a2a3"] = 21,
            },
            ["d2d4 g8f6 c2c4 e7e6 b1c3 f8b4 d1c2 e8g8 a2a3 b4c3"] = {
                ["c2c3"] = 21,
            },
            ["c2c4 c7c5"] = {
                ["g1f3"] = 19,
                ["b1c3"] = 1,
            },
            ["d2d4 g8f6 c2c4 e7e6 g1f3"] = {
                ["d7d5"] = 14,
                ["b7b6"] = 5,
                ["c7c5"] = 1,
            },
            ["d2d4 g8f6 c2c4 g7g6 b1c3 f8g7 e2e4 d7d6 f2f3 e8g8 c1e3"] = {
                ["e7e5"] = 12,
                ["b8c6"] = 4,
                ["c7c6"] = 3,
                ["a7a6"] = 1,
            },
            ["e2e4 c7c5 g1f3 e7e6 d2d4 c5d4 f3d4 g8f6 b1c3"] = {
                ["d7d6"] = 15,
                ["b8c6"] = 5,
            },
            ["g1f3 g8f6 c2c4 g7g6 b1c3"] = {
                ["f8g7"] = 17,
                ["d7d5"] = 3,
            },
            ["d2d4 g8f6 c2c4 g7g6 b1c3 f8g7 e2e4 d7d6 f1e2"] = {
                ["e8g8"] = 19,
            },
            ["e2e4 c7c5 g1f3 d7d6 d2d4 c5d4 f3d4 g8f6 b1c3 a7a6 c1g5"] = {
                ["e7e6"] = 18,
                ["b8c6"] = 1,
            },
            ["e2e4 c7c5 g1f3 d7d6 d2d4 c5d4 f3d4 g8f6 b1c3 a7a6 f1c4"] = {
                ["e7e6"] = 19,
            },
            ["g1f3 d7d5 d2d4 g8f6 c2c4 e7e6 b1c3"] = {
                ["f8e7"] = 10,
                ["c7c6"] = 8,
                ["d5c4"] = 1,
            },
            ["d2d4 d7d5 c2c4 d5c4"] = {
                ["e2e4"] = 11,
                ["e2e3"] = 4,
                ["g1f3"] = 2,
                ["b1c3"] = 1,
            },
            ["d2d4 d7d5 c2c4 e7e6 b1c3 g8f6"] = {
                ["c4d5"] = 16,
                ["c1g5"] = 1,
                ["g1f3"] = 1,
            },
            ["e2e4 e7e5 g1f3"] = {
                ["b8c6"] = 15,
                ["g8f6"] = 3,
            },
            ["d2d4 g8f6 c2c4 e7e6 b1c3 f8b4 d1c2 d7d5"] = {
                ["c4d5"] = 13,
                ["a2a3"] = 4,
            },
            ["d2d4 g8f6 c2c4 e7e6 g1f3 b7b6 a2a3 c8b7"] = {
                ["b1c3"] = 17,
            },
            ["d2d4 g8f6 c2c4 g7g6 b1c3 d7d5 g1f3 f8g7 d1b3"] = {
                ["d5c4"] = 17,
            },
            ["d2d4 g8f6 c2c4 g7g6 b1c3 d7d5 g1f3 f8g7 d1b3 d5c4 b3c4"] = {
                ["e8g8"] = 17,
            },
            ["d2d4 g8f6 c2c4 g7g6 g1f3"] = {
                ["f8g7"] = 17,
            },
            ["d2d4 g8f6 c2c4 g7g6 g1f3 f8g7 g2g3"] = {
                ["d7d5"] = 6,
                ["e8g8"] = 6,
                ["c7c5"] = 3,
                ["c7c6"] = 2,
            },
            ["d2d4 g8f6 g1f3 g7g6"] = {
                ["c2c4"] = 6,
                ["c1g5"] = 5,
                ["g2g3"] = 4,
                ["c1f4"] = 2,
            },
            ["d2d4 d7d5 c2c4 c7c6 b1c3 g8f6"] = {
                ["e2e3"] = 11,
                ["g1f3"] = 4,
                ["c4d5"] = 1,
            },
            ["d2d4 g8f6 c2c4 e7e6 g1f3 b7b6 a2a3 c8b7 b1c3 d7d5"] = {
                ["c4d5"] = 16,
            },
            ["d2d4 g8f6 c2c4 e7e6 g1f3 d7d5 b1c3 f8e7"] = {
                ["c1g5"] = 14,
                ["c1f4"] = 2,
            },
            ["d2d4 g8f6 c2c4 g7g6 b1c3 f8g7 e2e4 d7d6 g1f3"] = {
                ["e8g8"] = 16,
            },
            ["d2d4 g8f6 c2c4 g7g6 b1c3 f8g7 e2e4 d7d6 g1f3 e8g8 f1e2"] = {
                ["e7e5"] = 16,
            },
            ["d2d4 g8f6 c2c4 g7g6 g2g3"] = {
                ["f8g7"] = 10,
                ["c7c6"] = 3,
                ["c7c5"] = 2,
                ["d7d5"] = 1,
            },
            ["e2e4 c7c5 g1f3 d7d6 f1b5"] = {
                ["c8d7"] = 10,
                ["b8d7"] = 5,
                ["b8c6"] = 1,
            },
            ["d2d4 d7d5 c2c4 e7e6 b1c3"] = {
                ["f8e7"] = 9,
                ["c7c5"] = 4,
                ["c7c6"] = 2,
            },
            ["d2d4 d7d5 c2c4 e7e6 b1c3 g8f6 c4d5 e6d5"] = {
                ["c1g5"] = 15,
            },
            ["d2d4 e7e6"] = {
                ["g2g3"] = 7,
                ["g1f3"] = 4,
                ["c2c4"] = 2,
                ["e2e4"] = 2,
            },
            ["d2d4 g8f6 c2c4 e7e6 g1f3 f8b4"] = {
                ["c1d2"] = 10,
                ["b1d2"] = 5,
            },
            ["e2e4 c7c6 d2d4 d7d5 b1d2 d5e4"] = {
                ["d2e4"] = 15,
            },
            ["g1f3 g8f6 c2c4 g7g6 b1c3 f8g7 e2e4"] = {
                ["d7d6"] = 15,
            },
            ["g1f3 g8f6 c2c4 g7g6 b1c3 f8g7 e2e4 d7d6 d2d4"] = {
                ["e8g8"] = 15,
            },
            ["d2d4 d7d5 c2c4 c7c6 g1f3 g8f6 b1c3 d5c4"] = {
                ["a2a4"] = 12,
                ["e2e4"] = 2,
            },
            ["e2e4 c7c5 b1c3"] = {
                ["b8c6"] = 5,
                ["d7d6"] = 5,
                ["e7e6"] = 4,
            },
            ["e2e4 c7c5 g1f3 b8c6 d2d4 c5d4"] = {
                ["f3d4"] = 14,
            },
            ["e2e4 c7c5 g1f3 d7d6 d2d4 c5d4 f3d4 g8f6 b1c3 a7a6 f2f4"] = {
                ["e7e6"] = 9,
                ["d8c7"] = 5,
            },
            ["e2e4 e7e5 g1f3 b8c6 d2d4 e5d4 f3d4 g8f6"] = {
                ["d4c6"] = 14,
            },
            ["e2e4 e7e5 g1f3 b8c6 d2d4 e5d4 f3d4 g8f6 d4c6 b7c6"] = {
                ["e4e5"] = 14,
            },
            ["e2e4 e7e6 d2d4 d7d5 b1c3 g8f6"] = {
                ["e4e5"] = 10,
                ["c1g5"] = 4,
            },
            ["g1f3 d7d5"] = {
                ["c2c4"] = 8,
                ["d2d4"] = 4,
                ["g2g3"] = 2,
            },
            ["g1f3 g8f6 c2c4 e7e6"] = {
                ["b1c3"] = 12,
                ["g2g3"] = 2,
            },
            ["g1f3 g8f6 c2c4 g7g6 b1c3 f8g7 e2e4 d7d6 d2d4 e8g8 f1e2"] = {
                ["e7e5"] = 12,
                ["b8c6"] = 1,
                ["b8d7"] = 1,
            },
            ["d2d4 d7d5 c2c4 c7c6 g1f3"] = {
                ["g8f6"] = 13,
            },
            ["d2d4 d7d5 c2c4 e7e6 b1c3 f8e7"] = {
                ["c4d5"] = 7,
                ["c1f4"] = 3,
                ["g1f3"] = 3,
            },
            ["d2d4 d7d5 g1f3 g8f6"] = {
                ["c2c4"] = 13,
            },
            ["e2e4 d7d6"] = {
                ["d2d4"] = 13,
            },
            ["e2e4 e7e5 g1f3 b8c6 d2d4 e5d4 f3d4 f8c5"] = {
                ["c1e3"] = 8,
                ["d4c6"] = 5,
            },
            ["d2d4 d7d5 c2c4 e7e6 b1c3 g8f6 c4d5 e6d5 c1g5 f8e7"] = {
                ["e2e3"] = 12,
            },
            ["d2d4 g8f6 c2c4 e7e6 g1f3 d7d5 b1c3"] = {
                ["f8e7"] = 6,
                ["c7c6"] = 3,
                ["d5c4"] = 2,
                ["b8d7"] = 1,
            },
            ["d2d4 g8f6 c2c4 g7g6 b1c3 f8g7"] = {
                ["e2e4"] = 12,
            },
            ["d2d4 g8f6 c2c4 g7g6 b1c3 f8g7 e2e4 d7d6"] = {
                ["f2f3"] = 5,
                ["g1f3"] = 4,
                ["f1e2"] = 2,
                ["h2h3"] = 1,
            },
            ["d2d4 g8f6 g1f3 g7g6 c2c4"] = {
                ["f8g7"] = 12,
            },
            ["e2e4 d7d6 d2d4 g8f6"] = {
                ["f2f3"] = 7,
                ["b1c3"] = 5,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1c4 f8c5"] = {
                ["c2c3"] = 9,
                ["b2b4"] = 3,
            },
            ["c2c4 g7g6 b1c3"] = {
                ["f8g7"] = 11,
            },
            ["d2d4 d7d5 c2c4 c7c6 g1f3 g8f6 b1c3 d5c4 a2a4 c8f5"] = {
                ["e2e3"] = 7,
                ["f3e5"] = 3,
                ["f3h4"] = 1,
            },
            ["d2d4 d7d5 c2c4 d5c4 g1f3"] = {
                ["e7e6"] = 9,
                ["a7a6"] = 1,
                ["g8f6"] = 1,
            },
            ["d2d4 d7d5 g1f3"] = {
                ["g8f6"] = 7,
                ["c7c5"] = 4,
            },
            ["d2d4 g8f6 c2c4 e7e6 g1f3 b7b6 b1c3 c8b7"] = {
                ["a2a3"] = 11,
            },
            ["d2d4 g8f6 c2c4 e7e6 g1f3 b7b6 b1c3 c8b7 a2a3 d7d5"] = {
                ["c4d5"] = 11,
            },
            ["d2d4 g8f6 c2c4 e7e6 g1f3 b7b6 b1c3 f8b4"] = {
                ["c1g5"] = 7,
                ["e2e3"] = 2,
                ["d1b3"] = 1,
                ["d1c2"] = 1,
            },
            ["d2d4 g8f6 c2c4 e7e6 g1f3 b7b6 g2g3 c8a6"] = {
                ["b2b3"] = 10,
                ["b1d2"] = 1,
            },
            ["e2e4 c7c5 g1f3 b8c6 d2d4"] = {
                ["c5d4"] = 11,
            },
            ["e2e4 c7c5 g1f3 b8c6 d2d4 c5d4 f3d4"] = {
                ["g8f6"] = 7,
                ["e7e6"] = 3,
                ["e7e5"] = 1,
            },
            ["e2e4 c7c5 g1f3 b8c6 f1b5 g7g6"] = {
                ["b5c6"] = 9,
                ["e1g1"] = 2,
            },
            ["e2e4 c7c5 g1f3 d7d6 d2d4 c5d4 f3d4 g8f6 b1c3 a7a6 f2f3"] = {
                ["e7e6"] = 8,
                ["d8b6"] = 2,
                ["e7e5"] = 1,
            },
            ["e2e4 e7e6 d2d4 d7d5 b1d2 c7c5"] = {
                ["g1f3"] = 9,
                ["e4d5"] = 2,
            },
            ["c2c4 c7c5 g1f3 g8f6"] = {
                ["b1c3"] = 5,
                ["d2d4"] = 4,
                ["g2g3"] = 1,
            },
            ["c2c4 g7g6 e2e4"] = {
                ["f8g7"] = 10,
            },
            ["c2c4 g7g6 e2e4 f8g7 d2d4"] = {
                ["d7d6"] = 10,
            },
            ["c2c4 g7g6 e2e4 f8g7 d2d4 d7d6 b1c3"] = {
                ["g8f6"] = 10,
            },
            ["d2d4 d7d5 c2c4 c7c6 g1f3 g8f6 b1c3 e7e6"] = {
                ["c1g5"] = 6,
                ["e2e3"] = 3,
                ["c4d5"] = 1,
            },
            ["d2d4 d7d6"] = {
                ["e2e4"] = 5,
                ["g1f3"] = 4,
                ["c2c4"] = 1,
            },
            ["d2d4 f7f5"] = {
                ["g2g3"] = 5,
                ["c1g5"] = 4,
                ["b1c3"] = 1,
            },
            ["d2d4 g8f6 c2c4 e7e6 g1f3 d7d5 b1c3 f8e7 c1g5 h7h6"] = {
                ["g5h4"] = 6,
                ["g5f6"] = 4,
            },
            ["d2d4 g8f6 c2c4 g7g6 b1c3 f8g7 e2e4 d7d6 f1e2 e8g8 g1f3"] = {
                ["e7e5"] = 10,
            },
            ["d2d4 g8f6 c2c4 g7g6 g2g3 f8g7 f1g2"] = {
                ["d7d5"] = 5,
                ["e8g8"] = 4,
                ["c7c5"] = 1,
            },
            ["d2d4 g8f6 g1f3 g7g6 g2g3"] = {
                ["f8g7"] = 9,
                ["c7c5"] = 1,
            },
        },
    },
    ["karpov"] = {
        ["name"] = "Anatoly Karpov",
        ["games"] = 3528,
        ["phases"] = {{
            ["weights"] = {0.9043, 0.0826, 0.6777, 0.5609, 0.885, 0.3496, -0.4116, 0.558, -0.2748, 0.4804, 0.2816, -0.1323, -0.2673},
            ["rates"] = {0.1347, 0.0117, 0.0595, 0.6034, 0.3166, 0.4388, 0.051, 0.0732, 0.2703, 0.0349, 0.062, 0.1912, 0.1301},
            ["temperature"] = 0.8,
        }, {
            ["weights"] = {1.1621, 0.0613, 0.1699, 0.1617, 0.3451, 0.2611, -0.2331, 0.8102, -0.2707, 0.0443, -0.0342, -0.1542, -0.1625},
            ["rates"] = {0.2444, 0.0319, 0.0123, 0.3793, 0.0548, 0.2182, 0.1718, 0.1043, 0.3531, 0.0058, 0.0703, 0.0362, 0.2652},
            ["temperature"] = 0.8,
        }, {
            ["weights"] = {0.7915, 0.2877, -0.0001, 0.2905, 0.0385, 0.3004, -0.0349, 0.4394, -0.0398, -0.0041, 0.1404, -0.0356, 0.1465},
            ["rates"] = {0.1588, 0.1, 0.0002, 0.3888, 0.0189, 0.1944, 0.051, 0.0501, 0.4016, 0.0015, 0.2617, 0.0301, 0.4223},
            ["temperature"] = 0.8,
        }},
        ["openings"] = {
            [""] = {
                ["d2d4"] = 1004,
                ["e2e4"] = 402,
                ["c2c4"] = 154,
                ["g1f3"] = 150,
            },
            ["d2d4 g8f6"] = {
                ["c2c4"] = 595,
                ["g1f3"] = 61,
            },
            ["e2e4"] = {
                ["c7c6"] = 261,
                ["e7e5"] = 261,
                ["c7c5"] = 74,
                ["d7d5"] = 14,
                ["e7e6"] = 14,
                ["g8f6"] = 1,
            },
            ["d2d4"] = {
                ["g8f6"] = 514,
                ["d7d5"] = 45,
                ["e7e6"] = 2,
            },
            ["d2d4 g8f6 c2c4"] = {
                ["e7e6"] = 426,
                ["c7c6"] = 1,
                ["g7g6"] = 1,
            },
            ["d2d4 g8f6 c2c4 e7e6"] = {
                ["g1f3"] = 243,
                ["b1c3"] = 98,
                ["g2g3"] = 5,
            },
            ["d2d4 d7d5"] = {
                ["c2c4"] = 273,
                ["g1f3"] = 4,
                ["b1c3"] = 1,
                ["f2f3"] = 1,
            },
            ["e2e4 e7e5 g1f3"] = {
                ["b8c6"] = 175,
                ["g8f6"] = 70,
            },
            ["e2e4 c7c6 d2d4"] = {
                ["d7d5"] = 228,
            },
            ["d2d4 g8f6 c2c4 e7e6 g1f3"] = {
                ["b7b6"] = 166,
                ["d7d5"] = 55,
                ["f8b4"] = 4,
                ["c7c5"] = 1,
            },
            ["d2d4 g8f6 c2c4 g7g6"] = {
                ["b1c3"] = 113,
                ["g2g3"] = 41,
                ["g1f3"] = 37,
            },
            ["e2e4 c7c5"] = {
                ["g1f3"] = 151,
                ["b1c3"] = 8,
                ["c2c3"] = 3,
                ["g1e2"] = 1,
                ["g2g3"] = 1,
            },
            ["d2d4 g8f6 c2c4 e7e6 b1c3"] = {
                ["f8b4"] = 145,
                ["d7d5"] = 7,
            },
            ["d2d4 d7d5 c2c4 c7c6"] = {
                ["g1f3"] = 104,
                ["b1c3"] = 44,
                ["e2e3"] = 1,
            },
            ["c2c4"] = {
                ["g8f6"] = 73,
                ["e7e5"] = 35,
                ["c7c5"] = 22,
                ["e7e6"] = 18,
            },
            ["g1f3"] = {
                ["g8f6"] = 128,
                ["c7c5"] = 6,
                ["d7d5"] = 6,
                ["b7b6"] = 1,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1b5"] = {
                ["a7a6"] = 125,
                ["g8f6"] = 8,
            },
            ["d2d4 g8f6 c2c4 e7e6 g1f3 b7b6"] = {
                ["g2g3"] = 107,
                ["a2a3"] = 10,
                ["b1c3"] = 4,
                ["e2e3"] = 3,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1b5 a7a6 b5a4"] = {
                ["g8f6"] = 118,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1b5 a7a6 b5a4 g8f6 e1g1"] = {
                ["f8e7"] = 103,
                ["f6e4"] = 3,
                ["b7b5"] = 2,
                ["f8c5"] = 1,
            },
            ["e2e4 e7e5"] = {
                ["g1f3"] = 103,
            },
            ["d2d4 d7d5 c2c4 c7c6 g1f3 g8f6"] = {
                ["e2e3"] = 69,
                ["b1c3"] = 31,
                ["d1c2"] = 1,
            },
            ["d2d4 g8f6 c2c4 e7e6 g1f3 b7b6 g2g3"] = {
                ["c8a6"] = 74,
                ["c8b7"] = 26,
                ["f8b4"] = 1,
            },
            ["g1f3 g8f6 c2c4"] = {
                ["e7e6"] = 49,
                ["b7b6"] = 40,
                ["c7c5"] = 8,
                ["c7c6"] = 3,
                ["g7g6"] = 1,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1b5 a7a6 b5a4 g8f6 e1g1 f8e7 f1e1"] = {
                ["b7b5"] = 95,
            },
            ["d2d4 g8f6 c2c4 e7e6 b1c3 f8b4"] = {
                ["d1c2"] = 78,
                ["g1f3"] = 6,
                ["e2e3"] = 5,
            },
            ["e2e4 e7e5 g1f3 b8c6"] = {
                ["f1b5"] = 82,
                ["f1c4"] = 5,
                ["d2d4"] = 2,
            },
            ["g1f3 g8f6"] = {
                ["c2c4"] = 79,
                ["d2d4"] = 2,
                ["g2g3"] = 1,
            },
            ["e2e4 c7c5 g1f3 d7d6"] = {
                ["d2d4"] = 73,
                ["f1b5"] = 2,
                ["b1c3"] = 1,
            },
            ["d2d4 g8f6 c2c4 e7e6 g1f3 b7b6 g2g3 c8a6"] = {
                ["b2b3"] = 60,
                ["d1a4"] = 6,
                ["b1d2"] = 3,
                ["d1b3"] = 3,
            },
            ["d2d4 g8f6 g1f3"] = {
                ["e7e6"] = 70,
                ["c7c5"] = 2,
            },
            ["d2d4 g8f6 c2c4 e7e6 g1f3 d7d5"] = {
                ["b1c3"] = 56,
                ["g2g3"] = 9,
                ["e2e3"] = 4,
                ["c1g5"] = 2,
            },
            ["d2d4 d7d5 c2c4 e7e6"] = {
                ["b1c3"] = 42,
                ["g1f3"] = 27,
            },
            ["e2e4 c7c5 g1f3 d7d6 d2d4 c5d4"] = {
                ["f3d4"] = 66,
                ["d1d4"] = 3,
            },
            ["e2e4 c7c6 d2d4 d7d5 b1c3"] = {
                ["d5e4"] = 69,
            },
            ["e2e4 c7c6 d2d4 d7d5 b1c3 d5e4 c3e4"] = {
                ["b8d7"] = 52,
                ["c8f5"] = 17,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1b5 a7a6"] = {
                ["b5a4"] = 65,
                ["b5c6"] = 3,
            },
            ["e2e4 c7c6 d2d4 d7d5 e4e5"] = {
                ["c8f5"] = 65,
                ["c6c5"] = 2,
            },
            ["e2e4 c7c5 g1f3 d7d6 d2d4 c5d4 f3d4 g8f6"] = {
                ["b1c3"] = 66,
            },
            ["e2e4 c7c5 g1f3"] = {
                ["e7e6"] = 48,
                ["b8c6"] = 9,
                ["d7d6"] = 8,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1b5 a7a6 b5a4 g8f6"] = {
                ["e1g1"] = 59,
                ["d1e2"] = 2,
            },
            ["d2d4 g8f6 c2c4 g7g6 b1c3 f8g7"] = {
                ["e2e4"] = 58,
            },
            ["e2e4 c7c6 d2d4 d7d5 b1d2"] = {
                ["d5e4"] = 56,
                ["b8d7"] = 1,
            },
            ["e2e4 e7e5 g1f3 g8f6 f3e5"] = {
                ["d7d6"] = 57,
            },
            ["e2e4 e7e5 g1f3 g8f6 f3e5 d7d6 e5f3"] = {
                ["f6e4"] = 57,
            },
            ["d2d4 g8f6 c2c4 g7g6 b1c3 f8g7 e2e4 d7d6"] = {
                ["f2f3"] = 23,
                ["g1f3"] = 16,
                ["h2h3"] = 16,
                ["f1e2"] = 1,
            },
            ["e2e4 c7c6 d2d4 d7d5 b1d2 d5e4 d2e4"] = {
                ["b8d7"] = 52,
                ["c8f5"] = 4,
            },
            ["d2d4 g8f6 c2c4 g7g6 b1c3 d7d5"] = {
                ["c4d5"] = 33,
                ["g1f3"] = 16,
                ["c1f4"] = 4,
                ["e2e3"] = 1,
            },
            ["c2c4 g8f6 b1c3"] = {
                ["e7e5"] = 31,
                ["e7e6"] = 22,
            },
            ["d2d4 g8f6 c2c4 e7e6 b1c3 f8b4 d1c2"] = {
                ["e8g8"] = 46,
                ["d7d5"] = 4,
                ["c7c5"] = 3,
            },
            ["d2d4 g8f6 c2c4 e7e6 b1c3 f8b4 e2e3"] = {
                ["c7c5"] = 33,
                ["e8g8"] = 19,
                ["d7d5"] = 1,
            },
            ["c2c4 g8f6"] = {
                ["b1c3"] = 34,
                ["g1f3"] = 9,
                ["d2d4"] = 7,
                ["g2g3"] = 1,
            },
            ["d2d4 d7d5 c2c4 d5c4"] = {
                ["e2e4"] = 34,
                ["g1f3"] = 13,
                ["b1c3"] = 1,
                ["e2e3"] = 1,
            },
            ["d2d4 g8f6 c2c4 e7e6 g1f3 b7b6 g2g3 c8a6 b2b3"] = {
                ["f8b4"] = 36,
                ["b6b5"] = 6,
                ["a6b7"] = 5,
                ["d7d5"] = 1,
            },
            ["d2d4 g8f6 c2c4 e7e6 g2g3"] = {
                ["d7d5"] = 45,
                ["f8b4"] = 2,
                ["c7c5"] = 1,
            },
            ["d2d4 g8f6 c2c4 e7e6 g1f3 d7d5 b1c3"] = {
                ["f8e7"] = 42,
                ["d5c4"] = 2,
                ["b8d7"] = 1,
            },
            ["e2e4 e7e6"] = {
                ["d2d4"] = 42,
            },
            ["e2e4 e7e6 d2d4 d7d5"] = {
                ["b1d2"] = 25,
                ["b1c3"] = 14,
                ["e4d5"] = 3,
            },
            ["d2d4 d7d5 c2c4 c7c6 b1c3 g8f6"] = {
                ["e2e3"] = 35,
                ["g1f3"] = 5,
            },
            ["d2d4 g8f6 c2c4 e7e6 b1c3 f8b4 d1c2 e8g8"] = {
                ["a2a3"] = 35,
                ["e2e4"] = 4,
            },
            ["g1f3 d7d5"] = {
                ["d2d4"] = 33,
                ["c2c4"] = 4,
                ["g2g3"] = 2,
            },
            ["d2d4 g8f6 c2c4 e7e6 g1f3 b7b6 a2a3"] = {
                ["c8b7"] = 35,
                ["c8a6"] = 2,
                ["d7d5"] = 1,
            },
            ["d2d4 g8f6 c2c4 e7e6 g1f3 b7b6 g2g3 c8a6 b2b3 f8b4"] = {
                ["c1d2"] = 38,
            },
            ["e2e4 e7e5 g1f3 g8f6 f3e5 d7d6 e5f3 f6e4 d2d4"] = {
                ["d6d5"] = 35,
                ["f8e7"] = 3,
            },
            ["d2d4 d7d5 c2c4"] = {
                ["e7e6"] = 23,
                ["d5c4"] = 12,
                ["c7c6"] = 2,
            },
            ["d2d4 g8f6 c2c4 e7e6 g2g3 d7d5 f1g2"] = {
                ["f8e7"] = 23,
                ["d5c4"] = 13,
                ["f8b4"] = 1,
            },
            ["d2d4 g8f6 c2c4 g7g6 g1f3 f8g7"] = {
                ["g2g3"] = 36,
                ["b1c3"] = 1,
            },
            ["e2e4 c7c5 g1f3 b8c6"] = {
                ["d2d4"] = 26,
                ["f1b5"] = 10,
                ["b1c3"] = 1,
            },
            ["e2e4 c7c5 g1f3 d7d6 d2d4 c5d4 f3d4 g8f6 b1c3 a7a6"] = {
                ["f1e2"] = 29,
                ["f2f4"] = 3,
                ["c1e3"] = 2,
                ["c1g5"] = 1,
                ["f2f3"] = 1,
                ["g2g3"] = 1,
            },
            ["e2e4 c7c5 g1f3 e7e6"] = {
                ["d2d4"] = 37,
            },
            ["e2e4 c7c5 g1f3 e7e6 d2d4 c5d4"] = {
                ["f3d4"] = 37,
            },
            ["e2e4 c7c6"] = {
                ["d2d4"] = 33,
                ["b1c3"] = 3,
                ["c2c4"] = 1,
            },
            ["d2d4 g8f6 c2c4 e7e6 g1f3 b7b6 g2g3 c8a6 b2b3 f8b4 c1d2"] = {
                ["b4e7"] = 35,
                ["b4d2"] = 1,
            },
            ["d2d4 g8f6 c2c4 e7e6 b1c3 f8b4 d1c2 e8g8 a2a3 b4c3"] = {
                ["c2c3"] = 35,
            },
            ["d2d4 g8f6 c2c4 e7e6 g1f3 b7b6 a2a3 c8b7 b1c3"] = {
                ["d7d5"] = 35,
            },
            ["e2e4 c7c5 g1f3 e7e6 d2d4"] = {
                ["c5d4"] = 35,
            },
            ["e2e4 c7c5 g1f3 e7e6 d2d4 c5d4 f3d4"] = {
                ["b8c6"] = 22,
                ["a7a6"] = 11,
                ["g8f6"] = 2,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1b5 a7a6 b5a4 g8f6 e1g1 f8e7"] = {
                ["f1e1"] = 34,
                ["a4c6"] = 1,
            },
            ["e2e4 e7e5 g1f3 g8f6 f3e5 d7d6 e5f3 f6e4 d2d4 d6d5 f1d3"] = {
                ["f8e7"] = 18,
                ["b8c6"] = 17,
            },
            ["g1f3 g8f6 c2c4 e7e6 b1c3"] = {
                ["d7d5"] = 21,
                ["f8b4"] = 13,
                ["b7b6"] = 1,
            },
            ["d2d4 g8f6 c2c4 e7e6 b1c3 f8b4 d1c2 e8g8 a2a3"] = {
                ["b4c3"] = 34,
            },
            ["d2d4 g8f6 c2c4 e7e6 b1c3 f8b4 d1c2 e8g8 a2a3 b4c3 c2c3"] = {
                ["b7b6"] = 31,
                ["d7d5"] = 2,
                ["d7d6"] = 1,
            },
            ["d2d4 g8f6 c2c4 c7c5"] = {
                ["d4d5"] = 28,
                ["g1f3"] = 5,
            },
            ["d2d4 g8f6 c2c4 g7g6 b1c3 d7d5 c4d5 f6d5"] = {
                ["e2e4"] = 30,
                ["c1d2"] = 3,
            },
            ["e2e4 c7c6 d2d4 d7d5"] = {
                ["b1d2"] = 28,
                ["e4e5"] = 3,
                ["b1c3"] = 1,
                ["e4d5"] = 1,
            },
            ["e2e4 c7c6 d2d4 d7d5 e4d5"] = {
                ["c6d5"] = 33,
            },
            ["g1f3 g8f6 c2c4 b7b6 g2g3"] = {
                ["c8b7"] = 26,
                ["c7c5"] = 5,
                ["e7e6"] = 2,
            },
            ["d2d4 g8f6 c2c4 e7e6 g1f3 f8b4"] = {
                ["c1d2"] = 25,
                ["b1d2"] = 6,
            },
            ["d2d4 g8f6 g1f3 g7g6"] = {
                ["g2g3"] = 19,
                ["c1f4"] = 5,
                ["c2c4"] = 5,
                ["c1g5"] = 2,
            },
            ["d2d4 g8f6 c2c4 g7g6 b1c3 d7d5 c4d5 f6d5 e2e4 d5c3"] = {
                ["b2c3"] = 30,
            },
            ["e2e4 c7c6 d2d4 d7d5 e4e5 c8f5 g1f3"] = {
                ["e7e6"] = 30,
            },
            ["g1f3 d7d5 d2d4 g8f6"] = {
                ["c2c4"] = 30,
            },
            ["c2c4 e7e5"] = {
                ["b1c3"] = 29,
            },
            ["c2c4 e7e5 b1c3"] = {
                ["g8f6"] = 20,
                ["b8c6"] = 6,
                ["d7d6"] = 2,
            },
            ["d2d4 g8f6 c2c4 g7g6 g2g3 f8g7"] = {
                ["f1g2"] = 28,
            },
            ["e2e4 c7c6 d2d4 d7d5 e4d5 c6d5 c2c4"] = {
                ["g8f6"] = 28,
            },
            ["e2e4 c7c6 d2d4 d7d5 e4d5 c6d5 c2c4 g8f6 b1c3"] = {
                ["e7e6"] = 28,
            },
            ["c2c4 g8f6 b1c3 e7e5 g1f3"] = {
                ["b8c6"] = 27,
            },
            ["d2d4 g8f6 c2c4 e7e6 g1f3 b7b6 g2g3 c8b7"] = {
                ["f1g2"] = 27,
            },
            ["e2e4 c7c6 d2d4 d7d5 b1d2 d5e4"] = {
                ["d2e4"] = 27,
            },
            ["e2e4 d7d6"] = {
                ["d2d4"] = 27,
            },
            ["g1f3 g8f6 c2c4 g7g6"] = {
                ["g2g3"] = 19,
                ["b1c3"] = 8,
            },
            ["d2d4 d7d5 c2c4 c7c6 b1c3 g8f6 e2e3 e7e6"] = {
                ["g1f3"] = 24,
                ["b2b3"] = 1,
                ["f1d3"] = 1,
            },
            ["d2d4 e7e6"] = {
                ["c2c4"] = 23,
                ["e2e4"] = 1,
                ["g1f3"] = 1,
                ["g2g3"] = 1,
            },
            ["d2d4 g8f6 c2c4 e7e6 g1f3 b7b6 g2g3 c8b7 f1g2"] = {
                ["f8e7"] = 24,
                ["f8b4"] = 2,
            },
            ["e2e4 c7c5 g1f3 b8c6 d2d4 c5d4"] = {
                ["f3d4"] = 26,
            },
            ["e2e4 c7c6 d2d4 d7d5 e4d5 c6d5 c2c4 g8f6 b1c3 e7e6 g1f3"] = {
                ["f8b4"] = 19,
                ["f8e7"] = 7,
            },
            ["e2e4 c7c6 d2d4 d7d5 e4e5 c8f5 g1f3 e7e6 f1e2"] = {
                ["g8e7"] = 15,
                ["c6c5"] = 6,
                ["b8d7"] = 3,
                ["a7a6"] = 1,
                ["h7h6"] = 1,
            },
            ["g1f3 g8f6 c2c4 b7b6 g2g3 c8b7 f1g2"] = {
                ["e7e6"] = 23,
                ["c7c5"] = 3,
            },
            ["d2d4 d7d5 c2c4 c7c6 g1f3 g8f6 e2e3 c8f5"] = {
                ["b1c3"] = 21,
                ["f1d3"] = 4,
            },
            ["d2d4 g8f6 c2c4 e7e6 b1c3 f8b4 d1c2 d7d5"] = {
                ["c4d5"] = 16,
                ["a2a3"] = 9,
            },
            ["e2e4 c7c6 d2d4 d7d5 b1d2 d5e4 d2e4 b8d7 e4g5"] = {
                ["g8f6"] = 21,
                ["d7f6"] = 2,
                ["d7b6"] = 1,
                ["e7e6"] = 1,
            },
            ["d2d4 d7d5 c2c4 c7c6 b1c3 g8f6 e2e3 e7e6 g1f3 b8d7"] = {
                ["d1c2"] = 18,
                ["f1d3"] = 6,
            },
            ["d2d4 g8f6 c2c4 e7e6 g1f3 b7b6 a2a3 c8b7 b1c3 d7d5 c4d5"] = {
                ["f6d5"] = 21,
                ["e6d5"] = 3,
            },
            ["d2d4 g8f6 c2c4 e7e6 g1f3 d7d5 b1c3 f8e7 c1g5"] = {
                ["h7h6"] = 21,
                ["e8g8"] = 3,
            },
            ["d2d4 g8f6 g1f3 e7e6 c1g5"] = {
                ["h7h6"] = 11,
                ["c7c5"] = 10,
                ["b7b6"] = 2,
                ["d7d5"] = 1,
            },
            ["e2e4 d7d6 d2d4 g8f6"] = {
                ["b1c3"] = 24,
            },
            ["d2d4 g8f6 c2c4 e7e6 b1c3 f8b4 g1f3"] = {
                ["c7c5"] = 13,
                ["b7b6"] = 8,
                ["e8g8"] = 1,
                ["f6e4"] = 1,
            },
            ["d2d4 g8f6 c2c4 e7e6 g2g3 d7d5 f1g2 f8e7 g1f3"] = {
                ["e8g8"] = 23,
            },
            ["e2e4 c7c6 d2d4 d7d5 b1c3 d5e4 c3e4 b8d7 e4g5"] = {
                ["g8f6"] = 22,
                ["d7f6"] = 1,
            },
            ["e2e4 c7c6 d2d4 d7d5 e4e5 c8f5 b1c3"] = {
                ["e7e6"] = 15,
                ["a7a6"] = 6,
                ["d8b6"] = 2,
            },
            ["e2e4 d7d6 d2d4 g8f6 b1c3 g7g6"] = {
                ["g1f3"] = 18,
                ["g2g3"] = 2,
                ["c1g5"] = 1,
                ["f2f3"] = 1,
                ["f2f4"] = 1,
            },
            ["g1f3 g8f6 c2c4 e7e6"] = {
                ["b1c3"] = 9,
                ["d2d4"] = 7,
                ["g2g3"] = 7,
            },
            ["c2c4 e7e6"] = {
                ["b1c3"] = 12,
                ["d2d4"] = 6,
                ["g1f3"] = 4,
            },
            ["d2d4 g8f6 c2c4 e7e6 b1c3 f8b4 e2e3 c7c5 f1d3"] = {
                ["e8g8"] = 10,
                ["d7d5"] = 7,
                ["b8c6"] = 4,
                ["c5d4"] = 1,
            },
            ["d2d4 g8f6 c2c4 e7e6 g1f3 b7b6 g2g3 c8b7 f1g2 f8e7"] = {
                ["b1c3"] = 18,
                ["e1g1"] = 4,
            },
            ["d2d4 g8f6 c2c4 e7e6 g1f3 d7d5 b1c3 f8e7"] = {
                ["c1g5"] = 16,
                ["c1f4"] = 6,
            },
            ["d2d4 g8f6 c2c4 g7g6 b1c3 f8g7 e2e4 d7d6 f2f3 e8g8"] = {
                ["c1e3"] = 22,
            },
            ["c2c4 c7c5"] = {
                ["g1f3"] = 20,
                ["b2b3"] = 1,
            },
            ["d2d4 d7d5 c2c4 c7c6 g1f3 g8f6 b1c3 e7e6"] = {
                ["e2e3"] = 21,
            },
            ["d2d4 d7d5 c2c4 c7c6 g1f3 g8f6 b1c3 e7e6 e2e3 b8d7"] = {
                ["d1c2"] = 10,
                ["f1d3"] = 10,
                ["f1e2"] = 1,
            },
            ["d2d4 d7d5 c2c4 c7c6 g1f3 g8f6 e2e3 c8f5 b1c3 e7e6"] = {
                ["f3h4"] = 21,
            },
            ["d2d4 d7d5 c2c4 e7e6 b1c3"] = {
                ["f8e7"] = 20,
                ["g8f6"] = 1,
            },
            ["e2e4 c7c6 d2d4 d7d5 b1c3 d5e4 c3e4 b8d7 e4g5 g8f6 f1d3"] = {
                ["e7e6"] = 21,
            },
            ["g1f3 g8f6 c2c4 e7e6 b1c3 d7d5 d2d4"] = {
                ["f8e7"] = 21,
            },
            ["d2d4 d7d5 c2c4 e7e6 g1f3 g8f6"] = {
                ["e2e3"] = 12,
                ["b1c3"] = 6,
                ["g2g3"] = 2,
            },
            ["d2d4 g8f6 c2c4 e7e6 g2g3 d7d5 f1g2 f8e7 g1f3 e8g8 e1g1"] = {
                ["d5c4"] = 20,
            },
            ["d2d4 g8f6 g1f3 e7e6 c2c4"] = {
                ["b7b6"] = 14,
                ["d7d5"] = 6,
            },
            ["g1f3 c7c5"] = {
                ["c2c4"] = 19,
                ["e2e4"] = 1,
            },
            ["d2d4 g8f6 c2c4 e7e6 g1f3 b7b6 g2g3 c8b7 f1g2 f8e7 e1g1"] = {
                ["e8g8"] = 19,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1b5 a7a6 b5a4 g8f6 e1g1 f6e4"] = {
                ["d2d4"] = 19,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1c4"] = {
                ["f8c5"] = 19,
            },
            ["e2e4 e7e6 d2d4 d7d5 b1d2 c7c5"] = {
                ["e4d5"] = 18,
                ["g1f3"] = 1,
            },
            ["d2d4 d7d5 c2c4 c7c6 g1f3 g8f6 e2e3 c8g4"] = {
                ["h2h3"] = 14,
                ["c4d5"] = 3,
                ["b1d2"] = 1,
            },
        },
    },
    ["tal"] = {
        ["name"] = "Mikhail Tal",
        ["games"] = 2431,
        ["phases"] = {{
            ["weights"] = {0.8116, 0.0317, 0.7592, 0.6587, 0.7618, 0.2972, -0.3078, 0.5906, -0.2682, 0.3609, 0.3901, -0.0674, -0.2713},
            ["rates"] = {0.133, 0.0099, 0.0691, 0.6018, 0.3141, 0.4281, 0.0509, 0.0735, 0.2847, 0.0359, 0.0713, 0.1866, 0.1275},
            ["temperature"] = 0.8,
        }, {
            ["weights"] = {1.1192, 0.2198, 0.1349, 0.2167, 0.3262, 0.202, -0.2199, 0.8036, -0.3018, 0.0597, -0.1113, -0.1116, 0.0306},
            ["rates"] = {0.2705, 0.0541, 0.0128, 0.4105, 0.0554, 0.2022, 0.1797, 0.1047, 0.3345, 0.0061, 0.058, 0.039, 0.3209},
            ["temperature"] = 0.8,
        }, {
            ["weights"] = {0.7647, 0.3147, -0.0002, 0.1793, 0.0654, 0.1302, -0.0238, 0.351, -0.114, -0.0075, 0.1042, -0.0652, 0.2516},
            ["rates"] = {0.1652, 0.111, 0.0003, 0.3766, 0.019, 0.1893, 0.0619, 0.0505, 0.3872, 0.0012, 0.2619, 0.0327, 0.4251},
            ["temperature"] = 0.8,
        }},
        ["openings"] = {
            [""] = {
                ["e2e4"] = 679,
                ["g1f3"] = 153,
                ["d2d4"] = 147,
                ["c2c4"] = 130,
                ["g2g3"] = 6,
            },
            ["d2d4"] = {
                ["g8f6"] = 309,
                ["d7d5"] = 34,
                ["e7e6"] = 23,
                ["g7g6"] = 22,
                ["d7d6"] = 19,
                ["c7c5"] = 7,
                ["f7f5"] = 3,
            },
            ["e2e4"] = {
                ["c7c5"] = 278,
                ["e7e5"] = 70,
                ["c7c6"] = 20,
                ["e7e6"] = 8,
                ["d7d6"] = 7,
                ["g7g6"] = 3,
                ["g8f6"] = 3,
            },
            ["e2e4 c7c5"] = {
                ["g1f3"] = 258,
                ["b1c3"] = 3,
                ["c2c3"] = 1,
            },
            ["d2d4 g8f6 c2c4"] = {
                ["e7e6"] = 143,
                ["c7c5"] = 53,
                ["g7g6"] = 41,
                ["d7d6"] = 10,
                ["c7c6"] = 3,
            },
            ["e2e4 c7c5 g1f3"] = {
                ["d7d6"] = 117,
                ["e7e6"] = 84,
                ["b8c6"] = 48,
                ["a7a6"] = 1,
            },
            ["e2e4 e7e5"] = {
                ["g1f3"] = 214,
                ["b1c3"] = 1,
                ["f2f4"] = 1,
            },
            ["e2e4 e7e5 g1f3 b8c6"] = {
                ["f1b5"] = 191,
                ["b1c3"] = 4,
                ["f1c4"] = 3,
                ["d2d4"] = 1,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1b5 a7a6"] = {
                ["b5a4"] = 163,
            },
            ["g1f3"] = {
                ["g8f6"] = 88,
                ["c7c5"] = 24,
                ["g7g6"] = 13,
                ["d7d5"] = 12,
                ["d7d6"] = 8,
                ["f7f5"] = 3,
                ["e7e6"] = 1,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1b5 a7a6 b5a4 g8f6"] = {
                ["e1g1"] = 146,
                ["d2d4"] = 1,
            },
            ["c2c4"] = {
                ["g8f6"] = 74,
                ["e7e5"] = 20,
                ["g7g6"] = 15,
                ["c7c5"] = 12,
                ["e7e6"] = 9,
                ["d7d6"] = 1,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1b5 a7a6 b5a4 g8f6 e1g1 f8e7"] = {
                ["f1e1"] = 114,
                ["a4c6"] = 6,
            },
            ["e2e4 c7c5 g1f3 d7d6"] = {
                ["d2d4"] = 101,
                ["f1b5"] = 6,
                ["b1c3"] = 3,
            },
            ["d2d4 g8f6"] = {
                ["c2c4"] = 83,
                ["g1f3"] = 15,
                ["b1c3"] = 3,
            },
            ["e2e4 c7c5 g1f3 d7d6 d2d4"] = {
                ["c5d4"] = 99,
                ["g8f6"] = 1,
            },
            ["e2e4 c7c5 g1f3 d7d6 d2d4 c5d4"] = {
                ["f3d4"] = 96,
                ["d1d4"] = 2,
            },
            ["e2e4 c7c5 g1f3 d7d6 d2d4 c5d4 f3d4"] = {
                ["g8f6"] = 92,
                ["b8c6"] = 3,
            },
            ["e2e4 c7c5 g1f3 d7d6 d2d4 c5d4 f3d4 g8f6"] = {
                ["b1c3"] = 94,
            },
            ["g1f3 g8f6"] = {
                ["c2c4"] = 82,
                ["g2g3"] = 9,
                ["d2d4"] = 3,
            },
            ["e2e4 c7c5 g1f3 d7d6 d2d4 c5d4 f3d4 g8f6 b1c3"] = {
                ["a7a6"] = 57,
                ["b8c6"] = 21,
                ["e7e6"] = 10,
                ["g7g6"] = 2,
            },
            ["e2e4 c7c5 g1f3 b8c6"] = {
                ["d2d4"] = 67,
                ["f1b5"] = 11,
                ["b1c3"] = 3,
                ["c2c3"] = 1,
            },
            ["e2e4 e7e6"] = {
                ["d2d4"] = 69,
                ["d2d3"] = 2,
                ["d1e2"] = 1,
            },
            ["e2e4 c7c6"] = {
                ["d2d4"] = 62,
                ["b1c3"] = 5,
                ["c2c4"] = 3,
                ["d2d3"] = 1,
            },
            ["d2d4 g8f6 c2c4 e7e6 g1f3"] = {
                ["d7d5"] = 38,
                ["b7b6"] = 14,
                ["c7c5"] = 11,
                ["f8b4"] = 6,
            },
            ["e2e4 e7e6 d2d4 d7d5"] = {
                ["b1d2"] = 36,
                ["b1c3"] = 31,
                ["e4e5"] = 2,
            },
            ["e2e4 c7c5 g1f3 b8c6 d2d4 c5d4"] = {
                ["f3d4"] = 67,
            },
            ["e2e4 e7e5 g1f3"] = {
                ["b8c6"] = 60,
                ["g8f6"] = 5,
                ["d7d6"] = 2,
            },
            ["e2e4 c7c5 g1f3 e7e6 d2d4"] = {
                ["c5d4"] = 66,
            },
            ["e2e4 c7c5 g1f3 e7e6 d2d4 c5d4 f3d4"] = {
                ["a7a6"] = 29,
                ["b8c6"] = 25,
                ["g8f6"] = 12,
            },
            ["d2d4 g8f6 c2c4 e7e6 b1c3"] = {
                ["f8b4"] = 56,
                ["c7c5"] = 6,
                ["d7d5"] = 3,
            },
            ["g1f3 g8f6 c2c4"] = {
                ["e7e6"] = 28,
                ["g7g6"] = 16,
                ["c7c5"] = 12,
                ["b7b6"] = 6,
            },
            ["e2e4 c7c6 d2d4 d7d5"] = {
                ["b1c3"] = 26,
                ["e4e5"] = 13,
                ["b1d2"] = 12,
                ["e4d5"] = 10,
            },
            ["e2e4 c7c5 g1f3 e7e6"] = {
                ["d2d4"] = 46,
                ["b1c3"] = 6,
                ["b2b3"] = 3,
                ["d2d3"] = 2,
            },
            ["d2d4 g8f6 g1f3"] = {
                ["e7e6"] = 27,
                ["g7g6"] = 16,
                ["c7c5"] = 7,
                ["d7d5"] = 4,
                ["b7b6"] = 1,
                ["d7d6"] = 1,
            },
            ["d2d4 g8f6 c2c4 e7e6"] = {
                ["g1f3"] = 30,
                ["b1c3"] = 21,
                ["g2g3"] = 3,
            },
            ["e2e4 c7c5 g1f3 d7d6 d2d4 c5d4 f3d4 g8f6 b1c3 a7a6"] = {
                ["c1g5"] = 28,
                ["f1e2"] = 8,
                ["a2a4"] = 7,
                ["f2f4"] = 6,
                ["c1e3"] = 1,
                ["f1c4"] = 1,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1b5"] = {
                ["a7a6"] = 51,
            },
            ["c2c4 g8f6"] = {
                ["b1c3"] = 41,
                ["g1f3"] = 7,
            },
            ["d2d4 g8f6 c2c4 c7c5 d4d5"] = {
                ["e7e6"] = 29,
                ["g7g6"] = 18,
            },
            ["e2e4 c7c5 g1f3 e7e6 d2d4 c5d4"] = {
                ["f3d4"] = 46,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1b5 a7a6 b5a4"] = {
                ["g8f6"] = 46,
            },
            ["c2c4 g8f6 b1c3"] = {
                ["e7e6"] = 25,
                ["g7g6"] = 8,
                ["e7e5"] = 6,
                ["c7c5"] = 5,
                ["d7d6"] = 1,
            },
            ["e2e4 c7c5 g1f3 b8c6 d2d4"] = {
                ["c5d4"] = 44,
            },
            ["e2e4 c7c5 g1f3 b8c6 d2d4 c5d4 f3d4"] = {
                ["e7e6"] = 19,
                ["g8f6"] = 19,
                ["g7g6"] = 4,
                ["d7d6"] = 1,
                ["d8b6"] = 1,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1b5 a7a6 b5a4 g8f6 e1g1"] = {
                ["f8e7"] = 31,
                ["f6e4"] = 12,
                ["b7b5"] = 1,
            },
            ["g1f3 d7d5"] = {
                ["c2c4"] = 20,
                ["d2d4"] = 16,
                ["g2g3"] = 3,
            },
            ["d2d4 g8f6 c2c4 g7g6 b1c3"] = {
                ["f8g7"] = 31,
                ["d7d5"] = 4,
            },
            ["d2d4 g8f6 c2c4 e7e6 b1c3 f8b4 e2e3"] = {
                ["e8g8"] = 30,
                ["c7c5"] = 3,
                ["b8c6"] = 1,
            },
            ["e2e4 c7c5 g1f3 b8c6 d2d4 c5d4 f3d4 g8f6"] = {
                ["b1c3"] = 33,
            },
            ["d2d4 g8f6 c2c4 e7e6 g1f3 d7d5 b1c3"] = {
                ["f8b4"] = 9,
                ["c7c6"] = 7,
                ["f8e7"] = 7,
                ["c7c5"] = 6,
                ["d5c4"] = 2,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1b5 a7a6 b5a4 g8f6 e1g1 f8e7 f1e1"] = {
                ["b7b5"] = 29,
            },
            ["d2d4 d7d5"] = {
                ["c2c4"] = 25,
                ["g1f3"] = 3,
            },
            ["d2d4 d7d5 c2c4"] = {
                ["e7e6"] = 11,
                ["d5c4"] = 9,
                ["c7c6"] = 8,
            },
            ["d2d4 g8f6 c2c4 c7c5 d4d5 e7e6 b1c3"] = {
                ["e6d5"] = 28,
            },
            ["d2d4 g8f6 c2c4 c7c5 d4d5 e7e6 b1c3 e6d5 c4d5"] = {
                ["d7d6"] = 28,
            },
            ["d2d4 g8f6 c2c4 g7g6 b1c3 f8g7 e2e4"] = {
                ["d7d6"] = 18,
                ["e8g8"] = 9,
            },
            ["e2e4 c7c5 g1f3 b8c6 d2d4 c5d4 f3d4 g8f6 b1c3 d7d6"] = {
                ["c1g5"] = 25,
                ["f1c4"] = 2,
            },
            ["e2e4 e7e6 d2d4 d7d5 b1d2 c7c5"] = {
                ["g1f3"] = 17,
                ["e4d5"] = 9,
            },
            ["c2c4 e7e6"] = {
                ["b1c3"] = 11,
                ["g1f3"] = 10,
                ["g2g3"] = 3,
                ["d2d4"] = 1,
            },
            ["c2c4 c7c5"] = {
                ["g1f3"] = 19,
                ["b1c3"] = 2,
                ["b2b3"] = 1,
                ["g2g3"] = 1,
            },
            ["d2d4 g8f6 c2c4 e7e6 b1c3 f8b4 e2e3 e8g8 f1d3"] = {
                ["d7d5"] = 21,
                ["c7c5"] = 2,
            },
            ["e2e4 c7c6 d2d4 d7d5 b1c3 d5e4"] = {
                ["c3e4"] = 23,
            },
            ["e2e4 d7d6"] = {
                ["d2d4"] = 23,
            },
            ["e2e4 e7e6 d2d4 d7d5 b1c3 f8b4"] = {
                ["e4e5"] = 19,
                ["f1d3"] = 3,
            },
            ["g1f3 g8f6 c2c4 c7c5"] = {
                ["b1c3"] = 17,
                ["g2g3"] = 3,
                ["d2d4"] = 2,
            },
            ["g1f3 g8f6 g2g3"] = {
                ["g7g6"] = 11,
                ["d7d5"] = 4,
                ["d7d6"] = 3,
                ["b7b5"] = 2,
                ["b7b6"] = 1,
                ["c7c5"] = 1,
            },
            ["e2e4 c7c5 g1f3 e7e6 d2d4 c5d4 f3d4 b8c6 b1c3"] = {
                ["d8c7"] = 10,
                ["a7a6"] = 9,
                ["d7d6"] = 2,
            },
            ["c2c4 e7e5 b1c3"] = {
                ["g8f6"] = 12,
                ["d7d6"] = 8,
            },
            ["e2e4 c7c5 g1f3 d7d6 d2d4 c5d4 f3d4 g8f6 b1c3 a7a6 c1g5"] = {
                ["e7e6"] = 10,
                ["b8d7"] = 6,
                ["b8c6"] = 4,
            },
            ["g1f3 g8f6 c2c4 e7e6"] = {
                ["b1c3"] = 9,
                ["g2g3"] = 8,
                ["d2d4"] = 3,
            },
            ["d2d4 g8f6 c2c4 g7g6"] = {
                ["b1c3"] = 18,
                ["g1f3"] = 1,
            },
            ["e2e4 c7c5 g1f3 b8c6 d2d4 c5d4 f3d4 g8f6 b1c3"] = {
                ["d7d6"] = 16,
                ["e7e5"] = 2,
                ["e7e6"] = 1,
            },
            ["g1f3 g8f6 c2c4 b7b6"] = {
                ["g2g3"] = 15,
                ["d2d4"] = 4,
            },
            ["e2e4 c7c5 g1f3 d7d6 d2d4 c5d4 f3d4 g8f6 b1c3 b8c6"] = {
                ["c1g5"] = 18,
            },
            ["e2e4 c7c5 g1f3 e7e6 d2d4 c5d4 f3d4 a7a6"] = {
                ["b1c3"] = 13,
                ["f1d3"] = 4,
                ["c1e3"] = 1,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1b5 g8f6"] = {
                ["e1g1"] = 15,
                ["d2d4"] = 2,
                ["d1e2"] = 1,
            },
            ["g1f3 c7c5 c2c4"] = {
                ["b8c6"] = 7,
                ["g8f6"] = 7,
                ["g7g6"] = 4,
            },
            ["g1f3 g8f6 c2c4 g7g6"] = {
                ["b1c3"] = 12,
                ["g2g3"] = 6,
            },
            ["c2c4 g8f6 b1c3 e7e6"] = {
                ["g1f3"] = 15,
                ["d2d4"] = 1,
                ["e2e4"] = 1,
            },
            ["d2d4 g8f6 c2c4 c7c5 d4d5 g7g6 b1c3"] = {
                ["f8g7"] = 17,
            },
            ["d2d4 g8f6 c2c4 e7e6 b1c3 f8b4"] = {
                ["e2e3"] = 11,
                ["f2f3"] = 3,
                ["a2a3"] = 1,
                ["d1c2"] = 1,
                ["g1f3"] = 1,
            },
            ["e2e4 c7c5 g1f3 e7e6 d2d4 c5d4 f3d4 b8c6"] = {
                ["b1c3"] = 16,
                ["d4b5"] = 1,
            },
            ["e2e4 c7c6 d2d4"] = {
                ["d7d5"] = 17,
            },
            ["d2d4 e7e6 c2c4"] = {
                ["g8f6"] = 10,
                ["d7d5"] = 2,
                ["f7f5"] = 2,
                ["b7b6"] = 1,
                ["f8b4"] = 1,
            },
            ["d2d4 g8f6 c2c4 e7e6 g1f3 b7b6"] = {
                ["g2g3"] = 8,
                ["b1c3"] = 4,
                ["c1g5"] = 2,
                ["a2a3"] = 1,
                ["e2e3"] = 1,
            },
            ["d2d4 g8f6 g1f3 e7e6 c2c4"] = {
                ["d7d5"] = 6,
                ["b7b6"] = 5,
                ["c7c5"] = 5,
            },
            ["e2e4 c7c5 g1f3 b8c6 d2d4 c5d4 f3d4 e7e6 b1c3"] = {
                ["d8c7"] = 8,
                ["a7a6"] = 5,
                ["d7d6"] = 3,
            },
            ["e2e4 c7c5 g1f3 b8c6 d2d4 c5d4 f3d4 g7g6"] = {
                ["b1c3"] = 8,
                ["c2c4"] = 8,
            },
            ["c2c4 g8f6 g1f3"] = {
                ["g7g6"] = 8,
                ["e7e6"] = 4,
                ["c7c5"] = 3,
            },
            ["d2d4 g8f6 c2c4 c7c5 d4d5 e7e6 b1c3 e6d5 c4d5 d7d6 g1f3"] = {
                ["g7g6"] = 15,
            },
            ["d2d4 g8f6 c2c4 g7g6 b1c3 f8g7"] = {
                ["e2e4"] = 14,
                ["c1g5"] = 1,
            },
            ["e2e4 d7d6 d2d4 g8f6"] = {
                ["b1c3"] = 14,
                ["f1d3"] = 1,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1b5 a7a6 b5a4 d7d6"] = {
                ["c2c3"] = 9,
                ["e1g1"] = 6,
            },
            ["g1f3 g8f6 c2c4 e7e6 g2g3"] = {
                ["d7d5"] = 13,
                ["b7b6"] = 2,
            },
            ["c2c4 c7c5 g1f3 g8f6"] = {
                ["b1c3"] = 11,
                ["g2g3"] = 3,
            },
            ["c2c4 g8f6 b1c3 e7e6 g1f3"] = {
                ["d7d5"] = 9,
                ["f8b4"] = 3,
                ["c7c5"] = 2,
            },
            ["e2e4 c7c5 g1f3 d7d6 d2d4 c5d4 f3d4 g8f6 b1c3 a7a6 f1e2"] = {
                ["e7e5"] = 7,
                ["e7e6"] = 5,
                ["b8d7"] = 2,
            },
            ["e2e4 c7c5 g1f3 d7d6 d2d4 c5d4 f3d4 g8f6 b1c3 b8c6 c1g5"] = {
                ["e7e6"] = 12,
                ["c8d7"] = 2,
            },
            ["c2c4 e7e5"] = {
                ["b1c3"] = 8,
                ["g2g3"] = 5,
            },
            ["d2d4 g8f6 c2c4 c7c5 d4d5 g7g6 b1c3 f8g7 e2e4"] = {
                ["e8g8"] = 8,
                ["d7d6"] = 5,
            },
            ["d2d4 g8f6 c2c4 e7e6 b1c3 f8b4 e2e3 e8g8 f1d3 d7d5 g1f3"] = {
                ["c7c5"] = 8,
                ["b7b6"] = 5,
            },
            ["e2e4 c7c5 g1f3 b8c6 d2d4 c5d4 f3d4 e7e6"] = {
                ["b1c3"] = 13,
            },
            ["e2e4 c7c5 g1f3 d7d6 f1b5"] = {
                ["c8d7"] = 9,
                ["b8c6"] = 4,
            },
            ["e2e4 c7c5 g1f3 e7e6 d2d4 c5d4 f3d4 a7a6 b1c3"] = {
                ["d8c7"] = 13,
            },
            ["e2e4 c7c6 d2d4 d7d5 b1c3 d5e4 c3e4 c8f5"] = {
                ["e4g3"] = 13,
            },
            ["e2e4 c7c6 d2d4 d7d5 b1c3 d5e4 c3e4 c8f5 e4g3 f5g6"] = {
                ["f1c4"] = 5,
                ["g1e2"] = 4,
                ["h2h4"] = 3,
                ["g1f3"] = 1,
            },
            ["e2e4 d7d6 d2d4 g8f6 b1c3 g7g6"] = {
                ["g1f3"] = 5,
                ["f2f4"] = 3,
                ["c1g5"] = 2,
                ["c1e3"] = 1,
                ["f1e2"] = 1,
                ["g2g3"] = 1,
            },
            ["e2e4 e7e5 g1f3 g8f6"] = {
                ["d2d4"] = 8,
                ["f3e5"] = 4,
                ["d2d3"] = 1,
            },
            ["e2e4 g7g6"] = {
                ["d2d4"] = 13,
            },
            ["e2e4 g8f6"] = {
                ["e4e5"] = 11,
                ["b1c3"] = 2,
            },
            ["d2d4 g8f6 c2c4 c7c5 d4d5 e7e6 b1c3 e6d5 c4d5 d7d6 e2e4"] = {
                ["g7g6"] = 12,
            },
            ["d2d4 g8f6 c2c4 g7g6 b1c3 f8g7 e2e4 d7d6"] = {
                ["f2f3"] = 7,
                ["f1e2"] = 4,
                ["g1f3"] = 1,
            },
            ["e2e4 c7c5 b1c3"] = {
                ["b8c6"] = 6,
                ["e7e6"] = 6,
            },
            ["e2e4 c7c6 d2d4 d7d5 b1d2 d5e4"] = {
                ["d2e4"] = 12,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1b5 a7a6 b5a4 g8f6 e1g1 f6e4"] = {
                ["d2d4"] = 11,
                ["f1e1"] = 1,
            },
            ["g1f3 c7c5"] = {
                ["c2c4"] = 9,
                ["e2e4"] = 2,
                ["b2b3"] = 1,
            },
            ["c2c4 c7c6"] = {
                ["e2e4"] = 6,
                ["g1f3"] = 3,
                ["d2d4"] = 2,
            },
            ["c2c4 e7e5 b1c3 g8f6 g1f3"] = {
                ["b8c6"] = 10,
                ["d7d6"] = 1,
            },
            ["e2e4 c7c5 g1f3 d7d6 d2d4 c5d4 f3d4 g8f6 b1c3 e7e6"] = {
                ["f2f4"] = 6,
                ["f1e2"] = 4,
                ["c1e3"] = 1,
            },
            ["e2e4 c7c5 g1f3 d7d6 d2d4 c5d4 f3d4 g8f6 b1c3 g7g6"] = {
                ["c1e3"] = 6,
                ["f1c4"] = 2,
                ["f2f4"] = 2,
                ["g2g3"] = 1,
            },
            ["e2e4 c7c5 g1f3 e7e6 d2d4 c5d4 f3d4 a7a6 b1c3 d8c7"] = {
                ["f1e2"] = 6,
                ["f1d3"] = 3,
                ["f2f4"] = 1,
                ["g2g3"] = 1,
            },
            ["e2e4 c7c5 g1f3 e7e6 d2d4 c5d4 f3d4 g8f6"] = {
                ["b1c3"] = 11,
            },
            ["e2e4 c7c5 g1f3 e7e6 d2d4 c5d4 f3d4 g8f6 b1c3"] = {
                ["d7d6"] = 10,
                ["b8c6"] = 1,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1b5 a7a6 b5a4 g8f6 e1g1 f6e4 d2d4"] = {
                ["b7b5"] = 11,
            },
            ["e2e4 e7e6 d2d4 d7d5 b1d2 c7c5 g1f3 b8c6"] = {
                ["e4d5"] = 6,
                ["f1b5"] = 5,
            },
            ["e2e4 g7g6 d2d4 f8g7"] = {
                ["b1c3"] = 4,
                ["g1f3"] = 4,
                ["c2c4"] = 2,
                ["c2c3"] = 1,
            },
            ["e2e4 g8f6 e4e5 f6d5"] = {
                ["d2d4"] = 9,
                ["b1c3"] = 2,
            },
            ["g1f3 d7d5 d2d4 g8f6"] = {
                ["c2c4"] = 11,
            },
            ["c2c4 g8f6 g2g3"] = {
                ["e7e5"] = 4,
                ["c7c6"] = 3,
                ["e7e6"] = 2,
                ["c7c5"] = 1,
            },
            ["d2d4 d7d5 c2c4 c7c6"] = {
                ["b1c3"] = 8,
                ["g1f3"] = 2,
            },
            ["d2d4 d7d5 c2c4 e7e6"] = {
                ["b1c3"] = 7,
                ["g1f3"] = 3,
            },
            ["d2d4 g8f6 c2c4 g7g6 b1c3 f8g7 e2e4 d7d6 f2f3"] = {
                ["e8g8"] = 7,
                ["e7e5"] = 2,
                ["b8d7"] = 1,
            },
            ["e2e4 c7c5 c2c3"] = {
                ["g8f6"] = 5,
                ["d7d5"] = 2,
                ["e7e6"] = 2,
                ["d7d6"] = 1,
            },
            ["e2e4 c7c5 g1f3 d7d6 d2d4 c5d4 f3d4 g8f6 b1c3 a7a6 f1c4"] = {
                ["e7e6"] = 10,
            },
            ["e2e4 c7c6 d2d4 d7d5 b1d2"] = {
                ["d5e4"] = 10,
            },
            ["e2e4 c7c6 d2d4 d7d5 b1d2 d5e4 d2e4"] = {
                ["b8d7"] = 7,
                ["c8f5"] = 3,
            },
            ["e2e4 c7c6 d2d4 d7d5 e4d5 c6d5"] = {
                ["c2c4"] = 10,
            },
            ["e2e4 c7c6 d2d4 d7d5 e4d5 c6d5 c2c4 g8f6"] = {
                ["b1c3"] = 10,
            },
            ["e2e4 c7c6 d2d4 d7d5 e4e5 c8f5"] = {
                ["h2h4"] = 8,
                ["c2c4"] = 2,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1b5 a7a6 b5a4 g8f6 e1g1 b7b5"] = {
                ["a4b3"] = 10,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1b5 g8f6 e1g1 f6e4"] = {
                ["d2d4"] = 10,
            },
            ["g1f3 g8f6 c2c4 e7e6 g2g3 d7d5 f1g2"] = {
                ["f8e7"] = 6,
                ["d5c4"] = 4,
            },
            ["c2c4 g8f6 b1c3 e7e6 d2d4"] = {
                ["f8b4"] = 8,
                ["c7c5"] = 1,
            },
        },
    },
    ["capablanca"] = {
        ["name"] = "José Raúl Capablanca",
        ["games"] = 597,
        ["phases"] = {{
            ["weights"] = {0.6006, 0.0416, 0.4099, 0.5259, 0.851, 0.1326, -0.3085, 0.3372, -0.4046, 0.2102, 0.1233, -0.0885, -0.0653},
            ["rates"] = {0.1548, 0.0136, 0.0552, 0.6174, 0.3261, 0.4086, 0.0595, 0.0806, 0.2392, 0.0239, 0.0582, 0.1728, 0.1578},
            ["temperature"] = 0.8,
        }, {
            ["weights"] = {0.9764, 0.2479, 0.1064, 0.2734, 0.3112, 0.1413, -0.1745, 0.6717, -0.2867, 0.0551, -0.041, -0.1366, 0.1236},
            ["rates"] = {0.27, 0.0531, 0.0168, 0.3958, 0.0504, 0.2215, 0.1744, 0.1168, 0.3573, 0.0074, 0.0703, 0.0421, 0.3082},
            ["temperature"] = 0.8,
        }, {
            ["weights"] = {0.4865, 0.3402, -0.0005, 0.2665, 0.0114, 0.449, 0.0158, 0.2577, -0.1055, -0.0028, 0.0934, 0.0369, 0.2155},
            ["rates"] = {0.1792, 0.1108, 0.001, 0.4021, 0.0115, 0.2399, 0.0526, 0.0595, 0.3958, 0.0014, 0.2518, 0.04, 0.4369},
            ["temperature"] = 0.8,
        }},
        ["openings"] = {
            [""] = {
                ["d2d4"] = 148,
                ["e2e4"] = 93,
                ["g1f3"] = 23,
                ["c2c4"] = 13,
                ["e2e3"] = 1,
                ["f2f4"] = 1,
            },
            ["d2d4"] = {
                ["g8f6"] = 96,
                ["d7d5"] = 44,
                ["e7e6"] = 3,
                ["f7f5"] = 1,
            },
            ["e2e4"] = {
                ["e7e5"] = 64,
                ["c7c6"] = 11,
                ["e7e6"] = 7,
                ["c7c5"] = 5,
                ["d7d5"] = 2,
                ["g8f6"] = 1,
            },
            ["d2d4 d7d5"] = {
                ["c2c4"] = 45,
                ["g1f3"] = 24,
                ["e2e3"] = 4,
            },
            ["e2e4 e7e5"] = {
                ["g1f3"] = 64,
                ["b1c3"] = 6,
            },
            ["d2d4 g8f6 c2c4"] = {
                ["e7e6"] = 53,
                ["d7d6"] = 5,
                ["c7c6"] = 3,
                ["g7g6"] = 1,
            },
            ["d2d4 g8f6"] = {
                ["c2c4"] = 47,
                ["g1f3"] = 13,
            },
            ["e2e4 e7e5 g1f3"] = {
                ["b8c6"] = 56,
                ["g8f6"] = 1,
            },
            ["e2e4 e7e5 g1f3 b8c6"] = {
                ["f1b5"] = 36,
                ["b1c3"] = 14,
                ["d2d4"] = 1,
                ["f1c4"] = 1,
            },
            ["d2d4 g8f6 c2c4 e7e6 b1c3"] = {
                ["d7d5"] = 22,
                ["f8b4"] = 17,
            },
            ["d2d4 g8f6 c2c4 e7e6"] = {
                ["b1c3"] = 29,
                ["g1f3"] = 6,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1b5"] = {
                ["a7a6"] = 25,
                ["g8f6"] = 6,
                ["d7d6"] = 4,
            },
            ["d2d4 d7d5 c2c4 e7e6"] = {
                ["b1c3"] = 22,
                ["g1f3"] = 11,
            },
            ["d2d4 g8f6 g1f3"] = {
                ["e7e6"] = 12,
                ["d7d5"] = 7,
                ["d7d6"] = 7,
                ["b7b6"] = 6,
                ["g7g6"] = 1,
            },
            ["d2d4 d7d5 c2c4"] = {
                ["e7e6"] = 16,
                ["c7c6"] = 7,
                ["d5c4"] = 1,
            },
            ["d2d4 g8f6 c2c4 e7e6 b1c3 d7d5 c1g5"] = {
                ["b8d7"] = 14,
                ["f8e7"] = 8,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1b5 a7a6 b5a4"] = {
                ["d7d6"] = 12,
                ["g8f6"] = 10,
            },
            ["d2d4 g8f6 c2c4 e7e6 b1c3 f8b4"] = {
                ["d1c2"] = 16,
                ["d1b3"] = 3,
                ["a2a3"] = 1,
                ["e2e3"] = 1,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1b5 a7a6"] = {
                ["b5a4"] = 20,
                ["b5c6"] = 1,
            },
            ["d2d4 d7d5 c2c4 e7e6 b1c3 g8f6"] = {
                ["c1g5"] = 17,
                ["g1f3"] = 1,
            },
            ["g1f3 g8f6"] = {
                ["c2c4"] = 15,
                ["d2d4"] = 2,
                ["b2b3"] = 1,
            },
            ["d2d4 d7d5 g1f3"] = {
                ["g8f6"] = 15,
                ["c7c5"] = 2,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1b5 a7a6 b5a4 g8f6"] = {
                ["e1g1"] = 15,
                ["d2d3"] = 2,
            },
            ["d2d4 d7d5 g1f3 g8f6"] = {
                ["c2c4"] = 12,
                ["e2e3"] = 3,
            },
            ["d2d4 d7d5 c2c4 e7e6 b1c3"] = {
                ["g8f6"] = 11,
                ["c7c5"] = 3,
            },
            ["d2d4 d7d5 c2c4 e7e6 b1c3 g8f6 c1g5 b8d7"] = {
                ["e2e3"] = 14,
            },
            ["d2d4 g8f6 c2c4 e7e6 g1f3"] = {
                ["b7b6"] = 11,
                ["d7d5"] = 3,
            },
            ["e2e4 e7e5 g1f3 b8c6 b1c3"] = {
                ["g8f6"] = 13,
                ["g7g6"] = 1,
            },
            ["d2d4 d7d5 g1f3 g8f6 c2c4"] = {
                ["e7e6"] = 8,
                ["c7c6"] = 5,
            },
            ["d2d4 g8f6 c2c4 e7e6 b1c3 d7d5 c1g5 b8d7 e2e3"] = {
                ["f8e7"] = 10,
                ["c7c6"] = 3,
            },
            ["e2e4 e7e5 g1f3 b8c6 b1c3 g8f6"] = {
                ["f1b5"] = 13,
            },
            ["g1f3"] = {
                ["g8f6"] = 8,
                ["d7d5"] = 5,
            },
            ["e2e4 e7e5 g1f3 b8c6 b1c3 g8f6 f1b5"] = {
                ["f8b4"] = 6,
                ["d7d6"] = 4,
                ["c6d4"] = 2,
            },
            ["e2e4 e7e6"] = {
                ["d2d4"] = 11,
                ["d2d3"] = 1,
            },
            ["e2e4 c7c6 d2d4"] = {
                ["d7d5"] = 11,
            },
            ["e2e4 e7e5 g1f3 b8c6 b1c3 g8f6 f1b5 f8b4"] = {
                ["e1g1"] = 11,
            },
            ["e2e4 e7e5 g1f3 b8c6 b1c3 g8f6 f1b5 f8b4 e1g1 e8g8"] = {
                ["d2d3"] = 6,
                ["b5c6"] = 5,
            },
            ["e2e4 e7e5 g1f3 g8f6"] = {
                ["f3e5"] = 11,
            },
            ["e2e4 e7e5 g1f3 g8f6 f3e5 d7d6"] = {
                ["e5f3"] = 11,
            },
            ["e2e4 e7e5 g1f3 g8f6 f3e5 d7d6 e5f3 f6e4"] = {
                ["d2d4"] = 9,
                ["d1e2"] = 2,
            },
            ["e2e4 e7e6 d2d4 d7d5"] = {
                ["b1c3"] = 9,
                ["e4d5"] = 2,
            },
            ["d2d4 d7d5 c2c4 c7c6"] = {
                ["g1f3"] = 5,
                ["b1c3"] = 3,
                ["e2e3"] = 2,
            },
            ["d2d4 d7d5 c2c4 e7e6 b1c3 g8f6 c1g5"] = {
                ["f8e7"] = 9,
                ["b8d7"] = 1,
            },
            ["d2d4 d7d5 g1f3 g8f6 c2c4 e7e6"] = {
                ["c1g5"] = 6,
                ["b1c3"] = 4,
            },
            ["d2d4 e7e6"] = {
                ["e2e4"] = 4,
                ["g1f3"] = 4,
                ["c2c4"] = 2,
            },
            ["d2d4 g8f6 c2c4 e7e6 b1c3 d7d5 c1g5 b8d7 e2e3 f8e7 g1f3"] = {
                ["e8g8"] = 10,
            },
            ["d2d4 g8f6 c2c4 e7e6 g1f3 b7b6 g2g3"] = {
                ["c8b7"] = 10,
            },
            ["d2d4 g8f6 c2c4 e7e6 g1f3 b7b6 g2g3 c8b7 f1g2"] = {
                ["f8b4"] = 8,
                ["c7c5"] = 1,
                ["f8e7"] = 1,
            },
            ["e2e4 c7c5"] = {
                ["g1f3"] = 4,
                ["b1c3"] = 3,
                ["g1e2"] = 2,
                ["b2b4"] = 1,
            },
            ["d2d4 g8f6 c2c4 e7e6 b1c3 f8b4 d1c2 d7d5"] = {
                ["c4d5"] = 7,
                ["c1g5"] = 1,
                ["e2e3"] = 1,
            },
            ["e2e4 e7e5 g1f3 g8f6 f3e5 d7d6 e5f3 f6e4 d2d4 d6d5"] = {
                ["f1d3"] = 9,
            },
            ["d2d4 d7d5 c2c4 e7e6 b1c3 g8f6 c1g5 b8d7 e2e3 f8e7"] = {
                ["g1f3"] = 8,
            },
            ["d2d4 d7d5 c2c4 e7e6 b1c3 g8f6 c1g5 f8e7 e2e3"] = {
                ["f6e4"] = 5,
                ["e8g8"] = 3,
            },
            ["d2d4 d7d5 g1f3 e7e6"] = {
                ["c2c4"] = 8,
            },
            ["d2d4 d7d5 g1f3 g8f6 c2c4 e7e6 b1c3"] = {
                ["b8d7"] = 7,
                ["d5c4"] = 1,
            },
            ["d2d4 g8f6 c2c4 e7e6 b1c3 d7d5"] = {
                ["c1g5"] = 8,
            },
            ["d2d4 g8f6 c2c4 e7e6 b1c3 d7d5 c1g5 f8e7 e2e3"] = {
                ["e8g8"] = 8,
            },
            ["d2d4 g8f6 c2c4 g7g6"] = {
                ["b1c3"] = 7,
                ["g2g3"] = 1,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1b5 a7a6 b5a4 g8f6 e1g1 f8e7"] = {
                ["f1e1"] = 8,
            },
            ["d2d4 d7d5 c2c4 e7e6 g1f3 g8f6"] = {
                ["c1g5"] = 7,
            },
            ["d2d4 d7d5 g1f3 g8f6 c2c4 e7e6 b1c3 b8d7 c1g5"] = {
                ["f8e7"] = 5,
                ["c7c6"] = 1,
                ["f8b4"] = 1,
            },
            ["d2d4 g8f6 c2c4 e7e6 b1c3 d7d5 c1g5 f8e7 e2e3 e8g8 g1f3"] = {
                ["b8d7"] = 5,
                ["h7h6"] = 2,
            },
            ["d2d4 g8f6 c2c4 e7e6 b1c3 f8b4 d1c2"] = {
                ["d7d5"] = 6,
                ["e8g8"] = 1,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1b5 g8f6"] = {
                ["e1g1"] = 7,
            },
            ["e2e4 e7e6 d2d4"] = {
                ["d7d5"] = 7,
            },
            ["e2e4 e7e6 d2d4 d7d5 b1c3 g8f6"] = {
                ["c1g5"] = 4,
                ["e4d5"] = 2,
                ["f1d3"] = 1,
            },
            ["c2c4 e7e5"] = {
                ["b1c3"] = 6,
            },
            ["d2d4 d7d5 c2c4 e7e6 b1c3 g8f6 c1g5 b8d7 e2e3 c7c6"] = {
                ["f1d3"] = 2,
                ["g1f3"] = 2,
                ["a2a3"] = 1,
                ["d1c2"] = 1,
            },
            ["d2d4 g8f6 c2c4 g7g6 b1c3 d7d5"] = {
                ["g1f3"] = 4,
                ["c1f4"] = 1,
                ["c4d5"] = 1,
            },
            ["d2d4 g8f6 g1f3 d7d5 c2c4"] = {
                ["e7e6"] = 4,
                ["c7c6"] = 2,
            },
            ["e2e4 c7c6 d2d4 d7d5 b1c3"] = {
                ["d5e4"] = 6,
            },
            ["e2e4 c7c6 d2d4 d7d5 b1c3 d5e4 c3e4"] = {
                ["c8f5"] = 5,
                ["g8f6"] = 1,
            },
            ["e2e4 e7e5 g1f3 b8c6 b1c3 g8f6 f1b5 f8b4 e1g1"] = {
                ["e8g8"] = 6,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1b5 a7a6 b5a4 g8f6 e1g1"] = {
                ["f8e7"] = 6,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1b5 a7a6 b5a4 g8f6 e1g1 f8e7 f1e1"] = {
                ["b7b5"] = 6,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1b5 g8f6 e1g1"] = {
                ["d7d6"] = 5,
                ["f6e4"] = 1,
            },
            ["e2e4 e7e5 g1f3 b8c6 f1c4"] = {
                ["f8c5"] = 4,
                ["d7d6"] = 1,
                ["g8f6"] = 1,
            },
            ["g1f3 g8f6 c2c4 e7e6"] = {
                ["d2d4"] = 3,
                ["b1c3"] = 2,
                ["g2g3"] = 1,
            },
        },
    },
})
