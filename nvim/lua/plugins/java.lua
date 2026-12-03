-- Registers every Homebrew JDK as a jdtls runtime (JavaSE-<major>), so a
-- project gets the JDK its toolchain asks for. A hardcoded path to a JDK that
-- Gradle had downloaded into ~/.gradle/jdks went stale once that cache was
-- cleared, and jdtls then failed requests such as references. The version is
-- read from each JDK's `release` file, so brew upgrades need no edit here. The
-- default runtime is the JDK whose `java` comes first in PATH (see .zshrc).
local function jdk_runtimes()
  local runtimes, seen = {}, {}
  local java = vim.fn.exepath("java")
  local default_home = java ~= "" and vim.fn.fnamemodify(vim.fn.resolve(java), ":h:h") or nil
  local prefix = vim.env.HOMEBREW_PREFIX or "/opt/homebrew"
  for _, opt in ipairs(vim.fn.glob(prefix .. "/opt/openjdk*", false, true)) do
    local home = vim.fn.resolve(opt .. "/libexec/openjdk.jdk/Contents/Home")
    local f = io.open(home .. "/release")
    if f then
      local major = f:read("*a"):match('JAVA_VERSION="(%d+)')
      f:close()
      -- `openjdk` and `openjdk@<latest>` link to the same JDK.
      if major and not seen[major] then
        seen[major] = true
        table.insert(runtimes, { name = "JavaSE-" .. major, path = home, default = home == default_home })
      end
    end
  end
  return runtimes
end

return {
  {
    "mfussenegger/nvim-jdtls",
    opts = {
      settings = {
        java = {
          configuration = {
            runtimes = jdk_runtimes(),
          },
          -- jdtls defaults both of these to false server-side and returns an
          -- empty result for every textDocument/signatureHelp request until
          -- they are set, which surfaces as "No signature help available".
          signatureHelp = {
            enabled = true,
            description = { enabled = true },
          },
        },
      },
      -- jdtls keeps its own compiled model of the project separate from file
      -- buffers, so changes made outside Neovim (e.g. by an external tool)
      -- aren't picked up until one of these runs.
      on_attach = function(args)
        vim.keymap.set("n", "<leader>cu", "<cmd>JdtUpdateConfig<cr>",
          { buffer = args.buf, desc = "Update Project Config" })
        vim.keymap.set("n", "<leader>cC", "<cmd>JdtCompile incremental<cr>",
          { buffer = args.buf, desc = "Compile (Incremental)" })

        -- <leader>td is neotest's "Debug Nearest", but no Java neotest adapter
        -- is installed, so it always reports "No tests found". Point it at the
        -- jdtls equivalent, which launches through java-debug-adapter.
        local ok, jdtls_dap = pcall(require, "jdtls.dap")
        if ok then
          vim.keymap.set("n", "<leader>td", function()
            jdtls_dap.test_nearest_method()
          end, { buffer = args.buf, desc = "Debug Nearest Test" })
        end

        -- jdtls.dap.setup_dap_main_class_configs() only scans for main
        -- classes once, when jdtls attaches to a buffer, so a main method
        -- added/edited afterward doesn't show up in <leader>dc's picker
        -- until the scan is re-run. Refresh it here and, if the current
        -- buffer's class matches one of the discovered configs, launch it
        -- directly instead of going through the picker.
        vim.keymap.set("n", "<leader>dm", function()
          require("jdtls.dap").setup_dap_main_class_configs()

          local fname = vim.api.nvim_buf_get_name(args.buf)
          local class_name = vim.fn.fnamemodify(fname, ":t:r")
          local package_name
          for _, line in ipairs(vim.api.nvim_buf_get_lines(args.buf, 0, -1, false)) do
            package_name = line:match("^package%s+([%w_.]+)%s*;")
            if package_name then
              break
            end
          end
          local fqcn = package_name and (package_name .. "." .. class_name) or class_name

          local dap = require("dap")
          local config
          for _, c in ipairs(dap.configurations.java or {}) do
            if c.mainClass == fqcn then
              config = c
              break
            end
          end

          if config then
            dap.run(config)
          else
            dap.continue()
          end
        end, { buffer = args.buf, desc = "Run/Debug Main Class" })

        -- jdtls looks for the enclosing "(" by scanning backwards from
        -- offset - 1, so a cursor parked *on* the "(" never sees it and the
        -- scan runs left into the enclosing brace. Nudge one column right for
        -- the request, then put the cursor back. Scheduled so this lands after
        -- LazyVim's own buffer-local gK from its LspAttach handler.
        vim.schedule(function()
          -- jdtls also attaches to short-lived buffers (e.g. the ones opened
          -- during a dap test run), which can be gone by the time this runs.
          if not vim.api.nvim_buf_is_valid(args.buf) then
            return
          end
          vim.keymap.set("n", "gK", function()
            local line = vim.api.nvim_get_current_line()
            local row, col = unpack(vim.api.nvim_win_get_cursor(0))
            if line:sub(col + 1, col + 1) == "(" then
              vim.api.nvim_win_set_cursor(0, { row, col + 1 })
              vim.lsp.buf.signature_help()
              vim.api.nvim_win_set_cursor(0, { row, col })
            else
              vim.lsp.buf.signature_help()
            end
          end, { buffer = args.buf, desc = "Signature Help" })
        end)
      end,
    },
  },

  -- Format Java with the real google-java-format tool (same one Spotless runs
  -- in the Gradle build), so editor formatting always matches `spotlessCheck`.
  {
    "stevearc/conform.nvim",
    opts = {
      formatters = {
        google_java_format = {
          command = "java",
          args = {
            "--add-exports",
            "jdk.compiler/com.sun.tools.javac.api=ALL-UNNAMED",
            "--add-exports",
            "jdk.compiler/com.sun.tools.javac.file=ALL-UNNAMED",
            "--add-exports",
            "jdk.compiler/com.sun.tools.javac.parser=ALL-UNNAMED",
            "--add-exports",
            "jdk.compiler/com.sun.tools.javac.tree=ALL-UNNAMED",
            "--add-exports",
            "jdk.compiler/com.sun.tools.javac.util=ALL-UNNAMED",
            "--add-opens",
            "jdk.compiler/com.sun.tools.javac.code=ALL-UNNAMED",
            "-jar",
            vim.fn.expand("~/.local/share/nvim/google-java-format/google-java-format-1.28.0-all-deps.jar"),
            "-",
          },
          stdin = true,
        },
      },
      formatters_by_ft = {
        java = { "google_java_format" },
      },
    },
  },
}
