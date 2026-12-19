return {
  {
    "iamcco/markdown-preview.nvim",
    -- LazyVim's default build starts the download in a background terminal and returns at once, so
    -- Lazy reports success even if it never finishes, and <leader>cp then fails with "Cannot find
    -- module 'tslib'". As a shell command, Lazy waits for it and shows its output. install.sh exits
    -- 0 when the download fails, hence the final `ls`.
    build = 'cd app && ./install.sh "v$(plutil -extract version raw ../package.json)" && ls bin/markdown-preview-*',
  },
}
