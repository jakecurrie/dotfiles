-- git tooling beyond gitsigns (hunks) and lazygit (<leader>gg, in snacks.lua)
return {
  {
    "sindrets/diffview.nvim",
    cmd = { "DiffviewOpen", "DiffviewFileHistory" },
    keys = {
      { "<leader>gd", "<cmd>DiffviewOpen<cr>", desc = "Diff: Working Tree" },
      { "<leader>gh", "<cmd>DiffviewFileHistory %<cr>", desc = "Diff: File History" },
      { "<leader>gH", "<cmd>DiffviewFileHistory<cr>", desc = "Diff: Repo History" },
      { "<leader>gq", "<cmd>DiffviewClose<cr>", desc = "Diff: Close" },
    },
    opts = {},
  },

  {
    "pwntester/octo.nvim",
    cmd = "Octo",
    dependencies = { "nvim-lua/plenary.nvim", "folke/snacks.nvim", "nvim-mini/mini.icons" },
    keys = {
      { "<leader>gp", "<cmd>Octo pr list<cr>", desc = "GitHub: PRs" },
      { "<leader>gi", "<cmd>Octo issue list<cr>", desc = "GitHub: Issues" },
    },
    opts = { picker = "snacks" },
  },
}
