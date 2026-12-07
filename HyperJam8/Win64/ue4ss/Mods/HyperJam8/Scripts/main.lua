-- HyperJam8: 8 local players for Hyper Jam (UE4SS Lua part).
-- The native part (xinput1_3.dll) raises the engine-side slot limit and enables 8 controllers.

local MAX = 8
local CSC = "/Game/Maps/MainMenu/CharacterSelection/CharacterSelectionController.CharacterSelectionController_C"

local function log(msg) print("[HyperJam8] " .. msg .. "\n") end

local function valid(o) return o ~= nil and o:IsValid() end

local selection = nil   -- current CharacterSelectionController_C
local fixedColumns = {} -- column object address -> sync state
local reported = false
local reportedColor = false
local reportedArena = false

local function setupSelection(cs)
    if not valid(cs) then return end
    cs.NumberOfSlots = MAX
    cs.enforceUniqueCharacters = false
end

local function setupSession(s)
    if not valid(s) then return end
    s.MaxPlayers = math.max(s.MaxPlayers, MAX)
    s.MaxSplitscreensPerConnection = MAX
end

NotifyOnNewObject(CSC, function(obj)
    selection = obj
    fixedColumns = {}
    setupSelection(obj)
    ExecuteWithDelay(1, function() ExecuteInGameThread(function() setupSelection(obj) end) end)
end)

NotifyOnNewObject("/Script/Engine.GameSession", function(obj)
    setupSession(obj)
    ExecuteWithDelay(1, function() ExecuteInGameThread(function() setupSession(obj) end) end)
end)

-- Character-select columns 5-8: the game picks column N's default character as character N,
-- but there are only 4 characters. That breaks the card's setup (it never gets bound to its
-- column), so give the column a valid character and keep the card in sync ourselves.
local function syncColumn(col)
    local idx = col.ColumnIndex
    if idx < 4 then return end
    local w = col.columnWidget
    if not valid(w) then return end
    local card = w.CardWidget
    if not valid(card) then return end
    local key = col:GetAddress()
    local st = fixedColumns[key]
    if not st then
        st = { ps = 0 }
        fixedColumns[key] = st
    end
    local cc = {}
    col:getCurrentCharacterClass(cc)
    local cls = cc.CharacterClass
    if not (cls and cls:IsValid()) then
        col:SetCharacter(idx % 4)
        col:getCurrentCharacterClass(cc)
        cls = cc.CharacterClass
    end
    if not valid(card.columnController) then card.columnController = col end
    local js = col.lastJoinState
    local redoState = not st.init
    if cls and cls:IsValid() then
        local last = card.lastRenderedCharacter
        if not (last and last:IsValid()) or last:GetAddress() ~= cls:GetAddress() then
            card:OnCharacterClassChanged(col, cls)
            redoState = true
        end
    end
    local ps = col.PlayerState
    local psKey = valid(ps) and ps:GetAddress() or 0
    if psKey ~= st.ps then
        st.ps = psKey
        card:onPlayerChanged()
        card:RefreshPlayerName()
        redoState = true
    end
    if redoState or card.lastRenderedJoinState ~= js then card:OnJoinStateChanged(js, col) end
    st.init = true
end

-- Lay out N columns of a canvas in one row so they fit on screen.
-- origSpacing: the anchor distance the game uses between columns (made for 4).
local function layoutRow(cc, origSpacing, width)
    if not valid(cc) then return end
    local n = cc:GetChildrenCount()
    if n <= 4 then return end
    local spacing = width / n
    local scale = spacing / origSpacing
    for i = 0, n - 1 do
        local c = cc:GetChildAt(i)
        if valid(c) then
            local x = 0.5 + (i - (n - 1) / 2) * spacing
            local s = c.Slot
            local a = s:GetAnchors()
            if math.abs(a.Minimum.X - x) > 0.0005 then
                s:SetAnchors({ Minimum = { X = x, Y = a.Minimum.Y }, Maximum = { X = x, Y = a.Maximum.Y } })
            end
            local rs = c.RenderTransform.Scale
            if math.abs(rs.X - scale) > 0.001 then c:SetRenderScale({ X = scale, Y = scale }) end
        end
    end
end

local statsScreens = {}
NotifyOnNewObject("/Game/Core/MatchEnd/StatsScreen/MatchStatsSceneWidget.MatchStatsSceneWidget_C", function(obj)
    statsScreens[#statsScreens + 1] = obj
end)

local function layoutStats()
    for i = #statsScreens, 1, -1 do
        local w = statsScreens[i]
        if not valid(w) then
            table.remove(statsScreens, i)
        else
            local ok, cc = pcall(function() return w.ColumnsContainer end)
            if not (ok and valid(cc)) then
                cc = w.WidgetTree.RootWidget:GetChildAt(1):GetChildAt(0):GetChildAt(0)
            end
            layoutRow(cc, 0.1775, 0.94)
        end
    end
end


-- Extra colours: with 8 players each of the 4 characters can appear twice, and the game colours
-- players by character. The 2nd (3rd...) copy of a character gets its own PlayerColorSet,
-- set as the character's CurrentColorSet override (the same field team modes use).
local COLOR_FIELDS = { "MainColor", "ScoreBarColor", "ScoreBarGlowColor", "ScoreBarTipColor", "LightTextColor",
    "ControllerLightColor", "TeamBgColor", "TeamPortraitColorize", "TeamScrimColor", "CharSelectScrimColor",
    "DarkCardBg", "FloatingPlayerNameColor" }
-- hue in degrees, or -1 for white
local ALT_HUE = { GangsterCharacter_C = -1, GhostCharacter_C = 0, MachoCharacter_C = 120, YukiCharacter_C = 180 }
local EXTRA_HUES = { 55, 280, 150, 330 }
local colorSets = {} -- hue -> UPlayerColorSet
local ourSets = {}   -- address -> true
local statics = {}   -- cached engine objects (lookups by name are slow in this build)

-- Characters and game states are tracked as they are created: FindAllOf/FindFirstOf cost
-- ~9 ms each here (UE4SS falls back to walking GUObjectArray), which would stutter the game.
local characters = {}
local gameState = nil
NotifyOnNewObject("/Script/HyperJam.PlayerCharacter", function(o) characters[#characters + 1] = o end)
NotifyOnNewObject("/Script/Engine.GameStateBase", function(o) gameState = o end)

local function liveCharacters()
    local out = {}
    for i = #characters, 1, -1 do
        local c = characters[i]
        if valid(c) then
            out[#out + 1] = c
        else
            table.remove(characters, i)
        end
    end
    return out
end

local function rgb2hsv(r, g, b)
    local mx, mn = math.max(r, g, b), math.min(r, g, b)
    local d = mx - mn
    local h = 0
    if d > 0 then
        if mx == r then h = ((g - b) / d) % 6 elseif mx == g then h = (b - r) / d + 2 else h = (r - g) / d + 4 end
        h = h * 60
    end
    return h, (mx > 0) and d / mx or 0, mx
end

local function hsv2rgb(h, s, v)
    local c = v * s
    local x = c * (1 - math.abs((h / 60) % 2 - 1))
    local m = v - c
    local r, g, b = 0, 0, 0
    if h < 60 then r, g = c, x elseif h < 120 then r, g = x, c elseif h < 180 then g, b = c, x
    elseif h < 240 then g, b = x, c elseif h < 300 then r, b = x, c else r, b = c, x end
    return r + m, g + m, b + m
end

local function getColorSet(hue)
    local cs = colorSets[hue]
    if valid(cs) then return cs end
    if not valid(statics.base) then
        statics.base = StaticFindObject("/Game/Player/Character/CharacterColors/OrangePlayerColor.Default__OrangePlayerColor_C")
    end
    if not valid(statics.cls) then statics.cls = StaticFindObject("/Script/HyperJam.PlayerColorSet") end
    if not valid(statics.engine) then statics.engine = FindFirstOf("GameEngine") end
    local base, cls = statics.base, statics.cls
    if not (valid(base) and valid(cls) and valid(statics.engine)) then return nil end
    cs = StaticConstructObject(cls, statics.engine)
    if not valid(cs) then return nil end
    for _, f in ipairs(COLOR_FIELDS) do
        local c = base[f]
        local h, sat, v = rgb2hsv(c.R, c.G, c.B)
        if hue < 0 then sat = sat * 0.08; v = math.min(1, v * 1.05) end
        local r, g, b = hsv2rgb(hue < 0 and 0 or hue, sat, v)
        cs[f] = { R = r, G = g, B = b, A = c.A }
    end
    cs.SortIndex = 10 + (hue < 0 and 0 or math.floor(hue))
    colorSets[hue] = cs
    ourSets[cs:GetAddress()] = true
    return cs
end

local function applyColors()
    local chars = liveCharacters()
    if #chars < 2 then return end
    local groups = {}
    -- team modes colour by team: if two players share a team index, leave colours to the game
    local teams, teamMode = {}, false
    for _, ch in ipairs(chars) do
        if valid(ch) then
            local ps = ch.PlayerState
            if valid(ps) then
                local t = -1
                pcall(function() t = ps.TeamIndex end)
                if t >= 0 and t < 255 then
                    if teams[t] then teamMode = true end
                    teams[t] = true
                end
            end
        end
    end
    if teamMode then
        for _, ch in ipairs(chars) do
            if valid(ch) then
                local cur = ch.CurrentColorSet
                if valid(cur) and ourSets[cur:GetAddress()] and valid(ch.colorSetClass) then
                    ch.CurrentColorSet = ch.colorSetClass:GetCDO()
                    ch:OnRep_CurrentColorSet()
                end
            end
        end
        return
    end
    for _, ch in ipairs(chars) do
        if valid(ch) then
            local ps = ch.PlayerState
            if valid(ps) then
                local key = ch:GetClass():GetFName():ToString()
                groups[key] = groups[key] or {}
                local slot = 99
                pcall(function() slot = ps.LastSlotIndex end)
                table.insert(groups[key], { ch = ch, slot = slot, id = ps.PlayerId })
            end
        end
    end
    for key, list in pairs(groups) do
        table.sort(list, function(a, b) if a.slot ~= b.slot then return a.slot < b.slot end return a.id < b.id end)
        for n, e in ipairs(list) do
            local ch = e.ch
            local cur = ch.CurrentColorSet
            local curOurs = valid(cur) and ourSets[cur:GetAddress()]
            -- the game's own FFA colour is the CDO of the character's colour class
            local own = ch.colorSetClass
            local curDefault = valid(cur) and valid(own) and cur:GetClass():GetAddress() == own:GetAddress()
            if n == 1 then
                if curOurs then
                    ch.CurrentColorSet = own:GetCDO()
                    ch:OnRep_CurrentColorSet()
                end
            elseif not valid(cur) or curOurs or curDefault then -- leave team-mode colours alone
                local hue = (n == 2) and ALT_HUE[key] or EXTRA_HUES[((n - 3) % #EXTRA_HUES) + 1]
                if hue == nil then hue = EXTRA_HUES[1] end
                local want = getColorSet(hue)
                if valid(want) and (not valid(cur) or cur:GetAddress() ~= want:GetAddress()) then
                    ch.CurrentColorSet = want
                    ch:OnRep_CurrentColorSet()
                end
            end
        end
    end
end

-- Round scoreboard and in-match score bars were sized for 4 rows.
local scoreboards, scoreBars = {}, {}
NotifyOnNewObject("/Game/Core/Scoreboard/ScoreboardWidget.ScoreboardWidget_C", function(o) scoreboards[#scoreboards + 1] = o end)
NotifyOnNewObject("/Game/UI/ScoreBars/ScoreBarsWidget.ScoreBarsWidget_C", function(o) scoreBars[#scoreBars + 1] = o end)

local function countPlayers()
    local gs = gameState
    if not valid(gs) then return 0 end
    return gs.PlayerArray:GetArrayNum()
end

local function fixScoreWidgets()
    local players = nil
    for i = #scoreboards, 1, -1 do
        local w = scoreboards[i]
        if not valid(w) then table.remove(scoreboards, i) else
            players = players or countPlayers()
            local pc = w.WidgetTree.RootWidget:GetChildAt(0):GetChildAt(0):GetChildAt(1)
            if valid(pc) then
                local want = players > 4 and (players > 6 and 0.74 or 0.86) or 1.0
                if math.abs(pc.RenderTransform.Scale.Y - want) > 0.001 then
                    pc:SetRenderTransformPivot({ X = 0, Y = 0.55 })
                    pc:SetRenderScale({ X = want, Y = want })
                end
            end
        end
    end
    for i = #scoreBars, 1, -1 do
        local w = scoreBars[i]
        if not valid(w) then table.remove(scoreBars, i) else
            local rb = w.WidgetTree.RootWidget:GetChildAt(1):GetChildAt(0):GetChildAt(0)
            if valid(rb) then
                local o = rb.Slot:GetOffsets()
                if o.Bottom < 190 then rb.Slot:SetOffsets({ Left = o.Left, Top = o.Top, Right = o.Right, Bottom = 190 }) end
            end
        end
    end
end

local teamScenes = {}
NotifyOnNewObject("/Game/UI/TeamSelect/TeamSelectScene.TeamSelectScene_C", function(o) teamScenes[#teamScenes + 1] = o end)

local function layoutTeamSelect()
    for i = #teamScenes, 1, -1 do
        local w = teamScenes[i]
        if not valid(w) then table.remove(teamScenes, i) else
            local r = w.WidgetTree.RootWidget
            layoutRow(r:GetChildAt(0):GetChildAt(0), 0.1875, 0.94)
            layoutRow(r:GetChildAt(2):GetChildAt(0):GetChildAt(2):GetChildAt(0), 0.1875, 0.94)
        end
    end
end


-- Scale the arena's resources with the number of players (vanilla values are tuned for 4):
--  * weapons: the spawn-delay curve (weapons already in play -> delay) is stretched by N/4,
--  * health packs: spawner cooldowns are shortened by 4/N,
--  * sudden-death ring: radius = initialRadius / (1 + speed * t), so initialRadius is scaled by
--    sqrt(N/4) to keep the same space per player while the ring closes.
local SCALE_LOOT, SCALE_RING = true, true
do -- HJ8.ini (next to the game exe): ScaleLoot=0 / ScaleRing=0 turn the scaling off
    local f = io.open("HJ8.ini", "r")
    if f then
        for line in f:lines() do
            local k, v = line:match("^%s*(%w+)%s*=%s*(%w+)")
            if k == "ScaleLoot" then SCALE_LOOT = v ~= "0" end
            if k == "ScaleRing" then SCALE_RING = v ~= "0" end
        end
        f:close()
    end
end
local origCurve = nil
local scaledHealth, scaledRings = {}, {}
local lastCurveN = 4
local function scaleArena()
    local n = math.max(4, math.min(MAX, countPlayers()))
    if SCALE_LOOT then
        if not origCurve then
            local cv = StaticFindObject("/Game/Core/WeaponSpawnRate.WeaponSpawnRate")
            if valid(cv) then
                origCurve = { obj = cv, t = {} }
                local keys = cv.FloatCurve.Keys
                for i = 1, #keys do origCurve.t[i] = keys[i].Time end
            end
        end
        if origCurve and valid(origCurve.obj) and n ~= lastCurveN then
            local keys = origCurve.obj.FloatCurve.Keys
            for i = 1, #keys do keys[i].Time = origCurve.t[i] * n / 4 end
            lastCurveN = n
            log("weapon spawn curve scaled for " .. n .. " players")
        end
        for _, h in ipairs(FindAllOf("HealthPickupSpawner_C") or {}) do
            if valid(h) then
                local a, f = h:GetAddress(), 4 / n
                local o = scaledHealth[a]
                if not (o and math.abs(h.cooldownMin - o.setMin) < 0.001) then
                    o = { min = h.cooldownMin, max = h.cooldownMax } -- fresh spawner: remember vanilla values
                    scaledHealth[a] = o
                end
                if o.n ~= n then
                    o.n, o.setMin, o.setMax = n, o.min * f, o.max * f
                    h.cooldownMin, h.cooldownMax = o.setMin, o.setMax
                end
            end
        end
    end
    if SCALE_RING then
        for _, r in ipairs(FindAllOf("SuddenDeathRing_C") or {}) do
            if valid(r) then
                local a = r:GetAddress()
                local o = scaledRings[a]
                if not (o and math.abs(r.initialRadius - o.set) < 0.01) then
                    o = { init = r.initialRadius }
                    scaledRings[a] = o
                end
                if o.n ~= n then
                    o.n, o.set = n, o.init * math.sqrt(n / 4)
                    r.initialRadius = o.set
                end
            end
        end
    end
end

local colorTick = 0

LoopAsync(200, function()
    ExecuteInGameThread(function()
        colorTick = colorTick + 1
        if colorTick % 3 == 0 then
            local ok, err = pcall(applyColors)
            if not ok and not reportedColor then reportedColor = true log("colour error: " .. tostring(err)) end
        end
        if colorTick % 10 == 0 then
            local ok, err = pcall(scaleArena)
            if not ok and not reportedArena then reportedArena = true log("arena scaling error: " .. tostring(err)) end
        end
        if #scoreboards > 0 or #scoreBars > 0 then
            local ok, err = pcall(fixScoreWidgets)
            if not ok and not reported then reported = true log("score layout error: " .. tostring(err)) end
        end
        if #teamScenes > 0 then
            local ok, err = pcall(layoutTeamSelect)
            if not ok and not reported then reported = true log("team layout error: " .. tostring(err)) end
        end
        if #statsScreens > 0 then
            local ok, err = pcall(layoutStats)
            if not ok and not reported then reported = true log("stats layout error: " .. tostring(err)) end
        end
        local cs = selection
        if not valid(cs) then return end
        if cs.NumberOfSlots ~= MAX then setupSelection(cs) end
        local cols = cs.columnControllers
        cols:ForEach(function(_, e)
            local col = e:get()
            if valid(col) then
                local ok, err = pcall(syncColumn, col)
                if not ok and not reported then reported = true log("column sync error: " .. tostring(err)) end
            end
        end)
        local w = cs.selectionWidget
        if valid(w) then pcall(layoutRow, w.ColumnsContainer, 0.1805, 0.9) end
    end)
    return false
end)

log("loaded (max players " .. MAX .. ")")
