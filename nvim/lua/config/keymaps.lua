-- Keymaps are automatically loaded on the VeryLazy event
-- Default keymaps that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/keymaps.lua
-- Add any additional keymaps here

-- Скролл текста без перемещения курсора относительно экрана
vim.keymap.set("n", "<C-e>", "j<C-e>", { desc = "Scroll down without moving cursor" })
vim.keymap.set("n", "<C-y>", "k<C-y>", { desc = "Scroll up without moving cursor" })

-- Send delete/change to black hole register (don't pollute clipboard)
vim.keymap.set({ "n", "v" }, "d", '"_d', { desc = "Delete to black hole" })
vim.keymap.set({ "n", "v" }, "D", '"_D', { desc = "Delete to end to black hole" })
vim.keymap.set({ "n", "v" }, "c", '"_c', { desc = "Change to black hole" })
vim.keymap.set({ "n", "v" }, "C", '"_C', { desc = "Change to end to black hole" })
vim.keymap.set({ "n", "v" }, "x", '"_x', { desc = "Delete char to black hole" })

-- Override LazyVim's default single-line <A-j>/<A-k> move with a treesitter-aware
-- swap: moves the whole function under the cursor past its sibling in one step,
-- instead of shifting it line by line into the neighboring function's body.
vim.keymap.set("n", "<A-j>", function()
  require("nvim-treesitter-textobjects.swap").swap_next("@function.outer")
end, { desc = "Swap function with next" })
vim.keymap.set("n", "<A-k>", function()
  require("nvim-treesitter-textobjects.swap").swap_previous("@function.outer")
end, { desc = "Swap function with previous" })

-- `dm` opens a which-key popup (same style as `'`/`` ` ``'s marks list) to pick
-- a mark and delete it, instead of jumping to it. Registered on mode "o" (not
-- as a separate "dm" keymap) because which-key's own operator-pending hint
-- popup takes over key handling the instant `d` is pressed - a plain `dm`
-- mapping never gets a chance to fire. `vim.v.operator` scopes this to `d`
-- specifically, so `cm`/`ym` etc. fall through to their normal (no-op) behavior.
require("which-key").add({
  {
    "m",
    mode = "o",
    desc = "Delete mark",
    expand = function()
      if vim.v.operator ~= "d" then
        return {}
      end
      local buf = vim.api.nvim_get_current_buf()
      local marks = {}
      vim.list_extend(marks, vim.fn.getmarklist(buf))
      vim.list_extend(marks, vim.fn.getmarklist())
      local items = {}
      for _, mark in ipairs(marks) do
        local key = mark.mark:sub(2, 2)
        if key:match("^[%a%d]$") then
          local lnum = mark.pos[2]
          local line = (mark.pos[1] and mark.pos[1] ~= 0)
              and vim.api.nvim_buf_get_lines(mark.pos[1], lnum - 1, lnum, false)[1]
            or mark.file
          table.insert(items, {
            key,
            function()
              vim.cmd("delmarks " .. key)
              -- The real `d` operator this hijacked is still pending (we never gave
              -- it a motion); cancel it so it doesn't leak into the next keystroke.
              vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes("<Esc>", true, false, true), "n", false)
            end,
            desc = lnum .. ": " .. vim.trim(line or ""),
          })
        end
      end
      return items
    end,
  },
})

-- Follow lazygit worktree switches back into Neovim.
-- LAZYGIT_NEW_DIR_FILE is the official lazygit mechanism: lazygit writes the
-- new working directory to this file when the user switches worktrees.
if vim.fn.executable("lazygit") == 1 then
  local function open_lazygit(cwd)
    local new_dir_file = vim.fn.tempname()
    -- lazygit writes LAZYGIT_NEW_DIR_FILE on every quit (its generic cd-on-exit
    -- mechanism), not only when a worktree switch happened. Compare against the
    -- starting dir so a plain `q` doesn't trigger the qa/reopen flow below.
    local start_dir = vim.fn.fnamemodify(cwd or vim.fn.getcwd(), ":p:h")
    Snacks.lazygit({
      cwd = cwd,
      env = { LAZYGIT_NEW_DIR_FILE = new_dir_file },
      win = {
        -- Snacks passes an explicit "none" when unset, bypassing `vim.o.winborder`;
        -- `true` makes it resolve through that option (rounded).
        border = true,
        on_close = function()
          local ok, lines = pcall(vim.fn.readfile, new_dir_file)
          vim.fn.delete(new_dir_file)
          if ok and lines and #lines > 0 then
            local target = vim.trim(table.concat(lines, ""))
            if target ~= "" and vim.fn.isdirectory(target) == 1 and vim.fn.fnamemodify(target, ":p:h") ~= start_dir then
              local switch_file = vim.env.NVIM_WORKTREE_SWITCH_FILE
              if switch_file and switch_file ~= "" then
                -- Shell wrapper will cd + reopen nvim after we quit
                vim.fn.writefile({ target }, switch_file)
                vim.schedule(function()
                  pcall(vim.cmd, "wa")
                  -- Move the running instance so tmux's pane_current_path (polled
                  -- from the foreground process cwd) shows the new worktree before
                  -- the shell wrapper cd's + reopens nvim.
                  pcall(vim.cmd, "cd " .. vim.fn.fnameescape(target))
                  if vim.env.TMUX and vim.env.TMUX ~= "" then
                    pcall(vim.fn.system, { "tmux", "refresh-client", "-S" })
                  end
                  vim.cmd("qa")
                end)
              else
                vim.cmd("cd " .. vim.fn.fnameescape(target))
              end
            end
          end
        end,
      },
    })
  end
  local function lazygit_root()
    -- After a worktree switch, on_close updates vim.fn.getcwd() to the new worktree root.
    -- LazyVim.root.git() uses the current buffer's path and still returns the old worktree root.
    -- Prefer getcwd() when it's a git root itself (has .git dir or file); otherwise fall back.
    local cwd = vim.fn.getcwd()
    local marker = cwd .. "/.git"
    if vim.fn.isdirectory(marker) == 1 or vim.fn.filereadable(marker) == 1 then
      return cwd
    end
    return LazyVim.root.git()
  end
  vim.keymap.set("n", "<leader>gg", function() open_lazygit(lazygit_root()) end, { desc = "Lazygit (Root Dir)" })
  vim.keymap.set("n", "<leader>gG", function() open_lazygit(nil) end, { desc = "Lazygit (cwd)" })
end

Snacks.toggle({
  name = "Auto Theme",
  get = function()
    return vim.fn.filereadable(vim.fn.stdpath("data") .. "/auto-theme-disabled") == 0
  end,
  set = function(state)
    local t = require("config.auto-theme")
    if state then t.start() else t.stop() end
  end,
}):map("<leader>um")

vim.keymap.set("n", "<leader>uM", "<cmd>RenderMarkdown toggle<cr>", { desc = "Toggle Markdown Render" })
