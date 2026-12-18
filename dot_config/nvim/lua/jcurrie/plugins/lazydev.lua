-- lua_ls types for the nvim api and installed plugins, loaded only for the
-- modules a file actually requires (instead of indexing every plugin)
return {
  "folke/lazydev.nvim",
  ft = "lua",
  opts = {
    library = {
      { path = "${3rd}/luv/library", words = { "vim%.uv" } },
      { path = "snacks.nvim", words = { "Snacks" } },
    },
  },
}
