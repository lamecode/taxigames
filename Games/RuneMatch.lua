local _, TG = ...

local SIZE = 7
local CELL = 44
local GAP = 4
local NUM_COLORS = 6

local RUNE_STYLES = {
    [1] = { bg = { 0.85, 0.24, 0.24 }, sym = "*" }, -- Ruby
    [2] = { bg = { 0.24, 0.56, 0.92 }, sym = "+" }, -- Sapphire
    [3] = { bg = { 0.24, 0.80, 0.40 }, sym = "O" }, -- Emerald
    [4] = { bg = { 0.70, 0.34, 0.90 }, sym = "#" }, -- Amethyst
    [5] = { bg = { 0.92, 0.76, 0.20 }, sym = "^" }, -- Topaz
    [6] = { bg = { 0.16, 0.36, 0.96 }, sym = "%" }, -- Cobalt
}

local GEM_ICONS = {
    [1] = "Interface\\AddOns\\TaxiGames\\assets\\gem_1.png",
    [2] = "Interface\\AddOns\\TaxiGames\\assets\\gem_2.png",
    [3] = "Interface\\AddOns\\TaxiGames\\assets\\gem_3.png",
    [4] = "Interface\\AddOns\\TaxiGames\\assets\\gem_4.png",
    [5] = "Interface\\AddOns\\TaxiGames\\assets\\gem_5.png",
    [6] = "Interface\\AddOns\\TaxiGames\\assets\\gem_6.png",
}

local RACCOON_ICONS = {
    [1] = "Interface\\AddOns\\TaxiGames\\assets\\raccoon_1.png",
    [2] = "Interface\\AddOns\\TaxiGames\\assets\\raccoon_2.png",
    [3] = "Interface\\AddOns\\TaxiGames\\assets\\raccoon_3.png",
    [4] = "Interface\\AddOns\\TaxiGames\\assets\\raccoon_4.png",
    [5] = "Interface\\AddOns\\TaxiGames\\assets\\raccoon_5.png",
    [6] = "Interface\\AddOns\\TaxiGames\\assets\\raccoon_6.png",
}

local POWER_ICONS = {
    ROW  = "Interface\\AddOns\\TaxiGames\\assets\\saw_horizontal.png",
    COL  = "Interface\\AddOns\\TaxiGames\\assets\\saw_vertical.png",
    BOMB = "Interface\\AddOns\\TaxiGames\\assets\\tnt_bomb.png",
}

local game = {
    id = "rune_match",
    name = "Gem Crush Saga",
    description = "Match 3+ gems and trigger Chainsaw, TNT & Raccoon powerups.",
    tutorial = "Swap two adjacent gems to match 3 or more of the same color.\n\n" ..
               "Powerups:\n" ..
               "• Match 4: Chainsaw (clears an entire row or column along the arrows)\n" ..
               "• L or T Match: TNT Dynamite (3x3 explosion)\n" ..
               "• Match 5: Bandit Raccoon (recolors to the target gem & steals all gems of that color!)\n\n" ..
               "Tip: Enable Colorblind Mode in Options -> AddOns -> TaxiGames for symbols.",
}

local state = {
    grid = {}, -- grid[r][c] = { color = 1..5 (0 for COLOR bomb), power = nil|"ROW"|"COL"|"BOMB"|"COLOR" }
    score = 0,
    level = 1,
}

local selected = nil
local combo = 0
local lastSwap = nil -- { r1, c1, r2, c2 }
local cells = {}
local animTiles = {}
local anim = nil -- { mode = "SWAP"|"POP"|"FALL", elapsed = 0, duration = 0.14, ... }
local ui = {}

local function CellPos(r, c)
    return GAP + (c - 1) * (CELL + GAP), -GAP - (r - 1) * (CELL + GAP)
end

local function MakeOrb(color, power)
    return { color = color, power = power }
end

local function NormalizeGrid(g)
    for r = 1, SIZE do
        g[r] = g[r] or {}
        for c = 1, SIZE do
            if type(g[r][c]) == "number" then
                g[r][c] = (g[r][c] > 0) and MakeOrb(g[r][c], nil) or nil
            end
        end
    end
end

local function StyleOrbButton(btn, orb, isSelected)
    if not orb then
        btn:SetBackdropColor(0.08, 0.09, 0.12, 1)
        btn:SetBackdropBorderColor(0.20, 0.22, 0.28, 0.8)
        btn.label:SetText("")
        if btn.powerIcon then btn.powerIcon:Hide() end
        btn:SetAlpha(1)
        btn:SetSize(CELL, CELL)
        return
    end

    local cb = TG:IsColorblind()
    local text = ""
    local style = RUNE_STYLES[orb.color] or RUNE_STYLES[3]
    local iconPath
    local iconScale = 0.84

    if orb.power == "COLOR" then
        local cIdx = (orb.color and orb.color >= 1 and orb.color <= NUM_COLORS) and orb.color or 3
        local sc = RUNE_STYLES[cIdx]
        btn:SetBackdropColor(sc.bg[1] * 0.30, sc.bg[2] * 0.30, sc.bg[3] * 0.30, 1)
        btn:SetBackdropBorderColor(1.0, 0.88, 0.30, 1)
        iconPath = RACCOON_ICONS[cIdx]
        iconScale = 0.90
    elseif orb.power then
        btn:SetBackdropColor(style.bg[1] * 0.35, style.bg[2] * 0.35, style.bg[3] * 0.35, 1)
        if orb.power == "ROW" or orb.power == "COL" then
            btn:SetBackdropBorderColor(0.95, 0.95, 1.0, 1)
        else
            btn:SetBackdropBorderColor(1.0, 0.65, 0.15, 1)
        end
        iconPath = POWER_ICONS[orb.power]
        iconScale = 0.86
    else
        btn:SetBackdropColor(0.10, 0.11, 0.15, 0.92)
        btn:SetBackdropBorderColor(0.22, 0.25, 0.32, 0.9)
        iconPath = GEM_ICONS[orb.color] or GEM_ICONS[1]
        iconScale = 0.84
        if cb then
            text = style.sym
            btn.label:SetTextColor(1, 1, 1)
        end
    end

    if btn.powerIcon then
        if iconPath then
            btn.powerIcon:SetTexture(iconPath)
            btn.powerIcon:SetSize(CELL * iconScale, CELL * iconScale)
            btn.powerIcon:Show()
        else
            btn.powerIcon:Hide()
        end
    end

    if isSelected then
        btn:SetBackdropBorderColor(1, 0.95, 0.35, 1)
    end
    btn.label:SetText(text)
    btn:SetAlpha(1)
    btn:SetSize(CELL, CELL)
end

-- Find all horizontal and vertical runs >= 3, plus powerup spawn info
local function FindMatchGroups(g)
    local hGroups = {}
    local vGroups = {}
    local matched = {}
    for r = 1, SIZE do matched[r] = {} end

    for r = 1, SIZE do
        local c = 1
        while c <= SIZE do
            local orb = g[r][c]
            local col = orb and orb.color or 0
            local len = 1
            while col > 0 and c + len <= SIZE and g[r][c + len] and g[r][c + len].color == col do
                len = len + 1
            end
            if col > 0 and len >= 3 then
                local cellsList = {}
                for k = 0, len - 1 do
                    matched[r][c + k] = (matched[r][c + k] or 0) + 1
                    table.insert(cellsList, { r, c + k })
                end
                table.insert(hGroups, { color = col, len = len, cells = cellsList, dir = "H" })
            end
            c = c + len
        end
    end

    for c = 1, SIZE do
        local r = 1
        while r <= SIZE do
            local orb = g[r][c]
            local col = orb and orb.color or 0
            local len = 1
            while col > 0 and r + len <= SIZE and g[r + len][c] and g[r + len][c].color == col do
                len = len + 1
            end
            if col > 0 and len >= 3 then
                local cellsList = {}
                for k = 0, len - 1 do
                    matched[r + k][c] = (matched[r + k][c] or 0) + 1
                    table.insert(cellsList, { r + k, c })
                end
                table.insert(vGroups, { color = col, len = len, cells = cellsList, dir = "V" })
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
    return count, matched, hGroups, vGroups
end

local function HasValidMove(g)
    for r = 1, SIZE do
        for c = 1, SIZE do
            local o = g[r][c]
            if o and o.power then
                return true
            end
            if c < SIZE then
                local o2 = g[r][c + 1]
                if o2 and o2.power then return true end
                g[r][c], g[r][c + 1] = g[r][c + 1], g[r][c]
                local cnt = FindMatchGroups(g)
                g[r][c], g[r][c + 1] = g[r][c + 1], g[r][c]
                if cnt > 0 then return true end
            end
            if r < SIZE then
                local o2 = g[r + 1][c]
                if o and o2 and o.power and o2.power then return true end
                g[r][c], g[r + 1][c] = g[r + 1][c], g[r][c]
                local cnt = FindMatchGroups(g)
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
                local f1 = (c >= 3 and g[r][c - 1] and g[r][c - 2] and g[r][c - 1].color == g[r][c - 2].color) and g[r][c - 1].color or 0
                local f2 = (r >= 3 and g[r - 1][c] and g[r - 2][c] and g[r - 1][c].color == g[r - 2][c].color) and g[r - 1][c].color or 0
                local choices = {}
                for k = 1, NUM_COLORS do
                    if k ~= f1 and k ~= f2 then
                        table.insert(choices, k)
                    end
                end
                g[r][c] = MakeOrb(choices[math.random(1, #choices)], nil)
            end
        end
        if HasValidMove(g) then
            return g
        end
    end
    local g = {}
    for r = 1, SIZE do
        g[r] = {}
        for c = 1, SIZE do
            g[r][c] = MakeOrb(math.random(1, NUM_COLORS), nil)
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
            local isSel = (selected and selected[1] == r and selected[2] == c)
            StyleOrbButton(cells[r][c], state.grid[r] and state.grid[r][c], isSel)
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

local function HideAnimTiles()
    for i = 1, #animTiles do
        animTiles[i]:Hide()
    end
end

local StartPopAnim, StartFallAnim

-- Expand cleared cells by triggering any powerups caught in the clear
local function ExpandPowerups(clearMap)
    local queue = {}
    local triggered = {}
    for r = 1, SIZE do
        for c = 1, SIZE do
            if clearMap[r][c] and state.grid[r][c] and state.grid[r][c].power then
                table.insert(queue, { r, c })
            end
        end
    end

    local head = 1
    while head <= #queue do
        local pos = queue[head]
        head = head + 1
        local r, c = pos[1], pos[2]
        local key = r .. "," .. c
        if not triggered[key] then
            triggered[key] = true
            local orb = state.grid[r][c]
            if orb and orb.power then
                local function Mark(mr, mc)
                    if mr >= 1 and mr <= SIZE and mc >= 1 and mc <= SIZE then
                        if not clearMap[mr][mc] then
                            clearMap[mr][mc] = true
                            if state.grid[mr][mc] and state.grid[mr][mc].power then
                                table.insert(queue, { mr, mc })
                            end
                        end
                    end
                end

                if orb.power == "ROW" then
                    for cc = 1, SIZE do Mark(r, cc) end
                elseif orb.power == "COL" then
                    for rr = 1, SIZE do Mark(rr, c) end
                elseif orb.power == "BOMB" then
                    for dr = -1, 1 do
                        for dc = -1, 1 do
                            Mark(r + dr, c + dc)
                        end
                    end
                elseif orb.power == "COLOR" then
                    local targetColor = (orb.color and orb.color >= 1 and orb.color <= NUM_COLORS) and orb.color or math.random(1, NUM_COLORS)
                    for rr = 1, SIZE do
                        for cc = 1, SIZE do
                            if state.grid[rr][cc] and state.grid[rr][cc].color == targetColor then
                                Mark(rr, cc)
                            end
                        end
                    end
                end
            end
        end
    end
end

local function PickSpawnCell(groupCells)
    if lastSwap then
        for _, pt in ipairs(groupCells) do
            if (pt[1] == lastSwap[1] and pt[2] == lastSwap[2]) or (pt[1] == lastSwap[3] and pt[2] == lastSwap[4]) then
                return pt[1], pt[2]
            end
        end
    end
    local mid = groupCells[math.ceil(#groupCells / 2)]
    return mid[1], mid[2]
end

local function ProcessMatchesOrFinish()
    local cnt, matched, hGroups, vGroups = FindMatchGroups(state.grid)
    if cnt == 0 then
        anim = nil
        combo = 0
        lastSwap = nil
        if not HasValidMove(state.grid) then
            state.grid = GenerateBoard()
        end
        HideAnimTiles()
        Render()
        return
    end

    combo = combo + 1
    local clearMap = {}
    for r = 1, SIZE do
        clearMap[r] = {}
        for c = 1, SIZE do
            if matched[r][c] then
                clearMap[r][c] = true
            end
        end
    end

    -- Determine powerups to spawn
    local spawns = {} -- { {r, c, orb}, ... }
    local usedSpawn = {}

    -- L/T intersections (matched >= 2 times) -> BOMB
    for r = 1, SIZE do
        for c = 1, SIZE do
            if matched[r][c] and matched[r][c] >= 2 and state.grid[r][c] then
                local col = state.grid[r][c].color
                table.insert(spawns, { r, c, MakeOrb(col, "BOMB") })
                usedSpawn[r .. "," .. c] = true
            end
        end
    end

    for _, grp in ipairs(hGroups) do
        if grp.len >= 5 then
            local sr, sc = PickSpawnCell(grp.cells)
            if not usedSpawn[sr .. "," .. sc] then
                table.insert(spawns, { sr, sc, MakeOrb(grp.color, "COLOR") })
                usedSpawn[sr .. "," .. sc] = true
            end
        elseif grp.len == 4 then
            local sr, sc = PickSpawnCell(grp.cells)
            if not usedSpawn[sr .. "," .. sc] then
                table.insert(spawns, { sr, sc, MakeOrb(grp.color, "COL") })
                usedSpawn[sr .. "," .. sc] = true
            end
        end
    end

    for _, grp in ipairs(vGroups) do
        if grp.len >= 5 then
            local sr, sc = PickSpawnCell(grp.cells)
            if not usedSpawn[sr .. "," .. sc] then
                table.insert(spawns, { sr, sc, MakeOrb(grp.color, "COLOR") })
                usedSpawn[sr .. "," .. sc] = true
            end
        elseif grp.len == 4 then
            local sr, sc = PickSpawnCell(grp.cells)
            if not usedSpawn[sr .. "," .. sc] then
                table.insert(spawns, { sr, sc, MakeOrb(grp.color, "ROW") })
                usedSpawn[sr .. "," .. sc] = true
            end
        end
    end

    lastSwap = nil
    StartPopAnim(clearMap, spawns)
end

StartPopAnim = function(clearMap, spawns)
    ExpandPowerups(clearMap)

    local clearedCount = 0
    for r = 1, SIZE do
        for c = 1, SIZE do
            if clearMap[r][c] then
                clearedCount = clearedCount + 1
            end
        end
    end
    state.score = state.score + clearedCount * 10 * math.max(1, combo)
    Render()

    if not game.frame or not game.frame:IsShown() then
        for r = 1, SIZE do
            for c = 1, SIZE do
                if clearMap[r][c] then state.grid[r][c] = nil end
            end
        end
        if spawns then
            for _, sp in ipairs(spawns) do state.grid[sp[1]][sp[2]] = sp[3] end
        end
        StartFallAnim()
        return
    end

    local popList = {}
    for r = 1, SIZE do
        for c = 1, SIZE do
            if clearMap[r][c] and state.grid[r][c] then
                table.insert(popList, { r = r, c = c, orb = state.grid[r][c] })
            end
        end
    end

    anim = {
        mode = "POP",
        elapsed = 0,
        duration = 0.14,
        clearMap = clearMap,
        spawns = spawns or {},
        popList = popList,
    }
end

StartFallAnim = function()
    local fallList = {}
    for c = 1, SIZE do
        local writeR = SIZE
        for r = SIZE, 1, -1 do
            if state.grid[r][c] then
                local orb = state.grid[r][c]
                state.grid[writeR][c] = orb
                if writeR ~= r then
                    state.grid[r][c] = nil
                end
                table.insert(fallList, { fromR = r, toR = writeR, c = c, orb = orb })
                writeR = writeR - 1
            end
        end
        local spawnOffset = 1
        for r = writeR, 1, -1 do
            local orb = MakeOrb(math.random(1, NUM_COLORS), nil)
            state.grid[r][c] = orb
            table.insert(fallList, { fromR = 1 - spawnOffset, toR = r, c = c, orb = orb })
            spawnOffset = spawnOffset + 1
        end
    end

    if not game.frame or not game.frame:IsShown() then
        ProcessMatchesOrFinish()
        return
    end

    -- Hide background cells during fall; draw moving tiles in animTiles
    for r = 1, SIZE do
        for c = 1, SIZE do
            StyleOrbButton(cells[r][c], nil, false)
        end
    end
    HideAnimTiles()
    local items = {}
    for i, fItem in ipairs(fallList) do
        local at = animTiles[i]
        if at then
            local sx, sy = CellPos(fItem.fromR, fItem.c)
            local ex, ey = CellPos(fItem.toR, fItem.c)
            StyleOrbButton(at, fItem.orb, false)
            at:ClearAllPoints()
            at:SetPoint("TOPLEFT", ui.board, "TOPLEFT", sx, sy)
            at:Show()
            items[i] = { frame = at, sx = sx, sy = sy, ex = ex, ey = ey }
        end
    end

    anim = {
        mode = "FALL",
        elapsed = 0,
        duration = 0.18,
        items = items,
    }
end

local function FinishAnim()
    if not anim then
        return
    end
    local cur = anim
    anim = nil
    HideAnimTiles()

    if cur.mode == "SWAP" then
        if cur.revert then
            state.grid[cur.r1][cur.c1], state.grid[cur.r2][cur.c2] = state.grid[cur.r2][cur.c2], state.grid[cur.r1][cur.c1]
            Render()
        elseif cur.specialClear then
            combo = 1
            StartPopAnim(cur.specialClear, nil)
        else
            ProcessMatchesOrFinish()
        end
    elseif cur.mode == "POP" then
        for r = 1, SIZE do
            for c = 1, SIZE do
                if cur.clearMap[r][c] then
                    state.grid[r][c] = nil
                end
            end
        end
        for _, sp in ipairs(cur.spawns) do
            state.grid[sp[1]][sp[2]] = sp[3]
        end
        StartFallAnim()
    elseif cur.mode == "FALL" then
        ProcessMatchesOrFinish()
    end
end

local function TrySwap(r1, c1, r2, c2)
    local o1 = state.grid[r1][c1]
    local o2 = state.grid[r2][c2]
    if not o1 or not o2 then return end

    state.grid[r1][c1], state.grid[r2][c2] = o2, o1
    lastSwap = { r1, c1, r2, c2 }

    local specialClear = nil
    if o1.power == "COLOR" and o2.power == "COLOR" then
        specialClear = {}
        for r = 1, SIZE do
            specialClear[r] = {}
            for c = 1, SIZE do specialClear[r][c] = true end
        end
    elseif o1.power == "COLOR" or o2.power == "COLOR" then
        local racOrb = (o1.power == "COLOR") and o1 or o2
        local otherOrb = (o1.power == "COLOR") and o2 or o1
        local targetColor = (otherOrb.color and otherOrb.color >= 1 and otherOrb.color <= NUM_COLORS) and otherOrb.color or 3
        racOrb.color = targetColor -- Recolor raccoon mask & bag to the color it destroys!
        specialClear = {}
        for r = 1, SIZE do
            specialClear[r] = {}
            for c = 1, SIZE do
                if (r == r1 and c == c1) or (r == r2 and c == c2) or (state.grid[r][c] and state.grid[r][c].color == targetColor) then
                    specialClear[r][c] = true
                end
            end
        end
    elseif o1.power or o2.power then
        specialClear = {}
        for r = 1, SIZE do specialClear[r] = {} end
        if o1.power then specialClear[r2][c2] = true end
        if o2.power then specialClear[r1][c1] = true end
    end

    local isValid = (specialClear ~= nil) or (FindMatchGroups(state.grid) > 0)

    -- Animate swap
    StyleOrbButton(cells[r1][c1], nil, false)
    StyleOrbButton(cells[r2][c2], nil, false)
    HideAnimTiles()

    local x1, y1 = CellPos(r1, c1)
    local x2, y2 = CellPos(r2, c2)
    StyleOrbButton(animTiles[1], o1, false)
    animTiles[1]:ClearAllPoints()
    animTiles[1]:SetPoint("TOPLEFT", ui.board, "TOPLEFT", x1, y1)
    animTiles[1]:Show()

    StyleOrbButton(animTiles[2], o2, false)
    animTiles[2]:ClearAllPoints()
    animTiles[2]:SetPoint("TOPLEFT", ui.board, "TOPLEFT", x2, y2)
    animTiles[2]:Show()

    anim = {
        mode = "SWAP",
        elapsed = 0,
        duration = 0.13,
        r1 = r1, c1 = c1, r2 = r2, c2 = c2,
        x1 = x1, y1 = y1, x2 = x2, y2 = y2,
        revert = not isValid,
        specialClear = specialClear,
    }
end

local function OnCellClick(r, c)
    if anim then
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
        if state.grid[r][c] and state.grid[r][c].power then
            combo = 1
            local clearMap = {}
            for rr = 1, SIZE do clearMap[rr] = {} end
            clearMap[r][c] = true
            StartPopAnim(clearMap, nil)
        else
            Render()
        end
        return
    end

    local dist = math.abs(sr - r) + math.abs(sc - c)
    if dist ~= 1 then
        selected = { r, c }
        Render()
        return
    end

    selected = nil
    combo = 0
    TrySwap(sr, sc, r, c)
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
    board:SetClipsChildren(true)
    ui.board = board

    for r = 1, SIZE do
        cells[r] = {}
        for c = 1, SIZE do
            local btn = TG:CreateFlatButton(board, CELL, CELL, "")
            btn:SetPoint("TOPLEFT", board, "TOPLEFT", GAP + (c - 1) * (CELL + GAP), -GAP - (r - 1) * (CELL + GAP))
            btn.label:SetFontObject("GameFontNormalLarge")
            local pIcon = btn:CreateTexture(nil, "OVERLAY")
            pIcon:SetSize(CELL * 0.8, CELL * 0.8)
            pIcon:SetPoint("CENTER")
            pIcon:Hide()
            btn.powerIcon = pIcon
            btn:SetScript("OnClick", function()
                OnCellClick(r, c)
            end)
            cells[r][c] = btn
        end
    end

    for i = 1, SIZE * SIZE do
        local at = CreateFrame("Frame", nil, board, "BackdropTemplate")
        at:SetSize(CELL, CELL)
        at:SetFrameLevel(board:GetFrameLevel() + 3)
        at:SetBackdrop({
            bgFile = "Interface\\Buttons\\WHITE8X8",
            edgeFile = "Interface\\Buttons\\WHITE8X8",
            edgeSize = 1,
        })
        local lbl = at:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        lbl:SetPoint("CENTER")
        at.label = lbl
        local pIcon = at:CreateTexture(nil, "OVERLAY")
        pIcon:SetSize(CELL * 0.8, CELL * 0.8)
        pIcon:SetPoint("CENTER")
        pIcon:Hide()
        at.powerIcon = pIcon
        at:Hide()
        animTiles[i] = at
    end

    local nextBtn = TG:CreateFlatButton(f, 110, 24, "Next Level >", { 0.18, 0.34, 0.46 })
    nextBtn:SetPoint("TOP", board, "BOTTOM", 0, -10)
    nextBtn:SetScript("OnClick", function()
        anim = nil
        HideAnimTiles()
        selected = nil
        combo = 0
        state.level = state.level + 1
        state.grid = GenerateBoard()
        Render()
    end)

    local tip = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    tip:SetPoint("BOTTOM", f, "BOTTOM", 0, 6)
    tip:SetText("Swap adjacent orbs. Match 4 = Line Blaster, 5 or L/T = Bomb!")

    f:SetScript("OnUpdate", function(_, elapsed)
        if not anim then
            return
        end
        anim.elapsed = anim.elapsed + elapsed
        local t = anim.elapsed / anim.duration
        if t >= 1 then
            FinishAnim()
            return
        end
        local ease = 1 - (1 - t) * (1 - t)

        if anim.mode == "SWAP" then
            local ax = anim.x1 + (anim.x2 - anim.x1) * ease
            local ay = anim.y1 + (anim.y2 - anim.y1) * ease
            local bx = anim.x2 + (anim.x1 - anim.x2) * ease
            local by = anim.y2 + (anim.y1 - anim.y2) * ease
            animTiles[1]:ClearAllPoints()
            animTiles[1]:SetPoint("TOPLEFT", board, "TOPLEFT", ax, ay)
            animTiles[2]:ClearAllPoints()
            animTiles[2]:SetPoint("TOPLEFT", board, "TOPLEFT", bx, by)
        elseif anim.mode == "POP" then
            local alpha = 1 - ease
            local sz = math.max(8, CELL * (1 - ease * 0.45))
            for _, p in ipairs(anim.popList) do
                local btn = cells[p.r][p.c]
                btn:SetAlpha(alpha)
                btn:SetSize(sz, sz)
                if btn.powerIcon and btn.powerIcon:IsShown() then
                    btn.powerIcon:SetSize(sz * 0.8, sz * 0.8)
                end
            end
        elseif anim.mode == "FALL" then
            for i = 1, #anim.items do
                local item = anim.items[i]
                local x = item.sx + (item.ex - item.sx) * ease
                local y = item.sy + (item.ey - item.sy) * ease
                item.frame:ClearAllPoints()
                item.frame:SetPoint("TOPLEFT", board, "TOPLEFT", x, y)
            end
        end
    end)

    return f
end

function game:Refresh()
    Render()
end

function game:OnHide()
    while anim do
        FinishAnim()
    end
end

function game:Reset()
    anim = nil
    HideAnimTiles()
    selected = nil
    combo = 0
    state.score = 0
    state.level = 1
    state.grid = GenerateBoard()
    Render()
end

function game:LoadState(saved)
    anim = nil
    HideAnimTiles()
    selected = nil
    combo = 0
    if saved and saved.grid then
        state.grid = saved.grid
        NormalizeGrid(state.grid)
        state.score = saved.score or 0
        state.level = saved.level or 1
        Render()
    else
        self:Reset()
    end
end

function game:SaveState()
    while anim do
        FinishAnim()
    end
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
