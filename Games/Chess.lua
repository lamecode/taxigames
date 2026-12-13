local _, TG = ...

local SIZE = 8
local CELL = 42

local PIECE_VALUES = {
    pawn = 100,
    knight = 320,
    bishop = 330,
    rook = 500,
    queen = 900,
    king = 20000,
}

local function PieceIcon(color, kind)
    return "Interface\\AddOns\\TaxiGames\\assets\\chess_" .. color .. "_" .. kind .. ".png"
end

local game = {
    id = "chess",
    name = "Chess",
    description = "Play Chess against an AI opponent with legal move hints.",
    tutorial = "Standard Chess rules against an AI opponent (you play White).\n\n" ..
               "• Click any White piece to highlight all legal moves in green.\n" ..
               "• Click a green square to move or capture.\n" ..
               "• Pawns reaching the top row automatically promote to a Queen.\n" ..
               "• Checkmate the Black King to win!",
}

local state = {
    board = {}, -- board[r][c] = { c = "w"|"b", k = "king"|... } or nil
    turn = "w",
    gameOver = false,
    resultText = "Your turn (White)",
    lastFrom = nil,
    lastTo = nil,
}

local selected = nil
local legalMoves = {}
local cells = {}
local animPiece = nil
local slideAnim = nil -- { fromR, fromC, toR, toC, piece, t }
local ui = {}

local function InitialBoard()
    local b = {}
    for r = 1, 8 do b[r] = {} end
    local back = { "rook", "knight", "bishop", "queen", "king", "bishop", "knight", "rook" }
    for c = 1, 8 do
        b[1][c] = { c = "b", k = back[c] }
        b[2][c] = { c = "b", k = "pawn" }
        b[7][c] = { c = "w", k = "pawn" }
        b[8][c] = { c = "w", k = back[c] }
    end
    return b
end

local function CloneBoard(b)
    local nb = {}
    for r = 1, 8 do
        nb[r] = {}
        for c = 1, 8 do
            if b[r][c] then
                nb[r][c] = { c = b[r][c].c, k = b[r][c].k }
            end
        end
    end
    return nb
end

local function PseudoMovesForPiece(b, r, c)
    local p = b[r][c]
    if not p then return {} end
    local moves = {}
    local col = p.c
    local opp = (col == "w") and "b" or "w"

    local function AddIf(nr, nc)
        if nr >= 1 and nr <= 8 and nc >= 1 and nc <= 8 then
            local target = b[nr][nc]
            if not target or target.c == opp then
                table.insert(moves, { nr, nc })
            end
        end
    end

    local function Slide(dirs)
        for _, d in ipairs(dirs) do
            local nr, nc = r + d[1], c + d[2]
            while nr >= 1 and nr <= 8 and nc >= 1 and nc <= 8 do
                local target = b[nr][nc]
                if not target then
                    table.insert(moves, { nr, nc })
                else
                    if target.c == opp then
                        table.insert(moves, { nr, nc })
                    end
                    break
                end
                nr = nr + d[1]
                nc = nc + d[2]
            end
        end
    end

    if p.k == "pawn" then
        local dir = (col == "w") and -1 or 1
        local startRow = (col == "w") and 7 or 2
        if r + dir >= 1 and r + dir <= 8 and not b[r + dir][c] then
            table.insert(moves, { r + dir, c })
            if r == startRow and not b[r + dir * 2][c] then
                table.insert(moves, { r + dir * 2, c })
            end
        end
        for _, dc in ipairs({ -1, 1 }) do
            local nr, nc = r + dir, c + dc
            if nr >= 1 and nr <= 8 and nc >= 1 and nc <= 8 and b[nr][nc] and b[nr][nc].c == opp then
                table.insert(moves, { nr, nc })
            end
        end
    elseif p.k == "knight" then
        for _, d in ipairs({ {-2,-1},{-2,1},{-1,-2},{-1,2},{1,-2},{1,2},{2,-1},{2,1} }) do
            AddIf(r + d[1], c + d[2])
        end
    elseif p.k == "bishop" then
        Slide({ {-1,-1},{-1,1},{1,-1},{1,1} })
    elseif p.k == "rook" then
        Slide({ {-1,0},{1,0},{0,-1},{0,1} })
    elseif p.k == "queen" then
        Slide({ {-1,-1},{-1,1},{1,-1},{1,1},{-1,0},{1,0},{0,-1},{0,1} })
    elseif p.k == "king" then
        for dr = -1, 1 do
            for dc = -1, 1 do
                if not (dr == 0 and dc == 0) then
                    AddIf(r + dr, c + dc)
                end
            end
        end
    end
    return moves
end

local function IsInCheck(b, color)
    local kr, kc
    for r = 1, 8 do
        for c = 1, 8 do
            if b[r][c] and b[r][c].c == color and b[r][c].k == "king" then
                kr, kc = r, c
                break
            end
        end
        if kr then break end
    end
    if not kr then return true end
    local opp = (color == "w") and "b" or "w"
    for r = 1, 8 do
        for c = 1, 8 do
            if b[r][c] and b[r][c].c == opp then
                for _, m in ipairs(PseudoMovesForPiece(b, r, c)) do
                    if m[1] == kr and m[2] == kc then
                        return true
                    end
                end
            end
        end
    end
    return false
end

local function ApplyMove(b, fr, fc, tr, tc)
    local nb = CloneBoard(b)
    local p = nb[fr][fc]
    nb[tr][tc] = p
    nb[fr][fc] = nil
    if p and p.k == "pawn" and (tr == 1 or tr == 8) then
        p.k = "queen"
    end
    return nb
end

local function LegalMovesForPiece(b, r, c)
    local p = b[r][c]
    if not p then return {} end
    local out = {}
    for _, m in ipairs(PseudoMovesForPiece(b, r, c)) do
        local nb = ApplyMove(b, r, c, m[1], m[2])
        if not IsInCheck(nb, p.c) then
            table.insert(out, m)
        end
    end
    return out
end

local function AllLegalMoves(b, color)
    local all = {}
    for r = 1, 8 do
        for c = 1, 8 do
            if b[r][c] and b[r][c].c == color then
                for _, m in ipairs(LegalMovesForPiece(b, r, c)) do
                    table.insert(all, { fr = r, fc = c, tr = m[1], tc = m[2] })
                end
            end
        end
    end
    return all
end

local function EvalBoard(b)
    local score = 0
    for r = 1, 8 do
        for c = 1, 8 do
            local p = b[r][c]
            if p then
                local v = PIECE_VALUES[p.k] or 0
                local centerBonus = (4.5 - math.abs(r - 4.5)) + (4.5 - math.abs(c - 4.5))
                if p.c == "b" then
                    score = score + v + centerBonus * 3
                else
                    score = score - v - centerBonus * 3
                end
            end
        end
    end
    return score
end

local function PickAIMove()
    local moves = AllLegalMoves(state.board, "b")
    if #moves == 0 then return nil end

    local bestScore = -999999
    local bestList = {}
    for _, m in ipairs(moves) do
        local b1 = ApplyMove(state.board, m.fr, m.fc, m.tr, m.tc)
        local s = EvalBoard(b1)
        -- 1-ply reply check for opponent best capture
        local replies = AllLegalMoves(b1, "w")
        if #replies == 0 then
            if IsInCheck(b1, "w") then
                s = 500000
            else
                s = 0
            end
        else
            local worstReply = 999999
            for _, rm in ipairs(replies) do
                if b1[rm.tr][rm.tc] then
                    local b2 = ApplyMove(b1, rm.fr, rm.fc, rm.tr, rm.tc)
                    local es = EvalBoard(b2)
                    if es < worstReply then worstReply = es end
                end
            end
            if worstReply < 999999 then
                s = worstReply
            end
        end

        if s > bestScore then
            bestScore = s
            bestList = { m }
        elseif s == bestScore then
            table.insert(bestList, m)
        end
    end
    return bestList[math.random(1, #bestList)]
end

local function Render()
    if not game.frame then return end

    local legalSet = {}
    for _, m in ipairs(legalMoves) do
        legalSet[m[1] .. "," .. m[2]] = true
    end

    for r = 1, 8 do
        for c = 1, 8 do
            local btn = cells[r][c]
            local light = ((r + c) % 2 == 0)
            local isSel = selected and selected[1] == r and selected[2] == c
            local isLegal = legalSet[r .. "," .. c]
            local isLast = (state.lastFrom and state.lastFrom[1] == r and state.lastFrom[2] == c)
                        or (state.lastTo and state.lastTo[1] == r and state.lastTo[2] == c)

            if isSel then
                btn:SetBackdropColor(0.65, 0.55, 0.18, 1)
            elseif isLegal then
                btn:SetBackdropColor(0.22, 0.48, 0.30, 1)
            elseif isLast then
                btn:SetBackdropColor(light and 0.48 or 0.32, light and 0.44 or 0.30, light and 0.28 or 0.20, 1)
            elseif light then
                btn:SetBackdropColor(0.38, 0.34, 0.28, 1)
            else
                btn:SetBackdropColor(0.16, 0.15, 0.14, 1)
            end

            local p = state.board[r][c]
            local hideForSlide = slideAnim and slideAnim.toR == r and slideAnim.toC == c
            if p and not hideForSlide then
                btn.icon:SetTexture(PieceIcon(p.c, p.k))
                btn.icon:Show()
            else
                btn.icon:Hide()
            end
        end
    end

    ui.resultLabel:SetText(state.resultText)
    TG:SetStatusText(state.resultText)
end

local function CheckEndState(nextColor)
    local moves = AllLegalMoves(state.board, nextColor)
    if #moves == 0 then
        state.gameOver = true
        local stats = TG:GetStatsTable(game.id)
        if IsInCheck(state.board, nextColor) then
            if nextColor == "b" then
                state.resultText = "|cff55ee77Checkmate! You Win!|r"
                stats.wins = (stats.wins or 0) + 1
            else
                state.resultText = "|cffff5555Checkmate! Black Wins.|r"
                stats.losses = (stats.losses or 0) + 1
            end
        else
            state.resultText = "|cffffcc44Stalemate! Draw.|r"
            stats.draws = (stats.draws or 0) + 1
        end
        return true
    end
    if IsInCheck(state.board, nextColor) then
        state.resultText = (nextColor == "w") and "|cffff8844Check! Your turn (White)|r" or "Black is in Check..."
    else
        state.resultText = (nextColor == "w") and "Your turn (White)" or "Black thinking..."
    end
    return false
end

local function ExecuteMove(fr, fc, tr, tc, afterFn)
    local movingPiece = state.board[fr][fc]
    state.board = ApplyMove(state.board, fr, fc, tr, tc)
    state.lastFrom = { fr, fc }
    state.lastTo = { tr, tc }
    selected = nil
    legalMoves = {}

    if game.frame and game.frame:IsShown() and movingPiece then
        slideAnim = {
            fromR = fr, fromC = fc, toR = tr, toC = tc,
            piece = movingPiece, t = 0, afterFn = afterFn
        }
        animPiece:SetTexture(PieceIcon(movingPiece.c, movingPiece.k))
        animPiece:Show()
        Render()
    else
        Render()
        if afterFn then afterFn() end
    end
end

local function OnCellClick(r, c)
    if state.gameOver or state.turn ~= "w" or slideAnim then return end

    for _, m in ipairs(legalMoves) do
        if m[1] == r and m[2] == c and selected then
            ExecuteMove(selected[1], selected[2], r, c, function()
                if CheckEndState("b") then
                    Render()
                    return
                end
                state.turn = "b"
                Render()
                local aiMove = PickAIMove()
                if aiMove then
                    ExecuteMove(aiMove.fr, aiMove.fc, aiMove.tr, aiMove.tc, function()
                        state.turn = "w"
                        CheckEndState("w")
                        Render()
                    end)
                else
                    CheckEndState("b")
                    Render()
                end
            end)
            return
        end
    end

    local p = state.board[r][c]
    if p and p.c == "w" then
        selected = { r, c }
        legalMoves = LegalMovesForPiece(state.board, r, c)
        Render()
    else
        selected = nil
        legalMoves = {}
        Render()
    end
end

function game:Create(parent)
    local f = CreateFrame("Frame", nil, parent)

    local resultLabel = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    resultLabel:SetPoint("TOP", f, "TOP", 0, -10)
    ui.resultLabel = resultLabel

    local boardSize = SIZE * CELL
    local board = CreateFrame("Frame", nil, f, "BackdropTemplate")
    board:SetSize(boardSize, boardSize)
    board:SetPoint("TOP", resultLabel, "BOTTOM", 0, -8)
    board:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        edgeSize = 1,
    })
    board:SetBackdropBorderColor(0.55, 0.45, 0.25, 1)

    for r = 1, 8 do
        cells[r] = {}
        for c = 1, 8 do
            local btn = TG:CreateFlatButton(board, CELL, CELL, "")
            btn:SetPoint("TOPLEFT", board, "TOPLEFT", (c - 1) * CELL, -(r - 1) * CELL)
            local tex = btn:CreateTexture(nil, "OVERLAY")
            tex:SetSize(CELL - 6, CELL - 6)
            tex:SetPoint("CENTER")
            tex:Hide()
            btn.icon = tex
            btn:SetScript("OnClick", function() OnCellClick(r, c) end)
            cells[r][c] = btn
        end
    end

    animPiece = board:CreateTexture(nil, "OVERLAY", nil, 5)
    animPiece:SetSize(CELL - 6, CELL - 6)
    animPiece:Hide()

    local tip = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    tip:SetPoint("BOTTOM", f, "BOTTOM", 0, 10)
    tip:SetText("Click a White piece to see legal moves (green) and capture.")

    f:SetScript("OnUpdate", function(_, elapsed)
        if not slideAnim then return end
        slideAnim.t = slideAnim.t + elapsed
        local p = slideAnim.t / 0.14
        if p >= 1 then
            local fn = slideAnim.afterFn
            slideAnim = nil
            animPiece:Hide()
            Render()
            if fn then fn() end
        else
            local ease = 1 - (1 - p) * (1 - p)
            local sx = (slideAnim.fromC - 1) * CELL + 3
            local sy = -(slideAnim.fromR - 1) * CELL - 3
            local ex = (slideAnim.toC - 1) * CELL + 3
            local ey = -(slideAnim.toR - 1) * CELL - 3
            animPiece:ClearAllPoints()
            animPiece:SetPoint("TOPLEFT", board, "TOPLEFT", sx + (ex - sx) * ease, sy + (ey - sy) * ease)
        end
    end)

    return f
end

function game:Reset()
    slideAnim = nil
    if animPiece then animPiece:Hide() end
    selected = nil
    legalMoves = {}
    state.board = InitialBoard()
    state.turn = "w"
    state.gameOver = false
    state.lastFrom = nil
    state.lastTo = nil
    state.resultText = "Your turn (White)"
    Render()
end

function game:LoadState(saved)
    slideAnim = nil
    if animPiece then animPiece:Hide() end
    selected = nil
    legalMoves = {}
    if saved and saved.board then
        state.board = saved.board
        state.turn = saved.turn or "w"
        state.gameOver = saved.gameOver or false
        state.lastFrom = saved.lastFrom
        state.lastTo = saved.lastTo
        state.resultText = saved.resultText or "Your turn (White)"
        Render()
    else
        self:Reset()
    end
end

function game:SaveState()
    return {
        inProgress = not state.gameOver,
        board = TG.DeepCopy(state.board),
        turn = state.turn,
        gameOver = state.gameOver,
        lastFrom = TG.DeepCopy(state.lastFrom),
        lastTo = TG.DeepCopy(state.lastTo),
        resultText = state.resultText,
    }
end

function game:GetStats()
    local stats = TG:GetStatsTable(self.id)
    return {
        { label = "Wins", value = stats.wins or 0 },
        { label = "Draws", value = stats.draws or 0 },
        { label = "Losses", value = stats.losses or 0 },
    }
end

TG:RegisterGame(game)
