local _, TG = ...

local SIZE = 9
local CELL = 34
local GAP = 2

local WOLF_ICONS = {}
for i = 1, 9 do
    WOLF_ICONS[i] = "Interface\\AddOns\\TaxiGames\\assets\\wolf_" .. i .. ".png"
end

local game = {
    id = "howldoku",
    name = "Howldoku",
    description = "Wolf-themed 9x9 Sudoku: place each wolf once per row, col & box.",
}

local state = {
    board = {},
    fixed = {},
    mistakes = 0,
    won = false,
}

local selected = nil
local cells = {}
local popAnims = {}
local winPulse = 0

local function GenerateHowldoku(clues)
    local base = {}
    for r = 0, 8 do
        base[r + 1] = {}
        for c = 0, 8 do
            base[r + 1][c + 1] = ((r * 3 + math.floor(r / 3) + c) % 9) + 1
        end
    end

    local map = { 1,2,3,4,5,6,7,8,9 }
    for i = 9, 2, -1 do
        local j = math.random(1, i)
        map[i], map[j] = map[j], map[i]
    end
    for r = 1, 9 do
        for c = 1, 9 do
            base[r][c] = map[base[r][c]]
        end
    end

    for band = 0, 2 do
        for _ = 1, 4 do
            local r1 = band * 3 + math.random(1, 3)
            local r2 = band * 3 + math.random(1, 3)
            base[r1], base[r2] = base[r2], base[r1]
        end
    end
    for stack = 0, 2 do
        for _ = 1, 4 do
            local c1 = stack * 3 + math.random(1, 3)
            local c2 = stack * 3 + math.random(1, 3)
            for r = 1, 9 do
                base[r][c1], base[r][c2] = base[r][c2], base[r][c1]
            end
        end
    end

    local board = {}
    local fixed = {}
    local positions = {}
    for r = 1, 9 do
        board[r] = {}
        fixed[r] = {}
        for c = 1, 9 do
            board[r][c] = base[r][c]
            fixed[r][c] = true
            table.insert(positions, { r, c })
        end
    end

    for i = #positions, 2, -1 do
        local j = math.random(1, i)
        positions[i], positions[j] = positions[j], positions[i]
    end

    local toRemove = 81 - (clues or 44)
    for i = 1, toRemove do
        local p = positions[i]
        board[p[1]][p[2]] = 0
        fixed[p[1]][p[2]] = false
    end

    return board, fixed
end

local function HasConflict(r, c, val)
    if val == 0 then return false end
    for i = 1, 9 do
        if i ~= c and state.board[r][i] == val then return true end
        if i ~= r and state.board[i][c] == val then return true end
    end
    local br = math.floor((r - 1) / 3) * 3 + 1
    local bc = math.floor((c - 1) / 3) * 3 + 1
    for rr = br, br + 2 do
        for cc = bc, bc + 2 do
            if (rr ~= r or cc ~= c) and state.board[rr][cc] == val then
                return true
            end
        end
    end
    return false
end

local function CheckWin()
    for r = 1, 9 do
        for c = 1, 9 do
            local v = state.board[r][c]
            if v == 0 or HasConflict(r, c, v) then
                return false
            end
        end
    end
    return true
end

local function Render()
    if not game.frame then return end

    local filled = 0
    for r = 1, 9 do
        for c = 1, 9 do
            local btn = cells[r][c]
            local v = state.board[r][c] or 0
            local isFixed = state.fixed[r][c]
            local isSel = selected and selected[1] == r and selected[2] == c
            local conflict = HasConflict(r, c, v)
            if v > 0 then filled = filled + 1 end

            if v > 0 then
                btn.icon:SetTexture(WOLF_ICONS[v])
                btn.icon:Show()
            else
                btn.icon:Hide()
            end

            if conflict then
                btn:SetBackdropColor(0.45, 0.14, 0.14, 1)
                btn:SetBackdropBorderColor(1, 0.35, 0.35, 1)
            elseif isSel then
                btn:SetBackdropColor(0.24, 0.34, 0.52, 1)
                btn:SetBackdropBorderColor(1, 0.88, 0.30, 1)
            elseif isFixed then
                btn:SetBackdropColor(0.16, 0.15, 0.18, 1)
                btn:SetBackdropBorderColor(0.36, 0.34, 0.30, 0.9)
            else
                btn:SetBackdropColor(0.09, 0.11, 0.15, 1)
                btn:SetBackdropBorderColor(0.24, 0.26, 0.34, 0.9)
            end
        end
    end

    local wasWon = state.won
    state.won = CheckWin()
    if state.won and not wasWon then
        local stats = TG:GetStatsTable(game.id)
        stats.solved = (stats.solved or 0) + 1
    end

    if state.won then
        TG:SetStatusText("|cff55ee77Howldoku Pack Complete!|r")
    else
        TG:SetStatusText("Wolves Placed: " .. filled .. " / 81")
    end
end

local function PlaceWolf(w)
    if state.won or not selected then return end
    local r, c = selected[1], selected[2]
    if state.fixed[r][c] then return end
    state.board[r][c] = w
    popAnims[r .. "," .. c] = 0
    if w > 0 and HasConflict(r, c, w) then
        state.mistakes = state.mistakes + 1
    end
    Render()
end

function game:Create(parent)
    local f = CreateFrame("Frame", nil, parent)

    local boardSize = SIZE * CELL + (SIZE + 1) * GAP + 8
    local board = CreateFrame("Frame", nil, f, "BackdropTemplate")
    board:SetSize(boardSize, boardSize)
    board:SetPoint("TOP", f, "TOP", 0, -14)
    board:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        edgeSize = 1,
    })
    board:SetBackdropColor(0.04, 0.05, 0.07, 1)
    board:SetBackdropBorderColor(0.55, 0.45, 0.25, 1)

    for r = 1, 9 do
        cells[r] = {}
        local boxOffY = math.floor((r - 1) / 3) * 4
        for c = 1, 9 do
            local boxOffX = math.floor((c - 1) / 3) * 4
            local btn = TG:CreateFlatButton(board, CELL, CELL, "")
            btn:SetPoint("TOPLEFT", board, "TOPLEFT", GAP + (c - 1) * (CELL + GAP) + boxOffX, -GAP - (r - 1) * (CELL + GAP) - boxOffY)
            local tex = btn:CreateTexture(nil, "OVERLAY")
            tex:SetSize(CELL - 6, CELL - 6)
            tex:SetPoint("CENTER")
            tex:Hide()
            btn.icon = tex
            btn:SetScript("OnClick", function()
                selected = { r, c }
                Render()
            end)
            cells[r][c] = btn
        end
    end

    -- Wolf picker row 1..9 + Clear
    local pickerY = -boardSize - 24
    local totalW = 10 * 32 + 9 * 3
    local startX = (396 - totalW) / 2
    for w = 1, 9 do
        local b = TG:CreateFlatButton(f, 32, 28, "", { 0.16, 0.18, 0.24 })
        b:SetPoint("TOPLEFT", f, "TOPLEFT", startX + (w - 1) * 35, pickerY)
        local tex = b:CreateTexture(nil, "OVERLAY")
        tex:SetSize(22, 22)
        tex:SetPoint("CENTER")
        tex:SetTexture(WOLF_ICONS[w])
        b:SetScript("OnClick", function() PlaceWolf(w) end)
    end
    local clr = TG:CreateFlatButton(f, 32, 28, "X", { 0.30, 0.16, 0.16 })
    clr:SetPoint("TOPLEFT", f, "TOPLEFT", startX + 9 * 35, pickerY)
    clr:SetScript("OnClick", function() PlaceWolf(0) end)

    local tip = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    tip:SetPoint("BOTTOM", f, "BOTTOM", 0, 8)
    tip:SetText("Click a tile and choose a wolf (or press 1-9). Backspace clears.")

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
            local p = 0.5 + 0.5 * math.sin(winPulse * 4)
            for r = 1, 9 do
                for c = 1, 9 do
                    cells[r][c]:SetBackdropColor(0.14 + 0.10 * p, 0.30 + 0.18 * p, 0.18 + 0.10 * p, 1)
                end
            end
        end
    end)

    return f
end

function game:Reset()
    selected = nil
    state.mistakes = 0
    state.won = false
    state.board, state.fixed = GenerateHowldoku(44)
    Render()
end

function game:LoadState(saved)
    selected = nil
    if saved and saved.board and saved.fixed then
        state.board = saved.board
        state.fixed = saved.fixed
        state.mistakes = saved.mistakes or 0
        state.won = saved.won or false
        Render()
    else
        self:Reset()
    end
end

function game:SaveState()
    return {
        inProgress = not state.won,
        board = TG.DeepCopy(state.board),
        fixed = TG.DeepCopy(state.fixed),
        mistakes = state.mistakes,
        won = state.won,
    }
end

function game:OnKeyDown(key)
    local num = tonumber(key)
    if num and num >= 1 and num <= 9 then
        PlaceWolf(num)
        return true
    elseif key == "BACKSPACE" or key == "DELETE" or key == "0" then
        PlaceWolf(0)
        return true
    end
    return false
end

function game:GetStats()
    local stats = TG:GetStatsTable(self.id)
    local filled = 0
    for r = 1, 9 do
        for c = 1, 9 do
            if state.board[r] and (state.board[r][c] or 0) > 0 then
                filled = filled + 1
            end
        end
    end
    return {
        { label = "Wolves Placed", value = filled .. " / 81" },
        { label = "Conflicts", value = state.mistakes },
        { label = "Packs Solved", value = stats.solved or 0 },
    }
end

TG:RegisterGame(game)
