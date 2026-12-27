-- Compact mode: on narrow (notched MacBook) displays the right-hand widgets
-- run into the notch, so hide the low-priority ones behind a chevron toggle.
-- Re-evaluated whenever displays change, so switching external <-> built-in
-- just works.
local settings = require("settings")
local colors = require("colors")
local icons = require("icons")

local NARROW_BELOW = 1920 -- points; built-in MacBook screens are < 1800
local AUTO_COLLAPSE = 10  -- seconds
local GROUPS = {
  { key = "cpu",  label = "CPU",  icon = icons.cpu,
    items = { "widgets.cpu", "widgets.cpu.bracket", "widgets.cpu.padding" } },
  { key = "ram",  label = "RAM",  icon = icons.ram,
    items = { "widgets.ram", "widgets.ram.bracket", "widgets.ram.padding" } },
  { key = "vpn",  label = "VPN",  icon = icons.vpn,
    items = { "widgets.vpn", "widgets.vpn.bracket", "widgets.vpn.padding" } },
  { key = "brew", label = "Brew", icon = icons.brew,
    items = { "widgets.brew", "widgets.brew.bracket", "widgets.brew.padding" } },
}

-- Widgets the user pinned (kept visible even in compact mode), persisted so
-- the choice survives reloads and reboots.
local PIN_FILE = os.getenv("HOME") .. "/.config/sketchybar/compact_pinned"
local pinned = {}
do
  local f = io.open(PIN_FILE, "r")
  if f then
    for line in f:lines() do pinned[line:gsub("%s+", "")] = true end
    f:close()
  end
end
local function save_pins()
  local f = io.open(PIN_FILE, "w")
  if not f then return end
  for _, g in ipairs(GROUPS) do
    if pinned[g.key] then f:write(g.key .. "\n") end
  end
  f:close()
end

local expanded = false
local token = 0

local toggle = sbar.add("item", "compact.toggle", {
  position = "right",
  drawing = false,
  padding_left = 0,
  padding_right = 4,
  icon = {
    string = "􀆉", -- chevron.left
    font = { style = settings.font.style_map["Bold"], size = 12.0 },
    color = colors.grey,
  },
  label = { drawing = false },
  popup = { align = "right" },
})

-- Popup rows: click a widget to pin/unpin it in compact mode
local rows = {}
for _, g in ipairs(GROUPS) do
  rows[g.key] = sbar.add("item", "compact.pin." .. g.key, {
    position = "popup." .. toggle.name,
    icon = { string = g.icon, width = 28, align = "left" },
    label = { string = g.label, width = 70, align = "left" },
  })
end

local function render()
  for _, g in ipairs(GROUPS) do
    local show = (not settings.compact) or expanded or pinned[g.key] or false
    for _, name in ipairs(g.items) do
      sbar.set(name, { drawing = show })
    end
    rows[g.key]:set({
      icon = { color = pinned[g.key] and colors.green or colors.grey },
      label = { color = pinned[g.key] and colors.white or colors.grey },
    })
  end
  toggle:set({
    drawing = settings.compact,
    icon = { string = expanded and "􀆊" or "􀆉" }, -- chevron.right / chevron.left
  })
end

local function apply()
  sbar.exec("sketchybar --query displays", function(displays)
    local main = type(displays) == "table" and displays[1]
    if not (main and main.frame) then return end
    settings.compact = main.frame.w < NARROW_BELOW
    if not settings.compact then
      expanded = false
      toggle:set({ popup = { drawing = false } })
    end
    render()
  end)
end

for _, g in ipairs(GROUPS) do
  rows[g.key]:subscribe("mouse.clicked", function()
    pinned[g.key] = (not pinned[g.key]) or nil
    save_pins()
    render()
  end)
end

toggle:subscribe("mouse.clicked", function(env)
  if env.BUTTON ~= "right" then
    toggle:set({ popup = { drawing = "toggle" } })
    return
  end
  expanded = not expanded
  token = token + 1
  render()
  if expanded then
    local mine = token
    sbar.delay(AUTO_COLLAPSE, function()
      if token == mine and expanded then
        expanded = false
        render()
      end
    end)
  end
end)

local watcher = sbar.add("item", "compact.watcher", { drawing = false, updates = true })
watcher:subscribe({ "display_change", "system_woke", "forced" }, apply)
apply()
