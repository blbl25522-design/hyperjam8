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
local reportedCards = false
local CARD_ROW_WIDTH, CARD_FILL = 0.96, 0.8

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
-- fill: card size relative to the spacing (1 = as large as the original layout allows).
local function layoutRow(cc, origSpacing, width, fill)
    if not valid(cc) then return end
    local n = cc:GetChildrenCount()
    if n <= 4 then return end
    local spacing = width / n
    local scale = spacing / origSpacing * (fill or 1)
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
local statsColorizer = nil -- set further down, once the colour helpers exist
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
            -- smaller than the spacing so neighbouring cards don't overlap
            layoutRow(cc, 0.1775, 0.95, 0.88)
            if statsColorizer then pcall(statsColorizer, w) end
        end
    end
end


-- Unique colours: the game colours players by character, so with 8 players two players on the
-- same character look the same. Every player gets their own colour, in slot order: the first
-- player on a character keeps the character's colour, every other player gets the next unused
-- colour of PALETTE. In matches the colour is set as the character's CurrentColorSet override
-- (the field team modes use); on the character-select cards the card's tints are recoloured.
local COLOR_FIELDS = { "MainColor", "ScoreBarColor", "ScoreBarGlowColor", "ScoreBarTipColor", "LightTextColor",
    "ControllerLightColor", "TeamBgColor", "TeamPortraitColorize", "TeamScrimColor", "CharSelectScrimColor",
    "DarkCardBg", "FloatingPlayerNameColor" }
local NATIVE = { GangsterCharacter_C = "Orange", GhostCharacter_C = "Pink", MachoCharacter_C = "Purple", YukiCharacter_C = "Blue" }
-- A colour is a character's own colour set (by name) or a number: a hue in degrees, or one of
-- VARIANTS, which also cap saturation (s) and brightness (v) so colours differ in lightness
-- too, not only in hue. Caps can be applied again without drifting.
local VARIANTS = {
    [-1] = { h = 0, s = 0.08, vm = 1.05 },   -- white
    [1335] = { h = 330, s = 0.62 },          -- light pink
}
-- Darker colours (brown, black) were tried: characters are outlined with a glow, so a dark
-- outline is invisible and brown reads as orange. Every colour here is far from the others.
local function spec(id) return VARIANTS[id] or { h = id } end
local function applySpec(h, s, v, id)
    local x = spec(id)
    if x.s then s = math.min(s, x.s) end
    if x.v then v = math.min(v, x.v) end
    if x.vm then v = math.min(1, v * x.vm) end
    return x.h, s, v
end
-- The Ghost's own magenta is too close to red and purple: Ghost players get light pink instead.
local REMAP = { Pink = 1335 }
-- extra colours for players without a pick, in order
local PALETTE = { 0, 125, -1, 58, "Orange", 1335, "Purple", "Blue" }
-- Colours a player can pick on the character-select card with LB/RB (keyboard Q/E), in order:
-- orange, yellow, green, blue, purple, light pink, red, white.
local CHOICES = { "Orange", 58, 125, "Blue", "Purple", 1335, 0, -1 }
local picks = {} -- controller id -> picked colour (kept for the whole session)
local colorSets = {} -- hue -> UPlayerColorSet
local ourSets = {}   -- address -> true
local statics = {}   -- cached engine objects (lookups by name are slow in this build)

-- Characters and game states are tracked as they are created: FindAllOf/FindFirstOf cost
-- ~9 ms each here (UE4SS falls back to walking GUObjectArray), which would stutter the game.
local characters = {}
local gameState = nil
local fourMatch = false -- the running match has 4 teams
local toPlace = {}      -- 4-team match: characters still to move to their team's corner
NotifyOnNewObject("/Script/HyperJam.PlayerCharacter", function(o)
    characters[#characters + 1] = o
    if fourMatch then toPlace[#toPlace + 1] = { ch = o, tries = 0 } end
end)
NotifyOnNewObject("/Script/Engine.GameStateBase", function(o)
    gameState = o
    pcall(function() if o:GetClass():GetFName():ToString() == "BP_MenuGameState_C" then fourMatch = false; toPlace = {} end end)
end)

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
        local r, g, b = hsv2rgb(applySpec(h, sat, v, hue))
        cs[f] = { R = r, G = g, B = b, A = c.A }
    end
    cs.SortIndex = 10 + math.floor(spec(hue).h)
    colorSets[hue] = cs
    ourSets[cs:GetAddress()] = true
    return cs
end

local function nativeSet(name)
    local k = "native" .. name
    if not valid(statics[k]) then
        statics[k] = StaticFindObject("/Game/Player/Character/CharacterColors/" .. name .. "PlayerColor.Default__" .. name .. "PlayerColor_C")
    end
    return statics[k]
end

local function setFor(color)
    if color == nil then return nil end
    if type(color) == "string" then return nativeSet(color) end
    return getColorSet(color)
end

local function hueOf(color)
    if color == nil then return nil end
    if type(color) == "number" then return color end
    local s = nativeSet(color)
    if not valid(s) then return nil end
    local c = s.MainColor
    return (rgb2hsv(c.R, c.G, c.B))
end

local function controllerId(pc)
    if not valid(pc) then return nil end
    if not valid(statics.gps) then statics.gps = StaticFindObject("/Script/Engine.Default__GameplayStatics") end
    local ok, id = pcall(function() return statics.gps:GetPlayerControllerID(pc) end)
    if ok and type(id) == "number" and id >= 0 then return id end
    return nil
end

local function pickFor(pc)
    local id = controllerId(pc)
    if id == nil then return nil end
    return picks[id]
end

-- list: { {order=, key=<character class name>, pick=<colour or nil>} } -> sets e.color for every entry
local function assignColors(list)
    table.sort(list, function(a, b) return a.order < b.order end)
    local used = {}
    for _, e in ipairs(list) do -- picked colours first
        e.color = nil
        if e.pick ~= nil and not used[e.pick] then used[e.pick] = true; e.color = e.pick end
    end
    for _, e in ipairs(list) do
        local n = NATIVE[e.key]
        n = REMAP[n] or n
        if e.color == nil and n and not used[n] then used[n] = true; e.color = n end
    end
    for _, e in ipairs(list) do
        if e.color == nil then
            for _, p in ipairs(PALETTE) do
                if not used[p] then used[p] = true; e.color = p; break end
            end
        end
    end
end

-- recolour a tint shown by the game (made from the character's own colour) to another hue
local function recolor(c, hue)
    local h, s, v = rgb2hsv(c.R, c.G, c.B)
    local r, g, b = hsv2rgb(applySpec(h, s, v, hue))
    return { R = r, G = g, B = b, A = c.A }
end

local function near(a, b)
    return math.abs(a.R - b.R) + math.abs(a.G - b.G) + math.abs(a.B - b.B) + math.abs(a.A - b.A) < 0.004
end

local cardTints = {} -- card address -> { field -> {orig=, set=} }
local CARD_TINTS = {
    { "Stroke", function(card) local m = card.strokeMaterial
        if not valid(m) then return nil end
        return m:K2_GetVectorParameterValue(FName("Color")) end,
      function(card, c) card.strokeMaterial:SetVectorParameterValue(FName("Color"), c) end },
    { "Scrim", function(card) return card.Scrim.ColorAndOpacity end,
      function(card, c) card.Scrim:SetColorAndOpacity(c) end },
    { "JoinBg", function(card) return card.JoinBg.ColorAndOpacity end,
      function(card, c) card.JoinBg:SetColorAndOpacity(c) end },
    { "Throbber", function(card) return card.ThrobberBorder.ContentColorAndOpacity end,
      function(card, c) card.ThrobberBorder:SetContentColorAndOpacity(c) end },
}

-- hue = nil: show the game's own colour again
local function tintCard(card, hue)
    local key = card:GetAddress()
    local st = cardTints[key]
    if not st then
        if hue == nil then return end
        st = {}
        cardTints[key] = st
    end
    for _, t in ipairs(CARD_TINTS) do
        local okGet, cur = pcall(t[2], card)
        if okGet and cur ~= nil then
            cur = { R = cur.R, G = cur.G, B = cur.B, A = cur.A }
            local s = st[t[1]]
            local ours = s and near(cur, s.set)
            if hue == nil then
                if ours then t[3](card, s.orig) end
                st[t[1]] = nil
            else
                local orig = ours and s.orig or cur
                if not (ours and s.hue == hue) then
                    local new = recolor(orig, hue)
                    t[3](card, new)
                    st[t[1]] = { orig = orig, set = new, hue = hue }
                end
            end
        end
    end
end

local shownColor = {} -- character-select column index -> colour shown on its card
local function colorCards(cs)
    local list = {}
    shownColor = {}
    cs.columnControllers:ForEach(function(_, e)
        local col = e:get()
        if not valid(col) then return end
        local w = col.columnWidget
        local card = valid(w) and w.CardWidget or nil
        if not valid(card) then return end
        local cc = {}
        col:getCurrentCharacterClass(cc)
        local cls = cc.CharacterClass
        if valid(col.PlayerState) and cls and cls:IsValid() then
            list[#list + 1] = { order = col.ColumnIndex, key = cls:GetFName():ToString(), card = card,
                pick = pickFor(col.PlayerController) }
        else
            tintCard(card, nil)
        end
    end)
    assignColors(list)
    for _, e in ipairs(list) do
        shownColor[e.order] = e.color
        if e.color == NATIVE[e.key] then tintCard(e.card, nil) else tintCard(e.card, hueOf(e.color)) end
    end
end

local assignedSet = {} -- character address -> colour set address we set
local psColor = {}     -- player state address -> colour set of that player (FFA only)
local players = {}     -- player state address -> { ps, key, order, own, color }
-- Our extra colour sets are not referenced by anything the engine tracks once the characters
-- are gone (scoreboard, perk screen, between rounds), so garbage collection deletes them:
-- rebuild any that are gone, every tick.
local function refreshColors(all)
    for a, e in pairs(players) do
        if all or not valid(psColor[a]) then
            if not valid(e.ps) then players[a] = nil; psColor[a] = nil else
                local want = (e.color == NATIVE[e.key] and valid(e.own)) and e.own or setFor(e.color)
                psColor[a] = valid(want) and want or nil
            end
        end
    end
end

local function applyColors()
    local chars = liveCharacters()
    refreshColors(false)
    if #chars < 2 then return end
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
        psColor = {}
        players = {}
        for _, ch in ipairs(chars) do
            if valid(ch) then
                local cur = ch.CurrentColorSet
                local a = ch:GetAddress()
                if valid(cur) and assignedSet[a] == cur:GetAddress() and valid(ch.colorSetClass) then
                    ch.CurrentColorSet = ch.colorSetClass:GetCDO()
                    ch:OnRep_CurrentColorSet()
                end
                assignedSet[a] = nil
            end
        end
        return
    end
    -- Every player seen this session is remembered with their slot and character, so the
    -- colours stay the same when players die (dead players have no character).
    local changed = false
    for _, ch in ipairs(chars) do
        if valid(ch) then
            local ps = ch.PlayerState
            if valid(ps) then
                local slot = 99
                pcall(function() slot = ps.LastSlotIndex end)
                if slot < 0 or slot > 64 then slot = 99 end
                local a = ps:GetAddress()
                local key = ch:GetClass():GetFName():ToString()
                local order = slot * 1000 + (ps.PlayerId % 1000)
                local own = valid(ch.colorSetClass) and ch.colorSetClass:GetCDO() or nil
                local e = players[a]
                local pick = nil
                pcall(function() pick = pickFor(ps:GetOwner()) end)
                if not e or e.key ~= key or e.order ~= order or e.pick ~= pick then
                    players[a] = { ps = ps, key = key, order = order, own = own, pick = pick }
                    changed = true
                end
            end
        end
    end
    -- forget players no longer in the game (after a rematch the old match's player states
    -- linger for a while next to the new ones)
    local inGame = nil
    if valid(gameState) then
        inGame = {}
        pcall(function() gameState.PlayerArray:ForEach(function(_, e) local p = e:get(); if valid(p) then inGame[p:GetAddress()] = true end end) end)
        if next(inGame) == nil then inGame = nil end
    end
    for a, e in pairs(players) do
        if not valid(e.ps) or (inGame and not inGame[a]) then players[a] = nil; psColor[a] = nil; changed = true end
    end
    if changed then
        local list = {}
        for _, e in pairs(players) do list[#list + 1] = e end
        assignColors(list)
    end
    refreshColors(changed)
    for _, ch in ipairs(chars) do
        local ps = valid(ch) and ch.PlayerState or nil
        local want = valid(ps) and psColor[ps:GetAddress()] or nil
        if valid(want) then
            local a = ch:GetAddress()
            local cur = ch.CurrentColorSet
            -- the game's own FFA colour is the CDO of the character's colour class
            local own = ch.colorSetClass
            local curDefault = valid(cur) and valid(own) and cur:GetClass():GetAddress() == own:GetAddress()
            local curOurs = valid(cur) and assignedSet[a] == cur:GetAddress()
            if not valid(cur) or curOurs or curDefault then -- leave other (team-mode) colours alone
                if not valid(cur) or cur:GetAddress() ~= want:GetAddress() then
                    ch.CurrentColorSet = want
                    ch:OnRep_CurrentColorSet()
                end
                assignedSet[a] = want:GetAddress()
            end
        end
    end
end

-- Round scoreboard (FFA): one column widget per player, coloured from the player state's colour.
local ffaColumns = {}
NotifyOnNewObject("/Game/Core/Scoreboard/ScoreboardColumns/ScoreboardFFAColumnWidget.ScoreboardFFAColumnWidget_C",
    function(o) ffaColumns[#ffaColumns + 1] = o end)

local function tintImage(img, c)
    if not valid(img) then return end
    local cur = img.Brush.TintColor.SpecifiedColor
    if math.abs(cur.R - c.R) + math.abs(cur.G - c.G) + math.abs(cur.B - c.B) > 0.004 then
        img:SetBrushTintColor({ SpecifiedColor = { R = c.R, G = c.G, B = c.B, A = cur.A }, ColorUseRule = 0 })
    end
end

local function colorScoreboard()
    for i = #ffaColumns, 1, -1 do
        local col = ffaColumns[i]
        if not valid(col) then table.remove(ffaColumns, i) else
            local ps = col.PlayerState
            local cs = valid(ps) and psColor[ps:GetAddress()] or nil
            if valid(cs) then
                local main, glow = cs.ScoreBarColor, cs.ScoreBarGlowColor
                tintImage(col.BarForeground, main)
                tintImage(col.BarForegroundCap, main)
                tintImage(col.ScoreCursorForeground, main)
                tintImage(col.BarGlow, glow)
                tintImage(col.BarGlowCap, glow)
                tintImage(col.ScoreCursorGlow, glow)
                local m = col.GlowCrown and col.GlowCrown.Brush.ResourceObject
                if valid(m) and m:GetClass():GetFName():ToString() == "MaterialInstanceDynamic" then
                    m:SetVectorParameterValue(FName("Color"), main)
                    m:SetVectorParameterValue(FName("GlowColor"), glow)
                end
                local b = col.BakedTextWidget
                if valid(b) then
                    local t = b.TextColor
                    if math.abs(t.R - main.R) + math.abs(t.G - main.G) + math.abs(t.B - main.B) > 0.004 then
                        b:SetColor({ R = main.R, G = main.G, B = main.B, A = t.A }, glow)
                    end
                end
            end
        end
    end
end

-- Perk selection between rounds: "<player>" / "next: <player>" titles use the player state's colour.
local perkScreens = {}
NotifyOnNewObject("/Game/Core/ItemSelection/ItemSelectionWidget.ItemSelectionWidget_C",
    function(o) perkScreens[#perkScreens + 1] = o end)

-- The perk screen shows one card per player, spaced for 4 players: with 8 the row runs from
-- -11% to 111% of the screen width. Scale the row (around the screen centre) to fit. A card is
-- ~17% of the width on a 16:9 screen (measured), wider on narrower screens.
local function fitPerkCards(w)
    local canvas = w.ItemsCanvas
    if not valid(canvas) then return end
    local mn, mx = 9, -9
    w.itemWidgets:ForEach(function(_, e)
        local c = e:get()
        if valid(c) and valid(c.Slot) then
            local a = c.Slot.LayoutData.Anchors.Minimum.X
            if a < mn then mn = a end
            if a > mx then mx = a end
        end
    end)
    if mx < mn then return end
    if not valid(statics.wl) then statics.wl = StaticFindObject("/Script/UMG.Default__WidgetLayoutLibrary") end
    local aspect = 16 / 9
    pcall(function() local v = statics.wl:GetViewportSize(w); if v.X > 0 and v.Y > 0 then aspect = v.X / v.Y end end)
    local f = 0.17 * (16 / 9) / aspect
    local sc = math.min(1, 0.96 / (mx - mn + f))
    if math.abs(canvas.RenderTransform.Scale.X - sc) > 0.005 then canvas:SetRenderScale({ X = sc, Y = sc }) end
end

local function colorPerkTitles()
    for i = #perkScreens, 1, -1 do
        local w = perkScreens[i]
        if not valid(w) then table.remove(perkScreens, i) else
            pcall(fitPerkCards, w)
            -- The upcoming players' names sit in a fixed 185-wide box anchored off the right edge,
            -- sized for English names; longer (Arabic) names ran off the screen. Widen the box
            -- leftwards to the text's width.
            w.playerNameWidgets:ForEach(function(_, e)
                local nw = e:get()
                if not (valid(nw) and valid(nw.AnimateContainer) and valid(nw.BakedTextWidget)) then return end
                local sl = nw.AnimateContainer.Slot
                local o, a = sl.LayoutData.Offsets, sl.LayoutData.Anchors
                local want = nw.BakedTextWidget:GetDesiredSize().X + 24
                if a.Minimum.X > 0.5 and o.Right < want then
                    sl:SetOffsets({ Left = o.Left - (want - o.Right), Top = o.Top, Right = want, Bottom = o.Bottom })
                end
            end)
            local m = w.manager
            if valid(m) then
                local names = w.playerNameWidgets
                m.playerOrder:ForEach(function(k, e)
                    local ps = e:get()
                    local cs = valid(ps) and psColor[ps:GetAddress()] or nil
                    if not valid(cs) or k > names:GetArrayNum() then return end
                    local nw = names[k]
                    if not valid(nw) then return end
                    local main, glow = cs.ScoreBarColor, cs.ScoreBarGlowColor
                    local t = nw.titleColor
                    if math.abs(t.R - main.R) + math.abs(t.G - main.G) + math.abs(t.B - main.B) > 0.004 then
                        nw.titleColor = { R = main.R, G = main.G, B = main.B, A = t.A }
                        nw.titleGlowColor = { R = glow.R, G = glow.G, B = glow.B, A = nw.titleGlowColor.A }
                        if valid(nw.BakedTextWidget) then nw.BakedTextWidget:SetColor(nw.titleColor, nw.titleGlowColor) end
                    end
                    -- the line under the name
                    local u = valid(nw.Underline) and nw.Underline.Brush.ResourceObject or nil
                    if valid(u) and u:GetClass():GetFName():ToString() == "MaterialInstanceDynamic" then
                        local key = FName("Color")
                        local c = u:K2_GetVectorParameterValue(key)
                        if math.abs(c.R - main.R) + math.abs(c.G - main.G) + math.abs(c.B - main.B) > 0.004 then
                            u:SetVectorParameterValue(key, { R = main.R, G = main.G, B = main.B, A = c.A })
                        end
                    end
                end)
            end
        end
    end
end

-- Airstrikes (dead players): the aiming reticle, the incoming-strike circle and the lightning
-- explosion are coloured from the player state's own colour (MainColor). Give them the
-- player's colour. Players on their character's own colour are left alone.
local function hueForPs(ps)
    if not valid(ps) then return nil end
    local e = players[ps:GetAddress()]
    if not e or e.color == nil or e.color == NATIVE[e.key] then return nil end
    return hueOf(e.color)
end

local function extraColorOf(ps)
    if not valid(ps) then return nil end
    local e = players[ps:GetAddress()]
    if not e or e.color == nil or e.color == NATIVE[e.key] then return nil end
    local cs = psColor[ps:GetAddress()]
    if not valid(cs) then return nil end
    local c = cs.MainColor
    return { R = c.R, G = c.G, B = c.B, A = 1 }
end

local reticles = {}
NotifyOnNewObject("/Game/Player/Airstrike/Reticule/AirstrikeReticuleWidget.AirstrikeReticuleWidget_C",
    function(o) reticles[#reticles + 1] = o end)

local function colorReticles()
    for i = #reticles, 1, -1 do
        local w = reticles[i]
        if not valid(w) then table.remove(reticles, i) else
            local c = extraColorOf(w.ownerPlayerState)
            if c then
                local b = w.ColorizedBorder
                if valid(b) then
                    local cur = b.ContentColorAndOpacity
                    c.A = cur.A
                    if not near(cur, c) then b:SetContentColorAndOpacity(c) end
                end
                local d = w.InnerDotColored
                if valid(d) then
                    local cur = d.BrushColor
                    c.A = cur.A
                    if not near(cur, c) then d:SetBrushColor(c) end
                end
            end
        end
    end
end

-- The circle and the explosion set their colour in BeginPlay, right after they are created:
-- set ours a moment later, and again in case BeginPlay ran late.
local function later(ms, fn)
    ExecuteWithDelay(ms, function() ExecuteInGameThread(function() pcall(fn) end) end)
end

NotifyOnNewObject("/Game/Player/Airstrike/BP_IncomingAirstrikeIndicator.BP_IncomingAirstrikeIndicator_C", function(o)
    local function paint()
        if not valid(o) then return end
        local pawn = o:GetInstigator()
        if not valid(pawn) then pawn = o:GetOwner() end
        local c = valid(pawn) and extraColorOf(pawn.PlayerState) or nil
        if not c then return end
        local m = o.circle:GetMaterial(0)
        if not valid(m) or m:GetClass():GetFName():ToString() ~= "MaterialInstanceDynamic" then return end
        m:SetVectorParameterValue(FName("Colour"), c)
    end
    later(30, paint); later(150, paint)
end)

NotifyOnNewObject("/Game/Player/Airstrike/AirstrikeExplosion.AirstrikeExplosion_C", function(o)
    local function paint()
        if not valid(o) then return end
        local c = extraColorOf(o.instigatorPlayerState)
        local psys = o.ParticleSystem
        if c and valid(psys) then psys:SetColorParameter(FName("Color"), c) end
    end
    later(10, paint); later(60, paint); later(200, paint)
end)

-- Match-end stats cards: the frame, the backdrop and every coloured label are tinted once with
-- the player state's own colour. Shift every saturated tint on the card to the player's hue
-- (white and grey parts stay as they are).
local function hueDiff(a, b)
    local d = math.abs(a - b) % 360
    return d > 180 and 360 - d or d
end

local function needsHue(c, hue)
    local h, s, v = rgb2hsv(c.R, c.G, c.B)
    if s < 0.2 then return false end -- white/grey (and our white/black, once applied)
    local x = spec(hue)
    if x.s and x.s < 0.2 then return true end
    return hueDiff(h, x.h) > 3 or (x.s ~= nil and s > x.s + 0.02) or (x.v ~= nil and v > x.v + 0.02)
end

local function recolorTree(x, hue, depth)
    if depth > 14 or not valid(x) then return end
    local cn = x:GetClass():GetFName():ToString()
    if cn == "TextBlock" then
        local c = x.ColorAndOpacity.SpecifiedColor
        if needsHue(c, hue) then x:SetColorAndOpacity({ SpecifiedColor = recolor(c, hue), ColorUseRule = 0 }) end
    elseif cn == "Image" then
        local c = x.ColorAndOpacity
        if needsHue(c, hue) then x:SetColorAndOpacity(recolor(c, hue)) end
        local t = x.Brush.TintColor.SpecifiedColor
        if needsHue(t, hue) then x:SetBrushTintColor({ SpecifiedColor = recolor(t, hue), ColorUseRule = 0 }) end
    elseif cn == "Border" then
        local c = x.BrushColor
        if needsHue(c, hue) then x:SetBrushColor(recolor(c, hue)) end
        local cc = x.ContentColorAndOpacity
        if needsHue(cc, hue) then x:SetContentColorAndOpacity(recolor(cc, hue)) end
    end
    local n = 0
    pcall(function() n = x:GetChildrenCount() end)
    for i = 0, n - 1 do recolorTree(x:GetChildAt(i), hue, depth + 1) end
    if n == 0 then
        pcall(function() local wt = x.WidgetTree; if valid(wt) then recolorTree(wt.RootWidget, hue, depth + 1) end end)
    end
end

local function colorStatsCard(card)
    local hue = hueForPs(card.Player)
    if hue == nil then return end
    local m = card.strokeMaterial
    if valid(m) then
        local key = FName("Color")
        local c = m:K2_GetVectorParameterValue(key)
        if needsHue(c, hue) then m:SetVectorParameterValue(key, recolor(c, hue)) end
    end
    recolorTree(card.WidgetTree.RootWidget, hue, 0)
end

statsColorizer = function(w)
    local ok, cc = pcall(function() return w.ColumnsContainer end)
    if not (ok and valid(cc)) then cc = w.WidgetTree.RootWidget:GetChildAt(1):GetChildAt(0):GetChildAt(0) end
    if not valid(cc) then return end
    for i = 0, cc:GetChildrenCount() - 1 do
        local card = cc:GetChildAt(i)
        if valid(card) and card:GetClass():GetFName():ToString() == "StatsPlayerColumnWidget_C" then
            pcall(colorStatsCard, card)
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
            -- The bars take the player state's colour (the character's own colour). Each bar's
            -- controller eases its bar, glow and name from LerpColor towards DesiredColor, and
            -- the game resets DesiredColor every frame: stop the easing and hold LerpColor at the
            -- player's unique colour.
            if next(psColor) ~= nil then
                w.scoreBars:ForEach(function(_, e)
                    local ctrl = e:get()
                    if not valid(ctrl) then return end
                    local ps = ctrl.PlayerState
                    local cs = valid(ps) and psColor[ps:GetAddress()] or nil
                    if not valid(cs) then return end
                    local want, cur = cs.ScoreBarColor, ctrl.LerpColor
                    if ctrl.ColorFlashEase ~= 0 then ctrl.ColorFlashEase = 0 end
                    if math.abs(cur.R - want.R) + math.abs(cur.G - want.G) + math.abs(cur.B - want.B) > 0.004 then
                        ctrl.LerpColor = { R = want.R, G = want.G, B = want.B, A = 1 }
                    end
                    local name = ctrl.Name
                    if valid(name) then
                        local nc = name.ColorAndOpacity
                        if math.abs(nc.R - want.R) + math.abs(nc.G - want.G) + math.abs(nc.B - want.B) > 0.004 then
                            name:SetColorAndOpacity({ R = want.R, G = want.G, B = want.B, A = nc.A })
                        end
                    end
                end)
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

-- ---------------------------------------------------------------- player input (menus)
-- Buttons are read straight from each player's controller (polled every 40 ms, so a press
-- is seen once even if the game uses the same button).
local keyStructs = {}
local function keyDown(pc, names)
    for _, n in ipairs(names) do
        local k = keyStructs[n]
        if not k then k = { KeyName = FName(n) }; keyStructs[n] = k end
        local ok, d = pcall(function() return pc:IsInputKeyDown(k) end)
        if ok and d then return true end
    end
    return false
end
local held = {}
local function pressed(pc, action, names)
    local id = tostring(pc:GetAddress()) .. action
    local d = keyDown(pc, names)
    local was = held[id]
    held[id] = d
    return d and not was
end
local K_PREV = { "Gamepad_LeftShoulder", "Q" }
local K_NEXT = { "Gamepad_RightShoulder", "E" }
local K_UP = { "Gamepad_DPad_Up", "Gamepad_LeftStick_Up", "Up", "W" }
local K_DOWN = { "Gamepad_DPad_Down", "Gamepad_LeftStick_Down", "Down", "S" }
local K_TEAMS = { "Gamepad_RightTriggerAxis", "Gamepad_RightTrigger", "T" }
local K_SHUFFLE = { "Gamepad_FaceButton_Left", "R" }

-- Colour picker on the character-select cards: step to the next colour no other card shows.
local function stepPick(col, dir)
    local id = controllerId(col.PlayerController)
    if id == nil then return false end
    local idx = col.ColumnIndex
    local taken = {}
    for i, c in pairs(shownColor) do if i ~= idx then taken[c] = true end end
    local start = 0
    for i, c in ipairs(CHOICES) do if c == shownColor[idx] then start = i end end
    if start == 0 then start = dir > 0 and #CHOICES or 1 end
    for k = 1, #CHOICES do
        local c = CHOICES[(start - 1 + dir * k) % #CHOICES + 1]
        if not taken[c] then
            picks[id] = c
            return true
        end
    end
    return false
end

-- A short hint after a screen's subtitle ("Local multiplayer  •  LB/RB: colour"), in Arabic when
-- the subtitle is Arabic. The game may set the subtitle again at any time, so it is re-checked.
local hintState = {} -- subtitle widget address -> text we left in it
local function setHint(summary, ar, en)
    if not valid(summary) then return end
    local lb = summary.WidgetTree.RootWidget:GetChildAt(0):GetChildAt(0):GetChildAt(0)
    if not valid(lb) then return end
    local key = summary:GetAddress()
    local t = lb:GetText():ToString()
    local st = hintState[key]
    if st and st.left == t and st.ar == ar then return end
    local base = (st and st.left == t) and st.base or t
    local hint = base:find("[\216-\219]") and ar or en
    lb:SetText(FText(base .. "   |   " .. hint))
    hintState[key] = { base = base, ar = ar, left = lb:GetText():ToString() }
end

local function pickerTick(cs)
    local w = cs.selectionWidget
    if not (valid(w) and w:IsVisible()) then return end
    pcall(setHint, w.gameTypeSummary, "LB/RB: تغيير اللون", "LB/RB: change colour")
    local changed = false
    cs.columnControllers:ForEach(function(_, e)
        local col = e:get()
        if not (valid(col) and valid(col.PlayerState) and valid(col.PlayerController)) then return end
        local pc = col.PlayerController
        if pressed(pc, "next", K_NEXT) then changed = stepPick(col, 1) or changed end
        if pressed(pc, "prev", K_PREV) then changed = stepPick(col, -1) or changed end
    end)
    if changed then colorCards(cs) end
end

-- ---------------------------------------------------------------- 4 teams (2v2v2v2)
-- The team-select screen has two rows (teams). RT (keyboard T) switches it to four rows:
-- every player moves between the 4 teams with up/down, X (keyboard R) shuffles. The engine
-- supports any number of teams; the match game mode is told to use 4.
local four = { on = false, team = {}, labels = {}, applied = false }
local TEAM_ROW = { -0.25, 0.25, 0.75, 1.25 } -- track position (0 = top row, 1 = bottom row)

local function teamColors4(gs)
    local all = {}
    pcall(function() gs.AllTeamColors:ForEach(function(_, e) all[#all + 1] = e:get() end) end)
    return all
end

local function teamName(cls)
    if not valid(statics.teamInfo) then statics.teamInfo = StaticFindObject("/Script/HyperJam.Default__TeamInfo") end
    local ok, t = pcall(function() return statics.teamInfo:GenerateTeamNameForColor(cls):ToString() end)
    return ok and t or ""
end

local function label(sc, k)
    local tb = four.labels[k]
    if valid(tb) then return tb end
    local cls = StaticFindObject("/Script/UMG.TextBlock")
    tb = StaticConstructObject(cls, sc.WidgetTree)
    if not valid(tb) then return nil end
    local slot = sc.SeparatorBounds2:AddChildToCanvas(tb)
    tb:SetFont(sc.TopTeamName.Font)
    slot:SetAutoSize(true)
    slot:SetAlignment({ X = 1, Y = 1 })
    slot:SetAnchors({ Minimum = { X = 1, Y = (k - 1) / 4 }, Maximum = { X = 1, Y = (k - 1) / 4 } })
    slot:SetOffsets({ Left = -15, Top = 4, Right = 100, Bottom = 30 })
    four.labels[k] = tb
    return tb
end

local function activeTracks(sc)
    local list = {}
    local tc = sc.TracksContainer
    for i = 0, tc:GetChildrenCount() - 1 do
        local t = tc:GetChildAt(i)
        if valid(t) and valid(t.PlayerState) and not t.isBot then list[#list + 1] = t end
    end
    return list
end

local function shuffleFour(tracks)
    local order = {}
    for i = 1, #tracks do order[i] = i end
    for i = #order, 2, -1 do local j = math.random(i); order[i], order[j] = order[j], order[i] end
    for k, i in ipairs(order) do
        four.team[tracks[i].PlayerState:GetAddress()] = (k - 1) % 4
    end
end

local function setBandsVisible(sc, vis)
    local v = vis and 4 or 1 -- SelfHitTestInvisible / Collapsed
    for _, n in ipairs({ "TopTeamBg", "BottomTeamBg", "TopTeamEmptyWarning", "BottomTeamEmptyWarning" }) do
        pcall(function() sc[n]:SetVisibility(v) end)
    end
    pcall(function() sc.TopTeamNameButton:SetVisibility(vis and 0 or 1) end)
    pcall(function() sc.BottomTeamNameButton:SetVisibility(vis and 0 or 1) end)
end

local function leaveFour(sc, gs)
    four.applied = false
    for _, tb in pairs(four.labels) do if valid(tb) then tb:SetVisibility(1) end end
    if valid(sc) then
        setBandsVisible(sc, true)
        for _, t in ipairs(activeTracks(sc)) do
            local ps = t.PlayerState
            if ps.TeamIndex > 1 then ps.TeamIndex = ps.TeamIndex % 2 end
            t.topColor, t.bottomColor = sc.topTeamColor, sc.bottomTeamColor
            t.TeamSelectCard:SetRenderScale({ X = 1, Y = 1 })
            pcall(function() t:SetPosition(ps.TeamIndex == 0, true) end)
        end
        pcall(function() sc:RenderTeamNames() end)
    end
    if valid(gs) then pcall(function() gs:ResetTeamColorsToDefault() end) end
end

local function fourTick(sc)
    local gs = gameState
    if not (valid(gs) and gs:GetClass():GetFName():ToString() == "BP_MenuGameState_C") then return end
    if four.scene ~= sc:GetAddress() then four.scene = sc:GetAddress(); four.labels = {}; four.applied = false end
    local tracks = activeTracks(sc)
    local toggle, shuffle = false, false
    local moves = {}
    for i, t in ipairs(tracks) do
        local pc = t.PlayerController
        if valid(pc) then
            if pressed(pc, "teams", K_TEAMS) then toggle = true end
            if pressed(pc, "shuffle", K_SHUFFLE) then shuffle = true end
            if pressed(pc, "up", K_UP) then moves[i] = -1 elseif pressed(pc, "down", K_DOWN) then moves[i] = 1 end
        end
    end
    if toggle then
        four.on = not four.on
        if four.on then
            four.team = {}
            for k, t in ipairs(tracks) do four.team[t.PlayerState:GetAddress()] = math.floor((k - 1) * 4 / #tracks) end
        end
        log(four.on and "4 teams on" or "4 teams off")
    end
    pcall(setHint, sc.gameTypeSummary, four.on and "RT: فريقان" or "RT: 4 فرق",
        four.on and "RT: 2 teams" or "RT: 4 teams")
    if not four.on then
        if four.applied then leaveFour(sc, gs) end
        return
    end
    local colors = teamColors4(gs)
    if #colors < 4 then return end
    if gs.CurrentTeamColors:GetArrayNum() ~= 4 then gs:SetTeamColors(colors) end
    if shuffle then shuffleFour(tracks) end
    setBandsVisible(sc, false)
    for i, t in ipairs(tracks) do
        local ps = t.PlayerState
        local a = ps:GetAddress()
        local team = four.team[a]
        if team == nil then team = (ps.TeamIndex <= 3) and ps.TeamIndex or 0 end
        if moves[i] then team = math.max(0, math.min(3, team + moves[i])) end
        four.team[a] = team
        if ps.TeamIndex ~= team then ps.TeamIndex = team end
        local y = TEAM_ROW[team + 1]
        if t.desiredPositionY ~= y then t.desiredPositionY = y end
        t.isTop = team == 0
        local c = colors[team + 1]
        if not (valid(t.topColor) and t.topColor:GetAddress() == c:GetAddress()) then t.topColor = c end
        if not (valid(t.bottomColor) and t.bottomColor:GetAddress() == c:GetAddress()) then t.bottomColor = c end
        local rs = t.TeamSelectCard.RenderTransform.Scale
        if math.abs(rs.X - 0.8) > 0.01 then t.TeamSelectCard:SetRenderScale({ X = 0.8, Y = 0.8 }) end
    end
    for k = 1, 4 do
        local tb = label(sc, k)
        if valid(tb) then
            local name = teamName(colors[k])
            if tb:GetText():ToString() ~= name then
                tb:SetText(FText(name))
                local m = colors[k]:GetCDO().LightTextColor
                tb:SetColorAndOpacity({ SpecifiedColor = { R = m.R, G = m.G, B = m.B, A = 1 }, ColorUseRule = 0 })
            end
            if tb:GetVisibility() ~= 4 then tb:SetVisibility(4) end
        end
    end
    four.applied = true
end

local function visibleTeamScene()
    for i = #teamScenes, 1, -1 do
        local w = teamScenes[i]
        if valid(w) and w:IsVisible() then return w end
    end
    return nil
end

-- Match: a team game started from the 4-team screen gets 4 teams (set before the mode starts).
local corners = nil
NotifyOnNewObject("/Script/HyperJam.MatchGameMode", function(gm)
    fourMatch = false
    toPlace = {}
    corners = nil
    if not four.on then return end
    pcall(function()
        if gm.bIsTeamGame ~= 0 and gm.bIsTeamGame ~= false then
            gm.NumTeams = 4
            fourMatch = true
            log("match started with 4 teams")
        end
    end)
end)

-- The arenas only have spawn points for 2 teams (left and right). In a 4-team match every team
-- starts in its own corner instead: the free-for-all spawn points, one per corner.
local function cornerSpots()
    if corners then return corners end
    local pts = {}
    for _, s in ipairs(FindAllOf("PlayerStart") or {}) do
        if valid(s) and s:GetClass():GetFName():ToString() == "PlayerStart" then
            local l = s:K2_GetActorLocation()
            pts[#pts + 1] = { X = l.X, Y = l.Y, Z = l.Z }
        end
    end
    if #pts < 4 then return nil end
    local function best(fx, fy)
        local b, bv
        for _, p in ipairs(pts) do
            local v = p.X * fx + p.Y * fy
            if not bv or v > bv then b, bv = p, v end
        end
        return b
    end
    -- teams 1 and 2 keep their side (left / right), teams 3 and 4 take the other two corners
    corners = { best(-1, -1), best(1, 1), best(1, -1), best(-1, 1) }
    return corners
end

local placedCount, lastPlaced = {}, 0
local function placeFourTeams()
    if #toPlace == 0 then return end
    local spots = cornerSpots()
    if not spots then toPlace = {} return end
    if os.clock() - lastPlaced > 3 then placedCount = {} end
    for i = #toPlace, 1, -1 do
        local e = toPlace[i]
        local ch = e.ch
        e.tries = e.tries + 1
        local ps = valid(ch) and ch.PlayerState or nil
        if not valid(ch) or e.tries > 75 then
            table.remove(toPlace, i)
        elseif valid(ps) then
            local t = ps.TeamIndex
            local p = spots[t + 1]
            if p then
                local k = placedCount[t] or 0
                placedCount[t] = k + 1
                -- teammates line up from the corner towards the middle
                local len = math.sqrt(p.X * p.X + p.Y * p.Y)
                local dx, dy = 0, 0
                if len > 1 then dx, dy = -p.X / len, -p.Y / len end
                ch:K2_SetActorLocation({ X = p.X + dx * k * 110, Y = p.Y + dy * k * 110, Z = p.Z }, false, {}, true)
                ch:K2_SetActorRotation({ Pitch = 0, Yaw = math.deg(math.atan(dy, dx)), Roll = 0 }, true)
                lastPlaced = os.clock()
            end
            table.remove(toPlace, i)
        end
    end
end

-- the small score bar at the bottom only has room for 2 teams: hidden in 4-team matches (the
-- round scoreboard shows all 4)
-- round scoreboard: with 4 teams each team block (name + 2 players) is taller than the space
-- the board gives it, so the blocks are shrunk to fit
local teamColumns = {}
NotifyOnNewObject("/Game/Core/Scoreboard/ScoreboardColumns/Teams/ScoreboardTeamColumnWidget.ScoreboardTeamColumnWidget_C",
    function(o) teamColumns[#teamColumns + 1] = o end)
local function fitTeamColumns()
    local live = {}
    for i = #teamColumns, 1, -1 do
        local w = teamColumns[i]
        if not valid(w) then table.remove(teamColumns, i) elseif w:IsVisible() then live[#live + 1] = w end
    end
    if #live <= 2 then return end
    for _, w in ipairs(live) do
        if math.abs(w.RenderTransform.Scale.Y - 0.8) > 0.001 then
            w:SetRenderTransformPivot({ X = 0, Y = 0 })
            w:SetRenderScale({ X = 0.8, Y = 0.8 })
        end
    end
end

local miniScores = {}
NotifyOnNewObject("/Game/Core/Modes/Elimination/UI/MiniTeamScores.MiniTeamScores_C", function(o) miniScores[#miniScores + 1] = o end)
local function hideMiniScores()
    for i = #miniScores, 1, -1 do
        local w = miniScores[i]
        if not valid(w) then table.remove(miniScores, i)
        elseif w:GetVisibility() ~= 1 then w:SetVisibility(1) end
    end
end

local fastCount = 0
local function fastTick()
    if valid(selection) then
        local ok, err = pcall(pickerTick, selection)
        if not ok and not reportedCards then reportedCards = true log("colour picker error: " .. tostring(err)) end
    end
    local sc = visibleTeamScene()
    if sc then
        local ok, err = pcall(fourTick, sc)
        if not ok and not reported then reported = true log("4 teams error: " .. tostring(err)) end
    end
    if fourMatch then
        local ok, err = pcall(placeFourTeams)
        if not ok and not reported then reported = true log("4 teams spawn error: " .. tostring(err)) end
        if #miniScores > 0 then pcall(hideMiniScores) end
    end
    if #teamColumns > 0 and fastCount % 5 == 0 then pcall(fitTeamColumns) end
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

LoopAsync(40, function()
    ExecuteInGameThread(function()
        fastTick()
        fastCount = fastCount + 1
        if fastCount % 5 ~= 0 then return end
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
        if #ffaColumns > 0 and next(psColor) ~= nil then
            local ok, err = pcall(colorScoreboard)
            if not ok and not reportedCards then reportedCards = true log("scoreboard colour error: " .. tostring(err)) end
        end
        if #perkScreens > 0 then
            local ok, err = pcall(colorPerkTitles)
            if not ok and not reportedCards then reportedCards = true log("perk title colour error: " .. tostring(err)) end
        end
        if #reticles > 0 and next(psColor) ~= nil then
            local ok, err = pcall(colorReticles)
            if not ok and not reportedCards then reportedCards = true log("airstrike colour error: " .. tostring(err)) end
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
        -- the cards are taller than the column spacing allows for 8: shrink them a bit more so
        -- there is a gap between neighbours
        if valid(w) then pcall(layoutRow, w.ColumnsContainer, 0.1805, CARD_ROW_WIDTH, CARD_FILL) end
        if colorTick % 2 == 0 then
            local ok, err = pcall(colorCards, cs)
            if not ok and not reportedCards then reportedCards = true log("card colour error: " .. tostring(err)) end
        end
    end)
    return false
end)

log("loaded (max players " .. MAX .. ")")
