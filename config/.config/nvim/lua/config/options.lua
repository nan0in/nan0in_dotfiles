-- Options are automatically loaded before lazy.nvim startup
-- Default options that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/options.lua
-- Add any additional options here
local opt = vim.opt
local g = vim.g

-- Chinese in vim
opt.encoding = "utf-8"
opt.fileencodings = { "utf-8", "gbk", "gb18030", "gb2312" }

-- faster updates (默认 4000ms，这里设置为 100ms)
opt.updatetime = 200

-- 减少解释信息
opt.shortmess:append("c")

-- 补全菜单高度
opt.pumheight = 10


-- 设置列上限  
opt.colorcolumn = "180"

-- 系统剪贴板支持
opt.clipboard = "unnamedplus"

-- 语法高亮
opt.syntax = "on"

-- 禁用拼写
opt.spell = false

--- 关闭自动格式化
vim.g.autoformat = false

--- 设置conceals level 
opt.conceallevel = 0 

-- 显示空白字符为点
opt.list = true
opt.listchars = { space = "·" }

-- 为不同文件类型设置合适的 tab/indent
local ft_tabs = {
  lua = 2,
  go = 2,
  python = 4,
  javascript = 2,
  typescript = 2,
  json = 2,
  html = 2,
  css = 2,
}


-- 为 Go 文件优化显示（Go 使用 Tab，显示为空格而非 ^I）
vim.api.nvim_create_autocmd("FileType", {
  pattern = "go",
  callback = function()
    vim.opt_local.listchars = { space = "·", tab = "  " }
  end,
})

local function augroup(name)
  return vim.api.nvim_create_augroup("lazyvim_" .. name, { clear = true })
end

-- wrap and check for spell in text filetypes
vim.api.nvim_create_autocmd("FileType", {
  group = augroup("wrap_spell"),
  pattern = { "gitcommit", "markdown" },
  callback = function()
    vim.opt_local.wrap = true
    vim.opt_local.spell = false -- 覆盖默认的 true
  end,
})



-- Python provider：uv 管理的专用 venv（~/.venvs/nvim，含 pynvim）。
-- 路径不存在（如 Arch 侧未建）时保持未设置，由 nvim 自动探测。
local nvim_py = vim.fn.expand("~/.venvs/nvim/bin/python3")
if vim.fn.executable(nvim_py) == 1 then
  g.python3_host_prog = nvim_py
end
