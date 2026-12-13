local _, TG = ...

local COLS = 10
local ROWS = 20
local CELL = 19

local COLORS = {
    [1] = { 0.20, 0.85, 0.95 }, -- I: Cyan
    [2] = { 0.95, 0.82, 0.20 }, -- O: Gold
    [3] = { 0.72, 0.35, 0.92 }, -- T: Arcane Purple
    [4] = { 0.30, 0.88, 0.42 }, -- S: Fel Green
    [5] = { 0.92, 0.28, 0.28 }, -- Z: Ruby Red
    [6] = { 0.28, 0.48, 0.95 }, -- J: Frost Blue
    [7] = { 0.95, 0.55, 0.20 }, -- L: Ember Orange
}

-- 4 rotations per piece, each rotation is 4 {x, y} offsets
local SHAPES = {
    -- I
    {
        { {0,1}, {1,1}, {2,1}, {3,1} },
        { {2,0}, {2,1}, {2,2}, {2,3} },
        { {0,2}, {1,2}, {2,2}, {3,2} },
        { {1,0}, {1,1}, {1,2}, {1,3} },
    },
    -- O
    {
        { {1,0}, {2,0}, {1,1}, {2,1} },
        { {1,0}, {2,0}, {1,1}, {2,1} },
        { {1,0}, {2,0}, {1,1}, {2,1} },
        { {1,0}, {2,0}, {1,1}, {2,1} },
    },
    -- T
    {
        { {1,0}, {0,1}, {1,1}, {2,1} },
        { {1,0}, {1,1}, {2,1}, {1,2} },
        { {0,1}, {1,1}, {2,1}, {1,2} },
        { {1,0}, {0,1}, {1,1}, {1,2} },
    },
    -- S
    {
        { {1,0}, {2,0}, {0,1}, {1,1} },
        { {1,0}, {1,1}, {2,1}, {2,2} },
        { {1,1}, {2,1}, {0,2}, {1,2} },
        { {0,0}, {0,1}, {1,1}, {1,2} },
    },
    -- Z
    {
        { {0,0}, {1,0}, {1,1}, {2,1} },
        { {2,0}, {1,1}, {2,1}, {1,2} },
        { {0,1}, {1,1}, {1,2}, {2,2} },
        { {1,0}, {0,1}, {1,1}, {0,2} },
    },
    -- J
    {
        { {0,0}, {0,1}, {1,1}, {2,1} },
        { {1,0}, {2,0}, {1,1}, {1,2} },
        { {0,1}, {1,1}, {2,1}, {2,2} },
        { {1,0}, {1,1}, {0,2}, {1,2} },
    },
    -- L
    {
        { {2,0}, {0,1}, {1,1}, {2,1} },
        { {1,0}, {1,1}, {1,2}, {2,2} },
        { {0,1}, {1,1}, {2,1}, {0,2} },
        { {0,0}, {1,0}, {1,1}, {1,2} },
    },
}

local game = {
    id = "runic_blocks",
    name = "Runic Blocks",
    description = "Stack falling rune blocks and clear full lines.",
    tutorial = "Arrange falling rune blocks to complete full horizontal lines.\n\n" ..
               "Controls (hover window):\n" ..
               "• A/D or Left/Right: Move  |  W or Up: Rotate\n" ..
               "• S or Down: Soft Drop     |  Space: Hard Drop\n" ..
               "• P: Pause / Resume",
}

local state = {
    board = {},
    curType = 1,
    curRot = 1,
    curX = 4,
    curY = 1,
    nextType = 2,
    score = 0,
    lines = 0,
    level = 1,
    gameOver = false,
    paused = false,
}

local dropTimer = 0
local flashRows = nil
local flashTimer = 0
local FLASH_DURATION = 0.14
local cells = {}
local previewCells = {}
local ui = {}

local function EmptyBoard()
    local b = {}
    for r = 1, ROWS do
        b[r] = {}
        for c = 1, COLS do
            b[r][c] = 0
        end
    end
    return b
end

local function CanPlace(pieceType, rot, px, py)
    local shape = SHAPES[pieceType][rot]
    for i = 1, 4 do
        local x = px + shape[i][1]
        local y = py + shape[i][2]
        if x < 1 or x > COLS or y < 1 or y > ROWS then
            return false
        end
        if state.board[y][x] ~= 0 then
            return false
        end
    end
    return true
end

local function SpawnPiece()
    state.curType = state.nextType or math.random(1, 7)
    state.nextType = math.random(1, 7)
    state.curRot = 1
    state.curX = 4
    state.curY = 1
    if not CanPlace(state.curType, state.curRot, state.curX, state.curY) then
        state.gameOver = true
    end
end

local function FindFullRows()
    local fullList = {}
    for r = 1, ROWS do
        local full = true
        for c = 1, COLS do
            if state.board[r][c] == 0 then
                full = false
                break
            end
        end
        if full then
            table.insert(fullList, r)
        end
    end
    return fullList
end

local function CollapseRows(rowsToClear)
    local clearSet = {}
    for _, r in ipairs(rowsToClear) do
        clearSet[r] = true
    end
    local newBoard = EmptyBoard()
    local dst = ROWS
    for src = ROWS, 1, -1 do
        if not clearSet[src] then
            for c = 1, COLS do
                newBoard[dst][c] = state.board[src][c]
            end
            dst = dst - 1
        end
    end
    state.board = newBoard

    local cleared = #rowsToClear
    if cleared > 0 then
        local pts = { 100, 300, 500, 800 }
        state.score = state.score + (pts[cleared] or 800) * state.level
        state.lines = state.lines + cleared
        state.level = math.floor(state.lines / 10) + 1
    end
end

local function LockPiece()
    local shape = SHAPES[state.curType][state.curRot]
    for i = 1, 4 do
        local x = state.curX + shape[i][1]
        local y = state.curY + shape[i][2]
        if y >= 1 and y <= ROWS and x >= 1 and x <= COLS then
            state.board[y][x] = state.curType
        end
    end
    local fullList = FindFullRows()
    if #fullList > 0 and game.frame and game.frame:IsShown() then
        flashRows = fullList
        flashTimer = FLASH_DURATION
    else
        if #fullList > 0 then
            CollapseRows(fullList)
        end
        SpawnPiece()
    end
end

local function Render()
    if not game.frame then
        return
    end

    -- Clear grid
    local flashSet = {}
    if flashRows then
        for _, r in ipairs(flashRows) do
            flashSet[r] = true
        end
    end

    for r = 1, ROWS do
        for c = 1, COLS do
            local v = state.board[r] and state.board[r][c] or 0
            local tex = cells[r][c]
            if flashSet[r] then
                tex:SetColorTexture(1.0, 0.96, 0.70, 1)
            elseif v ~= 0 then
                local col = COLORS[v]
                tex:SetColorTexture(col[1], col[2], col[3], 1)
            else
                tex:SetColorTexture(0.09, 0.10, 0.14, 1)
            end
        end
    end

    -- Draw ghost & active piece
    if not state.gameOver and not flashRows then
        local shape = SHAPES[state.curType][state.curRot]
        local col = COLORS[state.curType]

        local ghostY = state.curY
        while CanPlace(state.curType, state.curRot, state.curX, ghostY + 1) do
            ghostY = ghostY + 1
        end
        if ghostY > state.curY then
            for i = 1, 4 do
                local x = state.curX + shape[i][1]
                local y = ghostY + shape[i][2]
                if y >= 1 and y <= ROWS and x >= 1 and x <= COLS then
                    cells[y][x]:SetColorTexture(0.09 + col[1] * 0.25, 0.10 + col[2] * 0.25, 0.14 + col[3] * 0.25, 1)
                end
            end
        end

        for i = 1, 4 do
            local x = state.curX + shape[i][1]
            local y = state.curY + shape[i][2]
            if y >= 1 and y <= ROWS and x >= 1 and x <= COLS then
                cells[y][x]:SetColorTexture(col[1], col[2], col[3], 1)
            end
        end
    end

    -- Draw next preview
    for r = 1, 4 do
        for c = 1, 4 do
            previewCells[r][c]:SetColorTexture(0.08, 0.09, 0.12, 1)
        end
    end
    local nShape = SHAPES[state.nextType][1]
    local nCol = COLORS[state.nextType]
    for i = 1, 4 do
        local x = nShape[i][1] + 1
        local y = nShape[i][2] + 1
        if previewCells[y] and previewCells[y][x] then
            previewCells[y][x]:SetColorTexture(nCol[1], nCol[2], nCol[3], 1)
        end
    end

    ui.scoreVal:SetText(tostring(state.score))
    ui.linesVal:SetText(tostring(state.lines))
    ui.levelVal:SetText(tostring(state.level))

    local stats = TG:GetStatsTable(game.id)
    if state.score > (stats.topScore or 0) then stats.topScore = state.score end
    if state.lines > (stats.bestLines or 0) then stats.bestLines = state.lines end
    if state.level > (stats.bestLevel or 1) then stats.bestLevel = state.level end

    if state.gameOver then
        ui.overlayText:SetText("GAME OVER\nClick New Game")
        ui.overlay:Show()
        TG:SetStatusText("Game Over! Score: " .. state.score)
    elseif state.paused then
        ui.overlayText:SetText("PAUSED\nClick Resume or Press P")
        ui.overlay:Show()
        TG:SetStatusText("Paused - Score: " .. state.score)
    else
        ui.overlay:Hide()
        TG:SetStatusText("Score: " .. state.score .. "  |  Lines: " .. state.lines)
    end

    ui.pauseBtn.label:SetText(state.paused and "Resume" or "Pause")
end

local function Move(dx, dy)
    if state.gameOver or state.paused or flashRows then
        return false
    end
    if CanPlace(state.curType, state.curRot, state.curX + dx, state.curY + dy) then
        state.curX = state.curX + dx
        state.curY = state.curY + dy
        Render()
        return true
    elseif dy > 0 then
        LockPiece()
        Render()
        return false
    end
    return false
end

local function Rotate()
    if state.gameOver or state.paused or flashRows then
        return
    end
    local nextRot = (state.curRot % 4) + 1
    -- Try normal + simple wall kicks
    local kicks = { 0, -1, 1, -2, 2 }
    for _, kx in ipairs(kicks) do
        if CanPlace(state.curType, nextRot, state.curX + kx, state.curY) then
            state.curX = state.curX + kx
            state.curRot = nextRot
            Render()
            return
        end
    end
end

local function HardDrop()
    if state.gameOver or state.paused or flashRows then
        return
    end
    local dropped = 0
    while CanPlace(state.curType, state.curRot, state.curX, state.curY + 1) do
        state.curY = state.curY + 1
        dropped = dropped + 1
    end
    state.score = state.score + dropped * 2
    LockPiece()
    dropTimer = 0
    Render()
end

function game:Create(parent)
    local f = CreateFrame("Frame", nil, parent)

    local boardBg = CreateFrame("Frame", nil, f, "BackdropTemplate")
    boardBg:SetSize(COLS * CELL + 6, ROWS * CELL + 6)
    boardBg:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -24)
    boardBg:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        edgeSize = 1,
    })
    boardBg:SetBackdropColor(0.03, 0.04, 0.06, 1)
    boardBg:SetBackdropBorderColor(0.35, 0.38, 0.48, 1)

    for r = 1, ROWS do
        cells[r] = {}
        for c = 1, COLS do
            local tex = boardBg:CreateTexture(nil, "ARTWORK")
            tex:SetSize(CELL - 1, CELL - 1)
            tex:SetPoint("TOPLEFT", boardBg, "TOPLEFT", 3 + (c - 1) * CELL, -3 - (r - 1) * CELL)
            cells[r][c] = tex
        end
    end

    local overlay = CreateFrame("Frame", nil, boardBg, "BackdropTemplate")
    overlay:SetAllPoints(boardBg)
    overlay:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8" })
    overlay:SetBackdropColor(0, 0, 0, 0.72)
    overlay:Hide()
    local overlayText = overlay:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    overlayText:SetPoint("CENTER")
    overlayText:SetJustifyH("CENTER")
    ui.overlay = overlay
    ui.overlayText = overlayText

    -- Right sidebar
    local sideX = 228
    local nextLabel = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    nextLabel:SetPoint("TOPLEFT", f, "TOPLEFT", sideX, -24)
    nextLabel:SetText("NEXT")

    local previewBox = CreateFrame("Frame", nil, f, "BackdropTemplate")
    previewBox:SetSize(74, 74)
    previewBox:SetPoint("TOPLEFT", nextLabel, "BOTTOMLEFT", 0, -4)
    previewBox:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        edgeSize = 1,
    })
    previewBox:SetBackdropColor(0.05, 0.06, 0.09, 1)
    previewBox:SetBackdropBorderColor(0.30, 0.33, 0.42, 1)

    for r = 1, 4 do
        previewCells[r] = {}
        for c = 1, 4 do
            local tex = previewBox:CreateTexture(nil, "ARTWORK")
            tex:SetSize(16, 16)
            tex:SetPoint("TOPLEFT", previewBox, "TOPLEFT", 4 + (c - 1) * 17, -4 - (r - 1) * 17)
            previewCells[r][c] = tex
        end
    end

    local function MakeStat(labelText, yOff)
        local lbl = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        lbl:SetPoint("TOPLEFT", f, "TOPLEFT", sideX, yOff)
        lbl:SetText(labelText)
        local val = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        val:SetPoint("TOPLEFT", lbl, "BOTTOMLEFT", 0, -2)
        val:SetText("0")
        return val
    end

    ui.scoreVal = MakeStat("SCORE", -124)
    ui.linesVal = MakeStat("LINES", -162)
    ui.levelVal = MakeStat("LEVEL", -200)

    local pauseBtn = TG:CreateFlatButton(f, 80, 24, "Pause")
    pauseBtn:SetPoint("TOPLEFT", f, "TOPLEFT", sideX, -244)
    pauseBtn:SetScript("OnClick", function()
        if not state.gameOver then
            state.paused = not state.paused
            Render()
        end
    end)
    ui.pauseBtn = pauseBtn

    -- On-screen controls
    local ctrlY = -290
    local rotBtn = TG:CreateFlatButton(f, 70, 26, "Rotate")
    rotBtn:SetPoint("TOPLEFT", f, "TOPLEFT", sideX + 26, ctrlY)
    rotBtn:SetScript("OnClick", Rotate)

    local leftBtn = TG:CreateFlatButton(f, 38, 28, "<")
    leftBtn:SetPoint("TOPLEFT", f, "TOPLEFT", sideX, ctrlY - 32)
    leftBtn:SetScript("OnClick", function() Move(-1, 0) end)

    local downBtn = TG:CreateFlatButton(f, 38, 28, "v")
    downBtn:SetPoint("LEFT", leftBtn, "RIGHT", 4, 0)
    downBtn:SetScript("OnClick", function() Move(0, 1) end)

    local rightBtn = TG:CreateFlatButton(f, 38, 28, ">")
    rightBtn:SetPoint("LEFT", downBtn, "RIGHT", 4, 0)
    rightBtn:SetScript("OnClick", function() Move(1, 0) end)

    local dropBtn = TG:CreateFlatButton(f, 122, 26, "Hard Drop (Space)")
    dropBtn:SetPoint("TOPLEFT", leftBtn, "BOTTOMLEFT", 0, -6)
    dropBtn:SetScript("OnClick", HardDrop)

    f:SetScript("OnUpdate", function(_, elapsed)
        if not f:IsShown() or state.gameOver or state.paused then
            return
        end
        if flashRows then
            flashTimer = flashTimer - elapsed
            if flashTimer <= 0 then
                local cleared = flashRows
                flashRows = nil
                CollapseRows(cleared)
                SpawnPiece()
                Render()
            end
            return
        end
        local interval = math.max(0.12, 0.72 - (state.level - 1) * 0.06)
        dropTimer = dropTimer + elapsed
        if dropTimer >= interval then
            dropTimer = 0
            Move(0, 1)
        end
    end)

    return f
end

function game:Reset()
    flashRows = nil
    flashTimer = 0
    state.board = EmptyBoard()
    state.score = 0
    state.lines = 0
    state.level = 1
    state.gameOver = false
    state.paused = false
    state.nextType = math.random(1, 7)
    SpawnPiece()
    dropTimer = 0
    Render()
end

function game:LoadState(saved)
    if saved and saved.board then
        state.board = saved.board
        state.curType = saved.curType or 1
        state.curRot = saved.curRot or 1
        state.curX = saved.curX or 4
        state.curY = saved.curY or 1
        state.nextType = saved.nextType or math.random(1, 7)
        state.score = saved.score or 0
        state.lines = saved.lines or 0
        state.level = saved.level or 1
        state.gameOver = saved.gameOver or false
        state.paused = true -- pause on restore so player is ready
        dropTimer = 0
        Render()
    else
        self:Reset()
    end
end

function game:SaveState()
    return {
        inProgress = not state.gameOver,
        board = TG.DeepCopy(state.board),
        curType = state.curType,
        curRot = state.curRot,
        curX = state.curX,
        curY = state.curY,
        nextType = state.nextType,
        score = state.score,
        lines = state.lines,
        level = state.level,
        gameOver = state.gameOver,
    }
end

function game:OnHide()
    if flashRows then
        local cleared = flashRows
        flashRows = nil
        CollapseRows(cleared)
        SpawnPiece()
    end
    if not state.gameOver then
        state.paused = true
    end
end

function game:OnKeyDown(key)
    if key == "LEFT" or key == "A" then
        Move(-1, 0)
        return true
    elseif key == "RIGHT" or key == "D" then
        Move(1, 0)
        return true
    elseif key == "DOWN" or key == "S" then
        Move(0, 1)
        return true
    elseif key == "UP" or key == "W" then
        Rotate()
        return true
    elseif key == "SPACE" then
        HardDrop()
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
        { label = "Top Score", value = stats.topScore or 0 },
        { label = "Lines", value = state.lines },
        { label = "Best Lines", value = stats.bestLines or 0 },
        { label = "Level", value = state.level },
        { label = "Best Level", value = stats.bestLevel or 1 },
    }
end

TG:RegisterGame(game)
