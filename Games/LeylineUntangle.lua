local _, TG = ...

local MAX_NODES = 8
local MAX_EDGES = 16
local BOARD_SIZE = 330
local RADIUS = 126

local game = {
    id = "leyline_untangle",
    name = "Leyline Untangle",
    description = "Swap leyline nodes until no lines cross each other.",
    tutorial = "Untangle the leyline web so that zero red crossing lines remain.\n\n" ..
               "• Red lines are currently crossing another line.\n" ..
               "• Green/Cyan lines are untangled.\n\n" ..
               "Controls:\n" ..
               "• Click one node to select it, then click another node to swap their positions.",
}

local state = {
    level = 1,
    numNodes = 7,
    edges = {}, -- { {u, v}, ... }
    pos = {},   -- pos[node] = slot (1..numNodes)
    moves = 0,
    won = false,
}

local selectedNode = nil
local nodeBtns = {}
local edgeLines = {}
local sparkFrames = {}
local sparks = {}
local sparkSpawnTimer = 0
local lastCrossMap = {}
local ui = {}
local swapAnim = nil
local SWAP_DURATION = 0.22
local pulseTime = 0

local function SlotCoords(slot, n)
    local angle = (slot - 1) * (2 * math.pi / n) - (math.pi / 2)
    return math.cos(angle) * RADIUS, math.sin(angle) * RADIUS
end

local function GetNodeRenderCoords(nodeIdx, n)
    if swapAnim then
        local t = swapAnim.t
        local ease = 1 - (1 - t) * (1 - t)
        local arc = math.sin(t * math.pi) * 24
        if nodeIdx == swapAnim.a then
            local dx = swapAnim.ax2 - swapAnim.ax1
            local dy = swapAnim.ay2 - swapAnim.ay1
            local len = math.sqrt(dx * dx + dy * dy)
            local nx, ny = (len > 0) and (-dy / len) or 0, (len > 0) and (dx / len) or 0
            return swapAnim.ax1 + dx * ease + nx * arc,
                   swapAnim.ay1 + dy * ease + ny * arc
        elseif nodeIdx == swapAnim.b then
            local dx = swapAnim.bx2 - swapAnim.bx1
            local dy = swapAnim.by2 - swapAnim.by1
            local len = math.sqrt(dx * dx + dy * dy)
            local nx, ny = (len > 0) and (-dy / len) or 0, (len > 0) and (dx / len) or 0
            return swapAnim.bx1 + dx * ease + nx * arc,
                   swapAnim.by1 + dy * ease + ny * arc
        end
    end
    return SlotCoords(state.pos[nodeIdx], n)
end

local function CCW(ax, ay, bx, by, cx, cy)
    return (cy - ay) * (bx - ax) > (by - ay) * (cx - ax)
end

local function SegmentsCross(x1, y1, x2, y2, x3, y3, x4, y4)
    return (CCW(x1, y1, x3, y3, x4, y4) ~= CCW(x2, y2, x3, y3, x4, y4))
        and (CCW(x1, y1, x2, y2, x3, y3) ~= CCW(x1, y1, x2, y2, x4, y4))
end

local function ChordsInterleave(a, b, c, d)
    if a > b then a, b = b, a end
    if c > d then c, d = d, c end
    if a == c or a == d or b == c or b == d then
        return false
    end
    local cIn = (c > a and c < b)
    local dIn = (d > a and d < b)
    return cIn ~= dIn
end

local function CountCrossings(edges, pos, n)
    local crossMap = {}
    local count = 0
    for i = 1, #edges do
        local e1 = edges[i]
        local x1, y1 = SlotCoords(pos[e1[1]], n)
        local x2, y2 = SlotCoords(pos[e1[2]], n)
        for j = i + 1, #edges do
            local e2 = edges[j]
            if e1[1] ~= e2[1] and e1[1] ~= e2[2] and e1[2] ~= e2[1] and e1[2] ~= e2[2] then
                local x3, y3 = SlotCoords(pos[e2[1]], n)
                local x4, y4 = SlotCoords(pos[e2[2]], n)
                if SegmentsCross(x1, y1, x2, y2, x3, y3, x4, y4) then
                    count = count + 1
                    crossMap[i] = true
                    crossMap[j] = true
                end
            end
        end
    end
    return count, crossMap
end

local function GeneratePuzzle()
    local n = math.random(7, 8)
    local edges = {}
    -- Outer cycle
    for i = 1, n do
        local nextI = (i % n) + 1
        table.insert(edges, { i, nextI })
    end

    -- Add non-crossing chords
    local chords = {}
    local targetChords = math.random(3, 4)
    for _ = 1, 30 do
        if #chords >= targetChords then break end
        local a = math.random(1, n)
        local b = math.random(1, n)
        local diff = math.abs(a - b)
        if diff > 1 and diff < n - 1 then
            local ok = true
            for _, ch in ipairs(chords) do
                if (ch[1] == a and ch[2] == b) or (ch[1] == b and ch[2] == a) or ChordsInterleave(a, b, ch[1], ch[2]) then
                    ok = false
                    break
                end
            end
            if ok then
                table.insert(chords, { a, b })
                table.insert(edges, { a, b })
            end
        end
    end

    -- Shuffle node positions until at least 3 crossings exist
    local pos = {}
    for i = 1, n do pos[i] = i end
    for _ = 1, 20 do
        for i = n, 2, -1 do
            local j = math.random(1, i)
            pos[i], pos[j] = pos[j], pos[i]
        end
        local c = CountCrossings(edges, pos, n)
        if c >= 3 then
            break
        end
    end

    return n, edges, pos
end

local function RenderPositionsOnly()
    if not game.frame then
        return
    end
    local n = state.numNodes
    for i = 1, #state.edges do
        local e = state.edges[i]
        local line = edgeLines[i]
        if e and line then
            local x1, y1 = GetNodeRenderCoords(e[1], n)
            local x2, y2 = GetNodeRenderCoords(e[2], n)
            line:SetStartPoint("CENTER", ui.board, x1, y1)
            line:SetEndPoint("CENTER", ui.board, x2, y2)
        end
    end
    for i = 1, n do
        local btn = nodeBtns[i]
        if btn then
            local x, y = GetNodeRenderCoords(i, n)
            btn:ClearAllPoints()
            btn:SetPoint("CENTER", ui.board, "CENTER", x, y)
        end
    end
end

local function Render()
    if not game.frame then
        return
    end
    local n = state.numNodes
    local crossings, crossMap = CountCrossings(state.edges, state.pos, n)
    lastCrossMap = crossMap

    for i = 1, MAX_EDGES do
        local line = edgeLines[i]
        local e = state.edges[i]
        if e then
            local x1, y1 = SlotCoords(state.pos[e[1]], n)
            local x2, y2 = SlotCoords(state.pos[e[2]], n)
            line:SetStartPoint("CENTER", ui.board, x1, y1)
            line:SetEndPoint("CENTER", ui.board, x2, y2)
            if crossMap[i] then
                line:SetColorTexture(0.95, 0.28, 0.25, 0.90)
            else
                line:SetColorTexture(0.25, 0.85, 0.65, 0.90)
            end
            line:Show()
        else
            line:Hide()
        end
    end

    for i = 1, MAX_NODES do
        local btn = nodeBtns[i]
        if i <= n then
            local x, y = SlotCoords(state.pos[i], n)
            btn:ClearAllPoints()
            btn:SetPoint("CENTER", ui.board, "CENTER", x, y)
            btn:SetSize(36, 36)
            btn.label:SetText(tostring(i))
            if selectedNode == i then
                btn.orb:SetVertexColor(1.0, 0.85, 0.25, 1)
            elseif crossings == 0 then
                btn.orb:SetVertexColor(0.30, 0.95, 0.55, 1)
            else
                btn.orb:SetVertexColor(0.35, 0.68, 1.0, 1)
            end
            btn:Show()
        else
            btn:Hide()
        end
    end

    local wasWon = state.won
    state.won = (crossings == 0)
    if state.won and not wasWon then
        local stats = TG:GetStatsTable(game.id)
        stats.solved = (stats.solved or 0) + 1
    end

    ui.levelText:SetText("Level " .. state.level)
    if state.won then
        TG:SetStatusText("|cff55ee77Untangled in " .. state.moves .. " swaps!|r")
        ui.nextBtn:Show()
    else
        TG:SetStatusText("Crossings: " .. crossings .. "  |  Swaps: " .. state.moves)
        ui.nextBtn:Hide()
    end
end

local function FinishSwapAnim()
    if not swapAnim then
        return
    end
    swapAnim = nil
    Render()
end

local function OnNodeClick(nodeIdx)
    if state.won then
        return
    end
    if swapAnim then
        FinishSwapAnim()
    end
    if not selectedNode then
        selectedNode = nodeIdx
        Render()
        return
    end
    if selectedNode == nodeIdx then
        selectedNode = nil
        Render()
        return
    end

    local a, b = selectedNode, nodeIdx
    local n = state.numNodes
    local ax1, ay1 = SlotCoords(state.pos[a], n)
    local bx1, by1 = SlotCoords(state.pos[b], n)

    state.pos[a], state.pos[b] = state.pos[b], state.pos[a]
    state.moves = state.moves + 1
    selectedNode = nil

    local ax2, ay2 = SlotCoords(state.pos[a], n)
    local bx2, by2 = SlotCoords(state.pos[b], n)

    if game.frame and game.frame:IsShown() then
        swapAnim = {
            a = a, b = b,
            ax1 = ax1, ay1 = ay1, ax2 = ax2, ay2 = ay2,
            bx1 = bx1, by1 = by1, bx2 = bx2, by2 = by2,
            elapsed = 0, t = 0,
        }
        RenderPositionsOnly()
    else
        Render()
    end
end

function game:Create(parent)
    local f = CreateFrame("Frame", nil, parent)

    local levelText = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    levelText:SetPoint("TOP", f, "TOP", 0, -12)
    ui.levelText = levelText

    local board = CreateFrame("Frame", nil, f, "BackdropTemplate")
    board:SetSize(BOARD_SIZE, BOARD_SIZE)
    board:SetPoint("TOP", levelText, "BOTTOM", 0, -8)
    board:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        edgeSize = 1,
    })
    board:SetBackdropColor(0.05, 0.06, 0.09, 1)
    board:SetBackdropBorderColor(0.32, 0.35, 0.44, 1)
    ui.board = board

    for i = 1, MAX_EDGES do
        local line = board:CreateLine(nil, "ARTWORK")
        line:SetThickness(3)
        line:Hide()
        edgeLines[i] = line
    end

    for i = 1, 4 do
        local sp = board:CreateTexture(nil, "OVERLAY")
        sp:SetSize(18, 18)
        sp:SetTexture("Interface\\AddOns\\TaxiGames\\assets\\untangle_spark.png")
        sp:Hide()
        sparkFrames[i] = sp
    end

    for i = 1, MAX_NODES do
        local btn = CreateFrame("Button", nil, board)
        btn:SetSize(36, 36)
        btn:SetFrameLevel(board:GetFrameLevel() + 4)
        local orb = btn:CreateTexture(nil, "ARTWORK")
        orb:SetAllPoints(btn)
        orb:SetTexture("Interface\\AddOns\\TaxiGames\\assets\\untangle_node.png")
        btn.orb = orb
        local lbl = btn:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        lbl:SetPoint("CENTER")
        lbl:SetTextColor(0.08, 0.10, 0.14)
        lbl:SetShadowOffset(0, 0)
        lbl:SetText(tostring(i))
        btn.label = lbl
        btn:SetScript("OnClick", function()
            OnNodeClick(i)
        end)
        nodeBtns[i] = btn
    end

    local newBtn = TG:CreateFlatButton(f, 96, 24, "New Puzzle")
    newBtn:SetPoint("TOPLEFT", board, "BOTTOMLEFT", 0, -12)
    newBtn:SetScript("OnClick", function()
        swapAnim = nil
        selectedNode = nil
        state.moves = 0
        state.won = false
        state.numNodes, state.edges, state.pos = GeneratePuzzle()
        Render()
    end)

    local nextBtn = TG:CreateFlatButton(f, 96, 24, "Next Level >", { 0.18, 0.42, 0.24 })
    nextBtn:SetPoint("TOPRIGHT", board, "BOTTOMRIGHT", 0, -12)
    nextBtn:SetScript("OnClick", function()
        swapAnim = nil
        selectedNode = nil
        state.level = state.level + 1
        state.moves = 0
        state.won = false
        state.numNodes, state.edges, state.pos = GeneratePuzzle()
        Render()
    end)
    nextBtn:Hide()
    ui.nextBtn = nextBtn

    local tip = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    tip:SetPoint("BOTTOM", f, "BOTTOM", 0, 8)
    tip:SetText("Click two nodes to swap them until no red lines cross.")

    f:SetScript("OnUpdate", function(_, elapsed)
        pulseTime = pulseTime + elapsed

        -- Update traveling sparks along edges
        if #state.edges > 0 then
            sparkSpawnTimer = sparkSpawnTimer - elapsed
            if sparkSpawnTimer <= 0 and #sparks < 4 then
                sparkSpawnTimer = 0.38 + math.random() * 0.35
                local ei = math.random(1, #state.edges)
                local rev = (math.random(1, 2) == 1)
                table.insert(sparks, { edgeIdx = ei, t = 0, dur = 0.55, rev = rev })
            end
        end
        local si = 1
        while si <= #sparks do
            sparks[si].t = sparks[si].t + (elapsed / sparks[si].dur)
            if sparks[si].t >= 1 then
                table.remove(sparks, si)
            else
                si = si + 1
            end
        end
        for i = 1, 4 do
            local sf = sparkFrames[i]
            local sp = sparks[i]
            local e = sp and state.edges[sp.edgeIdx]
            if sp and e then
                local x1, y1 = GetNodeRenderCoords(e[1], state.numNodes)
                local x2, y2 = GetNodeRenderCoords(e[2], state.numNodes)
                if sp.rev then x1, y1, x2, y2 = x2, y2, x1, y1 end
                local x = x1 + (x2 - x1) * sp.t
                local y = y1 + (y2 - y1) * sp.t
                sf:ClearAllPoints()
                sf:SetPoint("CENTER", board, "CENTER", x, y)
                if lastCrossMap[sp.edgeIdx] then
                    sf:SetVertexColor(1.0, 0.45, 0.25, 1)
                else
                    sf:SetVertexColor(0.45, 1.0, 0.85, 1)
                end
                sf:Show()
            else
                sf:Hide()
            end
        end

        if swapAnim then
            swapAnim.elapsed = swapAnim.elapsed + elapsed
            swapAnim.t = swapAnim.elapsed / SWAP_DURATION
            if swapAnim.t >= 1 then
                FinishSwapAnim()
            else
                RenderPositionsOnly()
            end
            return
        end

        if selectedNode and nodeBtns[selectedNode] and nodeBtns[selectedNode]:IsShown() then
            local sz = 36 + 5 * (0.5 + 0.5 * math.sin(pulseTime * 7))
            nodeBtns[selectedNode]:SetSize(sz, sz)
        elseif state.won then
            local p = 0.5 + 0.5 * math.sin(pulseTime * 5)
            local sz = 36 + 4 * p
            for i = 1, state.numNodes do
                if nodeBtns[i] and nodeBtns[i]:IsShown() then
                    nodeBtns[i]:SetSize(sz, sz)
                end
            end
        end
    end)

    return f
end

function game:Reset()
    swapAnim = nil
    selectedNode = nil
    state.level = 1
    state.moves = 0
    state.won = false
    state.numNodes, state.edges, state.pos = GeneratePuzzle()
    Render()
end

function game:LoadState(saved)
    swapAnim = nil
    selectedNode = nil
    if saved and saved.edges and saved.pos then
        state.level = saved.level or 1
        state.numNodes = saved.numNodes or 7
        state.edges = saved.edges
        state.pos = saved.pos
        state.moves = saved.moves or 0
        state.won = saved.won or false
        Render()
    else
        self:Reset()
    end
end

function game:SaveState()
    return {
        inProgress = true,
        level = state.level,
        numNodes = state.numNodes,
        edges = TG.DeepCopy(state.edges),
        pos = TG.DeepCopy(state.pos),
        moves = state.moves,
        won = state.won,
    }
end

function game:GetStats()
    local stats = TG:GetStatsTable(self.id)
    local crossings = CountCrossings(state.edges, state.pos, state.numNodes)
    return {
        { label = "Level", value = "#" .. state.level },
        { label = "Crossings Left", value = crossings },
        { label = "Swaps", value = state.moves },
        { label = "Puzzles Solved", value = stats.solved or 0 },
    }
end

TG:RegisterGame(game)
