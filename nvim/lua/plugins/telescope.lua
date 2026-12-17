return {
  {
    "nvim-telescope/telescope.nvim",
    opts = function(_, opts)
      local actions = require("telescope.actions")

      -- LazyVim remaps <C-f>/<C-b> to vertical preview scrolling, which removes the
      -- only default key for scrolling the preview left. <C-k> already scrolls right,
      -- so <C-j> is the mirror. Item selection stays on <C-n>/<C-p> and <Down>/<Up>.
      opts.defaults = vim.tbl_deep_extend("force", opts.defaults or {}, {
        mappings = {
          i = { ["<C-j>"] = actions.preview_scrolling_left },
          n = { ["<C-j>"] = actions.preview_scrolling_left },
        },
      })

      opts.pickers = vim.tbl_deep_extend("force", opts.pickers or {}, {
        -- telescope truncates symbol names at 25 chars by default (make_entry.lua)
        lsp_document_symbols = { symbol_width = 60 },
        lsp_dynamic_workspace_symbols = { symbol_width = 60, fname_width = 40 },
        lsp_workspace_symbols = { symbol_width = 60, fname_width = 40 },
        treesitter = { symbol_width = 60 },
      })
    end,
  },
}
