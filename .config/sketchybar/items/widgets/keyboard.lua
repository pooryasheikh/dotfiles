local colors = require("colors")
local settings = require("settings")

local SCRIPT = os.getenv("HOME") .. "/.config/sketchybar/helpers/kbswitch.sh"

local kb = sbar.add("item", "widgets.keyboard", {
  position = "right",
  icon = {
    string = "􀇳", -- keyboard
    font = { style = settings.font.style_map["Regular"], size = 17.0 },
    color = colors.grey,
  },
  label = { drawing = false },
  update_freq = 10,
})

local busy = false

local function refresh()
  sbar.exec(SCRIPT .. " status", function(out)
    local here = out:gsub("%s+", "") == "1"
    kb:set({ icon = { color = here and colors.green or colors.grey } })
  end)
end

kb:subscribe({ "routine", "forced", "system_woke" }, refresh)

kb:subscribe("mouse.clicked", function(env)
  if busy then return end
  busy = true
  kb:set({ icon = { color = colors.yellow } })
  -- left click: pull keyboard+trackpad to this Mac; right click: release them
  local action = env.BUTTON == "right" and "release" or "pull"
  sbar.exec(SCRIPT .. " " .. action, function()
    busy = false
    refresh()
  end)
end)

sbar.add("bracket", "widgets.keyboard.bracket", { kb.name }, {
  background = { color = colors.bg1 },
})

sbar.add("item", "widgets.keyboard.padding", {
  position = "right",
  width = settings.group_paddings,
})
