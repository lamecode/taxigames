local _, TG = ...

local SIZE = 4
local TILE_SIZE = 74
local GAP = 6

local TILE_COLORS = {
    [0]    = { bg = { 0.14, 0.15, 0.20 }, fg = { 0.5, 0.5, 0.5 } },
    [2]    = { bg = { 0.28, 0.30, 0.36 }, fg = { 0.95, 0.95, 0.95 } },
    [4]    = { bg = { 0.34, 0.33, 0.26 }, fg = { 0.98, 0.95, 0.85 } },
    [8]    = { bg = { 0.78, 0.45, 0.22 }, fg = { 1, 1, 1 } },
    [16]   = { bg = { 0.84, 0.36, 0.20 }, fg = { 1, 1, 1 } },
    [32]   = { bg = { 0.85, 0.25, 0.22 }, fg = { 1, 1, 1 } },
    [64]   = { bg = { 0.82, 0.16, 0.16 }, fg = { 1, 1, 1 } },
    [128]  = { bg = { 0.82, 0.68, 0.22 }, fg = { 1, 1, 1 } },
    [256]  = { bg = { 0.86, 0.72, 0.18 }, fg = { 1, 1, 1 } },
    [512]  = { bg = { 0.90, 0.76, 0.14 }, fg = { 1, 1, 1 } },
    [1024] = { bg = { 0.55, 0.32, 0.85 }, fg = { 1, 1, 1 } },
    [2048] = { bg = { 0.25, 0.78, 0.88 }, fg = { 1, 1, 1 } },
}

local game = {
    id = "game_2048",
    name = "2048",
    description = "Slide and merge matching numbers to reach 2048.",
    tutorial = "Slide all tiles in one direction; matching numbers merge into their sum!\n\n" ..
               "Controls:\n" ..
               "• Swipe with your mouse on the board, click the arrow buttons, or use WASD / Arrow Keys.",
}

local state = {
    grid = {},
    score = 0,
    best = 0,
    won = false,
    gameOver = false,
}

local tiles = {}
local animTiles = {}
local activeAnims = {}
local animating = false
local animElapsed = 0
local ANIM_DURATION = 0.12
local ui = {}
local dragStartX, dragStartY

local function CellPos(r, c)
    return GAP + (c - 1) * (TILE_SIZE + GAP), -GAP - (r - 1) * (TILE_SIZE + GAP)
end

local function ApplyTileStyle(t, v)
    local col = TILE_COLORS[v] or TILE_COLORS[2048]
    t:SetBackdropColor(col.bg[1], col.bg[2], col.bg[3], 1)
    if v > 0 then
        t.text:SetText(tostring(v))
        t.text:SetTextColor(col.fg[1], col.fg[2], col.fg[3])
    else
        t.text:SetText("")
    end
end

local function NewGrid()
    local g = {}
    for r = 1, SIZE do
        g[r] = {}
        for c = 1, SIZE do
            g[r][c] = 0
        end
    end
    return g
end

local function SpawnTile()
    local empty = {}
    for r = 1, SIZE do
        for c = 1, SIZE do
            if state.grid[r][c] == 0 then
                table.insert(empty, { r, c })
            end
        end
    end
    if #empty == 0 then
        return
    end
    local pick = empty[math.random(1, #empty)]
    state.grid[pick[1]][pick[2]] = (math.random() < 0.9) and 2 or 4
end

local function HasMoves()
    for r = 1, SIZE do
        for c = 1, SIZE do
            local v = state.grid[r][c]
            if v == 0 then
                return true
            end
            if r < SIZE and state.grid[r + 1][c] == v then
                return true
            end
            if c < SIZE and state.grid[r][c + 1] == v then
                return true
            end
        end
    end
    return false
end

local function Render()
    if not game.frame then
        return
    end
    for r = 1, SIZE do
        for c = 1, SIZE do
            ApplyTileStyle(tiles[r][c], state.grid[r][c] or 0)
        end
    end

    if state.score > state.best then
        state.best = state.score
    end

    local highestTile = 0
    for r = 1, SIZE do
        for c = 1, SIZE do
            if (state.grid[r][c] or 0) > highestTile then
                highestTile = state.grid[r][c]
            end
        end
    end
    local stats = TG:GetStatsTable(game.id)
    if state.score > (stats.topScore or 0) then stats.topScore = state.score end
    if state.best > (stats.topScore or 0) then stats.topScore = state.best end
    state.best = stats.topScore or state.best
    if highestTile > (stats.bestTile or 0) then stats.bestTile = highestTile end

    local status = "Score: " .. state.score .. "  |  Best: " .. state.best
    if state.gameOver then
        status = "Game Over! " .. status
        ui.overlayText:SetText("GAME OVER\nNo moves left!")
        ui.overlay:Show()
    elseif state.won then
        status = "2048 Reached! " .. status
        ui.overlay:Hide()
    else
        ui.overlay:Hide()
    end
    TG:SetStatusText(status)
end

local function FinishAnimation()
    if not animating then
        return
    end
    animating = false
    for i = 1, #animTiles do
        animTiles[i]:Hide()
    end
    wipe(activeAnims)
    Render()
end

-- Compress & merge a 1D array of 4 numbers toward index 1, returning {result, gained, changed, steps}
-- steps = { { fromIdx = 1..4, toIdx = 1..4, val = number }, ... }
local function SlideLine(line)
    local compacted = {}
    for i = 1, SIZE do
        if line[i] ~= 0 then
            table.insert(compacted, { idx = i, val = line[i] })
        end
    end

    local result = { 0, 0, 0, 0 }
    local steps = {}
    local gained = 0
    local outIdx = 1
    local i = 1
    while i <= #compacted do
        if i < #compacted and compacted[i].val == compacted[i + 1].val then
            local merged = compacted[i].val * 2
            result[outIdx] = merged
            table.insert(steps, { fromIdx = compacted[i].idx, toIdx = outIdx, val = compacted[i].val })
            table.insert(steps, { fromIdx = compacted[i + 1].idx, toIdx = outIdx, val = compacted[i + 1].val })
            gained = gained + merged
            if merged >= 2048 then
                state.won = true
            end
            i = i + 2
        else
            result[outIdx] = compacted[i].val
            table.insert(steps, { fromIdx = compacted[i].idx, toIdx = outIdx, val = compacted[i].val })
            i = i + 1
        end
        outIdx = outIdx + 1
    end

    local changed = false
    for k = 1, SIZE do
        if result[k] ~= line[k] then
            changed = true
            break
        end
    end
    return result, gained, changed, steps
end

local function Move(dir)
    if state.gameOver then
        return
    end
    if animating then
        FinishAnimation()
    end

    local moved = false
    local totalGain = 0
    local moveList = {}

    if dir == "LEFT" or dir == "RIGHT" then
        for r = 1, SIZE do
            local line = {}
            for c = 1, SIZE do
                local idx = (dir == "LEFT") and c or (SIZE - c + 1)
                line[c] = state.grid[r][idx]
            end
            local res, gain, ch, steps = SlideLine(line)
            if ch then
                moved = true
            end
            totalGain = totalGain + gain
            for c = 1, SIZE do
                local idx = (dir == "LEFT") and c or (SIZE - c + 1)
                state.grid[r][idx] = res[c]
            end
            for _, s in ipairs(steps) do
                local fc = (dir == "LEFT") and s.fromIdx or (SIZE - s.fromIdx + 1)
                local tc = (dir == "LEFT") and s.toIdx or (SIZE - s.toIdx + 1)
                table.insert(moveList, { fromR = r, fromC = fc, toR = r, toC = tc, val = s.val })
            end
        end
    elseif dir == "UP" or dir == "DOWN" then
        for c = 1, SIZE do
            local line = {}
            for r = 1, SIZE do
                local idx = (dir == "UP") and r or (SIZE - r + 1)
                line[r] = state.grid[idx][c]
            end
            local res, gain, ch, steps = SlideLine(line)
            if ch then
                moved = true
            end
            totalGain = totalGain + gain
            for r = 1, SIZE do
                local idx = (dir == "UP") and r or (SIZE - r + 1)
                state.grid[idx][c] = res[r]
            end
            for _, s in ipairs(steps) do
                local fr = (dir == "UP") and s.fromIdx or (SIZE - s.fromIdx + 1)
                local tr = (dir == "UP") and s.toIdx or (SIZE - s.toIdx + 1)
                table.insert(moveList, { fromR = fr, fromC = c, toR = tr, toC = c, val = s.val })
            end
        end
    end

    if moved then
        state.score = state.score + totalGain
        SpawnTile()
        if not HasMoves() then
            state.gameOver = true
        end

        if #moveList > 0 and game.frame and game.frame:IsShown() then
            for r = 1, SIZE do
                for c = 1, SIZE do
                    ApplyTileStyle(tiles[r][c], 0)
                end
            end
            wipe(activeAnims)
            for i, m in ipairs(moveList) do
                local at = animTiles[i]
                if at then
                    local sx, sy = CellPos(m.fromR, m.fromC)
                    local ex, ey = CellPos(m.toR, m.toC)
                    ApplyTileStyle(at, m.val)
                    at:ClearAllPoints()
                    at:SetPoint("TOPLEFT", ui.board, "TOPLEFT", sx, sy)
                    at:Show()
                    activeAnims[i] = { frame = at, sx = sx, sy = sy, ex = ex, ey = ey }
                end
            end
            animElapsed = 0
            animating = true
        else
            Render()
        end
    end
end

function game:Create(parent)
    local f = CreateFrame("Frame", nil, parent)

    local boardSize = SIZE * TILE_SIZE + (SIZE + 1) * GAP
    local board = CreateFrame("Frame", nil, f, "BackdropTemplate")
    board:SetSize(boardSize, boardSize)
    board:SetPoint("TOP", f, "TOP", 0, -16)
    board:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        edgeSize = 1,
    })
    board:SetBackdropColor(0.08, 0.09, 0.12, 1)
    board:SetBackdropBorderColor(0.32, 0.35, 0.44, 1)
    board:EnableMouse(true)
    ui.board = board

    -- Mouse swipe support
    board:SetScript("OnMouseDown", function(_, button)
        if button == "LeftButton" then
            dragStartX, dragStartY = GetCursorPosition()
        end
    end)
    board:SetScript("OnMouseUp", function(_, button)
        if button == "LeftButton" and dragStartX and dragStartY then
            local ex, ey = GetCursorPosition()
            local dx = ex - dragStartX
            local dy = ey - dragStartY
            dragStartX, dragStartY = nil, nil
            if math.abs(dx) < 20 and math.abs(dy) < 20 then
                return
            end
            if math.abs(dx) > math.abs(dy) then
                Move(dx > 0 and "RIGHT" or "LEFT")
            else
                Move(dy > 0 and "UP" or "DOWN")
            end
        end
    end)

    for r = 1, SIZE do
        tiles[r] = {}
        for c = 1, SIZE do
            local t = CreateFrame("Frame", nil, board, "BackdropTemplate")
            t:SetSize(TILE_SIZE, TILE_SIZE)
            t:SetPoint("TOPLEFT", board, "TOPLEFT", GAP + (c - 1) * (TILE_SIZE + GAP), -GAP - (r - 1) * (TILE_SIZE + GAP))
            t:SetBackdrop({
                bgFile = "Interface\\Buttons\\WHITE8X8",
                edgeFile = "Interface\\Buttons\\WHITE8X8",
                edgeSize = 1,
            })
            t:SetBackdropBorderColor(0.20, 0.22, 0.28, 0.8)
            local txt = t:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
            txt:SetPoint("CENTER")
            t.text = txt
            tiles[r][c] = t
        end
    end

    for i = 1, SIZE * SIZE do
        local at = CreateFrame("Frame", nil, board, "BackdropTemplate")
        at:SetSize(TILE_SIZE, TILE_SIZE)
        at:SetFrameLevel(board:GetFrameLevel() + 2)
        at:SetBackdrop({
            bgFile = "Interface\\Buttons\\WHITE8X8",
            edgeFile = "Interface\\Buttons\\WHITE8X8",
            edgeSize = 1,
        })
        at:SetBackdropBorderColor(0.20, 0.22, 0.28, 0.8)
        local txt = at:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        txt:SetPoint("CENTER")
        at.text = txt
        at:Hide()
        animTiles[i] = at
    end

    f:SetScript("OnUpdate", function(_, elapsed)
        if not animating then
            return
        end
        animElapsed = animElapsed + elapsed
        local t = animElapsed / ANIM_DURATION
        if t >= 1 then
            FinishAnimation()
            return
        end
        local ease = 1 - (1 - t) * (1 - t)
        for i = 1, #activeAnims do
            local a = activeAnims[i]
            local x = a.sx + (a.ex - a.sx) * ease
            local y = a.sy + (a.ey - a.sy) * ease
            a.frame:ClearAllPoints()
            a.frame:SetPoint("TOPLEFT", board, "TOPLEFT", x, y)
        end
    end)

    local overlay = CreateFrame("Frame", nil, board, "BackdropTemplate")
    overlay:SetAllPoints(board)
    overlay:SetFrameLevel(board:GetFrameLevel() + 5)
    overlay:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8" })
    overlay:SetBackdropColor(0, 0, 0, 0.72)
    overlay:Hide()
    local overlayText = overlay:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    overlayText:SetPoint("CENTER")
    overlayText:SetJustifyH("CENTER")
    ui.overlay = overlay
    ui.overlayText = overlayText

    -- On-screen direction buttons
    local upBtn = TG:CreateFlatButton(f, 44, 24, "^")
    upBtn:SetPoint("TOP", board, "BOTTOM", 0, -10)
    upBtn:SetScript("OnClick", function() Move("UP") end)

    local downBtn = TG:CreateFlatButton(f, 44, 24, "v")
    downBtn:SetPoint("TOP", upBtn, "BOTTOM", 0, -4)
    downBtn:SetScript("OnClick", function() Move("DOWN") end)

    local leftBtn = TG:CreateFlatButton(f, 44, 24, "<")
    leftBtn:SetPoint("RIGHT", downBtn, "LEFT", -6, 0)
    leftBtn:SetScript("OnClick", function() Move("LEFT") end)

    local rightBtn = TG:CreateFlatButton(f, 44, 24, ">")
    rightBtn:SetPoint("LEFT", downBtn, "RIGHT", 6, 0)
    rightBtn:SetScript("OnClick", function() Move("RIGHT") end)

    local tip = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    tip:SetPoint("BOTTOM", f, "BOTTOM", 0, 6)
    tip:SetText("Swipe on board, use arrows, or WASD / Arrow keys")

    return f
end

function game:Reset()
    FinishAnimation()
    state.grid = NewGrid()
    state.score = 0
    state.won = false
    state.gameOver = false
    SpawnTile()
    SpawnTile()
    Render()
end

function game:LoadState(saved)
    FinishAnimation()
    if saved and saved.grid then
        state.grid = saved.grid
        state.score = saved.score or 0
        state.best = saved.best or 0
        state.won = saved.won or false
        state.gameOver = saved.gameOver or false
        Render()
    else
        self:Reset()
    end
end

function game:OnHide()
    FinishAnimation()
end

function game:SaveState()
    return {
        inProgress = not state.gameOver,
        grid = TG.DeepCopy(state.grid),
        score = state.score,
        best = state.best,
        won = state.won,
        gameOver = state.gameOver,
    }
end

function game:OnKeyDown(key)
    if key == "LEFT" or key == "A" then
        Move("LEFT")
        return true
    elseif key == "RIGHT" or key == "D" then
        Move("RIGHT")
        return true
    elseif key == "UP" or key == "W" then
        Move("UP")
        return true
    elseif key == "DOWN" or key == "S" then
        Move("DOWN")
        return true
    end
    return false
end

function game:GetStats()
    local stats = TG:GetStatsTable(self.id)
    local highestTile = 0
    for r = 1, SIZE do
        for c = 1, SIZE do
            if state.grid[r] and (state.grid[r][c] or 0) > highestTile then
                highestTile = state.grid[r][c]
            end
        end
    end
    return {
        { label = "Score", value = state.score },
        { label = "Top Score", value = math.max(state.best, stats.topScore or 0) },
        { label = "Highest Tile", value = highestTile },
        { label = "Best Tile", value = stats.bestTile or 0 },
    }
end

TG:RegisterGame(game)
