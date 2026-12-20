
local mainMod = "SUPER"
local noctCall = "noctalia msg "
local launchPrefix = "uwsm app -- " -- if you are not using UWSM, make this empty (e.g. "")

-- AZERTY fix: the number-row keys emit symbols (& é " ' ...) without Shift, so
-- binding to the digit characters fails. Bind by physical keycode instead.
-- Digit d -> evdev keycode: 1..9 => 10..18, 0 => 19
local function digitCode(d)
    return "code:" .. (d == 0 and 19 or (9 + d))
end

-- Apps that keep running in the background when closed with SUPER + Q,
-- the way Discord does (lower-case window class). Their window is moved to a
-- hidden special workspace instead of being closed; the app shortcut below
-- brings it back.
local hideOnClose = { spotify = true }
local hiddenWorkspace = "special:background"

-- Workspaces 1..NUM_WORKSPACE_KEYS get number-key shortcuts (max 9).
NUM_WORKSPACE_KEYS = 9

-- The most recently focused window whose class matches (case-insensitive).
-- "obsidian" also matches "md.obsidian.Obsidian" (the last part of the class).
local function findWindow(class)
    class = class:lower()
    local function matches(c)
        c = (c or ""):lower()
        return c == class or c:match("[^.]*$") == class
    end
    local best
    for _, w in ipairs(hl.get_windows()) do
        if matches(w.class) or matches(w.initial_class) then
            if not best or w.focus_history_id < best.focus_history_id then best = w end
        end
    end
    return best
end

-- The app that belongs to each workspace. SUPER + number starts it there;
-- opened any other way (launcher, terminal), it opens where you are.
local workspaceApps = {
    [1] = { class = "firefox",              command = BROWSER },
    [2] = { class = "spotify",              command = "spotify-launcher" },
    [3] = { class = "com.anthropic.Claude", command = "claude-desktop" },
    [4] = { class = "obsidian",             command = "obsidian" },
    [5] = { class = "dev.zed.Zed",          command = "zeditor" },
    [6] = { class = "discord",              command = "discord" },
}

-- A new workspace: the lowest number not in use. (Hyprland's "emptym" can
-- pick 1, 2 or 3, which always exist even when empty.)
local function freshWorkspace()
    local used = {}
    for _, w in ipairs(hl.get_workspaces()) do
        if w.id then used[w.id] = true end
    end
    local n = 1
    while used[n] do n = n + 1 end
    return tostring(n)
end

-- SUPER + number: go to that workspace. If the workspace has an app (above)
-- that isn't running, start it there; if the app is hidden (background or
-- scratchpad), bring it back onto that workspace. An app you have moved to
-- another workspace stays where you put it.
local function goToWorkspace(i)
    return function()
        hl.dispatch(hl.dsp.focus({ workspace = i }))
        local app = workspaceApps[i]
        if not app then return end
        local w = findWindow(app.class)
        if not w then
            hl.exec_cmd(launchPrefix .. app.command)
        elseif w.workspace and w.workspace.special then
            local target = "address:" .. w.address
            hl.dispatch(hl.dsp.window.move({ workspace = tostring(i), window = target }))
            hl.dispatch(hl.dsp.focus({ window = target }))
        end
    end
end

-- SUPER + SHIFT + S: send the window to the scratchpad, or, if it is already
-- in a hidden workspace (scratchpad or background), bring it back out.
-- Drop-down terminal on the Copilot key: open it the first time, then show /
-- hide its special workspace (it slides down from the top, under the bar).
local function toggleDropdown()
    if not findWindow("rice-dropdown") then
        hl.exec_cmd("kitty --class rice-dropdown")
    else
        hl.dispatch(hl.dsp.workspace.toggle_special("dropdown"))
    end
end

local function toggleScratchpad()
    local w = hl.get_active_window()
    if not w then return end
    local target = "address:" .. w.address
    if w.workspace and w.workspace.special then
        hl.dispatch(hl.dsp.window.move({ workspace = hl.get_active_workspace().name, window = target }))
        -- Close the hidden workspace if it is still showing other windows.
        local shown = hl.get_active_special_workspace()
        if shown then hl.dispatch(hl.dsp.workspace.toggle_special((shown.name:gsub("^special:", "")))) end
        hl.dispatch(hl.dsp.focus({ window = target }))
    else
        hl.dispatch(hl.dsp.window.move({ workspace = "special:special", follow = false, window = target }))
    end
end

-- SUPER + Q: hide the apps listed in hideOnClose, close everything else.
local function closeOrHide()
    local w = hl.get_active_window()
    if w and hideOnClose[(w.class or ""):lower()] then
        hl.dispatch(hl.dsp.window.move({ workspace = hiddenWorkspace, follow = false, window = "address:" .. w.address }))
    else
        hl.dispatch(hl.dsp.window.close())
    end
end

---------------------------
---- WINDOW MANAGEMENT ----
---------------------------

-- Window manipulation
hl.bind(mainMod .. " + Escape",      hl.dsp.exec_cmd("hyprctl kill"))
hl.bind(mainMod .. " + Q",           closeOrHide)
hl.bind(mainMod .. " + ALT + Space", hl.dsp.window.float({ action = "toggle" }))
hl.bind(mainMod .. " + D",           hl.dsp.window.fullscreen({ mode = 1 }))
hl.bind(mainMod .. " + F",           hl.dsp.window.fullscreen())
hl.bind(mainMod .. " + J",           hl.dsp.layout("togglesplit"))

-- Change focus
hl.bind(mainMod .. " + Left",  hl.dsp.focus({ direction = "left" }))
hl.bind(mainMod .. " + Right", hl.dsp.focus({ direction = "right" }))
hl.bind(mainMod .. " + Up",    hl.dsp.focus({ direction = "up" }))
hl.bind(mainMod .. " + Down",  hl.dsp.focus({ direction = "down" }))
-- Shortcuts window (~/.config/quickshell/rice/Shortcuts.qml)
hl.bind(mainMod .. " + H",     hl.dsp.exec_cmd("qs -c rice ipc call shortcuts toggle"))
hl.bind(mainMod .. " + M",     hl.dsp.exec_cmd("qs -c rice ipc call windowmenu toggle"))
-- Copilot key: drop-down terminal. It sends SUPER + SHIFT + key code 201
-- (F23 on paper, but this layout gives that key no name), so bind the code.
hl.bind("SUPER + SHIFT + code:201", toggleDropdown)
-- ALT + Tab: noctalia's window switcher (was on SUPER + Tab)
hl.bind("ALT + Tab",           hl.dsp.exec_cmd(noctCall .. "window-switcher"))

-- Move the active window within its workspace
hl.bind(mainMod .. " + SHIFT + Up",    hl.dsp.window.move({ direction = "u" }))
hl.bind(mainMod .. " + SHIFT + Right", hl.dsp.window.move({ direction = "r" }))
hl.bind(mainMod .. " + SHIFT + Left",  hl.dsp.window.move({ direction = "l" }))
hl.bind(mainMod .. " + SHIFT + Down",  hl.dsp.window.move({ direction = "d" }))

-- Move & Resize with mouse
hl.bind(mainMod .. " + mouse:272", hl.dsp.window.drag())
hl.bind(mainMod .. " + mouse:273", hl.dsp.window.resize())
-- ALT + right-click any window: the rice's window menu at the cursor (move to a workspace, float, close...)
hl.bind("ALT + mouse:273", hl.dsp.exec_cmd("qs -c rice ipc call windowmenu openAtCursor"))

-- Zoom
local function zoomfunction(value)
    local zoomvalue = hl.get_config("cursor:zoom_factor")
    if (zoomvalue + value) > 3.0 then
        hl.config({ cursor = { zoom_factor = 3.0 } })
    elseif (zoomvalue + value) < 1.0 then
        hl.config({ cursor = { zoom_factor = 1.0 } })
    else
        hl.config({ cursor = { zoom_factor = zoomvalue + value } })
    end
end
hl.bind(mainMod .. " + Minus", function() zoomfunction(-0.3) end, { repeating = true})
hl.bind(mainMod .. " + Plus", function() zoomfunction(0.3) end, { repeating = true })

--# Zoom with keypad
hl.bind(mainMod .. " + code:82", function() zoomfunction(-0.3) end, { repeating = true })
hl.bind(mainMod .. " + code:86", function() zoomfunction(0.3) end, { repeating = true })


------------------
---- LAUNCHER ----
------------------

hl.bind(mainMod .. " + T",     hl.dsp.exec_cmd(launchPrefix .. TERMINAL))
hl.bind(mainMod .. " + E",          hl.dsp.exec_cmd(launchPrefix .. FILE_MANAGER))
hl.bind(mainMod .. " + N",          hl.dsp.exec_cmd(launchPrefix .. EDITOR))
hl.bind(mainMod .. " + C",          hl.dsp.exec_cmd(launchPrefix .. CALCULATOR))
hl.bind("XF86Calculator",           hl.dsp.exec_cmd(launchPrefix .. CALCULATOR))
-- (SUPER + 1-6 start firefox, spotify, claude, obsidian, zed, discord on their
-- workspaces if not running: see workspaceApps at the top and WORKSPACES & MONITORS below)
hl.bind("CONTROL + SHIFT + Escape", hl.dsp.exec_cmd(launchPrefix .. TERMINAL .. " -e btop"))
hl.bind(mainMod .. " + Z",          hl.dsp.exec_cmd(noctCall .. "settings-toggle"))
hl.bind(mainMod .. " + X",          hl.dsp.exec_cmd(noctCall .. "panel-toggle control-center"))
-- Launcher: the rice's minimal launcher (~/.config/quickshell/rice/Launcher.qml)
hl.bind(mainMod .. " + Space",      hl.dsp.exec_cmd("qs -c rice ipc call launcher toggle"))
hl.bind(mainMod .. " + period",     hl.dsp.exec_cmd(noctCall .. "panel-toggle launcher /emo"))
-- Lock: the rice lock screen (same look as the login screen), ~/.config/rice-greeter/lock.qml
hl.bind(mainMod .. " + L",          hl.dsp.exec_cmd("~/.config/rice-greeter/lock.sh"))
hl.bind(mainMod .. " + ALT + C",    hl.dsp.exec_cmd(noctCall .. "panel-toggle session"))

---------------------------
---- HARDWARE CONTROLS ----
---------------------------

-- Audio
hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd(noctCall .. "volume-up"),   { locked = true, repeating = true })
hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd(noctCall .. "volume-down"), { locked = true, repeating = true })
hl.bind("XF86AudioMute",        hl.dsp.exec_cmd(noctCall .. "volume-mute"), { locked = true })
hl.bind("XF86AudioMicMute",     hl.dsp.exec_cmd(noctCall .. "mic-mute"),    { locked = true })

-- Media
hl.bind("XF86AudioPlay",  hl.dsp.exec_cmd(noctCall .. "media toggle"),   { locked = true })
hl.bind("XF86AudioPause", hl.dsp.exec_cmd(noctCall .. "media toggle"),   { locked = true })
hl.bind("XF86AudioNext",  hl.dsp.exec_cmd(noctCall .. "media next"),     { locked = true })
hl.bind("XF86AudioPrev",  hl.dsp.exec_cmd(noctCall .. "media previous"), { locked = true })

-- Brightness
hl.bind("XF86MonBrightnessUp",   hl.dsp.exec_cmd(noctCall .. "brightness-up"),   { locked = true, repeating = true })
hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd(noctCall .. "brightness-down"), { locked = true, repeating = true })

-------------------
---- UTILITIES ----
-------------------

-- Screen Capture
hl.bind(mainMod .. " + P",     hl.dsp.exec_cmd("qs -c rice ipc call display toggle"))
hl.bind(mainMod .. " + SHIFT + P", hl.dsp.exec_cmd("hyprpicker -a -n"))
-- Print: a region, saved to ~/Pictures/Screenshots, copied, then opened in swappy
hl.bind("Print", hl.dsp.exec_cmd("~/.config/rice/bin/rice-screenshot"))
hl.bind(mainMod .. " + Print", hl.dsp.exec_cmd(noctCall .. "screenshot-fullscreen"))
-- Theming and Wallpaper
hl.bind(mainMod .. " + SHIFT + W", hl.dsp.exec_cmd(noctCall .. "panel-toggle wallpaper"))
-- Wallhaven picker (~/.config/quickshell/wallhaven): search, download, recolor
hl.bind(mainMod .. " + W",         hl.dsp.exec_cmd("~/.config/quickshell/wallhaven/toggle.sh"))

-- Clipboard
hl.bind(mainMod .. " + V", hl.dsp.exec_cmd(noctCall .. "panel-toggle clipboard"))

-- Notifications
hl.bind(mainMod .. " + A", hl.dsp.exec_cmd(noctCall .. "panel-toggle control-center notifications"))
-- Do Not Disturb / stay awake (the bar shows "dnd" / "awake" while on)
hl.bind(mainMod .. " + SHIFT + D", hl.dsp.exec_cmd("qs -c rice ipc call status toggleDnd"))
hl.bind(mainMod .. " + SHIFT + A", hl.dsp.exec_cmd("qs -c rice ipc call status toggleAwake"))

-------------------------------
---- WORKSPACES & MONITORS ----
-------------------------------

-- Cheat sheet for everything below: ~/.config/hypr/WORKSPACES.md

-- Numbers: SUPER = go there, + SHIFT = take the window with you,
-- + CONTROL = send the window and stay where you are
for i = 1, NUM_WORKSPACE_KEYS do
    hl.bind(mainMod .. " + " .. digitCode(i),             goToWorkspace(i))
    hl.bind(mainMod .. " + SHIFT + " .. digitCode(i),     hl.dsp.window.move({ workspace = tostring(i) }))
    hl.bind(mainMod .. " + CONTROL + " .. digitCode(i),   hl.dsp.window.move({ workspace = tostring(i), follow = false }))
end

-- Previous / next workspace, back to the last one, and a new empty one
hl.bind(mainMod .. " + CONTROL + Right",       hl.dsp.focus({ workspace = "m+1" }))
hl.bind(mainMod .. " + CONTROL + Left",        hl.dsp.focus({ workspace = "m-1" }))
hl.bind(mainMod .. " + CONTROL + Up",          hl.dsp.focus({ workspace = "previous" }))
hl.bind(mainMod .. " + CONTROL + Down",        function() hl.dispatch(hl.dsp.focus({ workspace = freshWorkspace() })) end)
-- The same with the window: take it to the previous / next / a new workspace
hl.bind(mainMod .. " + CONTROL + SHIFT + Right", hl.dsp.window.move({ workspace = "m+1" }))
hl.bind(mainMod .. " + CONTROL + SHIFT + Left",  hl.dsp.window.move({ workspace = "m-1" }))
hl.bind(mainMod .. " + CONTROL + SHIFT + Down",  function() hl.dispatch(hl.dsp.window.move({ workspace = freshWorkspace() })) end)

-- Mouse wheel: scroll down = next workspace, up = previous.
-- SUPER + wheel goes there; SUPER + SHIFT + wheel takes the window with you.
hl.bind(mainMod .. " + mouse_down",         hl.dsp.focus({ workspace = "m+1" }))
hl.bind(mainMod .. " + mouse_up",           hl.dsp.focus({ workspace = "m-1" }))
hl.bind(mainMod .. " + SHIFT + mouse_down", hl.dsp.window.move({ workspace = "m+1" }))
hl.bind(mainMod .. " + SHIFT + mouse_up",   hl.dsp.window.move({ workspace = "m-1" }))

-- Overview: every workspace at once (~/.config/quickshell/rice/Overview.qml).
-- Drag windows between workspaces, click one to go there.
hl.bind(mainMod .. " + Tab", hl.dsp.exec_cmd("qs -c rice ipc call overview toggle"))

-- Hidden workspaces
-- Scratchpad: a hidden workspace you can pop open over any workspace
hl.bind(mainMod .. " + S",         hl.dsp.workspace.toggle_special())
hl.bind(mainMod .. " + SHIFT + S", toggleScratchpad)
-- Background: where SUPER + Q puts apps like Spotify
hl.bind(mainMod .. " + B",         hl.dsp.workspace.toggle_special("background"))

-- Move
