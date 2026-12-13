local _, TG = ...

local SIZE = 9
local MINES = 10
local CELL = 34

local NUM_COLORS = {
    [1] = { 0.35, 0.70, 1.00 },
    [2] = { 0.35, 0.88, 0.45 },
    [3] = { 0.95, 0.35, 0.35 },
    [4] = { 0.72, 0.40, 0.95 },
    [5] = { 0.95, 0.65, 0.25 },
    [6] = { 0.25, 0.85, 0.85 },
    [7] = { 0.90, 0.90, 0.90 },
    [8] = { 0.70, 0.70, 0.70 },
}

local game = {
    id = "kobold_mines",
    name = "Kobold Mines",
    description = "Clear all safe tiles without triggering hidden mines.",
    tutorial = "Reveal every safe tile on the 9x9 board without clicking a hidden mine (10 total).\n\n" ..
               "• Your very first click is always safe.\n" ..
               "• Numbers tell you how many mines are in the 8 surrounding squares.\n\n" ..
               "Controls:\n" ..
               "• Left-click: Dig a tile\n" ..
               "• Right-click (or toggle Mode: Flag): Mark/unmark a suspected mine.",
}

local state = {
    mines = {},
    revealed = {},
    flagged = {},
    firstClick = true,
    gameOver = false,
    won = false,
}

local flagMode = false
local cells = {}
local revealAnims = {}
local ui = {}

local function NewGrid(val)
    local g = {}
    for r = 1, SIZE do
        g[r] = {}
        for c = 1, SIZE do
            g[r][c] = val
        end
    end
    return g
end

local function CountAdjacent(r, c)
    local n = 0
    for dr = -1, 1 do
        for dc = -1, 1 do
            if not (dr == 0 and dc == 0) then
                local nr, nc = r + dr, c + dc
                if nr >= 1 and nr <= SIZE and nc >= 1 and nc <= SIZE and state.mines[nr][nc] then
                    n = n + 1
                end
            end
        end
    end
    return n
end

local function PlaceMines(safeR, safeC)
    local candidates = {}
    for r = 1, SIZE do
        for c = 1, SIZE do
            if math.abs(r - safeR) > 1 or math.abs(c - safeC) > 1 then
                table.insert(candidates, { r, c })
            end
        end
    end
    for i = 1, MINES do
        if #candidates == 0 then break end
        local idx = math.random(1, #candidates)
        local pos = table.remove(candidates, idx)
        state.mines[pos[1]][pos[2]] = true
    end
end

local function RevealFlood(startR, startC)
    local queue = { { startR, startC } }
    local head = 1
    while head <= #queue do
        local cur = queue[head]
        head = head + 1
        local r, c = cur[1], cur[2]
        if r >= 1 and r <= SIZE and c >= 1 and c <= SIZE and not state.revealed[r][c] and not state.flagged[r][c] then
            state.revealed[r][c] = true
            revealAnims[r .. "," .. c] = 0
            if not state.mines[r][c] and CountAdjacent(r, c) == 0 then
                for dr = -1, 1 do
                    for dc = -1, 1 do
                        if not (dr == 0 and dc == 0) then
                            table.insert(queue, { r + dr, c + dc })
                        end
                    end
                end
            end
        end
    end
end

local function CheckWin()
    local safeRevealed = 0
    for r = 1, SIZE do
        for c = 1, SIZE do
            if state.revealed[r][c] and not state.mines[r][c] then
                safeRevealed = safeRevealed + 1
            end
        end
    end
    if safeRevealed == (SIZE * SIZE - MINES) then
        state.won = true
        local stats = TG:GetStatsTable(game.id)
        stats.wins = (stats.wins or 0) + 1
        stats.played = (stats.played or 0) + 1
    end
end

local function Render()
    if not game.frame then
        return
    end
    local flagsUsed = 0
    for r = 1, SIZE do
        for c = 1, SIZE do
            local btn = cells[r][c]
            local rev = state.revealed[r][c]
            local flg = state.flagged[r][c]
            local mine = state.mines[r][c]

            if flg then
                flagsUsed = flagsUsed + 1
            end

            if rev then
                if mine then
                    btn:SetBackdropColor(0.65, 0.16, 0.16, 1)
                    btn.label:SetText("*")
                    btn.label:SetTextColor(1, 0.85, 0.3)
                else
                    btn:SetBackdropColor(0.10, 0.11, 0.15, 1)
                    local adj = CountAdjacent(r, c)
                    if adj > 0 then
                        btn.label:SetText(tostring(adj))
                        local col = NUM_COLORS[adj] or NUM_COLORS[8]
                        btn.label:SetTextColor(col[1], col[2], col[3])
                    else
                        btn.label:SetText("")
                    end
                end
            elseif (state.gameOver or state.won) and mine then
                btn:SetBackdropColor(0.35, 0.14, 0.14, 1)
                btn.label:SetText(flg and "F" or "*")
                btn.label:SetTextColor(1, 0.75, 0.3)
            elseif flg then
                btn:SetBackdropColor(0.24, 0.22, 0.16, 1)
                btn.label:SetText("F")
                btn.label:SetTextColor(1.0, 0.80, 0.20)
            else
                btn:SetBackdropColor(0.18, 0.21, 0.28, 1)
                btn.label:SetText("")
            end
        end
    end

    ui.flagBtn.label:SetText(flagMode and "Mode: Flag" or "Mode: Dig")
    if flagMode then
        ui.flagBtn:SetBackdropColor(0.36, 0.28, 0.14, 1)
    else
        ui.flagBtn:SetBackdropColor(0.18, 0.22, 0.30, 1)
    end

    local remaining = MINES - flagsUsed
    if state.won then
        TG:SetStatusText("|cff55ee77You cleared all mines!|r")
    elseif state.gameOver then
        TG:SetStatusText("|cffff5555Boom! Hit a Kobold mine.|r")
    else
        TG:SetStatusText("Mines left: " .. remaining)
    end
end

local function OnCellClick(r, c, button)
    if state.gameOver or state.won then
        return
    end

    local isFlag = (button == "RightButton") or (button == "LeftButton" and flagMode)
    if isFlag then
        if not state.revealed[r][c] then
            state.flagged[r][c] = not state.flagged[r][c]
            Render()
        end
        return
    end

    if state.flagged[r][c] or state.revealed[r][c] then
        return
    end

    if state.firstClick then
        state.firstClick = false
        PlaceMines(r, c)
    end

    if state.mines[r][c] then
        state.revealed[r][c] = true
        state.gameOver = true
        local stats = TG:GetStatsTable(game.id)
        stats.played = (stats.played or 0) + 1
        Render()
        return
    end

    RevealFlood(r, c)
    CheckWin()
    Render()
end

function game:Create(parent)
    local f = CreateFrame("Frame", nil, parent)

    local boardSize = SIZE * CELL + 4
    local board = CreateFrame("Frame", nil, f, "BackdropTemplate")
    board:SetSize(boardSize, boardSize)
    board:SetPoint("TOP", f, "TOP", 0, -22)
    board:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        edgeSize = 1,
    })
    board:SetBackdropColor(0.05, 0.06, 0.08, 1)
    board:SetBackdropBorderColor(0.32, 0.35, 0.44, 1)

    for r = 1, SIZE do
        cells[r] = {}
        for c = 1, SIZE do
            local btn = TG:CreateFlatButton(board, CELL - 2, CELL - 2, "")
            btn:SetPoint("TOPLEFT", board, "TOPLEFT", 2 + (c - 1) * CELL + 1, -2 - (r - 1) * CELL - 1)
            btn.label:SetFontObject("GameFontNormal")
            btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            btn:SetScript("OnClick", function(_, button)
                OnCellClick(r, c, button)
            end)
            cells[r][c] = btn
        end
    end

    local flagBtn = TG:CreateFlatButton(f, 110, 26, "Mode: Dig")
    flagBtn:SetPoint("TOP", board, "BOTTOM", 0, -14)
    flagBtn:SetScript("OnClick", function()
        flagMode = not flagMode
        Render()
    end)
    ui.flagBtn = flagBtn

    local tip = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    tip:SetPoint("BOTTOM", f, "BOTTOM", 0, 10)
    tip:SetText("Left-click to dig, Right-click (or Flag mode) to mark mines.")

    f:SetScript("OnUpdate", function(_, elapsed)
        for key, t in pairs(revealAnims) do
            t = t + elapsed
            local p = t / 0.14
            local r, c = key:match("^(%d+),(%d+)$")
            local btn = r and c and cells[tonumber(r)] and cells[tonumber(r)][tonumber(c)]
            if p >= 1 or not btn then
                revealAnims[key] = nil
                if btn then btn:SetAlpha(1) end
            else
                revealAnims[key] = t
                btn:SetAlpha(0.25 + 0.75 * p)
            end
        end
    end)

    return f
end

function game:Reset()
    state.mines = NewGrid(false)
    state.revealed = NewGrid(false)
    state.flagged = NewGrid(false)
    state.firstClick = true
    state.gameOver = false
    state.won = false
    Render()
end

function game:LoadState(saved)
    if saved and saved.mines then
        state.mines = saved.mines
        state.revealed = saved.revealed or NewGrid(false)
        state.flagged = saved.flagged or NewGrid(false)
        state.firstClick = saved.firstClick ~= false
        state.gameOver = saved.gameOver or false
        state.won = saved.won or false
        Render()
    else
        self:Reset()
    end
end

function game:SaveState()
    return {
        inProgress = not (state.gameOver or state.won),
        mines = TG.DeepCopy(state.mines),
        revealed = TG.DeepCopy(state.revealed),
        flagged = TG.DeepCopy(state.flagged),
        firstClick = state.firstClick,
        gameOver = state.gameOver,
        won = state.won,
    }
end

function game:GetStats()
    local stats = TG:GetStatsTable(self.id)
    local flagsUsed = 0
    for r = 1, SIZE do
        for c = 1, SIZE do
            if state.flagged[r] and state.flagged[r][c] then
                flagsUsed = flagsUsed + 1
            end
        end
    end
    return {
        { label = "Mines Left", value = MINES - flagsUsed },
        { label = "Games Won", value = stats.wins or 0 },
        { label = "Games Played", value = stats.played or 0 },
    }
end

TG:RegisterGame(game)
