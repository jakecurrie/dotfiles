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

      local DIM_AMOUNT = 0.55
      local FLOAT_BLEND = 90
      local dim_ns = vim.api.nvim_create_namespace("jcurrie_unfocused")
      local blank_ns = vim.api.nvim_create_namespace("jcurrie_unfocused_blank")
      local ns_built = false
      local overlay
      local dimmed = false
      local blanked, saved_blend = {}, {}
      local saved_normal

      local function blend(color, target, amount)
        local out = 0
        for _, shift in ipairs({ 16, 8, 0 }) do
          local a = math.floor(color / 2 ^ shift) % 256
          local b = math.floor(target / 2 ^ shift) % 256
          out = out + math.floor(a * (1 - amount) + b * amount + 0.5) * 2 ^ shift
        end
        return out
      end

      local function dim_color()
        local hex = read_theme().dim
        return hex and tonumber(hex:sub(2), 16) or 0
      end

      local function build_ns()
        local normal = vim.api.nvim_get_hl(0, { name = "Normal", link = false })
        local target = dim_color()
        for name, hl in pairs(vim.api.nvim_get_hl(0, {})) do
          local new
          if hl.link then
            new = { link = hl.link }
          else
            new = vim.deepcopy(hl)
            if new.fg then
              new.fg = blend(new.fg, target, DIM_AMOUNT)
            end
            if new.sp then
              new.sp = blend(new.sp, target, DIM_AMOUNT)
            end
            if new.bg then
              new.bg = new.bg == normal.bg and target or blend(new.bg, target, DIM_AMOUNT)
            end
          end
          if name == "Normal" and not new.sp then
            new.sp = new.fg
          end
          pcall(vim.api.nvim_set_hl, dim_ns, name, new)
          pcall(vim.api.nvim_set_hl, blank_ns, name, { fg = target, bg = target })
        end
        ns_built = true
      end

      local function visible_floats()
        local floats = {}
        for _, w in ipairs(vim.api.nvim_list_wins()) do
          local c = vim.api.nvim_win_get_config(w)
          if w ~= overlay and c.relative ~= "" and not c.hide then
            table.insert(floats, w)
          end
        end
        return floats
      end

      local function close_overlay()
        if overlay and vim.api.nvim_win_is_valid(overlay) then
          vim.api.nvim_win_close(overlay, true)
        end
        overlay = nil
      end

      local function restore_windows()
        for w in pairs(blanked) do
          if vim.api.nvim_win_is_valid(w) then
            vim.api.nvim_win_set_hl_ns(w, 0)
          end
        end
        for w, b in pairs(saved_blend) do
          if vim.api.nvim_win_is_valid(w) then
            vim.wo[w].winblend = b
          end
        end
        blanked, saved_blend = {}, {}
        if saved_normal then
          vim.api.nvim_set_hl(0, "Normal", saved_normal)
          saved_normal = nil
        end
      end

      -- nvim blends floats only against the base grid, never other floats: a single
      -- overlay would erase floats beneath it. With floats up, blank the base grid and
      -- make the floats translucent so they fade into it instead.
      local function dim_floats(floats)
        close_overlay()
        if not ns_built then
          build_ns()
        end
        vim.api.nvim_set_hl_ns(dim_ns)
        -- blending turns an unset underline colour into Normal's sp (red by default)
        if not saved_normal then
          saved_normal = vim.api.nvim_get_hl(0, { name = "Normal" })
          if not saved_normal.sp and saved_normal.fg then
            vim.api.nvim_set_hl(0, "Normal", vim.tbl_extend("force", saved_normal, { sp = saved_normal.fg }))
          end
        end
        for _, w in ipairs(vim.api.nvim_list_wins()) do
          if vim.api.nvim_win_get_config(w).relative == "" and not blanked[w] then
            vim.api.nvim_win_set_hl_ns(w, blank_ns)
            blanked[w] = true
          end
        end
        for _, w in ipairs(floats) do
          if saved_blend[w] == nil then
            saved_blend[w] = vim.wo[w].winblend
            vim.wo[w].winblend = FLOAT_BLEND
          end
        end
      end

      local function dim_overlay()
        restore_windows()
        vim.api.nvim_set_hl_ns(0)
        close_overlay()
        vim.api.nvim_set_hl(0, "JcurrieUnfocused", { bg = dim_color() })
        local buf = vim.api.nvim_create_buf(false, true)
        vim.bo[buf].bufhidden = "wipe"
        overlay = vim.api.nvim_open_win(buf, false, {
          relative = "editor",
          row = 0,
          col = 0,
          width = vim.o.columns,
          height = vim.o.lines,
          focusable = false,
          style = "minimal",
          zindex = 500,
          noautocmd = true,
        })
        vim.wo[overlay].winhighlight = "Normal:JcurrieUnfocused"
        vim.wo[overlay].winblend = math.floor(100 - DIM_AMOUNT * 100)
      end

      local function dim()
        dimmed = true
        local floats = visible_floats()
        if #floats > 0 then
          dim_floats(floats)
        else
          dim_overlay()
        end
      end

      local function undim()
        dimmed = false
        close_overlay()
        restore_windows()
        vim.api.nvim_set_hl_ns(0)
      end

      local dim_group = vim.api.nvim_create_augroup("jcurrie_focus_dim", { clear = true })
      vim.api.nvim_create_autocmd("FocusLost", { group = dim_group, callback = dim })
      vim.api.nvim_create_autocmd({ "FocusGained", "VimLeavePre" }, { group = dim_group, callback = undim })
      vim.api.nvim_create_autocmd("ColorScheme", {
        group = dim_group,
        callback = function()
          ns_built = false
        end,
      })
      vim.api.nvim_create_autocmd({ "WinNew", "VimResized" }, {
        group = dim_group,
        callback = function()
          vim.schedule(function()
            if dimmed then
              dim()
            end
          end)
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
