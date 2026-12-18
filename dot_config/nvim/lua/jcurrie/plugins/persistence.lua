-- Per-directory sessions, so nvim comes back with its buffers after tmux-resurrect
-- restores the pane (e.g. after a reboot or WSL shutdown). Starting nvim with no
-- file arguments in a directory that has a session restores it automatically;
-- `nvim .` or `nvim file` behave as normal.
return {
  "folke/persistence.nvim",
  lazy = false,
  opts = {},
  keys = {
    {
      "<leader>qs",
      function()
        require("persistence").load()
      end,
      desc = "Session: Restore (cwd)",
    },
    {
      "<leader>qd",
      function()
        require("persistence").stop()
      end,
      desc = "Session: Don't Save This One",
    },
  },
  init = function()
    vim.api.nvim_create_autocmd("VimEnter", {
      group = vim.api.nvim_create_augroup("jcurrie_session_restore", { clear = true }),
      nested = true,
      callback = function()
        if vim.fn.argc(-1) == 0 and not vim.g.started_with_stdin then
          local session = require("persistence").current()
          if vim.fn.filereadable(session) == 1 then
            require("persistence").load()
          end
        end
      end,
    })
    vim.api.nvim_create_autocmd("StdinReadPre", {
      group = "jcurrie_session_restore",
      callback = function()
        vim.g.started_with_stdin = true
      end,
    })
  end,
}
