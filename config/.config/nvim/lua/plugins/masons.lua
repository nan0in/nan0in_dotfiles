return {
  {
    "mason-org/mason.nvim",
    opts = function(_, opts)
      -- 非 LSP 工具（格式化器、linter 和 rustaceanvim 使用的二进制）交给 Mason 自动安装。
      -- LSP 服务器写在 nvim-lspconfig 的 opts.servers 中，由 LazyVim 自动加入 mason-lspconfig。
      local extra = {
        "black",
        "clang-format",
        "cmakelang",
        "gofumpt",
        "goimports",
        "isort",
        "markdownlint",
        "prettier",
        "prettierd",
        "rust-analyzer",
        "shfmt",
        "stylua",
      }
      vim.list_extend(opts.ensure_installed or {}, extra)

      -- 合并后去重，避免 LazyVim 的安装循环对同一个包连续调用 install() 报 "already installing"。
      local seen, unique = {}, {}
      for _, pkg in ipairs(opts.ensure_installed or {}) do
        if not seen[pkg] then
          seen[pkg] = true
          table.insert(unique, pkg)
        end
      end
      opts.ensure_installed = unique
      return opts
    end,
  },
}
