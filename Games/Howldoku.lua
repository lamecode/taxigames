local _, TG = ...

local SIZE = 7
local CELL = 46
local GAP = 2

local REGION_COLORS = {
    [1] = { 0.72, 0.28, 0.28 }, -- Crimson
    [2] = { 0.28, 0.50, 0.80 }, -- Cobalt
    [3] = { 0.28, 0.68, 0.40 }, -- Emerald
    [4] = { 0.78, 0.64, 0.24 }, -- Amber
    [5] = { 0.58, 0.34, 0.74 }, -- Violet
    [6] = { 0.26, 0.66, 0.68 }, -- Teal
    [7] = { 0.72, 0.44, 0.26 }, -- Copper
}

local WOLF_ICONS = {}
for i = 1, 7 do
    WOLF_ICONS[i] = "Interface\\AddOns\\TaxiGames\\assets\\wolf_" .. i .. ".png"
end

local game = {
    id = "howldoku",
    name = "Howldoku",
    description = "1 wolf per row, column & color region. Wolves cannot touch!",
    tutorial = "Place 1 wolf in every row, column, and colored region (7 total).\n\n" ..
               "Rules:\n" ..
               "• Each row, column, and colored territory holds exactly 1 wolf.\n" ..
               "• Wolves cannot touch each other horizontally, vertically, or diagonally!\n\n" ..
               "Controls:\n" ..
               "• Left-click: Cycle Empty -> X (mark impossible) -> Wolf\n" ..
               "• Right-click: Place or remove a Wolf directly.",
}

-- marks[r][c]: 0 = empty, 1 = X, 2 = Wolf
local state = {
    regions = {},
    marks = {},
    level = 1,
    won = false,
}

local cells = {}
local popAnims = {}
local winPulse = 0
local ui = {}

local function GenerateWolfPlacement(n)
    local cols = {}
    local usedCol = {}

    local function Backtrack(r)
        if r > n then return true end
        local order = {}
        for c = 1, n do table.insert(order, c) end
        for i = n, 2, -1 do
            local j = math.random(1, i)
            order[i], order[j] = order[j], order[i]
        end
        for _, c in ipairs(order) do
            if not usedCol[c] then
                local touchesPrev = (r > 1 and math.abs(cols[r - 1] - c) <= 1)
                if not touchesPrev then
                    cols[r] = c
                    usedCol[c] = true
                    if Backtrack(r + 1) then return true end
                    usedCol[c] = false
                end
            end
        end
        return false
    end

    if Backtrack(1) then
        return cols
    end
    return { 1, 3, 5, 7, 2, 4, 6 }
end

local function GeneratePuzzle()
    local wolfCols = GenerateWolfPlacement(SIZE)
    local regions = {}
    local queues = {}
    for r = 1, SIZE do
        regions[r] = {}
        for c = 1, SIZE do regions[r][c] = 0 end
    end

    for r = 1, SIZE do
        local c = wolfCols[r]
        regions[r][c] = r
        queues[r] = { { r, c } }
    end

    local remaining = SIZE * SIZE - SIZE
    local dirs = { {-1,0}, {1,0}, {0,-1}, {0,1} }

    while remaining > 0 do
        local regOrder = {}
        for i = 1, SIZE do table.insert(regOrder, i) end
        for i = SIZE, 2, -1 do
            local j = math.random(1, i)
            regOrder[i], regOrder[j] = regOrder[j], regOrder[i]
        end
        local progressed = false
        for _, rid in ipairs(regOrder) do
            local frontier = {}
            for _, pt in ipairs(queues[rid]) do
                for _, d in ipairs(dirs) do
                    local nr, nc = pt[1] + d[1], pt[2] + d[2]
                    if nr >= 1 and nr <= SIZE and nc >= 1 and nc <= SIZE and regions[nr][nc] == 0 then
                        table.insert(frontier, { nr, nc })
                    end
                end
            end
            if #frontier > 0 then
                local pick = frontier[math.random(1, #frontier)]
                regions[pick[1]][pick[2]] = rid
                table.insert(queues[rid], pick)
                remaining = remaining - 1
                progressed = true
                if remaining == 0 then break end
            end
        end
        if not progressed then break end
    end

    local marks = {}
    for r = 1, SIZE do
        marks[r] = {}
        for c = 1, SIZE do marks[r][c] = 0 end
    end
    return regions, marks
end

local function EvaluateWolves()
    local wolves = {}
    local conflicts = {}
    for r = 1, SIZE do
        for c = 1, SIZE do
            if state.marks[r] and state.marks[r][c] == 2 then
                local reg = state.regions[r] and state.regions[r][c] or 1
                table.insert(wolves, { r = r, c = c, reg = reg })
            end
        end
    end

    for i = 1, #wolves do
        for j = i + 1, #wolves do
            local a, b = wolves[i], wolves[j]
            local bad = (a.r == b.r) or (a.c == b.c) or (a.reg == b.reg)
                     or (math.abs(a.r - b.r) <= 1 and math.abs(a.c - b.c) <= 1)
            if bad then
                conflicts[a.r .. "," .. a.c] = true
                conflicts[b.r .. "," .. b.c] = true
            end
        end
    end

    local conflictCount = 0
    for _ in pairs(conflicts) do conflictCount = conflictCount + 1 end
    local won = (#wolves == SIZE and conflictCount == 0)
    return #wolves, conflicts, won
end

local function Render()
    if not game.frame then return end

    local wolfCount, conflicts, won = EvaluateWolves()
    local wasWon = state.won
    state.won = won
    if state.won and not wasWon then
        local stats = TG:GetStatsTable(game.id)
        stats.solved = (stats.solved or 0) + 1
    end

    for r = 1, SIZE do
        for c = 1, SIZE do
            local btn = cells[r][c]
            local rid = (state.regions[r] and state.regions[r][c]) or 1
            local col = REGION_COLORS[rid] or REGION_COLORS[1]
            local m = (state.marks[r] and state.marks[r][c]) or 0
            local isBad = conflicts[r .. "," .. c]

            btn:SetBackdropColor(col[1] * 0.52, col[2] * 0.52, col[3] * 0.52, 1)

            if m == 2 then
                btn.icon:SetTexture(WOLF_ICONS[rid] or WOLF_ICONS[1])
                btn.icon:Show()
                btn.label:SetText("")
            elseif m == 1 then
                btn.icon:Hide()
                btn.label:SetText("X")
                btn.label:SetTextColor(0.85, 0.85, 0.90, 0.70)
            else
                btn.icon:Hide()
                btn.label:SetText("")
            end

            if isBad then
                btn:SetBackdropBorderColor(1.0, 0.25, 0.25, 1)
            elseif state.won and m == 2 then
                btn:SetBackdropBorderColor(0.35, 0.95, 0.55, 1)
            else
                btn:SetBackdropBorderColor(col[1] * 0.95, col[2] * 0.95, col[3] * 0.95, 0.9)
            end
        end
    end

    ui.levelText:SetText("Level " .. state.level .. " (" .. SIZE .. "x" .. SIZE .. ")")
    if state.won then
        TG:SetStatusText("|cff55ee77Howldoku Solved! All 7 wolves placed!|r")
        ui.nextBtn:Show()
    else
        TG:SetStatusText("Wolves: " .. wolfCount .. " / " .. SIZE)
        ui.nextBtn:Hide()
    end
end

local function OnCellClick(r, c, button)
    if state.won then return end
    if button == "RightButton" then
        state.marks[r][c] = (state.marks[r][c] == 2) and 0 or 2
    else
        -- Cycle: Empty (0) -> X (1) -> Wolf (2) -> Empty (0)
        state.marks[r][c] = (state.marks[r][c] + 1) % 3
    end
    if state.marks[r][c] == 2 then
        popAnims[r .. "," .. c] = 0
    end
    Render()
end

function game:Create(parent)
    local f = CreateFrame("Frame", nil, parent)

    local levelText = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    levelText:SetPoint("TOP", f, "TOP", 0, -10)
    ui.levelText = levelText

    local boardSize = SIZE * CELL + (SIZE + 1) * GAP
    local board = CreateFrame("Frame", nil, f, "BackdropTemplate")
    board:SetSize(boardSize, boardSize)
    board:SetPoint("TOP", levelText, "BOTTOM", 0, -8)
    board:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        edgeSize = 1,
    })
    board:SetBackdropColor(0.04, 0.05, 0.07, 1)
    board:SetBackdropBorderColor(0.55, 0.45, 0.25, 1)

    for r = 1, SIZE do
        cells[r] = {}
        for c = 1, SIZE do
            local btn = TG:CreateFlatButton(board, CELL, CELL, "")
            btn:SetPoint("TOPLEFT", board, "TOPLEFT", GAP + (c - 1) * (CELL + GAP), -GAP - (r - 1) * (CELL + GAP))
            btn.label:SetFontObject("GameFontNormalLarge")
            local tex = btn:CreateTexture(nil, "OVERLAY")
            tex:SetSize(CELL - 8, CELL - 8)
            tex:SetPoint("CENTER")
            tex:Hide()
            btn.icon = tex
            btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            btn:SetScript("OnClick", function(_, button) OnCellClick(r, c, button) end)
            cells[r][c] = btn
        end
    end

    local clearBtn = TG:CreateFlatButton(f, 96, 24, "Clear Marks")
    clearBtn:SetPoint("TOPLEFT", board, "BOTTOMLEFT", 0, -10)
    clearBtn:SetScript("OnClick", function()
        for r = 1, SIZE do
            for c = 1, SIZE do state.marks[r][c] = 0 end
        end
        state.won = false
        Render()
    end)

    local nextBtn = TG:CreateFlatButton(f, 106, 24, "Next Level >", { 0.18, 0.42, 0.24 })
    nextBtn:SetPoint("TOPRIGHT", board, "BOTTOMRIGHT", 0, -10)
    nextBtn:SetScript("OnClick", function()
        state.level = state.level + 1
        state.won = false
        state.regions, state.marks = GeneratePuzzle()
        Render()
    end)
    nextBtn:Hide()
    ui.nextBtn = nextBtn

    local tip = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    tip:SetPoint("BOTTOM", f, "BOTTOM", 0, 6)
    tip:SetText("Left-click: Empty -> X -> Wolf | Right-click: Wolf. No touching!")

    f:SetScript("OnUpdate", function(_, elapsed)
        for key, t in pairs(popAnims) do
            t = t + elapsed
            local p = t / 0.14
            local r, c = key:match("^(%d+),(%d+)$")
            local btn = r and c and cells[tonumber(r)] and cells[tonumber(r)][tonumber(c)]
            if p >= 1 or not btn then
                popAnims[key] = nil
                if btn then btn.icon:SetAlpha(1) end
            else
                popAnims[key] = t
                btn.icon:SetAlpha(p)
            end
        end
        if state.won then
            winPulse = winPulse + elapsed
            local p = 0.5 + 0.5 * math.sin(winPulse * 5)
            for r = 1, SIZE do
                for c = 1, SIZE do
                    if state.marks[r][c] == 2 then
                        local sz = (CELL - 8) + 4 * p
                        cells[r][c].icon:SetSize(sz, sz)
                    end
                end
            end
        end
    end)

    return f
end

function game:Reset()
    state.level = 1
    state.won = false
    state.regions, state.marks = GeneratePuzzle()
    Render()
end

function game:LoadState(saved)
    if saved and saved.regions and #saved.regions == SIZE and saved.marks then
        state.regions = saved.regions
        state.marks = saved.marks
        state.level = saved.level or 1
        state.won = saved.won or false
        Render()
    else
        self:Reset()
    end
end

function game:SaveState()
    return {
        inProgress = not state.won,
        regions = TG.DeepCopy(state.regions),
        marks = TG.DeepCopy(state.marks),
        level = state.level,
        won = state.won,
    }
end

function game:GetStats()
    local stats = TG:GetStatsTable(self.id)
    local wolfCount = EvaluateWolves()
    return {
        { label = "Level", value = "#" .. state.level },
        { label = "Wolves Placed", value = wolfCount .. " / " .. SIZE },
        { label = "Packs Solved", value = stats.solved or 0 },
    }
end

TG:RegisterGame(game)
