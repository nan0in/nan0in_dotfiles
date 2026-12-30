local pyright_python = vim.fn.expand("~/.venvs/base/bin/python")
local pyright_settings = {
  analysis = {
    autoSearchPaths = true,
    useLibraryCodeForTypes = true,
    diagnosticMode = "openFilesOnly",
    diagnosticSeverityOverrides = {
      reportPossiblyUnboundVariable = "none",
      reportOptionalMemberAccess = "none",
    },
  },
}

-- 只在专用解释器存在时指定 pythonPath，其余交给 pyright 自动探测项目虚拟环境。
if vim.fn.executable(pyright_python) == 1 then
  pyright_settings.pythonPath = pyright_python
end

return {
  {
    "neovim/nvim-lspconfig",
    opts = {
      diagnostics = {
        virtual_text = false,
        underline = true,
        update_in_insert = false,
      },
      servers = {
        pyright = {
          settings = {
            python = pyright_settings,
          },
        },
        -- ruff 由 LazyVim Python extra 配置，负责 lint 和 code action；pyright 负责类型和补全。
        clangd = {
          capabilities = {
            offsetEncoding = { "utf-8" },
          },
        },

        lua_ls = {
          settings = {
            Lua = {
              completion = { callSnippet = "Replace" },
              diagnostics = { globals = { "vim" } },
              workspace = {
                library = vim.api.nvim_get_runtime_file("", true),
                checkThirdParty = false,
              },
              telemetry = { enable = false },
            },
          },
        },
        -- jsonls 由 LazyVim JSON extra 接入 SchemaStore，这里只补充校验配置，不覆盖 schemas。
        jsonls = {
          settings = {
            json = {
              validate = { enable = true },
            },
          },
        },
        yamlls = {
          settings = {
            yaml = {
              keyOrdering = false,
              validate = true,
            },
          },
        },
        html = {
          filetypes = { "html" },
          settings = {
            html = {},
            css = {},
            javascript = {},
          },
          init_options = {
            configurationSection = { "html", "css", "javascript" },
            embeddedLanguages = {
              css = true,
              javascript = true,
            },
            provideFormatter = true,
          },
        },
        cssls = {},
        bashls = {},
        dockerls = {},
        -- 中文笔记较多，沿用之前的设置不启用 marksman；Markdown 由 Conform + Prettier 格式化。
        marksman = { enabled = false },
        -- Rust 由 rustaceanvim 管理 LSP，避免 lspconfig 重复启动。
        rust_analyzer = { enabled = false },
      },
    },
  },
}
