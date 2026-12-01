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
