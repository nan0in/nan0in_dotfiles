-- keymaps are automatically loaded on the VeryLazy event
-- default keymaps that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/keymaps.lua
-- add any additional keymaps here

local keyset = vim.keymap.set

vim.opt.backup = false
vim.opt.writebackup = false
vim.opt.updatetime = 300

local status_ok, compile = pcall(require, "config.compile")
if status_ok then
  keyset("n", "<F5>", compile.compile_current_file, { desc = "Compile current file" })
else
  vim.notify("Warning: config.compile module not found", vim.log.levels.WARN)
end

-- 诊断导航（使用函数包装避免弃用警告）
keyset("n", "-", function()
  vim.diagnostic.goto_prev({ float = { border = "rounded" } })
end, { desc = "Previous diagnostic" })

keyset("n", "=", function()
  vim.diagnostic.goto_next({ float = { border = "rounded" } })
end, { desc = "Next diagnostic" })

-- 修复 Home 和 End 键在插入模式下的行为
keyset("i", "<Home>", "<Cmd>normal! ^<CR>", { silent = true, desc = "Jump to line start" })
keyset("i", "<End>", "<Cmd>normal! $<CR>", { silent = true, desc = "Jump to line end" })

-- Option+←/→ 按单词移动（tmux 在 vim 内会把 M-Left/M-Right 透传进来）
keyset("i", "<M-Left>", "<C-Left>", { silent = true, desc = "Move word left" })
keyset("i", "<M-Right>", "<C-Right>", { silent = true, desc = "Move word right" })
keyset("n", "<M-Left>", "b", { silent = true, desc = "Move word left" })
keyset("n", "<M-Right>", "w", { silent = true, desc = "Move word right" })

-- Ctrl+Shift+V 粘贴系统剪贴板
keyset("i", "<C-S-v>", "<C-r>+", { silent = true, desc = "Paste from clipboard" })
keyset("n", "<C-S-v>", '"+p', { silent = true, desc = "Paste from clipboard" })

-- gx：本地文件直接在 nvim 内打开（避免 .md 等被系统默认程序 Qoder 接管）；URL 仍交给系统浏览器
keyset("n", "gx", function()
  for _, uri in ipairs(require("vim.ui")._get_urls()) do
    if uri:match("^%a[%w+.-]*://") then
      vim.ui.open(uri)
    else
      local path = vim.fn.expand(uri)
      if vim.fn.filereadable(path) == 0 then
        local rel = vim.fn.fnamemodify(vim.api.nvim_buf_get_name(0), ":h") .. "/" .. uri
        if vim.fn.filereadable(rel) == 1 then
          path = rel
        end
      end
      if vim.fn.filereadable(path) == 1 then
        vim.cmd.edit(vim.fn.fnameescape(path))
      else
        vim.ui.open(uri)
      end
    end
  end
end, { desc = "Open file in nvim / URI with system handler" })

