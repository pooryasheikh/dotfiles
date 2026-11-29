local icons = require("icons")
local colors = require("colors")
local settings = require("settings")

local BREW = "/opt/homebrew/bin/brew"
-- sketchybar leaves SIGCHLD ignored, which breaks brew's subprocess handling
local NOCHLD = "/usr/bin/perl -e '$SIG{CHLD}=\"DEFAULT\"; exec @ARGV' -- "

local UPGRADE_CMD = BREW .. " update && " .. BREW .. " upgrade; "
  .. "sketchybar --trigger brew_update; printf \"\\nDone - press any key to close\"; read -k1 -s"

sbar.add("event", "brew_update")

local brew = sbar.add("item", "widgets.brew", {
  position = "right",
  update_freq = 1800,
  icon = {
    string = icons.brew,
    color = colors.grey,
    font = {
      style = settings.font.style_map["Bold"],
      size = 14.0,
    },
  },
  label = {
    string = "?",
    color = colors.grey,
    font = {
      family = settings.font.numbers,
      style = settings.font.style_map["Bold"],
      size = 9.0,
    },
  },
  padding_right = settings.paddings + 4,
})

sbar.add("bracket", "widgets.brew.bracket", { brew.name }, {
  background = { color = colors.bg1 },
})

sbar.add("item", "widgets.brew.padding", {
  position = "right",
  width = settings.group_paddings,
})

local function show(count)
  local color = count == 0 and colors.green or (count > 10 and colors.red or colors.yellow)
  brew:set({
    icon = { color = color },
    label = { string = tostring(count), color = color },
  })
end

local function refresh()
  -- show the cached count right away, then refresh the index (slow) and recount
  sbar.exec(NOCHLD .. BREW .. " outdated -q 2>/dev/null | wc -l", function(out)
    show(tonumber(tostring(out):match("%d+")) or 0)
  end)
  sbar.exec(NOCHLD .. BREW .. " update -q >/dev/null 2>&1; " .. NOCHLD .. BREW .. " outdated -q 2>/dev/null | wc -l", function(out)
    show(tonumber(tostring(out):match("%d+")) or 0)
  end)
end

brew:subscribe({ "routine", "forced", "system_woke", "brew_update" }, refresh)

brew:subscribe("mouse.clicked", function()
  -- run in a terminal so progress and any sudo prompts are visible
  sbar.exec("open -na Alacritty --args -e zsh -c '" .. UPGRADE_CMD .. "'")
end)
