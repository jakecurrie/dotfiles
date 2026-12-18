-- ════════════════════════════════════════════════════════════════════════════
-- Better Editing
-- ════════════════════════════════════════════════════════════════════════════
-- Better indenting (stay in visual mode)
vim.keymap.set("v", "<", "<gv", { desc = "Indent Left" })
vim.keymap.set("v", ">", ">gv", { desc = "Indent Right" })

vim.keymap.set("v", "J", ":m '>+1<CR>gv=gv", { desc = "Move Selection Down" })
vim.keymap.set("v", "K", ":m '<-2<CR>gv=gv", { desc = "Move Selection Up" })

vim.keymap.set("n", "<C-d>", "<C-d>zz", { desc = "Half Page Down" })
vim.keymap.set("n", "<C-u>", "<C-u>zz", { desc = "Half Page Up" })
vim.keymap.set("n", "n", "nzzzv", { desc = "Next Match" })
vim.keymap.set("n", "N", "Nzzzv", { desc = "Prev Match" })

vim.keymap.set({ "n", "v" }, "<leader>y", [["+y]], { desc = "Yank to System Clipboard" })
vim.keymap.set("n", "<leader>Y", [["+Y]], { desc = "Yank Line to System Clipboard" })
vim.keymap.set("x", "<leader>p", [["_dP]], { desc = "Paste Without Yanking" })

vim.api.nvim_create_autocmd("LspAttach", {
  group = vim.api.nvim_create_augroup("jcurrie_lsp_keymaps", { clear = true }),
  callback = function(args)
    local map = function(lhs, rhs, desc)
      vim.keymap.set("n", lhs, rhs, { buffer = args.buf, desc = desc })
    end
    map("gd", function()
      Snacks.picker.lsp_definitions()
    end, "Goto Definition")
    map("gD", vim.lsp.buf.declaration, "Goto Declaration")
    map("gy", function()
      Snacks.picker.lsp_type_definitions()
    end, "Goto Type Definition")
    map("<leader>ss", function()
      Snacks.picker.lsp_symbols()
    end, "Document Symbols")
    map("<leader>sS", function()
      Snacks.picker.lsp_workspace_symbols()
    end, "Workspace Symbols")
    map("<leader>cd", vim.diagnostic.open_float, "Line Diagnostics")
  end,
})
