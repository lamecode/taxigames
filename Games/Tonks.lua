local _, TG = ...

local ARENA_W = 360
local ARENA_H = 310
local TANK_SZ = 24
local BULLET_SZ = 6

local TANK_TYPES = {
    scout = { hp = 1, speed = 92,  shootCd = 1.50, bulletSpeed = 200, pts = 100, col = { 1.00, 0.55, 0.35 } },
    rapid = { hp = 1, speed = 72,  shootCd = 0.78, bulletSpeed = 265, pts = 175, col = { 0.95, 0.35, 0.95 } },
    heavy = { hp = 2, speed = 52,  shootCd = 1.40, bulletSpeed = 220, pts = 225, col = { 0.90, 0.25, 0.25 } },
    boss  = { hp = 3, speed = 46,  shootCd = 0.95, bulletSpeed = 265, pts = 350, col = { 1.00, 0.82, 0.25 } },
}

local game = {
    id = "tonks",
    name = "Tonks",
    description = "Battle AI enemy tanks across random arenas. Dodge & fire!",
    tutorial = "Quest: Destroy every enemy tank in the arena to advance!\n\n" ..
               "Controls:\n" ..
               "• Hold WASD / Arrow Keys (or D-pad) to drive smoothly\n" ..
               "• Press Space (or FIRE) to shoot\n\n" ..
               "Enemy Tanks:\n" ..
               "• Orange Scout (1 HP): Fast mover\n" ..
               "• Purple Gunner (1 HP): Rapid-fire, fast shells\n" ..
               "• Red Heavy (2 HP) & Gold Boss (3 HP): Armored!",
}

local state = {
    px = 180, py = 270, pdir = "UP",
    lives = 3,
    score = 0,
    wave = 1,
    enemies = {},
    blocks = {},
    gameOver = false,
    paused = false,
}

local bullets = {}
local explosions = {}
local heldStack = {}
local heldBtnDir = nil
local playerAngle = 0
local fireCooldown = 0
local ui = {}
local enemyFrames = {}
local blockFrames = {}
local bulletFrames = {}
local expFrames = {}

local DIR_VEC = {
    UP    = { 0, -1, 0 },
    DOWN  = { 0, 1, math.pi },
    LEFT  = { -1, 0, math.pi / 2 },
    RIGHT = { 1, 0, -math.pi / 2 },
}

local function RectOverlap(x1, y1, w1, h1, x2, y2, w2, h2)
    return math.abs(x1 - x2) * 2 < (w1 + w2) and math.abs(y1 - y2) * 2 < (h1 + h2)
end

local function HitsBlock(x, y, sz)
    for _, b in ipairs(state.blocks) do
        if RectOverlap(x, y, sz, sz, b.x, b.y, b.w, b.h) then
            return true
        end
    end
    return false
end

local function SpawnWave()
    -- Randomly generate 4..7 obstacle blocks away from player & enemy spawns
    state.blocks = {}
    local targetBlocks = math.random(4, 7)
    for _ = 1, 40 do
        if #state.blocks >= targetBlocks then break end
        local w = math.random(28, 50)
        local h = math.random(20, 32)
        local bx = math.random(44, ARENA_W - 44)
        local by = math.random(68, ARENA_H - 68)
        local nearPlayer = RectOverlap(bx, by, w + 32, h + 32, 180, 270, TANK_SZ, TANK_SZ)
        local overlapsOther = false
        for _, ob in ipairs(state.blocks) do
            if RectOverlap(bx, by, w + 16, h + 16, ob.x, ob.y, ob.w, ob.h) then
                overlapsOther = true
                break
            end
        end
        if not nearPlayer and not overlapsOther then
            table.insert(state.blocks, { x = bx, y = by, w = w, h = h })
        end
    end

    state.enemies = {}
    local count = math.min(6, 2 + math.floor(state.wave / 2))
    local dirs = { "UP", "DOWN", "LEFT", "RIGHT" }
    for i = 1, count do
        local ex = 40 + ((i - 1) * (ARENA_W - 80) / math.max(1, count - 1))
        local roll = math.random()
        local kind = "scout"
        if state.wave >= 3 and i == 1 and roll < 0.35 then
            kind = "boss"
        elseif roll < 0.30 then
            kind = "rapid"
        elseif roll < 0.60 then
            kind = "heavy"
        end
        local info = TANK_TYPES[kind]
        table.insert(state.enemies, {
            x = ex,
            y = 32,
            dir = dirs[math.random(1, 4)],
            kind = kind,
            hp = info.hp,
            maxHp = info.hp,
            moveTimer = 0.6 + math.random(),
            shootTimer = info.shootCd * (0.6 + math.random() * 0.6),
        })
    end
end

local function AddExplosion(x, y, r, g, b)
    table.insert(explosions, { x = x, y = y, t = 0, r = r, g = g, b = b })
end

local function FireBullet(x, y, dir, isPlayer, speedOverride)
    local v = DIR_VEC[dir]
    local spd = speedOverride or 220
    table.insert(bullets, {
        x = x + v[1] * 14,
        y = y + v[2] * 14,
        vx = v[1] * spd,
        vy = v[2] * spd,
        isPlayer = isPlayer,
    })
end

local function Render()
    if not game.frame then return end

    -- Player
    ui.player:ClearAllPoints()
    ui.player:SetPoint("CENTER", ui.arena, "TOPLEFT", state.px, -state.py)
    ui.playerTex:SetRotation(playerAngle)

    -- Blocks
    for i = 1, 8 do
        local bf = blockFrames[i]
        local b = state.blocks[i]
        if b then
            bf:SetSize(b.w, b.h)
            bf:ClearAllPoints()
            bf:SetPoint("CENTER", ui.arena, "TOPLEFT", b.x, -b.y)
            bf:Show()
        else
            bf:Hide()
        end
    end

    -- Enemies
    for i = 1, 6 do
        local ef = enemyFrames[i]
        local e = state.enemies[i]
        if e then
            local info = TANK_TYPES[e.kind or "scout"]
            if e.hp and e.maxHp and e.hp < e.maxHp then
                ef.tex:SetVertexColor(1.0, 0.75, 0.45, 1)
            else
                ef.tex:SetVertexColor(info.col[1], info.col[2], info.col[3], 1)
            end
            ef:ClearAllPoints()
            ef:SetPoint("CENTER", ui.arena, "TOPLEFT", e.x, -e.y)
            ef.tex:SetRotation(DIR_VEC[e.dir][3])
            ef:Show()
        else
            ef:Hide()
        end
    end

    -- Bullets
    for i = 1, 20 do
        local bf = bulletFrames[i]
        local b = bullets[i]
        if b then
            bf:ClearAllPoints()
            bf:SetPoint("CENTER", ui.arena, "TOPLEFT", b.x, -b.y)
            bf:SetColorTexture(b.isPlayer and 0.4 or 1.0, b.isPlayer and 1.0 or 0.35, b.isPlayer and 0.6 or 0.3, 1)
            bf:Show()
        else
            bf:Hide()
        end
    end

    -- Explosions
    for i = 1, 10 do
        local xf = expFrames[i]
        local ex = explosions[i]
        if ex then
            local p = ex.t / 0.18
            local sz = 10 + p * 22
            xf:SetSize(sz, sz)
            xf:ClearAllPoints()
            xf:SetPoint("CENTER", ui.arena, "TOPLEFT", ex.x, -ex.y)
            xf:SetColorTexture(ex.r, ex.g, ex.b, 1 - p)
            xf:Show()
        else
            xf:Hide()
        end
    end

    local stats = TG:GetStatsTable(game.id)
    if state.score > (stats.topScore or 0) then stats.topScore = state.score end
    if state.wave > (stats.bestWave or 1) then stats.bestWave = state.wave end

    if state.gameOver then
        ui.overlayText:SetText("DESTROYED!\nClick New Game")
        ui.overlay:Show()
        TG:SetStatusText("Game Over! Score: " .. state.score)
    elseif state.paused then
        ui.overlayText:SetText("PAUSED\nClick Resume or Press P")
        ui.overlay:Show()
        TG:SetStatusText("Paused - Quest: Kill " .. #state.enemies .. " tanks")
    else
        ui.overlay:Hide()
        TG:SetStatusText("Quest: Kill all tanks (" .. #state.enemies .. " left)  |  Lives: " .. state.lives)
    end
    ui.pauseBtn.label:SetText(state.paused and "Resume" or "Pause")
end

local function MovePlayer(dir, dist)
    state.pdir = dir
    local v = DIR_VEC[dir]
    local nx = math.max(14, math.min(ARENA_W - 14, state.px + v[1] * dist))
    local ny = math.max(14, math.min(ARENA_H - 14, state.py + v[2] * dist))
    if not HitsBlock(nx, ny, TANK_SZ - 4) then
        state.px, state.py = nx, ny
    else
        -- Smooth corner slide nudge
        for _, offset in ipairs({ -6, 6 }) do
            if v[1] ~= 0 then
                local sy = math.max(14, math.min(ARENA_H - 14, state.py + offset * math.min(1, dist * 0.25)))
                if not HitsBlock(nx, sy, TANK_SZ - 4) then
                    state.px, state.py = nx, sy
                    return
                end
            else
                local sx = math.max(14, math.min(ARENA_W - 14, state.px + offset * math.min(1, dist * 0.25)))
                if not HitsBlock(sx, ny, TANK_SZ - 4) then
                    state.px, state.py = sx, ny
                    return
                end
            end
        end
    end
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
    arena:SetBackdropColor(0.06, 0.08, 0.06, 1)
    arena:SetBackdropBorderColor(0.35, 0.42, 0.35, 1)
    arena:SetClipsChildren(true)
    ui.arena = arena

    local player = CreateFrame("Frame", nil, arena)
    player:SetSize(TANK_SZ, TANK_SZ)
    local pTex = player:CreateTexture(nil, "ARTWORK")
    pTex:SetAllPoints(player)
    pTex:SetTexture("Interface\\AddOns\\TaxiGames\\assets\\tank_player.png")
    ui.player = player
    ui.playerTex = pTex

    for i = 1, 8 do
        local bf = CreateFrame("Frame", nil, arena, "BackdropTemplate")
        bf:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
        bf:SetBackdropColor(0.28, 0.25, 0.20, 1)
        bf:SetBackdropBorderColor(0.55, 0.48, 0.35, 1)
        bf:Hide()
        blockFrames[i] = bf
    end

    for i = 1, 6 do
        local ef = CreateFrame("Frame", nil, arena)
        ef:SetSize(TANK_SZ, TANK_SZ)
        local tex = ef:CreateTexture(nil, "ARTWORK")
        tex:SetAllPoints(ef)
        tex:SetTexture("Interface\\AddOns\\TaxiGames\\assets\\tank_enemy.png")
        ef.tex = tex
        ef:Hide()
        enemyFrames[i] = ef
    end

    for i = 1, 20 do
        local tex = arena:CreateTexture(nil, "OVERLAY")
        tex:SetSize(BULLET_SZ, BULLET_SZ)
        tex:Hide()
        bulletFrames[i] = tex
    end

    for i = 1, 10 do
        local tex = arena:CreateTexture(nil, "OVERLAY")
        tex:Hide()
        expFrames[i] = tex
    end

    local overlay = CreateFrame("Frame", nil, arena, "BackdropTemplate")
    overlay:SetAllPoints(arena)
    overlay:SetFrameLevel(arena:GetFrameLevel() + 10)
    overlay:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8" })
    overlay:SetBackdropColor(0, 0, 0, 0.72)
    overlay:Hide()
    local overlayText = overlay:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    overlayText:SetPoint("CENTER")
    overlayText:SetJustifyH("CENTER")
    ui.overlay = overlay
    ui.overlayText = overlayText

    -- Controls below arena (holdable D-pad)
    local function BindHold(btn, dir)
        btn:SetScript("OnMouseDown", function() heldBtnDir = dir end)
        btn:SetScript("OnMouseUp", function() if heldBtnDir == dir then heldBtnDir = nil end end)
        btn:SetScript("OnLeave", function() if heldBtnDir == dir then heldBtnDir = nil end end)
    end

    local ctrlY = -ARENA_H - 22
    local upBtn = TG:CreateFlatButton(f, 38, 22, "^")
    upBtn:SetPoint("TOPLEFT", f, "TOPLEFT", 66, ctrlY)
    BindHold(upBtn, "UP")

    local downBtn = TG:CreateFlatButton(f, 38, 22, "v")
    downBtn:SetPoint("TOP", upBtn, "BOTTOM", 0, -4)
    BindHold(downBtn, "DOWN")

    local leftBtn = TG:CreateFlatButton(f, 38, 22, "<")
    leftBtn:SetPoint("RIGHT", downBtn, "LEFT", -4, 0)
    BindHold(leftBtn, "LEFT")

    local rightBtn = TG:CreateFlatButton(f, 38, 22, ">")
    rightBtn:SetPoint("LEFT", downBtn, "RIGHT", 4, 0)
    BindHold(rightBtn, "RIGHT")

    local fireBtn = TG:CreateFlatButton(f, 88, 26, "FIRE (Space)", { 0.45, 0.18, 0.18 })
    fireBtn:SetPoint("LEFT", rightBtn, "RIGHT", 22, 12)
    fireBtn:SetScript("OnClick", function()
        if not state.paused and not state.gameOver and fireCooldown <= 0 then
            FireBullet(state.px, state.py, state.pdir, true)
            fireCooldown = 0.25
        end
    end)

    local pauseBtn = TG:CreateFlatButton(f, 74, 26, "Pause")
    pauseBtn:SetPoint("LEFT", fireBtn, "RIGHT", 10, 0)
    pauseBtn:SetScript("OnClick", function()
        if not state.gameOver then
            state.paused = not state.paused
            Render()
        end
    end)
    ui.pauseBtn = pauseBtn

    f:SetScript("OnUpdate", function(_, elapsed)
        if not f:IsShown() or state.gameOver or state.paused then return end
        elapsed = math.min(elapsed, 0.05)
        fireCooldown = math.max(0, fireCooldown - elapsed)

        local activeDir = heldBtnDir or heldStack[#heldStack]
        if activeDir then
            MovePlayer(activeDir, 135 * elapsed)
        end

        -- Smooth rotation interpolation
        local targetAng = DIR_VEC[state.pdir][3]
        local diff = (targetAng - playerAngle + math.pi) % (2 * math.pi) - math.pi
        if math.abs(diff) > 0.02 then
            playerAngle = playerAngle + diff * math.min(1, elapsed * 18)
        else
            playerAngle = targetAng
        end

        -- Update enemies
        local dirs = { "UP", "DOWN", "LEFT", "RIGHT" }
        for _, e in ipairs(state.enemies) do
            local info = TANK_TYPES[e.kind or "scout"]
            e.moveTimer = e.moveTimer - elapsed
            e.shootTimer = e.shootTimer - elapsed
            local v = DIR_VEC[e.dir]
            local nx = e.x + v[1] * info.speed * elapsed
            local ny = e.y + v[2] * info.speed * elapsed
            if nx < 14 or nx > ARENA_W - 14 or ny < 14 or ny > ARENA_H - 14 or HitsBlock(nx, ny, TANK_SZ - 2) or e.moveTimer <= 0 then
                e.dir = dirs[math.random(1, 4)]
                e.moveTimer = 0.7 + math.random() * 1.1
            else
                e.x, e.y = nx, ny
            end
            if e.shootTimer <= 0 then
                e.shootTimer = info.shootCd * (0.75 + math.random() * 0.5)
                FireBullet(e.x, e.y, e.dir, false, info.bulletSpeed)
            end
        end

        -- Update bullets
        local i = 1
        while i <= #bullets do
            local b = bullets[i]
            b.x = b.x + b.vx * elapsed
            b.y = b.y + b.vy * elapsed
            local remove = false
            if b.x < 4 or b.x > ARENA_W - 4 or b.y < 4 or b.y > ARENA_H - 4 or HitsBlock(b.x, b.y, BULLET_SZ) then
                AddExplosion(b.x, b.y, 1.0, 0.75, 0.30)
                remove = true
            elseif b.isPlayer then
                for ei = #state.enemies, 1, -1 do
                    local e = state.enemies[ei]
                    if RectOverlap(b.x, b.y, BULLET_SZ, BULLET_SZ, e.x, e.y, TANK_SZ, TANK_SZ) then
                        e.hp = (e.hp or 1) - 1
                        AddExplosion(e.x, e.y, 1.0, 0.45, 0.20)
                        if e.hp <= 0 then
                            local info = TANK_TYPES[e.kind or "scout"]
                            table.remove(state.enemies, ei)
                            state.score = state.score + info.pts
                        end
                        remove = true
                        break
                    end
                end
            else
                if RectOverlap(b.x, b.y, BULLET_SZ, BULLET_SZ, state.px, state.py, TANK_SZ, TANK_SZ) then
                    AddExplosion(state.px, state.py, 1.0, 0.25, 0.25)
                    state.lives = state.lives - 1
                    if state.lives <= 0 then
                        state.gameOver = true
                    else
                        state.px, state.py = 180, 270
                    end
                    remove = true
                end
            end
            if remove then table.remove(bullets, i) else i = i + 1 end
        end

        -- Update explosions
        local xi = 1
        while xi <= #explosions do
            explosions[xi].t = explosions[xi].t + elapsed
            if explosions[xi].t >= 0.18 then
                table.remove(explosions, xi)
            else
                xi = xi + 1
            end
        end

        if #state.enemies == 0 and not state.gameOver then
            state.wave = state.wave + 1
            SpawnWave()
        end

        Render()
    end)

    return f
end

function game:Reset()
    state.px, state.py, state.pdir = 180, 270, "UP"
    playerAngle = DIR_VEC[state.pdir][3]
    state.lives = 3
    state.score = 0
    state.wave = 1
    state.gameOver = false
    state.paused = false
    bullets = {}
    explosions = {}
    heldStack = {}
    heldBtnDir = nil
    SpawnWave()
    Render()
end

function game:LoadState(saved)
    bullets = {}
    explosions = {}
    heldStack = {}
    heldBtnDir = nil
    if saved and saved.enemies then
        state.px = saved.px or 180
        state.py = saved.py or 270
        state.pdir = saved.pdir or "UP"
        playerAngle = DIR_VEC[state.pdir][3]
        state.lives = saved.lives or 3
        state.score = saved.score or 0
        state.wave = saved.wave or 1
        state.enemies = saved.enemies
        state.blocks = saved.blocks or {}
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
        px = state.px, py = state.py, pdir = state.pdir,
        lives = state.lives, score = state.score, wave = state.wave,
        enemies = TG.DeepCopy(state.enemies),
        blocks = TG.DeepCopy(state.blocks),
        gameOver = state.gameOver,
    }
end

local KEY_TO_DIR = {
    LEFT = "LEFT", A = "LEFT",
    RIGHT = "RIGHT", D = "RIGHT",
    UP = "UP", W = "UP",
    DOWN = "DOWN", S = "DOWN",
}

local function PushHeldDir(dir)
    for i = #heldStack, 1, -1 do
        if heldStack[i] == dir then
            table.remove(heldStack, i)
        end
    end
    table.insert(heldStack, dir)
end

local function PopHeldDir(dir)
    for i = #heldStack, 1, -1 do
        if heldStack[i] == dir then
            table.remove(heldStack, i)
        end
    end
end

function game:OnClearKeys()
    heldStack = {}
    heldBtnDir = nil
end

function game:OnHide()
    self:OnClearKeys()
    if not state.gameOver then state.paused = true end
end

function game:OnKeyDown(key)
    local dir = KEY_TO_DIR[key]
    if dir then
        PushHeldDir(dir)
        return true
    elseif key == "SPACE" then
        if not state.paused and not state.gameOver and fireCooldown <= 0 then
            FireBullet(state.px, state.py, state.pdir, true)
            fireCooldown = 0.25
        end
        return true
    elseif key == "P" then
        if not state.gameOver then state.paused = not state.paused; Render() end
        return true
    end
    return false
end

function game:OnKeyUp(key)
    local dir = KEY_TO_DIR[key]
    if dir then
        PopHeldDir(dir)
    end
end

function game:GetStats()
    local stats = TG:GetStatsTable(self.id)
    return {
        { label = "Quest", value = "Kill " .. #state.enemies .. " tanks" },
        { label = "Level", value = state.wave },
        { label = "Score", value = state.score },
        { label = "Top Score", value = stats.topScore or 0 },
        { label = "Lives", value = state.lives },
    }
end

TG:RegisterGame(game)
