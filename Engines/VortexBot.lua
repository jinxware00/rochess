-- Script Path: game:GetService("ReplicatedStorage").Chess.VortexBot
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Chess  = ReplicatedStorage:WaitForChild("Chess")
local Bot    = require(Chess:WaitForChild("Bot"))
local Engine = require(Chess:WaitForChild("Engine"))

local VortexBot = {
    THINK_TIMEOUT = 4,
}
VortexBot.lastReviewError = nil

-- ---------------------------------------------------------------------------
-- Server hooks (set once on the server; nil on clients)
-- ---------------------------------------------------------------------------
local serverRequest  = nil   -- (fen, moves, persona) -> table | nil
local serverEval     = nil   -- (pos, depth?) -> score, extra
local serverReview   = nil   -- (moves, opts?) -> result
local serverCall     = nil   -- (name, arg) -> result
local serverReport   = nil   -- (gameData) -> void
local serverAnalyse  = nil   -- (fen, moves, seconds) -> result

function VortexBot._setServerRequest(fn) serverRequest = fn end
function VortexBot._setServerEval(fn)    serverEval    = fn end
function VortexBot._setServerReview(fn)  serverReview  = fn end
function VortexBot._setServerCall(fn)    serverCall    = fn end
VortexBot._debugCall = VortexBot._setServerCall
function VortexBot._setServerReport(fn)  serverReport  = fn end
function VortexBot._setServerAnalyse(fn) serverAnalyse = fn end

-- `_debugEval` / `_debugReview` are aliases of the setters, like in the original
VortexBot._debugEval   = VortexBot._setServerEval
VortexBot._debugReview = VortexBot._setServerReview

-- ---------------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------------
local function safeCall(fn, errLabel, ...)
    local ok, res, extra = pcall(fn, ...)
    if ok then
        return res, extra
    end
    -- `res` is the error message on failure
    if errLabel == "review" then
        VortexBot.lastReviewError = res
    end
    return nil, "failed"
end

local function fallback(fen, moves, persona, cancel)
    return Bot.think(fen, moves, persona, cancel)
end

local rng = Random.new()

-- ---------------------------------------------------------------------------
-- Think
-- ---------------------------------------------------------------------------
local function askVortex(fen, moves, persona)
    persona = persona or {}

    local payload = {
        startFen = fen,
        moves    = moves,
        persona  = {
            rating  = persona.rating,
            noise   = persona.noise,
            blunder = persona.blunder,
            time    = persona.time,
        },
    }

    if RunService:IsServer() then
        if not serverRequest then
            return nil
        end
        return serverRequest(fen, moves, payload.persona)
    end

    local remote = Chess:FindFirstChild("VortexThink")
    if not remote then
        return nil
    end

    local state = { done = false, abandoned = false, result = nil }

    task.spawn(function()
        local ok, res = pcall(function()
            return remote:InvokeServer(payload)
        end)
        if state.abandoned then
            return
        end
        state.result = ok and res or nil
        state.done = true
    end)

    -- Give the server `persona.time` seconds of thinking plus a fixed margin.
    local requested = tonumber(persona.time) or 0
    local deadline  = os.clock() + requested + VortexBot.THINK_TIMEOUT

    while not state.done do
        if os.clock() > deadline then
            state.abandoned = true
            return nil
        end
        task.wait(0.05)
    end

    return state.result
end

function VortexBot.think(fen, moves, persona, cancel)
    persona = persona or {}

    -- Cheap bots use the local engine, never hit the server.
    if (tonumber(persona.rating) or 0) < 1100 then
        return fallback(fen, moves, persona, cancel)
    end

    -- Opening book: use it up to ply 16, 90% of the time.
    if (fen == nil or fen == Engine.START_FEN) and #moves < 16 then
        local bookMove = Bot.bookMove(moves)
        if bookMove and rng:NextNumber() < 0.9 then
            return bookMove, { book = true }
        end
    end

    local result = askVortex(fen, moves, persona)

    if cancel and cancel.cancelled and cancel.cancelled() then
        return nil, nil
    end

    -- Validate the server's move before handing it back.
    if type(result) ~= "table"
        or type(result.uci) ~= "string"
        or result.uci == ""
    then
        return fallback(fen, moves, persona, cancel)
    end

    return result.uci, {
        score = tonumber(result.score),
        depth = tonumber(result.depth),
        nodes = tonumber(result.nodes),
        time  = (tonumber(result.time) or 0) / 1000,
    }
end

-- ---------------------------------------------------------------------------
-- Evaluate / review / engine call / report
-- ---------------------------------------------------------------------------
function VortexBot.evaluate(pos, depth)
    if not (RunService:IsServer() and serverEval) then
        return nil, "off"
    end
    return safeCall(serverEval, "eval", pos, depth)
end

function VortexBot.reviewMoves(moves, opts)
    if not (RunService:IsServer() and serverReview) then
        return nil, "off"
    end
    return safeCall(serverReview, "review", moves, opts)
end

function VortexBot.engineCall(name, arg)
    if not (RunService:IsServer() and serverCall) then
        return nil, "off"
    end
    return safeCall(serverCall, "call", name, arg)
end

function VortexBot.reportGame(gameData)
    if type(gameData) ~= "table"
        or type(gameData.moves) ~= "table"
        or #gameData.moves == 0
    then
        return
    end

    if RunService:IsServer() then
        if serverReport then
            task.spawn(function()
                local ok, err = pcall(serverReport, gameData)
                if not ok then
                    warn("[VortexBot] reportGame failed: " .. tostring(err))
                end
            end)
        end
        return
    end

    local remote = Chess:FindFirstChild("VortexGame")
    if remote then
        pcall(function()
            remote:FireServer(gameData)
        end)
    end
end

-- ---------------------------------------------------------------------------
-- Analyse
-- ---------------------------------------------------------------------------
local function invokeWithTimeout(remote, payload, timeout)
    local state = { done = false, ok = false, res = nil, abandoned = false }

    task.spawn(function()
        local ok, res = pcall(function()
            return remote:InvokeServer(payload)
        end)
        if state.abandoned then
            return
        end
        state.ok   = ok
        state.res  = res
        state.done = true
    end)

    local start = os.clock()
    while not state.done do
        if os.clock() - start > timeout then
            state.abandoned = true
            return false, "timeout"
        end
        task.wait(0.1)
    end

    return state.ok, state.res
end

function VortexBot.analyse(fen, moves, seconds, depth, opts)
    local remote = Chess:FindFirstChild("VortexAnalyse")

    if remote and RunService:IsClient() then
        local ok, res = invokeWithTimeout(remote, {
            startFen = fen,
            moves    = moves,
            seconds  = seconds,
        }, (tonumber(seconds) or 1) + 4)

        if ok
            and type(res) == "table"
            and (res.best ~= nil or res.terminal ~= nil)
        then
            res.score = tonumber(res.score) or 0
            res.depth = tonumber(res.depth) or 0
            return res
        end
    end

    return Bot.analyse(fen, moves, seconds, depth, opts)
end

function VortexBot.serverAnalyse(fen, moves, seconds)
    if not (RunService:IsServer() and serverAnalyse) then
        return nil
    end

    local ok, res = pcall(serverAnalyse, fen, moves, seconds or 0.4)
    if not ok or type(res) ~= "table" then
        return nil
    end

    local hasScore = tonumber(res.score) ~= nil
    local hasMate  = tonumber(res.mate)  ~= nil
    if res.terminal == nil and not hasScore and not hasMate then
        return nil
    end

    res.score = tonumber(res.score) or 0
    res.mate  = res.mate ~= nil and tonumber(res.mate) or nil

    return res
end

-- ---------------------------------------------------------------------------
-- Review
-- ---------------------------------------------------------------------------
function VortexBot.reviewGame(fen, moves)
    local remote = Chess:FindFirstChild("VortexReview")
    if not (remote and RunService:IsClient()) then
        return nil
    end

    local timeout = math.clamp(#moves * 0.1 + 8, 12, 40)
    local ok, res = invokeWithTimeout(remote, {
        startFen = fen,
        moves    = moves,
    }, timeout)

    if not (ok and type(res) == "table" and #res == #moves + 1) then
        return nil
    end

    local out = {}
    for i, entry in res do
        if type(entry) ~= "table" then
            return nil
        end
        entry.score = tonumber(entry.score) or 0
        entry.depth = tonumber(entry.depth) or 0
        out[i - 1] = entry          -- 0-based: out[0] is the starting position
    end

    return out
end

return VortexBot
