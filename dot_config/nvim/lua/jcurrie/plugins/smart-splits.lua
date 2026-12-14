local function switch_tmux_window(ctx)
	if not vim.env.TMUX or not vim.env.TMUX_PANE then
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
	local res = vim.system({ "tmux", "display", "-p", "-t", vim.env.TMUX_PANE, "#{session_id}" }, { text = true })
		:wait(300)
	local sid = vim.trim(res.stdout or "")
	if res.code ~= 0 or sid == "" then
		return
	end
	vim.system({ "tmux", cmd, "-t", sid, ";", "select-pane", "-t", sid .. ":." .. pane })
end

local function move(dir)
	return function()
		require("smart-splits")["move_cursor_" .. dir]()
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
		{ "<M-h>", move("left"), desc = "Move Left (nvim/tmux)" },
		{ "<M-j>", move("down"), desc = "Move Down (nvim/tmux)" },
		{ "<M-k>", move("up"), desc = "Move Up (nvim/tmux)" },
		{ "<M-l>", move("right"), desc = "Move Right (nvim/tmux)" },
		{ "<M-Left>", move("left"), desc = "Move Left (nvim/tmux)" },
		{ "<M-Down>", move("down"), desc = "Move Down (nvim/tmux)" },
		{ "<M-Up>", move("up"), desc = "Move Up (nvim/tmux)" },
		{ "<M-Right>", move("right"), desc = "Move Right (nvim/tmux)" },
	},
}
