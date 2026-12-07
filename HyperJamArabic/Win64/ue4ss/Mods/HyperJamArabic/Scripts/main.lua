-- HyperJamArabic: text fixes for the Arabic translation of Hyper Jam (UE4SS Lua part).
-- The translation itself is HyperJam-WindowsNoEditor_AR_P.pak, built by build_arabic.ps1 from your own game.

local function log(msg) print("[HyperJamArabic] " .. msg .. "\n") end

-- Only active while the Arabic pak is installed.
local arabicPak = false
do
    local f = io.open("../../Content/Paks/HyperJam-WindowsNoEditor_AR_P.pak", "rb")
    if f then f:close(); arabicPak = true end
end
if arabicPak then
    local fixed = 0
    -- Some labels force "kerning only" shaping, which shows Arabic letters unjoined: force full shaping.
    local function fixText(tb)
        pcall(function()
            local o = tb.ShapedTextOptions
            if not o.bOverride_TextShapingMethod or o.TextShapingMethod ~= 2 then
                o.bOverride_TextShapingMethod = true
                o.TextShapingMethod = 2 -- ETextShapingMethod::FullShaping
                fixed = fixed + 1
            end
        end)
        pcall(function()
            local font = tb.Font
            if font.LetterSpacing ~= 0 then font.LetterSpacing = 0 end
        end)
    end
    NotifyOnNewObject("/Script/UMG.TextLayoutWidget", fixText)
    -- Widgets that pick a font at runtime: keep the font but drop its letter spacing
    -- (non-zero spacing makes the engine skip Arabic shaping).
    local hooked = pcall(function()
        RegisterHook("/Script/UMG.TextBlock:SetFont", function(self, fontInfo)
            pcall(function()
                local f = fontInfo:get()
                if f.LetterSpacing ~= 0 then f.LetterSpacing = 0; fixed = fixed + 1 end
            end)
        end)
    end)
    log("SetFont hook " .. (hooked and "ok" or "failed"))
    -- Menus space out letters for style ("O N" -> "ت ش غ ي ل"), which breaks Arabic joining.
    -- Undo it for Arabic strings: keep every other character (3-space word gaps become one space).
    local function despace(s)
        local ar = false -- only Arabic strings (U+0600-U+06FF)
        for _, c in utf8.codes(s) do if c >= 1536 and c <= 1791 then ar = true; break end end
        if not ar then return nil end
        local cps = {}
        for _, c in utf8.codes(s) do cps[#cps + 1] = c end
        if #cps < 3 or #cps % 2 == 0 then return nil end
        for i = 2, #cps, 2 do if cps[i] ~= 32 then return nil end end
        local out = {}
        for i = 1, #cps, 2 do out[#out + 1] = utf8.char(cps[i]) end
        return table.concat(out)
    end
    local despaced = 0
    pcall(function()
        RegisterHook("/Script/UMG.TextBlock:SetText", function(self, text)
            pcall(function()
                local d = despace(text:get():ToString())
                if d then text:set(FText(d)); despaced = despaced + 1 end
            end)
        end)
    end)
    LoopAsync(10000, function()
        if despaced > 0 then log("joined " .. despaced .. " spaced-out labels"); despaced = 0 end
        return false
    end)
    LoopAsync(5000, function()
        if fixed > 0 then log("shaping fixed on " .. fixed .. " text widgets"); fixed = 0 end
        return false
    end)
    log("Arabic pak found")
end
if not arabicPak then log("Arabic pak not found - run install.bat of HyperJamArabic") end
