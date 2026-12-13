local _, TG = ...

local ARENA_W = 360
local ARENA_H = 310
local SHIP_SZ = 26
local INV_SZ = 22

local INV_TYPES = {
    dreadnought = { hp = 2, pts = 150, col = { 1.00, 0.42, 0.25 } },
    cruiser     = { hp = 1, pts = 75,  col = { 0.85, 0.40, 1.00 } },
    scout       = { hp = 1, pts = 50,  col = { 0.35, 0.95, 0.72 } },
}

local POWERUPS = {
    SPREAD = { icon = "Interface\\AddOns\\TaxiGames\\assets\\power_spread.png", label = "Triple Shot" },
    RAPID  = { icon = "Interface\\AddOns\\TaxiGames\\assets\\power_rapid.png",  label = "Rapid Fire" },
    SHIELD = { icon = "Interface\\AddOns\\TaxiGames\\assets\\power_shield.png", label = "Shield" },
}
local POWERUP_KEYS = { "SPREAD", "RAPID", "SHIELD" }

local game = {
    id = "astro_shooter",
    name = "Astro Shooter",
    description = "Arcade space shooter with enemy special attacks & powerups.",
    tutorial = "Blast incoming alien waves before they reach the bottom!\n\n" ..
               "Controls:\n" ..
               "• Hold A/D or Left/Right (or buttons) to glide\n" ..
               "• Hold Space (or FIRE) to shoot continuously\n\n" ..
               "Enemy Specials:\n" ..
               "• Green Scouts: Standard laser\n" ..
               "• Purple Cruisers: Aimed diagonal plasma\n" ..
               "• Red Dreadnoughts (2 HP): 3-way spread volley\n\n" ..
               "Powerups: Triple Shot, Rapid Fire, Energy Shield (rare drops!).",
}

local state = {
    shipX = 180,
    score = 0,
    wave = 1,
    lives = 3,
    invaders = {}, -- { x, y, hp, maxHp, kind, alive }
    invDir = 1,
    gameOver = false,
    paused = false,
}

local playerBolts = {} -- { x, y, vx, vy }
local enemyBolts = {}
local explosions = {}
local drops = {} -- { x, y, kind }
local ufo = nil -- { x, y, dir }
local ufoTimer = 9

local spreadTimer = 0
local rapidTimer = 0
local shieldActive = false
local dropCooldown = 0

local heldLeft = false
local heldRight = false
local heldFire = false
local btnMoveDir = 0
local btnFire = false
local fireCd = 0
local enemyFireTimer = 0.8

local ui = {}
local invFrames = {}
local pBoltFrames = {}
local eBoltFrames = {}
local expFrames = {}
local dropFrames = {}

local function SpawnWave()
    state.invaders = {}
    state.invDir = 1
    local rows = 4
    local cols = 7
    for r = 1, rows do
        local kind = (r == 1) and "dreadnought" or ((r <= 3) and "cruiser" or "scout")
        local info = INV_TYPES[kind]
        for c = 1, cols do
            table.insert(state.invaders, {
                x = 54 + (c - 1) * 42,
                y = 34 + (r - 1) * 28,
                hp = info.hp,
                maxHp = info.hp,
                kind = kind,
                alive = true,
            })
        end
    end
end

local function MaybeDropPowerup(x, y, isUfo)
    if dropCooldown > 0 then return end
    local chance = isUfo and 0.60 or 0.06
    if math.random() < chance then
        local k = POWERUP_KEYS[math.random(1, #POWERUP_KEYS)]
        table.insert(drops, { x = x, y = y, kind = k })
        dropCooldown = 5.0
    end
end

local function Render()
    if not game.frame then return end

    ui.ship:ClearAllPoints()
    ui.ship:SetPoint("CENTER", ui.arena, "TOPLEFT", state.shipX, -(ARENA_H - 22))

    if shieldActive then
        ui.shieldRing:ClearAllPoints()
        ui.shieldRing:SetPoint("CENTER", ui.ship, "CENTER")
        ui.shieldRing:Show()
    else
        ui.shieldRing:Hide()
    end

    if ufo then
        ui.ufo:ClearAllPoints()
        ui.ufo:SetPoint("CENTER", ui.arena, "TOPLEFT", ufo.x, -ufo.y)
        ui.ufo:Show()
    else
        ui.ufo:Hide()
    end

    for i = 1, 28 do
        local fr = invFrames[i]
        local inv = state.invaders[i]
        if inv and inv.alive then
            local info = INV_TYPES[inv.kind or "scout"]
            if (inv.maxHp or 1) > 1 and (inv.hp or 1) == 1 then
                fr:SetVertexColor(1.0, 0.85, 0.35, 1)
            else
                fr:SetVertexColor(info.col[1], info.col[2], info.col[3], 1)
            end
            fr:ClearAllPoints()
            fr:SetPoint("CENTER", ui.arena, "TOPLEFT", inv.x, -inv.y)
            fr:Show()
        else
            fr:Hide()
        end
    end

    for i = 1, 20 do
        local fr = pBoltFrames[i]
        local b = playerBolts[i]
        if b then
            fr:ClearAllPoints()
            fr:SetPoint("CENTER", ui.arena, "TOPLEFT", b.x, -b.y)
            fr:SetColorTexture((spreadTimer > 0) and 0.4 or 0.4, (rapidTimer > 0) and 1.0 or 0.95, (rapidTimer > 0) and 0.4 or 1.0, 1)
            fr:Show()
        else
            fr:Hide()
        end
    end

    for i = 1, 18 do
        local fr = eBoltFrames[i]
        local b = enemyBolts[i]
        if fr and b then
            fr:ClearAllPoints()
            fr:SetPoint("CENTER", ui.arena, "TOPLEFT", b.x, -b.y)
            if b.col then
                fr:SetColorTexture(b.col[1], b.col[2], b.col[3], 1)
            else
                fr:SetColorTexture(1.0, 0.35, 0.35, 1)
            end
            fr:Show()
        elseif fr then
            fr:Hide()
        end
    end

    for i = 1, 6 do
        local df = dropFrames[i]
        local d = drops[i]
        if d then
            local pInfo = POWERUPS[d.kind]
            df:SetTexture(pInfo.icon)
            df:ClearAllPoints()
            df:SetPoint("CENTER", ui.arena, "TOPLEFT", d.x, -d.y)
            df:Show()
        else
            df:Hide()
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

    local pwr = ""
    if spreadTimer > 0 then pwr = pwr .. " [Spread]" end
    if rapidTimer > 0 then pwr = pwr .. " [Rapid]" end
    if shieldActive then pwr = pwr .. " [Shield]" end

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
        TG:SetStatusText("Wave " .. state.wave .. "  |  Lives: " .. state.lives .. "  |  Score: " .. state.score .. pwr)
    end
    ui.pauseBtn.label:SetText(state.paused and "Resume" or "Pause")
end

local function Shoot()
    if state.paused or state.gameOver or fireCd > 0 then return end
    if spreadTimer > 0 then
        table.insert(playerBolts, { x = state.shipX, y = ARENA_H - 36, vx = 0, vy = -300 })
        table.insert(playerBolts, { x = state.shipX - 6, y = ARENA_H - 34, vx = -75, vy = -290 })
        table.insert(playerBolts, { x = state.shipX + 6, y = ARENA_H - 34, vx = 75, vy = -290 })
    else
        table.insert(playerBolts, { x = state.shipX, y = ARENA_H - 36, vx = 0, vy = -300 })
    end
    fireCd = (rapidTimer > 0) and 0.11 or 0.23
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

    local shieldRing = CreateFrame("Frame", nil, arena, "BackdropTemplate")
    shieldRing:SetSize(SHIP_SZ + 8, SHIP_SZ + 8)
    shieldRing:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 2 })
    shieldRing:SetBackdropBorderColor(0.35, 0.95, 0.65, 0.85)
    shieldRing:Hide()
    ui.shieldRing = shieldRing

    local ufoTex = arena:CreateTexture(nil, "ARTWORK")
    ufoTex:SetSize(28, 18)
    ufoTex:SetTexture("Interface\\AddOns\\TaxiGames\\assets\\astro_invader.png")
    ufoTex:SetVertexColor(1.0, 0.88, 0.25, 1)
    ufoTex:Hide()
    ui.ufo = ufoTex

    for i = 1, 28 do
        local tex = arena:CreateTexture(nil, "ARTWORK")
        tex:SetSize(INV_SZ, INV_SZ)
        tex:SetTexture("Interface\\AddOns\\TaxiGames\\assets\\astro_invader.png")
        tex:Hide()
        invFrames[i] = tex
    end

    for i = 1, 20 do
        local pt = arena:CreateTexture(nil, "OVERLAY")
        pt:SetSize(4, 12)
        pt:Hide()
        pBoltFrames[i] = pt
    end

    for i = 1, 18 do
        local et = arena:CreateTexture(nil, "OVERLAY")
        et:SetSize(5, 11)
        et:SetColorTexture(1.0, 0.35, 0.35, 1)
        et:Hide()
        eBoltFrames[i] = et
    end

    for i = 1, 6 do
        local df = arena:CreateTexture(nil, "OVERLAY")
        df:SetSize(22, 22)
        df:Hide()
        dropFrames[i] = df
    end

    for i = 1, 10 do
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

    -- Controls below arena (holdable!)
    local ctrlY = -ARENA_H - 26
    local leftBtn = TG:CreateFlatButton(f, 44, 26, "<")
    leftBtn:SetPoint("TOPLEFT", f, "TOPLEFT", 36, ctrlY)
    leftBtn:SetScript("OnMouseDown", function() btnMoveDir = -1 end)
    leftBtn:SetScript("OnMouseUp", function() if btnMoveDir == -1 then btnMoveDir = 0 end end)
    leftBtn:SetScript("OnLeave", function() if btnMoveDir == -1 then btnMoveDir = 0 end end)

    local rightBtn = TG:CreateFlatButton(f, 44, 26, ">")
    rightBtn:SetPoint("LEFT", leftBtn, "RIGHT", 6, 0)
    rightBtn:SetScript("OnMouseDown", function() btnMoveDir = 1 end)
    rightBtn:SetScript("OnMouseUp", function() if btnMoveDir == 1 then btnMoveDir = 0 end end)
    rightBtn:SetScript("OnLeave", function() if btnMoveDir == 1 then btnMoveDir = 0 end end)

    local fireBtn = TG:CreateFlatButton(f, 96, 26, "FIRE (Space)", { 0.22, 0.36, 0.52 })
    fireBtn:SetPoint("LEFT", rightBtn, "RIGHT", 20, 0)
    fireBtn:SetScript("OnMouseDown", function() btnFire = true; Shoot() end)
    fireBtn:SetScript("OnMouseUp", function() btnFire = false end)
    fireBtn:SetScript("OnLeave", function() btnFire = false end)

    local pauseBtn = TG:CreateFlatButton(f, 76, 26, "Pause")
    pauseBtn:SetPoint("LEFT", fireBtn, "RIGHT", 12, 0)
    pauseBtn:SetScript("OnClick", function()
        if not state.gameOver then state.paused = not state.paused; Render() end
    end)
    ui.pauseBtn = pauseBtn

    local tip = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    tip:SetPoint("BOTTOM", f, "BOTTOM", 0, 10)
    tip:SetText("Hold A/D or Left/Right to glide, Space to fire. Collect powerups!")

    f:SetScript("OnUpdate", function(_, elapsed)
        if not f:IsShown() or state.gameOver or state.paused then return end
        elapsed = math.min(elapsed, 0.05)
        fireCd = math.max(0, fireCd - elapsed)
        if dropCooldown > 0 then dropCooldown = math.max(0, dropCooldown - elapsed) end
        if spreadTimer > 0 then spreadTimer = math.max(0, spreadTimer - elapsed) end
        if rapidTimer > 0 then rapidTimer = math.max(0, rapidTimer - elapsed) end

        -- Fluid hold-to-move
        local moveDir = btnMoveDir
        if moveDir == 0 then
            if heldLeft and not heldRight then moveDir = -1
            elseif heldRight and not heldLeft then moveDir = 1 end
        end
        if moveDir ~= 0 then
            state.shipX = math.max(18, math.min(ARENA_W - 18, state.shipX + moveDir * 215 * elapsed))
        end

        if heldFire or btnFire then
            Shoot()
        end

        -- Bonus UFO
        if not ufo then
            ufoTimer = ufoTimer - elapsed
            if ufoTimer <= 0 then
                ufoTimer = 14 + math.random() * 8
                local dir = (math.random(1, 2) == 1) and 1 or -1
                ufo = { x = (dir == 1) and -16 or (ARENA_W + 16), y = 14, dir = dir, bombCd = 1.1 }
            end
        else
            ufo.x = ufo.x + ufo.dir * 115 * elapsed
            ufo.bombCd = ufo.bombCd - elapsed
            if ufo.bombCd <= 0 and ufo.x > 20 and ufo.x < ARENA_W - 20 then
                ufo.bombCd = 1.2
                table.insert(enemyBolts, { x = ufo.x, y = ufo.y + 10, vx = 0, vy = 245, col = { 1.0, 0.88, 0.25 } })
            end
            if ufo.x < -24 or ufo.x > ARENA_W + 24 then
                ufo = nil
            end
        end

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

        -- Enemy fire (special attacks per enemy type)
        enemyFireTimer = enemyFireTimer - elapsed
        if enemyFireTimer <= 0 and #aliveList > 0 then
            enemyFireTimer = math.max(0.45, 1.10 - state.wave * 0.08)
            local shooter = aliveList[math.random(1, #aliveList)]
            local kind = shooter.kind or "scout"
            if kind == "dreadnought" then
                -- 3-way spread volley
                for _, vx in ipairs({ -58, 0, 58 }) do
                    table.insert(enemyBolts, { x = shooter.x, y = shooter.y + 12, vx = vx, vy = 175, col = { 1.0, 0.55, 0.20 } })
                end
            elseif kind == "cruiser" then
                -- Aimed diagonal plasma toward player
                local dx = state.shipX - shooter.x
                local dy = (ARENA_H - 22) - shooter.y
                local len = math.sqrt(dx * dx + dy * dy)
                table.insert(enemyBolts, { x = shooter.x, y = shooter.y + 12, vx = (dx / len) * 210, vy = (dy / len) * 210, col = { 0.90, 0.40, 1.0 } })
            else
                -- Standard Scout laser
                table.insert(enemyBolts, { x = shooter.x, y = shooter.y + 12, vx = 0, vy = 185, col = { 1.0, 0.35, 0.35 } })
            end
        end

        -- Player bolts
        local i = 1
        while i <= #playerBolts do
            local b = playerBolts[i]
            b.x = b.x + (b.vx or 0) * elapsed
            b.y = b.y + (b.vy or -300) * elapsed
            local remove = (b.y < 0 or b.x < 0 or b.x > ARENA_W)
            if not remove and ufo and math.abs(b.x - ufo.x) < 16 and math.abs(b.y - ufo.y) < 12 then
                state.score = state.score + 250
                table.insert(explosions, { x = ufo.x, y = ufo.y, t = 0 })
                MaybeDropPowerup(ufo.x, ufo.y, true)
                ufo = nil
                remove = true
            end
            if not remove then
                for _, inv in ipairs(aliveList) do
                    if math.abs(b.x - inv.x) < 14 and math.abs(b.y - inv.y) < 14 then
                        inv.hp = (inv.hp or 1) - 1
                        table.insert(explosions, { x = inv.x, y = inv.y, t = 0 })
                        if inv.hp <= 0 then
                            inv.alive = false
                            local info = INV_TYPES[inv.kind or "scout"]
                            state.score = state.score + info.pts
                            MaybeDropPowerup(inv.x, inv.y, false)
                        end
                        remove = true
                        break
                    end
                end
            end
            if remove then table.remove(playerBolts, i) else i = i + 1 end
        end

        -- Powerup drops
        i = 1
        while i <= #drops do
            local d = drops[i]
            d.y = d.y + 95 * elapsed
            local remove = (d.y > ARENA_H)
            if not remove and math.abs(d.x - state.shipX) < 18 and math.abs(d.y - (ARENA_H - 22)) < 16 then
                if d.kind == "SPREAD" then spreadTimer = 6
                elseif d.kind == "RAPID" then rapidTimer = 6
                elseif d.kind == "SHIELD" then shieldActive = true
                end
                state.score = state.score + 25
                remove = true
            end
            if remove then table.remove(drops, i) else i = i + 1 end
        end

        -- Enemy bolts
        i = 1
        while i <= #enemyBolts do
            local b = enemyBolts[i]
            b.x = b.x + (b.vx or 0) * elapsed
            b.y = b.y + (b.vy or 185) * elapsed
            local remove = (b.y > ARENA_H or b.x < 0 or b.x > ARENA_W)
            if not remove and math.abs(b.x - state.shipX) < 14 and math.abs(b.y - (ARENA_H - 22)) < 14 then
                table.insert(explosions, { x = state.shipX, y = ARENA_H - 22, t = 0 })
                if shieldActive then
                    shieldActive = false
                else
                    state.lives = state.lives - 1
                    if state.lives <= 0 then state.gameOver = true end
                end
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

function game:OnClearKeys()
    heldLeft = false
    heldRight = false
    heldFire = false
    btnMoveDir = 0
    btnFire = false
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
    drops = {}
    ufo = nil
    ufoTimer = 9
    spreadTimer = 0
    rapidTimer = 0
    shieldActive = false
    self:OnClearKeys()
    SpawnWave()
    Render()
end

function game:LoadState(saved)
    playerBolts = {}
    enemyBolts = {}
    explosions = {}
    drops = {}
    ufo = nil
    self:OnClearKeys()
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
    self:OnClearKeys()
    if not state.gameOver then state.paused = true end
end

function game:OnKeyDown(key)
    if key == "LEFT" or key == "A" then
        heldLeft = true
        return true
    elseif key == "RIGHT" or key == "D" then
        heldRight = true
        return true
    elseif key == "SPACE" then
        heldFire = true
        Shoot()
        return true
    elseif key == "P" then
        if not state.gameOver then state.paused = not state.paused; Render() end
        return true
    end
    return false
end

function game:OnKeyUp(key)
    if key == "LEFT" or key == "A" then
        heldLeft = false
    elseif key == "RIGHT" or key == "D" then
        heldRight = false
    elseif key == "SPACE" then
        heldFire = false
    end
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
