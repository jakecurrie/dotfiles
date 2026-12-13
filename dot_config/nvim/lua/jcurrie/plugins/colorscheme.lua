local theme_file = vim.fn.stdpath("config") .. "/lua/jcurrie/theme.lua"
local function read_theme()
	local ok, t = pcall(dofile, theme_file)
	return ok and type(t) == "table" and t or { name = "kanagawa", colorscheme = "kanagawa-wave" }
end

local theme = read_theme()

local plugins = {
	kanagawa = { "rebelot/kanagawa.nvim" },
	tokyonight = { "folke/tokyonight.nvim" },
	["rose-pine"] = { "rose-pine/neovim", name = "rose-pine" },
	everforest = { "neanias/everforest-nvim", main = "everforest" },
	catppuccin = { "catppuccin/nvim", name = "catppuccin" },
}

local specs = {}
for name, spec in pairs(plugins) do
	spec.priority = 1000
	spec.lazy = name ~= theme.name
	if name == theme.name then
		spec.config = function()
			vim.cmd.colorscheme(theme.colorscheme)
			local applied = theme.colorscheme

			local dim_groups = { "Normal", "NormalNC", "SignColumn", "EndOfBuffer", "LineNr", "FoldColumn" }
			local saved
			local dim_group = vim.api.nvim_create_augroup("jcurrie_focus_dim", { clear = true })
			vim.api.nvim_create_autocmd("FocusLost", {
				group = dim_group,
				callback = function()
					local dim = read_theme().dim
					if not dim or saved then
						return
					end
					saved = {}
					for _, name in ipairs(dim_groups) do
						saved[name] = vim.api.nvim_get_hl(0, { name = name })
						local hl = vim.api.nvim_get_hl(0, { name = name, link = false })
						hl.bg = dim
						vim.api.nvim_set_hl(0, name, hl)
					end
				end,
			})
			vim.api.nvim_create_autocmd("FocusGained", {
				group = dim_group,
				callback = function()
					if not saved then
						return
					end
					for name, hl in pairs(saved) do
						vim.api.nvim_set_hl(0, name, hl)
					end
					saved = nil
				end,
			})

			vim.api.nvim_create_autocmd("FocusGained", {
				group = vim.api.nvim_create_augroup("jcurrie_theme_follow", { clear = true }),
				nested = true,
				callback = function()
					local t = read_theme()
					if t.colorscheme ~= applied and pcall(vim.cmd.colorscheme, t.colorscheme) then
						applied = t.colorscheme
					end
				end,
			})
		end
	end
	table.insert(specs, spec)
end

return specs
