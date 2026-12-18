-- ThePrimeagen's git-worktree.nvim, driven from snacks pickers (the plugin only
-- ships a telescope extension).
--   <leader>gw  switch worktree   (<c-d> in the picker deletes one)
--   <leader>gW  create worktree
local function worktrees()
  local out = vim.fn.systemlist({ "git", "worktree", "list", "--porcelain" })
  if vim.v.shell_error ~= 0 then
    return nil
  end
  local items, cur = {}, nil
  for _, line in ipairs(out) do
    local path = line:match("^worktree (.+)$")
    if path then
      cur = { path = path, branch = "", bare = false }
      table.insert(items, cur)
    elseif cur and line:match("^branch ") then
      cur.branch = line:match("^branch refs/heads/(.+)$") or line:sub(8)
    elseif cur and line == "bare" then
      cur.bare = true
    elseif cur and line == "detached" then
      cur.branch = "(detached)"
    end
  end
  return vim.tbl_filter(function(w)
    return not w.bare
  end, items)
end

local function switch()
  local list = worktrees()
  if not list then
    return vim.notify("not in a git repository", vim.log.levels.WARN)
  end
  local items = {}
  for _, w in ipairs(list) do
    table.insert(items, {
      text = w.branch .. " " .. w.path,
      path = w.path,
      branch = w.branch,
    })
  end
  Snacks.picker.pick({
    title = "Worktrees",
    items = items,
    layout = { preset = "select" },
    format = function(item)
      return {
        { item.branch, "SnacksPickerLabel" },
        { "  " },
        { vim.fn.fnamemodify(item.path, ":~"), "SnacksPickerComment" },
      }
    end,
    confirm = function(picker, item)
      picker:close()
      if item then
        require("git-worktree").switch_worktree(item.path)
      end
    end,
    actions = {
      delete_worktree = function(picker, item)
        if not item then
          return
        end
        if vim.fn.confirm("Delete worktree " .. item.path .. "?", "&Yes\n&No", 2) == 1 then
          picker:close()
          require("git-worktree").delete_worktree(item.path)
        end
      end,
    },
    win = {
      input = { keys = { ["<c-d>"] = { "delete_worktree", mode = { "n", "i" } } } },
      list = { keys = { ["<c-d>"] = "delete_worktree" } },
    },
  })
end

local function create()
  vim.ui.input({ prompt = "Branch: " }, function(branch)
    if not branch or branch == "" then
      return
    end
    -- in a bare-repo layout worktrees live inside the repo dir; otherwise
    -- put them next to it so they don't end up inside the main checkout
    local bare = vim.trim(vim.fn.system({ "git", "rev-parse", "--is-bare-repository" })) == "true"
    local default = bare and branch or ("../" .. branch:gsub("/", "-"))
    vim.ui.input({ prompt = "Path: ", default = default }, function(path)
      if not path or path == "" then
        return
      end
      local has_origin = vim.tbl_contains(vim.fn.systemlist({ "git", "remote" }), "origin")
      require("git-worktree").create_worktree(path, branch, has_origin and "origin" or nil)
    end)
  end)
end

return {
  "ThePrimeagen/git-worktree.nvim",
  dependencies = { "nvim-lua/plenary.nvim" },
  config = function()
    require("git-worktree").setup()
  end,
  keys = {
    { "<leader>gw", switch, desc = "Worktree: Switch" },
    { "<leader>gW", create, desc = "Worktree: Create" },
  },
}
