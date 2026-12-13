local _, TG = ...

local SIZE = 5
local CELL = 56
local GAP = 6

local game = {
    id = "arcane_lights",
    name = "Arcane Lights",
    description = "Toggle runes and their neighbors to turn all lights off.",
    tutorial = "Turn off every glowing blue rune on the 5x5 board.\n\n" ..
               "• Clicking a rune toggles that rune AND its 4 orthogonal neighbors (up, down, left, right).\n" ..
               "• Every generated puzzle is guaranteed solvable!",
}

local state = {
    grid = {},
    moves = 0,
    level = 1,
    won = false,
}

local cells = {}
local toggleAnims = {}
local ui = {}

local function ToggleAt(g, r, c)
    local dirs = { {0,0}, {-1,0}, {1,0}, {0,-1}, {0,1} }
    for _, d in ipairs(dirs) do
        local nr, nc = r + d[1], c + d[2]
        if nr >= 1 and nr <= SIZE and nc >= 1 and nc <= SIZE then
            g[nr][nc] = not g[nr][nc]
        end
    end
end

local function CountLit(g)
    local n = 0
    for r = 1, SIZE do
        for c = 1, SIZE do
            if g[r][c] then
                n = n + 1
            end
        end
    end
    return n
end

local function GeneratePuzzle()
    local g = {}
    for r = 1, SIZE do
        g[r] = {}
        for c = 1, SIZE do
            g[r][c] = false
        end
    end
    local steps = math.random(5, 8)
    for _ = 1, steps do
        ToggleAt(g, math.random(1, SIZE), math.random(1, SIZE))
    end
    if CountLit(g) < 3 then
        ToggleAt(g, 3, 3)
        ToggleAt(g, 2, 4)
    end
    return g
end

local function Render()
    if not game.frame then
        return
    end
    local lit = 0
    for r = 1, SIZE do
        for c = 1, SIZE do
            local on = state.grid[r] and state.grid[r][c]
            local btn = cells[r][c]
            if on then
                lit = lit + 1
                btn.runeTex:SetTexture("Interface\\AddOns\\TaxiGames\\assets\\rune_on.png")
                btn:SetBackdropBorderColor(0.55, 0.92, 1.0, 1)
            else
                btn.runeTex:SetTexture("Interface\\AddOns\\TaxiGames\\assets\\rune_off.png")
                btn:SetBackdropBorderColor(0.24, 0.27, 0.34, 1)
            end
        end
    end

    local wasWon = state.won
    state.won = (lit == 0)
    if state.won and not wasWon then
        local stats = TG:GetStatsTable(game.id)
        stats.solved = (stats.solved or 0) + 1
    end
    ui.levelLabel:SetText("Puzzle #" .. state.level)
    if state.won then
        TG:SetStatusText("|cff55ee77All Lights Out! Solved in " .. state.moves .. " moves.|r")
        ui.nextBtn:Show()
    else
        TG:SetStatusText("Moves: " .. state.moves .. "  |  Lit: " .. lit)
        ui.nextBtn:Hide()
    end
end

local function OnCellClick(r, c)
    if state.won then
        return
    end
    ToggleAt(state.grid, r, c)
    state.moves = state.moves + 1
    local dirs = { {0,0}, {-1,0}, {1,0}, {0,-1}, {0,1} }
    for _, d in ipairs(dirs) do
        local nr, nc = r + d[1], c + d[2]
        if nr >= 1 and nr <= SIZE and nc >= 1 and nc <= SIZE then
            toggleAnims[nr .. "," .. nc] = 0
        end
    end
    Render()
end

function game:Create(parent)
    local f = CreateFrame("Frame", nil, parent)

    local levelLabel = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    levelLabel:SetPoint("TOP", f, "TOP", 0, -14)
    ui.levelLabel = levelLabel

    local boardSize = SIZE * CELL + (SIZE + 1) * GAP
    local board = CreateFrame("Frame", nil, f, "BackdropTemplate")
    board:SetSize(boardSize, boardSize)
    board:SetPoint("TOP", levelLabel, "BOTTOM", 0, -12)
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
            local btn = TG:CreateFlatButton(board, CELL, CELL, "")
            btn:SetPoint("TOPLEFT", board, "TOPLEFT", GAP + (c - 1) * (CELL + GAP), -GAP - (r - 1) * (CELL + GAP))
            local rTex = btn:CreateTexture(nil, "ARTWORK")
            rTex:SetPoint("TOPLEFT", btn, "TOPLEFT", 2, -2)
            rTex:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -2, 2)
            btn.runeTex = rTex
            btn:SetScript("OnClick", function()
                OnCellClick(r, c)
            end)
            cells[r][c] = btn
        end
    end

    local nextBtn = TG:CreateFlatButton(f, 120, 26, "Next Puzzle >", { 0.18, 0.42, 0.24 })
    nextBtn:SetPoint("TOP", board, "BOTTOM", 0, -16)
    nextBtn:SetScript("OnClick", function()
        state.level = state.level + 1
        state.moves = 0
        state.won = false
        state.grid = GeneratePuzzle(state.level)
        Render()
    end)
    nextBtn:Hide()
    ui.nextBtn = nextBtn

    local tip = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    tip:SetPoint("BOTTOM", f, "BOTTOM", 0, 10)
    tip:SetText("Click a rune to toggle it and its 4 neighbors. Turn all off!")

    f:SetScript("OnUpdate", function(_, elapsed)
        for key, t in pairs(toggleAnims) do
            t = t + elapsed
            local p = t / 0.14
            local r, c = key:match("^(%d+),(%d+)$")
            local btn = r and c and cells[tonumber(r)] and cells[tonumber(r)][tonumber(c)]
            if p >= 1 or not btn then
                toggleAnims[key] = nil
                if btn then btn:SetAlpha(1) end
            else
                toggleAnims[key] = t
                btn:SetAlpha(0.35 + 0.65 * p)
            end
        end
    end)

    return f
end

function game:Reset()
    state.level = 1
    state.moves = 0
    state.won = false
    state.grid = GeneratePuzzle(state.level)
    Render()
end

function game:LoadState(saved)
    if saved and saved.grid then
        state.grid = saved.grid
        state.moves = saved.moves or 0
        state.level = saved.level or 1
        state.won = saved.won or false
        Render()
    else
        self:Reset()
    end
end

function game:SaveState()
    return {
        inProgress = true,
        grid = TG.DeepCopy(state.grid),
        moves = state.moves,
        level = state.level,
        won = state.won,
    }
end

function game:GetStats()
    local stats = TG:GetStatsTable(self.id)
    local lit = 0
    for r = 1, SIZE do
        for c = 1, SIZE do
            if state.grid[r] and state.grid[r][c] then
                lit = lit + 1
            end
        end
    end
    return {
        { label = "Puzzle", value = "#" .. state.level },
        { label = "Moves", value = state.moves },
        { label = "Lights Lit", value = lit },
        { label = "Puzzles Solved", value = stats.solved or 0 },
    }
end

TG:RegisterGame(game)
