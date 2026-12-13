local _, TG = ...

local ARENA_W = 360
local ARENA_H = 310
local SHIP_SZ = 26
local INV_SZ = 22

local game = {
    id = "astro_shooter",
    name = "Astro Shooter",
    description = "Classic space-invaders arcade shooter. Dodge & blast waves!",
}

local state = {
    shipX = 180,
    score = 0,
    wave = 1,
    lives = 3,
    invaders = {}, -- { x, y, alive }
    invDir = 1,
    gameOver = false,
    paused = false,
}

local playerBolts = {}
local enemyBolts = {}
local explosions = {}
local fireCd = 0
local enemyFireTimer = 0.8
local ui = {}
local invFrames = {}
local pBoltFrames = {}
local eBoltFrames = {}
local expFrames = {}

local function SpawnWave()
    state.invaders = {}
    state.invDir = 1
    local rows = 4
    local cols = 7
    for r = 1, rows do
        for c = 1, cols do
            table.insert(state.invaders, {
                x = 54 + (c - 1) * 42,
                y = 28 + (r - 1) * 30,
                alive = true,
            })
        end
    end
end

local function Render()
    if not game.frame then return end

    ui.ship:ClearAllPoints()
    ui.ship:SetPoint("CENTER", ui.arena, "TOPLEFT", state.shipX, -(ARENA_H - 22))

    for i = 1, 28 do
        local fr = invFrames[i]
        local inv = state.invaders[i]
        if inv and inv.alive then
            fr:ClearAllPoints()
            fr:SetPoint("CENTER", ui.arena, "TOPLEFT", inv.x, -inv.y)
            fr:Show()
        else
            fr:Hide()
        end
    end

    for i = 1, 10 do
        local fr = pBoltFrames[i]
        local b = playerBolts[i]
        if b then
            fr:ClearAllPoints()
            fr:SetPoint("CENTER", ui.arena, "TOPLEFT", b.x, -b.y)
            fr:Show()
        else
            fr:Hide()
        end
    end

    for i = 1, 10 do
        local fr = eBoltFrames[i]
        local b = enemyBolts[i]
        if b then
            fr:ClearAllPoints()
            fr:SetPoint("CENTER", ui.arena, "TOPLEFT", b.x, -b.y)
            fr:Show()
        else
            fr:Hide()
        end
    end

    for i = 1, 10 do
        local xf = expFrames[i]
        local ex = explosions[i]
        if ex then
            local p = ex.t / 0.16
            local sz = 10 + p * 20
            xf:SetSize(sz, sz)
            xf:ClearAllPoints()
            xf:SetPoint("CENTER", ui.arena, "TOPLEFT", ex.x, -ex.y)
            xf:SetColorTexture(1.0, 0.72, 0.25, 1 - p)
            xf:Show()
        else
            xf:Hide()
        end
    end

    local stats = TG:GetStatsTable(game.id)
    if state.score > (stats.topScore or 0) then stats.topScore = state.score end
    if state.wave > (stats.bestWave or 1) then stats.bestWave = state.wave end

    if state.gameOver then
        ui.overlayText:SetText("GAME OVER\nClick New Game")
        ui.overlay:Show()
        TG:SetStatusText("Game Over! Score: " .. state.score)
    elseif state.paused then
        ui.overlayText:SetText("PAUSED\nClick Resume or Press P")
        ui.overlay:Show()
        TG:SetStatusText("Paused - Wave " .. state.wave .. " | Lives: " .. state.lives)
    else
        ui.overlay:Hide()
        TG:SetStatusText("Wave " .. state.wave .. "  |  Lives: " .. state.lives .. "  |  Score: " .. state.score)
    end
    ui.pauseBtn.label:SetText(state.paused and "Resume" or "Pause")
end

local function Shoot()
    if state.paused or state.gameOver or fireCd > 0 then return end
    table.insert(playerBolts, { x = state.shipX, y = ARENA_H - 36 })
    fireCd = 0.24
end

function game:Create(parent)
    local f = CreateFrame("Frame", nil, parent)

    local arena = CreateFrame("Frame", nil, f, "BackdropTemplate")
    arena:SetSize(ARENA_W, ARENA_H)
    arena:SetPoint("TOP", f, "TOP", 0, -12)
    arena:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        edgeSize = 1,
    })
    arena:SetBackdropColor(0.03, 0.04, 0.08, 1)
    arena:SetBackdropBorderColor(0.32, 0.36, 0.52, 1)
    arena:SetClipsChildren(true)
    ui.arena = arena

    local ship = arena:CreateTexture(nil, "ARTWORK")
    ship:SetSize(SHIP_SZ, SHIP_SZ)
    ship:SetTexture("Interface\\AddOns\\TaxiGames\\assets\\astro_ship.png")
    ui.ship = ship

    for i = 1, 28 do
        local tex = arena:CreateTexture(nil, "ARTWORK")
        tex:SetSize(INV_SZ, INV_SZ)
        tex:SetTexture("Interface\\AddOns\\TaxiGames\\assets\\astro_invader.png")
        tex:Hide()
        invFrames[i] = tex
    end

    for i = 1, 10 do
        local pt = arena:CreateTexture(nil, "OVERLAY")
        pt:SetSize(4, 12)
        pt:SetColorTexture(0.4, 0.95, 1.0, 1)
        pt:Hide()
        pBoltFrames[i] = pt

        local et = arena:CreateTexture(nil, "OVERLAY")
        et:SetSize(4, 10)
        et:SetColorTexture(1.0, 0.35, 0.35, 1)
        et:Hide()
        eBoltFrames[i] = et

        local xf = arena:CreateTexture(nil, "OVERLAY")
        xf:Hide()
        expFrames[i] = xf
    end

    local overlay = CreateFrame("Frame", nil, arena, "BackdropTemplate")
    overlay:SetAllPoints(arena)
    overlay:SetFrameLevel(arena:GetFrameLevel() + 10)
    overlay:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8" })
    overlay:SetBackdropColor(0, 0, 0, 0.72)
    overlay:Hide()
    local ot = overlay:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    ot:SetPoint("CENTER")
    ot:SetJustifyH("CENTER")
    ui.overlay = overlay
    ui.overlayText = ot

    -- Controls below arena
    local ctrlY = -ARENA_H - 26
    local leftBtn = TG:CreateFlatButton(f, 44, 26, "<")
    leftBtn:SetPoint("TOPLEFT", f, "TOPLEFT", 36, ctrlY)
    leftBtn:SetScript("OnClick", function() if not state.paused and not state.gameOver then state.shipX = math.max(18, state.shipX - 18); Render() end end)

    local rightBtn = TG:CreateFlatButton(f, 44, 26, ">")
    rightBtn:SetPoint("LEFT", leftBtn, "RIGHT", 6, 0)
    rightBtn:SetScript("OnClick", function() if not state.paused and not state.gameOver then state.shipX = math.min(ARENA_W - 18, state.shipX + 18); Render() end end)

    local fireBtn = TG:CreateFlatButton(f, 96, 26, "FIRE (Space)", { 0.22, 0.36, 0.52 })
    fireBtn:SetPoint("LEFT", rightBtn, "RIGHT", 20, 0)
    fireBtn:SetScript("OnClick", Shoot)

    local pauseBtn = TG:CreateFlatButton(f, 76, 26, "Pause")
    pauseBtn:SetPoint("LEFT", fireBtn, "RIGHT", 12, 0)
    pauseBtn:SetScript("OnClick", function()
        if not state.gameOver then state.paused = not state.paused; Render() end
    end)
    ui.pauseBtn = pauseBtn

    local tip = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    tip:SetPoint("BOTTOM", f, "BOTTOM", 0, 10)
    tip:SetText("A/D or Left/Right to move, Space to fire, P to pause.")

    f:SetScript("OnUpdate", function(_, elapsed)
        if not f:IsShown() or state.gameOver or state.paused then return end
        elapsed = math.min(elapsed, 0.05)
        fireCd = math.max(0, fireCd - elapsed)

        -- Move invaders
        local speed = 36 + (state.wave - 1) * 8
        local minX, maxX = ARENA_W, 0
        local aliveList = {}
        for _, inv in ipairs(state.invaders) do
            if inv.alive then
                inv.x = inv.x + state.invDir * speed * elapsed
                if inv.x < minX then minX = inv.x end
                if inv.x > maxX then maxX = inv.x end
                table.insert(aliveList, inv)
            end
        end

        local shiftX = 0
        local hitEdge = false
        if state.invDir > 0 and maxX >= ARENA_W - 20 then
            shiftX = (ARENA_W - 20) - maxX
            state.invDir = -1
            hitEdge = true
        elseif state.invDir < 0 and minX <= 20 then
            shiftX = 20 - minX
            state.invDir = 1
            hitEdge = true
        end

        if hitEdge then
            for _, inv in ipairs(aliveList) do
                inv.x = inv.x + shiftX
                inv.y = inv.y + 12
                if inv.y >= ARENA_H - 36 then
                    state.gameOver = true
                end
            end
        end

        -- Enemy fire
        enemyFireTimer = enemyFireTimer - elapsed
        if enemyFireTimer <= 0 and #aliveList > 0 then
            enemyFireTimer = math.max(0.45, 1.15 - state.wave * 0.08)
            local shooter = aliveList[math.random(1, #aliveList)]
            table.insert(enemyBolts, { x = shooter.x, y = shooter.y + 12 })
        end

        -- Player bolts
        local i = 1
        while i <= #playerBolts do
            local b = playerBolts[i]
            b.y = b.y - 290 * elapsed
            local remove = (b.y < 0)
            if not remove then
                for _, inv in ipairs(aliveList) do
                    if math.abs(b.x - inv.x) < 14 and math.abs(b.y - inv.y) < 14 then
                        inv.alive = false
                        state.score = state.score + 50
                        table.insert(explosions, { x = inv.x, y = inv.y, t = 0 })
                        remove = true
                        break
                    end
                end
            end
            if remove then table.remove(playerBolts, i) else i = i + 1 end
        end

        -- Enemy bolts
        i = 1
        while i <= #enemyBolts do
            local b = enemyBolts[i]
            b.y = b.y + 185 * elapsed
            local remove = (b.y > ARENA_H)
            if not remove and math.abs(b.x - state.shipX) < 14 and math.abs(b.y - (ARENA_H - 22)) < 14 then
                state.lives = state.lives - 1
                table.insert(explosions, { x = state.shipX, y = ARENA_H - 22, t = 0 })
                if state.lives <= 0 then state.gameOver = true end
                remove = true
            end
            if remove then table.remove(enemyBolts, i) else i = i + 1 end
        end

        -- Explosions
        local xi = 1
        while xi <= #explosions do
            explosions[xi].t = explosions[xi].t + elapsed
            if explosions[xi].t >= 0.16 then table.remove(explosions, xi) else xi = xi + 1 end
        end

        -- Next wave
        local anyAlive = false
        for _, inv in ipairs(state.invaders) do
            if inv.alive then anyAlive = true; break end
        end
        if not anyAlive and not state.gameOver then
            state.wave = state.wave + 1
            playerBolts = {}
            enemyBolts = {}
            SpawnWave()
        end

        Render()
    end)

    return f
end

function game:Reset()
    state.shipX = 180
    state.score = 0
    state.wave = 1
    state.lives = 3
    state.gameOver = false
    state.paused = false
    playerBolts = {}
    enemyBolts = {}
    explosions = {}
    SpawnWave()
    Render()
end

function game:LoadState(saved)
    playerBolts = {}
    enemyBolts = {}
    explosions = {}
    if saved and saved.invaders then
        state.shipX = saved.shipX or 180
        state.score = saved.score or 0
        state.wave = saved.wave or 1
        state.lives = saved.lives or 3
        state.invaders = saved.invaders
        state.invDir = saved.invDir or 1
        state.gameOver = saved.gameOver or false
        state.paused = true
        Render()
    else
        self:Reset()
    end
end

function game:SaveState()
    return {
        inProgress = not state.gameOver,
        shipX = state.shipX, score = state.score, wave = state.wave,
        lives = state.lives, invaders = TG.DeepCopy(state.invaders),
        invDir = state.invDir, gameOver = state.gameOver,
    }
end

function game:OnHide()
    if not state.gameOver then state.paused = true end
end

function game:OnKeyDown(key)
    if key == "LEFT" or key == "A" then
        if not state.paused and not state.gameOver then state.shipX = math.max(18, state.shipX - 16); Render() end
        return true
    elseif key == "RIGHT" or key == "D" then
        if not state.paused and not state.gameOver then state.shipX = math.min(ARENA_W - 18, state.shipX + 16); Render() end
        return true
    elseif key == "SPACE" then
        Shoot()
        return true
    elseif key == "P" then
        if not state.gameOver then state.paused = not state.paused; Render() end
        return true
    end
    return false
end

function game:GetStats()
    local stats = TG:GetStatsTable(self.id)
    return {
        { label = "Score", value = state.score },
        { label = "Top Score", value = stats.topScore or 0 },
        { label = "Wave", value = state.wave },
        { label = "Best Wave", value = stats.bestWave or 1 },
        { label = "Lives", value = state.lives },
    }
end

TG:RegisterGame(game)
