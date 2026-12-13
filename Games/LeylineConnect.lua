local _, TG = ...

local PIPE_COLORS = {
    [1] = { 0.92, 0.25, 0.25 }, -- Red
    [2] = { 0.25, 0.58, 0.96 }, -- Blue
    [3] = { 0.25, 0.85, 0.40 }, -- Green
    [4] = { 0.95, 0.80, 0.20 }, -- Yellow
    [5] = { 0.72, 0.35, 0.92 }, -- Purple
    [6] = { 0.20, 0.88, 0.90 }, -- Cyan
}

local FALLBACK_PUZZLE = {
    size = 5,
    pairs = {
        { {1,1}, {1,5} },
        { {2,1}, {5,3} },
        { {2,2}, {4,3} },
        { {2,4}, {5,4} },
    },
}

local game = {
    id = "leyline_connect",
    name = "Leyline Connect",
    description = "Connect matching colored dots and fill 100% of the board.",
    tutorial = "Connect every pair of matching colored dots with pipes.\n\n" ..
               "Rules:\n" ..
               "• Pipes cannot cross or overlap each other.\n" ..
               "• You must cover 100% of the grid cells to complete the level!\n\n" ..
               "Controls:\n" ..
               "• Click & drag from a colored dot to its matching dot.\n" ..
               "• Drag backwards to erase, or click a dot to restart that color.",
}

local state = {
    level = 1,
    puzzle = nil,
    paths = {}, -- paths[colorIdx] = { {r,c}, ... }
    won = false,
}

local MAX_SIZE = 6
local BOARD_PX = 324
local cellFrames = {}
local activeColor = nil
local isDragging = false
local ui = {}

local function GenerateRandomPuzzle()
    local n = (math.random(1, 2) == 1) and 5 or 6
    local maxColors = (n == 5) and math.random(4, 5) or math.random(5, 6)
    local dirs = { {-1,0}, {1,0}, {0,-1}, {0,1} }

    for _ = 1, 60 do
        local visited = {}
        for r = 1, n do
            visited[r] = {}
            for c = 1, n do
                visited[r][c] = 0
            end
        end

        local function UnvisitedNeighbors(r, c)
            local list = {}
            for _, d in ipairs(dirs) do
                local nr, nc = r + d[1], c + d[2]
                if nr >= 1 and nr <= n and nc >= 1 and nc <= n and visited[nr][nc] == 0 then
                    table.insert(list, { nr, nc })
                end
            end
            return list
        end

        local paths = {}
        local remaining = n * n

        while remaining > 0 and #paths < maxColors do
            -- Pick unvisited cell with fewest unvisited neighbors
            local bestCells = {}
            local bestDeg = 99
            for r = 1, n do
                for c = 1, n do
                    if visited[r][c] == 0 then
                        local deg = #UnvisitedNeighbors(r, c)
                        if deg < bestDeg then
                            bestDeg = deg
                            bestCells = { { r, c } }
                        elseif deg == bestDeg then
                            table.insert(bestCells, { r, c })
                        end
                    end
                end
            end
            if #bestCells == 0 then break end
            local start = bestCells[math.random(1, #bestCells)]
            local pid = #paths + 1
            local path = { start }
            visited[start[1]][start[2]] = pid
            remaining = remaining - 1

            local targetLen = math.random(4, (n == 5) and 7 or 9)
            local cur = start
            while #path < targetLen do
                local nbs = UnvisitedNeighbors(cur[1], cur[2])
                if #nbs == 0 then break end
                -- Warnsdorff: prefer neighbors with fewest onward moves, ties random
                local scored = {}
                local minDeg = 99
                for _, nb in ipairs(nbs) do
                    local d = #UnvisitedNeighbors(nb[1], nb[2])
                    if d < minDeg then
                        minDeg = d
                        scored = { nb }
                    elseif d == minDeg then
                        table.insert(scored, nb)
                    end
                end
                local nextCell = scored[math.random(1, #scored)]
                table.insert(path, nextCell)
                visited[nextCell[1]][nextCell[2]] = pid
                remaining = remaining - 1
                cur = nextCell
            end
            paths[pid] = path
        end

        -- Try to absorb any leftover unvisited cells into adjacent path endpoints
        local changed = true
        while remaining > 0 and changed do
            changed = false
            for pid, path in ipairs(paths) do
                for _, endIdx in ipairs({ 1, #path }) do
                    local ep = path[endIdx]
                    local nbs = UnvisitedNeighbors(ep[1], ep[2])
                    if #nbs > 0 then
                        local pick = nbs[math.random(1, #nbs)]
                        if endIdx == 1 then
                            table.insert(path, 1, pick)
                        else
                            table.insert(path, pick)
                        end
                        visited[pick[1]][pick[2]] = pid
                        remaining = remaining - 1
                        changed = true
                        break
                    end
                end
            end
        end

        if remaining == 0 and #paths >= 4 then
            local allLongEnough = true
            for _, p in ipairs(paths) do
                if #p < 3 then
                    allLongEnough = false
                    break
                end
            end
            if allLongEnough then
                local pairsList = {}
                for i, p in ipairs(paths) do
                    pairsList[i] = { { p[1][1], p[1][2] }, { p[#p][1], p[#p][2] } }
                end
                return { size = n, pairs = pairsList }
            end
        end
    end

    return TG.DeepCopy(FALLBACK_PUZZLE)
end

local function GetLevel()
    if not state.puzzle then
        state.puzzle = GenerateRandomPuzzle()
    end
    return state.puzzle
end

local function IsEndpoint(r, c)
    local lvl = GetLevel()
    for colorIdx, pair in ipairs(lvl.pairs) do
        if (pair[1][1] == r and pair[1][2] == c) or (pair[2][1] == r and pair[2][2] == c) then
            return colorIdx
        end
    end
    return nil
end

local function GetCellOwner(r, c)
    for colorIdx, path in pairs(state.paths) do
        for idx, pt in ipairs(path) do
            if pt[1] == r and pt[2] == c then
                return colorIdx, idx
            end
        end
    end
    return nil, nil
end

local function IsPairComplete(colorIdx)
    local lvl = GetLevel()
    local pair = lvl.pairs[colorIdx]
    local path = state.paths[colorIdx]
    if not pair or not path or #path < 2 then
        return false
    end
    local first = path[1]
    local last = path[#path]
    local matchA = (first[1] == pair[1][1] and first[2] == pair[1][2] and last[1] == pair[2][1] and last[2] == pair[2][2])
    local matchB = (first[1] == pair[2][1] and first[2] == pair[2][2] and last[1] == pair[1][1] and last[2] == pair[1][2])
    return matchA or matchB
end

local function ComputeStats()
    local lvl = GetLevel()
    local totalCells = lvl.size * lvl.size
    local covered = 0
    for r = 1, lvl.size do
        for c = 1, lvl.size do
            if GetCellOwner(r, c) or IsEndpoint(r, c) then
                covered = covered + 1
            end
        end
    end
    local completePairs = 0
    for i = 1, #lvl.pairs do
        if IsPairComplete(i) then
            completePairs = completePairs + 1
        end
    end
    local pct = math.floor((covered / totalCells) * 100 + 0.5)
    return completePairs, #lvl.pairs, pct
end

local function Render()
    if not game.frame then
        return
    end
    local lvl = GetLevel()
    local n = lvl.size
    local cellPx = math.floor(BOARD_PX / n)

    for r = 1, MAX_SIZE do
        for c = 1, MAX_SIZE do
            local cf = cellFrames[r][c]
            if r <= n and c <= n then
                cf:Show()
                cf:SetSize(cellPx, cellPx)
                cf:ClearAllPoints()
                cf:SetPoint("TOPLEFT", ui.board, "TOPLEFT", (c - 1) * cellPx, -(r - 1) * cellPx)

                local ep = IsEndpoint(r, c)
                local owner, idx = GetCellOwner(r, c)
                local pipeColor = owner and PIPE_COLORS[owner] or nil

                -- Reset segments
                -- Reset cell background and segments
                cf:SetBackdropColor(0.09, 0.10, 0.14, 1)
                cf.hub:Hide()
                cf.segU:Hide()
                cf.segD:Hide()
                cf.segL:Hide()
                cf.segR:Hide()
                cf.dot:Hide()

                if owner then
                    local path = state.paths[owner]
                    cf:SetBackdropColor(pipeColor[1] * 0.34, pipeColor[2] * 0.34, pipeColor[3] * 0.34, 1)
                    cf.hub:SetColorTexture(pipeColor[1], pipeColor[2], pipeColor[3], 0.85)
                    cf.hub:Show()

                    local function ConnectTo(other)
                        if not other then return end
                        if other[1] < r then
                            cf.segU:SetColorTexture(pipeColor[1], pipeColor[2], pipeColor[3], 0.85)
                            cf.segU:Show()
                        elseif other[1] > r then
                            cf.segD:SetColorTexture(pipeColor[1], pipeColor[2], pipeColor[3], 0.85)
                            cf.segD:Show()
                        elseif other[2] < c then
                            cf.segL:SetColorTexture(pipeColor[1], pipeColor[2], pipeColor[3], 0.85)
                            cf.segL:Show()
                        elseif other[2] > c then
                            cf.segR:SetColorTexture(pipeColor[1], pipeColor[2], pipeColor[3], 0.85)
                            cf.segR:Show()
                        end
                    end

                    ConnectTo(path[idx - 1])
                    ConnectTo(path[idx + 1])
                end

                if ep then
                    local col = PIPE_COLORS[ep]
                    if not owner then
                        cf:SetBackdropColor(col[1] * 0.22, col[2] * 0.22, col[3] * 0.22, 1)
                    end
                    cf.dot:SetBackdropColor(col[1], col[2], col[3], 1)
                    cf.dot:SetSize(cellPx * 0.56, cellPx * 0.56)
                    cf.dot:Show()
                end
            else
                cf:Hide()
            end
        end
    end

    local donePairs, totalPairs, pct = ComputeStats()
    local wasWon = state.won
    state.won = (donePairs == totalPairs and pct == 100)
    if state.won and not wasWon then
        local stats = TG:GetStatsTable(game.id)
        stats.levelsCleared = (stats.levelsCleared or 0) + 1
    end

    ui.levelText:SetText("Level " .. state.level .. " (" .. n .. "x" .. n .. ")")
    if state.won then
        TG:SetStatusText("Level Complete! 100% Covered")
        ui.nextLvlBtn:Show()
    else
        TG:SetStatusText("Pairs: " .. donePairs .. "/" .. totalPairs .. "  |  Area: " .. pct .. "%")
        ui.nextLvlBtn:Hide()
    end
end

local function HandleCellEnter(r, c)
    if not isDragging or not activeColor then
        return
    end
    local path = state.paths[activeColor]
    if not path or #path == 0 then
        return
    end

    -- If already completed to matching endpoint and user isn't backtracking, stop
    local last = path[#path]
    if last[1] == r and last[2] == c then
        return
    end

    -- Backtrack if entering previous cell
    if #path >= 2 then
        local prev = path[#path - 1]
        if prev[1] == r and prev[2] == c then
            table.remove(path)
            Render()
            return
        end
    end

    -- If already completed at matching endpoint, don't extend further
    if IsPairComplete(activeColor) then
        return
    end

    -- Must be orthogonal neighbor of last cell
    local dist = math.abs(last[1] - r) + math.abs(last[2] - c)
    if dist ~= 1 then
        return
    end

    -- Check endpoint collision
    local ep = IsEndpoint(r, c)
    if ep and ep ~= activeColor then
        return
    end

    -- Check other path collision
    local owner = GetCellOwner(r, c)
    if owner then
        return
    end

    table.insert(path, { r, c })
    Render()
end

local function HandleCellDown(r, c)
    local ep = IsEndpoint(r, c)
    if ep then
        activeColor = ep
        state.paths[ep] = { { r, c } }
        isDragging = true
        Render()
        return
    end

    local owner, idx = GetCellOwner(r, c)
    if owner then
        activeColor = owner
        -- Trim path back to clicked cell
        local path = state.paths[owner]
        while #path > idx do
            table.remove(path)
        end
        isDragging = true
        Render()
    end
end

function game:Create(parent)
    local f = CreateFrame("Frame", nil, parent)

    local levelText = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    levelText:SetPoint("TOP", f, "TOP", 0, -12)
    ui.levelText = levelText

    local board = CreateFrame("Frame", nil, f, "BackdropTemplate")
    board:SetSize(BOARD_PX, BOARD_PX)
    board:SetPoint("TOP", levelText, "BOTTOM", 0, -8)
    board:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        edgeSize = 1,
    })
    board:SetBackdropColor(0.06, 0.07, 0.10, 1)
    board:SetBackdropBorderColor(0.35, 0.38, 0.48, 1)
    ui.board = board

    -- Global mouse-up detector while dragging + dot pulse on completed pairs
    local pulseTime = 0
    f:SetScript("OnUpdate", function(_, elapsed)
        if isDragging and not IsMouseButtonDown("LeftButton") then
            isDragging = false
            activeColor = nil
        end
        local lvl = GetLevel()
        local n = lvl.size
        local cellPx = math.floor(BOARD_PX / n)
        pulseTime = pulseTime + elapsed
        local pulse = 0.5 + 0.5 * math.sin(pulseTime * 5)
        for colorIdx, pair in ipairs(lvl.pairs) do
            if IsPairComplete(colorIdx) then
                local sz = cellPx * (0.54 + 0.08 * pulse)
                for _, pt in ipairs(pair) do
                    local cf = cellFrames[pt[1]] and cellFrames[pt[1]][pt[2]]
                    if cf and cf.dot and cf.dot:IsShown() then
                        cf.dot:SetSize(sz, sz)
                    end
                end
            end
        end
    end)

    for r = 1, MAX_SIZE do
        cellFrames[r] = {}
        for c = 1, MAX_SIZE do
            local cf = CreateFrame("Button", nil, board, "BackdropTemplate")
            cf:SetBackdrop({
                bgFile = "Interface\\Buttons\\WHITE8X8",
                edgeFile = "Interface\\Buttons\\WHITE8X8",
                edgeSize = 1,
            })
            cf:SetBackdropColor(0.09, 0.10, 0.14, 1)
            cf:SetBackdropBorderColor(0.18, 0.20, 0.26, 0.9)

            local segThickness = 14
            local hub = cf:CreateTexture(nil, "ARTWORK")
            hub:SetSize(segThickness, segThickness)
            hub:SetPoint("CENTER")
            cf.hub = hub

            local segU = cf:CreateTexture(nil, "ARTWORK")
            segU:SetWidth(segThickness)
            segU:SetPoint("TOP", cf, "TOP")
            segU:SetPoint("BOTTOM", cf, "CENTER")
            cf.segU = segU

            local segD = cf:CreateTexture(nil, "ARTWORK")
            segD:SetWidth(segThickness)
            segD:SetPoint("TOP", cf, "CENTER")
            segD:SetPoint("BOTTOM", cf, "BOTTOM")
            cf.segD = segD

            local segL = cf:CreateTexture(nil, "ARTWORK")
            segL:SetHeight(segThickness)
            segL:SetPoint("LEFT", cf, "LEFT")
            segL:SetPoint("RIGHT", cf, "CENTER")
            cf.segL = segL

            local segR = cf:CreateTexture(nil, "ARTWORK")
            segR:SetHeight(segThickness)
            segR:SetPoint("LEFT", cf, "CENTER")
            segR:SetPoint("RIGHT", cf, "RIGHT")
            cf.segR = segR

            local dot = CreateFrame("Frame", nil, cf, "BackdropTemplate")
            dot:SetPoint("CENTER")
            dot:SetFrameLevel(cf:GetFrameLevel() + 3)
            dot:SetBackdrop({
                bgFile = "Interface\\Buttons\\WHITE8X8",
                edgeFile = "Interface\\Buttons\\WHITE8X8",
                edgeSize = 2,
            })
            dot:SetBackdropBorderColor(1, 1, 1, 0.85)
            cf.dot = dot

            cf:SetScript("OnMouseDown", function(_, button)
                if button == "LeftButton" then
                    HandleCellDown(r, c)
                end
            end)
            cf:SetScript("OnEnter", function()
                HandleCellEnter(r, c)
            end)

            cellFrames[r][c] = cf
        end
    end

    local newPuzzleBtn = TG:CreateFlatButton(f, 92, 24, "New Puzzle")
    newPuzzleBtn:SetPoint("TOPLEFT", board, "BOTTOMLEFT", 0, -12)
    newPuzzleBtn:SetScript("OnClick", function()
        state.puzzle = GenerateRandomPuzzle()
        state.paths = {}
        state.won = false
        Render()
    end)

    local clearBtn = TG:CreateFlatButton(f, 84, 24, "Clear Board")
    clearBtn:SetPoint("TOP", board, "BOTTOM", 0, -12)
    clearBtn:SetScript("OnClick", function()
        state.paths = {}
        state.won = false
        Render()
    end)

    local nextLvlBtn = TG:CreateFlatButton(f, 96, 24, "Next Level >", { 0.18, 0.42, 0.24 })
    nextLvlBtn:SetPoint("TOPRIGHT", board, "BOTTOMRIGHT", 0, -12)
    nextLvlBtn:SetScript("OnClick", function()
        state.level = state.level + 1
        state.puzzle = GenerateRandomPuzzle()
        state.paths = {}
        state.won = false
        Render()
    end)
    ui.nextLvlBtn = nextLvlBtn

    local tip = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    tip:SetPoint("BOTTOM", f, "BOTTOM", 0, 8)
    tip:SetText("Click & drag from a colored dot to its match. Fill 100% of cells!")

    return f
end

function game:Reset()
    state.level = 1
    state.puzzle = GenerateRandomPuzzle()
    state.paths = {}
    state.won = false
    Render()
end

function game:LoadState(saved)
    if saved and saved.level then
        state.level = saved.level
        state.puzzle = saved.puzzle or GenerateRandomPuzzle()
        state.paths = saved.paths or {}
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
        puzzle = TG.DeepCopy(state.puzzle),
        paths = TG.DeepCopy(state.paths),
        won = state.won,
    }
end

function game:GetStats()
    local stats = TG:GetStatsTable(self.id)
    local donePairs, totalPairs, pct = ComputeStats()
    return {
        { label = "Level", value = "#" .. state.level },
        { label = "Pairs Connected", value = donePairs .. " / " .. totalPairs },
        { label = "Area Covered", value = pct .. "%" },
        { label = "Levels Cleared", value = stats.levelsCleared or 0 },
    }
end

TG:RegisterGame(game)
