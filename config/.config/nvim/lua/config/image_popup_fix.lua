-- image.nvim 的 markdown popup 预览不会在进入插入模式 / 切换窗口时自动清理，
-- 因为 popup 图片被重新绑定到了临时浮窗的 window/buffer 上，
-- 文档集成里的 clear_in_insert_mode 和 previous_images 都找不到它。
-- 这里在 image.nvim setup 之前给 document.lua 打一个运行时补丁：
--   * 记录 popup 对应的图片，关闭时先清掉图形再关浮窗/删临时 buffer
--   * 在插入模式、离开窗口/缓冲区、模式切换、终端缩放等时机统一关闭 popup
--   * clear_in_insert_mode 开启时，插入模式下即使文本变化也不重新渲染 popup
--   * 修复 popup_window 失效后一直挡住后续预览的问题

local M = {}

local POPUP_HEADER = "local popup_window = nil\n"

local POPUP_HEADER_PATCH = [[
local popup_window = nil
local popup_image = nil
local popup_image_id = nil

local close_popup = function()
  local win = popup_window
  local image = popup_image
  popup_window = nil
  popup_image = nil
  popup_image_id = nil

  if image then
    pcall(function()
      image:clear()
    end)
  end

  if win and vim.api.nvim_win_is_valid(win) then
    local buf = vim.api.nvim_win_get_buf(win)
    pcall(vim.api.nvim_win_close, win, true)
    if vim.api.nvim_buf_is_valid(buf) and vim.bo[buf].filetype == "image_nvim_popup" then
      pcall(vim.api.nvim_buf_delete, buf, { force = true })
    end
  end
end

local popup_autocmd_group = vim.api.nvim_create_augroup("image_nvim_popup_lifecycle", { clear = true })
vim.api.nvim_create_autocmd({
  "CursorMoved",
  "CursorMovedI",
  "InsertEnter",
  "BufLeave",
  "WinLeave",
  "WinClosed",
  "TabEnter",
  "VimResized",
  "ModeChanged",
}, {
  group = popup_autocmd_group,
  callback = function()
    if popup_window ~= nil then
      close_popup()
    end
  end,
})
]]

local POPUP_FN_PATCH = [[
  local render_popup_image = function(image)
    if popup_window ~= nil then
      if vim.api.nvim_win_is_valid(popup_window) then
        if popup_image_id == image.id then
          return
        end
        close_popup()
      else
        popup_window = nil
        popup_image = nil
        popup_image_id = nil
      end
    end

    local term_size = utils.term.get_size()
    if not term_size then
      return
    end
    local width, height = utils.math.adjust_to_aspect_ratio(
      term_size,
      image.image_width,
      image.image_height,
      math.floor(term_size.screen_cols / 2),
      0
    )
    local win_config = {
      relative = "cursor",
      row = 1,
      col = 0,
      width = width,
      height = height,
      style = "minimal",
      border = "single",
    }
    local buf = vim.api.nvim_create_buf(false, true)
    vim.bo[buf].filetype = "image_nvim_popup"
    local win = vim.api.nvim_open_win(buf, false, win_config)
    popup_window = win
    popup_image = image
    popup_image_id = image.id

    image.ignore_global_max_size = true
    image.window = win
    image.buffer = buf

    vim.defer_fn(function()
      if vim.api.nvim_win_is_valid(win) and popup_window == win then
        local win_info = vim.fn.getwininfo(win)[1]
        if win_info and win_info.wincol > 0 then
          image:render({
            x = 0,
            y = 0,
            width = width,
            height = height,
          })
        end
      end
    end, 10)
  end
]]

local RENDER_GUARD_OLD = [[
  local render = function(ctx, target_window, target_buffer)
    if not ctx.state.enabled then return end
]]

local RENDER_GUARD_NEW = [[
  local render = function(ctx, target_window, target_buffer)
    if not ctx.state.enabled then return end
    if ctx.options.clear_in_insert_mode and vim.fn.mode():match("^[iR]") then
      close_popup()
      return
    end
]]

local function patch_source(source)
  local render_start = source:find(RENDER_GUARD_OLD, 1, true)
  if not render_start then
    return nil
  end
  source = source:sub(1, render_start - 1)
    .. RENDER_GUARD_NEW
    .. source:sub(render_start + #RENDER_GUARD_OLD)

  local header_start = source:find(POPUP_HEADER, 1, true)
  if not header_start then
    return nil
  end
  source = source:sub(1, header_start - 1)
    .. POPUP_HEADER_PATCH
    .. source:sub(header_start + #POPUP_HEADER)

  local fn_start = source:find("  local render_popup_image = function(image)", 1, true)
  local fn_finish = source:find("  local render_image = function(ctx, item, image)", 1, true)
  if not fn_start or not fn_finish or fn_finish <= fn_start then
    return nil
  end
  return source:sub(1, fn_start - 1) .. POPUP_FN_PATCH .. "\n" .. source:sub(fn_finish)
end

function M.apply()
  if package.preload["image/utils/document"] or package.loaded["image/utils/document"] then
    return
  end

  local path = vim.api.nvim_get_runtime_file("lua/image/utils/document.lua", false)[1]
  if not path then
    return
  end
  local file = io.open(path, "r")
  if not file then
    return
  end
  local source = file:read("*a")
  file:close()

  local patched = patch_source(source)
  if not patched then
    vim.notify("image.nvim popup fix: document.lua 结构已变化，跳过补丁", vim.log.levels.WARN)
    return
  end

  local chunk, err = load(patched, "@" .. path)
  if not chunk then
    vim.notify("image.nvim popup fix: 补丁编译失败: " .. tostring(err), vim.log.levels.WARN)
    return
  end
  package.preload["image/utils/document"] = chunk
end

return M
