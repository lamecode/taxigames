local _, TG = ...

local SIZE = 7
local CELL = 44
local GAP = 4
local NUM_COLORS = 5

local RUNE_STYLES = {
    [1] = { bg = { 0.85, 0.24, 0.24 }, sym = "*" }, -- Ruby
    [2] = { bg = { 0.24, 0.56, 0.92 }, sym = "+" }, -- Sapphire
    [3] = { bg = { 0.24, 0.80, 0.40 }, sym = "O" }, -- Emerald
    [4] = { bg = { 0.70, 0.34, 0.90 }, sym = "#" }, -- Amethyst
    [5] = { bg = { 0.92, 0.76, 0.20 }, sym = "^" }, -- Topaz
}

local game = {
    id = "rune_match",
    name = "Runelocked Match",
    description = "Click two adjacent orbs to match 3+ of the same color.",
}

local state = {
    grid = {},
    score = 0,
    level = 1,
}

local selected = nil
local cascading = false
local cascadeTimer = 0
local combo = 0
local cells = {}
local ui = {}

local function FindMatches(g)
    local matched = {}
    for r = 1, SIZE do
        matched[r] = {}
    end

    -- Horizontal
    for r = 1, SIZE do
        local c = 1
        while c <= SIZE do
            local col = g[r][c]
            local len = 1
            while c + len <= SIZE and g[r][c + len] == col and col ~= 0 do
                len = len + 1
            end
            if col ~= 0 and len >= 3 then
                for k = 0, len - 1 do
                    matched[r][c + k] = true
                end
            end
            c = c + len
        end
    end

    -- Vertical
    for c = 1, SIZE do
        local r = 1
        while r <= SIZE do
            local col = g[r][c]
            local len = 1
            while r + len <= SIZE and g[r + len][c] == col and col ~= 0 do
                len = len + 1
            end
            if col ~= 0 and len >= 3 then
                for k = 0, len - 1 do
                    matched[r + k][c] = true
                end
            end
            r = r + len
        end
    end

    local count = 0
    for r = 1, SIZE do
        for c = 1, SIZE do
            if matched[r][c] then
                count = count + 1
            end
        end
    end
    return count, matched
end

local function HasValidMove(g)
    for r = 1, SIZE do
        for c = 1, SIZE do
            if c < SIZE then
                g[r][c], g[r][c + 1] = g[r][c + 1], g[r][c]
                local cnt = FindMatches(g)
                g[r][c], g[r][c + 1] = g[r][c + 1], g[r][c]
                if cnt > 0 then return true end
            end
            if r < SIZE then
                g[r][c], g[r + 1][c] = g[r + 1][c], g[r][c]
                local cnt = FindMatches(g)
                g[r][c], g[r + 1][c] = g[r + 1][c], g[r][c]
                if cnt > 0 then return true end
            end
        end
    end
    return false
end

local function GenerateBoard()
    for _ = 1, 30 do
        local g = {}
        for r = 1, SIZE do
            g[r] = {}
            for c = 1, SIZE do
                local forbidden1 = (c >= 3 and g[r][c - 1] == g[r][c - 2]) and g[r][c - 1] or 0
                local forbidden2 = (r >= 3 and g[r - 1][c] == g[r - 2][c]) and g[r - 1][c] or 0
                local choices = {}
                for k = 1, NUM_COLORS do
                    if k ~= forbidden1 and k ~= forbidden2 then
                        table.insert(choices, k)
                    end
                end
                g[r][c] = choices[math.random(1, #choices)]
            end
        end
        if HasValidMove(g) then
            return g
        end
    end
    -- Fallback
    local g = {}
    for r = 1, SIZE do
        g[r] = {}
        for c = 1, SIZE do
            g[r][c] = math.random(1, NUM_COLORS)
        end
    end
    return g
end

local function Render()
    if not game.frame then
        return
    end
    for r = 1, SIZE do
        for c = 1, SIZE do
            local btn = cells[r][c]
            local v = state.grid[r] and state.grid[r][c] or 0
            local style = RUNE_STYLES[v]
            if style then
                btn:SetBackdropColor(style.bg[1], style.bg[2], style.bg[3], 1)
                btn.label:SetText(style.sym)
            else
                btn:SetBackdropColor(0.08, 0.09, 0.12, 1)
                btn.label:SetText("")
            end
            if selected and selected[1] == r and selected[2] == c then
                btn:SetBackdropBorderColor(1, 0.95, 0.35, 1)
            else
                btn:SetBackdropBorderColor(0.22, 0.25, 0.32, 0.9)
            end
        end
    end

    local stats = TG:GetStatsTable(game.id)
    if state.score > (stats.topScore or 0) then
        stats.topScore = state.score
    end
    if combo > (stats.bestCombo or 0) then
        stats.bestCombo = combo
    end

    ui.levelText:SetText("Level " .. state.level)
    if combo > 1 then
        TG:SetStatusText("Score: " .. state.score .. "  |  Combo x" .. combo .. "!")
    else
        TG:SetStatusText("Score: " .. state.score)
    end
end

local function ApplyGravityAndRefill()
    for c = 1, SIZE do
        local writeR = SIZE
        for r = SIZE, 1, -1 do
            if state.grid[r][c] ~= 0 then
                state.grid[writeR][c] = state.grid[r][c]
                if writeR ~= r then
                    state.grid[r][c] = 0
                end
                writeR = writeR - 1
            end
        end
        for r = writeR, 1, -1 do
            state.grid[r][c] = math.random(1, NUM_COLORS)
        end
    end
end

local function ResolveStep()
    local cnt, matched = FindMatches(state.grid)
    if cnt == 0 then
        cascading = false
        combo = 0
        if not HasValidMove(state.grid) then
            state.grid = GenerateBoard()
        end
        Render()
        return
    end

    combo = combo + 1
    state.score = state.score + cnt * 10 * combo
    for r = 1, SIZE do
        for c = 1, SIZE do
            if matched[r][c] then
                state.grid[r][c] = 0
            end
        end
    end
    ApplyGravityAndRefill()
    Render()
    cascadeTimer = 0
    cascading = true
end

local function OnCellClick(r, c)
    if cascading then
        return
    end
    if not selected then
        selected = { r, c }
        Render()
        return
    end
    local sr, sc = selected[1], selected[2]
    if sr == r and sc == c then
        selected = nil
        Render()
        return
    end

    local dist = math.abs(sr - r) + math.abs(sc - c)
    if dist ~= 1 then
        selected = { r, c }
        Render()
        return
    end

    -- Swap
    state.grid[sr][sc], state.grid[r][c] = state.grid[r][c], state.grid[sr][sc]
    local cnt = FindMatches(state.grid)
    if cnt > 0 then
        selected = nil
        combo = 0
        ResolveStep()
    else
        -- Swap back if no match
        state.grid[sr][sc], state.grid[r][c] = state.grid[r][c], state.grid[sr][sc]
        selected = nil
        Render()
    end
end

function game:Create(parent)
    local f = CreateFrame("Frame", nil, parent)

    local levelText = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    levelText:SetPoint("TOP", f, "TOP", 0, -10)
    ui.levelText = levelText

    local boardSize = SIZE * CELL + (SIZE + 1) * GAP
    local board = CreateFrame("Frame", nil, f, "BackdropTemplate")
    board:SetSize(boardSize, boardSize)
    board:SetPoint("TOP", levelText, "BOTTOM", 0, -6)
    board:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        edgeSize = 1,
    })
    board:SetBackdropColor(0.05, 0.06, 0.09, 1)
    board:SetBackdropBorderColor(0.32, 0.35, 0.44, 1)

    for r = 1, SIZE do
        cells[r] = {}
        for c = 1, SIZE do
            local btn = TG:CreateFlatButton(board, CELL, CELL, "")
            btn:SetPoint("TOPLEFT", board, "TOPLEFT", GAP + (c - 1) * (CELL + GAP), -GAP - (r - 1) * (CELL + GAP))
            btn.label:SetFontObject("GameFontNormalLarge")
            btn:SetScript("OnClick", function()
                OnCellClick(r, c)
            end)
            cells[r][c] = btn
        end
    end

    local nextBtn = TG:CreateFlatButton(f, 110, 24, "Next Level >", { 0.18, 0.34, 0.46 })
    nextBtn:SetPoint("TOP", board, "BOTTOM", 0, -10)
    nextBtn:SetScript("OnClick", function()
        selected = nil
        cascading = false
        state.level = state.level + 1
        state.grid = GenerateBoard()
        Render()
    end)

    local tip = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    tip:SetPoint("BOTTOM", f, "BOTTOM", 0, 6)
    tip:SetText("Click two adjacent orbs to swap and match 3+ of the same color.")

    f:SetScript("OnUpdate", function(_, elapsed)
        if not cascading then
            return
        end
        cascadeTimer = cascadeTimer + elapsed
        if cascadeTimer >= 0.18 then
            cascadeTimer = 0
            ResolveStep()
        end
    end)

    return f
end

function game:Reset()
    selected = nil
    cascading = false
    combo = 0
    state.score = 0
    state.level = 1
    state.grid = GenerateBoard()
    Render()
end

function game:LoadState(saved)
    selected = nil
    cascading = false
    combo = 0
    if saved and saved.grid then
        state.grid = saved.grid
        state.score = saved.score or 0
        state.level = saved.level or 1
        Render()
    else
        self:Reset()
    end
end

function game:SaveState()
    return {
        inProgress = true,
        grid = TG.DeepCopy(state.grid),
        score = state.score,
        level = state.level,
    }
end

function game:GetStats()
    local stats = TG:GetStatsTable(self.id)
    return {
        { label = "Level", value = "#" .. state.level },
        { label = "Score", value = state.score },
        { label = "Top Score", value = stats.topScore or 0 },
        { label = "Best Combo", value = "x" .. (stats.bestCombo or 1) },
    }
end

TG:RegisterGame(game)
