return {
  "neovim/nvim-lspconfig",
  dependencies = {
    "stevearc/conform.nvim",
    "mason-org/mason.nvim",
    "mason-org/mason-lspconfig.nvim",
    "hrsh7th/cmp-nvim-lsp",
    "hrsh7th/cmp-buffer",
    "hrsh7th/cmp-path",
    "hrsh7th/cmp-cmdline",
    "hrsh7th/nvim-cmp",
    "L3MON4D3/LuaSnip",
    "saadparwaiz1/cmp_luasnip",
    "j-hui/fidget.nvim",
  },

  config = function()
    require("conform").setup({
      formatters_by_ft = {},
      default_format_opts = { lsp_format = "fallback" },
    })
    vim.keymap.set({ "n", "v" }, "<leader>cf", function()
      require("conform").format({ async = true })
    end, { desc = "Format" })
    local cmp = require("cmp")
    local cmp_lsp = require("cmp_nvim_lsp")
    local capabilities =
      vim.tbl_deep_extend("force", {}, vim.lsp.protocol.make_client_capabilities(), cmp_lsp.default_capabilities())

    require("fidget").setup({})
    require("mason").setup({
      registries = {
        "github:mason-org/mason-registry",
        "github:Crashdummyy/mason-registry", -- provides the "roslyn" package (stable, matches vscode)
      },
    })

    -- Applies to every server enabled below unless overridden per-server.
    vim.lsp.config("*", {
      capabilities = capabilities,
    })

    -- Only install servers for the languages chosen for this machine at
    -- `chezmoi init` (jcurrie/machine.lua). lua_ls is always needed for this
    -- config. "roslyn" (C#) is handled separately below: mason-lspconfig has no
    -- mapping for packages from the Crashdummyy registry.
    local languages = require("jcurrie.machine").languages
    local servers = { "lua_ls" }
    local by_language = {
      node = { "vtsls" },
      python = { "basedpyright", "ruff" },
      go = { "gopls" },
      rust = { "rust_analyzer" },
    }
    for lang, names in pairs(by_language) do
      if languages[lang] then
        vim.list_extend(servers, names)
      end
    end

    require("mason-lspconfig").setup({
      ensure_installed = servers,
      automatic_enable = true,
    })

    vim.lsp.config("lua_ls", {
      settings = {
        Lua = {
          runtime = {
            version = "LuaJIT",
          },
          workspace = {
            checkThirdParty = false,
          },
          format = {
            enable = true,
            -- The value must be a string, not a number.
            defaultConfig = {
              indent_style = "space",
              indent_size = "2",
            },
          },
        },
      },
    })

    -- roslyn is installed from the Crashdummyy custom registry, which
    -- mason-lspconfig does not have a mapping for, so automatic_enable
    -- above will never enable it. Install, configure and enable it directly.
    -- It provides the `roslyn-language-server` bin that roslyn_ls's cmd falls back to.
    local registry = require("mason-registry")
    registry.refresh(function()
      if not languages.dotnet then
        return
      end
      local ok, pkg = pcall(registry.get_package, "roslyn")
      if ok and not pkg:is_installed() and not pkg:is_installing() then
        vim.notify("[mason] installing roslyn")
        pkg:install()
      end
    end)
    vim.lsp.config("roslyn_ls", {
      filetypes = { "cs" },
      settings = {
        ["csharp|background_analysis"] = {
          dotnet_analyzer_diagnostics_scope = "openFiles",
          dotnet_compiler_diagnostics_scope = "openFiles",
        },
      },
    })
    vim.lsp.enable("roslyn_ls")

    local cmp_select = { behavior = cmp.SelectBehavior.Select }

    cmp.setup({
      snippet = {
        expand = function(args)
          require("luasnip").lsp_expand(args.body) -- For `luasnip` users.
        end,
      },
      mapping = cmp.mapping.preset.insert({
        ["<C-p>"] = cmp.mapping.select_prev_item(cmp_select),
        ["<C-n>"] = cmp.mapping.select_next_item(cmp_select),
        ["<C-y>"] = cmp.mapping.confirm({ select = true }),
        ["<C-Space>"] = cmp.mapping.complete(),
      }),
      sources = cmp.config.sources({
        { name = "lazydev", group_index = 0 }, -- nvim api completions in lua; skips lsp source there
        { name = "nvim_lsp" },
        { name = "luasnip" }, -- For luasnip users.
      }, {
        { name = "buffer" },
      }),
    })

    vim.diagnostic.config({
      -- update_in_insert = true,
      severity_sort = true,
      signs = {
        text = {
          [vim.diagnostic.severity.ERROR] = "",
          [vim.diagnostic.severity.WARN] = "",
          [vim.diagnostic.severity.INFO] = "",
          [vim.diagnostic.severity.HINT] = "",
        },
      },
      virtual_text = {
        prefix = "●",
        spacing = 2,
      },
      float = {
        focusable = false,
        style = "minimal",
        border = "rounded",
        source = true,
        header = "",
        prefix = "",
      },
    })
  end,
}
