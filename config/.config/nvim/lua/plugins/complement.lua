-- Copilot：通过 LazyVim ai.copilot extra 接入 blink.cmp（vim.g.ai_cmp = true 时作为 copilot source）。
-- blink.cmp 自身的配置统一放在 lua/plugins/blink.lua。
return {
  {
    "zbirenbaum/copilot.lua",
    opts = function(_, opts)
      opts.copilot_node_command = require("config.node").command()
      opts.should_attach = function(bufnr, bufname)
        if vim.bo[bufnr].buftype ~= "" or not vim.bo[bufnr].modifiable then
          return false
        end

        if bufname == "" then
          return false
        end

        local stat = vim.uv.fs_stat(bufname)
        return not stat or stat.size <= 2 * 1024 * 1024
      end
    end,
  },
}
