local _, TG = ...

local NUM_VIALS = 7
local NUM_COLORS = 5
local CAPACITY = 4
local LAYER_H = 23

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
    tutorial = "Sort all colored fluids so each filled vial contains only 1 color.\n\n" ..
               "Rules:\n" ..
               "• You can only pour into an empty vial, or onto the same top color if there is room.\n" ..
               "• All matching contiguous top layers pour together.\n\n" ..
               "Controls:\n" ..
               "• Click a vial to lift it, then click another vial to pour. Use Undo if stuck!",
}

local state = {
    vials = {}, -- vials[i] = { bottom..top }
    level = 1,
    moves = 0,
    won = false,
}

local undoStack = {}
local selectedVial = nil
local vialLift = { 0, 0, 0, 0, 0, 0, 0 }
local pourAnim = nil -- { fromIdx, toIdx, color, count, oldFromTop, oldToTop, t, duration }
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
        return 62 + (i - 1) * 90, -108
    else
        return 107 + (i - 5) * 90, -254
    end
end

local function Render()
    if not game.frame then return end

    for i = 1, NUM_VIALS do
        local vf = vialFrames[i]
        local v = state.vials[i]
        local x, y = VialCenter(i)
        local lift = vialLift[i] or 0

        if pourAnim and pourAnim.fromIdx == i then
            local tx, ty = VialCenter(pourAnim.toIdx)
            local dirSide = (x <= tx) and -28 or 28
            local p = pourAnim.t
            local moveFrac
            if p < 0.28 then
                moveFrac = p / 0.28
            elseif p <= 0.76 then
                moveFrac = 1
            else
                moveFrac = 1 - (p - 0.76) / 0.24
            end
            local ease = moveFrac * (2 - moveFrac)
            x = x + ((tx + dirSide) - x) * ease
            y = y + ((ty + 74) - y) * ease
            lift = 0
        end

        vf:ClearAllPoints()
        vf:SetPoint("CENTER", ui.board, "TOPLEFT", x, y + lift)

        local solvedNonEmpty = (#v == CAPACITY and IsVialSolved(v))
        if selectedVial == i then
            vf.body:SetBackdropBorderColor(1, 0.92, 0.30, 1)
            vf.rim:SetBackdropBorderColor(1, 0.92, 0.30, 1)
        elseif solvedNonEmpty then
            vf.body:SetBackdropBorderColor(0.35, 0.92, 0.55, 1)
            vf.rim:SetBackdropBorderColor(0.35, 0.92, 0.55, 1)
        else
            vf.body:SetBackdropBorderColor(0.60, 0.68, 0.78, 0.95)
            vf.rim:SetBackdropBorderColor(0.60, 0.68, 0.78, 0.95)
        end

        if solvedNonEmpty then
            vf.cork:Show()
        else
            vf.cork:Hide()
        end

        -- Fluid layers (with smooth drain/fill during pourAnim)
        local pourFrac = 0
        if pourAnim then
            if pourAnim.t < 0.28 then
                pourFrac = 0
            elseif pourAnim.t <= 0.76 then
                pourFrac = (pourAnim.t - 0.28) / 0.48
            else
                pourFrac = 1
            end
        end

        for layer = 1, CAPACITY do
            local tex = vf.layers[layer]
            local colIdx = v[layer]
            local h = LAYER_H

            if pourAnim and pourAnim.fromIdx == i and layer > #v and layer <= #v + pourAnim.count then
                -- Draining from source vial
                colIdx = pourAnim.color
                h = LAYER_H * (1 - pourFrac)
            elseif pourAnim and pourAnim.toIdx == i and layer > (#v - pourAnim.count) and layer <= #v then
                -- Filling into target vial
                h = LAYER_H * pourFrac
            end

            if colIdx and h > 1 then
                local col = FLUID_COLORS[colIdx]
                tex:SetHeight(h)
                tex:SetColorTexture(col[1], col[2], col[3], 0.92)
                tex:Show()
            else
                tex:Hide()
            end
        end
    end

    -- Pouring stream line
    if pourAnim and pourAnim.t >= 0.28 and pourAnim.t <= 0.76 then
        local fx, fy = VialCenter(pourAnim.fromIdx)
        local tx, ty = VialCenter(pourAnim.toIdx)
        local dirSide = (fx <= tx) and -28 or 28
        local lipX = tx + dirSide * 0.4
        local lipY = ty + 70
        local col = FLUID_COLORS[pourAnim.color]
        ui.streamLine:SetStartPoint("TOPLEFT", ui.board, lipX, lipY)
        ui.streamLine:SetEndPoint("TOPLEFT", ui.board, tx, ty + 20)
        ui.streamLine:SetColorTexture(col[1], col[2], col[3], 0.95)
        ui.streamLine:Show()
    else
        ui.streamLine:Hide()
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
    local count = 0
    while #src > 0 and #dst < CAPACITY and src[#src] == color do
        table.remove(src)
        table.insert(dst, color)
        count = count + 1
    end
    state.moves = state.moves + 1
    selectedVial = nil

    if game.frame and game.frame:IsShown() then
        pourAnim = { fromIdx = fromIdx, toIdx = toIdx, color = color, count = count, t = 0, duration = 0.42 }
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

    local streamLine = board:CreateLine(nil, "OVERLAY")
    streamLine:SetThickness(5)
    streamLine:Hide()
    ui.streamLine = streamLine

    for i = 1, NUM_VIALS do
        local vf = CreateFrame("Button", nil, board)
        vf:SetSize(52, 118)

        -- Flared glass rim
        local rim = CreateFrame("Frame", nil, vf, "BackdropTemplate")
        rim:SetSize(48, 8)
        rim:SetPoint("TOP", vf, "TOP", 0, -8)
        rim:SetBackdrop({
            bgFile = "Interface\\Buttons\\WHITE8X8",
            edgeFile = "Interface\\Buttons\\WHITE8X8",
            edgeSize = 1,
        })
        rim:SetBackdropColor(0.16, 0.20, 0.26, 0.90)
        rim:SetBackdropBorderColor(0.60, 0.68, 0.78, 0.95)
        vf.rim = rim

        -- Cork stopper (shown when vial is solved)
        local cork = CreateFrame("Frame", nil, vf, "BackdropTemplate")
        cork:SetSize(28, 10)
        cork:SetPoint("BOTTOM", rim, "TOP", 0, -1)
        cork:SetBackdrop({
            bgFile = "Interface\\Buttons\\WHITE8X8",
            edgeFile = "Interface\\Buttons\\WHITE8X8",
            edgeSize = 1,
        })
        cork:SetBackdropColor(0.58, 0.40, 0.22, 1)
        cork:SetBackdropBorderColor(0.35, 0.22, 0.10, 1)
        cork:Hide()
        vf.cork = cork

        -- Main glass tube body
        local body = CreateFrame("Frame", nil, vf, "BackdropTemplate")
        body:SetSize(42, 102)
        body:SetPoint("TOP", rim, "BOTTOM", 0, 1)
        body:SetBackdrop({
            bgFile = "Interface\\Buttons\\WHITE8X8",
            edgeFile = "Interface\\Buttons\\WHITE8X8",
            edgeSize = 2,
        })
        body:SetBackdropColor(0.08, 0.11, 0.16, 0.80)
        body:SetBackdropBorderColor(0.60, 0.68, 0.78, 0.95)
        vf.body = body

        -- Seamless fluid layers
        vf.layers = {}
        for layer = 1, CAPACITY do
            local tex = body:CreateTexture(nil, "ARTWORK")
            tex:SetWidth(36)
            tex:SetHeight(LAYER_H)
            tex:SetPoint("BOTTOM", body, "BOTTOM", 0, 3 + (layer - 1) * LAYER_H)
            tex:Hide()
            vf.layers[layer] = tex
        end

        -- Specular glass sheen on left edge
        local sheen = body:CreateTexture(nil, "OVERLAY")
        sheen:SetWidth(4)
        sheen:SetPoint("TOPLEFT", body, "TOPLEFT", 5, -5)
        sheen:SetPoint("BOTTOMLEFT", body, "BOTTOMLEFT", 5, 5)
        sheen:SetColorTexture(1, 1, 1, 0.18)

        vf:SetScript("OnClick", function() OnVialClick(i) end)
        vialFrames[i] = vf
    end

    local undoBtn = TG:CreateFlatButton(f, 84, 24, "Undo")
    undoBtn:SetPoint("TOPLEFT", board, "BOTTOMLEFT", 0, -12)
    undoBtn:SetScript("OnClick", function()
        if #undoStack > 0 and not state.won and not pourAnim then
            state.vials = table.remove(undoStack)
            state.moves = math.max(0, state.moves - 1)
            selectedVial = nil
            Render()
        end
    end)

    local nextBtn = TG:CreateFlatButton(f, 106, 24, "Next Level >", { 0.18, 0.42, 0.24 })
    nextBtn:SetPoint("TOPRIGHT", board, "BOTTOMRIGHT", 0, -12)
    nextBtn:SetScript("OnClick", function()
        pourAnim = nil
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
        local needsRender = false
        for i = 1, NUM_VIALS do
            local target = (selectedVial == i) and 14 or 0
            if math.abs(vialLift[i] - target) > 0.3 then
                vialLift[i] = vialLift[i] + (target - vialLift[i]) * math.min(1, elapsed * 16)
                needsRender = true
            elseif vialLift[i] ~= target then
                vialLift[i] = target
                needsRender = true
            end
        end

        if pourAnim then
            pourAnim.t = pourAnim.t + (elapsed / pourAnim.duration)
            if pourAnim.t >= 1 then
                pourAnim = nil
            end
            needsRender = true
        end

        if needsRender then
            Render()
        end
    end)

    return f
end

function game:Reset()
    pourAnim = nil
    selectedVial = nil
    vialLift = { 0, 0, 0, 0, 0, 0, 0 }
    undoStack = {}
    state.level = 1
    state.moves = 0
    state.won = false
    state.vials = GenerateLevel()
    Render()
end

function game:LoadState(saved)
    pourAnim = nil
    selectedVial = nil
    vialLift = { 0, 0, 0, 0, 0, 0, 0 }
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
    pourAnim = nil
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
