local _, TG = ...

local COLS = 10
local ROWS = 11
local BUBBLE_SZ = 30
local ARENA_W = 340
local ARENA_H = 360
local NUM_COLORS = 5

local BALL_TEX = "Interface\\AddOns\\TaxiGames\\assets\\bubble_ball.png"

local BUBBLE_COLORS = {
    [1] = { 0.92, 0.28, 0.28 },
    [2] = { 0.28, 0.62, 0.96 },
    [3] = { 0.28, 0.86, 0.42 },
    [4] = { 0.95, 0.80, 0.22 },
    [5] = { 0.75, 0.38, 0.94 },
}

local game = {
    id = "bubble_shooter",
    name = "Bubble Shooter",
    description = "Aim and shoot colored bubbles to pop clusters of 3+.",
    tutorial = "Aim with your mouse and Left-Click to launch the bottom ball.\n\n" ..
               "• Match 3 or more balls of the same color to pop them.\n" ..
               "• Balls can bounce off the left and right walls.\n" ..
               "• Any floating balls disconnected from the ceiling drop for bonus points!",
}

local state = {
    grid = {},
    curColor = 1,
    nextColor = 2,
    score = 0,
    shots = 0,
    gameOver = false,
}

local shot = nil -- { x, y, vx, vy, color }
local pops = {}
local cells = {}
local ui = {}

local function CellCoords(r, c)
    local offset = ((r % 2) == 0) and (BUBBLE_SZ * 0.45) or 0
    local x = 18 + (c - 1) * BUBBLE_SZ + offset
    local y = 18 + (r - 1) * (BUBBLE_SZ - 3)
    return x, y
end

local function NewGrid()
    local g = {}
    for r = 1, ROWS do
        g[r] = {}
        for c = 1, COLS do
            g[r][c] = (r <= 4) and math.random(1, NUM_COLORS) or 0
        end
    end
    return g
end

local function Neighbors(r, c)
    local even = (r % 2) == 0
    local dirs = even and {
        {0,-1}, {0,1}, {-1,0}, {-1,1}, {1,0}, {1,1}
    } or {
        {0,-1}, {0,1}, {-1,-1}, {-1,0}, {1,-1}, {1,0}
    }
    local list = {}
    for _, d in ipairs(dirs) do
        local nr, nc = r + d[1], c + d[2]
        if nr >= 1 and nr <= ROWS and nc >= 1 and nc <= COLS then
            table.insert(list, { nr, nc })
        end
    end
    return list
end

local function FindCluster(sr, sc, color)
    local visited = {}
    local cluster = {}
    local queue = { { sr, sc } }
    visited[sr .. "," .. sc] = true
    local head = 1
    while head <= #queue do
        local cur = queue[head]
        head = head + 1
        table.insert(cluster, cur)
        for _, nb in ipairs(Neighbors(cur[1], cur[2])) do
            local k = nb[1] .. "," .. nb[2]
            if not visited[k] and state.grid[nb[1]][nb[2]] == color then
                visited[k] = true
                table.insert(queue, nb)
            end
        end
    end
    return cluster
end

local function DropFloating()
    local connected = {}
    local queue = {}
    for c = 1, COLS do
        if state.grid[1][c] ~= 0 then
            connected["1," .. c] = true
            table.insert(queue, { 1, c })
        end
    end
    local head = 1
    while head <= #queue do
        local cur = queue[head]
        head = head + 1
        for _, nb in ipairs(Neighbors(cur[1], cur[2])) do
            local k = nb[1] .. "," .. nb[2]
            if not connected[k] and state.grid[nb[1]][nb[2]] ~= 0 then
                connected[k] = true
                table.insert(queue, nb)
            end
        end
    end
    local dropped = 0
    for r = 1, ROWS do
        for c = 1, COLS do
            if state.grid[r][c] ~= 0 and not connected[r .. "," .. c] then
                local x, y = CellCoords(r, c)
                table.insert(pops, { x = x, y = y, col = BUBBLE_COLORS[state.grid[r][c]], t = 0 })
                state.grid[r][c] = 0
                dropped = dropped + 1
            end
        end
    end
    return dropped
end

local function Render()
    if not game.frame then return end

    for r = 1, ROWS do
        for c = 1, COLS do
            local bf = cells[r][c]
            local v = state.grid[r] and state.grid[r][c] or 0
            if v > 0 then
                local col = BUBBLE_COLORS[v]
                bf:SetVertexColor(col[1], col[2], col[3], 1)
                bf:Show()
            else
                bf:Hide()
            end
        end
    end

    local cc = BUBBLE_COLORS[state.curColor]
    ui.cannonOrb:SetVertexColor(cc[1], cc[2], cc[3], 1)
    local nc = BUBBLE_COLORS[state.nextColor]
    ui.nextOrb:SetVertexColor(nc[1], nc[2], nc[3], 1)

    if shot then
        local sc = BUBBLE_COLORS[shot.color]
        ui.shotOrb:SetVertexColor(sc[1], sc[2], sc[3], 1)
        ui.shotOrb:ClearAllPoints()
        ui.shotOrb:SetPoint("CENTER", ui.arena, "TOPLEFT", shot.x, -shot.y)
        ui.shotOrb:Show()
    else
        ui.shotOrb:Hide()
    end

    local stats = TG:GetStatsTable(game.id)
    if state.score > (stats.topScore or 0) then stats.topScore = state.score end

    if state.gameOver then
        ui.overlay:Show()
        TG:SetStatusText("Board Full! Score: " .. state.score)
    else
        ui.overlay:Hide()
        TG:SetStatusText("Score: " .. state.score .. "  |  Shots: " .. state.shots)
    end
end

local function SnapShot()
    local bestR, bestC, bestDist = 1, 1, 999999
    for r = 1, ROWS do
        for c = 1, COLS do
            if state.grid[r][c] == 0 then
                local x, y = CellCoords(r, c)
                local d = (shot.x - x)^2 + (shot.y - y)^2
                if d < bestDist then
                    bestDist = d
                    bestR, bestC = r, c
                end
            end
        end
    end
    state.grid[bestR][bestC] = shot.color
    local cluster = FindCluster(bestR, bestC, shot.color)
    if #cluster >= 3 then
        for _, pt in ipairs(cluster) do
            local x, y = CellCoords(pt[1], pt[2])
            table.insert(pops, { x = x, y = y, col = BUBBLE_COLORS[shot.color], t = 0 })
            state.grid[pt[1]][pt[2]] = 0
        end
        local dropped = DropFloating()
        state.score = state.score + (#cluster + dropped * 2) * 10
    end

    -- Check game over (bottom row occupied)
    for c = 1, COLS do
        if state.grid[ROWS][c] ~= 0 then
            state.gameOver = true
            break
        end
    end

    -- Refill top if board cleared
    local anyLeft = false
    for r = 1, ROWS do
        for c = 1, COLS do
            if state.grid[r][c] ~= 0 then anyLeft = true; break end
        end
    end
    if not anyLeft then
        state.grid = NewGrid()
    end

    shot = nil
    state.curColor = state.nextColor
    state.nextColor = math.random(1, NUM_COLORS)
    Render()
end

function game:Create(parent)
    local f = CreateFrame("Frame", nil, parent)

    local arena = CreateFrame("Frame", nil, f, "BackdropTemplate")
    arena:SetSize(ARENA_W, ARENA_H)
    arena:SetPoint("TOP", f, "TOP", 0, -14)
    arena:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        edgeSize = 1,
    })
    arena:SetBackdropColor(0.05, 0.06, 0.10, 1)
    arena:SetBackdropBorderColor(0.32, 0.36, 0.48, 1)
    arena:EnableMouse(true)
    arena:SetClipsChildren(true)
    ui.arena = arena

    for r = 1, ROWS do
        cells[r] = {}
        for c = 1, COLS do
            local bf = arena:CreateTexture(nil, "ARTWORK")
            bf:SetSize(BUBBLE_SZ - 1, BUBBLE_SZ - 1)
            bf:SetTexture(BALL_TEX)
            local x, y = CellCoords(r, c)
            bf:SetPoint("CENTER", arena, "TOPLEFT", x, -y)
            bf:Hide()
            cells[r][c] = bf
        end
    end

    local aimLine = arena:CreateLine(nil, "OVERLAY")
    aimLine:SetThickness(3)
    aimLine:SetColorTexture(1, 0.92, 0.55, 0.85)
    ui.aimLine = aimLine

    local aimHeadL = arena:CreateLine(nil, "OVERLAY")
    aimHeadL:SetThickness(2.5)
    aimHeadL:SetColorTexture(1, 0.92, 0.55, 0.85)
    local aimHeadR = arena:CreateLine(nil, "OVERLAY")
    aimHeadR:SetThickness(2.5)
    aimHeadR:SetColorTexture(1, 0.92, 0.55, 0.85)

    local cannonY = ARENA_H - 20
    local cannonX = ARENA_W / 2

    local cannonOrb = arena:CreateTexture(nil, "OVERLAY")
    cannonOrb:SetSize(BUBBLE_SZ - 1, BUBBLE_SZ - 1)
    cannonOrb:SetTexture(BALL_TEX)
    cannonOrb:SetPoint("CENTER", arena, "TOPLEFT", cannonX, -cannonY)
    ui.cannonOrb = cannonOrb

    local nextOrb = arena:CreateTexture(nil, "OVERLAY")
    nextOrb:SetSize(22, 22)
    nextOrb:SetTexture(BALL_TEX)
    nextOrb:SetPoint("BOTTOMLEFT", arena, "BOTTOMLEFT", 12, 10)
    ui.nextOrb = nextOrb

    local shotOrb = arena:CreateTexture(nil, "OVERLAY")
    shotOrb:SetSize(BUBBLE_SZ - 1, BUBBLE_SZ - 1)
    shotOrb:SetTexture(BALL_TEX)
    shotOrb:Hide()
    ui.shotOrb = shotOrb

    local popFrames = {}
    for i = 1, 16 do
        local pf = arena:CreateTexture(nil, "OVERLAY")
        pf:SetTexture(BALL_TEX)
        pf:Hide()
        popFrames[i] = pf
    end

    local overlay = CreateFrame("Frame", nil, arena, "BackdropTemplate")
    overlay:SetAllPoints(arena)
    overlay:SetFrameLevel(arena:GetFrameLevel() + 10)
    overlay:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8" })
    overlay:SetBackdropColor(0, 0, 0, 0.72)
    overlay:Hide()
    local ot = overlay:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    ot:SetPoint("CENTER")
    ot:SetText("GAME OVER\nClick New Game")
    ui.overlay = overlay

    arena:SetScript("OnMouseDown", function(_, button)
        if button ~= "LeftButton" or shot or state.gameOver then return end
        local cx, cy = GetCursorPosition()
        local scale = arena:GetEffectiveScale()
        local left = arena:GetLeft() * scale
        local top = arena:GetTop() * scale
        local mx = (cx - left) / scale
        local my = (top - cy) / scale
        local dx = mx - cannonX
        local dy = math.min(-25, my - cannonY)
        local len = math.sqrt(dx * dx + dy * dy)
        state.shots = state.shots + 1
        shot = { x = cannonX, y = cannonY, vx = (dx / len) * 390, vy = (dy / len) * 390, color = state.curColor }
        Render()
    end)

    local tip = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    tip:SetPoint("BOTTOM", f, "BOTTOM", 0, 10)
    tip:SetText("Aim with mouse and Left-Click to shoot bubbles!")

    f:SetScript("OnUpdate", function(_, elapsed)
        if not f:IsShown() then return end

        -- Short aim arrow (~ball length)
        if arena:IsMouseOver() and not shot and not state.gameOver then
            local cx, cy = GetCursorPosition()
            local scale = arena:GetEffectiveScale()
            local mx = (cx - arena:GetLeft() * scale) / scale
            local my = (arena:GetTop() * scale - cy) / scale
            local dx = mx - cannonX
            local dy = math.min(-25, my - cannonY)
            local len = math.sqrt(dx * dx + dy * dy)
            local ux, uy = dx / len, dy / len

            local sx, sy = cannonX + ux * 15, cannonY + uy * 15
            local ex, ey = cannonX + ux * 45, cannonY + uy * 45
            aimLine:SetStartPoint("TOPLEFT", arena, sx, -sy)
            aimLine:SetEndPoint("TOPLEFT", arena, ex, -ey)
            aimLine:Show()

            -- Arrowhead fins
            local px, py = -uy, ux
            local hx1, hy1 = ex - ux * 8 + px * 6, ey - uy * 8 + py * 6
            local hx2, hy2 = ex - ux * 8 - px * 6, ey - uy * 8 - py * 6
            aimHeadL:SetStartPoint("TOPLEFT", arena, ex, -ey)
            aimHeadL:SetEndPoint("TOPLEFT", arena, hx1, -hy1)
            aimHeadL:Show()
            aimHeadR:SetStartPoint("TOPLEFT", arena, ex, -ey)
            aimHeadR:SetEndPoint("TOPLEFT", arena, hx2, -hy2)
            aimHeadR:Show()
        else
            aimLine:Hide()
            aimHeadL:Hide()
            aimHeadR:Hide()
        end

        -- Pop animations
        local pi = 1
        while pi <= #pops do
            pops[pi].t = pops[pi].t + elapsed
            if pops[pi].t >= 0.18 then
                table.remove(pops, pi)
            else
                pi = pi + 1
            end
        end
        for i = 1, 16 do
            local pf = popFrames[i]
            local p = pops[i]
            if p then
                local k = p.t / 0.18
                local sz = BUBBLE_SZ * (1 + k * 0.5)
                pf:SetSize(sz, sz)
                pf:ClearAllPoints()
                pf:SetPoint("CENTER", arena, "TOPLEFT", p.x, -p.y)
                pf:SetVertexColor(p.col[1], p.col[2], p.col[3], 1 - k)
                pf:Show()
            else
                pf:Hide()
            end
        end

        if not shot then return end
        shot.x = shot.x + shot.vx * elapsed
        shot.y = shot.y + shot.vy * elapsed
        if shot.x < 16 then
            shot.x = 16
            shot.vx = math.abs(shot.vx)
        elseif shot.x > ARENA_W - 16 then
            shot.x = ARENA_W - 16
            shot.vx = -math.abs(shot.vx)
        end

        local hit = (shot.y <= 18)
        if not hit then
            for r = 1, ROWS do
                for c = 1, COLS do
                    if state.grid[r][c] ~= 0 then
                        local bx, by = CellCoords(r, c)
                        if ((shot.x - bx)^2 + (shot.y - by)^2) <= (BUBBLE_SZ - 3)^2 then
                            hit = true
                            break
                        end
                    end
                end
                if hit then break end
            end
        end

        if hit then
            SnapShot()
        else
            ui.shotOrb:ClearAllPoints()
            ui.shotOrb:SetPoint("CENTER", arena, "TOPLEFT", shot.x, -shot.y)
            ui.shotOrb:Show()
        end
    end)

    return f
end

function game:Reset()
    shot = nil
    pops = {}
    state.grid = NewGrid()
    state.curColor = math.random(1, NUM_COLORS)
    state.nextColor = math.random(1, NUM_COLORS)
    state.score = 0
    state.shots = 0
    state.gameOver = false
    Render()
end

function game:LoadState(saved)
    shot = nil
    pops = {}
    if saved and saved.grid then
        state.grid = saved.grid
        state.curColor = saved.curColor or 1
        state.nextColor = saved.nextColor or 2
        state.score = saved.score or 0
        state.shots = saved.shots or 0
        state.gameOver = saved.gameOver or false
        Render()
    else
        self:Reset()
    end
end

function game:SaveState()
    return {
        inProgress = not state.gameOver,
        grid = TG.DeepCopy(state.grid),
        curColor = state.curColor,
        nextColor = state.nextColor,
        score = state.score,
        shots = state.shots,
        gameOver = state.gameOver,
    }
end

function game:GetStats()
    local stats = TG:GetStatsTable(self.id)
    return {
        { label = "Score", value = state.score },
        { label = "Top Score", value = stats.topScore or 0 },
        { label = "Shots Fired", value = state.shots },
    }
end

TG:RegisterGame(game)
