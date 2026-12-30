-- 复用 LazyVim blink.cmp 自带的 config（处理 <Tab> AI 映射、compat source 等），
-- 只在调用 setup 前对 sources.default 去重，避免跨片段 opts_extend 追加出重复项。
local lazyvim_blink_config
for _, spec in ipairs(require("lazyvim.plugins.extras.coding.blink")) do
  if type(spec) == "table" and spec[1] == "saghen/blink.cmp" and type(spec.config) == "function" then
    lazyvim_blink_config = spec.config
    break
  end
end

return {
  {
    "saghen/blink.cmp",
    dependencies = {
      "rafamadriz/friendly-snippets",
    },

    init = function()
      local function set_highlights()
        vim.api.nvim_set_hl(0, "BlinkCmpMenu", { bg = "#191b28", fg = "#c0caf5" })
        vim.api.nvim_set_hl(0, "BlinkCmpDoc", { bg = "#191b28", fg = "#c0caf5" })
        vim.api.nvim_set_hl(0, "BlinkCmpMenuBorder", { fg = "#3d59a1", bg = "#191b28" })
        vim.api.nvim_set_hl(0, "BlinkCmpDocBorder", { fg = "#3d59a1", bg = "#191b28" })
        vim.api.nvim_set_hl(0, "BlinkCmpMenuSelection", { bg = "#7aa2f7", fg = "#191b28", bold = true })
      end

      vim.api.nvim_create_autocmd("ColorScheme", {
        group = vim.api.nvim_create_augroup("blink_cmp_highlights", { clear = true }),
        callback = set_highlights,
      })
      set_highlights()
    end,

    opts = function(_, opts)
      opts.snippets = vim.tbl_deep_extend("force", opts.snippets or {}, {
        preset = "luasnip",
      })

      opts.keymap = vim.tbl_deep_extend("force", opts.keymap or {}, {
        preset = "enter",
        ["<CR>"] = { "accept", "fallback" },
        ["<C-y>"] = { "select_and_accept", "fallback" },
        ["<C-u>"] = { "scroll_documentation_up", "fallback" },
        ["<C-d>"] = { "scroll_documentation_down", "fallback" },
      })

      opts.completion = vim.tbl_deep_extend("force", opts.completion or {}, {
        trigger = {
          show_on_insert = true,
          prefetch_on_insert = false,
        },
        list = {
          selection = {
            preselect = true,
            auto_insert = false,
          },
        },
        documentation = {
          auto_show = true,
          auto_show_delay_ms = 200,
          window = {
            border = "rounded",
            winblend = 0,
            winhighlight = "Normal:BlinkCmpDoc,FloatBorder:BlinkCmpDocBorder,EndOfBuffer:BlinkCmpDoc",
          },
        },
        menu = {
          auto_show = true,
          border = "rounded",
          winblend = 0,
          winhighlight = "Normal:BlinkCmpMenu,FloatBorder:BlinkCmpMenuBorder,CursorLine:BlinkCmpMenuSelection,Search:None",
          draw = {
            -- 只定制列布局，保留 blink 内置组件的高亮逻辑（匹配字符、废弃项、Treesitter 等）。
            columns = {
              { "kind_icon" },
              { "label", "label_description", gap = 1 },
              { "kind" },
              { "source_name" },
            },
          },
        },
      })

      opts.signature = vim.tbl_deep_extend("force", opts.signature or {}, {
        enabled = true,
        window = {
          border = "rounded",
          winblend = 0,
          winhighlight = "Normal:BlinkCmpDoc,FloatBorder:BlinkCmpDocBorder,EndOfBuffer:BlinkCmpDoc",
        },
      })

      opts.appearance = vim.tbl_deep_extend("force", opts.appearance or {}, {
        use_nvim_cmp_as_default = true,
        nerd_font_variant = "mono",
      })

      return opts
    end,

    config = function(plugin, opts)
      if opts.sources and opts.sources.default then
        local seen, unique = {}, {}
        for _, source in ipairs(opts.sources.default) do
          if not seen[source] then
            seen[source] = true
            table.insert(unique, source)
          end
        end
        opts.sources.default = unique
      end
      lazyvim_blink_config(plugin, opts)
    end,
  },
}
