-- Games stay fullscreen.
--
-- Games open fullscreen (the gaming rules in windowrules.lua). But when
-- another window on the same workspace takes focus (Steam raising itself, a
-- notification click, alt-tab), Hyprland drops the fullscreen window to a
-- tile (misc.on_focus_under_fullscreen = 2, the default). Games handle being
-- squeezed into a tile badly: wrong size, mouse in the wrong place. So a game
-- that lost fullscreen that way gets it back as soon as it is focused again.
--
-- Turning fullscreen off yourself (SUPER + F, or the game's own windowed
-- setting) happens while the game keeps focus, so that is left as you set it.

local function isGame(w)
    if not w then return false end
    if w.content_type == "game" then return true end
    local class = w.class or ""
    return class:find("^steam_app") ~= nil or class == "gamescope"
end

local lastState = {} -- window address -> { internal, client }: its last fullscreen state
local pending = {}   -- window address -> { internal, client }: just left fullscreen
local restore = {}   -- window address -> { internal, client }: give back when focused
local expiry = {}    -- window address -> timer clearing pending (kept so it isn't collected)

hl.on("window.fullscreen", function(w)
    if not isGame(w) then return end
    local addr = w.address
    if (w.fullscreen or 0) ~= 0 then
        lastState[addr] = { w.fullscreen, w.fullscreen_client or 0 }
        pending[addr], restore[addr] = nil, nil
        return
    end
    if not lastState[addr] then return end
    -- When focus is stolen, Hyprland ends fullscreen first and moves focus
    -- straight after, in the same step: window.active below sees `pending`
    -- and keeps it for later. If focus doesn't move, you turned fullscreen
    -- off: forget it shortly after.
    pending[addr] = lastState[addr]
    expiry[addr] = hl.timer(function()
        pending[addr], expiry[addr] = nil, nil
    end, { timeout = 250, type = "oneshot" })
end)

hl.on("window.active", function(w)
    if not w then return end
    for addr, state in pairs(pending) do
        if addr ~= w.address then -- another window took focus from the game
            restore[addr], pending[addr] = state, nil
        end
    end
    local state = restore[w.address]
    if not state then return end
    restore[w.address] = nil
    hl.dispatch(hl.dsp.window.fullscreen_state({
        internal = state[1], client = state[2], action = "set", window = w,
    }))
end)

hl.on("window.close", function(w)
    if not w then return end
    local addr = w.address
    lastState[addr], pending[addr], restore[addr], expiry[addr] = nil, nil, nil, nil
end)
