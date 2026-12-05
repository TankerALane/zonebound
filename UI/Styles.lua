-- UI/Styles.lua
-- PURE: no WoW API at load. The three looks and their color roles.
--   Native    - WoW fonts and textures, gold zone headers, brand accent for highlights (default)
--   Plain     - Tanksign / Fellowship Ledger flat look: dark fills, 1px borders
--   Parchment - parchment background, dark ink text

local _, ns = ...

local S = {}
ns.Styles = S

S.THEMES = { "native", "plain", "parchment" }
S.THEME_NAMES = { native = "Native", plain = "Plain", parchment = "Parchment" }
S.ACCENTS = { "teal", "ember", "gold", "cream" }
S.ACCENT_NAMES = { teal = "Teal", ember = "Ember", gold = "Gold", cream = "Cream" }

S.PALETTES = {
    native = {
        bg = { 0, 0, 0, 0 }, windowBg = { 0.04, 0.04, 0.05, 0.92 }, border = { 0.35, 0.3, 0.2, 1 },
        text = { 1, 1, 1, 1 }, muted = { 0.75, 0.75, 0.75, 1 }, heading = { 1, 0.82, 0, 1 },
        section = { 1, 0.82, 0, 1 }, rowHover = { 1, 1, 1, 0.08 }, ready = { 0.25, 1, 0.35, 1 },
        objective = { 0.85, 0.85, 0.85, 1 }, done = { 0.5, 0.85, 0.5, 1 }, buttonBg = { 0.2, 0.2, 0.22, 0.9 },
        windowTexture = "Interface\\FrameGeneral\\UI-Background-Rock",
    },
    plain = {
        bg = { 0.05, 0.05, 0.06, 0.55 }, windowBg = { 0.05, 0.05, 0.06, 0.95 }, border = { 0.45, 0.45, 0.5, 1 },
        text = { 0.95, 0.95, 0.95, 1 }, muted = { 0.7, 0.7, 0.72, 1 }, heading = { 1, 0.82, 0, 1 },
        section = { 1, 0.82, 0, 1 }, rowHover = { 1, 1, 1, 0.06 }, ready = { 0.4, 0.85, 0.5, 1 },
        objective = { 0.82, 0.82, 0.84, 1 }, done = { 0.4, 0.85, 0.5, 1 }, buttonBg = { 0.25, 0.25, 0.28, 0.9 },
    },
    parchment = {
        bg = { 0.93, 0.87, 0.73, 0.85 }, windowBg = { 0.93, 0.87, 0.73, 1 }, border = { 0.45, 0.32, 0.18, 1 },
        text = { 0.18, 0.11, 0.04, 1 }, muted = { 0.35, 0.27, 0.18, 1 }, heading = { 0.45, 0.2, 0.02, 1 },
        section = { 0.45, 0.2, 0.02, 1 }, rowHover = { 0.4, 0.25, 0.1, 0.12 }, ready = { 0.1, 0.45, 0.1, 1 },
        objective = { 0.25, 0.18, 0.1, 1 }, done = { 0.15, 0.45, 0.15, 1 }, buttonBg = { 0.6, 0.48, 0.3, 0.9 },
        texture = "Interface\\QuestFrame\\QuestBG", windowTexture = "Interface\\QuestFrame\\QuestBG",
        shadow = false,
    },
}

function S.Theme(style)
    local name = style and style.theme
    return S.PALETTES[name] and name or "native"
end

function S.Palette(style)
    return S.PALETTES[S.Theme(style)]
end

function S.Color(style, role)
    local p = S.Palette(style)
    return p[role] or p.text
end

function S.Accent(style)
    local a = ns.ACCENTS and ns.ACCENTS[style and style.accent or "teal"]
    return a or { 0.298, 0.827, 0.714 }
end

function S.Hex(c)
    local function byte(v) return math.floor(math.max(0, math.min(1, v or 0)) * 255 + 0.5) end
    return string.format("|cff%02x%02x%02x", byte(c[1]), byte(c[2]), byte(c[3]))
end

function S.Wrap(c, text)
    return S.Hex(c) .. tostring(text) .. "|r"
end

-- Usage color for the x/40 counter.
S.USAGE_COLORS = { ok = { 0.8, 0.8, 0.8 }, warn = { 1, 0.6, 0.1 }, full = { 1, 0.2, 0.2 } }
