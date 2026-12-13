local _, TG = ...

local SIZE = 16
local CELL = 18

local game = {
    id = "serpent",
    name = "Serpent",
    description = "Eat arcane orbs to grow longer without biting yourself.",
}

local state = {
    snake = {},
    dir = "RIGHT",
    nextDir = "RIGHT",
    food = { 8, 12 },
    score = 0,
    best = 0,
    gameOver = false,
    paused = false,
}

local tickTimer = 0
local pulseTime = 0
local eatFlashTimer = 0
local cells = {}
local sprites = {}
local ui = {}

local HEAD_ROT = {
    UP = 0,
    DOWN = math.pi,
    LEFT = math.pi / 2,
    RIGHT = -math.pi / 2,
}

local OPPOSITE = {
    UP = "DOWN",
    DOWN = "UP",
    LEFT = "RIGHT",
    RIGHT = "LEFT",
}

local function SpawnFood()
    local occupied = {}
    for _, seg in ipairs(state.snake) do
        occupied[seg[1] .. "," .. seg[2]] = true
    end
    local empty = {}
    for r = 1, SIZE do
        for c = 1, SIZE do
            if not occupied[r .. "," .. c] then
                table.insert(empty, { r, c })
            end
        end
    end
    if #empty > 0 then
        state.food = empty[math.random(1, #empty)]
    end
end

local function Render()
    if not game.frame then
        return
    end
    for r = 1, SIZE do
        for c = 1, SIZE do
            cells[r][c]:SetColorTexture(0.08, 0.09, 0.13, 1)
            sprites[r][c]:Hide()
        end
    end

    if state.food then
        local fr, fc = state.food[1], state.food[2]
        if sprites[fr] and sprites[fr][fc] then
            local sp = sprites[fr][fc]
            local p = 0.78 + 0.22 * math.sin(pulseTime * 5)
            sp:SetTexture("Interface\\AddOns\\TaxiGames\\assets\\snake_orb.png")
            sp:SetRotation(0)
            sp:SetVertexColor(1, 1, 1, p)
            sp:Show()
        end
    end

    for i, seg in ipairs(state.snake) do
        local r, c = seg[1], seg[2]
        if sprites[r] and sprites[r][c] then
            local sp = sprites[r][c]
            if i == 1 then
                sp:SetTexture("Interface\\AddOns\\TaxiGames\\assets\\snake_head.png")
                sp:SetRotation(HEAD_ROT[state.dir] or 0)
                if eatFlashTimer > 0 then
                    sp:SetVertexColor(1.0, 1.0, 0.75, 1)
                else
                    sp:SetVertexColor(1, 1, 1, 1)
                end
            else
                sp:SetTexture("Interface\\AddOns\\TaxiGames\\assets\\snake_body.png")
                sp:SetRotation(0)
                sp:SetVertexColor(1, 1, 1, 1)
            end
            sp:Show()
        end
    end

    if state.score > state.best then
        state.best = state.score
    end
    local stats = TG:GetStatsTable(game.id)
    if state.score > (stats.topScore or 0) then stats.topScore = state.score end
    if state.best > (stats.topScore or 0) then stats.topScore = state.best end
    state.best = stats.topScore or state.best
    if #state.snake > (stats.bestLength or 0) then stats.bestLength = #state.snake end

    if state.gameOver then
        ui.overlayText:SetText("GAME OVER\nClick New Game")
        ui.overlay:Show()
        TG:SetStatusText("Game Over! Score: " .. state.score .. "  |  Best: " .. state.best)
    elseif state.paused then
        ui.overlayText:SetText("PAUSED\nClick Resume or Press P")
        ui.overlay:Show()
        TG:SetStatusText("Paused - Score: " .. state.score .. "  |  Best: " .. state.best)
    else
        ui.overlay:Hide()
        TG:SetStatusText("Score: " .. state.score .. "  |  Best: " .. state.best)
    end
    ui.pauseBtn.label:SetText(state.paused and "Resume" or "Pause")
end

local function Step()
    if state.gameOver or state.paused then
        return
    end
    state.dir = state.nextDir
    local head = state.snake[1]
    local nr, nc = head[1], head[2]
    if state.dir == "UP" then nr = nr - 1
    elseif state.dir == "DOWN" then nr = nr + 1
    elseif state.dir == "LEFT" then nc = nc - 1
    elseif state.dir == "RIGHT" then nc = nc + 1
    end

    if nr < 1 then
        nr = SIZE
    elseif nr > SIZE then
        nr = 1
    end
    if nc < 1 then
        nc = SIZE
    elseif nc > SIZE then
        nc = 1
    end

    local ate = (state.food and nr == state.food[1] and nc == state.food[2])
    local checkLen = ate and #state.snake or (#state.snake - 1)
    for i = 1, checkLen do
        if state.snake[i][1] == nr and state.snake[i][2] == nc then
            state.gameOver = true
            Render()
            return
        end
    end

    table.insert(state.snake, 1, { nr, nc })
    if ate then
        state.score = state.score + 10
        eatFlashTimer = 0.16
        SpawnFood()
    else
        table.remove(state.snake)
    end
    Render()
end

local function SetDir(newDir)
    if state.gameOver then
        return
    end
    if state.paused then
        state.paused = false
    end
    if OPPOSITE[state.dir] ~= newDir then
        state.nextDir = newDir
    end
    Render()
end

function game:Create(parent)
    local f = CreateFrame("Frame", nil, parent)

    local boardSize = SIZE * CELL + 4
    local board = CreateFrame("Frame", nil, f, "BackdropTemplate")
    board:SetSize(boardSize, boardSize)
    board:SetPoint("TOP", f, "TOP", 0, -14)
    board:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        edgeSize = 1,
    })
    board:SetBackdropColor(0.04, 0.05, 0.07, 1)
    board:SetBackdropBorderColor(0.32, 0.35, 0.44, 1)

    for r = 1, SIZE do
        cells[r] = {}
        sprites[r] = {}
        for c = 1, SIZE do
            local tex = board:CreateTexture(nil, "ARTWORK")
            tex:SetSize(CELL - 1, CELL - 1)
            tex:SetPoint("TOPLEFT", board, "TOPLEFT", 2 + (c - 1) * CELL, -2 - (r - 1) * CELL)
            cells[r][c] = tex

            local sp = board:CreateTexture(nil, "OVERLAY")
            sp:SetSize(CELL, CELL)
            sp:SetPoint("CENTER", tex, "CENTER")
            sp:Hide()
            sprites[r][c] = sp
        end
    end

    local overlay = CreateFrame("Frame", nil, board, "BackdropTemplate")
    overlay:SetAllPoints(board)
    overlay:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8" })
    overlay:SetBackdropColor(0, 0, 0, 0.70)
    overlay:Hide()
    local overlayText = overlay:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    overlayText:SetPoint("CENTER")
    overlayText:SetJustifyH("CENTER")
    ui.overlay = overlay
    ui.overlayText = overlayText

    -- Controls below board
    local upBtn = TG:CreateFlatButton(f, 44, 24, "^")
    upBtn:SetPoint("TOP", board, "BOTTOM", -40, -12)
    upBtn:SetScript("OnClick", function() SetDir("UP") end)

    local downBtn = TG:CreateFlatButton(f, 44, 24, "v")
    downBtn:SetPoint("TOP", upBtn, "BOTTOM", 0, -4)
    downBtn:SetScript("OnClick", function() SetDir("DOWN") end)

    local leftBtn = TG:CreateFlatButton(f, 44, 24, "<")
    leftBtn:SetPoint("RIGHT", downBtn, "LEFT", -6, 0)
    leftBtn:SetScript("OnClick", function() SetDir("LEFT") end)

    local rightBtn = TG:CreateFlatButton(f, 44, 24, ">")
    rightBtn:SetPoint("LEFT", downBtn, "RIGHT", 6, 0)
    rightBtn:SetScript("OnClick", function() SetDir("RIGHT") end)

    local pauseBtn = TG:CreateFlatButton(f, 80, 26, "Pause")
    pauseBtn:SetPoint("LEFT", rightBtn, "RIGHT", 18, 14)
    pauseBtn:SetScript("OnClick", function()
        if not state.gameOver then
            state.paused = not state.paused
            Render()
        end
    end)
    ui.pauseBtn = pauseBtn

    f:SetScript("OnUpdate", function(_, elapsed)
        if not f:IsShown() or state.gameOver or state.paused then
            return
        end
        pulseTime = pulseTime + elapsed
        if eatFlashTimer > 0 then
            eatFlashTimer = math.max(0, eatFlashTimer - elapsed)
        end
        if state.food and sprites[state.food[1]] and sprites[state.food[1]][state.food[2]] then
            local p = 0.78 + 0.22 * math.sin(pulseTime * 5)
            sprites[state.food[1]][state.food[2]]:SetVertexColor(1, 1, 1, p)
        end
        local speed = math.max(0.08, 0.18 - math.floor(state.score / 50) * 0.01)
        tickTimer = tickTimer + elapsed
        if tickTimer >= speed then
            tickTimer = 0
            Step()
        end
    end)

    return f
end

function game:Reset()
    state.snake = { { 8, 6 }, { 8, 5 }, { 8, 4 } }
    state.dir = "RIGHT"
    state.nextDir = "RIGHT"
    state.score = 0
    state.gameOver = false
    state.paused = false
    tickTimer = 0
    SpawnFood()
    Render()
end

function game:LoadState(saved)
    if saved and saved.snake and #saved.snake > 0 then
        state.snake = saved.snake
        state.dir = saved.dir or "RIGHT"
        state.nextDir = saved.nextDir or state.dir
        state.food = saved.food or { 8, 12 }
        state.score = saved.score or 0
        state.best = saved.best or 0
        state.gameOver = saved.gameOver or false
        state.paused = true
        tickTimer = 0
        Render()
    else
        self:Reset()
    end
end

function game:SaveState()
    return {
        inProgress = not state.gameOver,
        snake = TG.DeepCopy(state.snake),
        dir = state.dir,
        nextDir = state.nextDir,
        food = TG.DeepCopy(state.food),
        score = state.score,
        best = state.best,
        gameOver = state.gameOver,
    }
end

function game:OnHide()
    if not state.gameOver then
        state.paused = true
    end
end

function game:OnKeyDown(key)
    if key == "LEFT" or key == "A" then
        SetDir("LEFT")
        return true
    elseif key == "RIGHT" or key == "D" then
        SetDir("RIGHT")
        return true
    elseif key == "UP" or key == "W" then
        SetDir("UP")
        return true
    elseif key == "DOWN" or key == "S" then
        SetDir("DOWN")
        return true
    elseif key == "P" then
        if not state.gameOver then
            state.paused = not state.paused
            Render()
        end
        return true
    end
    return false
end

function game:GetStats()
    local stats = TG:GetStatsTable(self.id)
    return {
        { label = "Score", value = state.score },
        { label = "Top Score", value = math.max(state.best, stats.topScore or 0) },
        { label = "Length", value = #state.snake },
        { label = "Longest Serpent", value = math.max(#state.snake, stats.bestLength or 0) },
    }
end

TG:RegisterGame(game)
