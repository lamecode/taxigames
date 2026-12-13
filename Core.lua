local ADDON_NAME, TG = ...
_G.TaxiGames = TG

TG.games = {}       -- ordered list of game definitions
TG.gamesById = {}   -- lookup by id
TG.activeGame = nil -- currently loaded game definition
TG.activeFrame = nil

local MAIN_WIDTH = 584
local MAIN_HEIGHT = 568
local CONTENT_WIDTH = 396
local CONTENT_HEIGHT = 436
local STATS_WIDTH = 156

-- Deep copy utility for SavedVariables
function TG.DeepCopy(orig)
    if type(orig) ~= "table" then
        return orig
    end
    local copy = {}
    for k, v in pairs(orig) do
        copy[k] = TG.DeepCopy(v)
    end
    return copy
end

-- Register a minigame
-- def = { id, name, description, Create(parent, width, height), LoadState(state), SaveState(), Reset(), OnShow(), OnHide(), OnKeyDown(key) }
function TG:RegisterGame(def)
    if not def or not def.id or self.gamesById[def.id] then
        return
    end
    table.insert(self.games, def)
    self.gamesById[def.id] = def
end

-- Flat styled button helper
function TG:CreateFlatButton(parent, width, height, text, bgColor)
    local btn = CreateFrame("Button", nil, parent, "BackdropTemplate")
    btn:SetSize(width, height)
    btn:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        edgeSize = 1,
    })
    local r, g, b = 0.18, 0.20, 0.26
    if bgColor then
        r, g, b = bgColor[1], bgColor[2], bgColor[3]
    end
    btn:SetBackdropColor(r, g, b, 0.95)
    btn:SetBackdropBorderColor(0.45, 0.48, 0.58, 0.9)

    local label = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    label:SetPoint("CENTER")
    label:SetText(text or "")
    btn.label = label

    btn:SetScript("OnEnter", function(self)
        self:SetBackdropBorderColor(0.95, 0.80, 0.30, 1)
    end)
    btn:SetScript("OnLeave", function(self)
        self:SetBackdropBorderColor(0.45, 0.48, 0.58, 0.9)
    end)
    return btn
end

-- Custom button using assets/button.png
function TG:CreateClassicButton(parent, width, height, text)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(width, height)

    local bg = btn:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(btn)
    bg:SetTexture("Interface\\AddOns\\TaxiGames\\assets\\button.png")
    btn.bg = bg

    local label = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    label:SetPoint("CENTER", btn, "CENTER", 0, 0)
    label:SetTextColor(0.08, 0.08, 0.10)
    label:SetShadowOffset(0, 0)
    label:SetText(text or "")
    btn.label = label

    btn:SetScript("OnEnter", function(self)
        self.bg:SetVertexColor(1.0, 0.96, 0.86, 1)
    end)
    btn:SetScript("OnLeave", function(self)
        self.bg:SetVertexColor(1, 1, 1, 1)
        self.label:SetPoint("CENTER", self, "CENTER", 0, 0)
    end)
    btn:SetScript("OnMouseDown", function(self)
        self.bg:SetVertexColor(0.84, 0.84, 0.84, 1)
        self.label:SetPoint("CENTER", self, "CENTER", 1, -1)
    end)
    btn:SetScript("OnMouseUp", function(self)
        self.bg:SetVertexColor(self:IsMouseOver() and 1.0 or 1, self:IsMouseOver() and 0.96 or 1, self:IsMouseOver() and 0.86 or 1, 1)
        self.label:SetPoint("CENTER", self, "CENTER", 0, 0)
    end)
    return btn
end

function TG:InitDB()
    TaxiGamesDB = TaxiGamesDB or {}
    TaxiGamesDB.games = TaxiGamesDB.games or {}
    TaxiGamesDB.stats = TaxiGamesDB.stats or {}
    TaxiGamesDB.hiddenGames = TaxiGamesDB.hiddenGames or {}
    TaxiGamesDB.minimap = TaxiGamesDB.minimap or { angle = 220, hide = false }
    if TaxiGamesDB.colorblind == nil then
        TaxiGamesDB.colorblind = false
    end
    if TaxiGamesDB.welcomeShown == nil then
        TaxiGamesDB.welcomeShown = false
    end
end

function TG:IsGameHidden(gameId)
    return TaxiGamesDB and TaxiGamesDB.hiddenGames and TaxiGamesDB.hiddenGames[gameId] == true
end

function TG:IsGameFavorite(gameId)
    return TaxiGamesDB and TaxiGamesDB.favoriteGame == gameId
end

function TG:IsColorblind()
    return TaxiGamesDB and TaxiGamesDB.colorblind == true
end

function TG:BuildSettings()
    if self.settingsCategory or not (Settings and Settings.RegisterVerticalLayoutCategory) then
        return
    end
    self:InitDB()
    local category = Settings.RegisterVerticalLayoutCategory("TaxiGames")
    local setting = Settings.RegisterAddOnSetting(
        category,
        "TaxiGames_colorblind",
        "colorblind",
        TaxiGamesDB,
        Settings.VarType.Boolean,
        "Colorblind Mode",
        false
    )
    Settings.CreateCheckbox(category, setting, "Show symbols on colored orbs in Runelocked Match.")
    if setting.SetValueChangedCallback then
        setting:SetValueChangedCallback(function()
            if TG.activeGame and TG.activeGame.Refresh then
                TG.activeGame:Refresh()
            elseif TG.activeGame and TG.activeGame.OnShow and TG.mainFrame and TG.mainFrame:IsShown() then
                TG.activeGame:OnShow()
            end
        end)
    end
    Settings.RegisterAddOnCategory(category)
    self.settingsCategory = category
end

function TG:GetStatsTable(gameId)
    self:InitDB()
    TaxiGamesDB.stats[gameId] = TaxiGamesDB.stats[gameId] or {}
    return TaxiGamesDB.stats[gameId]
end

function TG:GetSavedState(gameId)
    self:InitDB()
    return TaxiGamesDB.games[gameId]
end

function TG:SetSavedState(gameId, state)
    self:InitDB()
    TaxiGamesDB.games[gameId] = state
end

function TG:HasSavedProgress(gameId)
    local s = self:GetSavedState(gameId)
    return type(s) == "table" and s.inProgress == true
end

function TG:SaveCurrentGame()
    if not self.activeGame then
        return
    end
    if self.activeGame.SaveState then
        local state = self.activeGame:SaveState()
        if state then
            self:SetSavedState(self.activeGame.id, state)
        end
    end
    TaxiGamesDB.lastGame = self.activeGame.id
end

function TG:RefreshStats()
    if not self.mainFrame or not self.mainFrame.statsRows then
        return
    end
    local rows = self.mainFrame.statsRows
    local list = {}
    if self.activeGame and self.activeGame.GetStats then
        list = self.activeGame:GetStats() or {}
    end
    if self.mainFrame.statsGameTitle then
        self.mainFrame.statsGameTitle:SetText(self.activeGame and self.activeGame.name or "")
    end
    for i = 1, #rows do
        local item = list[i]
        if item then
            rows[i].label:SetText(item.label or "")
            rows[i].value:SetText(tostring(item.value or ""))
            rows[i]:Show()
        else
            rows[i]:Hide()
        end
    end
end

function TG:SetStatusText(text)
    if self.mainFrame and self.mainFrame.statusText then
        self.mainFrame.statusText:SetText(text or "")
    end
    self:RefreshStats()
end

function TG:BuildMainFrame()
    if self.mainFrame then
        return self.mainFrame
    end

    local f = CreateFrame("Frame", "TaxiGamesMainFrame", UIParent, "BackdropTemplate")
    f:Hide()
    f:SetSize(MAIN_WIDTH, MAIN_HEIGHT)
    f:SetFrameStrata("DIALOG")
    f:SetAlpha(0.90)
    f:SetClampedToScreen(true)
    tinsert(UISpecialFrames, "TaxiGamesMainFrame")
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self)
        self:StartMoving()
    end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relPoint, x, y = self:GetPoint()
        TG:InitDB()
        TaxiGamesDB.point = { point = point, relPoint = relPoint, x = x, y = y }
    end)

    f:SetBackdrop({
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        tile = true, tileSize = 32, edgeSize = 32,
        insets = { left = 8, right = 8, top = 8, bottom = 8 },
    })

    -- Spellbook parchment background inside the classic border
    local spellBg = f:CreateTexture(nil, "BACKGROUND", nil, 1)
    spellBg:SetTexture("Interface\\Spellbook\\Spellbook-Page-1")
    spellBg:SetTexCoord(0.05, 0.90, 0.05, 0.90)
    spellBg:SetVertexColor(0.55, 0.48, 0.40, 0.92)
    spellBg:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -10)
    spellBg:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -10, 10)

    if TaxiGamesDB and TaxiGamesDB.point then
        local p = TaxiGamesDB.point
        f:SetPoint(p.point, UIParent, p.relPoint, p.x, p.y)
    else
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
    end

    -- Classic WoW top header ribbon
    local headerTex = f:CreateTexture(nil, "ARTWORK")
    headerTex:SetTexture("Interface\\DialogFrame\\UI-DialogBox-Header")
    headerTex:SetSize(256, 64)
    headerTex:SetPoint("TOP", f, "TOP", 0, 12)

    local headerTitle = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    headerTitle:SetPoint("TOP", headerTex, "TOP", 0, -14)
    headerTitle:SetText("TaxiGames")

    -- Custom Close button + Help (?) button
    local closeBtn = self:CreateClassicButton(f, 22, 22, "X")
    closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -12, -12)
    closeBtn:SetScript("OnClick", function()
        TG.dismissedThisFlight = true
        TG:SaveCurrentGame()
        f:Hide()
    end)

    local helpBtn = self:CreateClassicButton(f, 22, 22, "?")
    helpBtn:SetPoint("RIGHT", closeBtn, "LEFT", -4, 0)
    helpBtn:SetScript("OnClick", function()
        if f.welcomePanel then
            if f.welcomePanel:IsShown() then
                f.welcomePanel:Hide()
            else
                f.welcomePanel:Show()
            end
        end
    end)
    helpBtn:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("How TaxiGames Works")
        GameTooltip:AddLine("Click to replay the welcome tutorial.", 1, 1, 1)
        GameTooltip:Show()
    end)
    helpBtn:HookScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    -- Title bar (active game name + action buttons)
    local titleBg = CreateFrame("Frame", nil, f)
    titleBg:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -36)
    titleBg:SetPoint("TOPRIGHT", f, "TOPRIGHT", -14, -36)
    titleBg:SetHeight(26)

    local titleText = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    titleText:SetPoint("LEFT", titleBg, "LEFT", 4, 0)
    titleText:SetShadowOffset(1, -1)
    titleText:SetShadowColor(0, 0, 0, 1)
    titleText:SetText("TaxiGames")
    f.titleText = titleText

    -- Next Game button (with arrow)
    local nextBtn = self:CreateClassicButton(f, 104, 24, "Next Game >")
    nextBtn:SetPoint("RIGHT", titleBg, "RIGHT", -2, 0)
    nextBtn:SetScript("OnClick", function()
        TG:SwitchToRandomGame(true)
    end)
    f.nextBtn = nextBtn

    -- Games Library button
    local libBtn = self:CreateClassicButton(f, 114, 24, "Games Library")
    libBtn:SetPoint("RIGHT", nextBtn, "LEFT", -6, 0)
    libBtn:SetScript("OnClick", function()
        TG:ToggleLibrary()
    end)
    f.libBtn = libBtn

    -- Sub-header bar (Status + Reset button)
    local subBar = CreateFrame("Frame", nil, f)
    subBar:SetPoint("TOPLEFT", titleBg, "BOTTOMLEFT", 0, -4)
    subBar:SetPoint("TOPRIGHT", titleBg, "BOTTOMRIGHT", 0, -4)
    subBar:SetHeight(24)

    local statusText = subBar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    statusText:SetPoint("LEFT", subBar, "LEFT", 4, 0)
    statusText:SetJustifyH("LEFT")
    statusText:SetShadowOffset(1, -1)
    statusText:SetShadowColor(0, 0, 0, 1)
    statusText:SetText("")
    f.statusText = statusText

    local resetBtn = self:CreateClassicButton(subBar, 104, 24, "New Game")
    resetBtn:SetPoint("RIGHT", subBar, "RIGHT", -2, 0)
    resetBtn:SetScript("OnClick", function()
        if TG.activeGame and TG.activeGame.Reset then
            TG.activeGame:Reset()
            TG:SaveCurrentGame()
        end
    end)
    f.resetBtn = resetBtn

    local tutorialBtn = self:CreateClassicButton(subBar, 74, 24, "Tutorial")
    tutorialBtn:SetPoint("RIGHT", resetBtn, "LEFT", -6, 0)
    tutorialBtn:SetScript("OnClick", function()
        TG:ToggleTutorial()
    end)
    tutorialBtn:Hide()
    f.tutorialBtn = tutorialBtn

    -- Content container for games (left)
    local content = CreateFrame("Frame", nil, f, "BackdropTemplate")
    content:SetSize(CONTENT_WIDTH, CONTENT_HEIGHT)
    content:SetPoint("TOPLEFT", subBar, "BOTTOMLEFT", 2, -6)
    content:SetBackdrop({
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 14,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    content:SetBackdropBorderColor(0.80, 0.68, 0.35, 0.9)
    f.content = content

    -- Stats panel (right of game area)
    local statsPanel = CreateFrame("Frame", nil, f, "BackdropTemplate")
    statsPanel:SetSize(STATS_WIDTH, CONTENT_HEIGHT)
    statsPanel:SetPoint("TOPLEFT", content, "TOPRIGHT", 6, 0)
    statsPanel:SetBackdrop({
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 14,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    statsPanel:SetBackdropBorderColor(0.80, 0.68, 0.35, 0.9)
    f.statsPanel = statsPanel

    local statsHeader = statsPanel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    statsHeader:SetPoint("TOP", statsPanel, "TOP", 0, -12)
    statsHeader:SetText("Game Stats")

    local statsGameTitle = statsPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    statsGameTitle:SetPoint("TOP", statsHeader, "BOTTOM", 0, -4)
    statsGameTitle:SetTextColor(1.0, 0.90, 0.65)
    f.statsGameTitle = statsGameTitle

    local divider = statsPanel:CreateTexture(nil, "ARTWORK")
    divider:SetColorTexture(0.75, 0.62, 0.30, 0.6)
    divider:SetHeight(1)
    divider:SetPoint("TOPLEFT", statsPanel, "TOPLEFT", 10, -48)
    divider:SetPoint("TOPRIGHT", statsPanel, "TOPRIGHT", -10, -48)

    local statsRows = {}
    for i = 1, 7 do
        local row = CreateFrame("Frame", nil, statsPanel)
        row:SetSize(STATS_WIDTH - 20, 42)
        row:SetPoint("TOPLEFT", statsPanel, "TOPLEFT", 10, -56 - (i - 1) * 48)

        local lbl = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        lbl:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)

        local val = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        val:SetPoint("TOPLEFT", lbl, "BOTTOMLEFT", 0, -3)
        val:SetTextColor(1.0, 0.96, 0.85)

        row.label = lbl
        row.value = val
        row:Hide()
        statsRows[i] = row
    end
    f.statsRows = statsRows

    -- Bottom hint bar (live keyboard indicator)
    local hintBar = CreateFrame("Frame", nil, f, "BackdropTemplate")
    hintBar:SetSize(MAIN_WIDTH - 28, 22)
    hintBar:SetPoint("BOTTOM", f, "BOTTOM", 0, 10)
    hintBar:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        edgeSize = 1,
    })
    hintBar:SetBackdropColor(0.08, 0.07, 0.06, 0.80)
    hintBar:SetBackdropBorderColor(0.75, 0.62, 0.28, 0.75)

    local hintText = hintBar:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    hintText:SetPoint("CENTER", hintBar, "CENTER", 0, 0)
    hintText:SetShadowOffset(1, -1)
    hintText:SetShadowColor(0, 0, 0, 1)
    hintText:SetText("|cffffcc33Hover window to enable keyboard controls|r  |cffbbbbbb(Auto-saves)|r")
    f.hintBar = hintBar
    f.hintText = hintText

    -- Games Library overlay
    local libPanel = CreateFrame("Frame", nil, content, "BackdropTemplate")
    libPanel:SetAllPoints(content)
    libPanel:SetFrameLevel(content:GetFrameLevel() + 20)
    libPanel:SetBackdrop({
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 14,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    libPanel:SetBackdropBorderColor(0.85, 0.72, 0.38, 1)
    libPanel:Hide()

    local libTitle = libPanel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    libTitle:SetPoint("TOP", libPanel, "TOP", 0, -14)
    libTitle:SetText("Games Library")

    local libSub = libPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    libSub:SetPoint("TOP", libTitle, "BOTTOM", 0, -4)
    libSub:SetText("Choose a minigame to play (saved progress is kept per game)")

    local libClose = self:CreateClassicButton(libPanel, 82, 22, "Back")
    libClose:SetPoint("BOTTOM", libPanel, "BOTTOM", 0, 12)
    libClose:SetScript("OnClick", function()
        libPanel:Hide()
    end)

    libPanel.buttons = {}
    f.libPanel = libPanel

    -- First-time Welcome Screen overlay (animated flight preview)
    local welcomePanel = CreateFrame("Frame", nil, content, "BackdropTemplate")
    welcomePanel:SetAllPoints(content)
    welcomePanel:SetFrameLevel(content:GetFrameLevel() + 30)
    welcomePanel:SetBackdrop({
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 14,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    welcomePanel:SetBackdropBorderColor(0.95, 0.80, 0.35, 1)
    welcomePanel:Hide()

    local wTitle = welcomePanel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    wTitle:SetPoint("TOP", welcomePanel, "TOP", 0, -18)
    wTitle:SetText("Welcome to TaxiGames!")

    local wSub = welcomePanel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    wSub:SetPoint("TOP", wTitle, "BOTTOM", 0, -6)
    wSub:SetText("Turn long flight paths into minigame breaks.")

    -- Animated flight diagram box
    local animBox = CreateFrame("Frame", nil, welcomePanel, "BackdropTemplate")
    animBox:SetSize(340, 120)
    animBox:SetPoint("TOP", wSub, "BOTTOM", 0, -14)
    animBox:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 12,
    })
    animBox:SetBackdropColor(0.05, 0.06, 0.09, 0.95)
    animBox:SetBackdropBorderColor(0.65, 0.55, 0.28, 0.9)

    local startTex = animBox:CreateTexture(nil, "ARTWORK")
    startTex:SetSize(44, 44)
    startTex:SetPoint("LEFT", animBox, "LEFT", 20, 8)
    startTex:SetTexture("Interface\\AddOns\\TaxiGames\\assets\\welcome_start.png")

    local endTex = animBox:CreateTexture(nil, "ARTWORK")
    endTex:SetSize(44, 44)
    endTex:SetPoint("RIGHT", animBox, "RIGHT", -20, 8)
    endTex:SetTexture("Interface\\AddOns\\TaxiGames\\assets\\welcome_end.png")

    local flightLine = animBox:CreateTexture(nil, "BORDER")
    flightLine:SetColorTexture(0.95, 0.80, 0.30, 0.55)
    flightLine:SetHeight(2)
    flightLine:SetPoint("LEFT", startTex, "RIGHT", 4, 0)
    flightLine:SetPoint("RIGHT", endTex, "LEFT", -4, 0)

    local gryphonTex = animBox:CreateTexture(nil, "OVERLAY")
    gryphonTex:SetSize(38, 38)
    gryphonTex:SetTexture("Interface\\AddOns\\TaxiGames\\assets\\welcome_gryphon.png")

    local animStatus = animBox:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    animStatus:SetPoint("BOTTOM", animBox, "BOTTOM", 0, 10)
    animStatus:SetText("|cff55ee77Game Window Active!|r")

    local wTimer = 0
    welcomePanel:SetScript("OnUpdate", function(_, elapsed)
        wTimer = (wTimer + elapsed) % 2.8
        local p = wTimer / 2.8
        local x = -96 + 192 * p
        local y = 8 + math.sin(p * math.pi) * 16
        gryphonTex:ClearAllPoints()
        gryphonTex:SetPoint("CENTER", animBox, "CENTER", x, y)
        if p > 0.10 and p < 0.90 then
            animStatus:SetText("|cff55ee77In Flight -> Game Window Active!|r")
            animBox:SetBackdropBorderColor(0.32, 0.85, 0.45, 0.95)
        else
            animStatus:SetText("|cffffcc33Landed -> Progress Saved!|r")
            animBox:SetBackdropBorderColor(0.75, 0.62, 0.28, 0.9)
        end
    end)

    local infoText = welcomePanel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    infoText:SetWidth(340)
    infoText:SetJustifyH("LEFT")
    infoText:SetPoint("TOP", animBox, "BOTTOM", 0, -16)
    infoText:SetText(
        "|cffffcc33• Auto-Open & Auto-Save:|r Opens when you fly, saves when you land.\n\n" ..
        "|cffffcc33• Favorite & Hide:|r Star a favorite game in Games Library to always open it on flights, or hide games you don't want.\n\n" ..
        "|cffffcc33• Hover for Keyboard:|r Hover over the window to use keyboard controls; move away to fade to 40% visibility."
    )

    local gotItBtn = self:CreateClassicButton(welcomePanel, 140, 26, "Got it, Let's Play!")
    gotItBtn:SetPoint("BOTTOM", welcomePanel, "BOTTOM", 0, 16)
    gotItBtn:SetScript("OnClick", function()
        TG:InitDB()
        TaxiGamesDB.welcomeShown = true
        welcomePanel:Hide()
    end)
    f.welcomePanel = welcomePanel

    -- Per-game Tutorial overlay
    local tutPanel = CreateFrame("Frame", nil, content, "BackdropTemplate")
    tutPanel:SetAllPoints(content)
    tutPanel:SetFrameLevel(content:GetFrameLevel() + 25)
    tutPanel:SetBackdrop({
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 14,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    tutPanel:SetBackdropBorderColor(0.85, 0.72, 0.38, 1)
    tutPanel:Hide()

    local tutTitle = tutPanel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    tutTitle:SetPoint("TOP", tutPanel, "TOP", 0, -20)
    tutPanel.title = tutTitle

    local tutBody = tutPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    tutBody:SetWidth(CONTENT_WIDTH - 48)
    tutBody:SetJustifyH("LEFT")
    tutBody:SetPoint("TOP", tutTitle, "BOTTOM", 0, -18)
    tutPanel.body = tutBody

    local tutClose = self:CreateClassicButton(tutPanel, 100, 24, "Got it")
    tutClose:SetPoint("BOTTOM", tutPanel, "BOTTOM", 0, 16)
    tutClose:SetScript("OnClick", function()
        tutPanel:Hide()
    end)
    f.tutorialPanel = tutPanel

    -- Keyboard handling & 40% out-of-window transparency
    local curAlpha = 0.90
    f:EnableKeyboard(false)
    f:SetScript("OnEnter", function(self)
        self:EnableKeyboard(true)
    end)
    f:SetScript("OnUpdate", function(self, elapsed)
        local over = self:IsMouseOver()
        local targetAlpha = over and 0.90 or 0.40
        if math.abs(curAlpha - targetAlpha) > 0.01 then
            curAlpha = curAlpha + (targetAlpha - curAlpha) * math.min(1, elapsed * 10)
            self:SetAlpha(curAlpha)
        elseif curAlpha ~= targetAlpha then
            curAlpha = targetAlpha
            self:SetAlpha(curAlpha)
        end

        if over and not self:IsKeyboardEnabled() then
            self:EnableKeyboard(true)
            f.hintText:SetText("|cff55ee77Keyboard Controls Active|r  |cffbbbbbb(Progress saves automatically)|r")
            f.hintBar:SetBackdropBorderColor(0.32, 0.85, 0.45, 0.85)
        elseif not over and self:IsKeyboardEnabled() then
            self:EnableKeyboard(false)
            if TG.activeGame and TG.activeGame.OnClearKeys then
                TG.activeGame:OnClearKeys()
            end
            f.hintText:SetText("|cffffcc33Hover window to enable keyboard controls|r  |cffbbbbbb(Auto-saves)|r")
            f.hintBar:SetBackdropBorderColor(0.75, 0.62, 0.28, 0.75)
            if not InCombatLockdown() then
                self:SetPropagateKeyboardInput(true)
            end
        end
    end)
    f:SetScript("OnKeyDown", function(self, key)
        if key == "ESCAPE" then
            if f.tutorialPanel and f.tutorialPanel:IsShown() then
                f.tutorialPanel:Hide()
            elseif libPanel:IsShown() then
                libPanel:Hide()
            else
                TG.dismissedThisFlight = true
                TG:SaveCurrentGame()
                f:Hide()
            end
            if not InCombatLockdown() then
                self:SetPropagateKeyboardInput(false)
            end
            return
        end

        if libPanel:IsShown() then
            if not InCombatLockdown() then
                self:SetPropagateKeyboardInput(true)
            end
            return
        end

        local handled = false
        if TG.activeGame and TG.activeGame.OnKeyDown then
            handled = TG.activeGame:OnKeyDown(key) == true
        end
        if not InCombatLockdown() then
            self:SetPropagateKeyboardInput(not handled)
        end
    end)
    f:SetScript("OnKeyUp", function(self, key)
        if TG.activeGame and TG.activeGame.OnKeyUp then
            TG.activeGame:OnKeyUp(key)
        end
    end)

    f:SetScript("OnShow", function()
        if TG.reopenButton then
            TG.reopenButton:Hide()
        end
    end)

    f:SetScript("OnHide", function()
        if TG.activeGame and TG.activeGame.OnHide then
            TG.activeGame:OnHide()
        end
        TG:SaveCurrentGame()
        if UnitOnTaxi("player") then
            TG.dismissedThisFlight = true
            TG:ShowReopenButton()
        end
    end)

    self.mainFrame = f
    return f
end

function TG:ShowReopenButton()
    if not self.reopenButton then
        local btn = self:CreateClassicButton(UIParent, 140, 28, "Reopen Games")
        btn:SetFrameStrata("DIALOG")
        btn:SetAlpha(0.90)
        btn:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
        btn:SetScript("OnClick", function(self)
            self:Hide()
            TG.dismissedThisFlight = false
            TG:OpenPopup(TG.activeGame == nil)
        end)
        self.reopenButton = btn
    end
    self.reopenButton:Show()
end

function TG:HideReopenButton()
    if self.reopenButton then
        self.reopenButton:Hide()
    end
end

function TG:RefreshLibraryUI()
    local f = self:BuildMainFrame()
    local libPanel = f.libPanel

    for _, btn in ipairs(libPanel.buttons) do
        btn:Hide()
    end

    local cols = 4
    local tileW = 88
    local tileH = 80
    local gap = 6
    local startX = (CONTENT_WIDTH - (cols * tileW + (cols - 1) * gap)) / 2
    local startY = -44

    for i, game in ipairs(self.games) do
        local btn = libPanel.buttons[i]
        if not btn then
            btn = CreateFrame("Button", nil, libPanel, "BackdropTemplate")
            btn:SetSize(tileW, tileH)
            btn:SetBackdrop({
                bgFile = "Interface\\Buttons\\WHITE8X8",
                edgeFile = "Interface\\Buttons\\WHITE8X8",
                edgeSize = 1,
            })

            local icon = btn:CreateTexture(nil, "ARTWORK")
            icon:SetSize(36, 36)
            icon:SetPoint("TOP", btn, "TOP", 0, -14)
            btn.icon = icon

            local title = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            title:SetPoint("TOP", icon, "BOTTOM", 0, -3)
            title:SetWidth(tileW - 8)
            title:SetWordWrap(false)
            btn.title = title

            local badge = btn:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
            badge:SetPoint("BOTTOM", btn, "BOTTOM", 0, 3)
            btn.badge = badge

            local favBtn = self:CreateFlatButton(btn, 20, 18, "", { 0.16, 0.16, 0.22 })
            favBtn:SetPoint("TOPLEFT", btn, "TOPLEFT", 2, -2)
            local favIcon = favBtn:CreateTexture(nil, "OVERLAY")
            favIcon:SetSize(14, 14)
            favIcon:SetPoint("CENTER")
            favBtn.icon = favIcon
            btn.favBtn = favBtn

            local hideBtn = self:CreateFlatButton(btn, 20, 18, "", { 0.18, 0.20, 0.26 })
            hideBtn:SetPoint("TOPRIGHT", btn, "TOPRIGHT", -2, -2)
            local hideIcon = hideBtn:CreateTexture(nil, "OVERLAY")
            hideIcon:SetSize(15, 15)
            hideIcon:SetPoint("CENTER")
            hideBtn.icon = hideIcon
            btn.hideBtn = hideBtn

            btn:SetScript("OnEnter", function(self)
                self:SetBackdropBorderColor(0.95, 0.80, 0.30, 1)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetText(self.gameName or "")
                if self.gameDesc then
                    GameTooltip:AddLine(self.gameDesc, 1, 1, 1, true)
                end
                GameTooltip:AddLine(" ")
                GameTooltip:AddLine("Click tile: Play game", 0.7, 0.9, 1)
                GameTooltip:AddLine("Top-left Star: Set/unset Favorite", 1, 0.82, 0)
                GameTooltip:AddLine("Top-right Eye: Hide/Show in random rotation", 0.8, 0.8, 0.8)
                GameTooltip:Show()
            end)
            btn:SetScript("OnLeave", function(self)
                GameTooltip:Hide()
                if TG.activeGame and TG.activeGame.id == self.gameId then
                    self:SetBackdropBorderColor(0.35, 0.75, 0.95, 1)
                elseif TG:IsGameFavorite(self.gameId) then
                    self:SetBackdropBorderColor(0.95, 0.78, 0.22, 1)
                else
                    self:SetBackdropBorderColor(0.35, 0.38, 0.48, 0.9)
                end
            end)
            libPanel.buttons[i] = btn
        end

        local col = (i - 1) % cols
        local row = math.floor((i - 1) / cols)
        local x = startX + col * (tileW + gap)
        local y = startY - row * (tileH + gap)

        btn.gameId = game.id
        btn.gameName = game.name
        btn.gameDesc = game.description
        btn:ClearAllPoints()
        btn:SetPoint("TOPLEFT", libPanel, "TOPLEFT", x, y)
        btn.icon:SetTexture("Interface\\AddOns\\TaxiGames\\assets\\lib_" .. game.id .. ".png")
        btn.title:SetText(game.name)

        local isCurrent = (self.activeGame and self.activeGame.id == game.id)
        local hasSave = self:HasSavedProgress(game.id)
        local isHidden = self:IsGameHidden(game.id)
        local isFav = self:IsGameFavorite(game.id)

        if isFav then
            btn.favBtn:SetBackdropColor(0.42, 0.32, 0.10, 0.95)
            btn.favBtn.icon:SetTexture("Interface\\AddOns\\TaxiGames\\assets\\star_filled.png")
        else
            btn.favBtn:SetBackdropColor(0.14, 0.15, 0.20, 0.95)
            btn.favBtn.icon:SetTexture("Interface\\AddOns\\TaxiGames\\assets\\star_hollow.png")
        end

        if isHidden then
            btn.title:SetTextColor(0.50, 0.52, 0.56)
            btn.icon:SetAlpha(0.45)
            btn.hideBtn.icon:SetTexture("Interface\\AddOns\\TaxiGames\\assets\\eye_closed.png")
            btn.hideBtn:SetBackdropColor(0.32, 0.14, 0.14, 0.95)
        else
            btn.title:SetTextColor(1.0, 0.85, 0.30)
            btn.icon:SetAlpha(1.0)
            btn.hideBtn.icon:SetTexture("Interface\\AddOns\\TaxiGames\\assets\\eye_open.png")
            btn.hideBtn:SetBackdropColor(0.14, 0.16, 0.22, 0.95)
        end

        btn.favBtn:SetScript("OnClick", function()
            TG:InitDB()
            if TaxiGamesDB.favoriteGame == game.id then
                TaxiGamesDB.favoriteGame = nil
            else
                TaxiGamesDB.favoriteGame = game.id
            end
            TG:RefreshLibraryUI()
        end)

        btn.hideBtn:SetScript("OnClick", function()
            TG:InitDB()
            TaxiGamesDB.hiddenGames[game.id] = not TG:IsGameHidden(game.id) or nil
            TG:RefreshLibraryUI()
        end)

        if isCurrent then
            btn:SetBackdropColor(0.14, 0.22, 0.34, 0.95)
            btn:SetBackdropBorderColor(0.35, 0.75, 0.95, 1)
            btn.badge:SetText("|cff55ccffPlaying|r")
        elseif isFav then
            btn:SetBackdropColor(0.18, 0.15, 0.10, 0.95)
            btn:SetBackdropBorderColor(0.95, 0.78, 0.22, 1)
            btn.badge:SetText(hasSave and "|cff66ee77Saved|r" or "|cffffcc33Fav|r")
        elseif isHidden then
            btn:SetBackdropColor(0.08, 0.09, 0.12, 0.95)
            btn:SetBackdropBorderColor(0.25, 0.27, 0.34, 0.9)
            btn.badge:SetText("|cff888888Hidden|r")
        elseif hasSave then
            btn:SetBackdropColor(0.14, 0.16, 0.22, 0.95)
            btn:SetBackdropBorderColor(0.35, 0.38, 0.48, 0.9)
            btn.badge:SetText("|cff66ee77Saved|r")
        else
            btn:SetBackdropColor(0.12, 0.13, 0.18, 0.95)
            btn:SetBackdropBorderColor(0.35, 0.38, 0.48, 0.9)
            btn.badge:SetText("")
        end

        btn:SetScript("OnClick", function()
            libPanel:Hide()
            TG:LoadGame(game.id)
        end)

        btn:Show()
    end
end

function TG:ToggleLibrary()
    local f = self:BuildMainFrame()
    if f.tutorialPanel then f.tutorialPanel:Hide() end
    if f.libPanel:IsShown() then
        f.libPanel:Hide()
    else
        self:SaveCurrentGame()
        self:RefreshLibraryUI()
        f.libPanel:Show()
    end
end

function TG:ToggleTutorial()
    local f = self:BuildMainFrame()
    if not self.activeGame or not self.activeGame.tutorial then
        return
    end
    if f.tutorialPanel:IsShown() then
        f.tutorialPanel:Hide()
    else
        f.libPanel:Hide()
        f.tutorialPanel.title:SetText(self.activeGame.name .. " - How to Play")
        f.tutorialPanel.body:SetText(self.activeGame.tutorial)
        f.tutorialPanel:Show()
    end
end

function TG:LoadGame(gameId)
    local game = self.gamesById[gameId]
    if not game then
        return
    end

    local f = self:BuildMainFrame()
    f.libPanel:Hide()
    if f.tutorialPanel then f.tutorialPanel:Hide() end

    if self.activeGame and self.activeGame ~= game then
        if self.activeGame.OnHide then
            self.activeGame:OnHide()
        end
        self:SaveCurrentGame()
        if self.activeGame.frame then
            self.activeGame.frame:Hide()
        end
    end

    self.activeGame = game
    f.titleText:SetText(game.name)
    if game.tutorial then
        f.tutorialBtn:Show()
    else
        f.tutorialBtn:Hide()
    end
    self:SetStatusText("")

    if not game.frame then
        game.frame = game:Create(f.content, CONTENT_WIDTH, CONTENT_HEIGHT)
        game.frame:SetAllPoints(f.content)
    end

    game.frame:Show()

    local saved = self:GetSavedState(game.id)
    if saved and game.LoadState then
        game:LoadState(self.DeepCopy(saved))
    elseif game.Reset then
        game:Reset()
    end

    if game.OnShow then
        game:OnShow()
    end
    self:RefreshStats()
end

function TG:SwitchToRandomGame(excludeCurrent)
    if #self.games == 0 then
        return
    end

    local visible = {}
    for _, g in ipairs(self.games) do
        if not self:IsGameHidden(g.id) then
            table.insert(visible, g)
        end
    end
    if #visible == 0 then
        visible = self.games
    end

    if #visible == 1 then
        self:LoadGame(visible[1].id)
        return
    end

    local candidates = {}
    for _, g in ipairs(visible) do
        if not excludeCurrent or not self.activeGame or g.id ~= self.activeGame.id then
            table.insert(candidates, g)
        end
    end
    local pick = candidates[math.random(1, #candidates)]
    self:LoadGame(pick.id)
end

function TG:OpenPopup(randomGame)
    local f = self:BuildMainFrame()
    f:Show()
    self:InitDB()
    local showWelcome = not TaxiGamesDB.welcomeShown
    if showWelcome and f.welcomePanel then
        TaxiGamesDB.welcomeShown = true
        f.welcomePanel:Show()
    end

    if not TaxiGamesDB.firstGameOpened and self.gamesById["rune_match"] then
        TaxiGamesDB.firstGameOpened = true
        self:LoadGame("rune_match")
    elseif randomGame and TaxiGamesDB.favoriteGame and self.gamesById[TaxiGamesDB.favoriteGame] then
        self:LoadGame(TaxiGamesDB.favoriteGame)
    elseif randomGame or not self.activeGame then
        self:SwitchToRandomGame(false)
    else
        self:LoadGame(self.activeGame.id)
    end
end

-- Minimap Icon
local function UpdateMinimapButtonPos(btn)
    if not btn or not Minimap then return end
    TG:InitDB()
    local angle = TaxiGamesDB.minimap.angle or 220
    local rad = math.rad(angle)
    local w = Minimap:GetWidth() or 0
    local h = Minimap:GetHeight() or 0
    local rx = (w > 40) and ((w / 2) + 8) or 106
    local ry = (h > 40) and ((h / 2) + 8) or 106
    local cosA, sinA = math.cos(rad), math.sin(rad)
    local x, y = cosA * rx, sinA * ry
    if GetMinimapShape and GetMinimapShape() == "SQUARE" then
        local maxComp = math.max(math.abs(cosA), math.abs(sinA))
        if maxComp > 0 then
            x = (cosA / maxComp) * rx
            y = (sinA / maxComp) * ry
        end
    end
    btn:ClearAllPoints()
    btn:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

function TG:BuildMinimapButton()
    if self.minimapButton then
        return self.minimapButton
    end
    self:InitDB()

    local btn = CreateFrame("Button", "TaxiGamesMinimapButton", Minimap)
    btn:SetSize(31, 31)
    btn:SetFrameStrata("MEDIUM")
    btn:SetFrameLevel(8)
    btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    btn:RegisterForDrag("LeftButton")
    btn:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local icon = btn:CreateTexture(nil, "BACKGROUND")
    icon:SetSize(20, 20)
    icon:SetPoint("CENTER", btn, "CENTER", 0, 1)
    icon:SetTexture("Interface\\AddOns\\TaxiGames\\assets\\icon.png")
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    local border = btn:CreateTexture(nil, "OVERLAY")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT", btn, "TOPLEFT", 0, 0)
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

    UpdateMinimapButtonPos(btn)
    if Minimap.HookScript then
        Minimap:HookScript("OnSizeChanged", function()
            UpdateMinimapButtonPos(btn)
        end)
    end

    btn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("TaxiGames", 1, 0.82, 0)
        GameTooltip:AddLine("Left-click: Open / Close games", 1, 1, 1)
        GameTooltip:AddLine("Shift + Right-click: Hide icon", 0.8, 0.8, 0.8)
        GameTooltip:AddLine("Drag: Move icon", 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    btn:SetScript("OnClick", function(_, button)
        if button == "LeftButton" then
            local f = TG:BuildMainFrame()
            if f:IsShown() then
                TG:SaveCurrentGame()
                f:Hide()
            else
                TG:OpenPopup(TG.activeGame == nil)
            end
        elseif button == "RightButton" and IsShiftKeyDown() then
            TaxiGamesDB.minimap.hide = true
            btn:Hide()
            print("|cff55ccffTaxiGames:|r Minimap icon hidden. Type |cffffff00/tg minimap|r to show it again.")
        end
    end)

    btn:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local cx, cy = GetCursorPosition()
            local scale = Minimap:GetEffectiveScale()
            cx, cy = cx / scale, cy / scale
            local angle = math.deg(math.atan2(cy - my, cx - mx))
            TaxiGamesDB.minimap.angle = angle
            UpdateMinimapButtonPos(self)
        end)
    end)
    btn:SetScript("OnDragStop", function(self)
        self:SetScript("OnUpdate", nil)
    end)

    if TaxiGamesDB.minimap.hide then
        btn:Hide()
    else
        btn:Show()
    end

    self.minimapButton = btn
    return btn
end

-- Addon Compartment callbacks (the numbered minimap addon list)
function TaxiGames_OnAddonCompartmentClick(_, buttonName)
    if buttonName == "RightButton" and IsShiftKeyDown() then
        local btn = TG:BuildMinimapButton()
        TaxiGamesDB.minimap.hide = not TaxiGamesDB.minimap.hide
        if TaxiGamesDB.minimap.hide then
            btn:Hide()
        else
            btn:Show()
        end
        return
    end
    local f = TG:BuildMainFrame()
    if f:IsShown() then
        TG:SaveCurrentGame()
        f:Hide()
    else
        TG:OpenPopup(TG.activeGame == nil)
    end
end

function TaxiGames_OnAddonCompartmentEnter(_, menuButtonFrame)
    GameTooltip:SetOwner(menuButtonFrame, "ANCHOR_LEFT")
    GameTooltip:AddLine("TaxiGames", 1, 0.82, 0)
    GameTooltip:AddLine("Left-click: Open / Close games", 1, 1, 1)
    GameTooltip:AddLine("Shift + Right-click: Toggle minimap icon", 0.8, 0.8, 0.8)
    GameTooltip:Show()
end

function TaxiGames_OnAddonCompartmentLeave()
    GameTooltip:Hide()
end

-- Flight path watcher
local watcher = CreateFrame("Frame")
local wasOnTaxi = false
local checkAccum = 0
TG.dismissedThisFlight = false

local function CheckTaxiState()
    local onTaxi = UnitOnTaxi("player") and true or false
    if onTaxi and not wasOnTaxi then
        wasOnTaxi = true
        TG.dismissedThisFlight = false
        TG:OpenPopup(true)
    elseif not onTaxi and wasOnTaxi then
        wasOnTaxi = false
        TG.dismissedThisFlight = false
        TG:HideReopenButton()
        if TG.mainFrame and TG.mainFrame:IsShown() then
            TG:SaveCurrentGame()
            TG.mainFrame:Hide()
        end
    elseif not onTaxi then
        TG:HideReopenButton()
    end
end

watcher:RegisterEvent("ADDON_LOADED")
watcher:RegisterEvent("PLAYER_ENTERING_WORLD")
watcher:RegisterEvent("PLAYER_CONTROL_LOST")
watcher:RegisterEvent("PLAYER_CONTROL_GAINED")
watcher:RegisterEvent("TAXIMAP_CLOSED")
watcher:RegisterEvent("PLAYER_LOGOUT")

watcher:SetScript("OnEvent", function(self, event, arg1)
    if event == "ADDON_LOADED" and arg1 == ADDON_NAME then
        TG:InitDB()
        if math.randomseed then
            math.randomseed(time() % 2147483647)
        end
        TG:BuildMinimapButton()
        TG:BuildSettings()
    elseif event == "PLAYER_LOGOUT" then
        TG:SaveCurrentGame()
    elseif event == "TAXIMAP_CLOSED" or event == "PLAYER_CONTROL_LOST" or event == "PLAYER_CONTROL_GAINED" or event == "PLAYER_ENTERING_WORLD" then
        if event == "PLAYER_ENTERING_WORLD" and TG.minimapButton then
            UpdateMinimapButtonPos(TG.minimapButton)
        end
        CheckTaxiState()
        if C_Timer and C_Timer.After then
            C_Timer.After(0.25, function()
                CheckTaxiState()
                if TG.minimapButton then
                    UpdateMinimapButtonPos(TG.minimapButton)
                end
            end)
            if event == "PLAYER_ENTERING_WORLD" then
                TG:InitDB()
                if not TaxiGamesDB.welcomeShown then
                    C_Timer.After(1.5, function()
                        TG:InitDB()
                        if not TaxiGamesDB.welcomeShown then
                            TG:OpenPopup(false)
                        end
                    end)
                end
            end
        end
    end
end)

watcher:SetScript("OnUpdate", function(self, elapsed)
    checkAccum = checkAccum + elapsed
    if checkAccum >= 0.4 then
        checkAccum = 0
        CheckTaxiState()
    end
end)

-- Slash command to toggle/test outside flight paths
SLASH_TAXIGAMES1 = "/taxigames"
SLASH_TAXIGAMES2 = "/tg"
SlashCmdList["TAXIGAMES"] = function(msg)
    local cmd = (msg or ""):lower():match("^%s*(.-)%s*$")
    if cmd == "minimap" then
        local btn = TG:BuildMinimapButton()
        TaxiGamesDB.minimap.hide = not TaxiGamesDB.minimap.hide
        if TaxiGamesDB.minimap.hide then
            btn:Hide()
            print("|cff55ccffTaxiGames:|r Minimap icon hidden. Type |cffffff00/tg minimap|r to show it again.")
        else
            btn:Show()
            print("|cff55ccffTaxiGames:|r Minimap icon shown.")
        end
        return
    elseif cmd == "colorblind" then
        TG:InitDB()
        TaxiGamesDB.colorblind = not TaxiGamesDB.colorblind
        print("|cff55ccffTaxiGames:|r Colorblind mode " .. (TaxiGamesDB.colorblind and "|cff55ee77ON|r" or "|cffff5555OFF|r"))
        if TG.activeGame and TG.activeGame.Refresh then
            TG.activeGame:Refresh()
        end
        return
    end

    local f = TG:BuildMainFrame()
    if f:IsShown() then
        TG:SaveCurrentGame()
        f:Hide()
    else
        TG:OpenPopup(TG.activeGame == nil)
    end
end
