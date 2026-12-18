local function tmux(args, wait)
  local job = vim.system(vim.list_extend({ "tmux" }, args), { text = true })
  if wait then
    local res = job:wait(300)
    return res.code == 0 and vim.trim(res.stdout or "") or nil
  end
end

local function in_tmux()
  return vim.env.TMUX ~= nil and vim.env.TMUX_PANE ~= nil
end

local function switch_tmux_window(ctx)
  if not in_tmux() then
    return
  end
  local cmd, pane
  if ctx.direction == "left" then
    cmd, pane = "previous-window", "{right}"
  elseif ctx.direction == "right" then
    cmd, pane = "next-window", "{left}"
  else
    return
  end
  local sid = tmux({ "display", "-p", "-t", vim.env.TMUX_PANE, "#{session_id}" }, true)
  if sid and sid ~= "" then
    tmux({ cmd, "-t", sid, ";", "select-pane", "-t", sid .. ":." .. pane })
  end
end

local edges = { left = "pane_at_left", right = "pane_at_right", up = "pane_at_top", down = "pane_at_bottom" }
local flags = { left = "-L", right = "-R", up = "-U", down = "-D" }

-- From a float (lazygit, terminals) go straight to tmux so nvim stays focused on the float.
local function tmux_move(dir)
  local at_edge = tmux({ "display", "-p", "-t", vim.env.TMUX_PANE, "#{" .. edges[dir] .. "}" }, true)
  if at_edge == "1" then
    switch_tmux_window({ direction = dir })
  elseif at_edge == "0" then
    tmux({ "select-pane", "-t", vim.env.TMUX_PANE, flags[dir] })
  end
end

local function move(dir)
  return function()
    if in_tmux() and vim.api.nvim_win_get_config(0).relative ~= "" then
      tmux_move(dir)
    else
      require("smart-splits")["move_cursor_" .. dir]()
    end
  end
end

return {
  "smart-splits-nvim/smart-splits.nvim",
  version = "^3.0.0",
  lazy = false,
  dependencies = {
    { "smart-splits-nvim/backend-tmux", main = "smart-splits-backend-tmux", opts = {} },
  },
  opts = {
    mux = { backend = "smart-splits-backend-tmux", warn_if_unusable = false },
    move = { at_edge = switch_tmux_window },
  },
  keys = {
    { "<M-h>", move("left"), desc = "Move Left (nvim/tmux)", mode = { "n", "t" } },
    { "<M-j>", move("down"), desc = "Move Down (nvim/tmux)", mode = { "n", "t" } },
    { "<M-k>", move("up"), desc = "Move Up (nvim/tmux)", mode = { "n", "t" } },
    { "<M-l>", move("right"), desc = "Move Right (nvim/tmux)", mode = { "n", "t" } },
    { "<M-Left>", move("left"), desc = "Move Left (nvim/tmux)", mode = { "n", "t" } },
    { "<M-Down>", move("down"), desc = "Move Down (nvim/tmux)", mode = { "n", "t" } },
    { "<M-Up>", move("up"), desc = "Move Up (nvim/tmux)", mode = { "n", "t" } },
    { "<M-Right>", move("right"), desc = "Move Right (nvim/tmux)", mode = { "n", "t" } },
  },
}
