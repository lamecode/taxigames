local _, TG = ...

local SIZE = 9
local WIN_LEN = 5
local CELL = 34
local GAP = 2

local game = {
    id = "tic_tac_toe",
    name = "Tic-Tac-Toe",
    description = "9x9 board: get 5 in a row against a smart opponent.",
}

local DIRS = { {0, 1}, {1, 0}, {1, 1}, {1, -1} }

local state = {
    board = {},
    wins = 0,
    draws = 0,
    losses = 0,
    roundOver = false,
    resultText = "Your turn (X)",
}

local cells = {}
local ui = {}
local popAnims = {} -- popAnims[idx] = elapsed
local winPulseCells = nil
local winPulseTime = 0

local function Idx(r, c)
    return (r - 1) * SIZE + c
end

local function NewBoard()
    local b = {}
    for i = 1, SIZE * SIZE do
        b[i] = ""
    end
    return b
end

local function CheckWinner(b)
    for r = 1, SIZE do
        for c = 1, SIZE do
            local mark = b[Idx(r, c)]
            if mark ~= "" then
                for _, d in ipairs(DIRS) do
                    local er = r + d[1] * (WIN_LEN - 1)
                    local ec = c + d[2] * (WIN_LEN - 1)
                    if er >= 1 and er <= SIZE and ec >= 1 and ec <= SIZE then
                        local line = { Idx(r, c) }
                        local ok = true
                        for k = 1, WIN_LEN - 1 do
                            local idx = Idx(r + d[1] * k, c + d[2] * k)
                            if b[idx] ~= mark then
                                ok = false
                                break
                            end
                            table.insert(line, idx)
                        end
                        if ok then
                            return mark, line
                        end
                    end
                end
            end
        end
    end

    for i = 1, SIZE * SIZE do
        if b[i] == "" then
            return nil, nil
        end
    end
    return "DRAW", nil
end

local function EvalDirection(b, r, c, dr, dc, mark)
    local count = 1
    local openEnds = 0

    local step = 1
    while true do
        local nr, nc = r + dr * step, c + dc * step
        if nr < 1 or nr > SIZE or nc < 1 or nc > SIZE then break end
        local v = b[Idx(nr, nc)]
        if v == mark then
            count = count + 1
            step = step + 1
        elseif v == "" then
            openEnds = openEnds + 1
            break
        else
            break
        end
    end

    step = 1
    while true do
        local nr, nc = r - dr * step, c - dc * step
        if nr < 1 or nr > SIZE or nc < 1 or nc > SIZE then break end
        local v = b[Idx(nr, nc)]
        if v == mark then
            count = count + 1
            step = step + 1
        elseif v == "" then
            openEnds = openEnds + 1
            break
        else
            break
        end
    end

    return count, openEnds
end

local function ScoreCell(b, r, c, mark, isOffense)
    local total = 0
    for _, d in ipairs(DIRS) do
        local cnt, openEnds = EvalDirection(b, r, c, d[1], d[2], mark)
        if cnt >= WIN_LEN then
            total = total + (isOffense and 100000 or 60000)
        elseif cnt == 4 then
            if openEnds == 2 then
                total = total + (isOffense and 15000 or 10000)
            elseif openEnds == 1 then
                total = total + (isOffense and 3000 or 2200)
            end
        elseif cnt == 3 then
            if openEnds == 2 then
                total = total + (isOffense and 1200 or 900)
            elseif openEnds == 1 then
                total = total + (isOffense and 200 or 150)
            end
        elseif cnt == 2 then
            if openEnds == 2 then
                total = total + (isOffense and 90 or 70)
            elseif openEnds == 1 then
                total = total + (isOffense and 20 or 15)
            end
        end
    end
    return total
end

local function AIMove()
    if state.roundOver then
        return
    end
    local bestScore = -1
    local bestMoves = {}
    local center = (SIZE + 1) / 2

    for r = 1, SIZE do
        for c = 1, SIZE do
            local idx = Idx(r, c)
            if state.board[idx] == "" then
                local off = ScoreCell(state.board, r, c, "O", true)
                local def = ScoreCell(state.board, r, c, "X", false)
                local centerBias = 10 - (math.abs(r - center) + math.abs(c - center))
                local s = off + def + centerBias
                if s > bestScore then
                    bestScore = s
                    bestMoves = { idx }
                elseif s == bestScore then
                    table.insert(bestMoves, idx)
                end
            end
        end
    end

    if #bestMoves > 0 then
        local pick = bestMoves[math.random(1, #bestMoves)]
        state.board[pick] = "O"
    end
end

local function Render(winLine)
    if not game.frame then
        return
    end
    local winSet = {}
    if winLine then
        for _, idx in ipairs(winLine) do
            winSet[idx] = true
        end
    end

    winPulseCells = winLine
    winPulseTime = 0
    for i = 1, SIZE * SIZE do
        local btn = cells[i]
        local v = state.board[i] or ""
        btn.label:SetText(v)
        if not popAnims[i] then
            btn.label:SetAlpha(1)
        end
        if v == "X" then
            btn.label:SetTextColor(0.35, 0.80, 1.0)
        elseif v == "O" then
            btn.label:SetTextColor(1.0, 0.42, 0.35)
        else
            btn.label:SetTextColor(1, 1, 1)
        end

        if winSet[i] then
            btn:SetBackdropColor(0.18, 0.36, 0.22, 1)
        else
            btn:SetBackdropColor(0.12, 0.14, 0.19, 1)
        end
    end

    ui.resultLabel:SetText(state.resultText)
    TG:SetStatusText(string.format("Wins: %d  |  Draws: %d  |  Losses: %d", state.wins, state.draws, state.losses))
end

local function NewRound()
    state.board = NewBoard()
    state.roundOver = false
    state.resultText = "Your turn (X) - 5 in a row to win"
    Render(nil)
end

local function OnCellClick(idx)
    if state.roundOver or state.board[idx] ~= "" then
        return
    end
    state.board[idx] = "X"
    popAnims[idx] = 0
    local w, line = CheckWinner(state.board)
    if w then
        state.roundOver = true
        local stats = TG:GetStatsTable(game.id)
        if w == "X" then
            state.wins = state.wins + 1
            stats.totalWins = (stats.totalWins or 0) + 1
            stats.streak = (stats.streak or 0) + 1
            if stats.streak > (stats.bestStreak or 0) then
                stats.bestStreak = stats.streak
            end
            state.resultText = "|cff55ee77You Win!|r"
        else
            state.draws = state.draws + 1
            stats.totalDraws = (stats.totalDraws or 0) + 1
            stats.streak = 0
            state.resultText = "|cffffcc44Draw!|r"
        end
        Render(line)
        return
    end

    AIMove()
    for i = 1, SIZE * SIZE do
        if state.board[i] == "O" and not popAnims[i] and cells[i] and cells[i].label:GetText() == "" then
            popAnims[i] = 0
        end
    end
    w, line = CheckWinner(state.board)
    if w then
        state.roundOver = true
        local stats = TG:GetStatsTable(game.id)
        if w == "O" then
            state.losses = state.losses + 1
            stats.totalLosses = (stats.totalLosses or 0) + 1
            stats.streak = 0
            state.resultText = "|cffff5555Opponent Wins!|r"
        else
            state.draws = state.draws + 1
            stats.totalDraws = (stats.totalDraws or 0) + 1
            stats.streak = 0
            state.resultText = "|cffffcc44Draw!|r"
        end
        Render(line)
        return
    end

    state.resultText = "Your turn (X) - 5 in a row to win"
    Render(nil)
end

function game:Create(parent)
    local f = CreateFrame("Frame", nil, parent)

    local resultLabel = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    resultLabel:SetPoint("TOP", f, "TOP", 0, -12)
    resultLabel:SetText("Your turn (X) - 5 in a row to win")
    ui.resultLabel = resultLabel

    local boardSize = SIZE * CELL + (SIZE + 1) * GAP
    local board = CreateFrame("Frame", nil, f, "BackdropTemplate")
    board:SetSize(boardSize, boardSize)
    board:SetPoint("TOP", resultLabel, "BOTTOM", 0, -10)
    board:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        edgeSize = 1,
    })
    board:SetBackdropColor(0.06, 0.07, 0.10, 1)
    board:SetBackdropBorderColor(0.32, 0.35, 0.44, 1)

    for r = 1, SIZE do
        for c = 1, SIZE do
            local idx = Idx(r, c)
            local btn = TG:CreateFlatButton(board, CELL, CELL, "")
            btn:SetPoint("TOPLEFT", board, "TOPLEFT", GAP + (c - 1) * (CELL + GAP), -GAP - (r - 1) * (CELL + GAP))
            btn.label:SetFontObject("GameFontNormalLarge")
            btn:SetScript("OnClick", function()
                OnCellClick(idx)
            end)
            cells[idx] = btn
        end
    end

    local nextRoundBtn = TG:CreateFlatButton(f, 120, 26, "Next Round", { 0.18, 0.30, 0.44 })
    nextRoundBtn:SetPoint("TOP", board, "BOTTOM", 0, -14)
    nextRoundBtn:SetScript("OnClick", NewRound)

    f:SetScript("OnUpdate", function(_, elapsed)
        for idx, t in pairs(popAnims) do
            t = t + elapsed
            local p = t / 0.14
            if p >= 1 then
                popAnims[idx] = nil
                cells[idx].label:SetAlpha(1)
            else
                popAnims[idx] = t
                cells[idx].label:SetAlpha(p)
            end
        end
        if winPulseCells and state.roundOver then
            winPulseTime = winPulseTime + elapsed
            local pulse = 0.5 + 0.5 * math.sin(winPulseTime * 6)
            for _, idx in ipairs(winPulseCells) do
                cells[idx]:SetBackdropColor(0.14 + 0.12 * pulse, 0.32 + 0.24 * pulse, 0.20 + 0.10 * pulse, 1)
            end
        end
    end)

    return f
end

function game:Reset()
    state.wins = 0
    state.draws = 0
    state.losses = 0
    NewRound()
end

function game:LoadState(saved)
    if saved and saved.board and #saved.board == (SIZE * SIZE) then
        state.board = saved.board
        state.wins = saved.wins or 0
        state.draws = saved.draws or 0
        state.losses = saved.losses or 0
        state.roundOver = saved.roundOver or false
        state.resultText = saved.resultText or "Your turn (X) - 5 in a row to win"
        local _, line = CheckWinner(state.board)
        Render(line)
    else
        state.wins = (saved and saved.wins) or 0
        state.draws = (saved and saved.draws) or 0
        state.losses = (saved and saved.losses) or 0
        NewRound()
    end
end

function game:SaveState()
    return {
        inProgress = true,
        board = TG.DeepCopy(state.board),
        wins = state.wins,
        draws = state.draws,
        losses = state.losses,
        roundOver = state.roundOver,
        resultText = state.resultText,
    }
end

function game:GetStats()
    local stats = TG:GetStatsTable(self.id)
    return {
        { label = "Session W / D / L", value = state.wins .. " / " .. state.draws .. " / " .. state.losses },
        { label = "Total Wins", value = stats.totalWins or 0 },
        { label = "Total Draws", value = stats.totalDraws or 0 },
        { label = "Total Losses", value = stats.totalLosses or 0 },
        { label = "Win Streak", value = stats.streak or 0 },
        { label = "Best Streak", value = stats.bestStreak or 0 },
    }
end

TG:RegisterGame(game)
