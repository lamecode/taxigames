local _, TG = ...

local NUM_VIALS = 7
local NUM_COLORS = 5
local CAPACITY = 4

local FLUID_COLORS = {
    [1] = { 0.92, 0.25, 0.25 }, -- Crimson
    [2] = { 0.25, 0.58, 0.96 }, -- Mana Blue
    [3] = { 0.26, 0.85, 0.42 }, -- Fel Green
    [4] = { 0.95, 0.80, 0.20 }, -- Gold
    [5] = { 0.72, 0.35, 0.92 }, -- Arcane Purple
}

local game = {
    id = "vial_sort",
    name = "Vial Sort",
    description = "Pour colored fluids between vials until each vial holds one color.",
}

local state = {
    vials = {}, -- vials[i] = { bottom..top }
    level = 1,
    moves = 0,
    won = false,
}

local undoStack = {}
local selectedVial = nil
local pourAnim = nil -- { fromIdx, toIdx, color, t }
local vialFrames = {}
local ui = {}

local function CloneVials(v)
    local out = {}
    for i = 1, NUM_VIALS do
        out[i] = {}
        for k = 1, #v[i] do
            out[i][k] = v[i][k]
        end
    end
    return out
end

local function IsVialSolved(v)
    if #v == 0 then return true end
    if #v ~= CAPACITY then return false end
    local c = v[1]
    for i = 2, CAPACITY do
        if v[i] ~= c then return false end
    end
    return true
end

local function CheckWin()
    for i = 1, NUM_VIALS do
        if not IsVialSolved(state.vials[i]) then
            return false
        end
    end
    return true
end

local function GenerateLevel()
    local pool = {}
    for c = 1, NUM_COLORS do
        for _ = 1, CAPACITY do
            table.insert(pool, c)
        end
    end
    for _ = 1, 10 do
        for i = #pool, 2, -1 do
            local j = math.random(1, i)
            pool[i], pool[j] = pool[j], pool[i]
        end
        local vials = {}
        local idx = 1
        for i = 1, NUM_COLORS do
            vials[i] = {}
            for _ = 1, CAPACITY do
                table.insert(vials[i], pool[idx])
                idx = idx + 1
            end
        end
        vials[6] = {}
        vials[7] = {}
        -- Ensure not already solved
        local alreadySolved = true
        for i = 1, NUM_COLORS do
            if not IsVialSolved(vials[i]) then
                alreadySolved = false
                break
            end
        end
        if not alreadySolved then
            return vials
        end
    end
    return { {1,2,3,4}, {2,3,4,5}, {3,4,5,1}, {4,5,1,2}, {5,1,2,3}, {}, {} }
end

local function VialCenter(i)
    if i <= 4 then
        return 62 + (i - 1) * 90, -110
    else
        return 107 + (i - 5) * 90, -255
    end
end

local function Render()
    if not game.frame then return end

    for i = 1, NUM_VIALS do
        local vf = vialFrames[i]
        local v = state.vials[i]
        local x, y = VialCenter(i)
        local lift = (selectedVial == i) and 12 or 0

        vf:ClearAllPoints()
        vf:SetPoint("CENTER", ui.board, "TOPLEFT", x, y + lift)

        local solvedNonEmpty = (#v == CAPACITY and IsVialSolved(v))
        if selectedVial == i then
            vf:SetBackdropBorderColor(1, 0.92, 0.30, 1)
        elseif solvedNonEmpty then
            vf:SetBackdropBorderColor(0.35, 0.92, 0.55, 1)
        else
            vf:SetBackdropBorderColor(0.55, 0.60, 0.70, 0.95)
        end

        for layer = 1, CAPACITY do
            local tex = vf.layers[layer]
            local colIdx = v[layer]
            if colIdx then
                local col = FLUID_COLORS[colIdx]
                tex:SetColorTexture(col[1], col[2], col[3], 0.95)
                tex:Show()
            else
                tex:Hide()
            end
        end
    end

    local wasWon = state.won
    state.won = CheckWin()
    if state.won and not wasWon then
        local stats = TG:GetStatsTable(game.id)
        stats.solved = (stats.solved or 0) + 1
    end

    ui.levelText:SetText("Level " .. state.level)
    if state.won then
        TG:SetStatusText("|cff55ee77All Vials Sorted in " .. state.moves .. " pours!|r")
        ui.nextBtn:Show()
    else
        TG:SetStatusText("Pours: " .. state.moves)
        ui.nextBtn:Hide()
    end
end

local function CanPour(fromIdx, toIdx)
    if fromIdx == toIdx then return false end
    local src = state.vials[fromIdx]
    local dst = state.vials[toIdx]
    if #src == 0 or #dst >= CAPACITY then return false end
    if #dst == 0 then return true end
    return src[#src] == dst[#dst]
end

local function DoPour(fromIdx, toIdx)
    table.insert(undoStack, CloneVials(state.vials))
    local src = state.vials[fromIdx]
    local dst = state.vials[toIdx]
    local color = src[#src]
    while #src > 0 and #dst < CAPACITY and src[#src] == color do
        table.remove(src)
        table.insert(dst, color)
    end
    state.moves = state.moves + 1
    selectedVial = nil

    if game.frame and game.frame:IsShown() then
        pourAnim = { fromIdx = fromIdx, toIdx = toIdx, color = color, t = 0 }
        local col = FLUID_COLORS[color]
        ui.dropTex:SetColorTexture(col[1], col[2], col[3], 1)
        ui.dropTex:Show()
    end
    Render()
end

local function OnVialClick(idx)
    if state.won or pourAnim then return end
    if not selectedVial then
        if #state.vials[idx] > 0 then
            selectedVial = idx
            Render()
        end
        return
    end
    if selectedVial == idx then
        selectedVial = nil
        Render()
        return
    end
    if CanPour(selectedVial, idx) then
        DoPour(selectedVial, idx)
    else
        selectedVial = (#state.vials[idx] > 0) and idx or nil
        Render()
    end
end

function game:Create(parent)
    local f = CreateFrame("Frame", nil, parent)

    local levelText = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    levelText:SetPoint("TOP", f, "TOP", 0, -12)
    ui.levelText = levelText

    local board = CreateFrame("Frame", nil, f, "BackdropTemplate")
    board:SetSize(366, 336)
    board:SetPoint("TOP", levelText, "BOTTOM", 0, -8)
    board:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        edgeSize = 1,
    })
    board:SetBackdropColor(0.05, 0.06, 0.09, 1)
    board:SetBackdropBorderColor(0.32, 0.35, 0.44, 1)
    ui.board = board

    for i = 1, NUM_VIALS do
        local vf = CreateFrame("Button", nil, board, "BackdropTemplate")
        vf:SetSize(46, 114)
        vf:SetBackdrop({
            bgFile = "Interface\\Buttons\\WHITE8X8",
            edgeFile = "Interface\\Buttons\\WHITE8X8",
            edgeSize = 2,
        })
        vf:SetBackdropColor(0.09, 0.11, 0.15, 0.9)
        vf.layers = {}
        for layer = 1, CAPACITY do
            local tex = vf:CreateTexture(nil, "ARTWORK")
            tex:SetSize(38, 24)
            tex:SetPoint("BOTTOM", vf, "BOTTOM", 0, 5 + (layer - 1) * 26)
            tex:Hide()
            vf.layers[layer] = tex
        end
        vf:SetScript("OnClick", function() OnVialClick(i) end)
        vialFrames[i] = vf
    end

    local dropTex = board:CreateTexture(nil, "OVERLAY")
    dropTex:SetSize(18, 18)
    dropTex:Hide()
    ui.dropTex = dropTex

    local undoBtn = TG:CreateFlatButton(f, 84, 24, "Undo")
    undoBtn:SetPoint("TOPLEFT", board, "BOTTOMLEFT", 0, -12)
    undoBtn:SetScript("OnClick", function()
        if #undoStack > 0 and not state.won then
            state.vials = table.remove(undoStack)
            state.moves = math.max(0, state.moves - 1)
            selectedVial = nil
            Render()
        end
    end)

    local nextBtn = TG:CreateFlatButton(f, 106, 24, "Next Level >", { 0.18, 0.42, 0.24 })
    nextBtn:SetPoint("TOPRIGHT", board, "BOTTOMRIGHT", 0, -12)
    nextBtn:SetScript("OnClick", function()
        state.level = state.level + 1
        state.moves = 0
        state.won = false
        undoStack = {}
        selectedVial = nil
        state.vials = GenerateLevel()
        Render()
    end)
    nextBtn:Hide()
    ui.nextBtn = nextBtn

    local tip = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    tip:SetPoint("BOTTOM", f, "BOTTOM", 0, 8)
    tip:SetText("Click a vial, then click another to pour matching top colors.")

    f:SetScript("OnUpdate", function(_, elapsed)
        if not pourAnim then return end
        pourAnim.t = pourAnim.t + elapsed
        local p = pourAnim.t / 0.18
        if p >= 1 then
            pourAnim = nil
            ui.dropTex:Hide()
        else
            local x1, y1 = VialCenter(pourAnim.fromIdx)
            local x2, y2 = VialCenter(pourAnim.toIdx)
            local arc = math.sin(p * math.pi) * 32
            ui.dropTex:ClearAllPoints()
            ui.dropTex:SetPoint("CENTER", board, "TOPLEFT", x1 + (x2 - x1) * p, (y1 + 40) + (y2 - y1) * p + arc)
        end
    end)

    return f
end

function game:Reset()
    pourAnim = nil
    if ui.dropTex then ui.dropTex:Hide() end
    selectedVial = nil
    undoStack = {}
    state.level = 1
    state.moves = 0
    state.won = false
    state.vials = GenerateLevel()
    Render()
end

function game:LoadState(saved)
    pourAnim = nil
    if ui.dropTex then ui.dropTex:Hide() end
    selectedVial = nil
    undoStack = {}
    if saved and saved.vials then
        state.vials = saved.vials
        state.level = saved.level or 1
        state.moves = saved.moves or 0
        state.won = saved.won or false
        Render()
    else
        self:Reset()
    end
end

function game:SaveState()
    return {
        inProgress = not state.won,
        vials = TG.DeepCopy(state.vials),
        level = state.level,
        moves = state.moves,
        won = state.won,
    }
end

function game:GetStats()
    local stats = TG:GetStatsTable(self.id)
    local solvedCount = 0
    for i = 1, NUM_VIALS do
        if state.vials[i] and #state.vials[i] == CAPACITY and IsVialSolved(state.vials[i]) then
            solvedCount = solvedCount + 1
        end
    end
    return {
        { label = "Level", value = "#" .. state.level },
        { label = "Pours", value = state.moves },
        { label = "Vials Complete", value = solvedCount .. " / " .. NUM_COLORS },
        { label = "Levels Solved", value = stats.solved or 0 },
    }
end

TG:RegisterGame(game)
