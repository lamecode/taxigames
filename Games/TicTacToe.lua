local _, TG = ...

local game = {
    id = "tic_tac_toe",
    name = "Tic-Tac-Toe",
    description = "Classic 3x3 X vs O against a smart opponent.",
}

local LINES = {
    {1, 2, 3}, {4, 5, 6}, {7, 8, 9},
    {1, 4, 7}, {2, 5, 8}, {3, 6, 9},
    {1, 5, 9}, {3, 5, 7},
}

local state = {
    board = { "", "", "", "", "", "", "", "", "" },
    wins = 0,
    draws = 0,
    losses = 0,
    roundOver = false,
    resultText = "Your turn (X)",
}

local cells = {}
local ui = {}

local function CheckWinner(b)
    for _, l in ipairs(LINES) do
        local a, c, d = b[l[1]], b[l[2]], b[l[3]]
        if a ~= "" and a == c and c == d then
            return a, l
        end
    end
    for i = 1, 9 do
        if b[i] == "" then
            return nil, nil
        end
    end
    return "DRAW", nil
end

local function FindWinningMove(b, mark)
    for _, l in ipairs(LINES) do
        local count = 0
        local emptyIdx = nil
        for _, idx in ipairs(l) do
            if b[idx] == mark then
                count = count + 1
            elseif b[idx] == "" then
                emptyIdx = idx
            end
        end
        if count == 2 and emptyIdx then
            return emptyIdx
        end
    end
    return nil
end

local function AIMove()
    if state.roundOver then
        return
    end
    local move = FindWinningMove(state.board, "O")
    if not move then
        move = FindWinningMove(state.board, "X")
    end
    if not move and state.board[5] == "" then
        move = 5
    end
    if not move then
        local corners = {}
        for _, idx in ipairs({ 1, 3, 7, 9 }) do
            if state.board[idx] == "" then
                table.insert(corners, idx)
            end
        end
        if #corners > 0 then
            move = corners[math.random(1, #corners)]
        end
    end
    if not move then
        local avail = {}
        for i = 1, 9 do
            if state.board[i] == "" then
                table.insert(avail, i)
            end
        end
        if #avail > 0 then
            move = avail[math.random(1, #avail)]
        end
    end

    if move then
        state.board[move] = "O"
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

    for i = 1, 9 do
        local btn = cells[i]
        local v = state.board[i] or ""
        btn.label:SetText(v)
        if v == "X" then
            btn.label:SetTextColor(0.35, 0.80, 1.0)
        elseif v == "O" then
            btn.label:SetTextColor(1.0, 0.42, 0.35)
        else
            btn.label:SetTextColor(1, 1, 1)
        end

        if winSet[i] then
            btn:SetBackdropColor(0.18, 0.32, 0.22, 1)
        else
            btn:SetBackdropColor(0.12, 0.14, 0.19, 1)
        end
    end

    ui.resultLabel:SetText(state.resultText)
    TG:SetStatusText(string.format("Wins: %d  |  Draws: %d  |  Losses: %d", state.wins, state.draws, state.losses))
end

local function NewRound()
    state.board = { "", "", "", "", "", "", "", "", "" }
    state.roundOver = false
    state.resultText = "Your turn (X)"
    Render(nil)
end

local function OnCellClick(idx)
    if state.roundOver or state.board[idx] ~= "" then
        return
    end
    state.board[idx] = "X"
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

    state.resultText = "Your turn (X)"
    Render(nil)
end

function game:Create(parent)
    local f = CreateFrame("Frame", nil, parent)

    local resultLabel = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    resultLabel:SetPoint("TOP", f, "TOP", 0, -24)
    resultLabel:SetText("Your turn (X)")
    ui.resultLabel = resultLabel

    local gridSize = 270
    local cellSize = 84
    local gap = 9

    local board = CreateFrame("Frame", nil, f, "BackdropTemplate")
    board:SetSize(gridSize, gridSize)
    board:SetPoint("TOP", resultLabel, "BOTTOM", 0, -18)
    board:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        edgeSize = 1,
    })
    board:SetBackdropColor(0.06, 0.07, 0.10, 1)
    board:SetBackdropBorderColor(0.32, 0.35, 0.44, 1)

    for i = 1, 9 do
        local r = math.floor((i - 1) / 3) + 1
        local c = ((i - 1) % 3) + 1
        local btn = TG:CreateFlatButton(board, cellSize, cellSize, "")
        btn:SetPoint("TOPLEFT", board, "TOPLEFT", (c - 1) * (cellSize + gap), -(r - 1) * (cellSize + gap))
        btn.label:SetFontObject("GameFontNormalHuge")
        btn:SetScript("OnClick", function()
            OnCellClick(i)
        end)
        cells[i] = btn
    end

    local nextRoundBtn = TG:CreateFlatButton(f, 120, 28, "Next Round", { 0.18, 0.30, 0.44 })
    nextRoundBtn:SetPoint("TOP", board, "BOTTOM", 0, -18)
    nextRoundBtn:SetScript("OnClick", NewRound)

    return f
end

function game:Reset()
    state.wins = 0
    state.draws = 0
    state.losses = 0
    NewRound()
end

function game:LoadState(saved)
    if saved and saved.board then
        state.board = saved.board
        state.wins = saved.wins or 0
        state.draws = saved.draws or 0
        state.losses = saved.losses or 0
        state.roundOver = saved.roundOver or false
        state.resultText = saved.resultText or "Your turn (X)"
        local _, line = CheckWinner(state.board)
        Render(line)
    else
        self:Reset()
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
