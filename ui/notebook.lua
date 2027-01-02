--
-- Minimal immediate-mode notebook UI.  It intentionally avoids a GUI
-- dependency for the first milestone: cells, tabs, a tiny text editor, and a
-- real 3D viewport are enough to validate the architecture.
--
local Plot = require("ui.plot")
local Surface = require("ui.surface")
local Widgets = require("ui.widgets")
local Scroll = require("ui.scroll")
local Math = require("notebook.math")
local Search = require("notebook.search")
local NotebookModel = require("notebook.model")
local Theme = require("ui.theme")
local Markdown = require("notebook.markdown")
local Format = require("notebook.format")
local Types = require("notebook.lsp.types")
local Highlight = require("ui.highlight")
local LSP = require("notebook.editor_text")
local MathEngine = require("notebook.math.engine")
local Extensions = require("extensions")

local UI = {}
UI.__index = UI

local function cell_label(index)
  return string.format("In [%d]", index)
end

local function split_lines(text)
  local lines = {}
  if text == nil or text == "" then
    return { "" }
  end
  for line in (text .. "\n"):gmatch("(.-)\n") do
    lines[#lines + 1] = line
  end
  return lines
end

local function inside(x, y, rect)
  return x >= rect.x and x <= rect.x + rect.w and
         y >= rect.y and y <= rect.y + rect.h
end

local function text(pass, font, value, x, y, color, scale, align)
  color = Theme.map(color)
  pass:setFont(font)
  pass:setColor(color[1], color[2], color[3], color[4] or 1)
  pass:text(value, x, y, 0, scale or 1, 0, 0, 1, 0, 0,
    align or "left", "top")
end

local function text_raw(pass, font, value, x, y, color, scale, align)
  pass:setFont(font)
  pass:setColor(color[1], color[2], color[3], color[4] or 1)
  pass:text(value, x, y, 0, scale or 1, 0, 0, 1, 0, 0,
    align or "left", "top")
end

local function stroke(pass, x1, y1, x2, y2, thickness, color)
  local dx, dy = x2 - x1, y2 - y1
  local length = math.sqrt(dx * dx + dy * dy)
  pass:setColor(color[1], color[2], color[3], color[4] or 1)
  pass:plane((x1 + x2) / 2, (y1 + y2) / 2, 0, length, thickness,
    math.atan2(dy, dx), 0, 0, 1)
end

local function box(pass, x, y, w, h, color)
  color = Theme.map(color)
  pass:setColor(color[1], color[2], color[3], color[4] or 1)
  pass:plane(x + w / 2, y + h / 2, 0, w, h)
end

local function box_raw(pass, x, y, w, h, color)
  pass:setColor(color[1], color[2], color[3], color[4] or 1)
  pass:plane(x + w / 2, y + h / 2, 0, w, h)
end

local function shorten(value, limit)
  value = tostring(value)
  if #value <= limit then return value end
  return value:sub(1, limit - 1) .. "…"
end

local TOKEN_COLORS = {
  keyword = { 0.78, 0.62, 1, 1 },
  string = { 0.55, 0.85, 0.62, 1 },
  number = { 0.95, 0.72, 0.45, 1 },
  comment = { 0.48, 0.54, 0.62, 1 },
  identifier = { 0.86, 0.88, 0.94, 1 },
  operator = { 0.62, 0.72, 0.86, 1 },
  space = { 0.86, 0.88, 0.94, 1 },
}

local LIGHT_TOKEN_COLORS = {
  keyword = { 0.42, 0.18, 0.72, 1 },
  string = { 0.02, 0.42, 0.22, 1 },
  number = { 0.68, 0.32, 0.02, 1 },
  comment = { 0.40, 0.44, 0.50, 1 },
  identifier = { 0.10, 0.12, 0.16, 1 },
  operator = { 0.16, 0.32, 0.62, 1 },
  space = { 0.10, 0.12, 0.16, 1 },
}

local function draw_code_line(pass, font, line, x, y, scale)
  local cursor = x
  local palette = Theme.mode == "light" and LIGHT_TOKEN_COLORS or TOKEN_COLORS
  for _, token in ipairs(Highlight.line(line)) do
    local color = palette[token.kind] or palette.identifier
    text_raw(pass, font, token.text, cursor, y, color, scale)
    cursor = cursor + font:getWidth(token.text) * scale
  end
end

local function math_width(font, node, scale)
  if node.kind == "text" then return font:getWidth(node.text or "") * scale end
  local prefix = font:getWidth(node.prefix or "") * scale
  local suffix = font:getWidth(node.suffix or "") * scale
  local width = math.max(math_width(font, node.numerator, scale * 0.8),
    math_width(font, node.denominator, scale * 0.8))
  return prefix + width + suffix
end

local function draw_math(pass, font, node, x, y, scale, color)
  if node.kind == "text" then
    text(pass, font, node.text, x, y, color, scale)
    return
  end
  local prefix_width = font:getWidth(node.prefix or "") * scale
  local width = math.max(math_width(font, node.numerator, scale * 0.8),
    math_width(font, node.denominator, scale * 0.8))
  local left = x + prefix_width + width / 2
  draw_math(pass, font, node.numerator, left, y - 7 * scale,
    scale * 0.8, color)
  box(pass, left - width / 2, y + 1, width, 1.5, color)
  draw_math(pass, font, node.denominator, left, y + 4 * scale,
    scale * 0.8, color)
  text(pass, font, node.suffix or "", x + prefix_width + width, y, color, scale)
end

function UI.new(app)
  return setmetatable({
    app = app,
    scroll = 0,
    max_scroll = 0,
    rects = {},
    source_rects = {},
    nvim_rect = nil,
    suppress_nvim_open = false,
    suppress_textinput_until = 0,
    tabs = {},
    buttons = {},
    extension_passes = {},
    surfaces = {},
    scene_rects = {},
    widget_rects = {},
    output_rects = {},
    output_toggle_rects = {},
    focused_output_cell = nil,
    widget_drag = nil,
    drag = nil,
    focused_surface = nil,
    focused_widget = nil,
    scroll_to_selected = true,
    last_active = nil,
    heading_rects = {},
    show_extensions = false,
    extension_rects = {},
    math_layout_cache = {},
    source_lines_cache = {},
    output_lines_cache = {},
    diagnostic_cache = {},
    show_outline = false,
    outline_rects = {},
    outline_query = "",
    outline_selected = 1,
    outline_offset = 0,
    outline_matches = {},
    show_help = false,
    show_find = false,
    show_global_find = false,
    global_find_query = "",
    global_find_results = {},
    global_find_total = 0,
    global_find_selected = 1,
    global_find_case_sensitive = false,
    global_find_whole_word = false,
    global_find_regex = false,
    global_find_error = nil,
    global_find_rects = {},
    global_find_offset = 0,
    global_find_kind = "all",
    show_replace = false,
    show_graph = false,
    graph_rects = {},
    show_tags = false,
    tag_rects = {},
    tag_query = "",
    tag_selected = 1,
    tag_offset = 0,
    tag_entries = {},
    show_timing = false,
    replace_find = "",
    replace_with = "",
    replace_phase = "find",
    replace_count = nil,
    replace_case_sensitive = false,
    replace_whole_word = false,
    replace_regex = false,
    replace_error = nil,
    replace_cell_only = false,
    find_query = "",
    find_results = {},
    find_total = 0,
    find_selected = 1,
    find_case_sensitive = false,
    find_whole_word = false,
    find_regex = false,
    find_error = nil,
    find_cell_only = false,
    find_rects = {},
    find_offset = 0,
    find_kind = "all",
    link_rects = {},
    task_rects = {},
    show_palette = false,
    palette_rects = {},
    palette_query = "",
    palette_selected = 1,
    palette_offset = 0,
    recent_palette_commands = {},
    completion = nil,
    completion_rects = {},
    show_tree = false,
    hover = nil,
    vim_visual = false,
    vim_anchor = nil,
    vim_yank = nil,
    vim_registers = {},
    vim_register = '"',
    vim_pending_register = false,
    vim_pending = nil,
    vim_text_object = nil,
    vim_recording = nil,
    vim_macros = {},
    vim_last_macro = nil,
    vim_replaying = false,
    vim_marks = {},
    vim_pending_mark = nil,
    vim_last_change = nil,
    nav_repeat = nil,
    vim_char_visual = false,
    vim_char_anchor = nil,
    vim_char_yank = nil,
    vim_command = nil,
    vim_search = nil,
    vim_last_search = nil,
    tree_rects = {},
    tree_items = {},
    tree_query = "",
    tree_selected = 1,
    tree_offset = 0,
    rename_prompt = nil,
    folder_prompt = nil,
    confirm_delete = nil,
    close_prompt = nil,
    symbol_prompt = nil,
    show_cell_prompt = false,
    cell_prompt = "",
    cell_prompt_kind = "cell",
    zen_mode = false,
    show_history = false,
    history_items = {},
    history_selected = 1,
    show_stats = false,
    stats = nil,
    vim_normal = app.vim_mode,
    vim_scope = app.vim_mode and "notebook" or "insert",
  }, UI)
end

function UI:draw(pass, logical_width, logical_height)
  local app = self.app
  local width, height = pass:getDimensions()
  width = logical_width or width
  height = logical_height or height
  self.width, self.height = width, height

  -- Full-resolution canvas, logical UI coordinates.  LÖVR fonts are SDFs, so
  -- scaling the projection keeps glyphs sharp instead of upscaling a bitmap.
  local projection = mat4():orthographic(0, width, 0, height, -1, 1)
  pass:setViewPose(1, mat4():identity())
  pass:setProjection(projection)
  pass:setDepthTest()

  if app.show_nvim and app.nvim_view and not app.nvim_inline then
    app.nvim_view:draw(pass, 44, 18, width - 56, height - 36,
      app.ui_scale or 1)
    text(pass, app.font, "F10 save   F5 save+run   F9 discard",
      width - 12, 2, { 0.35, 0.38, 0.46, 1 }, 0.6, "right")
    self:draw_nvim_delete_prompt(pass, width, height)
    return {}
  end

  local light = Theme.mode == "light"
  local alpha = Theme.opacity or 1
  local background = light and { 0, 0, 0, alpha } or
    { 0.055, 0.06, 0.08, alpha }
  box(pass, 0, 0, width, height, background)
  self.tabs = {}
  self.buttons = {}
  self.extension_passes = {}
  self.scene_rects = {}
  self.widget_rects = {}
  self.output_rects = {}
  self.output_toggle_rects = {}
  if not self.zen_mode then
  box(pass, 0, 0, width, 40,
    light and { 0, 0, 0, alpha } or { 0.08, 0.09, 0.12, alpha })

  -- Tabs are notebook titles, derived from the first markdown `#` heading.
  local tab_x = 12
  for index, notebook in ipairs(app.notebooks) do
    local label = notebook:title()
    local tab_w = math.max(92, math.min(240,
      app.font:getWidth(label) * 0.76 + 24))
    local active = index == app.active
    box(pass, tab_x, 7, tab_w, 26,
      active and { 0.18, 0.22, 0.32, 1 } or { 0.11, 0.12, 0.16, 1 })
    text(pass, app.font, label, tab_x + 10, 12,
      active and { 0.95, 0.96, 1, 1 } or { 0.55, 0.6, 0.7, 1 }, 0.76)
    self.tabs[#self.tabs + 1] = { x = tab_x, y = 7, w = tab_w, h = 26,
      index = index }
    tab_x = tab_x + tab_w + 6
  end

  -- Compact icon buttons.
  local run_x = width - 42
  box(pass, run_x, 7, 30, 26, { 0.18, 0.42, 0.30, 1 })
  stroke(pass, run_x + 10, 12, run_x + 10, 28, 2, { 0.92, 1, 0.94, 1 })
  stroke(pass, run_x + 10, 12, run_x + 20, 20, 2, { 0.92, 1, 0.94, 1 })
  stroke(pass, run_x + 20, 20, run_x + 10, 28, 2, { 0.92, 1, 0.94, 1 })
  self.buttons.run = { x = run_x, y = 7, w = 30, h = 26 }
  local add_x = run_x - 36
  box(pass, add_x, 7, 30, 26, { 0.15, 0.18, 0.25, 1 })
  stroke(pass, add_x + 15, 14, add_x + 15, 26, 2, { 0.82, 0.88, 1, 1 })
  stroke(pass, add_x + 9, 20, add_x + 21, 20, 2, { 0.82, 0.88, 1, 1 })
  self.buttons.add = { x = add_x, y = 7, w = 30, h = 26 }
  end

  local notebook = app:notebook()
  if self.last_active ~= notebook.active then
    self.last_active = notebook.active
    self.scroll_to_selected = true
  end
  local content_top = self.zen_mode and 12 or 52
  local y = content_top - self.scroll
  self.rects = {}
  self.source_rects = {}
  self.nvim_rect = nil
  self.link_rects = {}
  self.task_rects = {}
  local content_height = 0

  local visible = {}
  local hide_until = nil
  for index, cell in ipairs(notebook.cells) do
    local level = NotebookModel.heading_level(cell)
    if hide_until and level and level <= hide_until then hide_until = nil end
    if not hide_until then visible[#visible + 1] = index end
    if cell.collapsed and level then hide_until = level end
  end

  for _, index in ipairs(visible) do
    local cell = notebook.cells[index]
    cell._index = index
    local source_lines = self.source_lines_cache[cell.source]
    if source_lines == nil then
      source_lines = split_lines(cell.source)
      self.source_lines_cache[cell.source] = source_lines
      if #self.source_lines_cache > 1024 then self.source_lines_cache = {} end
    end
    local layout_key = (cell.source or "") .. "|" .. tostring(width) .. "|" ..
      cell.kind
    local cached_layout = cell._source_layout
    local math_layouts, source_height
    if cached_layout and cached_layout.key == layout_key then
      math_layouts = cached_layout.math_layouts
      source_height = cached_layout.source_height
    else
      math_layouts = {}
      source_height = 0
    for line_index, source_line in ipairs(source_lines) do
      local expression = cell.kind == "markdown" and
        source_line:match("^%$%$(.-)%$%$$")
      if expression and not source_line:find("\\begin{matrix}", 1, true) then
        local cache_key = expression .. "|" .. tostring(width) .. "|" ..
          tostring(app.math_font)
        local result = self.math_layout_cache[cache_key]
        if result == nil then
          result = MathEngine.typeset(expression, {
            font = app.math_font, scale = 1.1, display = true,
            max_width = width - 100,
            fonts = { bold = app.math_bold, italic = app.math_italic },
          })
          self.math_layout_cache[cache_key] = result or false
          if #self.math_layout_cache > 512 then self.math_layout_cache = {} end
        end
        if result == false then result = nil end
        if result then
          math_layouts[line_index] = result
          source_height = source_height + result.h + 10
        else
          source_height = source_height + 21
        end
      else
        source_height = source_height +
          (Math.display_fraction(source_line) and 56 or
            (Math.display_matrix(source_line) and 90 or
            (Math.display_root(source_line) and 44 or 21)))
      end
    end
    source_height = math.max(21, source_height)
      cell._source_layout = { key = layout_key,
        math_layouts = math_layouts, source_height = source_height }
    end
    local widget_height = Widgets.height(cell.widgets)
    local output_lines = {}
    if cell.output ~= "" then
      output_lines = self.output_lines_cache[cell.output]
      if output_lines == nil then
        output_lines = split_lines(cell.output)
        self.output_lines_cache[cell.output] = output_lines
        if #self.output_lines_cache > 512 then self.output_lines_cache = {} end
      end
    end
    local shown_lines, total_lines = NotebookModel.output_lines_shown(cell)
    local output_has_toggle = total_lines > 6
    local output_height = 0
    if total_lines > 0 then
      output_height = shown_lines * 19 + 14 +
        (output_has_toggle and 20 or 0)
    end
    local scene_height = 0
    if type(cell.scene) == "table" and cell.scene.type == "luaplotlib" then
      -- A polar frame is circular and needs the extra vertical room that a
      -- wide Cartesian plot does not.
      scene_height = cell.scene.orientation == "polar" and 300 or 230
    elseif type(cell.scene) == "table" and cell.scene.type == "molecule" then
      scene_height = 320
    elseif cell.scene then
      scene_height = 170
    end
    local diagnostic
    if cell.kind == "code" then
      diagnostic = self.diagnostic_cache[cell.source]
      if diagnostic == nil then
        diagnostic = self.app:server_diagnostic(cell) or
          LSP.diagnostics(cell.source) or false
        self.diagnostic_cache[cell.source] = diagnostic
        if #self.diagnostic_cache > 512 then self.diagnostic_cache = {} end
      end
      if diagnostic == false then diagnostic = nil end
    end
    local diagnostic_height = diagnostic and 18 or 0
    local cell_height = 12 + source_height + widget_height +
      output_height + scene_height + diagnostic_height + 10
    self.rects[index] = { x = 20, y = y, w = width - 40, h = cell_height }
    content_height = content_height + cell_height + 10

    if y + cell_height > 55 and y < height - 10 then
      local selected = index == notebook.active
      local cell_scoped = selected and (not app.vim_mode or
        self.vim_scope == "cell")
      local in_visual = self.vim_visual and self.vim_anchor and
        index >= math.min(self.vim_anchor, notebook.active) and
        index <= math.max(self.vim_anchor, notebook.active)
      local fill
      if in_visual then
        fill = { 0.13, 0.16, 0.24, 1 }
      elseif light then
        -- White cells with a subtle translucent blend; selection is indicated
        -- by the accent rail, not a different background.
        fill = { 0, 0, 0, 0 }
      else
        fill = { 0.075, 0.085, 0.11, 1 }
      end
      box(pass, 20, y, width - 40, cell_height, fill)
      if selected then
        local accent = cell_scoped and { 0.30, 0.82, 1, 1 } or
          { 0.28, 0.42, 0.64, 1 }
        box(pass, 20, y, 4, cell_height, accent)
        local border = cell_scoped and { 0.30, 0.82, 1, 0.95 } or
          { 0.25, 0.37, 0.55, 0.8 }
        local thickness = cell_scoped and 2 or 1
        box(pass, 20, y, width - 40, thickness, border)
        box(pass, 20, y + cell_height - thickness, width - 40, thickness,
          border)
        box(pass, width - 20 - thickness, y, thickness, cell_height, border)
      end
      local output_focused = self.focused_output_cell == index
      if output_focused then
        local border = { 0.35, 0.78, 0.95, 1 }
        box(pass, 20, y, width - 40, 2, border)
        box(pass, 20, y + cell_height - 2, width - 40, 2, border)
        box(pass, width - 22, y, 2, cell_height, border)
      end
      local kind_color = cell.kind == "markdown" and
        { 0.7, 0.65, 0.95, 1 } or { 0.45, 0.75, 0.95, 1 }
      local heading = NotebookModel.heading_level(cell)
      if heading then
        text(pass, app.font, cell.collapsed and "▸" or "▾", 25, y + 5,
          { 0.7, 0.8, 1, 1 }, 0.8)
        self.heading_rects[index] = { x = 20, y = y, w = width - 40, h = 24 }
      end

      local source_y = y + 6
      cell._source_y = source_y
      self.source_rects[index] = { x = 24, y = source_y, w = width - 48,
        h = source_height + 2 }
      local source_color = cell.kind == "markdown" and
        { 0.75, 0.78, 0.9, 1 } or { 0.86, 0.88, 0.94, 1 }
      local char_a, char_b
      if self.vim_char_visual and self.vim_char_anchor and
         index == notebook.active and cell.kind == "code" then
        char_a = math.min(self.vim_char_anchor, cell.cursor or 1)
        char_b = math.max(self.vim_char_anchor, cell.cursor or 1)
      end
      local preview = cell.kind == "markdown" and not selected
      local footnotes
      if preview and cell.source and cell.source:find("[^", 1, true) then
        footnotes = Markdown.footnote_context(cell.source)
      end
      local line_tops = {}
      local line_y = source_y
      for line_index = 1, #source_lines do
        line_tops[line_index] = line_y
        local raw_display = source_lines[line_index]
        local display = preview and
          Markdown.preview(raw_display, footnotes) or raw_display
        local engine_layout = math_layouts[line_index]
        local display_fraction = cell.kind == "markdown" and
          Math.display_fraction(raw_display)
        local display_matrix = cell.kind == "markdown" and
          Math.display_matrix(raw_display)
        local display_root = cell.kind == "markdown" and
          Math.display_root(raw_display)
        local display_math = cell.kind == "markdown" and
          Math.display(raw_display)
        if engine_layout then
          MathEngine.draw(pass, engine_layout.box,
            width / 2 - engine_layout.box.w / 2,
            line_y + engine_layout.box.h, { 0.88, 0.9, 1, 1 })
          line_y = line_y + engine_layout.h + 10
        elseif display_fraction then
          local total = math_width(app.title_font, display_fraction, 1.2)
          draw_math(pass, app.title_font, display_fraction,
            width / 2 - total / 2, line_y + 22, 1.2,
            { 0.88, 0.9, 1, 1 })
          line_y = line_y + 56
        elseif display_matrix then
          local columns = 0
          for _, row in ipairs(display_matrix) do
            columns = math.max(columns, #row)
          end
          local column_widths = {}
          for column = 1, columns do column_widths[column] = 60 end
          for _, row in ipairs(display_matrix) do
            for column = 1, columns do
              column_widths[column] = math.max(column_widths[column],
                app.title_font:getWidth(row[column] or "") * 0.8 + 24)
            end
          end
          local total_w = 0
          for column = 1, columns do total_w = total_w + column_widths[column] end
          local left = width / 2 - total_w / 2
          local matrix_h = #display_matrix * 28
          box(pass, left - 14, line_y + 4, 2, matrix_h,
            { 0.65, 0.72, 0.9, 1 })
          box(pass, left + total_w + 12, line_y + 4, 2, matrix_h,
            { 0.65, 0.72, 0.9, 1 })
          for row_index, row in ipairs(display_matrix) do
            local column_x = left
            for column = 1, columns do
              local cell_center = column_x + column_widths[column] / 2
              text(pass, app.title_font, row[column] or "", cell_center,
                line_y + 8 + (row_index - 1) * 28,
                { 0.88, 0.9, 1, 1 }, 0.8, "center")
              column_x = column_x + column_widths[column]
            end
          end
          line_y = line_y + 90
        elseif display_root then
          local body_w = app.title_font:getWidth(display_root) * 0.9
          local rad_w = 18
          local total_w = rad_w + body_w + 10
          local left = width / 2 - total_w / 2
          local top = line_y + 12
          local bottom = line_y + 34
          stroke(pass, left, top + 10, left + 6, bottom, 2,
            { 0.8, 0.86, 1, 1 })
          stroke(pass, left + 6, bottom, left + rad_w, top, 2,
            { 0.8, 0.86, 1, 1 })
          stroke(pass, left + rad_w, top, left + total_w, top, 1.5,
            { 0.8, 0.86, 1, 1 })
          text(pass, app.title_font, display_root, left + rad_w + 5,
            line_y + 12, { 0.88, 0.9, 1, 1 }, 0.9)
          line_y = line_y + 44
        elseif display_math then
          text(pass, app.title_font, display_math, width / 2, line_y,
            { 0.88, 0.9, 1, 1 }, 0.8, "center")
          line_y = line_y + 21
        elseif cell.kind == "markdown" then
          local x = 36
          local heading_preview = preview and raw_display:match("^%s*#")
          local wiki_target = raw_display:match("%[%[([^%]]+)%]%]")
          local text_color = wiki_target and { 0.45, 0.72, 1, 1 } or
            (heading_preview and { 0.88, 0.92, 1, 1 } or source_color)
          local text_scale = heading_preview and 0.98 or 0.86
          if preview and raw_display:match("^%s*[-*+]%s+%[[ xX]%]") then
            local indent = display:match("^(%s*)") or ""
            local marker_x = x + app.font:getWidth(indent) * text_scale
            self.task_rects[#self.task_rects + 1] = {
              x = marker_x - 3, y = line_y - 2,
              w = app.font:getWidth("[x]") * text_scale + 8,
              h = 22, cell = index, line = line_index,
            }
          end
          for _, segment in ipairs(Math.segments(display)) do
            local line_font = segment.math and (app.math_font or app.font) or
              app.font
            text(pass, line_font, segment.text, x, line_y, text_color,
              text_scale)
            x = x + line_font:getWidth(segment.text) * text_scale
          end
          if wiki_target then
            local start_at = display:find(wiki_target, 1, true)
            local prefix = start_at and display:sub(1, start_at - 1) or ""
            self.link_rects[#self.link_rects + 1] = {
              x = 36 + app.font:getWidth(prefix) * text_scale,
              y = line_y - 2,
              w = app.font:getWidth(wiki_target) * text_scale + 4,
              h = 22, target = wiki_target,
            }
          end
          line_y = line_y + 21
        else
          if char_a then
            local line_start = 0
            for previous = 1, line_index - 1 do
              line_start = line_start + #source_lines[previous] + 1
            end
            local line_end = line_start + #display
            local from = math.max(char_a, line_start + 1)
            local to = math.min(char_b, line_end + 1)
            if from < to then
              local prefix = display:sub(1, from - line_start - 1)
              local selected = display:sub(from - line_start,
                to - line_start - 1)
              local select_x = 36 + app.font:getWidth(prefix) * 0.86
              box(pass, select_x, line_y, app.font:getWidth(selected) * 0.86,
                18, { 0.18, 0.32, 0.52, 1 })
            end
          end
          draw_code_line(pass, app.font, display, 36, line_y, 0.86)
          line_y = line_y + 21
        end
      end
      local first_line = source_lines[1] or ""
      local label_x = 36 + app.font:getWidth(first_line) * 0.86 + 8
      label_x = math.min(width - 52, label_x)
      text(pass, app.font, tostring(index), label_x, source_y,
        cell.running and { 0.95, 0.75, 0.35, 1 } or
        (cell_scoped and { 0.30, 0.82, 1, 1 } or kind_color), 0.6)
      if self.show_timing and cell.elapsed then
        local timing = Format.duration(cell.elapsed)
        if timing then
          text(pass, app.font, timing, width - 30, y + 5,
            light and { 0.38, 0.44, 0.52, 1 } or
            { 0.45, 0.55, 0.68, 1 }, 0.6, "right")
        end
      end

      if selected and (cell.kind == "code" or cell.kind == "markdown") and
         (not app.vim_mode or self.vim_scope ~= "notebook") then
        local cursor_pos = cell.cursor or (#cell.source + 1)
        local line_start = 0
        local cursor_line = 1
        for candidate = 1, #source_lines do
          local line_length = #source_lines[candidate]
          if cursor_pos <= line_start + line_length + 1 then
            cursor_line = candidate
            break
          end
          line_start = line_start + line_length + 1
        end
        local cursor_text = source_lines[cursor_line] or ""
        local simple_cursor_line = cell.kind == "code" or
          not (cursor_text:match("^%s*%$%$") or
            Math.display_fraction(cursor_text) or
            Math.display_matrix(cursor_text) or
            Math.display_root(cursor_text))
        if simple_cursor_line then
          local offset = math.max(0, math.min(#cursor_text,
            cursor_pos - line_start - 1))
          local cursor_x = 36 + app.font:getWidth(
            cursor_text:sub(1, offset)) * 0.86
          local cursor_y = (line_tops[cursor_line] or
            (source_y + (cursor_line - 1) * 21)) + 2
          local normal_mode = app.vim_mode and self.vim_normal
          if normal_mode then
            local next_char = cursor_text:sub(offset + 1, offset + 1)
            local char_width = next_char ~= "" and
              app.font:getWidth(next_char) * 0.86 or 9
            box(pass, cursor_x + 1, cursor_y, math.max(8, char_width), 18,
              { 0.35, 0.62, 0.95, 0.55 })
          else
            box(pass, cursor_x + 2, cursor_y, 2, 18, { 0.4, 0.75, 1, 1 })
          end
        end
      end

      if diagnostic then
        text(pass, app.font, "syntax: " .. diagnostic.message, 36,
          source_y + source_height + 2, { 0.95, 0.55, 0.55, 1 }, 0.64)
      end
      local widget_y = source_y + source_height + 2 + diagnostic_height
      if #(cell.widgets or {}) > 0 then
        local height, controls = Widgets.draw(pass, app.font, cell.widgets,
          34, widget_y, width - 68,
          self.app.qa_screenshot and 1 or lovr.timer.getTime(),
          self.app.ui_scale)
        for _, control in ipairs(controls) do
          control.cell = index
        end
        self.widget_rects[index] = controls
      end
      local output_y = source_y + source_height + widget_height + 6
      if total_lines > 0 then
        self.output_rects[index] = { x = 34, y = output_y - 3,
          w = width - 68, h = output_height }
        if light then
          box_raw(pass, 34, output_y - 3, width - 68, output_height,
            { 0.94, 0.95, 0.97, 1 })
        else
          box(pass, 34, output_y - 3, width - 68, output_height,
            { 0.04, 0.05, 0.07, 1 })
        end
        local output_text_y = output_y
        if output_has_toggle then
          self.output_toggle_rects[index] = { x = 34, y = output_y - 3,
            w = width - 68, h = 20 }
          text(pass, app.font,
            string.format("%d output lines", total_lines), 42, output_y + 1,
            { 0.55, 0.63, 0.76, 1 }, 0.6)
          text(pass, app.font,
            cell.output_expanded and "collapse ▴" or "show all ▾",
            width - 42, output_y + 1,
            { 0.38, 0.72, 0.95, 1 }, 0.6, "right")
          output_text_y = output_y + 20
        end
        local output_color = cell.error and
          (light and { 0.65, 0.10, 0.12, 1 } or { 1, 0.45, 0.45, 1 }) or
          (light and { 0.10, 0.40, 0.22, 1 } or { 0.55, 0.9, 0.65, 1 })
        for line_index = 1, shown_lines do
          if light then
            text_raw(pass, app.font, output_lines[line_index], 42,
              output_text_y + (line_index - 1) * 19, output_color, 0.78)
          else
            text(pass, app.font, output_lines[line_index], 42,
              output_text_y + (line_index - 1) * 19, output_color, 0.78)
          end
        end
        output_y = output_y + output_height + 4
      end

      if type(cell.scene) == "table" and cell.scene.type == "luaplotlib" then
        local ok, err = pcall(Plot.draw, pass, app.font, cell.scene, 34,
          output_y, width - 68, scene_height)
        if not ok then
          cell.error = "scene: " .. tostring(err)
          text(pass, app.font, tostring(err), 42, output_y + 8,
            light and { 0.65, 0.1, 0.12, 1 } or { 1, 0.45, 0.45, 1 }, 0.72)
        end
      elseif cell.scene then
        local ok, err = pcall(self.draw_scene, self, pass, 34, output_y,
          width - 68, scene_height, cell)
        if not ok then
          cell.error = "scene: " .. tostring(err)
          text(pass, app.font, tostring(err), 42, output_y + 8,
            light and { 0.65, 0.1, 0.12, 1 } or { 1, 0.45, 0.45, 1 }, 0.72)
        end
      end
    end
    y = y + cell_height + 10
  end

  -- Content height is independent of the current scroll offset.  Deriving it
  -- from the shifted bottom made max_scroll shrink as the view scrolled, which
  -- produced visible oscillation on tall final cells.
  local total = Scroll.max_scroll(content_height, height, content_top)
  self.max_scroll = total

  -- Auto-scroll exactly once when the selected cell changes.  Doing this
  -- every frame caused an oscillation when the selected cell was taller than
  -- the viewport.
  if self.scroll_to_selected then
    local selected_rect = self.rects[notebook.active]
    if selected_rect then
      local top = 60
      local bottom = height - 38
      self.scroll = Scroll.target_scroll(self.scroll, selected_rect.y,
        selected_rect.h, height, content_height, content_top, self.zen_mode)
    end
    self.scroll_to_selected = false
  end
  if self.scroll > total then self.scroll = total end

  -- Status/footer.
  box(pass, 0, height - 28, width, 28, { 0.075, 0.085, 0.11, 1 })
  if not self.zen_mode then
    local vim_label
    if not app.vim_mode then vim_label = "EDITING"
    elseif not self.vim_normal then vim_label = "VIM INSERT"
    elseif self.vim_scope == "notebook" then vim_label = "VIM NOTEBOOK"
    else vim_label = "VIM CELL" end
    text(pass, app.font, vim_label, width - 160, height - 22,
      { 0.55, 0.7, 0.85, 1 }, 0.66)
    text(pass, app.font, app.status, 16, height - 22,
      { 0.6, 0.68, 0.82, 1 }, 0.72)
    text(pass, app.font, "F5 run   F6 save   F7 load   Tab indent   Up/Down cell",
      width - 470, height - 22, { 0.45, 0.5, 0.62, 1 }, 0.65)
  end
  self:draw_completion(pass, width, height)
  self:draw_hover(pass, width, height)
  self:draw_tree(pass, width, height)
  self:draw_rename(pass, width, height)
  self:draw_confirm(pass, width, height)
  self:draw_close_prompt(pass, width, height)
  self:draw_cell_prompt(pass, width, height)
  self:draw_symbol_prompt(pass, width, height)
  self:draw_outline(pass, width, height)
  self:draw_history(pass, width, height)
  self:draw_stats(pass, width, height)
  self:draw_extension_browser(pass, width, height)
  self:draw_replace(pass, width, height)
  self:draw_find(pass, width, height)
  self:draw_global_find(pass, width, height)
  self:draw_graph(pass, width, height)
  self:draw_tags(pass, width, height)
  self:draw_help(pass, width, height)
  self:draw_palette(pass, width, height)
  self:draw_nvim_inline(pass, width, height)
  if self.vim_command ~= nil or self.vim_search ~= nil then
    box(pass, 0, height - 32, width, 32, { 0.03, 0.04, 0.06, 1 })
    local prefix = self.vim_search ~= nil and "/" or ":"
    local value = self.vim_search ~= nil and self.vim_search or self.vim_command
    text(pass, app.font, prefix .. value .. "|", 16, height - 25,
      { 0.85, 0.92, 1, 1 }, 0.74)
  end
  return self.extension_passes
end

local PALETTE_PAGE_ROWS = 12

local function palette_offset_for(selected, count)
  local max_offset = math.max(0, count - PALETTE_PAGE_ROWS)
  local offset = math.floor((selected - 1) / PALETTE_PAGE_ROWS) *
    PALETTE_PAGE_ROWS
  return math.max(0, math.min(max_offset, offset))
end

local function list_offset_for(selected, count, rows)
  local max_offset = math.max(0, count - rows)
  local offset = math.floor((selected - 1) / rows) * rows
  return math.max(0, math.min(max_offset, offset))
end

function UI:palette_commands()
  local commands = {
    { id = "run", label = "Run selected cell  (F5)" },
    { id = "restart-kernel", label = "Restart current kernel" },
    { id = "restart-all-kernels", label = "Restart all kernels  (Ctrl+Alt+K)" },
    { id = "restart-run-all", label = "Restart kernel and run all cells  (Ctrl+Shift+F5)" },
    { id = "clear-outputs", label = "Clear all cell outputs" },
    { id = "clear-cell-output", label = "Clear selected cell output  (Ctrl+Alt+X)" },
    { id = "run-all", label = "Run all code cells" },
    { id = "run-below", label = "Run selected cell and below  (Ctrl+Alt+Enter)" },
    { id = "run-next", label = "Run cell and select next  (Shift+Enter)" },
    { id = "run-insert", label = "Run cell and insert below  (Alt+Enter)" },
    { id = "clear-rerun", label = "Clear output and rerun cell  (Ctrl+Alt+R)" },
    { id = "restart-clear", label = "Restart kernel and clear outputs" },
    { id = "stop-run-all", label = "Stop run-all queue" },
    { id = "run-above", label = "Run selected cell and above  (Ctrl+Alt+Up)" },
    { id = "copy-cell", label = "Copy selected cell source  (Ctrl+Shift+C)" },
    { id = "copy-cell-fence", label = "Copy cell as fenced block" },
    { id = "copy-cell-quote", label = "Copy cell as blockquote" },
    { id = "copy-cell-comment", label = "Copy cell as Lua comment" },
    { id = "copy-cell-bullets", label = "Copy cell as bullet list" },
    { id = "copy-cell-output", label = "Copy cell source with output" },
    { id = "copy-cell-numbered", label = "Copy cell as numbered lines" },
    { id = "copy-cell-json", label = "Copy cell as JSON string" },
    { id = "copy-cell-html-pre", label = "Copy cell as HTML <pre>" },
    { id = "copy-cell-inline", label = "Copy cell as inline code" },
    { id = "copy-cell-trimmed", label = "Copy cell with blank edges trimmed" },
    { id = "copy-line", label = "Copy current line" },
    { id = "cut-line", label = "Cut current line" },
    { id = "copy-line-numbered", label = "Copy current line with number" },
    { id = "copy-line-quote", label = "Copy current line as blockquote" },
    { id = "copy-line-comment", label = "Copy current line as Lua comment" },
    { id = "paste-cell", label = "Paste into selected cell  (Ctrl+V)" },
    { id = "copy-output", label = "Copy selected cell output  (Ctrl+Alt+C)" },
    { id = "export-md", label = "Export notebook as Markdown" },
    { id = "export-html", label = "Export notebook as HTML" },
    { id = "copy-md", label = "Copy notebook as Markdown" },
    { id = "copy-html", label = "Copy notebook as HTML" },
    { id = "copy-code", label = "Copy all code cells" },
    { id = "copy-nb-path", label = "Copy current notebook path" },
    { id = "copy-save-dir", label = "Copy save directory path" },
    { id = "copy-exports-dir", label = "Copy exports directory path" },
    { id = "open-path", label = "Open notebook by path…" },
    { id = "save-as", label = "Save notebook as…" },
    { id = "export-text", label = "Export notebook as plain text" },
    { id = "export-code", label = "Export all code cells as Lua" },
    { id = "recover-autosave", label = "Recover autosaved notebook" },
    { id = "replace", label = "Replace in notebook  (Ctrl+H)" },
    { id = "find-global", label = "Search all open notebooks  (Ctrl+Shift+F)" },
    { id = "graph", label = "Link graph" },
    { id = "tags", label = "Tag index  (Ctrl+T)" },
    { id = "go-to-cell", label = "Go to cell…  (Ctrl+Alt+G)" },
    { id = "go-to-line", label = "Go to line in cell  (Ctrl+Alt+L)" },
    { id = "timing", label = "Toggle execution timing" },
    { id = "output", label = "Toggle long cell output  (Ctrl+Shift+O)" },
    { id = "expand-outputs", label = "Expand all long outputs" },
    { id = "collapse-outputs", label = "Collapse all long outputs" },
    { id = "clear-recent", label = "Clear recent notebooks" },
    { id = "clear-session", label = "Clear restored session" },
    { id = "move-up", label = "Move selected cell up  (Alt+Up)" },
    { id = "move-down", label = "Move selected cell down  (Alt+Down)" },
    { id = "move-top", label = "Move selected cell to top  (Alt+Shift+Home)" },
    { id = "move-bottom", label = "Move selected cell to bottom  (Alt+Shift+End)" },
    { id = "split-cell", label = "Split cell at cursor" },
    { id = "split-blank-lines", label = "Split Markdown cell at blank lines" },
    { id = "split-headings", label = "Split Markdown cell at headings" },
    { id = "split-rules", label = "Split Markdown cell at horizontal rules" },
    { id = "split-blockquotes", label = "Split Markdown cell at blockquotes" },
    { id = "split-lists", label = "Split Markdown cell at lists" },
    { id = "split-tables", label = "Split Markdown cell at tables" },
    { id = "split-fences", label = "Split Markdown cell at code fences" },
    { id = "split-callouts", label = "Split Markdown cell at callouts" },
    { id = "join-cell", label = "Join cell with next" },
    { id = "join-cell-previous", label = "Join cell with previous" },
    { id = "join-adjacent-cells", label = "Join adjacent cells of same kind" },
    { id = "next-code", label = "Select next code cell  (Alt+Shift+J)" },
    { id = "prev-code", label = "Select previous code cell  (Alt+Shift+K)" },
    { id = "first-cell", label = "Select first cell  (Ctrl+Alt+Home)" },
    { id = "last-cell", label = "Select last cell  (Ctrl+Alt+End)" },
    { id = "first-code-cell", label = "Select first code cell" },
    { id = "last-code-cell", label = "Select last code cell" },
    { id = "next-error-cell", label = "Select next error cell  (Ctrl+Alt+E)" },
    { id = "prev-error-cell", label = "Select previous error cell  (Ctrl+Alt+Shift+E)" },
    { id = "next-output-cell", label = "Select next cell with output" },
    { id = "prev-output-cell", label = "Select previous cell with output" },
    { id = "next-scene-cell", label = "Select next cell with a scene" },
    { id = "prev-scene-cell", label = "Select previous cell with a scene" },
    { id = "next-widget-cell", label = "Select next cell with widgets" },
    { id = "prev-widget-cell", label = "Select previous cell with widgets" },
    { id = "next-markdown-cell", label = "Select next Markdown cell" },
    { id = "prev-markdown-cell", label = "Select previous Markdown cell" },
    { id = "next-long-output", label = "Select next cell with long output" },
    { id = "prev-long-output", label = "Select previous cell with long output" },
    { id = "next-running-cell", label = "Select next running cell" },
    { id = "prev-running-cell", label = "Select previous running cell" },
    { id = "next-open-task", label = "Select next open task item" },
    { id = "prev-open-task", label = "Select previous open task item" },
    { id = "next-done-task", label = "Select next completed task item" },
    { id = "prev-done-task", label = "Select previous completed task item" },
    { id = "next-task-item", label = "Select next task item" },
    { id = "prev-task-item", label = "Select previous task item" },
    { id = "cursor-line-start", label = "Move cursor to line start" },
    { id = "cursor-line-end", label = "Move cursor to line end" },
    { id = "cursor-first-nonblank", label = "Move cursor to first non-blank" },
    { id = "cursor-next-word", label = "Move cursor to next word" },
    { id = "cursor-prev-word", label = "Move cursor to previous word" },
    { id = "cursor-cell-start", label = "Move cursor to cell start" },
    { id = "cursor-cell-end", label = "Move cursor to cell end" },
    { id = "cursor-next-line", label = "Move cursor to next line" },
    { id = "cursor-prev-line", label = "Move cursor to previous line" },
    { id = "cursor-next-paragraph", label = "Move cursor to next paragraph" },
    { id = "cursor-prev-paragraph", label = "Move cursor to previous paragraph" },
    { id = "paragraph-duplicate", label = "Duplicate current paragraph" },
    { id = "paragraph-delete", label = "Delete current paragraph" },
    { id = "paragraph-reverse", label = "Reverse cell paragraphs" },
    { id = "paragraph-sort", label = "Sort cell paragraphs" },
    { id = "paragraph-sort-length", label = "Sort paragraphs by length" },
    { id = "paragraph-sort-length-desc", label = "Sort paragraphs by length descending" },
    { id = "paragraph-sort-words", label = "Sort paragraphs by word count" },
    { id = "paragraph-sort-words-desc", label = "Sort paragraphs by word count descending" },
    { id = "paragraph-sort-nocase", label = "Sort paragraphs case-insensitively" },
    { id = "paragraph-dedupe", label = "Remove duplicate paragraphs" },
    { id = "paragraph-up", label = "Move current paragraph up" },
    { id = "paragraph-down", label = "Move current paragraph down" },
    { id = "paragraph-merge-next", label = "Merge paragraph with next" },
    { id = "paragraph-merge-prev", label = "Merge paragraph with previous" },
    { id = "paragraph-merge-all", label = "Merge all paragraphs" },
    { id = "paragraph-note", label = "Convert paragraph to note callout" },
    { id = "paragraph-tip", label = "Convert paragraph to tip callout" },
    { id = "paragraph-important", label = "Convert paragraph to important callout" },
    { id = "paragraph-warning", label = "Convert paragraph to warning callout" },
    { id = "paragraph-caution", label = "Convert paragraph to caution callout" },
    { id = "paragraph-h1", label = "Convert paragraph to H1" },
    { id = "paragraph-h2", label = "Convert paragraph to H2" },
    { id = "paragraph-h3", label = "Convert paragraph to H3" },
    { id = "paragraph-h4", label = "Convert paragraph to H4" },
    { id = "paragraph-h5", label = "Convert paragraph to H5" },
    { id = "section-parent", label = "Select parent section" },
    { id = "section-next-sibling", label = "Select next sibling section" },
    { id = "section-prev-sibling", label = "Select previous sibling section" },
    { id = "section-first-child", label = "Select first child section" },
    { id = "section-last-child", label = "Select last child section" },
    { id = "section-start", label = "Select current section start" },
    { id = "section-end", label = "Select current section end" },
    { id = "section-upper", label = "Uppercase current section" },
    { id = "section-lower", label = "Lowercase current section" },
    { id = "section-title", label = "Title-case current section" },
    { id = "section-sentence", label = "Sentence-case current section" },
    { id = "section-toggle", label = "Toggle case of current section" },
    { id = "section-bold", label = "Toggle bold on current section" },
    { id = "section-italic", label = "Toggle italic on current section" },
    { id = "section-code", label = "Toggle inline code on current section" },
    { id = "section-strike", label = "Toggle strikethrough on current section" },
    { id = "section-highlight", label = "Toggle highlight on current section" },
    { id = "section-note", label = "Convert section to note callout" },
    { id = "section-tip", label = "Convert section to tip callout" },
    { id = "section-important", label = "Convert section to important callout" },
    { id = "section-warning", label = "Convert section to warning callout" },
    { id = "section-caution", label = "Convert section to caution callout" },
    { id = "section-quote", label = "Convert section to blockquote" },
    { id = "section-bullets", label = "Convert section to bullet list" },
    { id = "section-ordered", label = "Convert section to ordered list" },
    { id = "section-tasks", label = "Convert section to task list" },
    { id = "section-plain", label = "Remove Markdown prefixes from section" },
    { id = "section-body-copy-markdown-links", label = "Copy section body Markdown links" },
    { id = "section-body-copy-wiki-links", label = "Copy section body wiki links" },
    { id = "section-body-copy-tags", label = "Copy section body tags" },
    { id = "section-body-copy-code", label = "Copy section body code blocks" },
    { id = "section-body-copy-tables", label = "Copy section body table rows" },
    { id = "section-body-join", label = "Join section body lines" },
    { id = "section-body-normalize", label = "Normalize section body spaces" },
    { id = "section-body-split-sentences", label = "Split section body into sentences" },
    { id = "section-body-wrap-60", label = "Wrap section body at 60 columns" },
    { id = "section-body-wrap-70", label = "Wrap section body at 70 columns" },
    { id = "section-body-wrap-90", label = "Wrap section body at 90 columns" },
    { id = "section-body-wrap-100", label = "Wrap section body at 100 columns" },
    { id = "section-body-wrap-120", label = "Wrap section body at 120 columns" },
    { id = "section-body-wrap-72", label = "Wrap section body at 72 columns" },
    { id = "section-body-wrap-80", label = "Wrap section body at 80 columns" },
    { id = "section-body-insert-1-2-words", label = "Insert section body 1-2 character words" },
    { id = "section-body-insert-3-4-words", label = "Insert section body 3-4 character words" },
    { id = "section-body-insert-5-6-words", label = "Insert section body 5-6 character words" },
    { id = "section-body-insert-7-10-words", label = "Insert section body 7-10 character words" },
    { id = "section-body-insert-11-plus-words", label = "Insert section body 11+ character words" },
    { id = "section-body-copy-1-2-words", label = "Copy section body 1-2 character words" },
    { id = "section-body-copy-3-4-words", label = "Copy section body 3-4 character words" },
    { id = "section-body-copy-5-6-words", label = "Copy section body 5-6 character words" },
    { id = "section-body-copy-7-10-words", label = "Copy section body 7-10 character words" },
    { id = "section-body-copy-11-plus-words", label = "Copy section body 11+ character words" },
    { id = "section-body-word-length-tiny-count", label = "Insert section body 1-2 character word count" },
    { id = "section-body-word-length-small-count", label = "Insert section body 3-4 character word count" },
    { id = "section-body-word-length-medium-count", label = "Insert section body 5-6 character word count" },
    { id = "section-body-word-length-long-count", label = "Insert section body 7-10 character word count" },
    { id = "section-body-word-length-huge-count", label = "Insert section body 11+ character word count" },
    { id = "section-body-word-length-tiny-percentage", label = "Insert section body 1-2 character word percentage" },
    { id = "section-body-word-length-small-percentage", label = "Insert section body 3-4 character word percentage" },
    { id = "section-body-word-length-medium-percentage", label = "Insert section body 5-6 character word percentage" },
    { id = "section-body-word-length-long-percentage", label = "Insert section body 7-10 character word percentage" },
    { id = "section-body-word-length-huge-percentage", label = "Insert section body 11+ character word percentage" },
    { id = "section-body-insert-short-words", label = "Insert section body words up to 3 characters" },
    { id = "section-body-insert-medium-words", label = "Insert section body words with 4-6 characters" },
    { id = "section-body-insert-long-words", label = "Insert section body words with 7-10 characters" },
    { id = "section-body-insert-very-long-words", label = "Insert section body words with 11-15 characters" },
    { id = "section-body-insert-huge-words", label = "Insert section body words over 15 characters" },
    { id = "section-body-copy-short-words", label = "Copy section body words up to 3 characters" },
    { id = "section-body-copy-medium-words", label = "Copy section body words with 4-6 characters" },
    { id = "section-body-copy-long-words", label = "Copy section body words with 7-10 characters" },
    { id = "section-body-copy-very-long-words", label = "Copy section body words with 11-15 characters" },
    { id = "section-body-copy-huge-words", label = "Copy section body words over 15 characters" },
    { id = "section-body-keep-short-lines", label = "Keep only section body lines up to 20 characters" },
    { id = "section-body-keep-medium-lines", label = "Keep only section body lines with 21-40 characters" },
    { id = "section-body-keep-long-lines", label = "Keep only section body lines with 41-80 characters" },
    { id = "section-body-keep-very-long-lines", label = "Keep only section body lines with 81-120 characters" },
    { id = "section-body-keep-huge-lines", label = "Keep only section body lines over 120 characters" },
    { id = "section-body-remove-short-lines", label = "Remove section body lines up to 20 characters" },
    { id = "section-body-remove-medium-lines", label = "Remove section body lines with 21-40 characters" },
    { id = "section-body-remove-long-lines", label = "Remove section body lines with 41-80 characters" },
    { id = "section-body-remove-very-long-lines", label = "Remove section body lines with 81-120 characters" },
    { id = "section-body-remove-huge-lines", label = "Remove section body lines over 120 characters" },
    { id = "section-body-insert-short-lines", label = "Insert section body lines up to 20 characters" },
    { id = "section-body-insert-medium-lines", label = "Insert section body lines with 21-40 characters" },
    { id = "section-body-insert-long-lines", label = "Insert section body lines with 41-80 characters" },
    { id = "section-body-insert-very-long-lines", label = "Insert section body lines with 81-120 characters" },
    { id = "section-body-insert-huge-lines", label = "Insert section body lines over 120 characters" },
    { id = "section-body-keep-1-3-word-lines", label = "Keep only section body 1-3 word lines" },
    { id = "section-body-keep-4-6-word-lines", label = "Keep only section body 4-6 word lines" },
    { id = "section-body-keep-7-10-word-lines", label = "Keep only section body 7-10 word lines" },
    { id = "section-body-keep-11-15-word-lines", label = "Keep only section body 11-15 word lines" },
    { id = "section-body-keep-16-plus-word-lines", label = "Keep only section body 16+ word lines" },
    { id = "section-body-keep-1-2-char-words", label = "Keep only section body 1-2 character words" },
    { id = "section-body-keep-3-4-char-words", label = "Keep only section body 3-4 character words" },
    { id = "section-body-keep-5-6-char-words", label = "Keep only section body 5-6 character words" },
    { id = "section-body-keep-7-10-char-words", label = "Keep only section body 7-10 character words" },
    { id = "section-body-keep-11-plus-char-words", label = "Keep only section body 11+ character words" },
    { id = "section-body-remove-1-2-char-words", label = "Remove section body 1-2 character words" },
    { id = "section-body-remove-3-4-char-words", label = "Remove section body 3-4 character words" },
    { id = "section-body-remove-5-6-char-words", label = "Remove section body 5-6 character words" },
    { id = "section-body-remove-7-10-char-words", label = "Remove section body 7-10 character words" },
    { id = "section-body-remove-11-plus-char-words", label = "Remove section body 11+ character words" },
    { id = "section-body-remove-1-3-word-lines", label = "Remove section body 1-3 word lines" },
    { id = "section-body-remove-4-6-word-lines", label = "Remove section body 4-6 word lines" },
    { id = "section-body-remove-7-10-word-lines", label = "Remove section body 7-10 word lines" },
    { id = "section-body-remove-11-15-word-lines", label = "Remove section body 11-15 word lines" },
    { id = "section-body-remove-16-plus-word-lines", label = "Remove section body 16+ word lines" },
    { id = "section-body-1-3-word-line-percentage", label = "Insert section body 1-3 word line percentage" },
    { id = "section-body-4-6-word-line-percentage", label = "Insert section body 4-6 word line percentage" },
    { id = "section-body-7-10-word-line-percentage", label = "Insert section body 7-10 word line percentage" },
    { id = "section-body-11-15-word-line-percentage", label = "Insert section body 11-15 word line percentage" },
    { id = "section-body-16-plus-word-line-percentage", label = "Insert section body 16+ word line percentage" },
    { id = "section-body-1-3-word-line-count", label = "Insert section body 1-3 word line count" },
    { id = "section-body-4-6-word-line-count", label = "Insert section body 4-6 word line count" },
    { id = "section-body-7-10-word-line-count", label = "Insert section body 7-10 word line count" },
    { id = "section-body-11-15-word-line-count", label = "Insert section body 11-15 word line count" },
    { id = "section-body-16-plus-word-line-count", label = "Insert section body 16+ word line count" },
    { id = "section-body-insert-1-3-word-lines", label = "Insert section body 1-3 word lines" },
    { id = "section-body-insert-4-6-word-lines", label = "Insert section body 4-6 word lines" },
    { id = "section-body-insert-7-10-word-lines", label = "Insert section body 7-10 word lines" },
    { id = "section-body-insert-11-15-word-lines", label = "Insert section body 11-15 word lines" },
    { id = "section-body-insert-16-plus-word-lines", label = "Insert section body 16+ word lines" },
    { id = "section-body-copy-1-3-word-lines", label = "Copy section body 1-3 word lines" },
    { id = "section-body-copy-4-6-word-lines", label = "Copy section body 4-6 word lines" },
    { id = "section-body-copy-7-10-word-lines", label = "Copy section body 7-10 word lines" },
    { id = "section-body-copy-11-15-word-lines", label = "Copy section body 11-15 word lines" },
    { id = "section-body-copy-16-plus-word-lines", label = "Copy section body 16+ word lines" },
    { id = "section-body-keep-period-lines", label = "Keep only section body period-ending lines" },
    { id = "section-body-keep-question-lines", label = "Keep only section body question-ending lines" },
    { id = "section-body-keep-exclamation-lines", label = "Keep only section body exclamation-ending lines" },
    { id = "section-body-keep-colon-lines", label = "Keep only section body colon-ending lines" },
    { id = "section-body-keep-semicolon-lines", label = "Keep only section body semicolon-ending lines" },
    { id = "section-body-remove-period-lines", label = "Remove section body period-ending lines" },
    { id = "section-body-remove-question-lines", label = "Remove section body question-ending lines" },
    { id = "section-body-remove-exclamation-lines", label = "Remove section body exclamation-ending lines" },
    { id = "section-body-remove-colon-lines", label = "Remove section body colon-ending lines" },
    { id = "section-body-remove-semicolon-lines", label = "Remove section body semicolon-ending lines" },
    { id = "section-body-period-line-percentage", label = "Insert section body period-ending line percentage" },
    { id = "section-body-question-line-percentage", label = "Insert section body question-ending line percentage" },
    { id = "section-body-exclamation-line-percentage", label = "Insert section body exclamation-ending line percentage" },
    { id = "section-body-colon-line-percentage", label = "Insert section body colon-ending line percentage" },
    { id = "section-body-semicolon-line-percentage", label = "Insert section body semicolon-ending line percentage" },
    { id = "section-body-period-line-count", label = "Insert section body period-ending line count" },
    { id = "section-body-question-line-count", label = "Insert section body question-ending line count" },
    { id = "section-body-exclamation-line-count", label = "Insert section body exclamation-ending line count" },
    { id = "section-body-colon-line-count", label = "Insert section body colon-ending line count" },
    { id = "section-body-semicolon-line-count", label = "Insert section body semicolon-ending line count" },
    { id = "section-body-insert-period-lines", label = "Insert section body period-ending lines" },
    { id = "section-body-insert-question-lines", label = "Insert section body question-ending lines" },
    { id = "section-body-insert-exclamation-lines", label = "Insert section body exclamation-ending lines" },
    { id = "section-body-insert-colon-lines", label = "Insert section body colon-ending lines" },
    { id = "section-body-insert-semicolon-lines", label = "Insert section body semicolon-ending lines" },
    { id = "section-body-keep-todo-lines", label = "Keep only section body TODO lines" },
    { id = "section-body-keep-fixme-lines", label = "Keep only section body FIXME lines" },
    { id = "section-body-keep-note-lines", label = "Keep only section body NOTE lines" },
    { id = "section-body-keep-warning-lines", label = "Keep only section body WARNING lines" },
    { id = "section-body-keep-hack-lines", label = "Keep only section body HACK lines" },
    { id = "section-body-remove-todo-lines", label = "Remove section body TODO lines" },
    { id = "section-body-remove-fixme-lines", label = "Remove section body FIXME lines" },
    { id = "section-body-remove-note-lines", label = "Remove section body NOTE lines" },
    { id = "section-body-remove-warning-lines", label = "Remove section body WARNING lines" },
    { id = "section-body-remove-hack-lines", label = "Remove section body HACK lines" },
    { id = "section-body-todo-line-percentage", label = "Insert section body TODO line percentage" },
    { id = "section-body-fixme-line-percentage", label = "Insert section body FIXME line percentage" },
    { id = "section-body-note-line-percentage", label = "Insert section body NOTE line percentage" },
    { id = "section-body-warning-line-percentage", label = "Insert section body WARNING line percentage" },
    { id = "section-body-hack-line-percentage", label = "Insert section body HACK line percentage" },
    { id = "section-body-todo-line-count", label = "Insert section body TODO line count" },
    { id = "section-body-fixme-line-count", label = "Insert section body FIXME line count" },
    { id = "section-body-note-line-count", label = "Insert section body NOTE line count" },
    { id = "section-body-warning-line-count", label = "Insert section body WARNING line count" },
    { id = "section-body-hack-line-count", label = "Insert section body HACK line count" },
    { id = "section-body-insert-todo-lines", label = "Insert section body TODO lines" },
    { id = "section-body-insert-fixme-lines", label = "Insert section body FIXME lines" },
    { id = "section-body-insert-note-lines", label = "Insert section body NOTE lines" },
    { id = "section-body-insert-warning-lines", label = "Insert section body WARNING lines" },
    { id = "section-body-insert-hack-lines", label = "Insert section body HACK lines" },
    { id = "section-body-keep-markdown-link-lines", label = "Keep only section body Markdown link lines" },
    { id = "section-body-keep-wiki-link-lines", label = "Keep only section body wiki link lines" },
    { id = "section-body-keep-tag-lines", label = "Keep only section body tag lines" },
    { id = "section-body-keep-inline-code-lines", label = "Keep only section body inline code lines" },
    { id = "section-body-keep-emphasis-lines", label = "Keep only section body emphasis lines" },
    { id = "section-body-remove-markdown-link-lines", label = "Remove section body Markdown link lines" },
    { id = "section-body-remove-wiki-link-lines", label = "Remove section body wiki link lines" },
    { id = "section-body-remove-tag-lines", label = "Remove section body tag lines" },
    { id = "section-body-remove-inline-code-lines", label = "Remove section body inline code lines" },
    { id = "section-body-remove-emphasis-lines", label = "Remove section body emphasis lines" },
    { id = "section-body-markdown-link-line-percentage", label = "Insert section body Markdown link line percentage" },
    { id = "section-body-wiki-link-line-percentage", label = "Insert section body wiki link line percentage" },
    { id = "section-body-tag-line-percentage", label = "Insert section body tag line percentage" },
    { id = "section-body-inline-code-line-percentage", label = "Insert section body inline code line percentage" },
    { id = "section-body-emphasis-line-percentage", label = "Insert section body emphasis line percentage" },
    { id = "section-body-markdown-link-line-count", label = "Insert section body Markdown link line count" },
    { id = "section-body-wiki-link-line-count", label = "Insert section body wiki link line count" },
    { id = "section-body-tag-line-count", label = "Insert section body tag line count" },
    { id = "section-body-inline-code-line-count", label = "Insert section body inline code line count" },
    { id = "section-body-emphasis-line-count", label = "Insert section body emphasis line count" },
    { id = "section-body-insert-markdown-link-lines", label = "Insert section body Markdown link lines" },
    { id = "section-body-insert-wiki-link-lines", label = "Insert section body wiki link lines" },
    { id = "section-body-insert-tag-lines", label = "Insert section body tag lines" },
    { id = "section-body-insert-inline-code-lines", label = "Insert section body inline code lines" },
    { id = "section-body-insert-emphasis-lines", label = "Insert section body emphasis lines" },
    { id = "section-body-keep-uppercase-words", label = "Keep only section body uppercase words" },
    { id = "section-body-keep-lowercase-words", label = "Keep only section body lowercase words" },
    { id = "section-body-keep-capitalized-words", label = "Keep only section body capitalized words" },
    { id = "section-body-keep-mixed-case-words", label = "Keep only section body mixed-case words" },
    { id = "section-body-keep-numeric-words", label = "Keep only section body numeric words" },
    { id = "section-body-remove-uppercase-words", label = "Remove section body uppercase words" },
    { id = "section-body-remove-lowercase-words", label = "Remove section body lowercase words" },
    { id = "section-body-remove-capitalized-words", label = "Remove section body capitalized words" },
    { id = "section-body-remove-mixed-case-words", label = "Remove section body mixed-case words" },
    { id = "section-body-remove-numeric-words", label = "Remove section body numeric words" },
    { id = "section-body-uppercase-word-percentage", label = "Insert section body uppercase word percentage" },
    { id = "section-body-lowercase-word-percentage", label = "Insert section body lowercase word percentage" },
    { id = "section-body-mixed-case-word-percentage", label = "Insert section body mixed-case word percentage" },
    { id = "section-body-alphabetic-word-percentage", label = "Insert section body alphabetic word percentage" },
    { id = "section-body-digit-only-word-percentage", label = "Insert section body digit-only word percentage" },
    { id = "section-body-uppercase-word-count", label = "Insert section body uppercase word count" },
    { id = "section-body-lowercase-word-count", label = "Insert section body lowercase word count" },
    { id = "section-body-capitalized-word-count", label = "Insert section body capitalized word count" },
    { id = "section-body-mixed-case-word-count", label = "Insert section body mixed-case word count" },
    { id = "section-body-numeric-word-count", label = "Insert section body numeric word count" },
    { id = "section-body-insert-uppercase-words", label = "Insert section body uppercase words" },
    { id = "section-body-insert-lowercase-words", label = "Insert section body lowercase words" },
    { id = "section-body-insert-capitalized-words", label = "Insert section body capitalized words" },
    { id = "section-body-insert-mixed-case-words", label = "Insert section body mixed-case words" },
    { id = "section-body-insert-numeric-words", label = "Insert section body numeric words" },
    { id = "section-body-keep-hyphenated-words", label = "Keep only section body hyphenated words" },
    { id = "section-body-keep-underscored-words", label = "Keep only section body underscored words" },
    { id = "section-body-keep-apostrophe-words", label = "Keep only section body apostrophe words" },
    { id = "section-body-keep-dotted-words", label = "Keep only section body dotted words" },
    { id = "section-body-keep-slashed-words", label = "Keep only section body slashed words" },
    { id = "section-body-remove-hyphenated-words", label = "Remove section body hyphenated words" },
    { id = "section-body-remove-underscored-words", label = "Remove section body underscored words" },
    { id = "section-body-remove-apostrophe-words", label = "Remove section body apostrophe words" },
    { id = "section-body-remove-dotted-words", label = "Remove section body dotted words" },
    { id = "section-body-remove-slashed-words", label = "Remove section body slashed words" },
    { id = "section-body-hyphenated-word-percentage", label = "Insert section body hyphenated word percentage" },
    { id = "section-body-underscored-word-percentage", label = "Insert section body underscored word percentage" },
    { id = "section-body-apostrophe-word-percentage", label = "Insert section body apostrophe word percentage" },
    { id = "section-body-dotted-word-percentage", label = "Insert section body dotted word percentage" },
    { id = "section-body-slashed-word-percentage", label = "Insert section body slashed word percentage" },
    { id = "section-body-hyphenated-word-count", label = "Insert section body hyphenated word count" },
    { id = "section-body-underscored-word-count", label = "Insert section body underscored word count" },
    { id = "section-body-apostrophe-word-count", label = "Insert section body apostrophe word count" },
    { id = "section-body-dotted-word-count", label = "Insert section body dotted word count" },
    { id = "section-body-slashed-word-count", label = "Insert section body slashed word count" },
    { id = "section-body-insert-hyphenated-words", label = "Insert section body hyphenated words" },
    { id = "section-body-insert-underscored-words", label = "Insert section body underscored words" },
    { id = "section-body-insert-apostrophe-words", label = "Insert section body apostrophe words" },
    { id = "section-body-insert-dotted-words", label = "Insert section body dotted words" },
    { id = "section-body-insert-slashed-words", label = "Insert section body slashed words" },
    { id = "section-body-keep-indented-lines", label = "Keep only section body indented lines" },
    { id = "section-body-keep-trailing-whitespace-lines", label = "Keep only section body trailing-whitespace lines" },
    { id = "section-body-keep-tab-lines", label = "Keep only section body tab lines" },
    { id = "section-body-keep-double-space-lines", label = "Keep only section body double-space lines" },
    { id = "section-body-keep-whitespace-only-lines", label = "Keep only section body whitespace-only lines" },
    { id = "section-body-remove-indented-lines", label = "Remove section body indented lines" },
    { id = "section-body-remove-trailing-whitespace-lines", label = "Remove section body trailing-whitespace lines" },
    { id = "section-body-remove-tab-lines", label = "Remove section body tab lines" },
    { id = "section-body-remove-double-space-lines", label = "Remove section body double-space lines" },
    { id = "section-body-remove-whitespace-only-lines", label = "Remove section body whitespace-only lines" },
    { id = "section-body-indented-line-percentage", label = "Insert section body indented line percentage" },
    { id = "section-body-trailing-whitespace-line-percentage", label = "Insert section body trailing-whitespace line percentage" },
    { id = "section-body-tab-line-percentage", label = "Insert section body tab line percentage" },
    { id = "section-body-double-space-line-percentage", label = "Insert section body double-space line percentage" },
    { id = "section-body-whitespace-only-line-percentage", label = "Insert section body whitespace-only line percentage" },
    { id = "section-body-indented-line-count", label = "Insert section body indented line count" },
    { id = "section-body-trailing-whitespace-line-count", label = "Insert section body trailing-whitespace line count" },
    { id = "section-body-tab-line-count", label = "Insert section body tab line count" },
    { id = "section-body-double-space-line-count", label = "Insert section body double-space line count" },
    { id = "section-body-whitespace-only-line-count", label = "Insert section body whitespace-only line count" },
    { id = "section-body-insert-indented-lines", label = "Insert section body indented lines" },
    { id = "section-body-insert-trailing-whitespace-lines", label = "Insert section body trailing-whitespace lines" },
    { id = "section-body-insert-tab-lines", label = "Insert section body tab lines" },
    { id = "section-body-insert-double-space-lines", label = "Insert section body double-space lines" },
    { id = "section-body-insert-whitespace-only-lines", label = "Insert section body whitespace-only lines" },
    { id = "section-body-keep-http-url-lines", label = "Keep only section body HTTP URL lines" },
    { id = "section-body-keep-https-url-lines", label = "Keep only section body HTTPS URL lines" },
    { id = "section-body-keep-ftp-url-lines", label = "Keep only section body FTP URL lines" },
    { id = "section-body-keep-mailto-url-lines", label = "Keep only section body mailto lines" },
    { id = "section-body-keep-file-url-lines", label = "Keep only section body file URL lines" },
    { id = "section-body-remove-http-url-lines", label = "Remove section body HTTP URL lines" },
    { id = "section-body-remove-https-url-lines", label = "Remove section body HTTPS URL lines" },
    { id = "section-body-remove-ftp-url-lines", label = "Remove section body FTP URL lines" },
    { id = "section-body-remove-mailto-url-lines", label = "Remove section body mailto lines" },
    { id = "section-body-remove-file-url-lines", label = "Remove section body file URL lines" },
    { id = "section-body-http-url-line-percentage", label = "Insert section body HTTP URL line percentage" },
    { id = "section-body-https-url-line-percentage", label = "Insert section body HTTPS URL line percentage" },
    { id = "section-body-ftp-url-line-percentage", label = "Insert section body FTP URL line percentage" },
    { id = "section-body-mailto-url-line-percentage", label = "Insert section body mailto line percentage" },
    { id = "section-body-file-url-line-percentage", label = "Insert section body file URL line percentage" },
    { id = "section-body-http-url-line-count", label = "Insert section body HTTP URL line count" },
    { id = "section-body-https-url-line-count", label = "Insert section body HTTPS URL line count" },
    { id = "section-body-ftp-url-line-count", label = "Insert section body FTP URL line count" },
    { id = "section-body-mailto-url-line-count", label = "Insert section body mailto line count" },
    { id = "section-body-file-url-line-count", label = "Insert section body file URL line count" },
    { id = "section-body-insert-http-url-lines", label = "Insert section body HTTP URL lines" },
    { id = "section-body-insert-https-url-lines", label = "Insert section body HTTPS URL lines" },
    { id = "section-body-insert-ftp-url-lines", label = "Insert section body FTP URL lines" },
    { id = "section-body-insert-mailto-url-lines", label = "Insert section body mailto lines" },
    { id = "section-body-insert-file-url-lines", label = "Insert section body file URL lines" },
    { id = "section-body-keep-period-sentences", label = "Keep only section body period-ending sentences" },
    { id = "section-body-keep-ellipsis-sentences", label = "Keep only section body ellipsis-ending sentences" },
    { id = "section-body-keep-question-sentences", label = "Keep only section body question-ending sentences" },
    { id = "section-body-keep-exclamation-sentences", label = "Keep only section body exclamation-ending sentences" },
    { id = "section-body-keep-mixed-ending-sentences", label = "Keep only section body mixed-ending sentences" },
    { id = "section-body-remove-period-sentences", label = "Remove section body period-ending sentences" },
    { id = "section-body-remove-ellipsis-sentences", label = "Remove section body ellipsis-ending sentences" },
    { id = "section-body-remove-question-sentences", label = "Remove section body question-ending sentences" },
    { id = "section-body-remove-exclamation-sentences", label = "Remove section body exclamation-ending sentences" },
    { id = "section-body-remove-mixed-ending-sentences", label = "Remove section body mixed-ending sentences" },
    { id = "section-body-period-sentence-percentage", label = "Insert section body period-ending sentence percentage" },
    { id = "section-body-ellipsis-sentence-percentage", label = "Insert section body ellipsis-ending sentence percentage" },
    { id = "section-body-question-sentence-percentage", label = "Insert section body question-ending sentence percentage" },
    { id = "section-body-exclamation-sentence-percentage", label = "Insert section body exclamation-ending sentence percentage" },
    { id = "section-body-mixed-ending-sentence-percentage", label = "Insert section body mixed-ending sentence percentage" },
    { id = "section-body-period-sentence-count", label = "Insert section body period-ending sentence count" },
    { id = "section-body-ellipsis-sentence-count", label = "Insert section body ellipsis-ending sentence count" },
    { id = "section-body-question-sentence-count", label = "Insert section body question-ending sentence count" },
    { id = "section-body-exclamation-sentence-count", label = "Insert section body exclamation-ending sentence count" },
    { id = "section-body-mixed-ending-sentence-count", label = "Insert section body mixed-ending sentence count" },
    { id = "section-body-insert-period-sentences", label = "Insert section body period-ending sentences" },
    { id = "section-body-insert-ellipsis-sentences", label = "Insert section body ellipsis-ending sentences" },
    { id = "section-body-insert-question-sentences", label = "Insert section body question-ending sentences" },
    { id = "section-body-insert-exclamation-sentences", label = "Insert section body exclamation-ending sentences" },
    { id = "section-body-insert-mixed-ending-sentences", label = "Insert section body mixed-ending sentences" },
    { id = "section-body-keep-dash-list-lines", label = "Keep only section body dash list lines" },
    { id = "section-body-keep-asterisk-list-lines", label = "Keep only section body asterisk list lines" },
    { id = "section-body-keep-plus-list-lines", label = "Keep only section body plus list lines" },
    { id = "section-body-keep-ordered-dot-list-lines", label = "Keep only section body ordered-dot list lines" },
    { id = "section-body-keep-ordered-paren-list-lines", label = "Keep only section body ordered-paren list lines" },
    { id = "section-body-remove-dash-list-lines", label = "Remove section body dash list lines" },
    { id = "section-body-remove-asterisk-list-lines", label = "Remove section body asterisk list lines" },
    { id = "section-body-remove-plus-list-lines", label = "Remove section body plus list lines" },
    { id = "section-body-remove-ordered-dot-list-lines", label = "Remove section body ordered-dot list lines" },
    { id = "section-body-remove-ordered-paren-list-lines", label = "Remove section body ordered-paren list lines" },
    { id = "section-body-dash-list-line-percentage", label = "Insert section body dash list line percentage" },
    { id = "section-body-asterisk-list-line-percentage", label = "Insert section body asterisk list line percentage" },
    { id = "section-body-plus-list-line-percentage", label = "Insert section body plus list line percentage" },
    { id = "section-body-ordered-dot-list-line-percentage", label = "Insert section body ordered-dot list line percentage" },
    { id = "section-body-ordered-paren-list-line-percentage", label = "Insert section body ordered-paren list line percentage" },
    { id = "section-body-dash-list-line-count", label = "Insert section body dash list line count" },
    { id = "section-body-asterisk-list-line-count", label = "Insert section body asterisk list line count" },
    { id = "section-body-plus-list-line-count", label = "Insert section body plus list line count" },
    { id = "section-body-ordered-dot-list-line-count", label = "Insert section body ordered-dot list line count" },
    { id = "section-body-ordered-paren-list-line-count", label = "Insert section body ordered-paren list line count" },
    { id = "section-body-insert-dash-list-lines", label = "Insert section body dash list lines" },
    { id = "section-body-insert-asterisk-list-lines", label = "Insert section body asterisk list lines" },
    { id = "section-body-insert-plus-list-lines", label = "Insert section body plus list lines" },
    { id = "section-body-insert-ordered-dot-list-lines", label = "Insert section body ordered-dot list lines" },
    { id = "section-body-insert-ordered-paren-list-lines", label = "Insert section body ordered-paren list lines" },
    { id = "section-body-copy-h1-lines", label = "Copy section body H1 heading lines" },
    { id = "section-body-copy-h2-lines", label = "Copy section body H2 heading lines" },
    { id = "section-body-copy-h3-lines", label = "Copy section body H3 heading lines" },
    { id = "section-body-copy-h4-lines", label = "Copy section body H4 heading lines" },
    { id = "section-body-copy-h5-plus-lines", label = "Copy section body H5+ heading lines" },
    { id = "section-body-copy-dash-list-lines", label = "Copy section body dash list lines" },
    { id = "section-body-copy-asterisk-list-lines", label = "Copy section body asterisk list lines" },
    { id = "section-body-copy-plus-list-lines", label = "Copy section body plus list lines" },
    { id = "section-body-copy-ordered-dot-list-lines", label = "Copy section body ordered-dot list lines" },
    { id = "section-body-copy-ordered-paren-list-lines", label = "Copy section body ordered-paren list lines" },
    { id = "section-body-copy-period-sentences", label = "Copy section body period-ending sentences" },
    { id = "section-body-copy-ellipsis-sentences", label = "Copy section body ellipsis-ending sentences" },
    { id = "section-body-copy-question-sentences", label = "Copy section body question-ending sentences" },
    { id = "section-body-copy-exclamation-sentences", label = "Copy section body exclamation-ending sentences" },
    { id = "section-body-copy-mixed-ending-sentences", label = "Copy section body mixed-ending sentences" },
    { id = "section-body-copy-http-url-lines", label = "Copy section body HTTP URL lines" },
    { id = "section-body-copy-https-url-lines", label = "Copy section body HTTPS URL lines" },
    { id = "section-body-copy-ftp-url-lines", label = "Copy section body FTP URL lines" },
    { id = "section-body-copy-mailto-url-lines", label = "Copy section body mailto lines" },
    { id = "section-body-copy-file-url-lines", label = "Copy section body file URL lines" },
    { id = "section-body-copy-indented-lines", label = "Copy section body indented lines" },
    { id = "section-body-copy-trailing-whitespace-lines", label = "Copy section body trailing-whitespace lines" },
    { id = "section-body-copy-tab-lines", label = "Copy section body tab lines" },
    { id = "section-body-copy-double-space-lines", label = "Copy section body double-space lines" },
    { id = "section-body-copy-whitespace-only-lines", label = "Copy section body whitespace-only lines" },
    { id = "section-body-copy-hyphenated-words", label = "Copy section body hyphenated words" },
    { id = "section-body-copy-underscored-words", label = "Copy section body underscored words" },
    { id = "section-body-copy-apostrophe-words", label = "Copy section body apostrophe words" },
    { id = "section-body-copy-dotted-words", label = "Copy section body dotted words" },
    { id = "section-body-copy-slashed-words", label = "Copy section body slashed words" },
    { id = "section-body-copy-uppercase-words", label = "Copy section body uppercase words" },
    { id = "section-body-copy-lowercase-words", label = "Copy section body lowercase words" },
    { id = "section-body-copy-capitalized-words", label = "Copy section body capitalized words" },
    { id = "section-body-copy-mixed-case-words", label = "Copy section body mixed-case words" },
    { id = "section-body-copy-numeric-words", label = "Copy section body numeric words" },
    { id = "section-body-copy-markdown-link-lines", label = "Copy section body Markdown link lines" },
    { id = "section-body-copy-wiki-link-lines", label = "Copy section body wiki link lines" },
    { id = "section-body-copy-tag-lines", label = "Copy section body tag lines" },
    { id = "section-body-copy-inline-code-lines", label = "Copy section body inline code lines" },
    { id = "section-body-copy-emphasis-lines", label = "Copy section body emphasis lines" },
    { id = "section-body-copy-todo-lines", label = "Copy section body TODO lines" },
    { id = "section-body-copy-fixme-lines", label = "Copy section body FIXME lines" },
    { id = "section-body-copy-note-lines", label = "Copy section body NOTE lines" },
    { id = "section-body-copy-warning-lines", label = "Copy section body WARNING lines" },
    { id = "section-body-copy-hack-lines", label = "Copy section body HACK lines" },
    { id = "section-body-copy-period-lines", label = "Copy section body period-ending lines" },
    { id = "section-body-copy-question-lines", label = "Copy section body question-ending lines" },
    { id = "section-body-copy-exclamation-lines", label = "Copy section body exclamation-ending lines" },
    { id = "section-body-copy-colon-lines", label = "Copy section body colon-ending lines" },
    { id = "section-body-copy-semicolon-lines", label = "Copy section body semicolon-ending lines" },
    { id = "section-body-copy-short-lines", label = "Copy section body lines up to 20 characters" },
    { id = "section-body-copy-medium-lines", label = "Copy section body lines with 21-40 characters" },
    { id = "section-body-copy-long-lines", label = "Copy section body lines with 41-80 characters" },
    { id = "section-body-copy-very-long-lines", label = "Copy section body lines with 81-120 characters" },
    { id = "section-body-copy-huge-lines", label = "Copy section body lines over 120 characters" },
    { id = "section-body-short-line-count", label = "Insert section body up to 20 character line count" },
    { id = "section-body-medium-line-count", label = "Insert section body 21-40 character line count" },
    { id = "section-body-long-line-count", label = "Insert section body 41-80 character line count" },
    { id = "section-body-very-long-line-count", label = "Insert section body 81-120 character line count" },
    { id = "section-body-huge-line-count", label = "Insert section body over 120 character line count" },
    { id = "section-body-short-line-length-percentage", label = "Insert section body up to 20 character line percentage" },
    { id = "section-body-medium-line-length-percentage", label = "Insert section body 21-40 character line percentage" },
    { id = "section-body-long-line-length-percentage", label = "Insert section body 41-80 character line percentage" },
    { id = "section-body-very-long-line-percentage", label = "Insert section body 81-120 character line percentage" },
    { id = "section-body-huge-line-percentage", label = "Insert section body over 120 character line percentage" },
    { id = "section-body-keep-heading-lines", label = "Keep only heading lines in section body" },
    { id = "section-body-keep-list-lines", label = "Keep only list lines in section body" },
    { id = "section-body-keep-quote-lines", label = "Keep only quote lines in section body" },
    { id = "section-body-keep-fence-lines", label = "Keep only code fence lines in section body" },
    { id = "section-body-keep-table-lines", label = "Keep only table lines in section body" },
    { id = "section-body-remove-heading-lines", label = "Remove section body heading lines" },
    { id = "section-body-remove-list-lines", label = "Remove section body list lines" },
    { id = "section-body-remove-quote-lines", label = "Remove section body quote lines" },
    { id = "section-body-remove-fence-lines", label = "Remove section body code fence lines" },
    { id = "section-body-remove-table-lines", label = "Remove section body table lines" },
    { id = "section-body-insert-heading-lines", label = "Insert section body heading lines" },
    { id = "section-body-insert-list-lines", label = "Insert section body list lines" },
    { id = "section-body-insert-quote-lines", label = "Insert section body quote lines" },
    { id = "section-body-insert-fence-lines", label = "Insert section body code fence lines" },
    { id = "section-body-insert-table-lines", label = "Insert section body table lines" },
    { id = "section-body-copy-heading-lines", label = "Copy section body heading lines" },
    { id = "section-body-copy-list-lines", label = "Copy section body list lines" },
    { id = "section-body-copy-quote-lines", label = "Copy section body quote lines" },
    { id = "section-body-copy-fence-lines", label = "Copy section body code fence lines" },
    { id = "section-body-copy-table-lines", label = "Copy section body table lines" },
    { id = "section-body-heading-line-percentage", label = "Insert section body heading line percentage" },
    { id = "section-body-list-line-percentage", label = "Insert section body list line percentage" },
    { id = "section-body-quote-line-percentage", label = "Insert section body quote line percentage" },
    { id = "section-body-fence-line-percentage", label = "Insert section body code fence line percentage" },
    { id = "section-body-table-line-percentage", label = "Insert section body table line percentage" },
    { id = "section-body-hapax-word-percentage", label = "Insert section body hapax word percentage" },
    { id = "section-body-long-word-percentage", label = "Insert section body long word percentage" },
    { id = "section-body-short-word-percentage", label = "Insert section body short word percentage" },
    { id = "section-body-capitalized-word-percentage", label = "Insert section body capitalized word percentage" },
    { id = "section-body-numeric-word-percentage", label = "Insert section body numeric word percentage" },
    { id = "section-body-capitalize-sentences", label = "Capitalize section body sentences" },
    { id = "section-body-add-period", label = "Add final period to section body" },
    { id = "section-body-remove-space-before-punctuation", label = "Remove spaces before punctuation in section body" },
    { id = "section-body-fix-space-after-sentence", label = "Fix spacing after sentence punctuation in section body" },
    { id = "section-body-trim-line-ends", label = "Trim line-ending whitespace in section body" },
    { id = "section-body-first-blank-line", label = "Insert section body first blank line" },
    { id = "section-body-last-blank-line", label = "Insert section body last blank line" },
    { id = "section-body-first-indented-line", label = "Insert section body first indented line" },
    { id = "section-body-first-trailing-line", label = "Insert section body first trailing-whitespace line" },
    { id = "section-body-first-tab-line", label = "Insert section body first tab line" },
    { id = "section-body-blank-percentage", label = "Insert section body blank line percentage" },
    { id = "section-body-nonblank-percentage", label = "Insert section body nonblank line percentage" },
    { id = "section-body-indented-percentage", label = "Insert section body indented line percentage" },
    { id = "section-body-trailing-percentage", label = "Insert section body trailing whitespace percentage" },
    { id = "section-body-tabs-percentage", label = "Insert section body tab line percentage" },
    { id = "section-body-trim-leading-blanks", label = "Trim section body leading blank lines" },
    { id = "section-body-collapse-blanks", label = "Collapse section body blank lines" },
    { id = "section-body-remove-blanks", label = "Remove section body blank lines" },
    { id = "section-body-blank-after-heading", label = "Add blank line after section heading" },
    { id = "section-body-unblank-after-heading", label = "Remove blank line after section heading" },
    { id = "section-body-indent", label = "Indent section body lines" },
    { id = "section-body-outdent", label = "Outdent section body lines" },
    { id = "section-body-trim-trailing", label = "Trim trailing section body whitespace" },
    { id = "section-body-trim-leading", label = "Trim leading section body whitespace" },
    { id = "section-body-expand-tabs", label = "Expand section body tabs" },
    { id = "section-body-first-line-indent", label = "Insert section body first line indentation" },
    { id = "section-body-last-line-indent", label = "Insert section body last line indentation" },
    { id = "section-body-shortest-line-indent", label = "Insert section body shortest line indentation" },
    { id = "section-body-longest-line-indent", label = "Insert section body longest line indentation" },
    { id = "section-body-average-line-indent", label = "Insert section body average line indentation" },
    { id = "section-body-insert-overview-csv", label = "Insert section body overview summary as CSV" },
    { id = "section-body-insert-line-csv", label = "Insert section body line summary as CSV" },
    { id = "section-body-insert-vocabulary-csv", label = "Insert section body vocabulary summary as CSV" },
    { id = "section-body-insert-sentence-csv", label = "Insert section body sentence summary as CSV" },
    { id = "section-body-insert-paragraph-csv", label = "Insert section body paragraph summary as CSV" },
    { id = "section-body-insert-overview-tsv", label = "Insert section body overview summary as TSV" },
    { id = "section-body-insert-line-tsv", label = "Insert section body line summary as TSV" },
    { id = "section-body-insert-vocabulary-tsv", label = "Insert section body vocabulary summary as TSV" },
    { id = "section-body-insert-sentence-tsv", label = "Insert section body sentence summary as TSV" },
    { id = "section-body-insert-paragraph-tsv", label = "Insert section body paragraph summary as TSV" },
    { id = "section-body-insert-upper", label = "Insert section body in uppercase" },
    { id = "section-body-insert-lower", label = "Insert section body in lowercase" },
    { id = "section-body-insert-title", label = "Insert section body in title case" },
    { id = "section-body-insert-sentence-case", label = "Insert section body in sentence case" },
    { id = "section-body-insert-toggle", label = "Insert section body in toggle case" },
    { id = "section-body-copy-upper", label = "Copy section body in uppercase" },
    { id = "section-body-copy-lower", label = "Copy section body in lowercase" },
    { id = "section-body-copy-title", label = "Copy section body in title case" },
    { id = "section-body-copy-sentence-case", label = "Copy section body in sentence case" },
    { id = "section-body-copy-toggle", label = "Copy section body in toggle case" },
    { id = "section-body-insert-first-10-words", label = "Insert section body first 10 words" },
    { id = "section-body-insert-first-25-words", label = "Insert section body first 25 words" },
    { id = "section-body-insert-first-50-words", label = "Insert section body first 50 words" },
    { id = "section-body-insert-last-10-words", label = "Insert section body last 10 words" },
    { id = "section-body-insert-last-25-words", label = "Insert section body last 25 words" },
    { id = "section-body-copy-first-10-words", label = "Copy section body first 10 words" },
    { id = "section-body-copy-first-25-words", label = "Copy section body first 25 words" },
    { id = "section-body-copy-first-50-words", label = "Copy section body first 50 words" },
    { id = "section-body-copy-last-10-words", label = "Copy section body last 10 words" },
    { id = "section-body-copy-last-25-words", label = "Copy section body last 25 words" },
    { id = "section-body-insert-first-3-sentences", label = "Insert section body first 3 sentences" },
    { id = "section-body-insert-first-5-sentences", label = "Insert section body first 5 sentences" },
    { id = "section-body-insert-first-10-sentences", label = "Insert section body first 10 sentences" },
    { id = "section-body-insert-last-5-sentences", label = "Insert section body last 5 sentences" },
    { id = "section-body-insert-last-10-sentences", label = "Insert section body last 10 sentences" },
    { id = "section-body-tiny-sentence-count", label = "Insert section body 1-5 word sentence count" },
    { id = "section-body-short-sentence-count", label = "Insert section body 6-10 word sentence count" },
    { id = "section-body-medium-sentence-count", label = "Insert section body 11-20 word sentence count" },
    { id = "section-body-long-sentence-band-count", label = "Insert section body 21-40 word sentence count" },
    { id = "section-body-huge-sentence-count", label = "Insert section body 41+ word sentence count" },
    { id = "section-body-tiny-sentence-percentage", label = "Insert section body 1-5 word sentence percentage" },
    { id = "section-body-short-sentence-percentage", label = "Insert section body 6-10 word sentence percentage" },
    { id = "section-body-medium-sentence-percentage", label = "Insert section body 11-20 word sentence percentage" },
    { id = "section-body-long-sentence-band-percentage", label = "Insert section body 21-40 word sentence percentage" },
    { id = "section-body-huge-sentence-percentage", label = "Insert section body 41+ word sentence percentage" },
    { id = "section-body-keep-tiny-sentences", label = "Keep only section body 1-5 word sentences" },
    { id = "section-body-keep-short-sentences", label = "Keep only section body 6-10 word sentences" },
    { id = "section-body-keep-medium-sentences", label = "Keep only section body 11-20 word sentences" },
    { id = "section-body-keep-long-sentences-band", label = "Keep only section body 21-40 word sentences" },
    { id = "section-body-keep-huge-sentences", label = "Keep only section body 41+ word sentences" },
    { id = "section-body-remove-tiny-sentences", label = "Remove section body 1-5 word sentences" },
    { id = "section-body-remove-short-sentences", label = "Remove section body 6-10 word sentences" },
    { id = "section-body-remove-medium-sentences", label = "Remove section body 11-20 word sentences" },
    { id = "section-body-remove-long-sentences-band", label = "Remove section body 21-40 word sentences" },
    { id = "section-body-remove-huge-sentences", label = "Remove section body 41+ word sentences" },
    { id = "section-body-insert-tiny-sentences", label = "Insert section body 1-5 word sentences" },
    { id = "section-body-insert-short-sentences", label = "Insert section body 6-10 word sentences" },
    { id = "section-body-insert-medium-sentences", label = "Insert section body 11-20 word sentences" },
    { id = "section-body-insert-long-sentences-band", label = "Insert section body 21-40 word sentences" },
    { id = "section-body-insert-huge-sentences", label = "Insert section body 41+ word sentences" },
    { id = "section-body-keep-up-to-40-char-sentences", label = "Keep only section body sentences up to 40 characters" },
    { id = "section-body-keep-41-80-char-sentences", label = "Keep only section body sentences with 41-80 characters" },
    { id = "section-body-keep-81-120-char-sentences", label = "Keep only section body sentences with 81-120 characters" },
    { id = "section-body-keep-121-200-char-sentences", label = "Keep only section body sentences with 121-200 characters" },
    { id = "section-body-keep-over-200-char-sentences", label = "Keep only section body sentences over 200 characters" },
    { id = "section-body-remove-up-to-40-char-sentences", label = "Remove section body sentences up to 40 characters" },
    { id = "section-body-remove-41-80-char-sentences", label = "Remove section body sentences with 41-80 characters" },
    { id = "section-body-remove-81-120-char-sentences", label = "Remove section body sentences with 81-120 characters" },
    { id = "section-body-remove-121-200-char-sentences", label = "Remove section body sentences with 121-200 characters" },
    { id = "section-body-remove-over-200-char-sentences", label = "Remove section body sentences over 200 characters" },
    { id = "section-body-up-to-40-char-sentence-percentage", label = "Insert section body sentences up to 40 characters percentage" },
    { id = "section-body-41-80-char-sentence-percentage", label = "Insert section body sentences with 41-80 characters percentage" },
    { id = "section-body-81-120-char-sentence-percentage", label = "Insert section body sentences with 81-120 characters percentage" },
    { id = "section-body-121-200-char-sentence-percentage", label = "Insert section body sentences with 121-200 characters percentage" },
    { id = "section-body-over-200-char-sentence-percentage", label = "Insert section body sentences over 200 characters percentage" },
    { id = "section-body-up-to-40-char-sentence-count", label = "Insert section body sentences up to 40 characters count" },
    { id = "section-body-41-80-char-sentence-count", label = "Insert section body sentences with 41-80 characters count" },
    { id = "section-body-81-120-char-sentence-count", label = "Insert section body sentences with 81-120 characters count" },
    { id = "section-body-121-200-char-sentence-count", label = "Insert section body sentences with 121-200 characters count" },
    { id = "section-body-over-200-char-sentence-count", label = "Insert section body sentences over 200 characters count" },
    { id = "section-body-insert-up-to-40-char-sentences", label = "Insert section body sentences up to 40 characters" },
    { id = "section-body-insert-41-80-char-sentences", label = "Insert section body sentences with 41-80 characters" },
    { id = "section-body-insert-81-120-char-sentences", label = "Insert section body sentences with 81-120 characters" },
    { id = "section-body-insert-121-200-char-sentences", label = "Insert section body sentences with 121-200 characters" },
    { id = "section-body-insert-over-200-char-sentences", label = "Insert section body sentences over 200 characters" },
    { id = "section-body-copy-up-to-40-char-sentences", label = "Copy section body sentences up to 40 characters" },
    { id = "section-body-copy-41-80-char-sentences", label = "Copy section body sentences with 41-80 characters" },
    { id = "section-body-copy-81-120-char-sentences", label = "Copy section body sentences with 81-120 characters" },
    { id = "section-body-copy-121-200-char-sentences", label = "Copy section body sentences with 121-200 characters" },
    { id = "section-body-copy-over-200-char-sentences", label = "Copy section body sentences over 200 characters" },
    { id = "section-body-copy-tiny-sentences", label = "Copy section body 1-5 word sentences" },
    { id = "section-body-copy-short-sentences", label = "Copy section body 6-10 word sentences" },
    { id = "section-body-copy-medium-sentences", label = "Copy section body 11-20 word sentences" },
    { id = "section-body-copy-long-sentences-band", label = "Copy section body 21-40 word sentences" },
    { id = "section-body-copy-huge-sentences", label = "Copy section body 41+ word sentences" },
    { id = "section-body-copy-first-3-sentences", label = "Copy section body first 3 sentences" },
    { id = "section-body-copy-first-5-sentences", label = "Copy section body first 5 sentences" },
    { id = "section-body-copy-first-10-sentences", label = "Copy section body first 10 sentences" },
    { id = "section-body-copy-last-5-sentences", label = "Copy section body last 5 sentences" },
    { id = "section-body-copy-last-10-sentences", label = "Copy section body last 10 sentences" },
    { id = "section-body-insert-first-paragraph-block", label = "Insert section body first paragraph block" },
    { id = "section-body-insert-first-3-paragraph-blocks", label = "Insert section body first 3 paragraph blocks" },
    { id = "section-body-insert-first-5-paragraph-blocks", label = "Insert section body first 5 paragraph blocks" },
    { id = "section-body-insert-last-3-paragraph-blocks", label = "Insert section body last 3 paragraph blocks" },
    { id = "section-body-insert-last-5-paragraph-blocks", label = "Insert section body last 5 paragraph blocks" },
    { id = "section-body-copy-first-paragraph-block", label = "Copy section body first paragraph block" },
    { id = "section-body-copy-first-3-paragraph-blocks", label = "Copy section body first 3 paragraph blocks" },
    { id = "section-body-copy-first-5-paragraph-blocks", label = "Copy section body first 5 paragraph blocks" },
    { id = "section-body-copy-last-3-paragraph-blocks", label = "Copy section body last 3 paragraph blocks" },
    { id = "section-body-copy-last-5-paragraph-blocks", label = "Copy section body last 5 paragraph blocks" },
    { id = "section-body-insert-first-3-lines", label = "Insert section body first 3 lines" },
    { id = "section-body-insert-first-5-lines", label = "Insert section body first 5 lines" },
    { id = "section-body-insert-first-10-lines", label = "Insert section body first 10 lines" },
    { id = "section-body-insert-last-5-lines", label = "Insert section body last 5 lines" },
    { id = "section-body-insert-last-10-lines", label = "Insert section body last 10 lines" },
    { id = "section-body-copy-first-3-lines", label = "Copy section body first 3 lines" },
    { id = "section-body-copy-first-5-lines", label = "Copy section body first 5 lines" },
    { id = "section-body-copy-first-10-lines", label = "Copy section body first 10 lines" },
    { id = "section-body-copy-last-5-lines", label = "Copy section body last 5 lines" },
    { id = "section-body-copy-last-10-lines", label = "Copy section body last 10 lines" },
    { id = "section-body-strip-colon-numbers", label = "Strip colon line numbers from section body" },
    { id = "section-body-strip-dot-numbers", label = "Strip dot line numbers from section body" },
    { id = "section-body-strip-paren-numbers", label = "Strip parenthesized line numbers from section body" },
    { id = "section-body-strip-pipe-numbers", label = "Strip pipe line numbers from section body" },
    { id = "section-body-strip-any-numbers", label = "Strip any line numbers from section body" },
    { id = "section-body-number-lines", label = "Prefix section body lines with numbers" },
    { id = "section-body-number-zero-lines", label = "Prefix section body lines with zero-padded numbers" },
    { id = "section-body-number-right-lines", label = "Prefix section body lines with right-aligned numbers" },
    { id = "section-body-number-nonblank", label = "Prefix section body nonblank lines with numbers" },
    { id = "section-body-renumber-nonblank", label = "Renumber section body nonblank lines" },
    { id = "section-body-insert-line-numbers", label = "Insert section body with line numbers" },
    { id = "section-body-insert-zero-padded-lines", label = "Insert section body with zero-padded line numbers" },
    { id = "section-body-insert-right-aligned-lines", label = "Insert section body with right-aligned line numbers" },
    { id = "section-body-insert-nonblank-line-numbers", label = "Insert section body with nonblank line numbers" },
    { id = "section-body-insert-renumbered-nonblank", label = "Insert section body renumbered without blanks" },
    { id = "section-body-copy-line-numbers", label = "Copy section body with line numbers" },
    { id = "section-body-copy-zero-padded-lines", label = "Copy section body with zero-padded line numbers" },
    { id = "section-body-copy-right-aligned-lines", label = "Copy section body with right-aligned line numbers" },
    { id = "section-body-copy-nonblank-line-numbers", label = "Copy section body with nonblank line numbers" },
    { id = "section-body-copy-renumbered-nonblank", label = "Copy section body renumbered without blanks" },
    { id = "section-body-insert-overview-yaml", label = "Insert section body overview summary as YAML" },
    { id = "section-body-insert-line-yaml", label = "Insert section body line summary as YAML" },
    { id = "section-body-insert-vocabulary-yaml", label = "Insert section body vocabulary summary as YAML" },
    { id = "section-body-insert-sentence-yaml", label = "Insert section body sentence summary as YAML" },
    { id = "section-body-insert-paragraph-yaml", label = "Insert section body paragraph summary as YAML" },
    { id = "section-body-overview-yaml", label = "Copy section body overview summary as YAML" },
    { id = "section-body-line-yaml", label = "Copy section body line summary as YAML" },
    { id = "section-body-vocabulary-yaml", label = "Copy section body vocabulary summary as YAML" },
    { id = "section-body-sentence-yaml", label = "Copy section body sentence summary as YAML" },
    { id = "section-body-paragraph-yaml", label = "Copy section body paragraph summary as YAML" },
    { id = "section-body-insert-overview-html", label = "Insert section body overview summary as HTML" },
    { id = "section-body-insert-line-html", label = "Insert section body line summary as HTML" },
    { id = "section-body-insert-vocabulary-html", label = "Insert section body vocabulary summary as HTML" },
    { id = "section-body-insert-sentence-html", label = "Insert section body sentence summary as HTML" },
    { id = "section-body-insert-paragraph-html", label = "Insert section body paragraph summary as HTML" },
    { id = "section-body-overview-html", label = "Copy section body overview summary as HTML" },
    { id = "section-body-line-html", label = "Copy section body line summary as HTML" },
    { id = "section-body-vocabulary-html", label = "Copy section body vocabulary summary as HTML" },
    { id = "section-body-sentence-html", label = "Copy section body sentence summary as HTML" },
    { id = "section-body-paragraph-html", label = "Copy section body paragraph summary as HTML" },
    { id = "section-body-overview-tsv", label = "Copy section body overview summary as TSV" },
    { id = "section-body-line-tsv", label = "Copy section body line summary as TSV" },
    { id = "section-body-vocabulary-tsv", label = "Copy section body vocabulary summary as TSV" },
    { id = "section-body-sentence-tsv", label = "Copy section body sentence summary as TSV" },
    { id = "section-body-paragraph-tsv", label = "Copy section body paragraph summary as TSV" },
    { id = "section-body-overview-csv", label = "Copy section body overview summary as CSV" },
    { id = "section-body-line-csv", label = "Copy section body line summary as CSV" },
    { id = "section-body-vocabulary-csv", label = "Copy section body vocabulary summary as CSV" },
    { id = "section-body-sentence-csv", label = "Copy section body sentence summary as CSV" },
    { id = "section-body-paragraph-csv", label = "Copy section body paragraph summary as CSV" },
    { id = "section-body-insert-overview-table", label = "Insert section body overview summary as table" },
    { id = "section-body-insert-line-table", label = "Insert section body line summary as table" },
    { id = "section-body-insert-vocabulary-table", label = "Insert section body vocabulary summary as table" },
    { id = "section-body-insert-sentence-table", label = "Insert section body sentence summary as table" },
    { id = "section-body-insert-paragraph-table", label = "Insert section body paragraph summary as table" },
    { id = "section-body-overview-table", label = "Copy section body overview summary as table" },
    { id = "section-body-line-table", label = "Copy section body line summary as table" },
    { id = "section-body-vocabulary-table", label = "Copy section body vocabulary summary as table" },
    { id = "section-body-sentence-table", label = "Copy section body sentence summary as table" },
    { id = "section-body-paragraph-table", label = "Copy section body paragraph summary as table" },
    { id = "section-body-insert-overview-json", label = "Insert section body overview summary as JSON" },
    { id = "section-body-insert-line-json", label = "Insert section body line summary as JSON" },
    { id = "section-body-insert-vocabulary-json", label = "Insert section body vocabulary summary as JSON" },
    { id = "section-body-insert-sentence-json", label = "Insert section body sentence summary as JSON" },
    { id = "section-body-insert-paragraph-json", label = "Insert section body paragraph summary as JSON" },
    { id = "section-body-overview-json", label = "Copy section body overview summary as JSON" },
    { id = "section-body-line-json", label = "Copy section body line summary as JSON" },
    { id = "section-body-vocabulary-json", label = "Copy section body vocabulary summary as JSON" },
    { id = "section-body-sentence-json", label = "Copy section body sentence summary as JSON" },
    { id = "section-body-paragraph-json", label = "Copy section body paragraph summary as JSON" },
    { id = "section-body-insert-overview-summary", label = "Insert section body overview summary" },
    { id = "section-body-insert-line-summary", label = "Insert section body line summary" },
    { id = "section-body-insert-vocabulary-summary", label = "Insert section body vocabulary summary" },
    { id = "section-body-insert-sentence-summary", label = "Insert section body sentence summary" },
    { id = "section-body-insert-paragraph-summary", label = "Insert section body paragraph summary" },
    { id = "section-body-copy-overview-summary", label = "Copy section body overview summary" },
    { id = "section-body-copy-line-summary", label = "Copy section body line summary" },
    { id = "section-body-copy-vocabulary-summary", label = "Copy section body vocabulary summary" },
    { id = "section-body-copy-sentence-summary", label = "Copy section body sentence summary" },
    { id = "section-body-copy-paragraph-summary", label = "Copy section body paragraph summary" },
    { id = "section-body-first-line-number", label = "Insert section body first line number" },
    { id = "section-body-last-line-number", label = "Insert section body last line number" },
    { id = "section-body-shortest-line-number", label = "Insert section body shortest line number" },
    { id = "section-body-longest-line-number", label = "Insert section body longest line number" },
    { id = "section-body-middle-line-number", label = "Insert section body middle line number" },
    { id = "section-body-first-paragraph-column", label = "Insert section body first paragraph column" },
    { id = "section-body-last-paragraph-column", label = "Insert section body last paragraph column" },
    { id = "section-body-shortest-paragraph-column", label = "Insert section body shortest paragraph column" },
    { id = "section-body-longest-paragraph-column", label = "Insert section body longest paragraph column" },
    { id = "section-body-middle-paragraph-column", label = "Insert section body middle paragraph column" },
    { id = "section-body-first-sentence-column", label = "Insert section body first sentence column" },
    { id = "section-body-last-sentence-column", label = "Insert section body last sentence column" },
    { id = "section-body-shortest-sentence-column", label = "Insert section body shortest sentence column" },
    { id = "section-body-longest-sentence-column", label = "Insert section body longest sentence column" },
    { id = "section-body-middle-sentence-column", label = "Insert section body middle sentence column" },
    { id = "section-body-first-sentence-line", label = "Insert section body first sentence line" },
    { id = "section-body-last-sentence-line", label = "Insert section body last sentence line" },
    { id = "section-body-shortest-sentence-line", label = "Insert section body shortest sentence line" },
    { id = "section-body-longest-sentence-line", label = "Insert section body longest sentence line" },
    { id = "section-body-middle-sentence-line", label = "Insert section body middle sentence line" },
    { id = "section-body-first-paragraph-line", label = "Insert section body first paragraph line" },
    { id = "section-body-last-paragraph-line", label = "Insert section body last paragraph line" },
    { id = "section-body-shortest-paragraph-line", label = "Insert section body shortest paragraph line" },
    { id = "section-body-longest-paragraph-line", label = "Insert section body longest paragraph line" },
    { id = "section-body-middle-paragraph-line", label = "Insert section body middle paragraph line" },
    { id = "section-body-first-word-column", label = "Insert section body first word column" },
    { id = "section-body-last-word-column", label = "Insert section body last word column" },
    { id = "section-body-longest-word-column", label = "Insert section body longest word column" },
    { id = "section-body-shortest-word-column", label = "Insert section body shortest word column" },
    { id = "section-body-common-word-column", label = "Insert section body most common word column" },
    { id = "section-body-first-word-line", label = "Insert section body first word line" },
    { id = "section-body-last-word-line", label = "Insert section body last word line" },
    { id = "section-body-longest-word-line", label = "Insert section body longest word line" },
    { id = "section-body-shortest-word-line", label = "Insert section body shortest word line" },
    { id = "section-body-common-word-line", label = "Insert section body most common word line" },
    { id = "section-body-first-word-occurrences", label = "Insert section body first word occurrences" },
    { id = "section-body-last-word-occurrences", label = "Insert section body last word occurrences" },
    { id = "section-body-longest-word-occurrences", label = "Insert section body longest word occurrences" },
    { id = "section-body-shortest-word-occurrences", label = "Insert section body shortest word occurrences" },
    { id = "section-body-common-word-occurrences", label = "Insert section body most common word occurrences" },
    { id = "section-body-keep-two-occurrence-words", label = "Keep only section body words occurring twice" },
    { id = "section-body-keep-three-to-five-occurrence-words", label = "Keep only section body words occurring 3-5 times" },
    { id = "section-body-keep-six-to-ten-occurrence-words", label = "Keep only section body words occurring 6-10 times" },
    { id = "section-body-keep-eleven-to-twenty-occurrence-words", label = "Keep only section body words occurring 11-20 times" },
    { id = "section-body-keep-twenty-one-plus-occurrence-words", label = "Keep only section body words occurring 21+ times" },
    { id = "section-body-remove-two-occurrence-words", label = "Remove section body words occurring twice" },
    { id = "section-body-remove-three-to-five-occurrence-words", label = "Remove section body words occurring 3-5 times" },
    { id = "section-body-remove-six-to-ten-occurrence-words", label = "Remove section body words occurring 6-10 times" },
    { id = "section-body-remove-eleven-to-twenty-occurrence-words", label = "Remove section body words occurring 11-20 times" },
    { id = "section-body-remove-twenty-one-plus-occurrence-words", label = "Remove section body words occurring 21+ times" },
    { id = "section-body-insert-two-occurrence-words", label = "Insert section body words occurring twice" },
    { id = "section-body-insert-three-to-five-occurrence-words", label = "Insert section body words occurring 3-5 times" },
    { id = "section-body-insert-six-to-ten-occurrence-words", label = "Insert section body words occurring 6-10 times" },
    { id = "section-body-insert-eleven-to-twenty-occurrence-words", label = "Insert section body words occurring 11-20 times" },
    { id = "section-body-insert-twenty-one-plus-occurrence-words", label = "Insert section body words occurring 21+ times" },
    { id = "section-body-copy-two-occurrence-words", label = "Copy section body words occurring twice" },
    { id = "section-body-copy-three-to-five-occurrence-words", label = "Copy section body words occurring 3-5 times" },
    { id = "section-body-copy-six-to-ten-occurrence-words", label = "Copy section body words occurring 6-10 times" },
    { id = "section-body-copy-eleven-to-twenty-occurrence-words", label = "Copy section body words occurring 11-20 times" },
    { id = "section-body-copy-twenty-one-plus-occurrence-words", label = "Copy section body words occurring 21+ times" },
    { id = "section-body-two-occurrence-word-percentage", label = "Insert section body words occurring twice percentage" },
    { id = "section-body-three-to-five-occurrence-word-percentage", label = "Insert section body words occurring 3-5 times percentage" },
    { id = "section-body-six-to-ten-occurrence-word-percentage", label = "Insert section body words occurring 6-10 times percentage" },
    { id = "section-body-eleven-to-twenty-occurrence-word-percentage", label = "Insert section body words occurring 11-20 times percentage" },
    { id = "section-body-twenty-one-plus-occurrence-word-percentage", label = "Insert section body words occurring 21+ times percentage" },
    { id = "section-body-two-occurrence-word-count", label = "Insert section body words occurring twice count" },
    { id = "section-body-three-to-five-occurrence-word-count", label = "Insert section body words occurring 3-5 times count" },
    { id = "section-body-six-to-ten-occurrence-word-count", label = "Insert section body words occurring 6-10 times count" },
    { id = "section-body-eleven-to-twenty-occurrence-word-count", label = "Insert section body words occurring 11-20 times count" },
    { id = "section-body-twenty-one-plus-occurrence-word-count", label = "Insert section body words occurring 21+ times count" },
    { id = "section-body-copy-first-line", label = "Copy section body first line" },
    { id = "section-body-copy-last-line", label = "Copy section body last line" },
    { id = "section-body-copy-shortest-line", label = "Copy section body shortest line" },
    { id = "section-body-copy-longest-line", label = "Copy section body longest line" },
    { id = "section-body-copy-middle-line", label = "Copy section body middle line" },
    { id = "section-body-copy-first-paragraph", label = "Copy section body first paragraph" },
    { id = "section-body-copy-last-paragraph", label = "Copy section body last paragraph" },
    { id = "section-body-copy-shortest-paragraph", label = "Copy section body shortest paragraph" },
    { id = "section-body-copy-longest-paragraph", label = "Copy section body longest paragraph" },
    { id = "section-body-copy-middle-paragraph", label = "Copy section body middle paragraph" },
    { id = "section-body-copy-first-sentence", label = "Copy section body first sentence" },
    { id = "section-body-copy-last-sentence", label = "Copy section body last sentence" },
    { id = "section-body-copy-shortest-sentence", label = "Copy section body shortest sentence" },
    { id = "section-body-copy-longest-sentence", label = "Copy section body longest sentence" },
    { id = "section-body-copy-middle-sentence", label = "Copy section body middle sentence" },
    { id = "section-body-first-word", label = "Copy section body first word" },
    { id = "section-body-last-word", label = "Copy section body last word" },
    { id = "section-body-longest-word", label = "Copy section body longest word" },
    { id = "section-body-shortest-word", label = "Copy section body shortest word" },
    { id = "section-body-common-word", label = "Copy section body most common word" },
    { id = "section-body-paragraphs-list", label = "Copy section body paragraphs" },
    { id = "section-body-paragraphs-numbered", label = "Copy section body paragraphs numbered" },
    { id = "section-body-paragraphs-unique", label = "Copy unique section body paragraphs" },
    { id = "section-body-paragraphs-long", label = "Copy long section body paragraphs" },
    { id = "section-body-paragraphs-counts", label = "Copy section body paragraphs with word counts" },
    { id = "section-body-sentences-list", label = "Copy section body sentences" },
    { id = "section-body-sentences-numbered", label = "Copy section body sentences numbered" },
    { id = "section-body-sentences-unique", label = "Copy unique section body sentences" },
    { id = "section-body-sentences-long", label = "Copy long section body sentences" },
    { id = "section-body-sentences-counts", label = "Copy section body sentences with word counts" },
    { id = "section-body-copy-json", label = "Copy section body as JSON string" },
    { id = "section-body-copy-inline-code", label = "Copy section body as inline code" },
    { id = "section-body-copy-numbered", label = "Copy section body as numbered lines" },
    { id = "section-body-copy-html-pre", label = "Copy section body as HTML <pre>" },
    { id = "section-body-copy-fence", label = "Copy section body as fenced block" },
    { id = "section-body-lines-alpha", label = "Sort section body lines alphabetically" },
    { id = "section-body-lines-reverse", label = "Reverse section body lines" },
    { id = "section-body-lines-length", label = "Sort section body lines by length" },
    { id = "section-body-lines-dedupe", label = "Dedupe section body lines" },
    { id = "section-body-lines-number", label = "Number section body lines" },
    { id = "section-body-lines-alpha-desc", label = "Sort section body lines reverse alphabetically" },
    { id = "section-body-lines-length-desc", label = "Sort section body lines by length descending" },
    { id = "section-body-lines-words-asc", label = "Sort section body lines by word count" },
    { id = "section-body-lines-words-desc", label = "Sort section body lines by word count descending" },
    { id = "section-body-lines-indent", label = "Sort section body lines by indentation" },
    { id = "section-body-longest-paragraph", label = "Insert section body longest paragraph length" },
    { id = "section-body-shortest-paragraph", label = "Insert section body shortest paragraph length" },
    { id = "section-body-average-paragraph", label = "Insert section body average paragraph length" },
    { id = "section-body-longest-paragraph-text", label = "Insert section body longest paragraph text" },
    { id = "section-body-paragraphs-per-heading", label = "Insert section body paragraphs per heading" },
    { id = "section-body-keep-one-line-paragraphs", label = "Keep only section body 1-line paragraphs" },
    { id = "section-body-keep-two-line-paragraphs", label = "Keep only section body 2-line paragraphs" },
    { id = "section-body-keep-three-to-five-line-paragraphs", label = "Keep only section body 3-5 line paragraphs" },
    { id = "section-body-keep-six-to-ten-line-paragraphs", label = "Keep only section body 6-10 line paragraphs" },
    { id = "section-body-keep-eleven-plus-line-paragraphs", label = "Keep only section body 11+ line paragraphs" },
    { id = "section-body-remove-one-line-paragraphs", label = "Remove section body 1-line paragraphs" },
    { id = "section-body-remove-two-line-paragraphs", label = "Remove section body 2-line paragraphs" },
    { id = "section-body-remove-three-to-five-line-paragraphs", label = "Remove section body 3-5 line paragraphs" },
    { id = "section-body-remove-six-to-ten-line-paragraphs", label = "Remove section body 6-10 line paragraphs" },
    { id = "section-body-remove-eleven-plus-line-paragraphs", label = "Remove section body 11+ line paragraphs" },
    { id = "section-body-insert-one-line-paragraphs", label = "Insert section body 1-line paragraphs" },
    { id = "section-body-insert-two-line-paragraphs", label = "Insert section body 2-line paragraphs" },
    { id = "section-body-insert-three-to-five-line-paragraphs", label = "Insert section body 3-5 line paragraphs" },
    { id = "section-body-insert-six-to-ten-line-paragraphs", label = "Insert section body 6-10 line paragraphs" },
    { id = "section-body-insert-eleven-plus-line-paragraphs", label = "Insert section body 11+ line paragraphs" },
    { id = "section-body-1-10-word-paragraph-percentage", label = "Insert section body 1-10 word paragraph percentage" },
    { id = "section-body-11-25-word-paragraph-percentage", label = "Insert section body 11-25 word paragraph percentage" },
    { id = "section-body-26-50-word-paragraph-percentage", label = "Insert section body 26-50 word paragraph percentage" },
    { id = "section-body-51-100-word-paragraph-percentage", label = "Insert section body 51-100 word paragraph percentage" },
    { id = "section-body-101-plus-word-paragraph-percentage", label = "Insert section body 101+ word paragraph percentage" },
    { id = "section-body-1-10-word-paragraph-count", label = "Insert section body 1-10 word paragraph count" },
    { id = "section-body-11-25-word-paragraph-count", label = "Insert section body 11-25 word paragraph count" },
    { id = "section-body-26-50-word-paragraph-count", label = "Insert section body 26-50 word paragraph count" },
    { id = "section-body-51-100-word-paragraph-count", label = "Insert section body 51-100 word paragraph count" },
    { id = "section-body-101-plus-word-paragraph-count", label = "Insert section body 101+ word paragraph count" },
    { id = "section-body-keep-1-10-word-paragraphs", label = "Keep only section body 1-10 word paragraphs" },
    { id = "section-body-keep-11-25-word-paragraphs", label = "Keep only section body 11-25 word paragraphs" },
    { id = "section-body-keep-26-50-word-paragraphs", label = "Keep only section body 26-50 word paragraphs" },
    { id = "section-body-keep-51-100-word-paragraphs", label = "Keep only section body 51-100 word paragraphs" },
    { id = "section-body-keep-101-plus-word-paragraphs", label = "Keep only section body 101+ word paragraphs" },
    { id = "section-body-remove-1-10-word-paragraphs", label = "Remove section body 1-10 word paragraphs" },
    { id = "section-body-remove-11-25-word-paragraphs", label = "Remove section body 11-25 word paragraphs" },
    { id = "section-body-remove-26-50-word-paragraphs", label = "Remove section body 26-50 word paragraphs" },
    { id = "section-body-remove-51-100-word-paragraphs", label = "Remove section body 51-100 word paragraphs" },
    { id = "section-body-remove-101-plus-word-paragraphs", label = "Remove section body 101+ word paragraphs" },
    { id = "section-body-insert-1-10-word-paragraphs", label = "Insert section body 1-10 word paragraphs" },
    { id = "section-body-insert-11-25-word-paragraphs", label = "Insert section body 11-25 word paragraphs" },
    { id = "section-body-insert-26-50-word-paragraphs", label = "Insert section body 26-50 word paragraphs" },
    { id = "section-body-insert-51-100-word-paragraphs", label = "Insert section body 51-100 word paragraphs" },
    { id = "section-body-insert-101-plus-word-paragraphs", label = "Insert section body 101+ word paragraphs" },
    { id = "section-body-keep-one-sentence-paragraphs", label = "Keep only section body 1-sentence paragraphs" },
    { id = "section-body-keep-two-sentence-paragraphs", label = "Keep only section body 2-sentence paragraphs" },
    { id = "section-body-keep-three-to-five-sentence-paragraphs", label = "Keep only section body 3-5 sentence paragraphs" },
    { id = "section-body-keep-six-to-ten-sentence-paragraphs", label = "Keep only section body 6-10 sentence paragraphs" },
    { id = "section-body-keep-eleven-plus-sentence-paragraphs", label = "Keep only section body 11+ sentence paragraphs" },
    { id = "section-body-remove-one-sentence-paragraphs", label = "Remove section body 1-sentence paragraphs" },
    { id = "section-body-remove-two-sentence-paragraphs", label = "Remove section body 2-sentence paragraphs" },
    { id = "section-body-remove-three-to-five-sentence-paragraphs", label = "Remove section body 3-5 sentence paragraphs" },
    { id = "section-body-remove-six-to-ten-sentence-paragraphs", label = "Remove section body 6-10 sentence paragraphs" },
    { id = "section-body-remove-eleven-plus-sentence-paragraphs", label = "Remove section body 11+ sentence paragraphs" },
    { id = "section-body-one-sentence-paragraph-percentage", label = "Insert section body 1-sentence paragraph percentage" },
    { id = "section-body-two-sentence-paragraph-percentage", label = "Insert section body 2-sentence paragraph percentage" },
    { id = "section-body-three-to-five-sentence-paragraph-percentage", label = "Insert section body 3-5 sentence paragraph percentage" },
    { id = "section-body-six-to-ten-sentence-paragraph-percentage", label = "Insert section body 6-10 sentence paragraph percentage" },
    { id = "section-body-eleven-plus-sentence-paragraph-percentage", label = "Insert section body 11+ sentence paragraph percentage" },
    { id = "section-body-one-sentence-paragraph-count", label = "Insert section body 1-sentence paragraph count" },
    { id = "section-body-two-sentence-paragraph-count", label = "Insert section body 2-sentence paragraph count" },
    { id = "section-body-three-to-five-sentence-paragraph-count", label = "Insert section body 3-5 sentence paragraph count" },
    { id = "section-body-six-to-ten-sentence-paragraph-count", label = "Insert section body 6-10 sentence paragraph count" },
    { id = "section-body-eleven-plus-sentence-paragraph-count", label = "Insert section body 11+ sentence paragraph count" },
    { id = "section-body-insert-one-sentence-paragraphs", label = "Insert section body 1-sentence paragraphs" },
    { id = "section-body-insert-two-sentence-paragraphs", label = "Insert section body 2-sentence paragraphs" },
    { id = "section-body-insert-three-to-five-sentence-paragraphs", label = "Insert section body 3-5 sentence paragraphs" },
    { id = "section-body-insert-six-to-ten-sentence-paragraphs", label = "Insert section body 6-10 sentence paragraphs" },
    { id = "section-body-insert-eleven-plus-sentence-paragraphs", label = "Insert section body 11+ sentence paragraphs" },
    { id = "section-body-keep-up-to-80-char-paragraphs", label = "Keep only section body paragraphs up to 80 characters" },
    { id = "section-body-keep-81-200-char-paragraphs", label = "Keep only section body paragraphs with 81-200 characters" },
    { id = "section-body-keep-201-500-char-paragraphs", label = "Keep only section body paragraphs with 201-500 characters" },
    { id = "section-body-keep-501-1000-char-paragraphs", label = "Keep only section body paragraphs with 501-1000 characters" },
    { id = "section-body-keep-over-1000-char-paragraphs", label = "Keep only section body paragraphs over 1000 characters" },
    { id = "section-body-remove-up-to-80-char-paragraphs", label = "Remove section body paragraphs up to 80 characters" },
    { id = "section-body-remove-81-200-char-paragraphs", label = "Remove section body paragraphs with 81-200 characters" },
    { id = "section-body-remove-201-500-char-paragraphs", label = "Remove section body paragraphs with 201-500 characters" },
    { id = "section-body-remove-501-1000-char-paragraphs", label = "Remove section body paragraphs with 501-1000 characters" },
    { id = "section-body-remove-over-1000-char-paragraphs", label = "Remove section body paragraphs over 1000 characters" },
    { id = "section-body-up-to-80-char-paragraph-percentage", label = "Insert section body paragraphs up to 80 characters percentage" },
    { id = "section-body-81-200-char-paragraph-percentage", label = "Insert section body paragraphs with 81-200 characters percentage" },
    { id = "section-body-201-500-char-paragraph-percentage", label = "Insert section body paragraphs with 201-500 characters percentage" },
    { id = "section-body-501-1000-char-paragraph-percentage", label = "Insert section body paragraphs with 501-1000 characters percentage" },
    { id = "section-body-over-1000-char-paragraph-percentage", label = "Insert section body paragraphs over 1000 characters percentage" },
    { id = "section-body-up-to-80-char-paragraph-count", label = "Insert section body paragraphs up to 80 characters count" },
    { id = "section-body-81-200-char-paragraph-count", label = "Insert section body paragraphs with 81-200 characters count" },
    { id = "section-body-201-500-char-paragraph-count", label = "Insert section body paragraphs with 201-500 characters count" },
    { id = "section-body-501-1000-char-paragraph-count", label = "Insert section body paragraphs with 501-1000 characters count" },
    { id = "section-body-over-1000-char-paragraph-count", label = "Insert section body paragraphs over 1000 characters count" },
    { id = "section-body-insert-up-to-80-char-paragraphs", label = "Insert section body paragraphs up to 80 characters" },
    { id = "section-body-insert-81-200-char-paragraphs", label = "Insert section body paragraphs with 81-200 characters" },
    { id = "section-body-insert-201-500-char-paragraphs", label = "Insert section body paragraphs with 201-500 characters" },
    { id = "section-body-insert-501-1000-char-paragraphs", label = "Insert section body paragraphs with 501-1000 characters" },
    { id = "section-body-insert-over-1000-char-paragraphs", label = "Insert section body paragraphs over 1000 characters" },
    { id = "section-body-copy-up-to-80-char-paragraphs", label = "Copy section body paragraphs up to 80 characters" },
    { id = "section-body-copy-81-200-char-paragraphs", label = "Copy section body paragraphs with 81-200 characters" },
    { id = "section-body-copy-201-500-char-paragraphs", label = "Copy section body paragraphs with 201-500 characters" },
    { id = "section-body-copy-501-1000-char-paragraphs", label = "Copy section body paragraphs with 501-1000 characters" },
    { id = "section-body-copy-over-1000-char-paragraphs", label = "Copy section body paragraphs over 1000 characters" },
    { id = "section-body-copy-one-sentence-paragraphs", label = "Copy section body 1-sentence paragraphs" },
    { id = "section-body-copy-two-sentence-paragraphs", label = "Copy section body 2-sentence paragraphs" },
    { id = "section-body-copy-three-to-five-sentence-paragraphs", label = "Copy section body 3-5 sentence paragraphs" },
    { id = "section-body-copy-six-to-ten-sentence-paragraphs", label = "Copy section body 6-10 sentence paragraphs" },
    { id = "section-body-copy-eleven-plus-sentence-paragraphs", label = "Copy section body 11+ sentence paragraphs" },
    { id = "section-body-copy-1-10-word-paragraphs", label = "Copy section body 1-10 word paragraphs" },
    { id = "section-body-copy-11-25-word-paragraphs", label = "Copy section body 11-25 word paragraphs" },
    { id = "section-body-copy-26-50-word-paragraphs", label = "Copy section body 26-50 word paragraphs" },
    { id = "section-body-copy-51-100-word-paragraphs", label = "Copy section body 51-100 word paragraphs" },
    { id = "section-body-copy-101-plus-word-paragraphs", label = "Copy section body 101+ word paragraphs" },
    { id = "section-body-copy-one-line-paragraphs", label = "Copy section body 1-line paragraphs" },
    { id = "section-body-copy-two-line-paragraphs", label = "Copy section body 2-line paragraphs" },
    { id = "section-body-copy-three-to-five-line-paragraphs", label = "Copy section body 3-5 line paragraphs" },
    { id = "section-body-copy-six-to-ten-line-paragraphs", label = "Copy section body 6-10 line paragraphs" },
    { id = "section-body-copy-eleven-plus-line-paragraphs", label = "Copy section body 11+ line paragraphs" },
    { id = "section-body-one-line-paragraph-percentage", label = "Insert section body 1-line paragraph percentage" },
    { id = "section-body-two-line-paragraph-percentage", label = "Insert section body 2-line paragraph percentage" },
    { id = "section-body-three-to-five-line-paragraph-percentage", label = "Insert section body 3-5 line paragraph percentage" },
    { id = "section-body-six-to-ten-line-paragraph-percentage", label = "Insert section body 6-10 line paragraph percentage" },
    { id = "section-body-eleven-plus-line-paragraph-percentage", label = "Insert section body 11+ line paragraph percentage" },
    { id = "section-body-one-line-paragraph-count", label = "Insert section body 1-line paragraph count" },
    { id = "section-body-two-line-paragraph-count", label = "Insert section body 2-line paragraph count" },
    { id = "section-body-three-to-five-line-paragraph-count", label = "Insert section body 3-5 line paragraph count" },
    { id = "section-body-six-to-ten-line-paragraph-count", label = "Insert section body 6-10 line paragraph count" },
    { id = "section-body-eleven-plus-line-paragraph-count", label = "Insert section body 11+ line paragraph count" },
    { id = "section-body-longest-sentence", label = "Insert section body longest sentence length" },
    { id = "section-body-shortest-sentence", label = "Insert section body shortest sentence length" },
    { id = "section-body-longest-sentence-text", label = "Insert section body longest sentence text" },
    { id = "section-body-sentences-per-paragraph", label = "Insert section body sentences per paragraph" },
    { id = "section-body-long-sentences", label = "Insert section body long sentence count" },
    { id = "section-body-shortest-line", label = "Insert section body shortest line length" },
    { id = "section-body-average-line", label = "Insert section body average line length" },
    { id = "section-body-blank-lines", label = "Insert section body blank line count" },
    { id = "section-body-nonblank-lines", label = "Insert section body nonblank line count" },
    { id = "section-body-longest-line-text", label = "Insert section body longest line text" },
    { id = "section-body-second-word", label = "Insert section body second most common word" },
    { id = "section-body-least-word", label = "Insert section body least common word" },
    { id = "section-body-hapax", label = "Insert section body hapax count" },
    { id = "section-body-longest-word-length", label = "Insert section body longest word length" },
    { id = "section-body-shortest-word-length", label = "Insert section body shortest word length" },
    { id = "section-body-vocab-frequency", label = "Copy section body vocabulary by frequency" },
    { id = "section-body-vocab-top", label = "Copy section body top 10 words" },
    { id = "section-body-vocab-alphabetical", label = "Copy section body vocabulary alphabetically" },
    { id = "section-body-vocab-hapax", label = "Copy section body hapax words" },
    { id = "section-body-vocab-json", label = "Copy section body vocabulary as JSON" },
    { id = "section-body-unique-words", label = "Insert section body unique word count" },
    { id = "section-body-longest-line", label = "Insert section body longest line length" },
    { id = "section-body-average-word-length", label = "Insert section body average word length" },
    { id = "section-body-sentences", label = "Insert section body sentence count" },
    { id = "section-body-reading-time", label = "Insert section body reading time" },
    { id = "section-body-markdown-links", label = "Insert section body Markdown link count" },
    { id = "section-body-wiki-links", label = "Insert section body wiki link count" },
    { id = "section-body-tags", label = "Insert section body tag count" },
    { id = "section-body-code-fences", label = "Insert section body code fence count" },
    { id = "section-body-table-rows", label = "Insert section body table row count" },
    { id = "section-body-characters", label = "Insert section body character count" },
    { id = "section-body-words", label = "Insert section body word count" },
    { id = "section-body-lines", label = "Insert section body line count" },
    { id = "section-body-paragraphs", label = "Insert section body paragraph count" },
    { id = "section-body-headings", label = "Insert section body heading count" },
    { id = "section-body-strip-links", label = "Strip Markdown links from section body" },
    { id = "section-body-strip-wiki", label = "Strip wiki links from section body" },
    { id = "section-body-strip-tags", label = "Strip tags from section body" },
    { id = "section-body-strip-emphasis", label = "Strip emphasis from section body" },
    { id = "section-body-strip-code", label = "Strip inline code from section body" },
    { id = "section-body-note", label = "Convert section body to note callout" },
    { id = "section-body-tip", label = "Convert section body to tip callout" },
    { id = "section-body-important", label = "Convert section body to important callout" },
    { id = "section-body-warning", label = "Convert section body to warning callout" },
    { id = "section-body-caution", label = "Convert section body to caution callout" },
    { id = "section-body-quote", label = "Convert section body to blockquote" },
    { id = "section-body-bullets", label = "Convert section body to bullet list" },
    { id = "section-body-ordered", label = "Convert section body to ordered list" },
    { id = "section-body-tasks", label = "Convert section body to task list" },
    { id = "section-body-plain", label = "Strip section body prefixes" },
    { id = "section-body-bold", label = "Toggle bold on section body" },
    { id = "section-body-italic", label = "Toggle italic on section body" },
    { id = "section-body-code", label = "Toggle inline code on section body" },
    { id = "section-body-strike", label = "Toggle strikethrough on section body" },
    { id = "section-body-highlight", label = "Toggle highlight on section body" },
    { id = "section-body-upper", label = "Uppercase section body" },
    { id = "section-body-lower", label = "Lowercase section body" },
    { id = "section-body-title", label = "Title-case section body" },
    { id = "section-body-sentence", label = "Sentence-case section body" },
    { id = "section-body-toggle", label = "Toggle case of section body" },
    { id = "section-sort-alpha", label = "Sort section paragraphs alphabetically" },
    { id = "section-sort-reverse", label = "Reverse section paragraphs" },
    { id = "section-sort-length", label = "Sort section paragraphs by length" },
    { id = "section-sort-words", label = "Sort section paragraphs by word count" },
    { id = "section-sort-alpha-desc", label = "Sort section paragraphs reverse alphabetically" },
    { id = "section-sort-length-desc", label = "Sort section paragraphs by length descending" },
    { id = "section-sort-words-desc", label = "Sort section paragraphs by word count descending" },
    { id = "section-sort-lines", label = "Sort section paragraphs by line count" },
    { id = "section-sort-lines-desc", label = "Sort section paragraphs by line count descending" },
    { id = "section-dedupe", label = "Dedupe section paragraphs" },
    { id = "section-strip-links", label = "Strip Markdown links from section" },
    { id = "section-strip-wiki", label = "Strip wiki links from section" },
    { id = "section-strip-tags", label = "Strip tags from section" },
    { id = "section-strip-emphasis", label = "Strip emphasis from section" },
    { id = "section-strip-code", label = "Strip inline code from section" },
    { id = "section-copy-markdown-links", label = "Copy section Markdown links" },
    { id = "section-copy-wiki-links", label = "Copy section wiki links" },
    { id = "section-copy-tags", label = "Copy section tags" },
    { id = "section-copy-fences", label = "Copy section code blocks" },
    { id = "section-copy-tables", label = "Copy section table rows" },
    { id = "section-markdown-links", label = "Insert section Markdown link count" },
    { id = "section-wiki-links", label = "Insert section wiki link count" },
    { id = "section-tags", label = "Insert section tag count" },
    { id = "section-code-fences", label = "Insert section code fence count" },
    { id = "section-table-rows", label = "Insert section table row count" },
    { id = "section-characters", label = "Insert section character count" },
    { id = "section-words", label = "Insert section word count" },
    { id = "section-lines", label = "Insert section line count" },
    { id = "section-paragraphs", label = "Insert section paragraph count" },
    { id = "section-longest-paragraph", label = "Insert section longest paragraph length" },
    { id = "section-shortest-paragraph", label = "Insert section shortest paragraph length" },
    { id = "section-average-paragraph", label = "Insert section average paragraph length" },
    { id = "section-longest-paragraph-text", label = "Insert section longest paragraph text" },
    { id = "section-paragraphs-per-heading", label = "Insert section paragraphs per heading" },
    { id = "section-headings", label = "Insert section heading count" },
    { id = "section-unique-words", label = "Insert section unique word count" },
    { id = "section-longest-line", label = "Insert section longest line length" },
    { id = "section-shortest-line", label = "Insert section shortest line length" },
    { id = "section-average-line", label = "Insert section average line length" },
    { id = "section-blank-lines", label = "Insert section blank line count" },
    { id = "section-nonblank-lines", label = "Insert section nonblank line count" },
    { id = "section-longest-line-text", label = "Insert section longest line text" },
    { id = "section-average-word-length", label = "Insert section average word length" },
    { id = "section-sentences", label = "Insert section sentence count" },
    { id = "section-longest-sentence", label = "Insert section longest sentence length" },
    { id = "section-shortest-sentence", label = "Insert section shortest sentence length" },
    { id = "section-longest-sentence-text", label = "Insert section longest sentence text" },
    { id = "section-sentences-per-paragraph", label = "Insert section sentences per paragraph" },
    { id = "section-long-sentences", label = "Insert section long sentence count" },
    { id = "section-reading-time", label = "Insert section reading time" },
    { id = "section-longest-word", label = "Insert section longest word" },
    { id = "section-shortest-word", label = "Insert section shortest word" },
    { id = "section-average-sentence", label = "Insert section average sentence length" },
    { id = "section-type-token", label = "Insert section type-token ratio" },
    { id = "section-common-word", label = "Insert section most common word" },
    { id = "section-second-word", label = "Insert section second most common word" },
    { id = "section-least-word", label = "Insert section least common word" },
    { id = "section-hapax", label = "Insert section hapax count" },
    { id = "section-longest-word-length", label = "Insert section longest word length" },
    { id = "section-shortest-word-length", label = "Insert section shortest word length" },
    { id = "section-copy", label = "Copy current heading section" },
    { id = "section-copy-json", label = "Copy section as JSON string" },
    { id = "section-vocab-frequency", label = "Copy section vocabulary by frequency" },
    { id = "section-vocab-top", label = "Copy section top 10 words" },
    { id = "section-vocab-alphabetical", label = "Copy section vocabulary alphabetically" },
    { id = "section-vocab-hapax", label = "Copy section hapax words" },
    { id = "section-vocab-json", label = "Copy section vocabulary as JSON" },
    { id = "section-copy-code", label = "Copy section as inline code" },
    { id = "section-copy-numbered", label = "Copy section as numbered lines" },
    { id = "section-copy-html-pre", label = "Copy section as HTML <pre>" },
    { id = "section-copy-fence", label = "Copy section as fenced block" },
    { id = "section-duplicate", label = "Duplicate current heading section" },
    { id = "section-delete", label = "Delete current heading section" },
    { id = "paragraph-quote", label = "Convert paragraph to blockquote" },
    { id = "paragraph-bullets", label = "Convert paragraph to bullet list" },
    { id = "paragraph-ordered", label = "Convert paragraph to ordered list" },
    { id = "paragraph-tasks", label = "Convert paragraph to task list" },
    { id = "paragraph-plain", label = "Remove Markdown prefixes from paragraph" },
    { id = "paragraph-upper", label = "Uppercase current paragraph" },
    { id = "paragraph-lower", label = "Lowercase current paragraph" },
    { id = "paragraph-title", label = "Title-case current paragraph" },
    { id = "paragraph-sentence", label = "Sentence-case current paragraph" },
    { id = "paragraph-toggle", label = "Toggle case of current paragraph" },
    { id = "paragraph-join-lines", label = "Join paragraph lines" },
    { id = "paragraph-normalize-spaces", label = "Normalize paragraph spaces" },
    { id = "paragraph-split-sentences", label = "Split paragraph into sentences" },
    { id = "paragraph-wrap-72", label = "Wrap paragraph at 72 columns" },
    { id = "paragraph-wrap-80", label = "Wrap paragraph at 80 columns" },
    { id = "paragraph-bold", label = "Toggle bold on current paragraph" },
    { id = "paragraph-italic", label = "Toggle italic on current paragraph" },
    { id = "paragraph-code", label = "Toggle inline code on current paragraph" },
    { id = "paragraph-strike", label = "Toggle strikethrough on current paragraph" },
    { id = "paragraph-highlight", label = "Toggle highlight on current paragraph" },
    { id = "paragraph-count", label = "Insert paragraph count" },
    { id = "paragraph-words", label = "Insert paragraph word count" },
    { id = "paragraph-average", label = "Insert average paragraph words" },
    { id = "longest-paragraph-words", label = "Insert longest paragraph word count" },
    { id = "longest-paragraph-text", label = "Insert longest paragraph text" },
    { id = "copy-paragraph", label = "Copy current paragraph" },
    { id = "cut-paragraph", label = "Cut current paragraph" },
    { id = "copy-paragraph-quote", label = "Copy paragraph as blockquote" },
    { id = "copy-paragraph-comment", label = "Copy paragraph as Lua comment" },
    { id = "copy-paragraph-bullets", label = "Copy paragraph as bullet list" },
    { id = "copy-paragraph-json", label = "Copy paragraph as JSON string" },
    { id = "copy-paragraph-code", label = "Copy paragraph as inline code" },
    { id = "copy-paragraph-numbered", label = "Copy paragraph as numbered lines" },
    { id = "copy-paragraph-html-pre", label = "Copy paragraph as HTML <pre>" },
    { id = "copy-paragraph-fence", label = "Copy paragraph as fenced block" },
    { id = "cursor-word-start", label = "Move cursor to word start" },
    { id = "cursor-word-end", label = "Move cursor to word end" },
    { id = "cursor-next-sentence", label = "Move cursor to next sentence" },
    { id = "cursor-prev-sentence", label = "Move cursor to previous sentence" },
    { id = "next-inline-link", label = "Move cursor to next inline link" },
    { id = "prev-inline-link", label = "Move cursor to previous inline link" },
    { id = "next-wiki-link", label = "Move cursor to next wiki link" },
    { id = "prev-wiki-link", label = "Move cursor to previous wiki link" },
    { id = "next-any-link", label = "Move cursor to next link" },
    { id = "prev-any-link", label = "Move cursor to previous link" },
    { id = "prev-heading", label = "Previous heading  (Ctrl+Shift+Up)" },
    { id = "next-h1", label = "Select next H1 heading" },
    { id = "prev-h1", label = "Select previous H1 heading" },
    { id = "next-h2", label = "Select next H2 heading" },
    { id = "prev-h2", label = "Select previous H2 heading" },
    { id = "next-h3", label = "Select next H3 heading" },
    { id = "prev-h3", label = "Select previous H3 heading" },
    { id = "next-h4", label = "Select next H4 heading" },
    { id = "prev-h4", label = "Select previous H4 heading" },
    { id = "next-h5", label = "Select next H5 heading" },
    { id = "prev-h5", label = "Select previous H5 heading" },
    { id = "next-heading", label = "Next heading  (Ctrl+Shift+Down)" },
    { id = "collapse-headings", label = "Collapse all headings" },
    { id = "expand-headings", label = "Expand all headings" },
    { id = "duplicate-cell", label = "Duplicate selected cell  (Alt+D)" },
    { id = "comment-line", label = "Toggle line comment  (Ctrl+/)" },
    { id = "word-upper", label = "Uppercase current word" },
    { id = "word-lower", label = "Lowercase current word" },
    { id = "word-title", label = "Title-case current word" },
    { id = "word-bold", label = "Toggle bold on current word" },
    { id = "word-italic", label = "Toggle italic on current word" },
    { id = "word-code", label = "Toggle inline code on current word" },
    { id = "word-strike", label = "Toggle strikethrough on current word" },
    { id = "word-highlight", label = "Toggle highlight on current word" },
    { id = "word-duplicate", label = "Duplicate current word" },
    { id = "word-delete", label = "Delete current word" },
    { id = "word-reverse", label = "Reverse current word" },
    { id = "word-move-left", label = "Move current word left" },
    { id = "word-move-right", label = "Move current word right" },
    { id = "word-snake", label = "Convert current word to snake_case" },
    { id = "word-kebab", label = "Convert current word to kebab-case" },
    { id = "word-camel", label = "Convert current word to camelCase" },
    { id = "word-pascal", label = "Convert current word to PascalCase" },
    { id = "word-constant", label = "Convert current word to CONSTANT_CASE" },
    { id = "word-double-quote", label = "Wrap current word in double quotes" },
    { id = "word-single-quote", label = "Wrap current word in single quotes" },
    { id = "word-parentheses", label = "Wrap current word in parentheses" },
    { id = "word-brackets", label = "Wrap current word in brackets" },
    { id = "word-braces", label = "Wrap current word in braces" },
    { id = "next-word-occurrence", label = "Select next occurrence of word" },
    { id = "prev-word-occurrence", label = "Select previous occurrence of word" },
    { id = "word-occurrence-count", label = "Insert current word occurrence count" },
    { id = "unique-word-count", label = "Insert unique word count" },
    { id = "most-frequent-word", label = "Insert most frequent word" },
    { id = "copy-word", label = "Copy current word" },
    { id = "cut-word", label = "Cut current word" },
    { id = "copy-word-json", label = "Copy current word as JSON string" },
    { id = "copy-word-code", label = "Copy current word as inline code" },
    { id = "copy-word-quote", label = "Copy current word quoted" },
    { id = "word-length", label = "Insert current word length" },
    { id = "word-letters", label = "Insert current word letter count" },
    { id = "word-digits", label = "Insert current word digit count" },
    { id = "word-uppers", label = "Insert current word uppercase count" },
    { id = "word-lowers", label = "Insert current word lowercase count" },
    { id = "cell-upper", label = "Uppercase entire cell" },
    { id = "cell-lower", label = "Lowercase entire cell" },
    { id = "cell-title", label = "Title-case entire cell" },
    { id = "cell-sentence", label = "Sentence-case entire cell" },
    { id = "cell-toggle", label = "Toggle case of entire cell" },
    { id = "trim-line", label = "Trim current line whitespace" },
    { id = "line-upper", label = "Uppercase current line" },
    { id = "line-lower", label = "Lowercase current line" },
    { id = "line-title", label = "Title-case current line" },
    { id = "line-sentence", label = "Sentence-case current line" },
    { id = "line-toggle", label = "Toggle case of current line" },
    { id = "line-reverse", label = "Reverse current line" },
    { id = "line-sort-words", label = "Sort words in current line" },
    { id = "line-sort-words-length", label = "Sort line words by length" },
    { id = "line-dedupe-words", label = "Remove duplicate words from line" },
    { id = "line-h1", label = "Convert current line to H1" },
    { id = "line-h2", label = "Convert current line to H2" },
    { id = "line-h3", label = "Convert current line to H3" },
    { id = "line-quote", label = "Convert current line to blockquote" },
    { id = "line-bullet", label = "Convert current line to bullet" },
    { id = "line-h4", label = "Convert current line to H4" },
    { id = "line-h5", label = "Convert current line to H5" },
    { id = "line-h6", label = "Convert current line to H6" },
    { id = "line-rule", label = "Convert current line to horizontal rule" },
    { id = "line-plain", label = "Remove Markdown markers from line" },
    { id = "line-ordered", label = "Convert current line to ordered list" },
    { id = "line-code", label = "Toggle inline code on current line" },
    { id = "line-bold", label = "Toggle bold on current line" },
    { id = "line-italic", label = "Toggle italic on current line" },
    { id = "line-strike", label = "Toggle strikethrough on current line" },
    { id = "trim-cell", label = "Trim trailing whitespace in cell" },
    { id = "tabs-to-spaces", label = "Convert tabs to spaces in cell" },
    { id = "sort-lines-asc", label = "Sort cell lines ascending" },
    { id = "sort-lines-desc", label = "Sort cell lines descending" },
    { id = "sort-lines-nocase", label = "Sort cell lines case-insensitively" },
    { id = "sort-lines-length-asc", label = "Sort cell lines by length" },
    { id = "sort-lines-length-desc", label = "Sort cell lines by length descending" },
    { id = "sort-lines-numeric-asc", label = "Sort cell lines numerically" },
    { id = "sort-lines-numeric-desc", label = "Sort cell lines numerically descending" },
    { id = "reverse-lines", label = "Reverse cell lines" },
    { id = "dedupe-lines", label = "Remove duplicate cell lines" },
    { id = "remove-blank-lines", label = "Remove blank cell lines" },
    { id = "indent-cell", label = "Indent entire cell" },
    { id = "outdent-cell", label = "Outdent entire cell" },
    { id = "dedent-cell", label = "Remove common cell indentation" },
    { id = "trim-leading-blanks", label = "Remove leading blank lines" },
    { id = "trim-trailing-blanks", label = "Remove trailing blank lines" },
    { id = "normalize-eol", label = "Normalize line endings" },
    { id = "typography-quotes", label = "Normalize smart quotes" },
    { id = "typography-dashes", label = "Normalize en/em dashes" },
    { id = "typography-ellipsis", label = "Normalize ellipsis" },
    { id = "typography-nbsp", label = "Replace non-breaking spaces" },
    { id = "typography-zero-width", label = "Remove zero-width characters" },
    { id = "strip-bom", label = "Strip UTF-8 BOM" },
    { id = "ensure-eof-newline", label = "Ensure final newline" },
    { id = "remove-eof-newline", label = "Remove final newline" },
    { id = "collapse-blanks", label = "Collapse runs of blank lines" },
    { id = "bold", label = "Bold  (Ctrl+B)" },
    { id = "italic", label = "Italic  (Ctrl+I)" },
    { id = "inline-code", label = "Inline code  (Ctrl+Shift+M)" },
    { id = "highlight", label = "Highlight  (Ctrl+Shift+H)" },
    { id = "strikethrough", label = "Strikethrough  (Ctrl+Shift+X)" },
    { id = "blockquote", label = "Toggle blockquote  (Ctrl+Alt+Q)" },
    { id = "bullet-list", label = "Toggle bullet list  (Ctrl+Alt+U)" },
    { id = "ordered-list", label = "Toggle ordered list  (Ctrl+Alt+O)" },
    { id = "cycle-heading", label = "Cycle heading level  (Ctrl+Alt+H)" },
    { id = "insert-link", label = "Insert link  (Ctrl+K)" },
    { id = "task-item", label = "Toggle task-list item" },
    { id = "line-to-open-task", label = "Convert current line to open task" },
    { id = "line-to-done-task", label = "Convert current line to completed task" },
    { id = "line-clear-task", label = "Remove checkbox from current line" },
    { id = "insert-open-task", label = "Insert open task line below" },
    { id = "insert-done-task", label = "Insert completed task line below" },
    { id = "check-all-tasks", label = "Check all task items in cell" },
    { id = "uncheck-all-tasks", label = "Uncheck all task items in cell" },
    { id = "toggle-all-tasks", label = "Toggle all task items in cell" },
    { id = "tasks-to-bullets", label = "Convert task items to bullets" },
    { id = "bullets-to-tasks", label = "Convert bullets to task items" },
    { id = "horizontal-rule", label = "Insert horizontal rule" },
    { id = "code-block", label = "Insert fenced code block…" },
    { id = "markdown-table", label = "Insert Markdown table" },
    { id = "table-row-after", label = "Insert table row below" },
    { id = "table-column-after", label = "Insert table column right" },
    { id = "table-row-delete", label = "Delete current table row" },
    { id = "table-column-delete", label = "Delete current table column" },
    { id = "table-align", label = "Cycle table column alignment" },
    { id = "table-row-up", label = "Move table row up" },
    { id = "table-row-down", label = "Move table row down" },
    { id = "table-row-duplicate", label = "Duplicate table row" },
    { id = "table-sort-asc", label = "Sort table rows ascending" },
    { id = "table-sort-desc", label = "Sort table rows descending" },
    { id = "table-sort-num-asc", label = "Sort table rows numerically ascending" },
    { id = "table-sort-num-desc", label = "Sort table rows numerically descending" },
    { id = "table-reverse-rows", label = "Reverse table body rows" },
    { id = "table-dedupe-rows", label = "Remove duplicate table rows" },
    { id = "table-dedupe-column", label = "Dedupe table rows by current column" },
    { id = "table-column-left", label = "Move table column left" },
    { id = "table-column-right", label = "Move table column right" },
    { id = "table-column-duplicate", label = "Duplicate table column" },
    { id = "table-delete", label = "Delete entire table" },
    { id = "table-clear-body", label = "Clear table body rows" },
    { id = "table-copy-csv", label = "Copy table as CSV" },
    { id = "table-copy-tsv", label = "Copy table as TSV" },
    { id = "table-sort-cols-asc", label = "Sort table columns ascending" },
    { id = "table-sort-cols-desc", label = "Sort table columns descending" },
    { id = "table-normalize", label = "Normalize table column widths" },
    { id = "table-align-all-left", label = "Align all table columns left" },
    { id = "table-align-all-center", label = "Align all table columns center" },
    { id = "table-align-all-right", label = "Align all table columns right" },
    { id = "table-align-all-default", label = "Reset table column alignment" },
    { id = "table-align-all-cycle", label = "Cycle all table column alignments" },
    { id = "table-trim-cells", label = "Trim table cell whitespace" },
    { id = "table-fill-headers", label = "Fill empty table headers" },
    { id = "table-title-headers", label = "Title-case table headers" },
    { id = "table-remove-empty-rows", label = "Remove empty table rows" },
    { id = "table-remove-empty-columns", label = "Remove empty table columns" },
    { id = "table-row-count", label = "Insert table row count" },
    { id = "table-column-count", label = "Insert table column count" },
    { id = "table-sum", label = "Insert numeric sum of current column" },
    { id = "table-average", label = "Insert numeric average of current column" },
    { id = "table-minmax", label = "Insert numeric min/max of current column" },
    { id = "table-nonempty-count", label = "Insert non-empty value count" },
    { id = "table-unique-count", label = "Insert unique value count" },
    { id = "table-numeric-count", label = "Insert numeric value count" },
    { id = "table-median", label = "Insert numeric median of current column" },
    { id = "table-mode", label = "Insert mode of current column" },
    { id = "table-json-rows", label = "Copy table as JSON rows" },
    { id = "table-json-objects", label = "Copy table as JSON objects" },
    { id = "table-html", label = "Copy table as HTML" },
    { id = "table-lua", label = "Copy table as Lua literal" },
    { id = "table-list", label = "Copy table as Markdown list" },
    { id = "footnote", label = "Insert footnote" },
    { id = "callout-note", label = "Insert note callout" },
    { id = "callout-tip", label = "Insert tip callout" },
    { id = "callout-important", label = "Insert important callout" },
    { id = "callout-warning", label = "Insert warning callout" },
    { id = "callout-caution", label = "Insert caution callout" },
    { id = "insert-date", label = "Insert current date" },
    { id = "insert-time", label = "Insert current time" },
    { id = "insert-timestamp", label = "Insert ISO timestamp" },
    { id = "insert-title-heading", label = "Insert notebook title heading" },
    { id = "insert-title-link", label = "Insert notebook title link" },
    { id = "insert-date-utc", label = "Insert UTC date" },
    { id = "insert-time-utc", label = "Insert UTC time" },
    { id = "insert-timestamp-utc", label = "Insert UTC timestamp" },
    { id = "insert-filename", label = "Insert notebook filename" },
    { id = "insert-cell-number", label = "Insert current cell number" },
    { id = "insert-notebook-path", label = "Insert current notebook path" },
    { id = "insert-save-dir", label = "Insert save directory path" },
    { id = "insert-exports-dir", label = "Insert exports directory path" },
    { id = "insert-title-text", label = "Insert notebook title text" },
    { id = "insert-cell-kind", label = "Insert current cell kind" },
    { id = "insert-cell-count", label = "Insert notebook cell count" },
    { id = "insert-code-count", label = "Insert code-cell count" },
    { id = "insert-markdown-count", label = "Insert Markdown-cell count" },
    { id = "insert-line-count", label = "Insert source line count" },
    { id = "insert-char-count", label = "Insert source character count" },
    { id = "insert-output-count", label = "Insert output-cell count" },
    { id = "insert-error-count", label = "Insert error-cell count" },
    { id = "insert-scene-count", label = "Insert scene-cell count" },
    { id = "insert-widget-count", label = "Insert widget count" },
    { id = "insert-tag-count", label = "Insert tag count" },
    { id = "insert-cursor-line", label = "Insert cursor line number" },
    { id = "insert-cursor-column", label = "Insert cursor column number" },
    { id = "insert-line-text", label = "Insert current line text" },
    { id = "insert-cell-words", label = "Insert selected cell word count" },
    { id = "insert-cell-lines", label = "Insert selected cell line count" },
    { id = "insert-first-line-word", label = "Insert first word of current line" },
    { id = "insert-last-line-word", label = "Insert last word of current line" },
    { id = "insert-line-words", label = "Insert current line word count" },
    { id = "insert-line-chars", label = "Insert current line character count" },
    { id = "insert-line-nonspace", label = "Insert current line non-space count" },
    { id = "insert-toc", label = "Insert Markdown table of contents" },
    { id = "insert-outline", label = "Insert heading outline" },
    { id = "insert-heading-count", label = "Insert heading count" },
    { id = "insert-h1-count", label = "Insert H1 heading count" },
    { id = "insert-h2-count", label = "Insert H2 heading count" },
    { id = "insert-h3-count", label = "Insert H3 heading count" },
    { id = "insert-h4-count", label = "Insert H4 heading count" },
    { id = "insert-h5-count", label = "Insert H5 heading count" },
    { id = "insert-h6-count", label = "Insert H6 heading count" },
    { id = "insert-major-heading-count", label = "Insert H1/H2 heading count" },
    { id = "insert-deepest-heading", label = "Insert deepest heading level" },
    { id = "insert-shallowest-heading", label = "Insert shallowest heading level" },
    { id = "insert-common-heading", label = "Insert most common heading level" },
    { id = "insert-heading-trail", label = "Insert heading trail at cursor" },
    { id = "insert-current-heading", label = "Insert current heading text" },
    { id = "insert-current-heading-level", label = "Insert current heading level" },
    { id = "insert-parent-heading", label = "Insert parent heading text" },
    { id = "insert-heading-anchor", label = "Insert current heading anchor" },
    { id = "insert-heading-md-link", label = "Insert current heading Markdown link" },
    { id = "insert-heading-wiki-link", label = "Insert current heading wiki link" },
    { id = "insert-heading-reference", label = "Insert current heading reference definition" },
    { id = "copy-heading-anchor", label = "Copy current heading anchor" },
    { id = "copy-heading-link", label = "Copy current heading Markdown link" },
    { id = "copy-heading-wiki", label = "Copy current heading wiki link" },
    { id = "copy-heading-reference", label = "Copy current heading reference" },
    { id = "copy-heading-trail", label = "Copy current heading trail" },
    { id = "copy-heading-text", label = "Copy current heading text" },
    { id = "copy-parent-heading", label = "Copy parent heading text" },
    { id = "insert-first-heading", label = "Insert first heading text" },
    { id = "insert-last-heading", label = "Insert last heading text" },
    { id = "insert-wiki-list", label = "Insert wiki links as bullet list" },
    { id = "insert-wiki-inline", label = "Insert wiki links inline" },
    { id = "insert-wiki-count", label = "Insert wiki link count" },
    { id = "insert-first-wiki", label = "Insert first wiki link" },
    { id = "insert-last-wiki", label = "Insert last wiki link" },
    { id = "insert-tag-list", label = "Insert tags as bullet list" },
    { id = "insert-tag-inline", label = "Insert tags inline" },
    { id = "insert-tag-frequency", label = "Insert tag frequency list" },
    { id = "insert-first-tag", label = "Insert first tag" },
    { id = "insert-last-tag", label = "Insert last tag" },
    { id = "insert-task-total", label = "Insert total task-item count" },
    { id = "insert-task-done", label = "Insert completed task count" },
    { id = "insert-task-open", label = "Insert open task count" },
    { id = "insert-task-percent", label = "Insert task completion percentage" },
    { id = "insert-task-summary", label = "Insert task completion summary" },
    { id = "list-indent", label = "Indent list item" },
    { id = "list-outdent", label = "Outdent list item" },
    { id = "list-to-ordered", label = "Convert list item to ordered" },
    { id = "list-to-bullet", label = "Convert list item to bullet" },
    { id = "list-renumber", label = "Renumber ordered list in cell" },
    { id = "move-line-up", label = "Move current line up  (Alt+Shift+Up)" },
    { id = "move-line-down", label = "Move current line down  (Alt+Shift+Down)" },
    { id = "duplicate-line", label = "Duplicate current line  (Ctrl+Shift+D)" },
    { id = "duplicate-line-above", label = "Duplicate current line above" },
    { id = "delete-line", label = "Delete current line" },
    { id = "join-line-previous", label = "Join current line with previous" },
    { id = "blank-line-above", label = "Insert blank line above" },
    { id = "blank-line-below", label = "Insert blank line below" },
    { id = "indent-line", label = "Indent current line  (Ctrl+])" },
    { id = "outdent-line", label = "Outdent current line  (Ctrl+[)" },
    { id = "delete-word-back", label = "Delete previous word  (Ctrl+Backspace)" },
    { id = "delete-word-forward", label = "Delete next word  (Ctrl+Delete)" },
    { id = "join-line", label = "Join current line with next  (Ctrl+J)" },
    { id = "cell-start", label = "Go to cell start  (Ctrl+Home)" },
    { id = "cell-end", label = "Go to cell end  (Ctrl+End)" },
    { id = "save", label = "Save notebook  (F6)" },
    { id = "save-all", label = "Save all notebooks  (Ctrl+Alt+S)" },
    { id = "save-as", label = "Save notebook as…" },
    { id = "close", label = "Close current notebook tab  (Ctrl+W)" },
    { id = "close-others", label = "Close other clean tabs  (Ctrl+Alt+W)" },
    { id = "move-tab-left", label = "Move tab left  (Ctrl+Shift+PgUp)" },
    { id = "move-tab-right", label = "Move tab right  (Ctrl+Shift+PgDn)" },
    { id = "close-tabs-left", label = "Close clean tabs to the left" },
    { id = "close-tabs-right", label = "Close clean tabs to the right" },
    { id = "reopen-closed", label = "Reopen last closed notebook  (Ctrl+Alt+T)" },
    { id = "open-dialog", label = "Open notebook…" },
    { id = "load", label = "Load notebook  (F7)" },
    { id = "new", label = "New notebook" },
    { id = "tree", label = "Notebook filetree  (F2)" },
    { id = "tree-sort", label = "Cycle filetree sort  (A→Z / Z→A / Recent)" },
    { id = "tree-expand-all", label = "Expand all filetree folders" },
    { id = "tree-collapse-all", label = "Collapse all filetree folders" },
    { id = "move-notebook", label = "Move current notebook to folder…" },
    { id = "duplicate-notebook", label = "Duplicate current notebook" },
    { id = "reveal-notebook", label = "Reveal current notebook in filetree" },
    { id = "rename-title", label = "Rename notebook title…" },
    { id = "vim", label = "Toggle Vim mode  (F3)" },
    { id = "zen", label = "Toggle Zen mode  (F4)" },
    { id = "screenshot", label = "Save screenshot  (Ctrl+Shift+S)" },
    { id = "theme", label = "Toggle light/dark theme  (Ctrl+Shift+T)" },
    { id = "history", label = "Undo history  (Ctrl+Shift+U)" },
    { id = "stats", label = "Notebook statistics  (Ctrl+Shift+I)" },
    { id = "cell-below", label = "Insert code cell below  (Alt+B)" },
    { id = "cell-above", label = "Insert code cell above  (Alt+A)" },
    { id = "markdown-below", label = "Insert markdown cell below  (Alt+M)" },
    { id = "cell-delete", label = "Delete current cell  (Alt+X or dd)" },
    { id = "cell-code", label = "Make current cell code  (Ctrl+1)" },
    { id = "cell-markdown", label = "Make current cell markdown  (Ctrl+2)" },
    { id = "undo", label = "Undo" },
    { id = "redo", label = "Redo" },
    { id = "extensions", label = "Extension browser  (F10)" },
    { id = "outline", label = "Heading outline  (F11)" },
    { id = "help", label = "Shortcut help  (F12)" },
  }
  local tags, tag_order = {}, {}
  for _, notebook in ipairs(self.app.notebooks) do
    local counts, order = Format.tags(notebook.cells)
    for _, tag in ipairs(order) do
      if tags[tag] == nil then tag_order[#tag_order + 1] = tag end
      tags[tag] = (tags[tag] or 0) + counts[tag]
    end
  end
  for index = 1, math.min(#tag_order, 20) do
    local tag = tag_order[index]
    commands[#commands + 1] = {
      id = "tag:" .. tag,
      label = "Tag #" .. tag .. " (" .. tags[tag] .. ")",
    }
  end
  for index, path in ipairs(self.app.recent_paths or {}) do
    local label = path:match("([^/\\]+)$") or path
    commands[#commands + 1] = {
      id = "recent:" .. index,
      label = "Recent: " .. label,
    }
  end
  local current = self.app:notebook()
  local current_title = current:title()
  for index, notebook in ipairs(self.app.notebooks) do
    if index ~= self.app.active then
      local backlink = false
      for _, cell in ipairs(notebook.cells) do
        if (cell.source or ""):find("[[" .. current_title .. "]]", 1, true) then
          backlink = true
        end
      end
      commands[#commands + 1] = {
        id = "notebook:" .. index,
        label = (backlink and "Backlink: " or "Switch to ") .. notebook:title(),
      }
    end
  end
  local query = self.palette_query:lower()
  if query == "" then
    local by_id, seen = {}, {}
    for _, command in ipairs(commands) do by_id[command.id] = command end
    local ordered = {}
    for _, id in ipairs(self.recent_palette_commands) do
      if by_id[id] ~= nil and not seen[id] then
        ordered[#ordered + 1] = by_id[id]
        seen[id] = true
      end
    end
    for _, command in ipairs(commands) do
      if not seen[command.id] then ordered[#ordered + 1] = command end
    end
    return ordered
  end
  local filtered = {}
  for _, command in ipairs(commands) do
    if command.label:lower():find(query, 1, true) then
      filtered[#filtered + 1] = command
    end
  end
  return filtered
end

function UI:run_palette_command(id)
  self.show_palette = false
  for index = #self.recent_palette_commands, 1, -1 do
    if self.recent_palette_commands[index] == id then
      table.remove(self.recent_palette_commands, index)
    end
  end
  table.insert(self.recent_palette_commands, 1, id)
  while #self.recent_palette_commands > 8 do
    table.remove(self.recent_palette_commands)
  end
  if id == "run" then self.app:run()
  elseif id == "run-next" then self.app:run_next()
  elseif id == "run-insert" then self.app:run_and_insert()
  elseif id == "clear-rerun" then self.app:clear_and_rerun()
  elseif id == "restart-clear" then self.app:restart_and_clear()
  elseif id == "stop-run-all" then self.app:stop_run_all()
  elseif id == "restart-kernel" then self.app:restart_kernel()
  elseif id == "restart-all-kernels" then self.app:restart_all_kernels()
  elseif id == "restart-run-all" then self.app:restart_and_run_all()
  elseif id == "clear-outputs" then self.app:clear_outputs()
  elseif id == "clear-cell-output" then self.app:clear_cell_output()
  elseif id == "run-all" then self.app:run_all()
  elseif id == "run-below" then self.app:run_all_below()
  elseif id == "run-above" then self.app:run_all_above()
  elseif id == "copy-cell" then self.app:copy_cell_source()
  elseif id == "copy-cell-fence" then self.app:copy_cell_fence()
  elseif id == "copy-cell-quote" then self.app:copy_cell_quote()
  elseif id == "copy-cell-comment" then self.app:copy_cell_comment()
  elseif id == "copy-cell-bullets" then self.app:copy_cell_bullets()
  elseif id == "copy-cell-output" then self.app:copy_cell_with_output()
  elseif id == "copy-cell-numbered" then self.app:copy_cell_numbered()
  elseif id == "copy-cell-json" then self.app:copy_cell_json()
  elseif id == "copy-cell-html-pre" then self.app:copy_cell_html_pre()
  elseif id == "copy-cell-inline" then self.app:copy_cell_inline()
  elseif id == "copy-cell-trimmed" then self.app:copy_cell_trimmed()
  elseif id == "copy-line" then self.app:copy_line_plain()
  elseif id == "cut-line" then self.app:cut_current_line()
  elseif id == "copy-line-numbered" then self.app:copy_line_numbered()
  elseif id == "copy-line-quote" then self.app:copy_line_quote()
  elseif id == "copy-line-comment" then self.app:copy_line_comment()
  elseif id == "paste-cell" then self:paste_clipboard()
  elseif id == "copy-output" then self.app:copy_cell_output()
  elseif id == "copy-all-outputs" then self.app:copy_all_outputs()
  elseif id == "export-cell-output" then self.app:export_cell_output()
  elseif id == "export-all-outputs" then self.app:export_all_outputs()
  elseif id == "copy-scene-json" then self.app:copy_scene_json()
  elseif id == "export-scene-json" then self.app:export_scene_json()
  elseif id == "export-md" then self.app:export_markdown()
  elseif id == "export-html" then self.app:export_html()
  elseif id == "copy-md" then self.app:copy_notebook_markdown()
  elseif id == "copy-html" then self.app:copy_notebook_html()
  elseif id == "copy-code" then self.app:copy_notebook_code()
  elseif id == "copy-nb-path" then self.app:copy_notebook_path()
  elseif id == "copy-save-dir" then self.app:copy_save_directory()
  elseif id == "copy-exports-dir" then self.app:copy_exports_directory()
  elseif id == "open-path" then
    self.rename_prompt = { kind = "open-path", value = "notebooks/" }
  elseif id == "save-as" then
    local notebook = self.app:notebook()
    self.rename_prompt = {
      kind = "save-path",
      value = notebook._path or ("notebooks/" .. notebook.name),
    }
  elseif id == "export-text" then self.app:export_text()
  elseif id == "export-code" then self.app:export_code()
  elseif id == "recover-autosave" then self.app:recover_autosave()
  elseif id == "replace" then self:open_replace()
  elseif id == "find-global" then self:open_global_find()
  elseif id == "graph" then self:open_graph()
  elseif id == "tags" then self:open_tags()
  elseif id == "go-to-cell" then self:open_cell_prompt()
  elseif id == "go-to-line" then self:open_line_prompt()
  elseif id == "timing" then self:toggle_timing()
  elseif id == "output" then
    local notebook = self.app:notebook()
    local expanded = notebook:toggle_output(notebook.active)
    self.app.status = expanded and "expanded output" or "collapsed output"
  elseif id == "expand-outputs" then self.app:set_outputs_expanded(true)
  elseif id == "collapse-outputs" then self.app:set_outputs_expanded(false)
  elseif id == "clear-recent" then self.app:clear_recent()
  elseif id == "clear-session" then self.app:clear_session()
  elseif id == "move-up" then self.app:move_cell(-1)
  elseif id == "move-down" then self.app:move_cell(1)
  elseif id == "move-top" then self.app:move_cell_edge("top")
  elseif id == "move-bottom" then self.app:move_cell_edge("bottom")
  elseif id == "split-cell" then self.app:split_cell()
  elseif id == "split-blank-lines" then self.app:split_markdown_blank_lines()
  elseif id == "split-headings" then self.app:split_markdown_headings()
  elseif id == "split-rules" then self.app:split_markdown_rules()
  elseif id == "split-blockquotes" then self.app:split_markdown_blockquotes()
  elseif id == "split-lists" then self.app:split_markdown_lists()
  elseif id == "split-tables" then self.app:split_markdown_tables()
  elseif id == "split-fences" then self.app:split_markdown_fences()
  elseif id == "split-callouts" then self.app:split_markdown_callouts()
  elseif id == "join-cell" then self.app:join_cell_with_next()
  elseif id == "join-cell-previous" then self.app:join_cell_with_previous()
  elseif id == "join-adjacent-cells" then self.app:join_adjacent_cells()
  elseif id == "next-code" then self.app:goto_code_cell(1)
  elseif id == "prev-code" then self.app:goto_code_cell(-1)
  elseif id == "first-cell" then self.app:goto_cell_edge("first")
  elseif id == "last-cell" then self.app:goto_cell_edge("last")
  elseif id == "first-code-cell" then
    self.app:goto_kind_edge("code", "first")
  elseif id == "last-code-cell" then
    self.app:goto_kind_edge("code", "last")
  elseif id == "next-error-cell" then self.app:goto_error_cell(1)
  elseif id == "prev-error-cell" then self.app:goto_error_cell(-1)
  elseif id == "next-output-cell" then self.app:goto_content_cell("output", 1)
  elseif id == "prev-output-cell" then self.app:goto_content_cell("output", -1)
  elseif id == "next-scene-cell" then self.app:goto_content_cell("scene", 1)
  elseif id == "prev-scene-cell" then self.app:goto_content_cell("scene", -1)
  elseif id == "next-widget-cell" then self.app:goto_content_cell("widgets", 1)
  elseif id == "prev-widget-cell" then self.app:goto_content_cell("widgets", -1)
  elseif id == "next-markdown-cell" then self.app:goto_content_cell("markdown", 1)
  elseif id == "prev-markdown-cell" then self.app:goto_content_cell("markdown", -1)
  elseif id == "next-long-output" then
    self.app:goto_content_cell("long-output", 1)
  elseif id == "prev-long-output" then
    self.app:goto_content_cell("long-output", -1)
  elseif id == "next-running-cell" then self.app:goto_content_cell("running", 1)
  elseif id == "prev-running-cell" then self.app:goto_content_cell("running", -1)
  elseif id == "next-open-task" then self.app:next_open_task()
  elseif id == "prev-open-task" then self.app:previous_open_task()
  elseif id == "next-done-task" then self.app:next_done_task()
  elseif id == "prev-done-task" then self.app:previous_done_task()
  elseif id == "next-task-item" then self.app:next_task_item()
  elseif id == "prev-task-item" then self.app:previous_task_item()
  elseif id == "cursor-line-start" then self.app:cursor_line_start()
  elseif id == "cursor-line-end" then self.app:cursor_line_end()
  elseif id == "cursor-first-nonblank" then self.app:cursor_first_nonblank()
  elseif id == "cursor-next-word" then self.app:cursor_next_word()
  elseif id == "cursor-prev-word" then self.app:cursor_previous_word()
  elseif id == "cursor-cell-start" then self.app:cursor_cell_start()
  elseif id == "cursor-cell-end" then self.app:cursor_cell_end()
  elseif id == "cursor-next-line" then self.app:cursor_next_line()
  elseif id == "cursor-prev-line" then self.app:cursor_previous_line()
  elseif id == "cursor-next-paragraph" then self.app:cursor_next_paragraph()
  elseif id == "cursor-prev-paragraph" then self.app:cursor_previous_paragraph()
  elseif id == "paragraph-duplicate" then self.app:duplicate_current_paragraph()
  elseif id == "paragraph-delete" then self.app:delete_current_paragraph()
  elseif id == "paragraph-reverse" then self.app:reverse_paragraphs()
  elseif id == "paragraph-sort" then self.app:sort_paragraphs()
  elseif id == "paragraph-sort-length" then self.app:sort_paragraphs_length()
  elseif id == "paragraph-sort-length-desc" then
    self.app:sort_paragraphs_length_desc()
  elseif id == "paragraph-sort-words" then self.app:sort_paragraphs_words()
  elseif id == "paragraph-sort-words-desc" then
    self.app:sort_paragraphs_words_desc()
  elseif id == "paragraph-sort-nocase" then self.app:sort_paragraphs_nocase()
  elseif id == "paragraph-dedupe" then self.app:dedupe_paragraphs()
  elseif id == "paragraph-up" then self.app:move_paragraph(-1)
  elseif id == "paragraph-down" then self.app:move_paragraph(1)
  elseif id == "paragraph-merge-next" then self.app:merge_paragraph_with(1)
  elseif id == "paragraph-merge-prev" then self.app:merge_paragraph_with(-1)
  elseif id == "paragraph-merge-all" then self.app:merge_all_paragraphs()
  elseif id == "paragraph-note" then self.app:paragraph_to_note()
  elseif id == "paragraph-tip" then self.app:paragraph_to_tip()
  elseif id == "paragraph-important" then self.app:paragraph_to_important()
  elseif id == "paragraph-warning" then self.app:paragraph_to_warning()
  elseif id == "paragraph-caution" then self.app:paragraph_to_caution()
  elseif id == "paragraph-h1" then self.app:paragraph_to_h1()
  elseif id == "paragraph-h2" then self.app:paragraph_to_h2()
  elseif id == "paragraph-h3" then self.app:paragraph_to_h3()
  elseif id == "paragraph-h4" then self.app:paragraph_to_h4()
  elseif id == "paragraph-h5" then self.app:paragraph_to_h5()
  elseif id == "section-parent" then self.app:section_parent()
  elseif id == "section-next-sibling" then self.app:section_next_sibling()
  elseif id == "section-prev-sibling" then self.app:section_previous_sibling()
  elseif id == "section-first-child" then self.app:section_first_child()
  elseif id == "section-last-child" then self.app:section_last_child()
  elseif id == "section-start" then self.app:select_section_start()
  elseif id == "section-end" then self.app:select_section_end()
  elseif id == "section-upper" then self.app:section_upper()
  elseif id == "section-lower" then self.app:section_lower()
  elseif id == "section-title" then self.app:section_title()
  elseif id == "section-sentence" then self.app:section_sentence()
  elseif id == "section-toggle" then self.app:section_toggle()
  elseif id == "section-bold" then self.app:section_bold()
  elseif id == "section-italic" then self.app:section_italic()
  elseif id == "section-code" then self.app:section_code()
  elseif id == "section-strike" then self.app:section_strike()
  elseif id == "section-highlight" then self.app:section_highlight()
  elseif id == "section-note" then self.app:section_note()
  elseif id == "section-tip" then self.app:section_tip()
  elseif id == "section-important" then self.app:section_important()
  elseif id == "section-warning" then self.app:section_warning()
  elseif id == "section-caution" then self.app:section_caution()
  elseif id == "section-quote" then self.app:section_to_quote()
  elseif id == "section-bullets" then self.app:section_to_bullets()
  elseif id == "section-ordered" then self.app:section_to_ordered()
  elseif id == "section-tasks" then self.app:section_to_tasks()
  elseif id == "section-plain" then self.app:section_to_plain()
  elseif id == "section-body-copy-markdown-links" then
    self.app:copy_section_body_markdown_links()
  elseif id == "section-body-copy-wiki-links" then
    self.app:copy_section_body_wiki_links()
  elseif id == "section-body-copy-tags" then
    self.app:copy_section_body_tags()
  elseif id == "section-body-copy-code" then
    self.app:copy_section_body_code_fences()
  elseif id == "section-body-copy-tables" then
    self.app:copy_section_body_tables()
  elseif id == "section-body-join" then self.app:section_body_join()
  elseif id == "section-body-normalize" then self.app:section_body_normalize()
  elseif id == "section-body-split-sentences" then self.app:section_body_sentences()
  elseif id == "section-body-wrap-60" then self.app:section_body_wrap_60()
  elseif id == "section-body-wrap-70" then self.app:section_body_wrap_70()
  elseif id == "section-body-wrap-90" then self.app:section_body_wrap_90()
  elseif id == "section-body-wrap-100" then self.app:section_body_wrap_100()
  elseif id == "section-body-wrap-120" then self.app:section_body_wrap_120()
  elseif id == "section-body-wrap-72" then self.app:section_body_wrap_72()
  elseif id == "section-body-wrap-80" then self.app:section_body_wrap_80()
  elseif id == "section-body-insert-1-2-words" then
    self.app:insert_section_body_1_2_words()
  elseif id == "section-body-insert-3-4-words" then
    self.app:insert_section_body_3_4_words()
  elseif id == "section-body-insert-5-6-words" then
    self.app:insert_section_body_5_6_words()
  elseif id == "section-body-insert-7-10-words" then
    self.app:insert_section_body_7_10_words()
  elseif id == "section-body-insert-11-plus-words" then
    self.app:insert_section_body_11_plus_words()
  elseif id == "section-body-copy-1-2-words" then
    self.app:copy_section_body_1_2_words()
  elseif id == "section-body-copy-3-4-words" then
    self.app:copy_section_body_3_4_words()
  elseif id == "section-body-copy-5-6-words" then
    self.app:copy_section_body_5_6_words()
  elseif id == "section-body-copy-7-10-words" then
    self.app:copy_section_body_7_10_words()
  elseif id == "section-body-copy-11-plus-words" then
    self.app:copy_section_body_11_plus_words()
  elseif id == "section-body-word-length-tiny-count" then
    self.app:insert_section_body_tiny_word_count()
  elseif id == "section-body-word-length-small-count" then
    self.app:insert_section_body_small_word_count()
  elseif id == "section-body-word-length-medium-count" then
    self.app:insert_section_body_medium_word_count()
  elseif id == "section-body-word-length-long-count" then
    self.app:insert_section_body_long_word_length_count()
  elseif id == "section-body-word-length-huge-count" then
    self.app:insert_section_body_huge_word_count()
  elseif id == "section-body-word-length-tiny-percentage" then
    self.app:insert_section_body_tiny_word_percentage()
  elseif id == "section-body-word-length-small-percentage" then
    self.app:insert_section_body_small_word_percentage()
  elseif id == "section-body-word-length-medium-percentage" then
    self.app:insert_section_body_medium_word_percentage()
  elseif id == "section-body-word-length-long-percentage" then
    self.app:insert_section_body_long_word_length_percentage()
  elseif id == "section-body-word-length-huge-percentage" then
    self.app:insert_section_body_huge_word_percentage()
  elseif id == "section-body-insert-short-words" then
    self.app:insert_section_body_short_words()
  elseif id == "section-body-insert-medium-words" then
    self.app:insert_section_body_medium_words()
  elseif id == "section-body-insert-long-words" then
    self.app:insert_section_body_long_words()
  elseif id == "section-body-insert-very-long-words" then
    self.app:insert_section_body_very_long_words()
  elseif id == "section-body-insert-huge-words" then
    self.app:insert_section_body_huge_words()
  elseif id == "section-body-copy-short-words" then
    self.app:copy_section_body_short_words()
  elseif id == "section-body-copy-medium-words" then
    self.app:copy_section_body_medium_words()
  elseif id == "section-body-copy-long-words" then
    self.app:copy_section_body_long_words()
  elseif id == "section-body-copy-very-long-words" then
    self.app:copy_section_body_very_long_words()
  elseif id == "section-body-copy-huge-words" then
    self.app:copy_section_body_huge_words()
  elseif id == "section-body-keep-short-lines" then
    self.app:keep_section_body_short_lines()
  elseif id == "section-body-keep-medium-lines" then
    self.app:keep_section_body_medium_lines()
  elseif id == "section-body-keep-long-lines" then
    self.app:keep_section_body_long_lines()
  elseif id == "section-body-keep-very-long-lines" then
    self.app:keep_section_body_very_long_lines()
  elseif id == "section-body-keep-huge-lines" then
    self.app:keep_section_body_huge_lines()
  elseif id == "section-body-remove-short-lines" then
    self.app:remove_section_body_short_lines()
  elseif id == "section-body-remove-medium-lines" then
    self.app:remove_section_body_medium_lines()
  elseif id == "section-body-remove-long-lines" then
    self.app:remove_section_body_long_lines()
  elseif id == "section-body-remove-very-long-lines" then
    self.app:remove_section_body_very_long_lines()
  elseif id == "section-body-remove-huge-lines" then
    self.app:remove_section_body_huge_lines()
  elseif id == "section-body-insert-short-lines" then
    self.app:insert_section_body_short_lines()
  elseif id == "section-body-insert-medium-lines" then
    self.app:insert_section_body_medium_lines()
  elseif id == "section-body-insert-long-lines" then
    self.app:insert_section_body_long_lines()
  elseif id == "section-body-insert-very-long-lines" then
    self.app:insert_section_body_very_long_lines()
  elseif id == "section-body-insert-huge-lines" then
    self.app:insert_section_body_huge_lines()
  elseif id == "section-body-keep-1-3-word-lines" then
    self.app:keep_section_body_lines_1_3_words()
  elseif id == "section-body-keep-4-6-word-lines" then
    self.app:keep_section_body_lines_4_6_words()
  elseif id == "section-body-keep-7-10-word-lines" then
    self.app:keep_section_body_lines_7_10_words()
  elseif id == "section-body-keep-11-15-word-lines" then
    self.app:keep_section_body_lines_11_15_words()
  elseif id == "section-body-keep-16-plus-word-lines" then
    self.app:keep_section_body_lines_16_plus_words()
  elseif id == "section-body-keep-1-2-char-words" then
    self.app:keep_section_body_1_2_char_words()
  elseif id == "section-body-keep-3-4-char-words" then
    self.app:keep_section_body_3_4_char_words()
  elseif id == "section-body-keep-5-6-char-words" then
    self.app:keep_section_body_5_6_char_words()
  elseif id == "section-body-keep-7-10-char-words" then
    self.app:keep_section_body_7_10_char_words()
  elseif id == "section-body-keep-11-plus-char-words" then
    self.app:keep_section_body_11_plus_char_words()
  elseif id == "section-body-remove-1-2-char-words" then
    self.app:remove_section_body_1_2_char_words()
  elseif id == "section-body-remove-3-4-char-words" then
    self.app:remove_section_body_3_4_char_words()
  elseif id == "section-body-remove-5-6-char-words" then
    self.app:remove_section_body_5_6_char_words()
  elseif id == "section-body-remove-7-10-char-words" then
    self.app:remove_section_body_7_10_char_words()
  elseif id == "section-body-remove-11-plus-char-words" then
    self.app:remove_section_body_11_plus_char_words()
  elseif id == "section-body-remove-1-3-word-lines" then
    self.app:remove_section_body_lines_1_3_words()
  elseif id == "section-body-remove-4-6-word-lines" then
    self.app:remove_section_body_lines_4_6_words()
  elseif id == "section-body-remove-7-10-word-lines" then
    self.app:remove_section_body_lines_7_10_words()
  elseif id == "section-body-remove-11-15-word-lines" then
    self.app:remove_section_body_lines_11_15_words()
  elseif id == "section-body-remove-16-plus-word-lines" then
    self.app:remove_section_body_lines_16_plus_words()
  elseif id == "section-body-1-3-word-line-percentage" then
    self.app:insert_section_body_1_3_word_line_percentage()
  elseif id == "section-body-4-6-word-line-percentage" then
    self.app:insert_section_body_4_6_word_line_percentage()
  elseif id == "section-body-7-10-word-line-percentage" then
    self.app:insert_section_body_7_10_word_line_percentage()
  elseif id == "section-body-11-15-word-line-percentage" then
    self.app:insert_section_body_11_15_word_line_percentage()
  elseif id == "section-body-16-plus-word-line-percentage" then
    self.app:insert_section_body_16_plus_word_line_percentage()
  elseif id == "section-body-1-3-word-line-count" then
    self.app:insert_section_body_1_3_word_line_count()
  elseif id == "section-body-4-6-word-line-count" then
    self.app:insert_section_body_4_6_word_line_count()
  elseif id == "section-body-7-10-word-line-count" then
    self.app:insert_section_body_7_10_word_line_count()
  elseif id == "section-body-11-15-word-line-count" then
    self.app:insert_section_body_11_15_word_line_count()
  elseif id == "section-body-16-plus-word-line-count" then
    self.app:insert_section_body_16_plus_word_line_count()
  elseif id == "section-body-insert-1-3-word-lines" then
    self.app:insert_section_body_lines_1_3_words()
  elseif id == "section-body-insert-4-6-word-lines" then
    self.app:insert_section_body_lines_4_6_words()
  elseif id == "section-body-insert-7-10-word-lines" then
    self.app:insert_section_body_lines_7_10_words()
  elseif id == "section-body-insert-11-15-word-lines" then
    self.app:insert_section_body_lines_11_15_words()
  elseif id == "section-body-insert-16-plus-word-lines" then
    self.app:insert_section_body_lines_16_plus_words()
  elseif id == "section-body-copy-1-3-word-lines" then
    self.app:copy_section_body_lines_1_3_words()
  elseif id == "section-body-copy-4-6-word-lines" then
    self.app:copy_section_body_lines_4_6_words()
  elseif id == "section-body-copy-7-10-word-lines" then
    self.app:copy_section_body_lines_7_10_words()
  elseif id == "section-body-copy-11-15-word-lines" then
    self.app:copy_section_body_lines_11_15_words()
  elseif id == "section-body-copy-16-plus-word-lines" then
    self.app:copy_section_body_lines_16_plus_words()
  elseif id == "section-body-keep-period-lines" then
    self.app:keep_section_body_period_lines()
  elseif id == "section-body-keep-question-lines" then
    self.app:keep_section_body_question_lines()
  elseif id == "section-body-keep-exclamation-lines" then
    self.app:keep_section_body_exclamation_lines()
  elseif id == "section-body-keep-colon-lines" then
    self.app:keep_section_body_colon_lines()
  elseif id == "section-body-keep-semicolon-lines" then
    self.app:keep_section_body_semicolon_lines()
  elseif id == "section-body-remove-period-lines" then
    self.app:remove_section_body_period_lines()
  elseif id == "section-body-remove-question-lines" then
    self.app:remove_section_body_question_lines()
  elseif id == "section-body-remove-exclamation-lines" then
    self.app:remove_section_body_exclamation_lines()
  elseif id == "section-body-remove-colon-lines" then
    self.app:remove_section_body_colon_lines()
  elseif id == "section-body-remove-semicolon-lines" then
    self.app:remove_section_body_semicolon_lines()
  elseif id == "section-body-period-line-percentage" then
    self.app:insert_section_body_period_line_percentage()
  elseif id == "section-body-question-line-percentage" then
    self.app:insert_section_body_question_line_percentage()
  elseif id == "section-body-exclamation-line-percentage" then
    self.app:insert_section_body_exclamation_line_percentage()
  elseif id == "section-body-colon-line-percentage" then
    self.app:insert_section_body_colon_line_percentage()
  elseif id == "section-body-semicolon-line-percentage" then
    self.app:insert_section_body_semicolon_line_percentage()
  elseif id == "section-body-period-line-count" then
    self.app:insert_section_body_period_line_count()
  elseif id == "section-body-question-line-count" then
    self.app:insert_section_body_question_line_count()
  elseif id == "section-body-exclamation-line-count" then
    self.app:insert_section_body_exclamation_line_count()
  elseif id == "section-body-colon-line-count" then
    self.app:insert_section_body_colon_line_count()
  elseif id == "section-body-semicolon-line-count" then
    self.app:insert_section_body_semicolon_line_count()
  elseif id == "section-body-insert-period-lines" then
    self.app:insert_section_body_period_lines()
  elseif id == "section-body-insert-question-lines" then
    self.app:insert_section_body_question_lines()
  elseif id == "section-body-insert-exclamation-lines" then
    self.app:insert_section_body_exclamation_lines()
  elseif id == "section-body-insert-colon-lines" then
    self.app:insert_section_body_colon_lines()
  elseif id == "section-body-insert-semicolon-lines" then
    self.app:insert_section_body_semicolon_lines()
  elseif id == "section-body-keep-todo-lines" then
    self.app:keep_section_body_todo_lines()
  elseif id == "section-body-keep-fixme-lines" then
    self.app:keep_section_body_fixme_lines()
  elseif id == "section-body-keep-note-lines" then
    self.app:keep_section_body_note_lines()
  elseif id == "section-body-keep-warning-lines" then
    self.app:keep_section_body_warning_lines()
  elseif id == "section-body-keep-hack-lines" then
    self.app:keep_section_body_hack_lines()
  elseif id == "section-body-remove-todo-lines" then
    self.app:remove_section_body_todo_lines()
  elseif id == "section-body-remove-fixme-lines" then
    self.app:remove_section_body_fixme_lines()
  elseif id == "section-body-remove-note-lines" then
    self.app:remove_section_body_note_lines()
  elseif id == "section-body-remove-warning-lines" then
    self.app:remove_section_body_warning_lines()
  elseif id == "section-body-remove-hack-lines" then
    self.app:remove_section_body_hack_lines()
  elseif id == "section-body-todo-line-percentage" then
    self.app:insert_section_body_todo_line_percentage()
  elseif id == "section-body-fixme-line-percentage" then
    self.app:insert_section_body_fixme_line_percentage()
  elseif id == "section-body-note-line-percentage" then
    self.app:insert_section_body_note_line_percentage()
  elseif id == "section-body-warning-line-percentage" then
    self.app:insert_section_body_warning_line_percentage()
  elseif id == "section-body-hack-line-percentage" then
    self.app:insert_section_body_hack_line_percentage()
  elseif id == "section-body-todo-line-count" then
    self.app:insert_section_body_todo_line_count()
  elseif id == "section-body-fixme-line-count" then
    self.app:insert_section_body_fixme_line_count()
  elseif id == "section-body-note-line-count" then
    self.app:insert_section_body_note_line_count()
  elseif id == "section-body-warning-line-count" then
    self.app:insert_section_body_warning_line_count()
  elseif id == "section-body-hack-line-count" then
    self.app:insert_section_body_hack_line_count()
  elseif id == "section-body-insert-todo-lines" then
    self.app:insert_section_body_todo_lines()
  elseif id == "section-body-insert-fixme-lines" then
    self.app:insert_section_body_fixme_lines()
  elseif id == "section-body-insert-note-lines" then
    self.app:insert_section_body_note_lines()
  elseif id == "section-body-insert-warning-lines" then
    self.app:insert_section_body_warning_lines()
  elseif id == "section-body-insert-hack-lines" then
    self.app:insert_section_body_hack_lines()
  elseif id == "section-body-keep-markdown-link-lines" then
    self.app:keep_section_body_markdown_link_lines()
  elseif id == "section-body-keep-wiki-link-lines" then
    self.app:keep_section_body_wiki_link_lines()
  elseif id == "section-body-keep-tag-lines" then
    self.app:keep_section_body_tag_lines()
  elseif id == "section-body-keep-inline-code-lines" then
    self.app:keep_section_body_inline_code_lines()
  elseif id == "section-body-keep-emphasis-lines" then
    self.app:keep_section_body_emphasis_lines()
  elseif id == "section-body-remove-markdown-link-lines" then
    self.app:remove_section_body_markdown_link_lines()
  elseif id == "section-body-remove-wiki-link-lines" then
    self.app:remove_section_body_wiki_link_lines()
  elseif id == "section-body-remove-tag-lines" then
    self.app:remove_section_body_tag_lines()
  elseif id == "section-body-remove-inline-code-lines" then
    self.app:remove_section_body_inline_code_lines()
  elseif id == "section-body-remove-emphasis-lines" then
    self.app:remove_section_body_emphasis_lines()
  elseif id == "section-body-markdown-link-line-percentage" then
    self.app:insert_section_body_markdown_link_line_percentage()
  elseif id == "section-body-wiki-link-line-percentage" then
    self.app:insert_section_body_wiki_link_line_percentage()
  elseif id == "section-body-tag-line-percentage" then
    self.app:insert_section_body_tag_line_percentage()
  elseif id == "section-body-inline-code-line-percentage" then
    self.app:insert_section_body_inline_code_line_percentage()
  elseif id == "section-body-emphasis-line-percentage" then
    self.app:insert_section_body_emphasis_line_percentage()
  elseif id == "section-body-markdown-link-line-count" then
    self.app:insert_section_body_markdown_link_line_count()
  elseif id == "section-body-wiki-link-line-count" then
    self.app:insert_section_body_wiki_link_line_count()
  elseif id == "section-body-tag-line-count" then
    self.app:insert_section_body_tag_line_count()
  elseif id == "section-body-inline-code-line-count" then
    self.app:insert_section_body_inline_code_line_count()
  elseif id == "section-body-emphasis-line-count" then
    self.app:insert_section_body_emphasis_line_count()
  elseif id == "section-body-insert-markdown-link-lines" then
    self.app:insert_section_body_markdown_link_lines()
  elseif id == "section-body-insert-wiki-link-lines" then
    self.app:insert_section_body_wiki_link_lines()
  elseif id == "section-body-insert-tag-lines" then
    self.app:insert_section_body_tag_lines()
  elseif id == "section-body-insert-inline-code-lines" then
    self.app:insert_section_body_inline_code_lines()
  elseif id == "section-body-insert-emphasis-lines" then
    self.app:insert_section_body_emphasis_lines()
  elseif id == "section-body-keep-uppercase-words" then
    self.app:keep_section_body_uppercase_words()
  elseif id == "section-body-keep-lowercase-words" then
    self.app:keep_section_body_lowercase_words()
  elseif id == "section-body-keep-capitalized-words" then
    self.app:keep_section_body_capitalized_words()
  elseif id == "section-body-keep-mixed-case-words" then
    self.app:keep_section_body_mixed_case_words()
  elseif id == "section-body-keep-numeric-words" then
    self.app:keep_section_body_numeric_words()
  elseif id == "section-body-remove-uppercase-words" then
    self.app:remove_section_body_uppercase_words()
  elseif id == "section-body-remove-lowercase-words" then
    self.app:remove_section_body_lowercase_words()
  elseif id == "section-body-remove-capitalized-words" then
    self.app:remove_section_body_capitalized_words()
  elseif id == "section-body-remove-mixed-case-words" then
    self.app:remove_section_body_mixed_case_words()
  elseif id == "section-body-remove-numeric-words" then
    self.app:remove_section_body_numeric_words()
  elseif id == "section-body-uppercase-word-percentage" then
    self.app:insert_section_body_uppercase_word_percentage()
  elseif id == "section-body-lowercase-word-percentage" then
    self.app:insert_section_body_lowercase_word_percentage()
  elseif id == "section-body-mixed-case-word-percentage" then
    self.app:insert_section_body_mixed_case_word_percentage()
  elseif id == "section-body-alphabetic-word-percentage" then
    self.app:insert_section_body_alphabetic_word_percentage()
  elseif id == "section-body-digit-only-word-percentage" then
    self.app:insert_section_body_digit_only_word_percentage()
  elseif id == "section-body-uppercase-word-count" then
    self.app:insert_section_body_uppercase_word_count()
  elseif id == "section-body-lowercase-word-count" then
    self.app:insert_section_body_lowercase_word_count()
  elseif id == "section-body-capitalized-word-count" then
    self.app:insert_section_body_capitalized_word_count()
  elseif id == "section-body-mixed-case-word-count" then
    self.app:insert_section_body_mixed_case_word_count()
  elseif id == "section-body-numeric-word-count" then
    self.app:insert_section_body_numeric_word_count()
  elseif id == "section-body-insert-uppercase-words" then
    self.app:insert_section_body_uppercase_words()
  elseif id == "section-body-insert-lowercase-words" then
    self.app:insert_section_body_lowercase_words()
  elseif id == "section-body-insert-capitalized-words" then
    self.app:insert_section_body_capitalized_words()
  elseif id == "section-body-insert-mixed-case-words" then
    self.app:insert_section_body_mixed_case_words()
  elseif id == "section-body-insert-numeric-words" then
    self.app:insert_section_body_numeric_words()
  elseif id == "section-body-keep-hyphenated-words" then
    self.app:keep_section_body_hyphenated_words()
  elseif id == "section-body-keep-underscored-words" then
    self.app:keep_section_body_underscored_words()
  elseif id == "section-body-keep-apostrophe-words" then
    self.app:keep_section_body_apostrophe_words()
  elseif id == "section-body-keep-dotted-words" then
    self.app:keep_section_body_dotted_words()
  elseif id == "section-body-keep-slashed-words" then
    self.app:keep_section_body_slashed_words()
  elseif id == "section-body-remove-hyphenated-words" then
    self.app:remove_section_body_hyphenated_words()
  elseif id == "section-body-remove-underscored-words" then
    self.app:remove_section_body_underscored_words()
  elseif id == "section-body-remove-apostrophe-words" then
    self.app:remove_section_body_apostrophe_words()
  elseif id == "section-body-remove-dotted-words" then
    self.app:remove_section_body_dotted_words()
  elseif id == "section-body-remove-slashed-words" then
    self.app:remove_section_body_slashed_words()
  elseif id == "section-body-hyphenated-word-percentage" then
    self.app:insert_section_body_hyphenated_word_percentage()
  elseif id == "section-body-underscored-word-percentage" then
    self.app:insert_section_body_underscored_word_percentage()
  elseif id == "section-body-apostrophe-word-percentage" then
    self.app:insert_section_body_apostrophe_word_percentage()
  elseif id == "section-body-dotted-word-percentage" then
    self.app:insert_section_body_dotted_word_percentage()
  elseif id == "section-body-slashed-word-percentage" then
    self.app:insert_section_body_slashed_word_percentage()
  elseif id == "section-body-hyphenated-word-count" then
    self.app:insert_section_body_hyphenated_word_count()
  elseif id == "section-body-underscored-word-count" then
    self.app:insert_section_body_underscored_word_count()
  elseif id == "section-body-apostrophe-word-count" then
    self.app:insert_section_body_apostrophe_word_count()
  elseif id == "section-body-dotted-word-count" then
    self.app:insert_section_body_dotted_word_count()
  elseif id == "section-body-slashed-word-count" then
    self.app:insert_section_body_slashed_word_count()
  elseif id == "section-body-insert-hyphenated-words" then
    self.app:insert_section_body_hyphenated_words()
  elseif id == "section-body-insert-underscored-words" then
    self.app:insert_section_body_underscored_words()
  elseif id == "section-body-insert-apostrophe-words" then
    self.app:insert_section_body_apostrophe_words()
  elseif id == "section-body-insert-dotted-words" then
    self.app:insert_section_body_dotted_words()
  elseif id == "section-body-insert-slashed-words" then
    self.app:insert_section_body_slashed_words()
  elseif id == "section-body-keep-indented-lines" then
    self.app:keep_section_body_indented_lines()
  elseif id == "section-body-keep-trailing-whitespace-lines" then
    self.app:keep_section_body_trailing_whitespace_lines()
  elseif id == "section-body-keep-tab-lines" then
    self.app:keep_section_body_tab_lines()
  elseif id == "section-body-keep-double-space-lines" then
    self.app:keep_section_body_double_space_lines()
  elseif id == "section-body-keep-whitespace-only-lines" then
    self.app:keep_section_body_whitespace_only_lines()
  elseif id == "section-body-remove-indented-lines" then
    self.app:remove_section_body_indented_lines()
  elseif id == "section-body-remove-trailing-whitespace-lines" then
    self.app:remove_section_body_trailing_whitespace_lines()
  elseif id == "section-body-remove-tab-lines" then
    self.app:remove_section_body_tab_lines()
  elseif id == "section-body-remove-double-space-lines" then
    self.app:remove_section_body_double_space_lines()
  elseif id == "section-body-remove-whitespace-only-lines" then
    self.app:remove_section_body_whitespace_only_lines()
  elseif id == "section-body-indented-line-percentage" then
    self.app:insert_section_body_indented_line_percentage()
  elseif id == "section-body-trailing-whitespace-line-percentage" then
    self.app:insert_section_body_trailing_whitespace_line_percentage()
  elseif id == "section-body-tab-line-percentage" then
    self.app:insert_section_body_tab_line_percentage()
  elseif id == "section-body-double-space-line-percentage" then
    self.app:insert_section_body_double_space_line_percentage()
  elseif id == "section-body-whitespace-only-line-percentage" then
    self.app:insert_section_body_whitespace_only_line_percentage()
  elseif id == "section-body-indented-line-count" then
    self.app:insert_section_body_indented_line_count()
  elseif id == "section-body-trailing-whitespace-line-count" then
    self.app:insert_section_body_trailing_whitespace_line_count()
  elseif id == "section-body-tab-line-count" then
    self.app:insert_section_body_tab_line_count()
  elseif id == "section-body-double-space-line-count" then
    self.app:insert_section_body_double_space_line_count()
  elseif id == "section-body-whitespace-only-line-count" then
    self.app:insert_section_body_whitespace_only_line_count()
  elseif id == "section-body-insert-indented-lines" then
    self.app:insert_section_body_indented_lines()
  elseif id == "section-body-insert-trailing-whitespace-lines" then
    self.app:insert_section_body_trailing_whitespace_lines()
  elseif id == "section-body-insert-tab-lines" then
    self.app:insert_section_body_tab_lines()
  elseif id == "section-body-insert-double-space-lines" then
    self.app:insert_section_body_double_space_lines()
  elseif id == "section-body-insert-whitespace-only-lines" then
    self.app:insert_section_body_whitespace_only_lines()
  elseif id == "section-body-keep-http-url-lines" then
    self.app:keep_section_body_http_url_lines()
  elseif id == "section-body-keep-https-url-lines" then
    self.app:keep_section_body_https_url_lines()
  elseif id == "section-body-keep-ftp-url-lines" then
    self.app:keep_section_body_ftp_url_lines()
  elseif id == "section-body-keep-mailto-url-lines" then
    self.app:keep_section_body_mailto_url_lines()
  elseif id == "section-body-keep-file-url-lines" then
    self.app:keep_section_body_file_url_lines()
  elseif id == "section-body-remove-http-url-lines" then
    self.app:remove_section_body_http_url_lines()
  elseif id == "section-body-remove-https-url-lines" then
    self.app:remove_section_body_https_url_lines()
  elseif id == "section-body-remove-ftp-url-lines" then
    self.app:remove_section_body_ftp_url_lines()
  elseif id == "section-body-remove-mailto-url-lines" then
    self.app:remove_section_body_mailto_url_lines()
  elseif id == "section-body-remove-file-url-lines" then
    self.app:remove_section_body_file_url_lines()
  elseif id == "section-body-http-url-line-percentage" then
    self.app:insert_section_body_http_url_line_percentage()
  elseif id == "section-body-https-url-line-percentage" then
    self.app:insert_section_body_https_url_line_percentage()
  elseif id == "section-body-ftp-url-line-percentage" then
    self.app:insert_section_body_ftp_url_line_percentage()
  elseif id == "section-body-mailto-url-line-percentage" then
    self.app:insert_section_body_mailto_url_line_percentage()
  elseif id == "section-body-file-url-line-percentage" then
    self.app:insert_section_body_file_url_line_percentage()
  elseif id == "section-body-http-url-line-count" then
    self.app:insert_section_body_http_url_line_count()
  elseif id == "section-body-https-url-line-count" then
    self.app:insert_section_body_https_url_line_count()
  elseif id == "section-body-ftp-url-line-count" then
    self.app:insert_section_body_ftp_url_line_count()
  elseif id == "section-body-mailto-url-line-count" then
    self.app:insert_section_body_mailto_url_line_count()
  elseif id == "section-body-file-url-line-count" then
    self.app:insert_section_body_file_url_line_count()
  elseif id == "section-body-insert-http-url-lines" then
    self.app:insert_section_body_http_url_lines()
  elseif id == "section-body-insert-https-url-lines" then
    self.app:insert_section_body_https_url_lines()
  elseif id == "section-body-insert-ftp-url-lines" then
    self.app:insert_section_body_ftp_url_lines()
  elseif id == "section-body-insert-mailto-url-lines" then
    self.app:insert_section_body_mailto_url_lines()
  elseif id == "section-body-insert-file-url-lines" then
    self.app:insert_section_body_file_url_lines()
  elseif id == "section-body-keep-period-sentences" then
    self.app:keep_section_body_period_sentences()
  elseif id == "section-body-keep-ellipsis-sentences" then
    self.app:keep_section_body_ellipsis_sentences()
  elseif id == "section-body-keep-question-sentences" then
    self.app:keep_section_body_question_sentences()
  elseif id == "section-body-keep-exclamation-sentences" then
    self.app:keep_section_body_exclamation_sentences()
  elseif id == "section-body-keep-mixed-ending-sentences" then
    self.app:keep_section_body_mixed_ending_sentences()
  elseif id == "section-body-remove-period-sentences" then
    self.app:remove_section_body_period_sentences()
  elseif id == "section-body-remove-ellipsis-sentences" then
    self.app:remove_section_body_ellipsis_sentences()
  elseif id == "section-body-remove-question-sentences" then
    self.app:remove_section_body_question_sentences()
  elseif id == "section-body-remove-exclamation-sentences" then
    self.app:remove_section_body_exclamation_sentences()
  elseif id == "section-body-remove-mixed-ending-sentences" then
    self.app:remove_section_body_mixed_ending_sentences()
  elseif id == "section-body-period-sentence-percentage" then
    self.app:insert_section_body_period_sentence_percentage()
  elseif id == "section-body-ellipsis-sentence-percentage" then
    self.app:insert_section_body_ellipsis_sentence_percentage()
  elseif id == "section-body-question-sentence-percentage" then
    self.app:insert_section_body_question_sentence_percentage()
  elseif id == "section-body-exclamation-sentence-percentage" then
    self.app:insert_section_body_exclamation_sentence_percentage()
  elseif id == "section-body-mixed-ending-sentence-percentage" then
    self.app:insert_section_body_mixed_ending_sentence_percentage()
  elseif id == "section-body-period-sentence-count" then
    self.app:insert_section_body_period_sentence_count()
  elseif id == "section-body-ellipsis-sentence-count" then
    self.app:insert_section_body_ellipsis_sentence_count()
  elseif id == "section-body-question-sentence-count" then
    self.app:insert_section_body_question_sentence_count()
  elseif id == "section-body-exclamation-sentence-count" then
    self.app:insert_section_body_exclamation_sentence_count()
  elseif id == "section-body-mixed-ending-sentence-count" then
    self.app:insert_section_body_mixed_ending_sentence_count()
  elseif id == "section-body-insert-period-sentences" then
    self.app:insert_section_body_period_sentences()
  elseif id == "section-body-insert-ellipsis-sentences" then
    self.app:insert_section_body_ellipsis_sentences()
  elseif id == "section-body-insert-question-sentences" then
    self.app:insert_section_body_question_sentences()
  elseif id == "section-body-insert-exclamation-sentences" then
    self.app:insert_section_body_exclamation_sentences()
  elseif id == "section-body-insert-mixed-ending-sentences" then
    self.app:insert_section_body_mixed_ending_sentences()
  elseif id == "section-body-keep-dash-list-lines" then
    self.app:keep_section_body_dash_list_lines()
  elseif id == "section-body-keep-asterisk-list-lines" then
    self.app:keep_section_body_asterisk_list_lines()
  elseif id == "section-body-keep-plus-list-lines" then
    self.app:keep_section_body_plus_list_lines()
  elseif id == "section-body-keep-ordered-dot-list-lines" then
    self.app:keep_section_body_ordered_dot_list_lines()
  elseif id == "section-body-keep-ordered-paren-list-lines" then
    self.app:keep_section_body_ordered_paren_list_lines()
  elseif id == "section-body-remove-dash-list-lines" then
    self.app:remove_section_body_dash_list_lines()
  elseif id == "section-body-remove-asterisk-list-lines" then
    self.app:remove_section_body_asterisk_list_lines()
  elseif id == "section-body-remove-plus-list-lines" then
    self.app:remove_section_body_plus_list_lines()
  elseif id == "section-body-remove-ordered-dot-list-lines" then
    self.app:remove_section_body_ordered_dot_list_lines()
  elseif id == "section-body-remove-ordered-paren-list-lines" then
    self.app:remove_section_body_ordered_paren_list_lines()
  elseif id == "section-body-dash-list-line-percentage" then
    self.app:insert_section_body_dash_list_line_percentage()
  elseif id == "section-body-asterisk-list-line-percentage" then
    self.app:insert_section_body_asterisk_list_line_percentage()
  elseif id == "section-body-plus-list-line-percentage" then
    self.app:insert_section_body_plus_list_line_percentage()
  elseif id == "section-body-ordered-dot-list-line-percentage" then
    self.app:insert_section_body_ordered_dot_list_line_percentage()
  elseif id == "section-body-ordered-paren-list-line-percentage" then
    self.app:insert_section_body_ordered_paren_list_line_percentage()
  elseif id == "section-body-dash-list-line-count" then
    self.app:insert_section_body_dash_list_line_count()
  elseif id == "section-body-asterisk-list-line-count" then
    self.app:insert_section_body_asterisk_list_line_count()
  elseif id == "section-body-plus-list-line-count" then
    self.app:insert_section_body_plus_list_line_count()
  elseif id == "section-body-ordered-dot-list-line-count" then
    self.app:insert_section_body_ordered_dot_list_line_count()
  elseif id == "section-body-ordered-paren-list-line-count" then
    self.app:insert_section_body_ordered_paren_list_line_count()
  elseif id == "section-body-insert-dash-list-lines" then
    self.app:insert_section_body_dash_list_lines()
  elseif id == "section-body-insert-asterisk-list-lines" then
    self.app:insert_section_body_asterisk_list_lines()
  elseif id == "section-body-insert-plus-list-lines" then
    self.app:insert_section_body_plus_list_lines()
  elseif id == "section-body-insert-ordered-dot-list-lines" then
    self.app:insert_section_body_ordered_dot_list_lines()
  elseif id == "section-body-insert-ordered-paren-list-lines" then
    self.app:insert_section_body_ordered_paren_list_lines()
  elseif id == "section-body-copy-h1-lines" then
    self.app:copy_section_body_h1_lines()
  elseif id == "section-body-copy-h2-lines" then
    self.app:copy_section_body_h2_lines()
  elseif id == "section-body-copy-h3-lines" then
    self.app:copy_section_body_h3_lines()
  elseif id == "section-body-copy-h4-lines" then
    self.app:copy_section_body_h4_lines()
  elseif id == "section-body-copy-h5-plus-lines" then
    self.app:copy_section_body_h5_plus_lines()
  elseif id == "section-body-copy-dash-list-lines" then
    self.app:copy_section_body_dash_list_lines()
  elseif id == "section-body-copy-asterisk-list-lines" then
    self.app:copy_section_body_asterisk_list_lines()
  elseif id == "section-body-copy-plus-list-lines" then
    self.app:copy_section_body_plus_list_lines()
  elseif id == "section-body-copy-ordered-dot-list-lines" then
    self.app:copy_section_body_ordered_dot_list_lines()
  elseif id == "section-body-copy-ordered-paren-list-lines" then
    self.app:copy_section_body_ordered_paren_list_lines()
  elseif id == "section-body-copy-period-sentences" then
    self.app:copy_section_body_period_sentences()
  elseif id == "section-body-copy-ellipsis-sentences" then
    self.app:copy_section_body_ellipsis_sentences()
  elseif id == "section-body-copy-question-sentences" then
    self.app:copy_section_body_question_sentences()
  elseif id == "section-body-copy-exclamation-sentences" then
    self.app:copy_section_body_exclamation_sentences()
  elseif id == "section-body-copy-mixed-ending-sentences" then
    self.app:copy_section_body_mixed_ending_sentences()
  elseif id == "section-body-copy-http-url-lines" then
    self.app:copy_section_body_http_url_lines()
  elseif id == "section-body-copy-https-url-lines" then
    self.app:copy_section_body_https_url_lines()
  elseif id == "section-body-copy-ftp-url-lines" then
    self.app:copy_section_body_ftp_url_lines()
  elseif id == "section-body-copy-mailto-url-lines" then
    self.app:copy_section_body_mailto_url_lines()
  elseif id == "section-body-copy-file-url-lines" then
    self.app:copy_section_body_file_url_lines()
  elseif id == "section-body-copy-indented-lines" then
    self.app:copy_section_body_indented_lines()
  elseif id == "section-body-copy-trailing-whitespace-lines" then
    self.app:copy_section_body_trailing_whitespace_lines()
  elseif id == "section-body-copy-tab-lines" then
    self.app:copy_section_body_tab_lines()
  elseif id == "section-body-copy-double-space-lines" then
    self.app:copy_section_body_double_space_lines()
  elseif id == "section-body-copy-whitespace-only-lines" then
    self.app:copy_section_body_whitespace_only_lines()
  elseif id == "section-body-copy-hyphenated-words" then
    self.app:copy_section_body_hyphenated_words()
  elseif id == "section-body-copy-underscored-words" then
    self.app:copy_section_body_underscored_words()
  elseif id == "section-body-copy-apostrophe-words" then
    self.app:copy_section_body_apostrophe_words()
  elseif id == "section-body-copy-dotted-words" then
    self.app:copy_section_body_dotted_words()
  elseif id == "section-body-copy-slashed-words" then
    self.app:copy_section_body_slashed_words()
  elseif id == "section-body-copy-uppercase-words" then
    self.app:copy_section_body_uppercase_words()
  elseif id == "section-body-copy-lowercase-words" then
    self.app:copy_section_body_lowercase_words()
  elseif id == "section-body-copy-capitalized-words" then
    self.app:copy_section_body_capitalized_words()
  elseif id == "section-body-copy-mixed-case-words" then
    self.app:copy_section_body_mixed_case_words()
  elseif id == "section-body-copy-numeric-words" then
    self.app:copy_section_body_numeric_words()
  elseif id == "section-body-copy-markdown-link-lines" then
    self.app:copy_section_body_markdown_link_lines()
  elseif id == "section-body-copy-wiki-link-lines" then
    self.app:copy_section_body_wiki_link_lines()
  elseif id == "section-body-copy-tag-lines" then
    self.app:copy_section_body_tag_lines()
  elseif id == "section-body-copy-inline-code-lines" then
    self.app:copy_section_body_inline_code_lines()
  elseif id == "section-body-copy-emphasis-lines" then
    self.app:copy_section_body_emphasis_lines()
  elseif id == "section-body-copy-todo-lines" then
    self.app:copy_section_body_todo_lines()
  elseif id == "section-body-copy-fixme-lines" then
    self.app:copy_section_body_fixme_lines()
  elseif id == "section-body-copy-note-lines" then
    self.app:copy_section_body_note_lines()
  elseif id == "section-body-copy-warning-lines" then
    self.app:copy_section_body_warning_lines()
  elseif id == "section-body-copy-hack-lines" then
    self.app:copy_section_body_hack_lines()
  elseif id == "section-body-copy-period-lines" then
    self.app:copy_section_body_period_lines()
  elseif id == "section-body-copy-question-lines" then
    self.app:copy_section_body_question_lines()
  elseif id == "section-body-copy-exclamation-lines" then
    self.app:copy_section_body_exclamation_lines()
  elseif id == "section-body-copy-colon-lines" then
    self.app:copy_section_body_colon_lines()
  elseif id == "section-body-copy-semicolon-lines" then
    self.app:copy_section_body_semicolon_lines()
  elseif id == "section-body-copy-short-lines" then
    self.app:copy_section_body_short_lines()
  elseif id == "section-body-copy-medium-lines" then
    self.app:copy_section_body_medium_lines()
  elseif id == "section-body-copy-long-lines" then
    self.app:copy_section_body_long_lines()
  elseif id == "section-body-copy-very-long-lines" then
    self.app:copy_section_body_very_long_lines()
  elseif id == "section-body-copy-huge-lines" then
    self.app:copy_section_body_huge_lines()
  elseif id == "section-body-short-line-count" then
    self.app:insert_section_body_short_line_count()
  elseif id == "section-body-medium-line-count" then
    self.app:insert_section_body_medium_line_count()
  elseif id == "section-body-long-line-count" then
    self.app:insert_section_body_long_line_count()
  elseif id == "section-body-very-long-line-count" then
    self.app:insert_section_body_very_long_line_count()
  elseif id == "section-body-huge-line-count" then
    self.app:insert_section_body_huge_line_count()
  elseif id == "section-body-short-line-length-percentage" then
    self.app:insert_section_body_short_line_length_percentage()
  elseif id == "section-body-medium-line-length-percentage" then
    self.app:insert_section_body_medium_line_length_percentage()
  elseif id == "section-body-long-line-length-percentage" then
    self.app:insert_section_body_long_line_length_percentage()
  elseif id == "section-body-very-long-line-percentage" then
    self.app:insert_section_body_very_long_line_percentage()
  elseif id == "section-body-huge-line-percentage" then
    self.app:insert_section_body_huge_line_percentage()
  elseif id == "section-body-keep-heading-lines" then
    self.app:keep_section_body_heading_lines()
  elseif id == "section-body-keep-list-lines" then
    self.app:keep_section_body_list_lines()
  elseif id == "section-body-keep-quote-lines" then
    self.app:keep_section_body_quote_lines()
  elseif id == "section-body-keep-fence-lines" then
    self.app:keep_section_body_fence_lines()
  elseif id == "section-body-keep-table-lines" then
    self.app:keep_section_body_table_lines()
  elseif id == "section-body-remove-heading-lines" then
    self.app:remove_section_body_heading_lines()
  elseif id == "section-body-remove-list-lines" then
    self.app:remove_section_body_list_lines()
  elseif id == "section-body-remove-quote-lines" then
    self.app:remove_section_body_quote_lines()
  elseif id == "section-body-remove-fence-lines" then
    self.app:remove_section_body_fence_lines()
  elseif id == "section-body-remove-table-lines" then
    self.app:remove_section_body_table_lines()
  elseif id == "section-body-insert-heading-lines" then
    self.app:insert_section_body_heading_lines()
  elseif id == "section-body-insert-list-lines" then
    self.app:insert_section_body_list_lines()
  elseif id == "section-body-insert-quote-lines" then
    self.app:insert_section_body_quote_lines()
  elseif id == "section-body-insert-fence-lines" then
    self.app:insert_section_body_fence_lines()
  elseif id == "section-body-insert-table-lines" then
    self.app:insert_section_body_table_lines()
  elseif id == "section-body-copy-heading-lines" then
    self.app:copy_section_body_heading_lines()
  elseif id == "section-body-copy-list-lines" then
    self.app:copy_section_body_list_lines()
  elseif id == "section-body-copy-quote-lines" then
    self.app:copy_section_body_quote_lines()
  elseif id == "section-body-copy-fence-lines" then
    self.app:copy_section_body_fence_lines()
  elseif id == "section-body-copy-table-lines" then
    self.app:copy_section_body_table_lines()
  elseif id == "section-body-heading-line-percentage" then
    self.app:insert_section_body_heading_line_percentage()
  elseif id == "section-body-list-line-percentage" then
    self.app:insert_section_body_list_line_percentage()
  elseif id == "section-body-quote-line-percentage" then
    self.app:insert_section_body_quote_line_percentage()
  elseif id == "section-body-fence-line-percentage" then
    self.app:insert_section_body_fence_line_percentage()
  elseif id == "section-body-table-line-percentage" then
    self.app:insert_section_body_table_line_percentage()
  elseif id == "section-body-hapax-word-percentage" then
    self.app:insert_section_body_hapax_percentage()
  elseif id == "section-body-long-word-percentage" then
    self.app:insert_section_body_long_word_percentage()
  elseif id == "section-body-short-word-percentage" then
    self.app:insert_section_body_short_word_percentage()
  elseif id == "section-body-capitalized-word-percentage" then
    self.app:insert_section_body_capitalized_percentage()
  elseif id == "section-body-numeric-word-percentage" then
    self.app:insert_section_body_numeric_word_percentage()
  elseif id == "section-body-capitalize-sentences" then
    self.app:capitalize_section_body_sentences()
  elseif id == "section-body-add-period" then
    self.app:add_section_body_period()
  elseif id == "section-body-remove-space-before-punctuation" then
    self.app:remove_section_body_space_before_punctuation()
  elseif id == "section-body-fix-space-after-sentence" then
    self.app:fix_section_body_space_after_sentence()
  elseif id == "section-body-trim-line-ends" then
    self.app:trim_section_body_line_ends()
  elseif id == "section-body-first-blank-line" then
    self.app:insert_section_body_first_blank_line()
  elseif id == "section-body-last-blank-line" then
    self.app:insert_section_body_last_blank_line()
  elseif id == "section-body-first-indented-line" then
    self.app:insert_section_body_first_indented_line()
  elseif id == "section-body-first-trailing-line" then
    self.app:insert_section_body_first_trailing_line()
  elseif id == "section-body-first-tab-line" then
    self.app:insert_section_body_first_tab_line()
  elseif id == "section-body-blank-percentage" then
    self.app:insert_section_body_blank_percentage()
  elseif id == "section-body-nonblank-percentage" then
    self.app:insert_section_body_nonblank_percentage()
  elseif id == "section-body-indented-percentage" then
    self.app:insert_section_body_indented_percentage()
  elseif id == "section-body-trailing-percentage" then
    self.app:insert_section_body_trailing_percentage()
  elseif id == "section-body-tabs-percentage" then
    self.app:insert_section_body_tabs_percentage()
  elseif id == "section-body-trim-leading-blanks" then
    self.app:trim_section_body_leading_blanks()
  elseif id == "section-body-collapse-blanks" then
    self.app:collapse_section_body_blanks()
  elseif id == "section-body-remove-blanks" then
    self.app:remove_section_body_blanks()
  elseif id == "section-body-blank-after-heading" then
    self.app:blank_after_section_heading()
  elseif id == "section-body-unblank-after-heading" then
    self.app:unblank_after_section_heading()
  elseif id == "section-body-indent" then self.app:indent_section_body()
  elseif id == "section-body-outdent" then self.app:outdent_section_body()
  elseif id == "section-body-trim-trailing" then
    self.app:trim_section_body_trailing()
  elseif id == "section-body-trim-leading" then
    self.app:trim_section_body_leading()
  elseif id == "section-body-expand-tabs" then
    self.app:expand_section_body_tabs()
  elseif id == "section-body-first-line-indent" then
    self.app:insert_section_body_first_line_indent()
  elseif id == "section-body-last-line-indent" then
    self.app:insert_section_body_last_line_indent()
  elseif id == "section-body-shortest-line-indent" then
    self.app:insert_section_body_shortest_line_indent()
  elseif id == "section-body-longest-line-indent" then
    self.app:insert_section_body_longest_line_indent()
  elseif id == "section-body-average-line-indent" then
    self.app:insert_section_body_average_line_indent()
  elseif id == "section-body-insert-overview-csv" then
    self.app:insert_section_body_overview_csv()
  elseif id == "section-body-insert-line-csv" then
    self.app:insert_section_body_line_csv()
  elseif id == "section-body-insert-vocabulary-csv" then
    self.app:insert_section_body_vocabulary_csv()
  elseif id == "section-body-insert-sentence-csv" then
    self.app:insert_section_body_sentence_csv()
  elseif id == "section-body-insert-paragraph-csv" then
    self.app:insert_section_body_paragraph_csv()
  elseif id == "section-body-insert-overview-tsv" then
    self.app:insert_section_body_overview_tsv()
  elseif id == "section-body-insert-line-tsv" then
    self.app:insert_section_body_line_tsv()
  elseif id == "section-body-insert-vocabulary-tsv" then
    self.app:insert_section_body_vocabulary_tsv()
  elseif id == "section-body-insert-sentence-tsv" then
    self.app:insert_section_body_sentence_tsv()
  elseif id == "section-body-insert-paragraph-tsv" then
    self.app:insert_section_body_paragraph_tsv()
  elseif id == "section-body-insert-upper" then
    self.app:insert_section_body_uppercase()
  elseif id == "section-body-insert-lower" then
    self.app:insert_section_body_lowercase()
  elseif id == "section-body-insert-title" then
    self.app:insert_section_body_titlecase()
  elseif id == "section-body-insert-sentence-case" then
    self.app:insert_section_body_sentencecase()
  elseif id == "section-body-insert-toggle" then
    self.app:insert_section_body_togglecase()
  elseif id == "section-body-copy-upper" then
    self.app:copy_section_body_uppercase()
  elseif id == "section-body-copy-lower" then
    self.app:copy_section_body_lowercase()
  elseif id == "section-body-copy-title" then
    self.app:copy_section_body_titlecase()
  elseif id == "section-body-copy-sentence-case" then
    self.app:copy_section_body_sentencecase()
  elseif id == "section-body-copy-toggle" then
    self.app:copy_section_body_togglecase()
  elseif id == "section-body-insert-first-10-words" then
    self.app:insert_section_body_first_10_words()
  elseif id == "section-body-insert-first-25-words" then
    self.app:insert_section_body_first_25_words()
  elseif id == "section-body-insert-first-50-words" then
    self.app:insert_section_body_first_50_words()
  elseif id == "section-body-insert-last-10-words" then
    self.app:insert_section_body_last_10_words()
  elseif id == "section-body-insert-last-25-words" then
    self.app:insert_section_body_last_25_words()
  elseif id == "section-body-copy-first-10-words" then
    self.app:copy_section_body_first_10_words()
  elseif id == "section-body-copy-first-25-words" then
    self.app:copy_section_body_first_25_words()
  elseif id == "section-body-copy-first-50-words" then
    self.app:copy_section_body_first_50_words()
  elseif id == "section-body-copy-last-10-words" then
    self.app:copy_section_body_last_10_words()
  elseif id == "section-body-copy-last-25-words" then
    self.app:copy_section_body_last_25_words()
  elseif id == "section-body-insert-first-3-sentences" then
    self.app:insert_section_body_first_3_sentences()
  elseif id == "section-body-insert-first-5-sentences" then
    self.app:insert_section_body_first_5_sentences()
  elseif id == "section-body-insert-first-10-sentences" then
    self.app:insert_section_body_first_10_sentences()
  elseif id == "section-body-insert-last-5-sentences" then
    self.app:insert_section_body_last_5_sentences()
  elseif id == "section-body-insert-last-10-sentences" then
    self.app:insert_section_body_last_10_sentences()
  elseif id == "section-body-tiny-sentence-count" then
    self.app:insert_section_body_tiny_sentence_count()
  elseif id == "section-body-short-sentence-count" then
    self.app:insert_section_body_short_sentence_count()
  elseif id == "section-body-medium-sentence-count" then
    self.app:insert_section_body_medium_sentence_count()
  elseif id == "section-body-long-sentence-band-count" then
    self.app:insert_section_body_long_sentence_band_count()
  elseif id == "section-body-huge-sentence-count" then
    self.app:insert_section_body_huge_sentence_count()
  elseif id == "section-body-tiny-sentence-percentage" then
    self.app:insert_section_body_tiny_sentence_percentage()
  elseif id == "section-body-short-sentence-percentage" then
    self.app:insert_section_body_short_sentence_percentage()
  elseif id == "section-body-medium-sentence-percentage" then
    self.app:insert_section_body_medium_sentence_percentage()
  elseif id == "section-body-long-sentence-band-percentage" then
    self.app:insert_section_body_long_sentence_band_percentage()
  elseif id == "section-body-huge-sentence-percentage" then
    self.app:insert_section_body_huge_sentence_percentage()
  elseif id == "section-body-keep-tiny-sentences" then
    self.app:keep_section_body_tiny_sentences()
  elseif id == "section-body-keep-short-sentences" then
    self.app:keep_section_body_short_sentences()
  elseif id == "section-body-keep-medium-sentences" then
    self.app:keep_section_body_medium_sentences()
  elseif id == "section-body-keep-long-sentences-band" then
    self.app:keep_section_body_long_sentences_band()
  elseif id == "section-body-keep-huge-sentences" then
    self.app:keep_section_body_huge_sentences()
  elseif id == "section-body-remove-tiny-sentences" then
    self.app:remove_section_body_tiny_sentences()
  elseif id == "section-body-remove-short-sentences" then
    self.app:remove_section_body_short_sentences()
  elseif id == "section-body-remove-medium-sentences" then
    self.app:remove_section_body_medium_sentences()
  elseif id == "section-body-remove-long-sentences-band" then
    self.app:remove_section_body_long_sentences_band()
  elseif id == "section-body-remove-huge-sentences" then
    self.app:remove_section_body_huge_sentences()
  elseif id == "section-body-insert-tiny-sentences" then
    self.app:insert_section_body_tiny_sentences()
  elseif id == "section-body-insert-short-sentences" then
    self.app:insert_section_body_short_sentences()
  elseif id == "section-body-insert-medium-sentences" then
    self.app:insert_section_body_medium_sentences()
  elseif id == "section-body-insert-long-sentences-band" then
    self.app:insert_section_body_long_sentences_band()
  elseif id == "section-body-insert-huge-sentences" then
    self.app:insert_section_body_huge_sentences()
  elseif id == "section-body-keep-up-to-40-char-sentences" then
    self.app:keep_section_body_up_to_40_char_sentences()
  elseif id == "section-body-keep-41-80-char-sentences" then
    self.app:keep_section_body_41_80_char_sentences()
  elseif id == "section-body-keep-81-120-char-sentences" then
    self.app:keep_section_body_81_120_char_sentences()
  elseif id == "section-body-keep-121-200-char-sentences" then
    self.app:keep_section_body_121_200_char_sentences()
  elseif id == "section-body-keep-over-200-char-sentences" then
    self.app:keep_section_body_over_200_char_sentences()
  elseif id == "section-body-remove-up-to-40-char-sentences" then
    self.app:remove_section_body_up_to_40_char_sentences()
  elseif id == "section-body-remove-41-80-char-sentences" then
    self.app:remove_section_body_41_80_char_sentences()
  elseif id == "section-body-remove-81-120-char-sentences" then
    self.app:remove_section_body_81_120_char_sentences()
  elseif id == "section-body-remove-121-200-char-sentences" then
    self.app:remove_section_body_121_200_char_sentences()
  elseif id == "section-body-remove-over-200-char-sentences" then
    self.app:remove_section_body_over_200_char_sentences()
  elseif id == "section-body-up-to-40-char-sentence-percentage" then
    self.app:insert_section_body_up_to_40_char_sentence_percentage()
  elseif id == "section-body-41-80-char-sentence-percentage" then
    self.app:insert_section_body_41_80_char_sentence_percentage()
  elseif id == "section-body-81-120-char-sentence-percentage" then
    self.app:insert_section_body_81_120_char_sentence_percentage()
  elseif id == "section-body-121-200-char-sentence-percentage" then
    self.app:insert_section_body_121_200_char_sentence_percentage()
  elseif id == "section-body-over-200-char-sentence-percentage" then
    self.app:insert_section_body_over_200_char_sentence_percentage()
  elseif id == "section-body-up-to-40-char-sentence-count" then
    self.app:insert_section_body_up_to_40_char_sentence_count()
  elseif id == "section-body-41-80-char-sentence-count" then
    self.app:insert_section_body_41_80_char_sentence_count()
  elseif id == "section-body-81-120-char-sentence-count" then
    self.app:insert_section_body_81_120_char_sentence_count()
  elseif id == "section-body-121-200-char-sentence-count" then
    self.app:insert_section_body_121_200_char_sentence_count()
  elseif id == "section-body-over-200-char-sentence-count" then
    self.app:insert_section_body_over_200_char_sentence_count()
  elseif id == "section-body-insert-up-to-40-char-sentences" then
    self.app:insert_section_body_up_to_40_char_sentences()
  elseif id == "section-body-insert-41-80-char-sentences" then
    self.app:insert_section_body_41_80_char_sentences()
  elseif id == "section-body-insert-81-120-char-sentences" then
    self.app:insert_section_body_81_120_char_sentences()
  elseif id == "section-body-insert-121-200-char-sentences" then
    self.app:insert_section_body_121_200_char_sentences()
  elseif id == "section-body-insert-over-200-char-sentences" then
    self.app:insert_section_body_over_200_char_sentences()
  elseif id == "section-body-copy-up-to-40-char-sentences" then
    self.app:copy_section_body_up_to_40_char_sentences()
  elseif id == "section-body-copy-41-80-char-sentences" then
    self.app:copy_section_body_41_80_char_sentences()
  elseif id == "section-body-copy-81-120-char-sentences" then
    self.app:copy_section_body_81_120_char_sentences()
  elseif id == "section-body-copy-121-200-char-sentences" then
    self.app:copy_section_body_121_200_char_sentences()
  elseif id == "section-body-copy-over-200-char-sentences" then
    self.app:copy_section_body_over_200_char_sentences()
  elseif id == "section-body-copy-tiny-sentences" then
    self.app:copy_section_body_tiny_sentences()
  elseif id == "section-body-copy-short-sentences" then
    self.app:copy_section_body_short_sentences()
  elseif id == "section-body-copy-medium-sentences" then
    self.app:copy_section_body_medium_sentences()
  elseif id == "section-body-copy-long-sentences-band" then
    self.app:copy_section_body_long_sentences_band()
  elseif id == "section-body-copy-huge-sentences" then
    self.app:copy_section_body_huge_sentences()
  elseif id == "section-body-copy-first-3-sentences" then
    self.app:copy_section_body_first_3_sentences()
  elseif id == "section-body-copy-first-5-sentences" then
    self.app:copy_section_body_first_5_sentences()
  elseif id == "section-body-copy-first-10-sentences" then
    self.app:copy_section_body_first_10_sentences()
  elseif id == "section-body-copy-last-5-sentences" then
    self.app:copy_section_body_last_5_sentences()
  elseif id == "section-body-copy-last-10-sentences" then
    self.app:copy_section_body_last_10_sentences()
  elseif id == "section-body-insert-first-paragraph-block" then
    self.app:insert_section_body_first_paragraph_block()
  elseif id == "section-body-insert-first-3-paragraph-blocks" then
    self.app:insert_section_body_first_3_paragraphs()
  elseif id == "section-body-insert-first-5-paragraph-blocks" then
    self.app:insert_section_body_first_5_paragraphs()
  elseif id == "section-body-insert-last-3-paragraph-blocks" then
    self.app:insert_section_body_last_3_paragraphs()
  elseif id == "section-body-insert-last-5-paragraph-blocks" then
    self.app:insert_section_body_last_5_paragraphs()
  elseif id == "section-body-copy-first-paragraph-block" then
    self.app:copy_section_body_first_paragraph_block()
  elseif id == "section-body-copy-first-3-paragraph-blocks" then
    self.app:copy_section_body_first_3_paragraphs()
  elseif id == "section-body-copy-first-5-paragraph-blocks" then
    self.app:copy_section_body_first_5_paragraphs()
  elseif id == "section-body-copy-last-3-paragraph-blocks" then
    self.app:copy_section_body_last_3_paragraphs()
  elseif id == "section-body-copy-last-5-paragraph-blocks" then
    self.app:copy_section_body_last_5_paragraphs()
  elseif id == "section-body-insert-first-3-lines" then
    self.app:insert_section_body_first_3_lines()
  elseif id == "section-body-insert-first-5-lines" then
    self.app:insert_section_body_first_5_lines()
  elseif id == "section-body-insert-first-10-lines" then
    self.app:insert_section_body_first_10_lines()
  elseif id == "section-body-insert-last-5-lines" then
    self.app:insert_section_body_last_5_lines()
  elseif id == "section-body-insert-last-10-lines" then
    self.app:insert_section_body_last_10_lines()
  elseif id == "section-body-copy-first-3-lines" then
    self.app:copy_section_body_first_3_lines()
  elseif id == "section-body-copy-first-5-lines" then
    self.app:copy_section_body_first_5_lines()
  elseif id == "section-body-copy-first-10-lines" then
    self.app:copy_section_body_first_10_lines()
  elseif id == "section-body-copy-last-5-lines" then
    self.app:copy_section_body_last_5_lines()
  elseif id == "section-body-copy-last-10-lines" then
    self.app:copy_section_body_last_10_lines()
  elseif id == "section-body-strip-colon-numbers" then
    self.app:strip_section_body_colon_numbers()
  elseif id == "section-body-strip-dot-numbers" then
    self.app:strip_section_body_dot_numbers()
  elseif id == "section-body-strip-paren-numbers" then
    self.app:strip_section_body_paren_numbers()
  elseif id == "section-body-strip-pipe-numbers" then
    self.app:strip_section_body_pipe_numbers()
  elseif id == "section-body-strip-any-numbers" then
    self.app:strip_section_body_any_numbers()
  elseif id == "section-body-number-lines" then
    self.app:number_section_body_lines()
  elseif id == "section-body-number-zero-lines" then
    self.app:number_section_body_zero_padded_lines()
  elseif id == "section-body-number-right-lines" then
    self.app:number_section_body_right_aligned_lines()
  elseif id == "section-body-number-nonblank" then
    self.app:number_section_body_nonblank()
  elseif id == "section-body-renumber-nonblank" then
    self.app:renumber_section_body_nonblank()
  elseif id == "section-body-insert-line-numbers" then
    self.app:insert_section_body_with_line_numbers()
  elseif id == "section-body-insert-zero-padded-lines" then
    self.app:insert_section_body_with_zero_padded_lines()
  elseif id == "section-body-insert-right-aligned-lines" then
    self.app:insert_section_body_with_right_aligned_lines()
  elseif id == "section-body-insert-nonblank-line-numbers" then
    self.app:insert_section_body_with_nonblank_line_numbers()
  elseif id == "section-body-insert-renumbered-nonblank" then
    self.app:insert_section_body_renumbered_nonblank()
  elseif id == "section-body-copy-line-numbers" then
    self.app:copy_section_body_with_line_numbers()
  elseif id == "section-body-copy-zero-padded-lines" then
    self.app:copy_section_body_with_zero_padded_lines()
  elseif id == "section-body-copy-right-aligned-lines" then
    self.app:copy_section_body_with_right_aligned_lines()
  elseif id == "section-body-copy-nonblank-line-numbers" then
    self.app:copy_section_body_with_nonblank_line_numbers()
  elseif id == "section-body-copy-renumbered-nonblank" then
    self.app:copy_section_body_renumbered_nonblank()
  elseif id == "section-body-insert-overview-yaml" then
    self.app:insert_section_body_overview_yaml()
  elseif id == "section-body-insert-line-yaml" then
    self.app:insert_section_body_line_yaml()
  elseif id == "section-body-insert-vocabulary-yaml" then
    self.app:insert_section_body_vocabulary_yaml()
  elseif id == "section-body-insert-sentence-yaml" then
    self.app:insert_section_body_sentence_yaml()
  elseif id == "section-body-insert-paragraph-yaml" then
    self.app:insert_section_body_paragraph_yaml()
  elseif id == "section-body-overview-yaml" then
    self.app:copy_section_body_overview_yaml()
  elseif id == "section-body-line-yaml" then
    self.app:copy_section_body_line_yaml()
  elseif id == "section-body-vocabulary-yaml" then
    self.app:copy_section_body_vocabulary_yaml()
  elseif id == "section-body-sentence-yaml" then
    self.app:copy_section_body_sentence_yaml()
  elseif id == "section-body-paragraph-yaml" then
    self.app:copy_section_body_paragraph_yaml()
  elseif id == "section-body-insert-overview-html" then
    self.app:insert_section_body_overview_html()
  elseif id == "section-body-insert-line-html" then
    self.app:insert_section_body_line_html()
  elseif id == "section-body-insert-vocabulary-html" then
    self.app:insert_section_body_vocabulary_html()
  elseif id == "section-body-insert-sentence-html" then
    self.app:insert_section_body_sentence_html()
  elseif id == "section-body-insert-paragraph-html" then
    self.app:insert_section_body_paragraph_html()
  elseif id == "section-body-overview-html" then
    self.app:copy_section_body_overview_html()
  elseif id == "section-body-line-html" then
    self.app:copy_section_body_line_html()
  elseif id == "section-body-vocabulary-html" then
    self.app:copy_section_body_vocabulary_html()
  elseif id == "section-body-sentence-html" then
    self.app:copy_section_body_sentence_html()
  elseif id == "section-body-paragraph-html" then
    self.app:copy_section_body_paragraph_html()
  elseif id == "section-body-overview-tsv" then
    self.app:copy_section_body_overview_tsv()
  elseif id == "section-body-line-tsv" then
    self.app:copy_section_body_line_tsv()
  elseif id == "section-body-vocabulary-tsv" then
    self.app:copy_section_body_vocabulary_tsv()
  elseif id == "section-body-sentence-tsv" then
    self.app:copy_section_body_sentence_tsv()
  elseif id == "section-body-paragraph-tsv" then
    self.app:copy_section_body_paragraph_tsv()
  elseif id == "section-body-overview-csv" then
    self.app:copy_section_body_overview_csv()
  elseif id == "section-body-line-csv" then
    self.app:copy_section_body_line_csv()
  elseif id == "section-body-vocabulary-csv" then
    self.app:copy_section_body_vocabulary_csv()
  elseif id == "section-body-sentence-csv" then
    self.app:copy_section_body_sentence_csv()
  elseif id == "section-body-paragraph-csv" then
    self.app:copy_section_body_paragraph_csv()
  elseif id == "section-body-insert-overview-table" then
    self.app:insert_section_body_overview_table()
  elseif id == "section-body-insert-line-table" then
    self.app:insert_section_body_line_table()
  elseif id == "section-body-insert-vocabulary-table" then
    self.app:insert_section_body_vocabulary_table()
  elseif id == "section-body-insert-sentence-table" then
    self.app:insert_section_body_sentence_table()
  elseif id == "section-body-insert-paragraph-table" then
    self.app:insert_section_body_paragraph_table()
  elseif id == "section-body-overview-table" then
    self.app:copy_section_body_overview_table()
  elseif id == "section-body-line-table" then
    self.app:copy_section_body_line_table()
  elseif id == "section-body-vocabulary-table" then
    self.app:copy_section_body_vocabulary_table()
  elseif id == "section-body-sentence-table" then
    self.app:copy_section_body_sentence_table()
  elseif id == "section-body-paragraph-table" then
    self.app:copy_section_body_paragraph_table()
  elseif id == "section-body-insert-overview-json" then
    self.app:insert_section_body_overview_json()
  elseif id == "section-body-insert-line-json" then
    self.app:insert_section_body_line_json()
  elseif id == "section-body-insert-vocabulary-json" then
    self.app:insert_section_body_vocabulary_json()
  elseif id == "section-body-insert-sentence-json" then
    self.app:insert_section_body_sentence_json()
  elseif id == "section-body-insert-paragraph-json" then
    self.app:insert_section_body_paragraph_json()
  elseif id == "section-body-overview-json" then
    self.app:copy_section_body_overview_json()
  elseif id == "section-body-line-json" then
    self.app:copy_section_body_line_json()
  elseif id == "section-body-vocabulary-json" then
    self.app:copy_section_body_vocabulary_summary_json()
  elseif id == "section-body-sentence-json" then
    self.app:copy_section_body_sentence_json()
  elseif id == "section-body-paragraph-json" then
    self.app:copy_section_body_paragraph_json()
  elseif id == "section-body-insert-overview-summary" then
    self.app:insert_section_body_overview_summary()
  elseif id == "section-body-insert-line-summary" then
    self.app:insert_section_body_line_summary()
  elseif id == "section-body-insert-vocabulary-summary" then
    self.app:insert_section_body_vocabulary_summary()
  elseif id == "section-body-insert-sentence-summary" then
    self.app:insert_section_body_sentence_summary()
  elseif id == "section-body-insert-paragraph-summary" then
    self.app:insert_section_body_paragraph_summary()
  elseif id == "section-body-copy-overview-summary" then
    self.app:copy_section_body_overview_summary()
  elseif id == "section-body-copy-line-summary" then
    self.app:copy_section_body_line_summary()
  elseif id == "section-body-copy-vocabulary-summary" then
    self.app:copy_section_body_vocabulary_summary()
  elseif id == "section-body-copy-sentence-summary" then
    self.app:copy_section_body_sentence_summary()
  elseif id == "section-body-copy-paragraph-summary" then
    self.app:copy_section_body_paragraph_summary()
  elseif id == "section-body-first-line-number" then
    self.app:insert_section_body_first_line_number()
  elseif id == "section-body-last-line-number" then
    self.app:insert_section_body_last_line_number()
  elseif id == "section-body-shortest-line-number" then
    self.app:insert_section_body_shortest_line_number()
  elseif id == "section-body-longest-line-number" then
    self.app:insert_section_body_longest_line_number()
  elseif id == "section-body-middle-line-number" then
    self.app:insert_section_body_middle_line_number()
  elseif id == "section-body-first-paragraph-column" then
    self.app:insert_section_body_first_paragraph_column()
  elseif id == "section-body-last-paragraph-column" then
    self.app:insert_section_body_last_paragraph_column()
  elseif id == "section-body-shortest-paragraph-column" then
    self.app:insert_section_body_shortest_paragraph_column()
  elseif id == "section-body-longest-paragraph-column" then
    self.app:insert_section_body_longest_paragraph_column()
  elseif id == "section-body-middle-paragraph-column" then
    self.app:insert_section_body_middle_paragraph_column()
  elseif id == "section-body-first-sentence-column" then
    self.app:insert_section_body_first_sentence_column()
  elseif id == "section-body-last-sentence-column" then
    self.app:insert_section_body_last_sentence_column()
  elseif id == "section-body-shortest-sentence-column" then
    self.app:insert_section_body_shortest_sentence_column()
  elseif id == "section-body-longest-sentence-column" then
    self.app:insert_section_body_longest_sentence_column()
  elseif id == "section-body-middle-sentence-column" then
    self.app:insert_section_body_middle_sentence_column()
  elseif id == "section-body-first-sentence-line" then
    self.app:insert_section_body_first_sentence_line()
  elseif id == "section-body-last-sentence-line" then
    self.app:insert_section_body_last_sentence_line()
  elseif id == "section-body-shortest-sentence-line" then
    self.app:insert_section_body_shortest_sentence_line()
  elseif id == "section-body-longest-sentence-line" then
    self.app:insert_section_body_longest_sentence_line()
  elseif id == "section-body-middle-sentence-line" then
    self.app:insert_section_body_middle_sentence_line()
  elseif id == "section-body-first-paragraph-line" then
    self.app:insert_section_body_first_paragraph_line()
  elseif id == "section-body-last-paragraph-line" then
    self.app:insert_section_body_last_paragraph_line()
  elseif id == "section-body-shortest-paragraph-line" then
    self.app:insert_section_body_shortest_paragraph_line()
  elseif id == "section-body-longest-paragraph-line" then
    self.app:insert_section_body_longest_paragraph_line()
  elseif id == "section-body-middle-paragraph-line" then
    self.app:insert_section_body_middle_paragraph_line()
  elseif id == "section-body-first-word-column" then
    self.app:insert_section_body_first_word_column()
  elseif id == "section-body-last-word-column" then
    self.app:insert_section_body_last_word_column()
  elseif id == "section-body-longest-word-column" then
    self.app:insert_section_body_longest_word_column()
  elseif id == "section-body-shortest-word-column" then
    self.app:insert_section_body_shortest_word_column()
  elseif id == "section-body-common-word-column" then
    self.app:insert_section_body_common_word_column()
  elseif id == "section-body-first-word-line" then
    self.app:insert_section_body_first_word_line()
  elseif id == "section-body-last-word-line" then
    self.app:insert_section_body_last_word_line()
  elseif id == "section-body-longest-word-line" then
    self.app:insert_section_body_longest_word_line()
  elseif id == "section-body-shortest-word-line" then
    self.app:insert_section_body_shortest_word_line()
  elseif id == "section-body-common-word-line" then
    self.app:insert_section_body_common_word_line()
  elseif id == "section-body-first-word-occurrences" then
    self.app:insert_section_body_first_word_occurrences()
  elseif id == "section-body-last-word-occurrences" then
    self.app:insert_section_body_last_word_occurrences()
  elseif id == "section-body-longest-word-occurrences" then
    self.app:insert_section_body_longest_word_occurrences()
  elseif id == "section-body-shortest-word-occurrences" then
    self.app:insert_section_body_shortest_word_occurrences()
  elseif id == "section-body-common-word-occurrences" then
    self.app:insert_section_body_common_word_occurrences()
  elseif id == "section-body-keep-two-occurrence-words" then
    self.app:keep_section_body_two_occurrence_words()
  elseif id == "section-body-keep-three-to-five-occurrence-words" then
    self.app:keep_section_body_three_to_five_occurrence_words()
  elseif id == "section-body-keep-six-to-ten-occurrence-words" then
    self.app:keep_section_body_six_to_ten_occurrence_words()
  elseif id == "section-body-keep-eleven-to-twenty-occurrence-words" then
    self.app:keep_section_body_eleven_to_twenty_occurrence_words()
  elseif id == "section-body-keep-twenty-one-plus-occurrence-words" then
    self.app:keep_section_body_twenty_one_plus_occurrence_words()
  elseif id == "section-body-remove-two-occurrence-words" then
    self.app:remove_section_body_two_occurrence_words()
  elseif id == "section-body-remove-three-to-five-occurrence-words" then
    self.app:remove_section_body_three_to_five_occurrence_words()
  elseif id == "section-body-remove-six-to-ten-occurrence-words" then
    self.app:remove_section_body_six_to_ten_occurrence_words()
  elseif id == "section-body-remove-eleven-to-twenty-occurrence-words" then
    self.app:remove_section_body_eleven_to_twenty_occurrence_words()
  elseif id == "section-body-remove-twenty-one-plus-occurrence-words" then
    self.app:remove_section_body_twenty_one_plus_occurrence_words()
  elseif id == "section-body-insert-two-occurrence-words" then
    self.app:insert_section_body_two_occurrence_words()
  elseif id == "section-body-insert-three-to-five-occurrence-words" then
    self.app:insert_section_body_three_to_five_occurrence_words()
  elseif id == "section-body-insert-six-to-ten-occurrence-words" then
    self.app:insert_section_body_six_to_ten_occurrence_words()
  elseif id == "section-body-insert-eleven-to-twenty-occurrence-words" then
    self.app:insert_section_body_eleven_to_twenty_occurrence_words()
  elseif id == "section-body-insert-twenty-one-plus-occurrence-words" then
    self.app:insert_section_body_twenty_one_plus_occurrence_words()
  elseif id == "section-body-copy-two-occurrence-words" then
    self.app:copy_section_body_two_occurrence_words()
  elseif id == "section-body-copy-three-to-five-occurrence-words" then
    self.app:copy_section_body_three_to_five_occurrence_words()
  elseif id == "section-body-copy-six-to-ten-occurrence-words" then
    self.app:copy_section_body_six_to_ten_occurrence_words()
  elseif id == "section-body-copy-eleven-to-twenty-occurrence-words" then
    self.app:copy_section_body_eleven_to_twenty_occurrence_words()
  elseif id == "section-body-copy-twenty-one-plus-occurrence-words" then
    self.app:copy_section_body_twenty_one_plus_occurrence_words()
  elseif id == "section-body-two-occurrence-word-percentage" then
    self.app:insert_section_body_two_occurrence_word_percentage()
  elseif id == "section-body-three-to-five-occurrence-word-percentage" then
    self.app:insert_section_body_three_to_five_occurrence_word_percentage()
  elseif id == "section-body-six-to-ten-occurrence-word-percentage" then
    self.app:insert_section_body_six_to_ten_occurrence_word_percentage()
  elseif id == "section-body-eleven-to-twenty-occurrence-word-percentage" then
    self.app:insert_section_body_eleven_to_twenty_occurrence_word_percentage()
  elseif id == "section-body-twenty-one-plus-occurrence-word-percentage" then
    self.app:insert_section_body_twenty_one_plus_occurrence_word_percentage()
  elseif id == "section-body-two-occurrence-word-count" then
    self.app:insert_section_body_two_occurrence_word_count()
  elseif id == "section-body-three-to-five-occurrence-word-count" then
    self.app:insert_section_body_three_to_five_occurrence_word_count()
  elseif id == "section-body-six-to-ten-occurrence-word-count" then
    self.app:insert_section_body_six_to_ten_occurrence_word_count()
  elseif id == "section-body-eleven-to-twenty-occurrence-word-count" then
    self.app:insert_section_body_eleven_to_twenty_occurrence_word_count()
  elseif id == "section-body-twenty-one-plus-occurrence-word-count" then
    self.app:insert_section_body_twenty_one_plus_occurrence_word_count()
  elseif id == "section-body-copy-first-line" then
    self.app:copy_section_body_first_line()
  elseif id == "section-body-copy-last-line" then
    self.app:copy_section_body_last_line()
  elseif id == "section-body-copy-shortest-line" then
    self.app:copy_section_body_shortest_line()
  elseif id == "section-body-copy-longest-line" then
    self.app:copy_section_body_longest_line()
  elseif id == "section-body-copy-middle-line" then
    self.app:copy_section_body_middle_line()
  elseif id == "section-body-copy-first-paragraph" then
    self.app:copy_section_body_first_paragraph()
  elseif id == "section-body-copy-last-paragraph" then
    self.app:copy_section_body_last_paragraph()
  elseif id == "section-body-copy-shortest-paragraph" then
    self.app:copy_section_body_shortest_paragraph()
  elseif id == "section-body-copy-longest-paragraph" then
    self.app:copy_section_body_longest_paragraph()
  elseif id == "section-body-copy-middle-paragraph" then
    self.app:copy_section_body_middle_paragraph()
  elseif id == "section-body-copy-first-sentence" then
    self.app:copy_section_body_first_sentence()
  elseif id == "section-body-copy-last-sentence" then
    self.app:copy_section_body_last_sentence()
  elseif id == "section-body-copy-shortest-sentence" then
    self.app:copy_section_body_shortest_sentence()
  elseif id == "section-body-copy-longest-sentence" then
    self.app:copy_section_body_longest_sentence()
  elseif id == "section-body-copy-middle-sentence" then
    self.app:copy_section_body_middle_sentence()
  elseif id == "section-body-first-word" then
    self.app:copy_section_body_first_word()
  elseif id == "section-body-last-word" then
    self.app:copy_section_body_last_word()
  elseif id == "section-body-longest-word" then
    self.app:copy_section_body_longest_word()
  elseif id == "section-body-shortest-word" then
    self.app:copy_section_body_shortest_word()
  elseif id == "section-body-common-word" then
    self.app:copy_section_body_common_word()
  elseif id == "section-body-paragraphs-list" then
    self.app:copy_section_body_paragraphs_list()
  elseif id == "section-body-paragraphs-numbered" then
    self.app:copy_section_body_paragraphs_numbered()
  elseif id == "section-body-paragraphs-unique" then
    self.app:copy_section_body_paragraphs_unique()
  elseif id == "section-body-paragraphs-long" then
    self.app:copy_section_body_paragraphs_long()
  elseif id == "section-body-paragraphs-counts" then
    self.app:copy_section_body_paragraphs_counts()
  elseif id == "section-body-sentences-list" then
    self.app:copy_section_body_sentences_list()
  elseif id == "section-body-sentences-numbered" then
    self.app:copy_section_body_sentences_numbered()
  elseif id == "section-body-sentences-unique" then
    self.app:copy_section_body_sentences_unique()
  elseif id == "section-body-sentences-long" then
    self.app:copy_section_body_sentences_long()
  elseif id == "section-body-sentences-counts" then
    self.app:copy_section_body_sentences_counts()
  elseif id == "section-body-copy-json" then
    self.app:copy_section_body_json()
  elseif id == "section-body-copy-inline-code" then
    self.app:copy_section_body_code()
  elseif id == "section-body-copy-numbered" then
    self.app:copy_section_body_numbered()
  elseif id == "section-body-copy-html-pre" then
    self.app:copy_section_body_html_pre()
  elseif id == "section-body-copy-fence" then
    self.app:copy_section_body_fence()
  elseif id == "section-body-lines-alpha" then
    self.app:arrange_section_body_lines_alpha()
  elseif id == "section-body-lines-reverse" then
    self.app:arrange_section_body_lines_reverse()
  elseif id == "section-body-lines-length" then
    self.app:arrange_section_body_lines_length()
  elseif id == "section-body-lines-dedupe" then
    self.app:arrange_section_body_lines_dedupe()
  elseif id == "section-body-lines-number" then
    self.app:arrange_section_body_lines_number()
  elseif id == "section-body-lines-alpha-desc" then
    self.app:arrange_section_body_lines_alpha_desc()
  elseif id == "section-body-lines-length-desc" then
    self.app:arrange_section_body_lines_length_desc()
  elseif id == "section-body-lines-words-asc" then
    self.app:arrange_section_body_lines_words_asc()
  elseif id == "section-body-lines-words-desc" then
    self.app:arrange_section_body_lines_words_desc()
  elseif id == "section-body-lines-indent" then
    self.app:arrange_section_body_lines_indent()
  elseif id == "section-body-longest-paragraph" then
    self.app:insert_section_body_longest_paragraph()
  elseif id == "section-body-shortest-paragraph" then
    self.app:insert_section_body_shortest_paragraph()
  elseif id == "section-body-average-paragraph" then
    self.app:insert_section_body_average_paragraph()
  elseif id == "section-body-longest-paragraph-text" then
    self.app:insert_section_body_longest_paragraph_text()
  elseif id == "section-body-paragraphs-per-heading" then
    self.app:insert_section_body_paragraphs_per_heading()
  elseif id == "section-body-keep-one-line-paragraphs" then
    self.app:keep_section_body_one_line_paragraphs()
  elseif id == "section-body-keep-two-line-paragraphs" then
    self.app:keep_section_body_two_line_paragraphs()
  elseif id == "section-body-keep-three-to-five-line-paragraphs" then
    self.app:keep_section_body_three_to_five_line_paragraphs()
  elseif id == "section-body-keep-six-to-ten-line-paragraphs" then
    self.app:keep_section_body_six_to_ten_line_paragraphs()
  elseif id == "section-body-keep-eleven-plus-line-paragraphs" then
    self.app:keep_section_body_eleven_plus_line_paragraphs()
  elseif id == "section-body-remove-one-line-paragraphs" then
    self.app:remove_section_body_one_line_paragraphs()
  elseif id == "section-body-remove-two-line-paragraphs" then
    self.app:remove_section_body_two_line_paragraphs()
  elseif id == "section-body-remove-three-to-five-line-paragraphs" then
    self.app:remove_section_body_three_to_five_line_paragraphs()
  elseif id == "section-body-remove-six-to-ten-line-paragraphs" then
    self.app:remove_section_body_six_to_ten_line_paragraphs()
  elseif id == "section-body-remove-eleven-plus-line-paragraphs" then
    self.app:remove_section_body_eleven_plus_line_paragraphs()
  elseif id == "section-body-insert-one-line-paragraphs" then
    self.app:insert_section_body_one_line_paragraphs()
  elseif id == "section-body-insert-two-line-paragraphs" then
    self.app:insert_section_body_two_line_paragraphs()
  elseif id == "section-body-insert-three-to-five-line-paragraphs" then
    self.app:insert_section_body_three_to_five_line_paragraphs()
  elseif id == "section-body-insert-six-to-ten-line-paragraphs" then
    self.app:insert_section_body_six_to_ten_line_paragraphs()
  elseif id == "section-body-insert-eleven-plus-line-paragraphs" then
    self.app:insert_section_body_eleven_plus_line_paragraphs()
  elseif id == "section-body-1-10-word-paragraph-percentage" then
    self.app:insert_section_body_1_10_word_paragraph_percentage()
  elseif id == "section-body-11-25-word-paragraph-percentage" then
    self.app:insert_section_body_11_25_word_paragraph_percentage()
  elseif id == "section-body-26-50-word-paragraph-percentage" then
    self.app:insert_section_body_26_50_word_paragraph_percentage()
  elseif id == "section-body-51-100-word-paragraph-percentage" then
    self.app:insert_section_body_51_100_word_paragraph_percentage()
  elseif id == "section-body-101-plus-word-paragraph-percentage" then
    self.app:insert_section_body_101_plus_word_paragraph_percentage()
  elseif id == "section-body-1-10-word-paragraph-count" then
    self.app:insert_section_body_1_10_word_paragraph_count()
  elseif id == "section-body-11-25-word-paragraph-count" then
    self.app:insert_section_body_11_25_word_paragraph_count()
  elseif id == "section-body-26-50-word-paragraph-count" then
    self.app:insert_section_body_26_50_word_paragraph_count()
  elseif id == "section-body-51-100-word-paragraph-count" then
    self.app:insert_section_body_51_100_word_paragraph_count()
  elseif id == "section-body-101-plus-word-paragraph-count" then
    self.app:insert_section_body_101_plus_word_paragraph_count()
  elseif id == "section-body-keep-1-10-word-paragraphs" then
    self.app:keep_section_body_paragraphs_1_10_words()
  elseif id == "section-body-keep-11-25-word-paragraphs" then
    self.app:keep_section_body_paragraphs_11_25_words()
  elseif id == "section-body-keep-26-50-word-paragraphs" then
    self.app:keep_section_body_paragraphs_26_50_words()
  elseif id == "section-body-keep-51-100-word-paragraphs" then
    self.app:keep_section_body_paragraphs_51_100_words()
  elseif id == "section-body-keep-101-plus-word-paragraphs" then
    self.app:keep_section_body_paragraphs_101_plus_words()
  elseif id == "section-body-remove-1-10-word-paragraphs" then
    self.app:remove_section_body_paragraphs_1_10_words()
  elseif id == "section-body-remove-11-25-word-paragraphs" then
    self.app:remove_section_body_paragraphs_11_25_words()
  elseif id == "section-body-remove-26-50-word-paragraphs" then
    self.app:remove_section_body_paragraphs_26_50_words()
  elseif id == "section-body-remove-51-100-word-paragraphs" then
    self.app:remove_section_body_paragraphs_51_100_words()
  elseif id == "section-body-remove-101-plus-word-paragraphs" then
    self.app:remove_section_body_paragraphs_101_plus_words()
  elseif id == "section-body-insert-1-10-word-paragraphs" then
    self.app:insert_section_body_paragraphs_1_10_words()
  elseif id == "section-body-insert-11-25-word-paragraphs" then
    self.app:insert_section_body_paragraphs_11_25_words()
  elseif id == "section-body-insert-26-50-word-paragraphs" then
    self.app:insert_section_body_paragraphs_26_50_words()
  elseif id == "section-body-insert-51-100-word-paragraphs" then
    self.app:insert_section_body_paragraphs_51_100_words()
  elseif id == "section-body-insert-101-plus-word-paragraphs" then
    self.app:insert_section_body_paragraphs_101_plus_words()
  elseif id == "section-body-keep-one-sentence-paragraphs" then
    self.app:keep_section_body_one_sentence_paragraphs()
  elseif id == "section-body-keep-two-sentence-paragraphs" then
    self.app:keep_section_body_two_sentence_paragraphs()
  elseif id == "section-body-keep-three-to-five-sentence-paragraphs" then
    self.app:keep_section_body_three_to_five_sentence_paragraphs()
  elseif id == "section-body-keep-six-to-ten-sentence-paragraphs" then
    self.app:keep_section_body_six_to_ten_sentence_paragraphs()
  elseif id == "section-body-keep-eleven-plus-sentence-paragraphs" then
    self.app:keep_section_body_eleven_plus_sentence_paragraphs()
  elseif id == "section-body-remove-one-sentence-paragraphs" then
    self.app:remove_section_body_one_sentence_paragraphs()
  elseif id == "section-body-remove-two-sentence-paragraphs" then
    self.app:remove_section_body_two_sentence_paragraphs()
  elseif id == "section-body-remove-three-to-five-sentence-paragraphs" then
    self.app:remove_section_body_three_to_five_sentence_paragraphs()
  elseif id == "section-body-remove-six-to-ten-sentence-paragraphs" then
    self.app:remove_section_body_six_to_ten_sentence_paragraphs()
  elseif id == "section-body-remove-eleven-plus-sentence-paragraphs" then
    self.app:remove_section_body_eleven_plus_sentence_paragraphs()
  elseif id == "section-body-one-sentence-paragraph-percentage" then
    self.app:insert_section_body_one_sentence_paragraph_percentage()
  elseif id == "section-body-two-sentence-paragraph-percentage" then
    self.app:insert_section_body_two_sentence_paragraph_percentage()
  elseif id == "section-body-three-to-five-sentence-paragraph-percentage" then
    self.app:insert_section_body_three_to_five_sentence_paragraph_percentage()
  elseif id == "section-body-six-to-ten-sentence-paragraph-percentage" then
    self.app:insert_section_body_six_to_ten_sentence_paragraph_percentage()
  elseif id == "section-body-eleven-plus-sentence-paragraph-percentage" then
    self.app:insert_section_body_eleven_plus_sentence_paragraph_percentage()
  elseif id == "section-body-one-sentence-paragraph-count" then
    self.app:insert_section_body_one_sentence_paragraph_count()
  elseif id == "section-body-two-sentence-paragraph-count" then
    self.app:insert_section_body_two_sentence_paragraph_count()
  elseif id == "section-body-three-to-five-sentence-paragraph-count" then
    self.app:insert_section_body_three_to_five_sentence_paragraph_count()
  elseif id == "section-body-six-to-ten-sentence-paragraph-count" then
    self.app:insert_section_body_six_to_ten_sentence_paragraph_count()
  elseif id == "section-body-eleven-plus-sentence-paragraph-count" then
    self.app:insert_section_body_eleven_plus_sentence_paragraph_count()
  elseif id == "section-body-insert-one-sentence-paragraphs" then
    self.app:insert_section_body_one_sentence_paragraphs()
  elseif id == "section-body-insert-two-sentence-paragraphs" then
    self.app:insert_section_body_two_sentence_paragraphs()
  elseif id == "section-body-insert-three-to-five-sentence-paragraphs" then
    self.app:insert_section_body_three_to_five_sentence_paragraphs()
  elseif id == "section-body-insert-six-to-ten-sentence-paragraphs" then
    self.app:insert_section_body_six_to_ten_sentence_paragraphs()
  elseif id == "section-body-insert-eleven-plus-sentence-paragraphs" then
    self.app:insert_section_body_eleven_plus_sentence_paragraphs()
  elseif id == "section-body-keep-up-to-80-char-paragraphs" then
    self.app:keep_section_body_up_to_80_char_paragraphs()
  elseif id == "section-body-keep-81-200-char-paragraphs" then
    self.app:keep_section_body_81_200_char_paragraphs()
  elseif id == "section-body-keep-201-500-char-paragraphs" then
    self.app:keep_section_body_201_500_char_paragraphs()
  elseif id == "section-body-keep-501-1000-char-paragraphs" then
    self.app:keep_section_body_501_1000_char_paragraphs()
  elseif id == "section-body-keep-over-1000-char-paragraphs" then
    self.app:keep_section_body_over_1000_char_paragraphs()
  elseif id == "section-body-remove-up-to-80-char-paragraphs" then
    self.app:remove_section_body_up_to_80_char_paragraphs()
  elseif id == "section-body-remove-81-200-char-paragraphs" then
    self.app:remove_section_body_81_200_char_paragraphs()
  elseif id == "section-body-remove-201-500-char-paragraphs" then
    self.app:remove_section_body_201_500_char_paragraphs()
  elseif id == "section-body-remove-501-1000-char-paragraphs" then
    self.app:remove_section_body_501_1000_char_paragraphs()
  elseif id == "section-body-remove-over-1000-char-paragraphs" then
    self.app:remove_section_body_over_1000_char_paragraphs()
  elseif id == "section-body-up-to-80-char-paragraph-percentage" then
    self.app:insert_section_body_up_to_80_char_paragraph_percentage()
  elseif id == "section-body-81-200-char-paragraph-percentage" then
    self.app:insert_section_body_81_200_char_paragraph_percentage()
  elseif id == "section-body-201-500-char-paragraph-percentage" then
    self.app:insert_section_body_201_500_char_paragraph_percentage()
  elseif id == "section-body-501-1000-char-paragraph-percentage" then
    self.app:insert_section_body_501_1000_char_paragraph_percentage()
  elseif id == "section-body-over-1000-char-paragraph-percentage" then
    self.app:insert_section_body_over_1000_char_paragraph_percentage()
  elseif id == "section-body-up-to-80-char-paragraph-count" then
    self.app:insert_section_body_up_to_80_char_paragraph_count()
  elseif id == "section-body-81-200-char-paragraph-count" then
    self.app:insert_section_body_81_200_char_paragraph_count()
  elseif id == "section-body-201-500-char-paragraph-count" then
    self.app:insert_section_body_201_500_char_paragraph_count()
  elseif id == "section-body-501-1000-char-paragraph-count" then
    self.app:insert_section_body_501_1000_char_paragraph_count()
  elseif id == "section-body-over-1000-char-paragraph-count" then
    self.app:insert_section_body_over_1000_char_paragraph_count()
  elseif id == "section-body-insert-up-to-80-char-paragraphs" then
    self.app:insert_section_body_up_to_80_char_paragraphs()
  elseif id == "section-body-insert-81-200-char-paragraphs" then
    self.app:insert_section_body_81_200_char_paragraphs()
  elseif id == "section-body-insert-201-500-char-paragraphs" then
    self.app:insert_section_body_201_500_char_paragraphs()
  elseif id == "section-body-insert-501-1000-char-paragraphs" then
    self.app:insert_section_body_501_1000_char_paragraphs()
  elseif id == "section-body-insert-over-1000-char-paragraphs" then
    self.app:insert_section_body_over_1000_char_paragraphs()
  elseif id == "section-body-copy-up-to-80-char-paragraphs" then
    self.app:copy_section_body_up_to_80_char_paragraphs()
  elseif id == "section-body-copy-81-200-char-paragraphs" then
    self.app:copy_section_body_81_200_char_paragraphs()
  elseif id == "section-body-copy-201-500-char-paragraphs" then
    self.app:copy_section_body_201_500_char_paragraphs()
  elseif id == "section-body-copy-501-1000-char-paragraphs" then
    self.app:copy_section_body_501_1000_char_paragraphs()
  elseif id == "section-body-copy-over-1000-char-paragraphs" then
    self.app:copy_section_body_over_1000_char_paragraphs()
  elseif id == "section-body-copy-one-sentence-paragraphs" then
    self.app:copy_section_body_one_sentence_paragraphs()
  elseif id == "section-body-copy-two-sentence-paragraphs" then
    self.app:copy_section_body_two_sentence_paragraphs()
  elseif id == "section-body-copy-three-to-five-sentence-paragraphs" then
    self.app:copy_section_body_three_to_five_sentence_paragraphs()
  elseif id == "section-body-copy-six-to-ten-sentence-paragraphs" then
    self.app:copy_section_body_six_to_ten_sentence_paragraphs()
  elseif id == "section-body-copy-eleven-plus-sentence-paragraphs" then
    self.app:copy_section_body_eleven_plus_sentence_paragraphs()
  elseif id == "section-body-copy-1-10-word-paragraphs" then
    self.app:copy_section_body_paragraphs_1_10_words()
  elseif id == "section-body-copy-11-25-word-paragraphs" then
    self.app:copy_section_body_paragraphs_11_25_words()
  elseif id == "section-body-copy-26-50-word-paragraphs" then
    self.app:copy_section_body_paragraphs_26_50_words()
  elseif id == "section-body-copy-51-100-word-paragraphs" then
    self.app:copy_section_body_paragraphs_51_100_words()
  elseif id == "section-body-copy-101-plus-word-paragraphs" then
    self.app:copy_section_body_paragraphs_101_plus_words()
  elseif id == "section-body-copy-one-line-paragraphs" then
    self.app:copy_section_body_one_line_paragraphs()
  elseif id == "section-body-copy-two-line-paragraphs" then
    self.app:copy_section_body_two_line_paragraphs()
  elseif id == "section-body-copy-three-to-five-line-paragraphs" then
    self.app:copy_section_body_three_to_five_line_paragraphs()
  elseif id == "section-body-copy-six-to-ten-line-paragraphs" then
    self.app:copy_section_body_six_to_ten_line_paragraphs()
  elseif id == "section-body-copy-eleven-plus-line-paragraphs" then
    self.app:copy_section_body_eleven_plus_line_paragraphs()
  elseif id == "section-body-one-line-paragraph-percentage" then
    self.app:insert_section_body_one_line_paragraph_percentage()
  elseif id == "section-body-two-line-paragraph-percentage" then
    self.app:insert_section_body_two_line_paragraph_percentage()
  elseif id == "section-body-three-to-five-line-paragraph-percentage" then
    self.app:insert_section_body_three_to_five_line_paragraph_percentage()
  elseif id == "section-body-six-to-ten-line-paragraph-percentage" then
    self.app:insert_section_body_six_to_ten_line_paragraph_percentage()
  elseif id == "section-body-eleven-plus-line-paragraph-percentage" then
    self.app:insert_section_body_eleven_plus_line_paragraph_percentage()
  elseif id == "section-body-one-line-paragraph-count" then
    self.app:insert_section_body_one_line_paragraph_count()
  elseif id == "section-body-two-line-paragraph-count" then
    self.app:insert_section_body_two_line_paragraph_count()
  elseif id == "section-body-three-to-five-line-paragraph-count" then
    self.app:insert_section_body_three_to_five_line_paragraph_count()
  elseif id == "section-body-six-to-ten-line-paragraph-count" then
    self.app:insert_section_body_six_to_ten_line_paragraph_count()
  elseif id == "section-body-eleven-plus-line-paragraph-count" then
    self.app:insert_section_body_eleven_plus_line_paragraph_count()
  elseif id == "section-body-longest-sentence" then
    self.app:insert_section_body_longest_sentence()
  elseif id == "section-body-shortest-sentence" then
    self.app:insert_section_body_shortest_sentence()
  elseif id == "section-body-longest-sentence-text" then
    self.app:insert_section_body_longest_sentence_text()
  elseif id == "section-body-sentences-per-paragraph" then
    self.app:insert_section_body_sentences_per_paragraph()
  elseif id == "section-body-long-sentences" then
    self.app:insert_section_body_long_sentences()
  elseif id == "section-body-shortest-line" then
    self.app:insert_section_body_shortest_line()
  elseif id == "section-body-average-line" then
    self.app:insert_section_body_average_line()
  elseif id == "section-body-blank-lines" then
    self.app:insert_section_body_blank_lines()
  elseif id == "section-body-nonblank-lines" then
    self.app:insert_section_body_nonblank_lines()
  elseif id == "section-body-longest-line-text" then
    self.app:insert_section_body_longest_line_text()
  elseif id == "section-body-second-word" then
    self.app:insert_section_body_second_common_word()
  elseif id == "section-body-least-word" then
    self.app:insert_section_body_least_common_word()
  elseif id == "section-body-hapax" then
    self.app:insert_section_body_hapax_count()
  elseif id == "section-body-longest-word-length" then
    self.app:insert_section_body_longest_word_length()
  elseif id == "section-body-shortest-word-length" then
    self.app:insert_section_body_shortest_word_length()
  elseif id == "section-body-vocab-frequency" then
    self.app:copy_section_body_vocabulary_frequency()
  elseif id == "section-body-vocab-top" then
    self.app:copy_section_body_vocabulary_top()
  elseif id == "section-body-vocab-alphabetical" then
    self.app:copy_section_body_vocabulary_alphabetical()
  elseif id == "section-body-vocab-hapax" then
    self.app:copy_section_body_vocabulary_hapax()
  elseif id == "section-body-vocab-json" then
    self.app:copy_section_body_vocabulary_json()
  elseif id == "section-body-unique-words" then
    self.app:insert_section_body_unique_words()
  elseif id == "section-body-longest-line" then
    self.app:insert_section_body_longest_line()
  elseif id == "section-body-average-word-length" then
    self.app:insert_section_body_average_word_length()
  elseif id == "section-body-sentences" then
    self.app:insert_section_body_sentences()
  elseif id == "section-body-reading-time" then
    self.app:insert_section_body_reading_time()
  elseif id == "section-body-markdown-links" then
    self.app:insert_section_body_markdown_links()
  elseif id == "section-body-wiki-links" then
    self.app:insert_section_body_wiki_links()
  elseif id == "section-body-tags" then self.app:insert_section_body_tags()
  elseif id == "section-body-code-fences" then
    self.app:insert_section_body_code_fences()
  elseif id == "section-body-table-rows" then
    self.app:insert_section_body_table_rows()
  elseif id == "section-body-characters" then
    self.app:insert_section_body_characters()
  elseif id == "section-body-words" then self.app:insert_section_body_words()
  elseif id == "section-body-lines" then self.app:insert_section_body_lines()
  elseif id == "section-body-paragraphs" then
    self.app:insert_section_body_paragraphs()
  elseif id == "section-body-headings" then
    self.app:insert_section_body_headings()
  elseif id == "section-body-strip-links" then
    self.app:strip_section_body_links()
  elseif id == "section-body-strip-wiki" then
    self.app:strip_section_body_wiki_links()
  elseif id == "section-body-strip-tags" then
    self.app:strip_section_body_tags()
  elseif id == "section-body-strip-emphasis" then
    self.app:strip_section_body_emphasis()
  elseif id == "section-body-strip-code" then
    self.app:strip_section_body_code()
  elseif id == "section-body-note" then self.app:section_body_note()
  elseif id == "section-body-tip" then self.app:section_body_tip()
  elseif id == "section-body-important" then self.app:section_body_important()
  elseif id == "section-body-warning" then self.app:section_body_warning()
  elseif id == "section-body-caution" then self.app:section_body_caution()
  elseif id == "section-body-quote" then self.app:section_body_quote()
  elseif id == "section-body-bullets" then self.app:section_body_bullets()
  elseif id == "section-body-ordered" then self.app:section_body_ordered()
  elseif id == "section-body-tasks" then self.app:section_body_tasks()
  elseif id == "section-body-plain" then self.app:section_body_plain()
  elseif id == "section-body-bold" then self.app:section_body_bold()
  elseif id == "section-body-italic" then self.app:section_body_italic()
  elseif id == "section-body-code" then self.app:section_body_code()
  elseif id == "section-body-strike" then self.app:section_body_strike()
  elseif id == "section-body-highlight" then self.app:section_body_highlight()
  elseif id == "section-body-upper" then self.app:section_body_upper()
  elseif id == "section-body-lower" then self.app:section_body_lower()
  elseif id == "section-body-title" then self.app:section_body_title()
  elseif id == "section-body-sentence" then self.app:section_body_sentence()
  elseif id == "section-body-toggle" then self.app:section_body_toggle()
  elseif id == "section-sort-alpha" then self.app:arrange_section_alpha()
  elseif id == "section-sort-reverse" then self.app:arrange_section_reverse()
  elseif id == "section-sort-length" then self.app:arrange_section_length()
  elseif id == "section-sort-words" then self.app:arrange_section_words()
  elseif id == "section-sort-alpha-desc" then
    self.app:arrange_section_alpha_desc()
  elseif id == "section-sort-length-desc" then
    self.app:arrange_section_length_desc()
  elseif id == "section-sort-words-desc" then
    self.app:arrange_section_words_desc()
  elseif id == "section-sort-lines" then
    self.app:arrange_section_lines()
  elseif id == "section-sort-lines-desc" then
    self.app:arrange_section_lines_desc()
  elseif id == "section-dedupe" then self.app:arrange_section_dedupe()
  elseif id == "section-strip-links" then self.app:strip_section_links()
  elseif id == "section-strip-wiki" then self.app:strip_section_wiki_links()
  elseif id == "section-strip-tags" then self.app:strip_section_tags()
  elseif id == "section-strip-emphasis" then self.app:strip_section_emphasis()
  elseif id == "section-strip-code" then self.app:strip_section_code()
  elseif id == "section-copy-markdown-links" then
    self.app:copy_section_markdown_links()
  elseif id == "section-copy-wiki-links" then
    self.app:copy_section_wiki_links()
  elseif id == "section-copy-tags" then self.app:copy_section_tags()
  elseif id == "section-copy-fences" then self.app:copy_section_code_fences()
  elseif id == "section-copy-tables" then self.app:copy_section_tables()
  elseif id == "section-markdown-links" then
    self.app:insert_section_markdown_links()
  elseif id == "section-wiki-links" then self.app:insert_section_wiki_links()
  elseif id == "section-tags" then self.app:insert_section_tags()
  elseif id == "section-code-fences" then self.app:insert_section_code_fences()
  elseif id == "section-table-rows" then self.app:insert_section_table_rows()
  elseif id == "section-characters" then self.app:insert_section_characters()
  elseif id == "section-words" then self.app:insert_section_words()
  elseif id == "section-lines" then self.app:insert_section_lines()
  elseif id == "section-paragraphs" then self.app:insert_section_paragraphs()
  elseif id == "section-longest-paragraph" then
    self.app:insert_section_longest_paragraph()
  elseif id == "section-shortest-paragraph" then
    self.app:insert_section_shortest_paragraph()
  elseif id == "section-average-paragraph" then
    self.app:insert_section_average_paragraph()
  elseif id == "section-longest-paragraph-text" then
    self.app:insert_section_longest_paragraph_text()
  elseif id == "section-paragraphs-per-heading" then
    self.app:insert_section_paragraphs_per_heading()
  elseif id == "section-headings" then self.app:insert_section_headings()
  elseif id == "section-unique-words" then
    self.app:insert_section_unique_words()
  elseif id == "section-longest-line" then
    self.app:insert_section_longest_line()
  elseif id == "section-shortest-line" then
    self.app:insert_section_shortest_line()
  elseif id == "section-average-line" then
    self.app:insert_section_average_line()
  elseif id == "section-blank-lines" then
    self.app:insert_section_blank_lines()
  elseif id == "section-nonblank-lines" then
    self.app:insert_section_nonblank_lines()
  elseif id == "section-longest-line-text" then
    self.app:insert_section_longest_line_text()
  elseif id == "section-average-word-length" then
    self.app:insert_section_average_word_length()
  elseif id == "section-sentences" then self.app:insert_section_sentences()
  elseif id == "section-longest-sentence" then
    self.app:insert_section_longest_sentence()
  elseif id == "section-shortest-sentence" then
    self.app:insert_section_shortest_sentence()
  elseif id == "section-longest-sentence-text" then
    self.app:insert_section_longest_sentence_text()
  elseif id == "section-sentences-per-paragraph" then
    self.app:insert_section_sentences_per_paragraph()
  elseif id == "section-long-sentences" then
    self.app:insert_section_long_sentences()
  elseif id == "section-reading-time" then
    self.app:insert_section_reading_time()
  elseif id == "section-longest-word" then
    self.app:insert_section_longest_word()
  elseif id == "section-shortest-word" then
    self.app:insert_section_shortest_word()
  elseif id == "section-average-sentence" then
    self.app:insert_section_average_sentence_length()
  elseif id == "section-type-token" then
    self.app:insert_section_type_token_ratio()
  elseif id == "section-common-word" then
    self.app:insert_section_common_word()
  elseif id == "section-second-word" then
    self.app:insert_section_second_common_word()
  elseif id == "section-least-word" then
    self.app:insert_section_least_common_word()
  elseif id == "section-hapax" then self.app:insert_section_hapax_count()
  elseif id == "section-longest-word-length" then
    self.app:insert_section_longest_word_length()
  elseif id == "section-shortest-word-length" then
    self.app:insert_section_shortest_word_length()
  elseif id == "section-copy" then self.app:copy_section()
  elseif id == "section-copy-json" then self.app:copy_section_json()
  elseif id == "section-vocab-frequency" then
    self.app:copy_section_vocabulary_frequency()
  elseif id == "section-vocab-top" then self.app:copy_section_vocabulary_top()
  elseif id == "section-vocab-alphabetical" then
    self.app:copy_section_vocabulary_alphabetical()
  elseif id == "section-vocab-hapax" then self.app:copy_section_vocabulary_hapax()
  elseif id == "section-vocab-json" then self.app:copy_section_vocabulary_json()
  elseif id == "section-copy-code" then self.app:copy_section_code()
  elseif id == "section-copy-numbered" then self.app:copy_section_numbered()
  elseif id == "section-copy-html-pre" then self.app:copy_section_html_pre()
  elseif id == "section-copy-fence" then self.app:copy_section_fence()
  elseif id == "section-duplicate" then self.app:duplicate_section()
  elseif id == "section-delete" then self.app:delete_section()
  elseif id == "paragraph-quote" then self.app:paragraph_to_quote()
  elseif id == "paragraph-bullets" then self.app:paragraph_to_bullets()
  elseif id == "paragraph-ordered" then self.app:paragraph_to_ordered()
  elseif id == "paragraph-tasks" then self.app:paragraph_to_tasks()
  elseif id == "paragraph-plain" then self.app:paragraph_to_plain()
  elseif id == "paragraph-upper" then self.app:paragraph_upper()
  elseif id == "paragraph-lower" then self.app:paragraph_lower()
  elseif id == "paragraph-title" then self.app:paragraph_title()
  elseif id == "paragraph-sentence" then self.app:paragraph_sentence()
  elseif id == "paragraph-toggle" then self.app:paragraph_toggle()
  elseif id == "paragraph-join-lines" then self.app:join_paragraph_lines()
  elseif id == "paragraph-normalize-spaces" then
    self.app:normalize_paragraph_spaces()
  elseif id == "paragraph-split-sentences" then
    self.app:split_paragraph_sentences()
  elseif id == "paragraph-wrap-72" then self.app:wrap_paragraph_72()
  elseif id == "paragraph-wrap-80" then self.app:wrap_paragraph_80()
  elseif id == "paragraph-bold" then self.app:paragraph_bold()
  elseif id == "paragraph-italic" then self.app:paragraph_italic()
  elseif id == "paragraph-code" then self.app:paragraph_code()
  elseif id == "paragraph-strike" then self.app:paragraph_strike()
  elseif id == "paragraph-highlight" then self.app:paragraph_highlight()
  elseif id == "paragraph-count" then self.app:insert_paragraph_count()
  elseif id == "paragraph-words" then self.app:insert_paragraph_word_count()
  elseif id == "paragraph-average" then self.app:insert_paragraph_average()
  elseif id == "longest-paragraph-words" then
    self.app:insert_longest_paragraph_words()
  elseif id == "longest-paragraph-text" then
    self.app:insert_longest_paragraph_text()
  elseif id == "copy-paragraph" then self.app:copy_paragraph_plain()
  elseif id == "cut-paragraph" then self.app:cut_current_paragraph()
  elseif id == "copy-paragraph-quote" then self.app:copy_paragraph_quote()
  elseif id == "copy-paragraph-comment" then self.app:copy_paragraph_comment()
  elseif id == "copy-paragraph-bullets" then self.app:copy_paragraph_bullets()
  elseif id == "copy-paragraph-json" then self.app:copy_paragraph_json()
  elseif id == "copy-paragraph-code" then self.app:copy_paragraph_code()
  elseif id == "copy-paragraph-numbered" then self.app:copy_paragraph_numbered()
  elseif id == "copy-paragraph-html-pre" then self.app:copy_paragraph_html_pre()
  elseif id == "copy-paragraph-fence" then self.app:copy_paragraph_fence()
  elseif id == "cursor-word-start" then self.app:cursor_word_start()
  elseif id == "cursor-word-end" then self.app:cursor_word_end()
  elseif id == "cursor-next-sentence" then self.app:cursor_next_sentence()
  elseif id == "cursor-prev-sentence" then self.app:cursor_previous_sentence()
  elseif id == "next-inline-link" then self.app:next_inline_link()
  elseif id == "prev-inline-link" then self.app:previous_inline_link()
  elseif id == "next-wiki-link" then self.app:next_wiki_link()
  elseif id == "prev-wiki-link" then self.app:previous_wiki_link()
  elseif id == "next-any-link" then self.app:next_any_link()
  elseif id == "prev-any-link" then self.app:previous_any_link()
  elseif id == "prev-heading" then self.app:goto_heading(-1)
  elseif id == "next-h1" then self.app:next_h1()
  elseif id == "prev-h1" then self.app:previous_h1()
  elseif id == "next-h2" then self.app:next_h2()
  elseif id == "prev-h2" then self.app:previous_h2()
  elseif id == "next-h3" then self.app:next_h3()
  elseif id == "prev-h3" then self.app:previous_h3()
  elseif id == "next-h4" then self.app:next_h4()
  elseif id == "prev-h4" then self.app:previous_h4()
  elseif id == "next-h5" then self.app:next_h5()
  elseif id == "prev-h5" then self.app:previous_h5()
  elseif id == "next-heading" then self.app:goto_heading(1)
  elseif id == "collapse-headings" then self.app:set_headings_collapsed(true)
  elseif id == "expand-headings" then self.app:set_headings_collapsed(false)
  elseif id == "duplicate-cell" then self.app:duplicate_cell()
  elseif id == "comment-line" then self.app:toggle_line_comment()
  elseif id == "word-upper" then
    self.app:transform_current_word("upper", "uppercase")
  elseif id == "word-lower" then
    self.app:transform_current_word("lower", "lowercase")
  elseif id == "word-title" then
    self.app:transform_current_word("title", "title case")
  elseif id == "word-bold" then self.app:word_to_bold()
  elseif id == "word-italic" then self.app:word_to_italic()
  elseif id == "word-code" then self.app:word_to_code()
  elseif id == "word-strike" then self.app:word_to_strike()
  elseif id == "word-highlight" then self.app:word_to_highlight()
  elseif id == "word-duplicate" then self.app:duplicate_current_word()
  elseif id == "word-delete" then self.app:delete_current_word()
  elseif id == "word-reverse" then self.app:reverse_current_word()
  elseif id == "word-move-left" then self.app:move_current_word(-1)
  elseif id == "word-move-right" then self.app:move_current_word(1)
  elseif id == "word-snake" then self.app:word_to_snake()
  elseif id == "word-kebab" then self.app:word_to_kebab()
  elseif id == "word-camel" then self.app:word_to_camel()
  elseif id == "word-pascal" then self.app:word_to_pascal()
  elseif id == "word-constant" then self.app:word_to_constant()
  elseif id == "word-double-quote" then self.app:word_double_quote()
  elseif id == "word-single-quote" then self.app:word_single_quote()
  elseif id == "word-parentheses" then self.app:word_parentheses()
  elseif id == "word-brackets" then self.app:word_brackets()
  elseif id == "word-braces" then self.app:word_braces()
  elseif id == "next-word-occurrence" then self.app:next_word_occurrence()
  elseif id == "prev-word-occurrence" then self.app:previous_word_occurrence()
  elseif id == "word-occurrence-count" then
    self.app:insert_word_occurrence_count()
  elseif id == "unique-word-count" then self.app:insert_unique_word_count()
  elseif id == "most-frequent-word" then self.app:insert_most_frequent_word()
  elseif id == "copy-word" then self.app:copy_word_plain()
  elseif id == "cut-word" then self.app:cut_current_word()
  elseif id == "copy-word-json" then self.app:copy_word_json()
  elseif id == "copy-word-code" then self.app:copy_word_code()
  elseif id == "copy-word-quote" then self.app:copy_word_quote()
  elseif id == "word-length" then self.app:insert_word_length()
  elseif id == "word-letters" then self.app:insert_word_letter_count()
  elseif id == "word-digits" then self.app:insert_word_digit_count()
  elseif id == "word-uppers" then self.app:insert_word_upper_count()
  elseif id == "word-lowers" then self.app:insert_word_lower_count()
  elseif id == "cell-upper" then
    self.app:transform_cell_case("upper", "uppercase")
  elseif id == "cell-lower" then
    self.app:transform_cell_case("lower", "lowercase")
  elseif id == "cell-title" then
    self.app:transform_cell_case("title", "title case")
  elseif id == "cell-sentence" then
    self.app:transform_cell_case("sentence", "sentence case")
  elseif id == "cell-toggle" then
    self.app:transform_cell_case("toggle", "toggle case")
  elseif id == "trim-line" then self.app:trim_current_line()
  elseif id == "line-upper" then
    self.app:transform_current_line_case("upper", "uppercase")
  elseif id == "line-lower" then
    self.app:transform_current_line_case("lower", "lowercase")
  elseif id == "line-title" then
    self.app:transform_current_line_case("title", "title case")
  elseif id == "line-sentence" then
    self.app:transform_current_line_case("sentence", "sentence case")
  elseif id == "line-toggle" then self.app:toggle_current_line_case()
  elseif id == "line-reverse" then self.app:reverse_current_line()
  elseif id == "line-sort-words" then
    self.app:sort_current_line_words("alpha", "alphabetically")
  elseif id == "line-sort-words-length" then
    self.app:sort_current_line_words("length", "by length")
  elseif id == "line-dedupe-words" then self.app:dedupe_current_line_words()
  elseif id == "line-h1" then self.app:line_to_h1()
  elseif id == "line-h2" then self.app:line_to_h2()
  elseif id == "line-h3" then self.app:line_to_h3()
  elseif id == "line-quote" then self.app:line_to_quote()
  elseif id == "line-bullet" then self.app:line_to_bullet()
  elseif id == "line-h4" then self.app:line_to_h4()
  elseif id == "line-h5" then self.app:line_to_h5()
  elseif id == "line-h6" then self.app:line_to_h6()
  elseif id == "line-rule" then self.app:line_to_rule()
  elseif id == "line-plain" then self.app:line_to_plain()
  elseif id == "line-ordered" then self.app:line_to_ordered()
  elseif id == "line-code" then self.app:line_to_code()
  elseif id == "line-bold" then self.app:line_to_bold()
  elseif id == "line-italic" then self.app:line_to_italic()
  elseif id == "line-strike" then self.app:line_to_strike()
  elseif id == "trim-cell" then self.app:trim_trailing_whitespace()
  elseif id == "tabs-to-spaces" then self.app:tabs_to_spaces()
  elseif id == "sort-lines-asc" then self.app:sort_cell_lines(false)
  elseif id == "sort-lines-desc" then self.app:sort_cell_lines(true)
  elseif id == "sort-lines-nocase" then
    self.app:sort_cell_lines_by("nocase", "sorted lines case-insensitively")
  elseif id == "sort-lines-length-asc" then
    self.app:sort_cell_lines_by("length-asc", "sorted lines by length")
  elseif id == "sort-lines-length-desc" then
    self.app:sort_cell_lines_by("length-desc", "sorted lines by length descending")
  elseif id == "sort-lines-numeric-asc" then
    self.app:sort_cell_lines_by("numeric-asc", "sorted lines numerically")
  elseif id == "sort-lines-numeric-desc" then
    self.app:sort_cell_lines_by("numeric-desc", "sorted lines numerically descending")
  elseif id == "reverse-lines" then self.app:reverse_cell_lines()
  elseif id == "dedupe-lines" then self.app:dedupe_cell_lines()
  elseif id == "remove-blank-lines" then self.app:remove_blank_lines()
  elseif id == "indent-cell" then self.app:indent_cell(1)
  elseif id == "outdent-cell" then self.app:indent_cell(-1)
  elseif id == "dedent-cell" then self.app:dedent_cell()
  elseif id == "trim-leading-blanks" then self.app:trim_leading_blank_lines()
  elseif id == "trim-trailing-blanks" then self.app:trim_trailing_blank_lines()
  elseif id == "normalize-eol" then self.app:normalize_line_endings()
  elseif id == "typography-quotes" then
    self.app:normalize_typography("quotes", "smart quotes")
  elseif id == "typography-dashes" then
    self.app:normalize_typography("dashes", "dashes")
  elseif id == "typography-ellipsis" then
    self.app:normalize_typography("ellipsis", "ellipsis")
  elseif id == "typography-nbsp" then
    self.app:normalize_typography("nbsp", "non-breaking spaces")
  elseif id == "typography-zero-width" then
    self.app:normalize_typography("zero-width", "zero-width characters")
  elseif id == "strip-bom" then self.app:strip_utf8_bom()
  elseif id == "ensure-eof-newline" then self.app:ensure_final_newline()
  elseif id == "remove-eof-newline" then self.app:remove_final_newline()
  elseif id == "collapse-blanks" then self.app:collapse_blank_lines()
  elseif id == "bold" then
    self.app:toggle_markdown_format("**", "**", "bold")
  elseif id == "italic" then
    self.app:toggle_markdown_format("*", "*", "italic")
  elseif id == "inline-code" then
    self.app:toggle_markdown_format("`", "`", "inline code")
  elseif id == "highlight" then
    self.app:toggle_markdown_format("==", "==", "highlight")
  elseif id == "strikethrough" then
    self.app:toggle_markdown_format("~~", "~~", "strikethrough")
  elseif id == "blockquote" then
    self.app:toggle_markdown_block("quote")
  elseif id == "bullet-list" then
    self.app:toggle_markdown_block("bullet")
  elseif id == "ordered-list" then
    self.app:toggle_markdown_block("ordered")
  elseif id == "cycle-heading" then
    self.app:cycle_markdown_heading()
  elseif id == "insert-link" then
    self.rename_prompt = { kind = "link", value = "https://" }
  elseif id == "task-item" then self.app:toggle_task_item()
  elseif id == "line-to-open-task" then self.app:convert_line_to_open_task()
  elseif id == "line-to-done-task" then self.app:convert_line_to_done_task()
  elseif id == "line-clear-task" then self.app:remove_line_task()
  elseif id == "insert-open-task" then self.app:insert_open_task_below()
  elseif id == "insert-done-task" then self.app:insert_done_task_below()
  elseif id == "check-all-tasks" then self.app:check_all_tasks()
  elseif id == "uncheck-all-tasks" then self.app:uncheck_all_tasks()
  elseif id == "toggle-all-tasks" then self.app:toggle_all_tasks()
  elseif id == "tasks-to-bullets" then self.app:tasks_to_bullets()
  elseif id == "bullets-to-tasks" then self.app:bullets_to_tasks()
  elseif id == "horizontal-rule" then
    self.app:insert_markdown_block("rule")
  elseif id == "code-block" then
    self.rename_prompt = { kind = "code-language", value = "lua" }
  elseif id == "markdown-table" then
    self.app:insert_markdown_block("table")
  elseif id == "table-row-after" then self.app:insert_table_row()
  elseif id == "table-column-after" then self.app:insert_table_column()
  elseif id == "table-row-delete" then self.app:delete_table_row()
  elseif id == "table-column-delete" then self.app:delete_table_column()
  elseif id == "table-align" then self.app:align_table_column()
  elseif id == "table-row-up" then self.app:move_table_row(-1)
  elseif id == "table-row-down" then self.app:move_table_row(1)
  elseif id == "table-row-duplicate" then self.app:duplicate_table_row()
  elseif id == "table-sort-asc" then self.app:sort_table_rows(false)
  elseif id == "table-sort-desc" then self.app:sort_table_rows(true)
  elseif id == "table-sort-num-asc" then
    self.app:sort_table_rows_numeric(false)
  elseif id == "table-sort-num-desc" then
    self.app:sort_table_rows_numeric(true)
  elseif id == "table-reverse-rows" then self.app:reverse_table_rows()
  elseif id == "table-dedupe-rows" then self.app:dedupe_table_rows(false)
  elseif id == "table-dedupe-column" then self.app:dedupe_table_rows(true)
  elseif id == "table-column-left" then self.app:move_table_column(-1)
  elseif id == "table-column-right" then self.app:move_table_column(1)
  elseif id == "table-column-duplicate" then self.app:duplicate_table_column()
  elseif id == "table-delete" then self.app:delete_table()
  elseif id == "table-clear-body" then self.app:clear_table_body()
  elseif id == "table-copy-csv" then self.app:copy_table_csv()
  elseif id == "table-copy-tsv" then self.app:copy_table_tsv()
  elseif id == "table-sort-cols-asc" then self.app:sort_table_columns(false)
  elseif id == "table-sort-cols-desc" then self.app:sort_table_columns(true)
  elseif id == "table-normalize" then self.app:normalize_table()
  elseif id == "table-align-all-left" then self.app:align_table_all("left")
  elseif id == "table-align-all-center" then self.app:align_table_all("center")
  elseif id == "table-align-all-right" then self.app:align_table_all("right")
  elseif id == "table-align-all-default" then self.app:align_table_all("default")
  elseif id == "table-align-all-cycle" then self.app:align_table_all("cycle")
  elseif id == "table-trim-cells" then self.app:trim_table_cells()
  elseif id == "table-fill-headers" then self.app:fill_table_headers()
  elseif id == "table-title-headers" then self.app:title_table_headers()
  elseif id == "table-remove-empty-rows" then self.app:remove_empty_table_rows()
  elseif id == "table-remove-empty-columns" then
    self.app:remove_empty_table_columns()
  elseif id == "table-row-count" then self.app:insert_table_row_count()
  elseif id == "table-column-count" then self.app:insert_table_column_count()
  elseif id == "table-sum" then self.app:insert_table_sum()
  elseif id == "table-average" then self.app:insert_table_average()
  elseif id == "table-minmax" then self.app:insert_table_minmax()
  elseif id == "table-nonempty-count" then self.app:insert_table_nonempty_count()
  elseif id == "table-unique-count" then self.app:insert_table_unique_count()
  elseif id == "table-numeric-count" then self.app:insert_table_numeric_count()
  elseif id == "table-median" then self.app:insert_table_median()
  elseif id == "table-mode" then self.app:insert_table_mode()
  elseif id == "table-json-rows" then self.app:copy_table_json(false)
  elseif id == "table-json-objects" then self.app:copy_table_json(true)
  elseif id == "table-html" then self.app:copy_table_html()
  elseif id == "table-lua" then self.app:copy_table_lua()
  elseif id == "table-list" then self.app:copy_table_list()
  elseif id == "footnote" then self.app:insert_footnote()
  elseif id == "callout-note" then self.app:insert_callout("note")
  elseif id == "callout-tip" then self.app:insert_callout("tip")
  elseif id == "callout-important" then self.app:insert_callout("important")
  elseif id == "callout-warning" then self.app:insert_callout("warning")
  elseif id == "callout-caution" then self.app:insert_callout("caution")
  elseif id == "insert-date" then self.app:insert_date()
  elseif id == "insert-time" then self.app:insert_time()
  elseif id == "insert-timestamp" then self.app:insert_timestamp()
  elseif id == "insert-title-heading" then self.app:insert_title_heading()
  elseif id == "insert-title-link" then self.app:insert_title_link()
  elseif id == "insert-date-utc" then self.app:insert_date_utc()
  elseif id == "insert-time-utc" then self.app:insert_time_utc()
  elseif id == "insert-timestamp-utc" then self.app:insert_timestamp_utc()
  elseif id == "insert-filename" then self.app:insert_filename()
  elseif id == "insert-cell-number" then self.app:insert_cell_number()
  elseif id == "insert-notebook-path" then self.app:insert_notebook_path()
  elseif id == "insert-save-dir" then self.app:insert_save_directory()
  elseif id == "insert-exports-dir" then self.app:insert_exports_directory()
  elseif id == "insert-title-text" then self.app:insert_title_text()
  elseif id == "insert-cell-kind" then self.app:insert_cell_kind()
  elseif id == "insert-cell-count" then self.app:insert_cell_count()
  elseif id == "insert-code-count" then self.app:insert_code_cell_count()
  elseif id == "insert-markdown-count" then
    self.app:insert_markdown_cell_count()
  elseif id == "insert-line-count" then self.app:insert_source_line_count()
  elseif id == "insert-char-count" then self.app:insert_source_char_count()
  elseif id == "insert-output-count" then self.app:insert_output_cell_count()
  elseif id == "insert-error-count" then self.app:insert_error_cell_count()
  elseif id == "insert-scene-count" then self.app:insert_scene_cell_count()
  elseif id == "insert-widget-count" then self.app:insert_widget_count()
  elseif id == "insert-tag-count" then self.app:insert_tag_count()
  elseif id == "insert-cursor-line" then self.app:insert_cursor_line()
  elseif id == "insert-cursor-column" then self.app:insert_cursor_column()
  elseif id == "insert-line-text" then self.app:insert_current_line_text()
  elseif id == "insert-cell-words" then self.app:insert_cell_word_count()
  elseif id == "insert-cell-lines" then self.app:insert_cell_line_count()
  elseif id == "insert-first-line-word" then self.app:insert_first_line_word()
  elseif id == "insert-last-line-word" then self.app:insert_last_line_word()
  elseif id == "insert-line-words" then self.app:insert_line_word_count()
  elseif id == "insert-line-chars" then self.app:insert_line_char_count()
  elseif id == "insert-line-nonspace" then self.app:insert_line_nonspace_count()
  elseif id == "insert-toc" then self.app:insert_heading_toc()
  elseif id == "insert-outline" then self.app:insert_heading_outline()
  elseif id == "insert-heading-count" then self.app:insert_heading_count()
  elseif id == "insert-h1-count" then self.app:insert_h1_count()
  elseif id == "insert-h2-count" then self.app:insert_h2_count()
  elseif id == "insert-h3-count" then self.app:insert_h3_count()
  elseif id == "insert-h4-count" then self.app:insert_h4_count()
  elseif id == "insert-h5-count" then self.app:insert_h5_count()
  elseif id == "insert-h6-count" then self.app:insert_h6_count()
  elseif id == "insert-major-heading-count" then
    self.app:insert_major_heading_count()
  elseif id == "insert-deepest-heading" then
    self.app:insert_deepest_heading_level()
  elseif id == "insert-shallowest-heading" then
    self.app:insert_shallowest_heading_level()
  elseif id == "insert-common-heading" then
    self.app:insert_most_common_heading_level()
  elseif id == "insert-heading-trail" then self.app:insert_heading_trail()
  elseif id == "insert-current-heading" then self.app:insert_current_heading_text()
  elseif id == "insert-current-heading-level" then
    self.app:insert_current_heading_level()
  elseif id == "insert-parent-heading" then self.app:insert_parent_heading()
  elseif id == "insert-heading-anchor" then self.app:insert_heading_anchor()
  elseif id == "insert-heading-md-link" then
    self.app:insert_heading_markdown_link()
  elseif id == "insert-heading-wiki-link" then
    self.app:insert_heading_wiki_link()
  elseif id == "insert-heading-reference" then
    self.app:insert_heading_reference()
  elseif id == "copy-heading-anchor" then self.app:copy_heading_anchor()
  elseif id == "copy-heading-link" then self.app:copy_heading_markdown_link()
  elseif id == "copy-heading-wiki" then self.app:copy_heading_wiki_link()
  elseif id == "copy-heading-reference" then self.app:copy_heading_reference()
  elseif id == "copy-heading-trail" then self.app:copy_heading_trail()
  elseif id == "copy-heading-text" then self.app:copy_heading_text()
  elseif id == "copy-parent-heading" then self.app:copy_parent_heading()
  elseif id == "insert-first-heading" then self.app:insert_first_heading()
  elseif id == "insert-last-heading" then self.app:insert_last_heading()
  elseif id == "insert-wiki-list" then self.app:insert_wiki_link_list()
  elseif id == "insert-wiki-inline" then self.app:insert_wiki_link_inline()
  elseif id == "insert-wiki-count" then self.app:insert_wiki_link_count()
  elseif id == "insert-first-wiki" then self.app:insert_first_wiki_link()
  elseif id == "insert-last-wiki" then self.app:insert_last_wiki_link()
  elseif id == "insert-tag-list" then self.app:insert_tag_list()
  elseif id == "insert-tag-inline" then self.app:insert_tag_inline()
  elseif id == "insert-tag-frequency" then self.app:insert_tag_frequency()
  elseif id == "insert-first-tag" then self.app:insert_first_tag()
  elseif id == "insert-last-tag" then self.app:insert_last_tag()
  elseif id == "insert-task-total" then self.app:insert_task_total()
  elseif id == "insert-task-done" then self.app:insert_task_done()
  elseif id == "insert-task-open" then self.app:insert_task_open()
  elseif id == "insert-task-percent" then self.app:insert_task_percent()
  elseif id == "insert-task-summary" then self.app:insert_task_summary()
  elseif id == "list-indent" then self.app:indent_list_item(1)
  elseif id == "list-outdent" then self.app:indent_list_item(-1)
  elseif id == "list-to-ordered" then self.app:set_list_style("ordered")
  elseif id == "list-to-bullet" then self.app:set_list_style("bullet")
  elseif id == "list-renumber" then self.app:renumber_ordered_list()
  elseif id == "move-line-up" then self.app:shift_current_line(-1)
  elseif id == "move-line-down" then self.app:shift_current_line(1)
  elseif id == "duplicate-line" then self.app:duplicate_current_line()
  elseif id == "duplicate-line-above" then self.app:duplicate_line_above()
  elseif id == "delete-line" then self.app:delete_current_line()
  elseif id == "join-line-previous" then self.app:join_line_with_previous()
  elseif id == "blank-line-above" then self.app:insert_blank_line_above()
  elseif id == "blank-line-below" then self.app:insert_blank_line_below()
  elseif id == "indent-line" then self.app:indent_current_line(1)
  elseif id == "outdent-line" then self.app:indent_current_line(-1)
  elseif id == "delete-word-back" then
    self.app.status = self.app:notebook():delete_word(-1) and
      "deleted previous word" or "no previous word"
  elseif id == "delete-word-forward" then
    self.app.status = self.app:notebook():delete_word(1) and
      "deleted next word" or "no next word"
  elseif id == "join-line" then
    self.app.status = self.app:notebook():join_line() and "joined line" or
      "no line to join"
  elseif id == "cell-start" then self.app:notebook():cursor_cell_start()
  elseif id == "cell-end" then self.app:notebook():cursor_cell_end()
  elseif id == "save" then self.app:save()
  elseif id == "save-all" then self.app:save_all()
  elseif id == "save-as" then self.app:save_as()
  elseif id == "close" then self:request_close()
  elseif id == "close-others" then self.app:close_other_notebooks()
  elseif id == "move-tab-left" then self.app:move_tab(-1)
  elseif id == "move-tab-right" then self.app:move_tab(1)
  elseif id == "close-tabs-left" then self.app:close_tabs_side("left")
  elseif id == "close-tabs-right" then self.app:close_tabs_side("right")
  elseif id == "reopen-closed" then self.app:reopen_closed_notebook()
  elseif id == "open-dialog" then self.app:open_dialog()
  elseif id:match("^recent:(%d+)$") then
    local path = self.app.recent_paths[tonumber(id:match("%d+"))]
    if path then self.app:open_path(path) end
  elseif id:match("^tag:(.+)$") then
    self:open_find()
    self.find_query = "#" .. id:match("^tag:(.+)$")
    self:update_find()
  elseif id:match("^notebook:%d+$") then
    self.app:set_tab(tonumber(id:match("%d+")))
  elseif id == "load" then self.app:load()
  elseif id == "new" then self.app:new_notebook()
  elseif id == "tree" then
    self:open_tree()
  elseif id == "tree-sort" then self.app:cycle_tree_sort()
  elseif id == "tree-expand-all" then self.app:set_folders_expanded(true)
  elseif id == "tree-collapse-all" then self.app:set_folders_expanded(false)
  elseif id == "move-notebook" then
    local notebook = self.app:notebook()
    if notebook._path == nil then
      self.app.status = "notebook has no saved path"
    else
      self.rename_prompt = {
        kind = "move-notebook", old = notebook._path,
        value = notebook._path:match("^(.*)/") or "notebooks",
      }
    end
  elseif id == "duplicate-notebook" then self.app:duplicate_notebook()
  elseif id == "reveal-notebook" then self:open_tree()
  elseif id == "rename-title" then
    self.rename_prompt = {
      kind = "title", value = self.app:notebook():title(),
    }
  elseif id == "history" then self:open_history()
  elseif id == "stats" then self:open_stats()
  elseif id == "cell-below" then self.app:add_cell("code")
  elseif id == "cell-above" then self.app:add_cell_above("code")
  elseif id == "markdown-below" then self.app:add_cell("markdown")
  elseif id == "cell-delete" then self.app:delete_cell()
  elseif id == "cell-code" then self.app:set_cell_kind("code")
  elseif id == "cell-markdown" then self.app:set_cell_kind("markdown")
  elseif id == "theme" then
    local mode = Theme.toggle()
    Theme.save()
    self.app.status = mode .. " theme"
  elseif id == "screenshot" then
    self.app.screenshot_requested = true
  elseif id == "zen" then
    self.zen_mode = not self.zen_mode
    self.scroll = 0
    self.scroll_to_selected = true
  elseif id == "vim" then
    self.app.vim_mode = not self.app.vim_mode
    self.vim_normal = self.app.vim_mode
    self.vim_scope = self.app.vim_mode and "notebook" or "insert"
  elseif id == "undo" then self.app:notebook():undo()
  elseif id == "redo" then self.app:notebook():redo()
  elseif id == "extensions" then self.show_extensions = true
  elseif id == "outline" then self:open_outline()
  elseif id == "help" then self.show_help = true
  elseif id == "nvim" then self.app:open_nvim()
  elseif id == "nvim-default" then self.app:toggle_nvim_default()
  elseif id == "nvim-notebook" then self.app:open_nvim_notebook()
  elseif id == "transparency" then
    Theme.set_opacity(Theme.opacity >= 0.999 and 0.82 or 1)
    Theme.save()
    self.app.status = string.format("background opacity %.0f%%",
      Theme.opacity * 100)
  end
end

function UI:draw_palette(pass, width, height)
  self.palette_rects = {}
  if not self.show_palette then return end
  local commands = self:palette_commands()
  if #commands == 0 then self.palette_selected = 1 end
  self.palette_selected = math.max(1,
    math.min(#commands, self.palette_selected))
  local offset = palette_offset_for(self.palette_selected, #commands)
  self.palette_offset = offset
  local visible = math.min(#commands - offset, PALETTE_PAGE_ROWS)
  local panel_w = 460
  local panel_h = 100 + math.max(visible, 1) * 32
  local x, y = (width - panel_w) / 2, 100
  box(pass, x, y, panel_w, panel_h, { 0.035, 0.045, 0.07, 0.99 })
  text(pass, self.app.font, "Command palette  ·  type to filter", x + 18, y + 12,
    { 0.8, 0.86, 0.98, 1 }, 0.7)
  text(pass, self.app.font,
    string.format("%d-%d of %d", visible > 0 and offset + 1 or 0,
      offset + visible, #commands),
    x + panel_w - 18, y + 14, { 0.52, 0.62, 0.76, 1 }, 0.58, "right")
  box(pass, x + 12, y + 34, panel_w - 24, 26, { 0.08, 0.1, 0.15, 1 })
  text(pass, self.app.font, self.palette_query .. "|", x + 20, y + 39,
    { 0.9, 0.95, 1, 1 }, 0.72)
  if #commands == 0 then
    text(pass, self.app.font, "No matching command", x + 20, y + 78,
      { 0.6, 0.65, 0.75, 1 }, 0.7)
  end
  for local_index = 1, visible do
    local index = offset + local_index
    local command = commands[index]
    local row_y = y + 72 + (local_index - 1) * 32
    local selected = index == self.palette_selected
    box(pass, x + 10, row_y, panel_w - 20, 27,
      selected and { 0.16, 0.25, 0.4, 1 } or { 0.09, 0.12, 0.18, 1 })
    text(pass, self.app.font, command.label, x + 20, row_y + 6,
      { 0.8, 0.88, 1, 1 }, 0.7)
    self.palette_rects[#self.palette_rects + 1] = {
      x = x + 10, y = row_y, w = panel_w - 20, h = 27, id = command.id,
    }
  end
  text(pass, self.app.font,
    "Up/Down select · PgUp/PgDn page · Home/End ends · Enter runs",
    x + 18, y + panel_h - 18, { 0.5, 0.58, 0.72, 1 }, 0.58)
end

function UI:draw_nvim_inline(pass, width, height)
  if not self.app.show_nvim or not self.app.nvim_inline or
     not self.app.nvim_view then return end
  local rect = self.source_rects[self.app:notebook().active]
  if rect == nil then return end
  local x = rect.x - 4
  local y = rect.y - 4
  local w = rect.w + 8
  local h = math.max(46, rect.h + 10)
  self.nvim_rect = { x = x, y = y, w = w, h = h }
  local view = self.app.nvim_view
  local scale = self.app.ui_scale or 1
  view.origin_x, view.origin_y = x, y
  view.draw_cw, view.draw_ch = view.cell_width * scale,
    view.cell_height * scale
  -- The notebook renders the cell text itself. Neovim only supplies editing
  -- semantics, buffer contents, and the cursor position.
end

function UI:open_graph()
  self.show_graph = true
end

function UI:graph_entries()
  local notebook = self.app:notebook()
  local links = Format.wiki_links(notebook.cells)
  local backlinks = Format.backlinks(self.app.notebooks, notebook:title())
  return links, backlinks
end

function UI:draw_graph(pass, width, height)
  if not self.show_graph then return end
  local links, backlinks = self:graph_entries()
  local panel_w = math.min(620, width - 80)
  local row_h = 24
  local rows = #links + #backlinks + 2
  local panel_h = 56 + rows * row_h
  local x, y = (width - panel_w) / 2, math.max(70, (height - panel_h) / 2)
  self.graph_rects = {}
  box(pass, x, y, panel_w, panel_h, { 0.06, 0.07, 0.10, 0.98 })
  text(pass, self.app.font, "Link graph — " .. self.app:notebook():title(),
    x + 16, y + 14, { 0.9, 0.94, 1, 1 }, 0.82)
  local row = 0
  local function entry(label, title)
    row = row + 1
    local ry = y + 44 + (row - 1) * row_h
    box(pass, x + 10, ry, panel_w - 20, row_h - 2, { 0.11, 0.13, 0.18, 1 })
    text(pass, self.app.font, label, x + 18, ry + 4,
      { 0.78, 0.86, 1, 1 }, 0.7)
    if title then
      self.graph_rects[#self.graph_rects + 1] = {
        x = x + 10, y = ry, w = panel_w - 20, h = row_h - 2, title = title,
      }
    end
  end
  entry("Outgoing links (" .. #links .. ")", nil)
  for _, title in ipairs(links) do entry("  → " .. title, title) end
  entry("Backlinks (" .. #backlinks .. ")", nil)
  for _, title in ipairs(backlinks) do entry("  ← " .. title, title) end
  text(pass, self.app.font, "Click a notebook to open  ·  Esc closes",
    x + 16, y + panel_h - 18, { 0.5, 0.58, 0.72, 1 }, 0.62)
end

function UI:draw_nvim_delete_prompt(pass, width, height)
  local prompt = self.app.nvim_delete_prompt
  if prompt == nil then return end
  local previews = prompt.previews
  if previews == nil then
    previews = {}
    for _, index in ipairs(prompt.missing or {}) do
      previews[#previews + 1] = { index = index, preview = "" }
    end
  end
  local shown = math.min(#previews, 4)
  local more = #previews > shown
  local list_rows = math.max(shown, 1) + (more and 1 or 0)
  local panel_w = math.min(660, width - 60)
  local panel_h = 78 + list_rows * 22 + 62
  local x = (width - panel_w) / 2
  local y = math.max(40, (height - panel_h) / 2)
  box(pass, x + 5, y + 5, panel_w, panel_h, { 0, 0, 0, 0.4 })
  box(pass, x, y, panel_w, panel_h, { 0.05, 0.06, 0.09, 0.99 })
  box(pass, x, y, panel_w, 3, { 1, 0.72, 0.3, 1 })
  text(pass, self.app.font, "Delete cells omitted from the Neovim buffer?",
    x + 20, y + 16, { 0.98, 0.94, 0.86, 1 }, 0.82)
  text(pass, self.app.font, string.format(
    "No marker was found for %d cell(s). The save is paused.",
    #previews), x + 20, y + 44, { 0.86, 0.89, 0.96, 1 }, 0.68)
  local list_y = y + 70
  for index = 1, shown do
    local item = previews[index]
    local preview = item.preview or ""
    if preview == "" then preview = "(empty cell)" end
    text(pass, self.app.font, "#" .. tostring(item.index) .. "  " .. preview,
      x + 24, list_y + (index - 1) * 22,
      index % 2 == 0 and { 0.72, 0.8, 0.94, 1 } or
      { 0.82, 0.88, 1, 1 }, 0.62)
  end
  if more then
    text(pass, self.app.font,
      "… and " .. tostring(#previews - shown) .. " more cell(s)",
      x + 24, list_y + shown * 22, { 0.55, 0.62, 0.76, 1 }, 0.6)
  end
  local explain_y = list_y + list_rows * 22 + 8
  text(pass, self.app.font,
    "Confirming deletes these cells and keeps the other marker edits",
    x + 20, explain_y, { 0.65, 0.7, 0.8, 1 }, 0.62)
  text(pass, self.app.font,
    "as one undoable change. The buffer stays open until you confirm.",
    x + 20, explain_y + 18, { 0.65, 0.7, 0.8, 1 }, 0.62)
  text(pass, self.app.font,
    "Enter / y  delete cells     ·     Esc / n  keep buffer",
    x + 20, y + panel_h - 28, { 0.55, 0.8, 1, 1 }, 0.68)
end

function UI:update_tags()
  local all = Format.tag_index(self.app.notebooks)
  self.tag_entries = Format.filter_tag_entries(all, self.tag_query)
  if #self.tag_entries == 0 then
    self.tag_selected = 1
  else
    self.tag_selected = math.max(1,
      math.min(self.tag_selected, #self.tag_entries))
  end
  return self.tag_entries
end

function UI:open_tags()
  self.show_tags = true
  self.tag_query = ""
  self.tag_selected = 1
  self.tag_offset = 0
  self:update_tags()
end

function UI:jump_to_selected_tag()
  local entry = self.tag_entries[self.tag_selected]
  if entry == nil then return false end
  self:open_tag(entry.tag)
  return true
end

function UI:paste_clipboard()
  local notebook = self.app:notebook()
  local cell = notebook and notebook:selected()
  if cell == nil or (cell.kind ~= "code" and cell.kind ~= "markdown") then
    self.app.status = "select a code or markdown cell to paste"
    return false
  end
  local ok, text = pcall(function()
    return lovr.system.getClipboardText()
  end)
  if not ok or type(text) ~= "string" or text == "" then
    self.app.status = "clipboard is empty"
    return false
  end
  notebook:insert(text)
  self.app.status = "pasted " .. #text .. " character(s)"
  return true
end

function UI:toggle_timing()
  self.show_timing = not self.show_timing
  self.app.status = self.show_timing and "execution timing on" or
    "execution timing off"
end

function UI:open_tag(tag, notebook_index)
  local entries = Format.tag_index(self.app.notebooks)
  local entry
  for _, candidate in ipairs(entries) do
    if candidate.tag == tag then entry = candidate; break end
  end
  if entry == nil then return end
  self.show_tags = false
  local target
  if notebook_index ~= nil then
    for _, candidate in ipairs(entry.notebooks) do
      if candidate.index == notebook_index then target = candidate; break end
    end
  end
  if target == nil then
    target = entry.notebooks[1]
    for _, candidate in ipairs(entry.notebooks) do
      if candidate.index == self.app.active then target = candidate; break end
    end
  end
  if target.index ~= self.app.active then self.app:set_tab(target.index) end
  self:open_find()
  self.find_query = "#" .. tag
  self:update_find()
  self.app.status = string.format("tag #%s in %s (%d occurrence(s))", tag,
    target.title, target.count)
end

local TAG_PAGE_ROWS = 10

function UI:draw_tags(pass, width, height)
  self.tag_rects = {}
  if not self.show_tags then return end
  local entries = self:update_tags()
  local all_entries = Format.tag_index(self.app.notebooks)
  local row_h = 38
  local max_rows = math.max(1, math.min(TAG_PAGE_ROWS,
    math.floor((height - 170) / row_h)))
  local max_offset = math.max(0, #entries - max_rows)
  local offset = math.max(0, math.min(self.tag_offset, max_offset))
  local visible = math.min(#entries - offset, max_rows)
  local panel_w = math.min(700, width - 80)
  local rows = math.max(visible, 1)
  local panel_h = 104 + rows * row_h + 34
  local x = (width - panel_w) / 2
  local y = math.max(28, (height - panel_h) / 2)
  box(pass, x + 5, y + 5, panel_w, panel_h, { 0, 0, 0, 0.35 })
  box(pass, x, y, panel_w, panel_h, { 0.055, 0.065, 0.095, 0.99 })
  box(pass, x, y, panel_w, 2, { 0.45, 0.78, 1, 1 })
  text(pass, self.app.font, string.format(
    "Tag index — %d tag(s) across %d open notebook(s)", #all_entries,
    #self.app.notebooks), x + 18, y + 14, { 0.9, 0.94, 1, 1 }, 0.8)
  box(pass, x + 14, y + 40, panel_w - 28, 26, { 0.09, 0.12, 0.18, 1 })
  text(pass, self.app.font,
    (self.tag_query == "" and "type to filter tags" or self.tag_query) .. "|",
    x + 22, y + 46,
    self.tag_query == "" and { 0.45, 0.5, 0.62, 1 } or { 0.85, 0.92, 1, 1 },
    0.7)
  text(pass, self.app.font,
    string.format("%d-%d of %d", visible > 0 and offset + 1 or 0,
      offset + visible, #entries),
    x + panel_w - 18, y + 46, { 0.55, 0.62, 0.75, 1 }, 0.62, "right")
  if #entries == 0 then
    text(pass, self.app.font, "No tags match this filter.", x + 18, y + 84,
      { 0.6, 0.66, 0.78, 1 }, 0.7)
  end
  for local_index = 1, visible do
    local index = offset + local_index
    local entry = entries[index]
    local row_y = y + 76 + (local_index - 1) * row_h
    box(pass, x + 10, row_y, panel_w - 20, row_h - 2,
      index == self.tag_selected and { 0.14, 0.22, 0.34, 1 } or
      (index % 2 == 0 and { 0.075, 0.09, 0.13, 1 } or
      { 0.095, 0.11, 0.16, 1 }))
    text(pass, self.app.font, "#" .. entry.tag, x + 18, row_y + 4,
      { 0.85, 0.92, 1, 1 }, 0.7)
    local meta = string.format("%d use(s) · %d notebook(s)", entry.count,
      #entry.notebooks)
    text(pass, self.app.font, meta, x + panel_w - 18, row_y + 4,
      { 0.52, 0.62, 0.76, 1 }, 0.62, "right")
    local chip_x, shown = x + 20, 0
    for _, notebook in ipairs(entry.notebooks) do
      if shown >= 3 then break end
      local label = shorten(notebook.title, 22) .. " · " .. notebook.count
      local chip_w = self.app.font:getWidth(label) * 0.56 + 12
      if chip_x + chip_w > x + panel_w - 20 then break end
      box(pass, chip_x, row_y + 20, chip_w, 15, { 0.13, 0.17, 0.24, 1 })
      text(pass, self.app.font, label, chip_x + 6, row_y + 21,
        { 0.62, 0.76, 0.95, 1 }, 0.56)
      self.tag_rects[#self.tag_rects + 1] = {
        x = chip_x, y = row_y + 19, w = chip_w, h = 17,
        tag = entry.tag, notebook = notebook.index,
      }
      chip_x = chip_x + chip_w + 6
      shown = shown + 1
    end
    if shown < #entry.notebooks then
      text(pass, self.app.font,
        "+" .. tostring(#entry.notebooks - shown) .. " more",
        chip_x, row_y + 21, { 0.5, 0.6, 0.74, 1 }, 0.56)
    end
    self.tag_rects[#self.tag_rects + 1] = {
      x = x + 10, y = row_y, w = panel_w - 20, h = row_h - 2,
      tag = entry.tag, match = index,
    }
  end
  if #entries > visible then
    text(pass, self.app.font,
      string.format("showing %d of %d matching tags", visible, #entries),
      x + 18, y + 76 + visible * row_h,
      { 0.55, 0.62, 0.74, 1 }, 0.6)
  end
  text(pass, self.app.font,
    "Up/Down select · Enter opens · click a chip for a notebook · Esc closes",
    x + 18, y + panel_h - 22, { 0.5, 0.58, 0.72, 1 }, 0.62)
end

local function search_options(case_sensitive, whole_word, include_output,
    regex)
  return {
    case_sensitive = case_sensitive == true,
    whole_word = whole_word == true,
    include_output = include_output ~= false,
    regex = regex == true,
  }
end

function UI:open_replace()
  self.show_replace = true
  self.replace_find = ""
  self.replace_with = ""
  self.replace_phase = "find"
  self.replace_count = 0
  self.replace_error = nil
  self.replace_regex = false
  self.replace_cell_only = false
end

function UI:draw_replace(pass, width, height)
  if not self.show_replace then return end
  local panel_w = math.min(680, width - 60)
  local x, y = (width - panel_w) / 2, 96
  box(pass, x, y, panel_w, 118, { 0.06, 0.07, 0.10, 0.98 })
  local replace_options = search_options(self.replace_case_sensitive,
    self.replace_whole_word, false, self.replace_regex)
  if self.replace_cell_only then
    replace_options.cell = self.app:notebook().active
  end
  local valid, pattern_error = Search.validate(self.replace_find,
    replace_options)
  self.replace_error = valid and nil or pattern_error
  self.replace_count = valid and Search.count(self.app:notebook().cells,
    self.replace_find, replace_options) or 0
  text(pass, self.app.font, "Replace in notebook  (Tab switches field)",
    x + 14, y + 10, { 0.9, 0.94, 1, 1 }, 0.78)
  local replace_mode = self.replace_error and "invalid pattern" or
    string.format("%s · %s · %s · %s · %d match%s",
      self.replace_case_sensitive and "case" or "ignore case",
      self.replace_regex and "regex" or "literal",
      self.replace_whole_word and "whole word" or "substring",
      self.replace_cell_only and "current cell" or "notebook",
      self.replace_count, self.replace_count == 1 and "" or "es")
  text(pass, self.app.font, replace_mode, x + panel_w - 14, y + 12,
    self.replace_error and { 0.95, 0.55, 0.55, 1 } or
    { 0.55, 0.65, 0.82, 1 }, 0.6, "right")
  local find_color = self.replace_phase == "find" and
    { 0.25, 0.35, 0.5, 1 } or { 0.11, 0.13, 0.18, 1 }
  local replace_color = self.replace_phase == "replace" and
    { 0.25, 0.35, 0.5, 1 } or { 0.11, 0.13, 0.18, 1 }
  box(pass, x + 12, y + 34, panel_w - 24, 26, find_color)
  text(pass, self.app.font, "find: " .. self.replace_find .. "|",
    x + 20, y + 39, { 0.9, 0.94, 1, 1 }, 0.74)
  box(pass, x + 12, y + 70, panel_w - 24, 26, replace_color)
  text(pass, self.app.font, "replace: " .. self.replace_with .. "|",
    x + 20, y + 75, { 0.9, 0.94, 1, 1 }, 0.74)
  text(pass, self.app.font,
    "Enter next field / apply  ·  Alt+C case  ·  Alt+W word  ·  Alt+R regex  ·  Alt+L cell  ·  Esc cancel",
    x + 14, y + 102, { 0.5, 0.58, 0.72, 1 }, 0.6)
end

function UI:open_find()
  self.show_find = true
  self.find_query = ""
  self.find_selected = 1
  self.find_results = {}
  self.find_total = 0
  self.find_offset = 0
  self.find_error = nil
  self.find_regex = false
  self.find_cell_only = false
end

local SEARCH_PAGE_ROWS = 10

local function search_page_offset(selected, count)
  local max_offset = math.max(0, count - SEARCH_PAGE_ROWS)
  local offset = math.floor((selected - 1) / SEARCH_PAGE_ROWS) *
    SEARCH_PAGE_ROWS
  return math.max(0, math.min(max_offset, offset))
end

local function next_search_kind(kind)
  if kind == "all" then return "code" end
  if kind == "code" then return "markdown" end
  return "all"
end

local function search_kind_label(kind)
  if kind == "code" then return "code cells" end
  if kind == "markdown" then return "markdown cells" end
  return "all cells"
end

function UI:update_find()
  self.find_selected = 1
  self.find_offset = 0
  local options = search_options(self.find_case_sensitive,
    self.find_whole_word, true, self.find_regex)
  options.kind = self.find_kind ~= "all" and self.find_kind or nil
  if self.find_cell_only then
    options.cell = self.app:notebook().active
  end
  self.find_results, self.find_total, self.find_error = Search.collect(
    self.app:notebook().cells, self.find_query, options)
end

function UI:draw_find(pass, width, height)
  self.find_rects = {}
  if not self.show_find then return end
  local panel_w = math.min(760, width - 60)
  local max_offset = math.max(0, #self.find_results - SEARCH_PAGE_ROWS)
  local offset = math.max(0, math.min(self.find_offset, max_offset))
  local rows = math.min(#self.find_results - offset, SEARCH_PAGE_ROWS)
  local panel_h = 74 + math.max(rows, 1) * 24
  local x, y = (width - panel_w) / 2, 80
  self.find_panel = { x = x, y = y, w = panel_w, h = panel_h }
  box(pass, x, y, panel_w, panel_h, { 0.06, 0.07, 0.10, 0.98 })
  text(pass, self.app.font, "Find in notebook  (Ctrl+F)", x + 14, y + 12,
    { 0.9, 0.94, 1, 1 }, 0.78)
  local first = rows > 0 and offset + 1 or 0
  local last = offset + rows
  local mode = self.find_error and "invalid pattern" or
    string.format("%s · %s · %s · %s · %d match%s · rows %d-%d",
      self.find_case_sensitive and "case" or "ignore case",
      self.find_regex and "regex" or "literal",
      self.find_whole_word and "whole word" or "substring",
      search_kind_label(self.find_kind),
      self.find_total, self.find_total == 1 and "" or "es", first, last)
  text(pass, self.app.font, mode, x + panel_w - 14, y + 14,
    self.find_error and { 0.95, 0.55, 0.55, 1 } or { 0.55, 0.65, 0.82, 1 },
    0.58, "right")
  box(pass, x + 12, y + 36, panel_w - 24, 26, { 0.11, 0.13, 0.18, 1 })
  text(pass, self.app.font, self.find_query .. "|", x + 20, y + 41,
    { 0.9, 0.94, 1, 1 }, 0.75)
  if rows == 0 then
    text(pass, self.app.font, "No matching rows on this page.", x + 18,
      y + 70, { 0.6, 0.66, 0.78, 1 }, 0.66)
  end
  for local_index = 1, rows do
    local index = offset + local_index
    local result = self.find_results[index]
    local row_y = y + 68 + (local_index - 1) * 24
    if index == self.find_selected then
      box(pass, x + 10, row_y - 2, panel_w - 20, 22, { 0.16, 0.24, 0.36, 1 })
    end
    local label = string.format("[%d] %s", result.cell, result.line)
    text(pass, self.app.font, label:sub(1, 90), x + 18, row_y + 2,
      index == self.find_selected and { 1, 1, 1, 1 } or
      { 0.65, 0.72, 0.84, 1 }, 0.62)
    self.find_rects[#self.find_rects + 1] = {
      x = x + 10, y = row_y - 2, w = panel_w - 20, h = 22, index = index,
    }
  end
end

function UI:open_global_find()
  self.show_global_find = true
  self.global_find_query = ""
  self.global_find_selected = 1
  self.global_find_results = {}
  self.global_find_total = 0
  self.global_find_offset = 0
  self.global_find_error = nil
  self.global_find_regex = false
end

function UI:update_global_find()
  self.global_find_selected = 1
  self.global_find_offset = 0
  local options = search_options(self.global_find_case_sensitive,
    self.global_find_whole_word, true, self.global_find_regex)
  options.kind = self.global_find_kind ~= "all" and self.global_find_kind or nil
  self.global_find_results, self.global_find_total, self.global_find_error =
    Search.collect_notebooks(self.app.notebooks, self.global_find_query,
      options)
end

function UI:open_find_result(result)
  if result == nil then return false end
  local notebook = self.app:notebook()
  notebook:select(result.cell)
  if notebook.cells[result.cell] ~= nil then
    notebook.cells[result.cell].cursor = result.cursor
  end
  self.scroll_to_selected = true
  self.show_find = false
  return true
end

function UI:open_global_result(result)
  if result == nil then return end
  self.show_global_find = false
  if result.notebook ~= self.app.active then
    self.app:set_tab(result.notebook)
  end
  local notebook = self.app:notebook()
  notebook:select(result.cell)
  local cell = notebook.cells[result.cell]
  if cell ~= nil then
    local cursor = result.cursor or (#(cell.source or "") + 1)
    cell.cursor = math.max(1, math.min(cursor, #(cell.source or "") + 1))
  end
  self.scroll_to_selected = true
  self.app.status = string.format("%s · cell %d",
    result.title or notebook:title(), result.cell)
end

function UI:draw_global_find(pass, width, height)
  self.global_find_rects = {}
  if not self.show_global_find then return end
  local panel_w = math.min(820, width - 60)
  local max_offset = math.max(0, #self.global_find_results - SEARCH_PAGE_ROWS)
  local offset = math.max(0,
    math.min(self.global_find_offset, max_offset))
  local rows = math.min(#self.global_find_results - offset,
    SEARCH_PAGE_ROWS)
  local panel_h = 98 + math.max(rows, 1) * 24
  local x, y = (width - panel_w) / 2, 78
  box(pass, x, y, panel_w, panel_h, { 0.06, 0.07, 0.10, 0.98 })
  box(pass, x, y, panel_w, 2, { 0.35, 0.72, 1, 1 })
  text(pass, self.app.font, "Find in all open notebooks  (Ctrl+Shift+F)",
    x + 14, y + 10, { 0.9, 0.94, 1, 1 }, 0.78)
  local first = rows > 0 and offset + 1 or 0
  local last = offset + rows
  local mode = self.global_find_error and "invalid pattern" or
    string.format("%s · %s · %s · %s · %d match%s · rows %d-%d",
      self.global_find_case_sensitive and "case" or "ignore case",
      self.global_find_regex and "regex" or "literal",
      self.global_find_whole_word and "whole word" or "substring",
      search_kind_label(self.global_find_kind),
      self.global_find_total, self.global_find_total == 1 and "" or "es",
      first, last)
  text(pass, self.app.font, mode, x + panel_w - 14, y + 12,
    self.global_find_error and { 0.95, 0.55, 0.55, 1 } or
    { 0.55, 0.65, 0.82, 1 }, 0.58, "right")
  box(pass, x + 12, y + 32, panel_w - 24, 26, { 0.11, 0.13, 0.18, 1 })
  text(pass, self.app.font, self.global_find_query .. "|", x + 20, y + 37,
    { 0.9, 0.94, 1, 1 }, 0.75)
  if rows == 0 then
    local message = self.global_find_query == "" and
      "Type to search every open notebook." or
      "No matching rows on this page."
    text(pass, self.app.font, message, x + 18, y + 70,
      { 0.6, 0.66, 0.78, 1 }, 0.68)
  end
  for local_index = 1, rows do
    local index = offset + local_index
    local result = self.global_find_results[index]
    local row_y = y + 64 + (local_index - 1) * 24
    if index == self.global_find_selected then
      box(pass, x + 10, row_y - 2, panel_w - 20, 22, { 0.16, 0.24, 0.36, 1 })
    end
    local where = string.format("%s  ·  cell %d", shorten(result.title or "",
      28), result.cell)
    local prefix = where .. "  "
    local room = math.max(12, 92 - #prefix)
    local label = prefix .. result.line:sub(1, room)
    text(pass, self.app.font, label, x + 18, row_y + 2,
      index == self.global_find_selected and { 1, 1, 1, 1 } or
      { 0.65, 0.72, 0.84, 1 }, 0.62)
    self.global_find_rects[#self.global_find_rects + 1] = {
      x = x + 10, y = row_y - 2, w = panel_w - 20, h = 22, index = index,
    }
  end
  text(pass, self.app.font,
    "Enter opens · Up/Down select · PgUp/PgDn page · Alt+K kind · Alt+C/W/R · Esc",
    x + 14, y + panel_h - 22, { 0.5, 0.58, 0.72, 1 }, 0.58)
end

function UI:draw_help(pass, width, height)
  if not self.show_help then return end
  local columns = {
    {
      { title = "MODES & NAVIGATION", rows = {
        { "F3", "Vim mode on / off" },
        { "i / Enter", "open Neovim or enter cell" },
        { "i", "cell -> insert" },
        { "Esc", "step back one scope" },
        { "j / k", "move cells (hold to repeat)" },
        { "h / j / k / l", "move inside a cell" },
        { "Alt+J/K", "direct cell jump (optional)" },
        { "p / Alt+P", "run / run and next" },
      } },
      { title = "CELLS", rows = {
        { "b / a", "insert code below / above" },
        { "M", "insert markdown below" },
        { "Alt+A / B / M", "same actions, anywhere" },
        { "Alt+X / dd", "delete focused cell" },
        { "Alt+D", "duplicate selected cell" },
        { "Ctrl+1 / 2", "code / markdown" },
        { "o / O", "insert below / above and edit" },
        { "Ctrl+F", "find cells (Alt+L cell, Alt+C/W/R/K kind)" },
        { "PgUp / PgDn", "page find results (Home/End ends)" },
        { "Ctrl+Shift+F", "find across all open notebooks" },
        { "Ctrl+H", "replace (Alt+L cell, Alt+C/W/R)" },
        { "Ctrl+G / Ctrl+T", "link graph / tag index" },
        { "Ctrl+Alt+G", "go to cell number" },
        { "Ctrl+Alt+L", "go to line in cell" },
        { "Ctrl+Alt+W", "close other clean tabs" },
        { "Ctrl+P", "command palette" },
        { "Ctrl+S", "save notebook" },
        { "Ctrl+W", "close notebook tab" },
        { "Ctrl+Shift+C / F5", "copy source / restart and run all" },
        { "Ctrl+V", "paste clipboard at the caret" },
        { "Ctrl+Alt+C / Enter", "copy output / run below" },
        { "Shift+Enter / Alt+Enter", "run next / run and insert below" },
        { "Ctrl+Alt+R", "clear output and rerun cell" },
        { "Ctrl+Alt+S / K", "save all / restart all kernels" },
        { "Ctrl+Alt+Up", "run selected cell and above" },
        { "Ctrl+Alt+X / T", "clear output / reopen tab" },
        { "Alt+Up / Down", "move selected cell" },
        { "Alt+Shift+Home / End", "move cell to top / bottom" },
        { "Alt+Shift+J / K", "next / previous code cell" },
        { "Ctrl+Alt+Home / End", "first / last cell" },
        { "Ctrl+Alt+E", "next / previous error cell (Shift)" },
        { "Ctrl+Shift+Up / Down", "previous / next heading" },
        { "Ctrl+Tab", "next / previous notebook" },
        { "Alt+1…9", "switch to tab number" },
        { "Ctrl+Shift+PgUp/PgDn", "move tab left / right" },
        { "F2", "notebook filetree" },
        { "F1", "command palette" },
        { "PgUp / PgDn", "page palette/tags/outline/files" },
      } },
      { title = "EDITING", rows = {
        { "Tab", "insert two spaces" },
        { "Ctrl+/", "toggle line comment" },
        { "Ctrl+B / I", "bold / italic" },
        { "Ctrl+Shift+M", "inline code" },
        { "Ctrl+Shift+H / X", "highlight / strikethrough" },
        { "Ctrl+Alt+Q/U/O", "quote / bullet / ordered line" },
        { "Ctrl+Alt+H / Ctrl+K", "cycle heading / insert link" },
        { "Alt+Shift+Up / Down", "move current line" },
        { "Ctrl+Shift+D", "duplicate current line" },
        { "Ctrl+] / [", "indent / outdent current line" },
        { "Ctrl+Left / Right", "move by word" },
        { "Ctrl+Backspace / Delete", "delete previous / next word" },
        { "Ctrl+Home / End", "jump to cell start / end" },
        { "Ctrl+J", "join line with next" },
        { "A / I", "insert at line end / start" },
        { "D / C", "delete / change to line end" },
        { "diw / daw", "delete inner / outer word" },
        { 'di" / ci(', "delimiter text objects" },
        { "% / *", "match bracket / search word" },
        { "u / Ctrl+R", "undo / redo" },
        { "g- / g+", "walk older / newer history" },
      } },
    },
    {
      { title = "NEOVIM", rows = {
        { "Alt+E", "open Neovim cell editor" },
        { "Alt+Shift+E", "open Neovim notebook buffer" },
        { "F10", "apply Neovim edits; F6 writes" },
        { "F5", "save from Neovim and run" },
        { "F9", "discard Neovim changes" },
        { "Alt+J/K", "save and move between cells" },
      } },
      { title = "LSP", rows = {
        { "Ctrl+Space", "completion at cursor" },
        { "Ctrl+H", "hover type / binding" },
        { "Ctrl+G", "jump to definition" },
        { "Ctrl+Shift+R", "rename symbol" },
        { "Ctrl+Shift+U", "undo tree" },
      } },
      { title = "VIEW", rows = {
        { "+ / - / 0", "UI zoom / reset" },
        { "F4", "Zen mode" },
        { "F10 / F11", "extensions / filterable outline" },
        { "Ctrl+Shift+S", "screenshot" },
        { "Ctrl+Shift+E / T", "timing / light-dark theme" },
        { "Ctrl+Shift+U", "history" },
        { "Ctrl+Shift+I", "notebook statistics" },
        { "Ctrl+Shift+O", "expand / collapse long output" },
      } },
      { title = "FILES & VIM", rows = {
        { "F5 / p", "run selected cell" },
        { "F6 / F7", "save / load notebook" },
        { "F8 / F9", "reload extension / user ext" },
        { "v / V", "char / cell visual" },
        { "q / @", "record / replay macro" },
        { "m / '", "set / jump mark" },
        { ".", "repeat last change" },
        { "ZZ", "save notebook" },
      } },
    },
  }
  local function column_height(sections)
    local total = 0
    for _, section in ipairs(sections) do
      total = total + 28 + #section.rows * 22
    end
    return total
  end
  local left_h = column_height(columns[1])
  local right_h = column_height(columns[2])
  local panel_w = math.min(850, width - 60)
  local panel_h = 76 + math.max(left_h, right_h)
  local x = (width - panel_w) / 2
  local y = math.max(46, (height - panel_h) / 2)
  box(pass, x + 5, y + 5, panel_w, panel_h, { 0, 0, 0, 0.35 })
  box(pass, x, y, panel_w, panel_h, { 0.045, 0.052, 0.075, 0.985 })
  box(pass, x, y, panel_w, 2, { 0.35, 0.68, 1, 1 })
  box(pass, x, y + 51, panel_w, 1, { 0.13, 0.17, 0.25, 1 })
  text(pass, self.app.font, "Keyboard shortcuts", x + 24, y + 14,
    { 0.92, 0.96, 1, 1 }, 0.92)
  text(pass, self.app.font, "notebook  ·  cell  ·  insert", x + 24, y + 34,
    { 0.48, 0.58, 0.74, 1 }, 0.62)
  text(pass, self.app.font, "F12 / ? / Esc  close", x + panel_w - 168,
    y + 18, { 0.5, 0.6, 0.76, 1 }, 0.64)
  local column_x = { x + 24, x + panel_w / 2 + 14 }
  local column_w = panel_w / 2 - 38
  for column_index, sections in ipairs(columns) do
    local cursor_y = y + 62
    local cx = column_x[column_index]
    for _, section in ipairs(sections) do
      text(pass, self.app.font, section.title, cx, cursor_y,
        { 0.42, 0.7, 1, 1 }, 0.62)
      box(pass, cx, cursor_y + 18, column_w, 1, { 0.12, 0.18, 0.28, 1 })
      cursor_y = cursor_y + 26
      for _, row in ipairs(section.rows) do
        local key = row[1]
        local description = row[2]
        local key_w = math.max(28, math.min(106,
          self.app.font:getWidth(key) * 0.6 + 14))
        box(pass, cx, cursor_y, key_w, 18, { 0.09, 0.12, 0.18, 1 })
        box(pass, cx, cursor_y, key_w, 1, { 0.23, 0.31, 0.46, 1 })
        box(pass, cx, cursor_y + 17, key_w, 1, { 0.06, 0.08, 0.12, 1 })
        text(pass, self.app.font, key, cx + 7, cursor_y + 3,
          { 0.86, 0.93, 1, 1 }, 0.58)
        text(pass, self.app.font, description, cx + key_w + 10,
          cursor_y + 2, { 0.66, 0.73, 0.86, 1 }, 0.64)
        cursor_y = cursor_y + 22
      end
      cursor_y = cursor_y + 8
    end
  end
end

function UI:draw_hover(pass, width, height)
  if self.hover == nil then return end
  local panel_w, panel_h = 560, 64
  local x, y = (width - panel_w) / 2, height - 180
  box(pass, x, y, panel_w, panel_h, { 0.04, 0.05, 0.08, 1 })
  text(pass, self.app.font, self.hover.word, x + 14, y + 10,
    { 0.8, 0.9, 1, 1 }, 0.72)
  text(pass, self.app.font, self.hover.text, x + 14, y + 34,
    { 0.75, 0.82, 0.94, 1 }, 0.66)
end

local TREE_PAGE_ROWS = 14

function UI:draw_tree(pass, width, height)
  self.tree_rects = {}
  if not self.show_tree then return end
  local filtering = self.tree_query:match("%S") ~= nil
  local items = self.app:library_items(self.tree_query)
  self.tree_items = items
  if #items == 0 then
    self.tree_selected = 1
  else
    self.tree_selected = math.max(1, math.min(self.tree_selected, #items))
  end
  local max_offset = math.max(0, #items - TREE_PAGE_ROWS)
  local offset = math.max(0, math.min(self.tree_offset, max_offset))
  local visible = math.min(#items - offset, TREE_PAGE_ROWS)
  local panel_w = 360
  local panel_h = 186 + math.max(1, visible) * 26
  local x, y = 20, 52
  box(pass, x, y, panel_w, panel_h, { 0.035, 0.045, 0.07, 1 })
  text(pass, self.app.font, "Files  (F2 to close)", x + 14, y + 12,
    { 0.9, 0.94, 1, 1 }, 0.74)
  box(pass, x + 12, y + 34, panel_w - 24, 26, { 0.09, 0.11, 0.17, 1 })
  text(pass, self.app.font, "filter: " .. self.tree_query .. "|", x + 20,
    y + 39, { 0.88, 0.93, 1, 1 }, 0.68)
  box(pass, x + 12, y + 68, (panel_w - 28) / 2, 26, { 0.12, 0.22, 0.16, 1 })
  text(pass, self.app.font, "+ Notebook", x + 22, y + 74,
    { 0.8, 0.95, 0.85, 1 }, 0.66)
  self.tree_rects[#self.tree_rects + 1] = {
    x = x + 12, y = y + 68, w = (panel_w - 28) / 2, h = 26, action = "new",
  }
  box(pass, x + 18 + (panel_w - 28) / 2, y + 68, (panel_w - 28) / 2, 26,
    { 0.12, 0.16, 0.26, 1 })
  text(pass, self.app.font, "+ Folder", x + 28 + (panel_w - 28) / 2, y + 74,
    { 0.8, 0.88, 1, 1 }, 0.66)
  self.tree_rects[#self.tree_rects + 1] = {
    x = x + 18 + (panel_w - 28) / 2, y = y + 68,
    w = (panel_w - 28) / 2, h = 26, action = "folder",
  }
  local sort_label = "Sort: " .. Format.tree_sort_label(
    self.app.tree_sort or "name")
  local sort_w = self.app.font:getWidth(sort_label) * 0.62 + 20
  box(pass, x + 12, y + 100, sort_w, 24, { 0.13, 0.17, 0.26, 1 })
  text(pass, self.app.font, sort_label, x + 20, y + 105,
    { 0.78, 0.88, 1, 1 }, 0.64)
  self.tree_rects[#self.tree_rects + 1] = {
    x = x + 12, y = y + 100, w = sort_w, h = 24, action = "sort",
  }
  text(pass, self.app.font,
    string.format("%d-%d of %d", visible > 0 and offset + 1 or 0,
      offset + visible, #items), x + panel_w - 14, y + 107,
    { 0.55, 0.65, 0.82, 1 }, 0.6, "right")
  if #items == 0 then
    text(pass, self.app.font, "No notebooks match this filter.", x + 18,
      y + 134, { 0.6, 0.66, 0.78, 1 }, 0.66)
  end
  for local_index = 1, visible do
    local index = offset + local_index
    local item = items[index]
    local row_y = y + 132 + (local_index - 1) * 26
    local indent = 14 + item.depth * 18
    local active = item.kind == "file" and self.app:notebook()._path ==
      item.path
    local selected = index == self.tree_selected
    box(pass, x + 10, row_y, panel_w - 20, 23,
      selected and { 0.18, 0.28, 0.44, 1 } or
      (active and { 0.14, 0.22, 0.34, 1 } or { 0.065, 0.075, 0.1, 1 }))
    local marker = item.kind == "directory" and
      ((filtering or self.app.tree_expanded[item.path]) and "▾ " or "▸ ") or
      "• "
    text(pass, self.app.font, marker .. item.name, x + indent, row_y + 4,
      { 0.82, 0.88, 1, 1 }, 0.66)
    self.tree_rects[#self.tree_rects + 1] = {
      x = x + 10, y = row_y, w = panel_w - 90, h = 23, path = item.path,
      kind = item.kind, name = item.name, index = index,
    }
    if item.kind == "file" then
      text(pass, self.app.font, "✎", x + panel_w - 58, row_y + 3,
        { 0.7, 0.8, 1, 1 }, 0.7)
      self.tree_rects[#self.tree_rects + 1] = {
        x = x + panel_w - 66, y = row_y, w = 24, h = 23,
        action = "rename", name = item.name, path = item.path,
        kind = "file",
      }
      text(pass, self.app.font, "×", x + panel_w - 32, row_y + 3,
        { 0.9, 0.45, 0.45, 1 }, 0.7)
      self.tree_rects[#self.tree_rects + 1] = {
        x = x + panel_w - 40, y = row_y, w = 26, h = 23,
        action = "delete", name = item.name, path = item.path,
        kind = "file",
      }
    else
      text(pass, self.app.font, "✎", x + panel_w - 58, row_y + 3,
        { 0.7, 0.8, 1, 1 }, 0.7)
      self.tree_rects[#self.tree_rects + 1] = {
        x = x + panel_w - 66, y = row_y, w = 24, h = 23,
        action = "rename", name = item.name, path = item.path,
        kind = "directory",
      }
      text(pass, self.app.font, "×", x + panel_w - 32, row_y + 3,
        { 0.9, 0.45, 0.45, 1 }, 0.7)
      self.tree_rects[#self.tree_rects + 1] = {
        x = x + panel_w - 40, y = row_y, w = 26, h = 23,
        action = "delete", name = item.name, path = item.path,
        kind = "directory",
      }
    end
  end
end

function UI:draw_rename(pass, width, height)
  if self.rename_prompt == nil then return end
  local panel_w, panel_h = 460, 90
  local x, y = (width - panel_w) / 2, 140
  box(pass, x, y, panel_w, panel_h, { 0.04, 0.05, 0.08, 1 })
  local titles = {
    folder = "Rename folder",
    title = "Rename notebook title",
    ["move-notebook"] = "Move notebook to folder",
    ["new-notebook"] = "New notebook name",
    link = "Link URL",
    ["code-language"] = "Code fence language",
    ["open-path"] = "Open notebook path",
    ["save-path"] = "Save notebook as",
  }
  text(pass, self.app.font,
    titles[self.rename_prompt.kind] or "Rename notebook", x + 16, y + 12,
    { 0.9, 0.94, 1, 1 }, 0.72)
  box(pass, x + 14, y + 40, panel_w - 28, 28, { 0.09, 0.12, 0.18, 1 })
  text(pass, self.app.font, self.rename_prompt.value .. "|", x + 24, y + 47,
    { 0.85, 0.92, 1, 1 }, 0.7)
end

function UI:draw_confirm(pass, width, height)
  if self.confirm_delete == nil and self.folder_prompt == nil then return end
  local panel_w, panel_h = 500, 100
  local x, y = (width - panel_w) / 2, 150
  box(pass, x, y, panel_w, panel_h, { 0.04, 0.05, 0.08, 1 })
  if self.confirm_delete then
    local label = self.confirm_delete.kind == "folder" and "folder " or ""
    text(pass, self.app.font,
      "Delete " .. label .. self.confirm_delete.name .. "?",
      x + 16, y + 14, { 0.95, 0.7, 0.7, 1 }, 0.72)
    if self.confirm_delete.kind == "folder" then
      text(pass, self.app.font, "Only empty folders can be deleted.",
        x + 16, y + 40, { 0.7, 0.76, 0.9, 1 }, 0.62)
    end
    text(pass, self.app.font, "Enter/Y confirms · Escape/N cancels", x + 16,
      y + 64, { 0.7, 0.76, 0.9, 1 }, 0.66)
  else
    text(pass, self.app.font, "New folder", x + 16, y + 14,
      { 0.85, 0.92, 1, 1 }, 0.72)
    box(pass, x + 14, y + 42, panel_w - 28, 28, { 0.09, 0.12, 0.18, 1 })
    text(pass, self.app.font, self.folder_prompt.value .. "|", x + 24, y + 49,
      { 0.85, 0.92, 1, 1 }, 0.7)
  end
end

function UI:open_tree()
  self.show_tree = true
  self.tree_query = ""
  self.tree_selected = 1
  self.tree_offset = 0
  local active_path = self.app:notebook()._path
  if active_path ~= nil then
    local parent = active_path:match("^(.*)/")
    while parent ~= nil and parent ~= "" do
      self.app.tree_expanded[parent] = true
      if parent == "notebooks" then break end
      parent = parent:match("^(.*)/")
    end
  end
  self.tree_items = self.app:library_items("")
  if active_path ~= nil then
    for index, item in ipairs(self.tree_items) do
      if item.path == active_path then self.tree_selected = index; break end
    end
  end
end

function UI:activate_tree_item(index)
  local items = self.app:library_items(self.tree_query)
  local item = items[index]
  if item == nil then return false end
  self.tree_selected = index
  if item.kind == "directory" then
    self.app.tree_expanded[item.path] =
      not self.app.tree_expanded[item.path]
    return true
  end
  self.app:open_path(item.path)
  self.show_tree = false
  return true
end

function UI:tree_parent_path()
  local items = self.app:library_items(self.tree_query)
  local item = items[self.tree_selected]
  if item ~= nil then
    if item.kind == "directory" then return item.path end
    return item.path:match("^(.*)/") or "notebooks"
  end
  return "notebooks"
end

function UI:open_cell_prompt(kind)
  self.show_cell_prompt = true
  self.cell_prompt_kind = kind == "line" and "line" or "cell"
  self.cell_prompt = ""
end

function UI:open_line_prompt()
  self:open_cell_prompt("line")
end

function UI:draw_cell_prompt(pass, width, height)
  if not self.show_cell_prompt then return end
  local notebook = self.app:notebook()
  local panel_w, panel_h = 440, 110
  local x, y = (width - panel_w) / 2, 170
  box(pass, x, y, panel_w, panel_h, { 0.04, 0.05, 0.08, 1 })
  local title = self.cell_prompt_kind == "line" and "Go to line in cell" or
    "Go to cell"
  text(pass, self.app.font,
    string.format("%s  (%s)", title,
      self.cell_prompt_kind == "line" and
        ("cell " .. tostring(notebook.active)) or
        (#notebook.cells .. " in this notebook")),
    x + 16, y + 12, { 0.85, 0.92, 1, 1 }, 0.72)
  box(pass, x + 14, y + 40, panel_w - 28, 28, { 0.09, 0.12, 0.18, 1 })
  text(pass, self.app.font, self.cell_prompt .. "|", x + 24, y + 47,
    { 0.85, 0.92, 1, 1 }, 0.74)
  text(pass, self.app.font, self.cell_prompt_kind == "line" and
    "Enter moves the caret · Esc closes" or "Enter jumps · Esc closes",
    x + 16, y + panel_h - 22, { 0.5, 0.58, 0.72, 1 }, 0.62)
end

function UI:draw_symbol_prompt(pass, width, height)
  if self.symbol_prompt == nil then return end
  local panel_w, panel_h = 500, 100
  local x, y = (width - panel_w) / 2, 180
  box(pass, x, y, panel_w, panel_h, { 0.04, 0.05, 0.08, 1 })
  text(pass, self.app.font, "Rename symbol: " .. self.symbol_prompt.old,
    x + 16, y + 14, { 0.85, 0.92, 1, 1 }, 0.7)
  box(pass, x + 14, y + 44, panel_w - 28, 28, { 0.09, 0.12, 0.18, 1 })
  text(pass, self.app.font, self.symbol_prompt.value .. "|", x + 24, y + 51,
    { 0.85, 0.92, 1, 1 }, 0.7)
end

function UI:update_outline()
  local headings = self.app:notebook():headings()
  self.outline_matches = Format.filter_headings(headings, self.outline_query)
  if #self.outline_matches == 0 then
    self.outline_selected = 1
  else
    self.outline_selected = math.max(1,
      math.min(self.outline_selected, #self.outline_matches))
  end
  return self.outline_matches
end

function UI:open_outline()
  self.show_outline = true
  self.outline_query = ""
  self.outline_selected = 1
  self.outline_offset = 0
  local headings = self.app:notebook():headings()
  for index, heading in ipairs(headings) do
    if heading.index == self.app:notebook().active then
      self.outline_selected = index
      break
    end
  end
  self:update_outline()
end

function UI:jump_to_outline_heading()
  local heading = self.outline_matches[self.outline_selected]
  if heading == nil then return false end
  self.app:notebook():select(heading.index)
  self.scroll_to_selected = true
  self.show_outline = false
  self.app.status = "jumped to heading"
  return true
end

local OUTLINE_PAGE_ROWS = 12

function UI:draw_outline(pass, width, height)
  self.outline_rects = {}
  if not self.show_outline then return end
  local headings = self:update_outline()
  local all_headings = self.app:notebook():headings()
  local max_offset = math.max(0, #headings - OUTLINE_PAGE_ROWS)
  local offset = math.max(0, math.min(self.outline_offset, max_offset))
  local visible = math.min(#headings - offset, OUTLINE_PAGE_ROWS)
  local panel_w = 360
  local panel_h = 112 + math.max(1, visible) * 30
  local x, y = 20, 54
  box(pass, x, y, panel_w, panel_h, { 0.045, 0.055, 0.08, 0.98 })
  text(pass, self.app.font, "Outline  (F11 to close)", x + 14, y + 12,
    { 0.9, 0.94, 1, 1 }, 0.78)
  box(pass, x + 12, y + 36, panel_w - 24, 26, { 0.09, 0.12, 0.18, 1 })
  local query = self.outline_query
  text(pass, self.app.font,
    (query == "" and "type to filter headings" or query) .. "|",
    x + 20, y + 42,
    query == "" and { 0.45, 0.5, 0.62, 1 } or { 0.85, 0.92, 1, 1 }, 0.7)
  text(pass, self.app.font,
    string.format("%d-%d of %d", visible > 0 and offset + 1 or 0,
      offset + visible, #headings),
    x + panel_w - 14, y + 42, { 0.55, 0.62, 0.75, 1 }, 0.62, "right")
  if #headings == 0 then
    text(pass, self.app.font, "No headings match this filter", x + 14,
      y + 82, { 0.55, 0.6, 0.7, 1 }, 0.7)
  end
  for local_index = 1, visible do
    local index = offset + local_index
    local heading = headings[index]
    local row_y = y + 74 + (local_index - 1) * 30
    local selected = index == self.outline_selected
    box(pass, x + 8, row_y, panel_w - 16, 26,
      selected and { 0.14, 0.22, 0.34, 1 } or { 0.07, 0.08, 0.11, 1 })
    text(pass, self.app.font, (heading.collapsed and "▸ " or "▾ ") ..
      string.rep("  ", heading.level - 1) .. heading.text,
      x + 18, row_y + 6, { 0.8, 0.86, 0.98, 1 }, 0.68)
    self.outline_rects[#self.outline_rects + 1] = {
      x = x + 8, y = row_y, w = panel_w - 16, h = 26,
      index = heading.index, match = index,
    }
  end
end

function UI:draw_extension_browser(pass, width, height)
  self.extension_rects = {}
  self.permission_rects = {}
  if not self.show_extensions then return end
  local panel_w, panel_h = 520, 120 + #Extensions.list() * 36
  local x, y = (width - panel_w) / 2, 90
  box(pass, x, y, panel_w, panel_h, { 0.06, 0.07, 0.1, 0.98 })
  text(pass, self.app.font, "Extensions  (F10 to close)", x + 16, y + 14,
    { 0.9, 0.94, 1, 1 }, 0.8)
  for index, extension in ipairs(Extensions.list()) do
    local row_y = y + 50 + (index - 1) * 36
    local selected = extension.enabled
    box(pass, x + 12, row_y, panel_w - 24, 30,
      selected and { 0.12, 0.22, 0.16, 1 } or { 0.12, 0.13, 0.17, 1 })
    box(pass, x + 22, row_y + 7, 16, 16,
      selected and { 0.35, 0.8, 0.55, 1 } or { 0.25, 0.28, 0.35, 1 })
    text(pass, self.app.font, extension.id .. "  ·  " .. extension.title,
      x + 50, row_y + 7,
      selected and { 0.85, 0.95, 0.9, 1 } or { 0.55, 0.6, 0.7, 1 }, 0.72)
    if extension.permissions and #extension.permissions > 0 then
      text(pass, self.app.font, table.concat(extension.permissions, ", "),
        x + 50, row_y + 18, { 0.55, 0.65, 0.8, 1 }, 0.55)
    end
    local granted = {}
    for _, permission in ipairs(extension.permissions or {}) do
      granted[permission] = true
    end
    local button_x = x + 300
    for _, permission in ipairs(extension.all_permissions or {}) do
      local on = granted[permission] == true
      box(pass, button_x, row_y + 5, 64, 20,
        on and { 0.16, 0.34, 0.25, 1 } or { 0.2, 0.12, 0.14, 1 })
      text(pass, self.app.font, permission, button_x + 5, row_y + 9,
        on and { 0.75, 1, 0.85, 1 } or { 0.85, 0.55, 0.6, 1 }, 0.48)
      self.permission_rects[#self.permission_rects + 1] = {
        x = button_x, y = row_y + 5, w = 64, h = 20, id = extension.id,
        permission = permission,
      }
      button_x = button_x + 70
    end
    self.extension_rects[#self.extension_rects + 1] = {
      x = x + 12, y = row_y, w = 280, h = 30, id = extension.id,
    }
  end
end

function UI:toggle_permission(id, permission)
  local granted = {}
  for _, current in ipairs(Extensions.permissions(id)) do granted[current] = true end
  Extensions.set_permission(id, permission, not granted[permission])
  Extensions.save_preferences()
  self.app.status = (not granted[permission] and "granted " or "revoked ") ..
    permission .. " for " .. id
end

function UI:toggle_extension(id)
  Extensions.set_enabled(id, not Extensions.is_enabled(id))
  Extensions.save_preferences()
  self.app.status = (Extensions.is_enabled(id) and "enabled " or "disabled ") .. id
end

function UI:draw_scene(pass, x, y, w, h, cell)
  local index = self.app.active .. ":" .. tostring(cell._index)
  local surface = self.surfaces[index]
  if surface == nil then
    surface = Surface.new()
    self.surfaces[index] = surface
  end
  -- A scene is either an extension id ("cube") or a table whose `type` names
  -- the extension ("molecule"), in which case the table is the render state.
  local scene = cell.scene
  local extension_id = type(scene) == "table" and scene.type or scene
  local renderer = Extensions.get(extension_id)
  if renderer == nil then
    box(pass, x, y, w, h, { 0.03, 0.03, 0.04, 1 })
    text(pass, self.app.font, "unknown extension: " .. tostring(extension_id),
      x + 10, y + 10, { 1, 0.55, 0.55, 1 }, 0.75)
    return
  end
  surface:ensure(renderer, w, h)
  if type(scene) == "table" then
    surface.state.scene = scene
  end
  if renderer.display then
    surface:render_display(renderer, lovr.timer.getTime())
  else
    surface:render(renderer, lovr.timer.getTime())
  end
  surface:composite(pass, x, y, w, h, self.app.ui_scale)
  self.scene_rects[index] = { x = x, y = y, w = w, h = h,
    surface = surface, cell = cell, renderer = renderer }
  table.insert(self.extension_passes, surface.pass)

  box(pass, x, y, w, h, { 0.02, 0.025, 0.04, 0 })
  pass:setFont(self.app.font)
  if Theme.mode == "light" then
    pass:setColor(0.35, 0.39, 0.46, 1)
  else
    pass:setColor(0.8, 0.85, 0.95, 1)
  end
  pass:text("surface: Pass + Texture (host-rendered)", x + 10, y + 8, 0, 0.72,
    0, 0, 1, 0, 0, "left", "top")
end

function UI:textinput(value)
  if self.show_cell_prompt then
    if value:match("^%d$") then
      self.cell_prompt = self.cell_prompt .. value
    end
    return
  end
  if self.show_replace then
    if self.replace_phase == "find" then
      self.replace_find = self.replace_find .. value
    else
      self.replace_with = self.replace_with .. value
    end
    return
  end
  local now = lovr.timer and lovr.timer.getTime and lovr.timer.getTime() or 0
  if self.suppress_textinput_until > now then
    self.suppress_textinput_until = 0
    return
  end
  self.suppress_textinput_until = 0
  if self.show_global_find then
    self.global_find_query = self.global_find_query .. value
    self:update_global_find()
    return
  end
  if self.show_find then
    self.find_query = self.find_query .. value
    self:update_find()
    return
  end
  if self.show_tags then
    self.tag_query = self.tag_query .. value
    self.tag_selected = 1
    self.tag_offset = 0
    self:update_tags()
    return
  end
  if self.show_outline then
    self.outline_query = self.outline_query .. value
    self.outline_selected = 1
    self.outline_offset = 0
    self:update_outline()
    return
  end
  if self.app.show_nvim then
    if self.app.nvim_view then self.app.nvim_view:textinput(value) end
    return
  end
  if value == "\r" or value == "\n" then return end
  if lovr.system and lovr.system.isKeyDown and
     (lovr.system.isKeyDown("lalt") or lovr.system.isKeyDown("ralt")) then
    return
  end
  if self.vim_search ~= nil then
    self.vim_search = self.vim_search .. value
    return
  end
  if self.vim_command ~= nil then
    self.vim_command = self.vim_command .. value
    return
  end
  if self.symbol_prompt then
    self.symbol_prompt.value = self.symbol_prompt.value .. value
    return
  end
  if self.rename_prompt then
    self.rename_prompt.value = self.rename_prompt.value .. value
    return
  end
  if self.folder_prompt then
    self.folder_prompt.value = self.folder_prompt.value .. value
    return
  end
  if self.show_tree then
    self.tree_query = self.tree_query .. value
    self.tree_selected = 1
    self.tree_offset = 0
    return
  end
  if self.vim_search ~= nil then
    self.vim_search = self.vim_search .. value
    return
  end
  if self.vim_command ~= nil then
    self.vim_command = self.vim_command .. value
    return
  end
  if self.symbol_prompt then
    if key == "escape" then
      self.symbol_prompt = nil
    elseif key == "backspace" then
      self.symbol_prompt.value = self.symbol_prompt.value:sub(1, -2)
    elseif key == "return" then
      local prompt = self.symbol_prompt
      self.symbol_prompt = nil
      if prompt.value ~= "" then
        self.app:rename_symbol(prompt.old, prompt.value)
      end
    end
    return
  end
  if self.confirm_delete then return end
  if self.app.vim_mode and self.vim_normal then return end
  if self.completion then self.completion = nil end
  if self.show_palette then
    self.palette_query = self.palette_query .. value
    self.palette_selected = 1
    self.palette_offset = 0
    return
  end
  if self.focused_widget then
    local spec = self.focused_widget.spec
    spec.value = (spec.value or "") .. value
    return
  end
  if self.focused_surface then
    self.focused_surface:text(value)
    return
  end
  local cell = self.app:notebook():selected()
  if cell.kind ~= "code" and cell.kind ~= "markdown" then return end
  self.app:notebook():insert(value)
end

function UI:run_without_focus()
  local vim_normal = self.vim_normal
  local output = self.focused_output_cell
  local widget = self.focused_widget
  local surface = self.focused_surface
  self.app:run()
  self.vim_normal = vim_normal
  self.focused_output_cell = output
  self.focused_widget = widget
  self.focused_surface = surface
  self.nav_repeat = nil
end

function UI:request_close()
  local notebook = self.app:notebook()
  if notebook ~= nil and notebook.dirty then
    self.close_prompt = { index = self.app.active, name = notebook.name }
  else
    self.app:close_notebook()
  end
end

function UI:draw_close_prompt(pass, width, height)
  if self.close_prompt == nil then return end
  local panel_w, panel_h = 520, 104
  local x, y = (width - panel_w) / 2, 150
  box(pass, x, y, panel_w, panel_h, { 0.04, 0.05, 0.08, 1 })
  box(pass, x, y, panel_w, 2, { 0.95, 0.55, 0.55, 1 })
  text(pass, self.app.font,
    "Close " .. self.close_prompt.name .. " with unsaved changes?",
    x + 16, y + 14, { 0.95, 0.82, 0.82, 1 }, 0.72)
  text(pass, self.app.font,
    "Enter/Y discard · S save and close · Escape/N cancel", x + 16,
    y + 52, { 0.72, 0.78, 0.9, 1 }, 0.66)
  text(pass, self.app.font, "Closing stops this notebook's kernel.",
    x + 16, y + 76, { 0.5, 0.58, 0.72, 1 }, 0.6)
end

function UI:open_history()
  self.app:notebook():flush_history()
  self.history_items = self.app:notebook():history_nodes_flat()
  self.history_selected = 1
  for index, item in ipairs(self.history_items) do
    if item.current then self.history_selected = index; break end
  end
  self.show_history = true
end

function UI:draw_history(pass, width, height)
  if not self.show_history then return end
  local app = self.app
  local panel_w = math.min(640, width - 80)
  local rows = math.min(#self.history_items, 14)
  local panel_h = 64 + rows * 24
  local x = (width - panel_w) / 2
  local y = math.max(70, (height - panel_h) / 2)
  box(pass, x, y, panel_w, panel_h, { 0.035, 0.045, 0.065, 0.98 })
  box(pass, x, y, panel_w, 2, { 0.35, 0.62, 0.95, 1 })
  box(pass, x, y + panel_h - 1, panel_w, 1, { 0.2, 0.3, 0.45, 1 })
  text(pass, app.font, "Undo history  (Enter restore · g- / g+ undo/redo)",
    x + 16, y + 12, { 0.8, 0.86, 1, 1 }, 0.78)
  local first = math.max(1, self.history_selected - rows + 1)
  for row = 0, rows - 1 do
    local index = first + row
    local item = self.history_items[index]
    if item == nil then break end
    local row_y = y + 44 + row * 24
    if index == self.history_selected then
      box(pass, x + 8, row_y - 4, panel_w - 16, 22,
        { 0.16, 0.24, 0.38, 1 })
    end
    text(pass, app.font, string.rep("  ", item.depth) ..
      (item.current and "● " or "○ ") .. "#" .. item.node.id .. "  " ..
      item.node.label, x + 18, row_y,
      item.current and { 0.45, 0.85, 1, 1 } or { 0.7, 0.76, 0.9, 1 }, 0.7)
  end
end

function UI:open_stats()
  local notebook = self.app:notebook()
  local values = Format.html_stats(notebook)
  local elapsed, timed = Format.total_elapsed(notebook.cells)
  self.stats = {
    notebook = notebook:title(),
    kernel = notebook.kernel or "lua",
    values = values,
    elapsed = elapsed,
    timed = timed,
  }
  self.show_stats = true
end

function UI:draw_stats(pass, width, height)
  if not self.show_stats or self.stats == nil then return end
  local values = self.stats.values
  local panel_w = math.min(620, width - 60)
  local rows = {
    { "Cells", string.format("%d  (%d code · %d markdown)",
      values.cells, values.code, values.markdown) },
    { "Source", string.format("%d lines  (%d code · %d markdown)",
      values.lines, values.code_lines, values.markdown_lines) },
    { "Prose", string.format("%d words · %d headings · %d wiki links",
      values.words, values.headings, values.links) },
    { "Output", string.format("%d text · %d figure(s) · %d widget(s) · %d error(s)",
      values.outputs, values.figures, values.widgets, values.errors) },
    { "Tags", tostring(values.tags) },
    { "Timing", self.stats.elapsed and
      string.format("%s across %d timed run(s)",
        Format.duration(self.stats.elapsed), self.stats.timed) or
      "no timed runs yet" },
    { "Kernel", self.stats.kernel },
  }
  local panel_h = 70 + #rows * 30
  local x, y = (width - panel_w) / 2, 90
  self.stats_rect = { x = x, y = y, w = panel_w, h = panel_h }
  box(pass, x, y, panel_w, panel_h, { 0.06, 0.07, 0.10, 0.98 })
  text(pass, self.app.font, "Notebook statistics", x + 16, y + 12,
    { 0.9, 0.94, 1, 1 }, 0.82)
  text(pass, self.app.font, self.stats.notebook, x + panel_w - 16, y + 14,
    { 0.55, 0.65, 0.82, 1 }, 0.64, "right")
  for index, row in ipairs(rows) do
    local row_y = y + 48 + (index - 1) * 30
    text(pass, self.app.font, row[1], x + 18, row_y,
      { 0.52, 0.62, 0.8, 1 }, 0.68)
    text(pass, self.app.font, row[2], x + 116, row_y,
      { 0.88, 0.92, 1, 1 }, 0.68)
  end
  text(pass, self.app.font, "Ctrl+Shift+I or Esc closes  ·  click anywhere",
    x + 18, y + panel_h - 22, { 0.48, 0.56, 0.7, 1 }, 0.6)
end

function UI:update(dt)
  if self.app.show_nvim then
    if self.app.nvim_view then self.app.nvim_view:update() end
    return
  end
  if self.nav_repeat == nil then return end
  local key = self.nav_repeat.key
  local down = lovr.system and lovr.system.isKeyDown and
    lovr.system.isKeyDown(key)
  if not down then self.nav_repeat = nil; return end
  if self.nav_repeat.kind == "cell" then
    local alt = lovr.system.isKeyDown("lalt") or
      lovr.system.isKeyDown("ralt")
    if not alt then self.nav_repeat = nil; return end
  end
  local now = lovr.timer.getTime()
  if now < self.nav_repeat.next then return end
  if self.nav_repeat.kind == "line" then
    self.app:notebook():move_line(key == "j" and 1 or -1)
  else
    self.app:notebook():move(key == "j" and 1 or -1)
    self.scroll_to_selected = true
    if self.app.vim_mode then
      self.vim_normal = true
      if self.nav_repeat.kind == "cell" or
         self.nav_repeat.kind == "notebook" then
        self.vim_scope = "notebook"
      end
    end
  end
  self.nav_repeat.next = now + 0.08
end

function UI:open_completion()
  local notebook = self.app:notebook()
  local cell = notebook.cells[notebook.active]
  if cell == nil or cell.kind ~= "code" then return end
  local cursor = cell.cursor or (#cell.source + 1)
  local prefix = LSP.current_word(cell.source, cursor)
  local typed = Types.complete(cell.source, cursor)
  local items, seen = {}, {}
  local function add(label)
    if label and not seen[label] then seen[label] = true; items[#items + 1] = label end
  end
  if typed then
    for _, item in ipairs(typed) do add(item.label) end
  else
    for _, item in ipairs(Types.symbols(cell.source, cursor)) do add(item.label) end
    for _, item in ipairs(LSP.complete_notebook(notebook, cell.source)) do add(item) end
  end
  if prefix ~= "" then
    local filtered = {}
    for _, item in ipairs(items) do
      if item:sub(1, #prefix) == prefix then filtered[#filtered + 1] = item end
    end
    items = filtered
  end
  if #items == 0 then return end
  self.completion = { cell = notebook.active, prefix = prefix, items = items,
    selected = 1 }
end

function UI:apply_completion()
  local completion = self.completion
  if completion == nil then return end
  local cell = self.app:notebook().cells[completion.cell]
  local item = completion.items[completion.selected]
  if cell and item then
    cell.source = cell.source:sub(1, #cell.source - #completion.prefix) .. item
    cell.dirty = true
    self.app.status = "completed " .. item
  end
  self.completion = nil
end

function UI:draw_completion(pass, width, height)
  self.completion_rects = {}
  if self.completion == nil then return end
  local items = self.completion.items
  local visible = math.min(#items, 8)
  local panel_w, row_h = 250, 24
  local panel_h = 12 + visible * row_h
  local x, y = 260, 100
  box(pass, x, y, panel_w, panel_h, { 0.035, 0.045, 0.07, 0.99 })
  for offset = 0, visible - 1 do
    local index = offset + 1
    local row_y = y + 6 + offset * row_h
    if index == self.completion.selected then
      box(pass, x + 5, row_y, panel_w - 10, row_h - 2,
        { 0.16, 0.25, 0.4, 1 })
    end
    text(pass, app.font, items[index], x + 14, row_y + 4,
      { 0.85, 0.9, 1, 1 }, 0.68)
    self.completion_rects[#self.completion_rects + 1] = {
      x = x + 5, y = row_y, w = panel_w - 10, h = row_h - 2, index = index,
    }
  end
end

function UI:search_vim(query)
  self.vim_last_search = query
  if query == "" then return end
  local notebook = self.app:notebook()
  for offset = 1, #notebook.cells do
    local index = ((notebook.active + offset - 2) % #notebook.cells) + 1
    local cell = notebook.cells[index]
    if LSP.find(cell.source, query) then
      notebook:select(index)
      self.scroll_to_selected = true
      self.app.status = "found " .. query .. " in " .. string.format("In [%d]", index)
      return
    end
  end
  self.app.status = "not found: " .. query
end

function UI:run_vim_command(command)
  command = command:gsub("^%s+", ""):gsub("%s+$", "")
  if command == "w" then
    self.app:save()
  elseif command == "q" then
    lovr.event.quit()
  elseif command == "wq" then
    self.app:save()
    lovr.event.quit()
  elseif command == "new" then
    self.app:new_notebook()
  elseif command == "undo" then
    self.app:notebook():undo()
  elseif command == "redo" then
    self.app:notebook():redo()
  elseif command == "history" then
    self:open_history()
  elseif command == "earlier" then
    self.app.status = self.app:notebook():undo() and "earlier" or "start of history"
  elseif command == "later" then
    self.app.status = self.app:notebook():redo() and "later" or "end of history"
  elseif command:match("^%%sr/(.-)/(.-)/g?$") then
    local pattern, replacement = command:match("^%%sr/(.-)/(.-)/g?$")
    local global = command:sub(-1) == "g"
    self.app:notebook():push_undo()
    local total = 0
    for _, cell in ipairs(self.app:notebook().cells) do
      if cell.kind == "code" then
        local source, count = LSP.substitute_pattern(cell.source, pattern,
          replacement, global)
        cell.source = source
        total = total + count
      end
    end
    self.app.status = "notebook pattern substituted " .. total
  elseif command:match("^%%s/(.-)/(.-)/g?$") then
    local old_text, new_text = command:match("^%%s/(.-)/(.-)/g?$")
    local global = command:sub(-1) == "g"
    self.app:notebook():push_undo()
    local total = 0
    for _, cell in ipairs(self.app:notebook().cells) do
      if cell.kind == "code" then
        local source, count = LSP.substitute(cell.source, old_text, new_text,
          global)
        cell.source = source
        total = total + count
      end
    end
    self.app.status = "notebook substituted " .. total
  elseif command:match("^sr/(.-)/(.-)/g?$") then
    local pattern, replacement = command:match("^sr/(.-)/(.-)/g?$")
    local global = command:sub(-1) == "g"
    local cell = self.app:notebook():selected()
    if cell and cell.kind == "code" then
      self.app:notebook():push_undo()
      local source, count = LSP.substitute_pattern(cell.source, pattern,
        replacement, global)
      cell.source = source
      cell.cursor = #source + 1
      self.app.status = "pattern substituted " .. count .. " occurrence(s)"
    end
  elseif command:match("^s/(.-)/(.-)/g?$") then
    local old_text, new_text = command:match("^s/(.-)/(.-)/g?$")
    local global = command:sub(-1) == "g"
    local cell = self.app:notebook():selected()
    if cell and cell.kind == "code" then
      self.app:notebook():push_undo()
      local source, count = LSP.substitute(cell.source, old_text, new_text, global)
      cell.source = source
      cell.cursor = #source + 1
      self.app.status = "substituted " .. count .. " occurrence(s)"
    end
  elseif command:match("^e%s+") then
    self.app:open_path("notebooks/" .. command:gsub("^e%s+", ""))
  else
    self.app.status = "unknown command: " .. command
  end
end

function UI:play_macro()
  local macro = self.vim_last_macro
  if macro == nil or #macro == 0 then return end
  local copy = {}
  for index, key in ipairs(macro) do copy[index] = key end
  self.vim_replaying = true
  for _, key in ipairs(copy) do self:keypressed(key) end
  self.vim_replaying = false
end

function UI:keyreleased(key)
  if self.app.show_nvim and self.app.nvim_view then
    self.app.nvim_view:keyreleased(key)
  end
end

-- `modifiers` is an optional test/smoke seam.  Real input always reads the
-- keyboard state from lovr.system; a table such as { ctrl = true } lets a
-- headless run exercise the same shortcut paths without synthesising keys.
function UI:keypressed(key, modifiers)
  if self.app.show_nvim then
    if self.app.nvim_delete_prompt then
      if key == "return" or key == "y" then
        self.app:confirm_nvim_deletion()
      elseif key == "escape" or key == "n" then
        self.app:cancel_nvim_deletion()
      end
      return
    end
    local alt = lovr.system and lovr.system.isKeyDown and
      (lovr.system.isKeyDown("lalt") or lovr.system.isKeyDown("ralt"))
    if alt and (key == "j" or key == "k") then
      local was_notebook = self.app.nvim_notebook
      local target = self.app:notebook_cell_at_cursor()
      if self.app:hide_nvim(true) == false then return end
      if was_notebook then
        self.app:notebook():select(target)
        self.app:notebook():move(key == "j" and 1 or -1)
        self.app:open_nvim_notebook()
      else
        self.app:notebook():move(key == "j" and 1 or -1)
        self.app:open_nvim()
      end
      return
    end
    if key == "escape" and self.app.nvim_session and
       self.app.nvim_session.grid.mode == "normal" and
       not self.app.nvim_session.grid.popupmenu then
      if self.app.leave_inline_nvim then
        self.app:leave_inline_nvim()
      else
        self.app:hide_nvim(true)
      end
      return
    end
    if key == "f10" then self.app:hide_nvim(true); return end
    if key == "f5" then
      if self.app.nvim_notebook then
        self.app:run_nvim_cell()
      else
        if self.app:hide_nvim(true) == false then return end
        if self.app:notebook():selected().kind == "code" then
          self.app:run()
        else
          self.app.status = "markdown cell selected; not executed"
        end
      end
      return
    end
    if key == "f9" then self.app:hide_nvim(false); return end
    if self.app.nvim_view then self.app.nvim_view:keypressed(key) end
    return
  end
  local notebook = self.app:notebook()
  local function modifier_down(name, left, right)
    if modifiers ~= nil and modifiers[name] ~= nil then
      return modifiers[name] == true
    end
    return lovr.system and lovr.system.isKeyDown and
      (lovr.system.isKeyDown(left) or lovr.system.isKeyDown(right)) or false
  end
  local ctrl_down = modifier_down("ctrl", "lctrl", "rctrl")
  local shift_down = modifier_down("shift", "lshift", "rshift")
  local alt_down = modifier_down("alt", "lalt", "ralt")
  if self.close_prompt then
    if key == "escape" or key == "n" then
      self.close_prompt = nil
    elseif key == "return" or key == "y" then
      local prompt = self.close_prompt
      self.close_prompt = nil
      self.app:close_notebook(prompt.index, true)
    elseif key == "s" then
      local prompt = self.close_prompt
      self.close_prompt = nil
      self.app:save_and_close(prompt.index)
    end
    return
  end
  if self.show_cell_prompt then
    if key == "escape" then
      self.show_cell_prompt = false
    elseif key == "backspace" then
      self.cell_prompt = self.cell_prompt:sub(1, -2)
    elseif key == "return" then
      local target = tonumber(self.cell_prompt)
      local kind = self.cell_prompt_kind
      self.show_cell_prompt = false
      if kind == "line" then
        if target == nil or not self.app:notebook():go_to_line(target) then
          self.app.status = "no line " .. tostring(self.cell_prompt)
        else
          self.scroll_to_selected = true
          self.app.status = "moved to line " .. tostring(target)
        end
      elseif target == nil or not self.app:notebook():select(target) then
        self.app.status = "no cell " .. tostring(self.cell_prompt)
      else
        self.scroll_to_selected = true
        self.app.status = "moved to cell " .. tostring(target)
      end
    end
    return
  end
  if self.show_tree and self.rename_prompt == nil and
     self.folder_prompt == nil and self.confirm_delete == nil then
    if key == "escape" or key == "f2" then
      self.show_tree = false
    elseif key == "backspace" then
      self.tree_query = self.tree_query:sub(1, -2)
      self.tree_selected = 1
      self.tree_offset = 0
    elseif key == "up" then
      self.tree_selected = math.max(1, self.tree_selected - 1)
    elseif key == "down" then
      local count = #self.app:library_items(self.tree_query)
      self.tree_selected = math.min(math.max(1, count),
        self.tree_selected + 1)
    elseif key == "pagedown" then
      local count = #self.app:library_items(self.tree_query)
      self.tree_selected = math.min(math.max(1, count),
        self.tree_selected + TREE_PAGE_ROWS)
    elseif key == "pageup" then
      self.tree_selected = math.max(1,
        self.tree_selected - TREE_PAGE_ROWS)
    elseif key == "home" then
      self.tree_selected = 1
    elseif key == "end" then
      self.tree_selected = math.max(1,
        #self.app:library_items(self.tree_query))
    elseif key == "right" then
      local item = self.app:library_items(self.tree_query)[self.tree_selected]
      if item ~= nil and item.kind == "directory" then
        self.app.tree_expanded[item.path] = true
      end
    elseif key == "left" then
      local item = self.app:library_items(self.tree_query)[self.tree_selected]
      if item ~= nil and item.kind == "directory" then
        self.app.tree_expanded[item.path] = false
      end
    elseif key == "return" then
      self:activate_tree_item(self.tree_selected)
    end
    self.tree_offset = list_offset_for(self.tree_selected,
      #self.app:library_items(self.tree_query), TREE_PAGE_ROWS)
    return
  end
  if self.show_replace then
    if key == "escape" then
      self.show_replace = false
    elseif key == "backspace" then
      if self.replace_phase == "find" then
        self.replace_find = self.replace_find:sub(1, -2)
      else
        self.replace_with = self.replace_with:sub(1, -2)
      end
    elseif alt_down and key == "c" then
      self.replace_case_sensitive = not self.replace_case_sensitive
      self.app.status = self.replace_case_sensitive and
        "replace: case sensitive" or "replace: ignore case"
    elseif alt_down and key == "w" then
      self.replace_whole_word = not self.replace_whole_word
      self.app.status = self.replace_whole_word and
        "replace: whole word" or "replace: substring"
    elseif alt_down and key == "r" then
      self.replace_regex = not self.replace_regex
      self.app.status = self.replace_regex and
        "replace: regex" or "replace: literal"
    elseif alt_down and key == "l" then
      self.replace_cell_only = not self.replace_cell_only
      self.app.status = self.replace_cell_only and
        "replace: current cell" or "replace: whole notebook"
    elseif key == "tab" then
      self.replace_phase = self.replace_phase == "find" and "replace" or "find"
    elseif key == "return" then
      if self.replace_phase == "find" then
        self.replace_phase = "replace"
      else
        local options = search_options(self.replace_case_sensitive,
          self.replace_whole_word, false, self.replace_regex)
        if self.replace_cell_only then
          options.cell = self.app:notebook().active
        end
        local count = self.app:notebook():replace_all(self.replace_find,
          self.replace_with, options)
        self.app.status = count > 0 and ("replaced " .. count .. " occurrence(s)") or
          "no matches"
        self.show_replace = false
      end
    end
    return
  end
  if self.show_stats then
    if key == "escape" or (ctrl_down and key == "i" and shift_down) then
      self.show_stats = false
    end
    return
  end
  if self.show_graph then
    if key == "escape" then self.show_graph = false end
    return
  end
  if self.show_tags then
    if key == "escape" or
       (ctrl_down and key == "t" and not shift_down and not alt_down) then
      self.show_tags = false
    elseif key == "backspace" then
      self.tag_query = self.tag_query:sub(1, -2)
      self.tag_selected = 1
      self.tag_offset = 0
      self:update_tags()
    elseif key == "return" then
      self:jump_to_selected_tag()
    elseif key == "up" then
      self.tag_selected = math.max(1, self.tag_selected - 1)
    elseif key == "down" then
      self.tag_selected = math.min(#self.tag_entries,
        self.tag_selected + 1)
    elseif key == "pageup" then
      self.tag_selected = math.max(1,
        self.tag_selected - TAG_PAGE_ROWS)
    elseif key == "pagedown" then
      self.tag_selected = math.min(#self.tag_entries,
        self.tag_selected + TAG_PAGE_ROWS)
    elseif key == "home" then
      self.tag_selected = 1
    elseif key == "end" then
      self.tag_selected = math.max(1, #self.tag_entries)
    end
    self.tag_offset = list_offset_for(self.tag_selected,
      #self.tag_entries, TAG_PAGE_ROWS)
    return
  end
  if self.show_outline then
    if key == "escape" or key == "f11" then
      self.show_outline = false
    elseif key == "backspace" then
      self.outline_query = self.outline_query:sub(1, -2)
      self.outline_selected = 1
      self.outline_offset = 0
      self:update_outline()
    elseif key == "return" then
      self:jump_to_outline_heading()
    elseif key == "up" then
      self.outline_selected = math.max(1, self.outline_selected - 1)
    elseif key == "down" then
      self.outline_selected = math.min(#self.outline_matches,
        self.outline_selected + 1)
    elseif key == "pageup" then
      self.outline_selected = math.max(1,
        self.outline_selected - OUTLINE_PAGE_ROWS)
    elseif key == "pagedown" then
      self.outline_selected = math.min(#self.outline_matches,
        self.outline_selected + OUTLINE_PAGE_ROWS)
    elseif key == "home" then
      self.outline_selected = 1
    elseif key == "end" then
      self.outline_selected = math.max(1, #self.outline_matches)
    end
    self.outline_offset = list_offset_for(self.outline_selected,
      #self.outline_matches, OUTLINE_PAGE_ROWS)
    return
  end
  if self.show_global_find then
    if key == "escape" then
      self.show_global_find = false
    elseif alt_down and key == "c" then
      self.global_find_case_sensitive = not self.global_find_case_sensitive
      self:update_global_find()
      self.app.status = self.global_find_case_sensitive and
        "global find: case sensitive" or "global find: ignore case"
    elseif alt_down and key == "w" then
      self.global_find_whole_word = not self.global_find_whole_word
      self:update_global_find()
      self.app.status = self.global_find_whole_word and
        "global find: whole word" or "global find: substring"
    elseif alt_down and key == "r" then
      self.global_find_regex = not self.global_find_regex
      self:update_global_find()
      self.app.status = self.global_find_regex and
        "global find: regex" or "global find: literal"
    elseif alt_down and key == "k" then
      self.global_find_kind = next_search_kind(self.global_find_kind)
      self:update_global_find()
      self.app.status = "global find: " ..
        search_kind_label(self.global_find_kind)
    elseif key == "backspace" then
      self.global_find_query = self.global_find_query:sub(1, -2)
      self:update_global_find()
    elseif key == "return" and
           self.global_find_results[self.global_find_selected] then
      self:open_global_result(
        self.global_find_results[self.global_find_selected])
    elseif key == "up" then
      self.global_find_selected = math.max(1,
        self.global_find_selected - 1)
    elseif key == "down" then
      self.global_find_selected = math.min(#self.global_find_results,
        self.global_find_selected + 1)
    elseif key == "pageup" then
      self.global_find_selected = math.max(1,
        self.global_find_selected - SEARCH_PAGE_ROWS)
    elseif key == "pagedown" then
      self.global_find_selected = math.min(#self.global_find_results,
        self.global_find_selected + SEARCH_PAGE_ROWS)
    elseif key == "home" then
      self.global_find_selected = 1
    elseif key == "end" then
      self.global_find_selected = math.max(1, #self.global_find_results)
    end
    self.global_find_offset = search_page_offset(
      self.global_find_selected, #self.global_find_results)
    return
  end
  if self.show_find then
    if key == "escape" then self.show_find = false
    elseif alt_down and key == "c" then
      self.find_case_sensitive = not self.find_case_sensitive
      self:update_find()
      self.app.status = self.find_case_sensitive and
        "find: case sensitive" or "find: ignore case"
    elseif alt_down and key == "w" then
      self.find_whole_word = not self.find_whole_word
      self:update_find()
      self.app.status = self.find_whole_word and
        "find: whole word" or "find: substring"
    elseif alt_down and key == "r" then
      self.find_regex = not self.find_regex
      self:update_find()
      self.app.status = self.find_regex and
        "find: regex" or "find: literal"
    elseif alt_down and key == "l" then
      self.find_cell_only = not self.find_cell_only
      self:update_find()
      self.app.status = self.find_cell_only and
        "find: current cell" or "find: whole notebook"
    elseif alt_down and key == "k" then
      self.find_kind = next_search_kind(self.find_kind)
      self:update_find()
      self.app.status = "find: " .. search_kind_label(self.find_kind)
    elseif key == "backspace" then
      self.find_query = self.find_query:sub(1, -2); self:update_find()
    elseif key == "return" and self.find_results[self.find_selected] then
      self:open_find_result(self.find_results[self.find_selected])
    elseif key == "up" then
      self.find_selected = math.max(1, self.find_selected - 1)
    elseif key == "down" then
      self.find_selected = math.min(#self.find_results,
        self.find_selected + 1)
    elseif key == "pageup" then
      self.find_selected = math.max(1,
        self.find_selected - SEARCH_PAGE_ROWS)
    elseif key == "pagedown" then
      self.find_selected = math.min(#self.find_results,
        self.find_selected + SEARCH_PAGE_ROWS)
    elseif key == "home" then
      self.find_selected = 1
    elseif key == "end" then
      self.find_selected = math.max(1, #self.find_results)
    end
    self.find_offset = search_page_offset(self.find_selected,
      #self.find_results)
    return
  end
  if ctrl_down and key == "/" then
    self.app:toggle_line_comment()
    return
  end
  if ctrl_down and key == "left" then
    notebook:move_word(-1)
    return
  end
  if ctrl_down and key == "right" then
    notebook:move_word(1)
    return
  end
  if ctrl_down and key == "backspace" then
    notebook:delete_word(-1)
    return
  end
  if ctrl_down and key == "delete" then
    notebook:delete_word(1)
    return
  end
  if ctrl_down and not alt_down and key == "home" then
    notebook:cursor_cell_start()
    return
  end
  if ctrl_down and not alt_down and key == "end" then
    notebook:cursor_cell_end()
    return
  end
  if ctrl_down and key == "j" then
    self.app.status = notebook:join_line() and "joined line" or
      "no line to join"
    return
  end
  if ctrl_down and shift_down and key == "d" then
    self.app:duplicate_current_line()
    return
  end
  if ctrl_down and key == "]" then
    self.app:indent_current_line(1)
    return
  end
  if ctrl_down and key == "[" then
    self.app:indent_current_line(-1)
    return
  end
  if ctrl_down and key == "f" and shift_down then
    self:open_global_find(); return
  end
  if ctrl_down and key == "f" then self:open_find(); return end
  if ctrl_down and key == "b" then
    self.app:toggle_markdown_format("**", "**", "bold")
    return
  end
  if ctrl_down and key == "i" and not shift_down then
    self.app:toggle_markdown_format("*", "*", "italic")
    return
  end
  if ctrl_down and shift_down and key == "m" then
    self.app:toggle_markdown_format("`", "`", "inline code")
    return
  end
  if ctrl_down and shift_down and key == "h" then
    self.app:toggle_markdown_format("==", "==", "highlight")
    return
  end
  if ctrl_down and shift_down and key == "x" then
    self.app:toggle_markdown_format("~~", "~~", "strikethrough")
    return
  end
  if ctrl_down and not alt_down and key == "h" then
    self:open_replace(); return
  end
  if ctrl_down and key == "g" and not alt_down then
    self:open_graph(); return
  end
  if ctrl_down and key == "t" and not shift_down and not alt_down then
    self:open_tags(); return
  end
  if ctrl_down and key == "e" and shift_down and not alt_down then
    self:toggle_timing(); return
  end
  if ctrl_down and key == "i" and shift_down then
    self:open_stats(); return
  end
  if ctrl_down and key == "o" and shift_down then
    local notebook = self.app:notebook()
    local expanded = notebook:toggle_output(notebook.active)
    self.app.status = expanded and "expanded output" or "collapsed output"
    return
  end
  if ctrl_down and shift_down and key == "f5" then
    self.app:restart_and_run_all()
    return
  end
  if ctrl_down and shift_down and key == "c" then
    self.app:copy_cell_source()
    return
  end
  if ctrl_down and shift_down and (key == "down" or key == "up") then
    self.app:goto_heading(key == "down" and 1 or -1)
    return
  end
  if ctrl_down and key == "v" then
    self:paste_clipboard()
    return
  end
  if shift_down and key == "return" then
    self.app:run_next()
    return
  end
  if alt_down and not ctrl_down and key == "return" then
    self.app:run_and_insert()
    return
  end
  if ctrl_down and alt_down and key == "r" then
    self.app:clear_and_rerun()
    return
  end
  if ctrl_down and alt_down and key == "return" then
    self.app:run_all_below()
    return
  end
  if ctrl_down and alt_down and key == "up" then
    self.app:run_all_above()
    return
  end
  if ctrl_down and alt_down and key == "c" then
    self.app:copy_cell_output()
    return
  end
  if ctrl_down and alt_down and key == "home" then
    self.app:goto_cell_edge("first")
    return
  end
  if ctrl_down and alt_down and key == "end" then
    self.app:goto_cell_edge("last")
    return
  end
  if ctrl_down and alt_down and key == "e" then
    self.app:goto_error_cell(shift_down and -1 or 1)
    return
  end
  if ctrl_down and alt_down and key == "q" then
    self.app:toggle_markdown_block("quote")
    return
  end
  if ctrl_down and alt_down and key == "u" then
    self.app:toggle_markdown_block("bullet")
    return
  end
  if ctrl_down and alt_down and key == "o" then
    self.app:toggle_markdown_block("ordered")
    return
  end
  if ctrl_down and alt_down and key == "h" then
    self.app:cycle_markdown_heading()
    return
  end
  if ctrl_down and alt_down and key == "x" then
    self.app:clear_cell_output()
    return
  end
  if ctrl_down and alt_down and key == "t" then
    self.app:reopen_closed_notebook()
    return
  end
  if ctrl_down and alt_down and key == "g" then
    self:open_cell_prompt()
    return
  end
  if ctrl_down and alt_down and key == "l" then
    self:open_line_prompt()
    return
  end
  if ctrl_down and alt_down and key == "w" then
    self.app:close_other_notebooks()
    return
  end
  if ctrl_down and alt_down and key == "s" then
    self.app:save_all()
    return
  end
  if ctrl_down and alt_down and key == "k" then
    self.app:restart_all_kernels()
    return
  end
  if ctrl_down and key == "p" then
    self.show_palette = true
    self.palette_query = ""
    self.palette_selected = 1
    self.palette_offset = 0
    return
  end
  if ctrl_down and shift_down and key == "pageup" then
    self.app:move_tab(-1)
    return
  end
  if ctrl_down and shift_down and key == "pagedown" then
    self.app:move_tab(1)
    return
  end
  if alt_down and not ctrl_down and key:match("^%d$") then
    self.app:activate_tab_number(tonumber(key))
    return
  end
  if ctrl_down and key == "tab" then
    local shift = lovr.system and lovr.system.isKeyDown and
      (lovr.system.isKeyDown("lshift") or lovr.system.isKeyDown("rshift"))
    local count = #self.app.notebooks
    local target = self.app.active + (shift and -1 or 1)
    if target < 1 then target = count end
    if target > count then target = 1 end
    self.app:set_tab(target)
    return
  end
  if ctrl_down and key == "w" then
    self:request_close()
    return
  end
  if ctrl_down and key == "k" and not shift_down then
    self.rename_prompt = { kind = "link", value = "https://" }
    return
  end
  if ctrl_down and key == "s" and lovr.system and
     not (lovr.system.isKeyDown("lshift") or lovr.system.isKeyDown("rshift")) then
    self.app:save()
    return
  end
  if ctrl_down and (key == "k") and lovr.system and
     lovr.system.isKeyDown and (lovr.system.isKeyDown("lshift") or
       lovr.system.isKeyDown("rshift")) then
    self.app:restart_kernel()
    return
  end
  if ctrl_down and (key == "=" or key == "+" or key == "-" or
     key == "0") then
    if key == "0" then self.app:set_ui_scale(1)
    elseif key == "-" then self.app:zoom_ui(-0.1)
    else self.app:zoom_ui(0.1) end
    return
  end
  if alt_down and shift_down and key == "home" then
    self.app:move_cell_edge("top")
    return
  end
  if alt_down and shift_down and key == "end" then
    self.app:move_cell_edge("bottom")
    return
  end
  if alt_down and shift_down and key == "j" then
    self.app:goto_code_cell(1)
    return
  end
  if alt_down and shift_down and key == "k" then
    self.app:goto_code_cell(-1)
    return
  end
  if alt_down and shift_down and (key == "up" or key == "down") then
    self.app:shift_current_line(key == "up" and -1 or 1)
    return
  elseif alt_down and (key == "up" or key == "down") then
    self.app:move_cell(key == "up" and -1 or 1)
    return
  elseif alt_down and key == "b" then
    self.app:add_cell("code"); return
  elseif alt_down and key == "a" then
    self.app:add_cell_above("code"); return
  elseif alt_down and key == "m" then
    self.app:add_cell("markdown"); return
  elseif alt_down and key == "x" then
    self.app:delete_cell(); return
  elseif alt_down and key == "d" then
    self.app:duplicate_cell(); return
  elseif alt_down and key == "p" then
    self.app:run_next()
    if self.app.vim_mode then self.vim_normal = true end
    return
  end
  if alt_down and key == "e" then
    if lovr.system and lovr.system.isKeyDown and
       (lovr.system.isKeyDown("lshift") or lovr.system.isKeyDown("rshift")) then
      self.app:open_nvim_notebook()
    else
      self.app:open_nvim()
    end
    return
  end
  if alt_down and key == "t" then
    Theme.set_opacity(Theme.opacity >= 0.999 and 0.82 or 1)
    Theme.save()
    self.app.status = string.format("background opacity %.0f%%",
      Theme.opacity * 100)
    return
  end
  if alt_down and (key == "j" or key == "k") then
    if self.nav_repeat == nil or self.nav_repeat.key ~= key then
      notebook:move(key == "j" and 1 or -1)
      self.scroll_to_selected = true
      if self.app.vim_mode then
        self.vim_normal = true
        self.vim_scope = "notebook"
      end
      self.vim_char_visual = false
      self.nav_repeat = { key = key, kind = "cell",
        next = lovr.timer.getTime() + 0.35 }
    end
    return
  end
  if self.show_history then
    if key == "escape" or key == "q" then
      self.show_history = false
    elseif key == "up" then
      self.history_selected = math.max(1, self.history_selected - 1)
    elseif key == "down" then
      self.history_selected = math.min(#self.history_items,
        self.history_selected + 1)
    elseif key == "return" then
      local item = self.history_items[self.history_selected]
      if item then
        self.app:notebook():restore_history(item.node.id)
        self.show_history = false
        self.app.status = "history restored"
      end
    end
    return
  end
  if self.vim_recording and not self.vim_replaying and key ~= "q" then
    self.vim_recording[#self.vim_recording + 1] = key
  end
  if self.vim_search ~= nil then
    if key == "escape" then
      self.vim_search = nil
    elseif key == "backspace" then
      self.vim_search = self.vim_search:sub(1, -2)
    elseif key == "return" then
      local query = self.vim_search
      self.vim_search = nil
      self:search_vim(query)
    end
    return
  end
  if self.vim_command ~= nil then
    if key == "escape" then
      self.vim_command = nil
    elseif key == "backspace" then
      self.vim_command = self.vim_command:sub(1, -2)
    elseif key == "return" then
      local command = self.vim_command
      self.vim_command = nil
      self:run_vim_command(command)
    end
    return
  end
  if self.vim_search ~= nil then
    self.vim_search = self.vim_search .. value
    return
  end
  if self.vim_command ~= nil then
    self.vim_command = self.vim_command .. value
    return
  end
  if self.symbol_prompt then
    if key == "escape" then
      self.symbol_prompt = nil
    elseif key == "backspace" then
      self.symbol_prompt.value = self.symbol_prompt.value:sub(1, -2)
    elseif key == "return" then
      local prompt = self.symbol_prompt
      self.symbol_prompt = nil
      if prompt.value ~= "" then
        self.app:rename_symbol(prompt.old, prompt.value)
      end
    end
    return
  end
  if self.confirm_delete then
    if key == "return" or key == "y" then
      local path = self.confirm_delete.path
      self.confirm_delete = nil
      self.app:delete_notebook(path)
    elseif key == "escape" or key == "n" then
      self.confirm_delete = nil
    end
    return
  end
  if self.folder_prompt then
    if key == "escape" then
      self.folder_prompt = nil
    elseif key == "backspace" then
      self.folder_prompt.value = self.folder_prompt.value:sub(1, -2)
    elseif key == "return" then
      local prompt = self.folder_prompt
      self.folder_prompt = nil
      self.app:create_folder(prompt.value, prompt.parent)
    end
    return
  end
  if self.rename_prompt then
    if key == "escape" then
      self.rename_prompt = nil
    elseif key == "backspace" then
      self.rename_prompt.value = self.rename_prompt.value:sub(1, -2)
    elseif key == "return" then
      local prompt = self.rename_prompt
      self.rename_prompt = nil
      if prompt.kind == "folder" then
        self.app:rename_folder(prompt.old, prompt.value)
      elseif prompt.kind == "title" then
        self.app:rename_title(prompt.value)
      elseif prompt.kind == "move-notebook" then
        self.app:move_notebook(prompt.old, prompt.value)
      elseif prompt.kind == "new-notebook" then
        self.app:new_notebook(prompt.folder, prompt.value)
      elseif prompt.kind == "link" then
        self.app:insert_markdown_link(prompt.value)
      elseif prompt.kind == "code-language" then
        self.app:insert_markdown_block("code", prompt.value)
      elseif prompt.kind == "open-path" then
        self.app:open_notebook_by_path(prompt.value)
      elseif prompt.kind == "save-path" then
        self.app:save_notebook_as(prompt.value)
      else
        self.app:rename_notebook(prompt.old, prompt.value)
      end
    end
    return
  end
  if key == "u" and lovr.system and lovr.system.isKeyDown and
     (lovr.system.isKeyDown("lctrl") or lovr.system.isKeyDown("rctrl")) and
     (lovr.system.isKeyDown("lshift") or lovr.system.isKeyDown("rshift")) then
    self:open_history(); return
  end
  if key == "r" and lovr.system and lovr.system.isKeyDown and
     (lovr.system.isKeyDown("lctrl") or lovr.system.isKeyDown("rctrl")) and
     (lovr.system.isKeyDown("lshift") or lovr.system.isKeyDown("rshift")) then
    local cell = notebook.cells[notebook.active]
    local word = cell and LSP.current_word(cell.source) or ""
    if word == "" then self.app.status = "no symbol at cursor" else
      self.symbol_prompt = { old = word, value = "" }
    end
    return
  end
  if (key == "1" or key == "2") and lovr.system and lovr.system.isKeyDown and
     (lovr.system.isKeyDown("lctrl") or lovr.system.isKeyDown("rctrl")) then
    self.app:set_cell_kind(key == "1" and "code" or "markdown")
    return
  end
  if key == "u" and lovr.system and lovr.system.isKeyDown and
     (lovr.system.isKeyDown("lctrl") or lovr.system.isKeyDown("rctrl")) and
     (lovr.system.isKeyDown("lshift") or lovr.system.isKeyDown("rshift")) then
    self:open_history(); return
  end
  if key == "r" and lovr.system and lovr.system.isKeyDown and
     (lovr.system.isKeyDown("lctrl") or lovr.system.isKeyDown("rctrl")) then
    self.app.status = self.app:notebook():redo() and "redo" or "nothing to redo"
    return
  end
  if key == "t" and lovr.system and lovr.system.isKeyDown and
     (lovr.system.isKeyDown("lctrl") or lovr.system.isKeyDown("rctrl")) and
     (lovr.system.isKeyDown("lshift") or lovr.system.isKeyDown("rshift")) then
    local mode = Theme.toggle()
    Theme.save()
    self.app.status = mode .. " theme"
    return
  end
  if key == "s" and lovr.system and lovr.system.isKeyDown and
     (lovr.system.isKeyDown("lctrl") or lovr.system.isKeyDown("rctrl")) and
     (lovr.system.isKeyDown("lshift") or lovr.system.isKeyDown("rshift")) then
    self.app.screenshot_requested = true
    self.app.status = "taking screenshot"
    return
  end
  if (key == "d" or key == "u") and lovr.system and lovr.system.isKeyDown and
     (lovr.system.isKeyDown("lctrl") or lovr.system.isKeyDown("rctrl")) then
    local amount = (key == "d" and 1 or -1) * 300
    self.scroll = math.max(0, math.min(self.max_scroll, self.scroll + amount))
    return
  end
  if (key == "r" or key == "z") and lovr.system and lovr.system.isKeyDown and
     (lovr.system.isKeyDown("lctrl") or lovr.system.isKeyDown("rctrl")) then
    local changed = key == "r" and notebook:redo() or notebook:undo()
    self.app.status = changed and (key == "r" and "redo" or "undo") or
      "no history"
    return
  end
  if key == "h" and lovr.system and lovr.system.isKeyDown and
     (lovr.system.isKeyDown("lctrl") or lovr.system.isKeyDown("rctrl")) then
    local cell = notebook.cells[notebook.active]
    local word = cell and LSP.current_word(cell.source) or ""
    local description = LSP.hover(word)
    if description then
      self.hover = { word = word, text = description }
    else
      self.app.status = "no hover for " .. tostring(word)
    end
    return
  elseif key == "g" and lovr.system and lovr.system.isKeyDown and
         (lovr.system.isKeyDown("lctrl") or lovr.system.isKeyDown("rctrl")) then
    local cell = notebook.cells[notebook.active]
    local word = cell and LSP.current_word(cell.source) or ""
    local definition = LSP.find_definition(notebook, word)
    if definition then
      notebook:select(definition.cell)
      self.scroll_to_selected = true
      self.app.status = "definition in " .. string.format("In [%d]:%d",
        definition.cell, definition.line)
    else
      self.app.status = "no definition for " .. tostring(word)
    end
    return
  end
  if self.hover and key == "escape" then
    self.hover = nil
    return
  end
  if self.app.vim_mode and self.vim_normal then
    if self.vim_text_object then
      local operation = self.vim_text_object
      self.vim_text_object = nil
      local delimiters = {
        ['"'] = '"', ["'"] = "'", ["`"] = "`",
        ["("] = ")", [")"] = ")", ["["] = "]", ["]"] = "]",
        ["{"] = "}", ["}"] = "}", ["<"] = ">", [">"] = ">",
      }
      local first, last
      if key == "w" then
        first, last = notebook:word_range(not operation.inner)
      elseif delimiters[key] then
        local close = delimiters[key]
        local open = key
        if key == ")" then open = "("
        elseif key == "]" then open = "["
        elseif key == "}" then open = "{" end
        first, last = notebook:delimiter_range(open, close,
          not operation.inner)
      end
      if first then
        if operation.op == "y" then
          self.vim_char_yank = notebook:selection_text(first, last + 1)
          self.app.status = "yanked " .. #self.vim_char_yank ..
            " character(s)"
        else
          notebook:push_undo()
          notebook:delete_range(first, last + 1)
          if operation.op == "c" then self.vim_normal = false end
          self.app.status = (operation.op == "c" and "change" or "delete") ..
            " object"
        end
      end
      return
    elseif self.vim_pending_mark then
      local operation = self.vim_pending_mark
      self.vim_pending_mark = nil
      if key:match("^[a-z]$") then
        if operation == "set" then
          self.vim_marks[key] = { cell = notebook.active,
            cursor = notebook.cells[notebook.active].cursor }
          self.app.status = "mark " .. key .. " set"
        else
          local mark = self.vim_marks[key]
          if mark then
            notebook:select(mark.cell)
            notebook.cells[mark.cell].cursor = mark.cursor
            self.scroll_to_selected = true
          end
        end
      end
      return
    elseif self.vim_pending then
      local pending = self.vim_pending
      self.vim_pending = nil
      if pending == "g" and key == "g" then
        notebook:select(1); self.scroll_to_selected = true; return
      elseif pending == "Z" and key == "Z" then
        self.app:save(); return
      elseif (pending == ">" or pending == "<") and key == pending then
        local cell = notebook:selected()
        local source = cell.source
        local cursor = cell.cursor or 1
        local line_start = (source:sub(1, cursor - 1):match(".*()\n") or 0) + 1
        notebook:push_undo("indent")
        if pending == ">" then
          cell.source = source:sub(1, line_start - 1) .. "  " ..
            source:sub(line_start)
          cell.cursor = cursor + 2
        else
          local remove = source:sub(line_start, line_start + 1):match("^  ") and 2 or
            (source:sub(line_start, line_start):match("^ ") and 1 or 0)
          cell.source = source:sub(1, line_start - 1) ..
            source:sub(line_start + remove)
          cell.cursor = math.max(line_start, cursor - remove)
        end
        return
      elseif pending == "g" and key == "-" then
        self.app.status = notebook:undo() and "undo" or "nothing to undo"
        return
      elseif pending == "g" and key == "+" then
        self.app.status = notebook:redo() and "redo" or "nothing to redo"
        return
      elseif pending == "d" and key == "d" then
        self.vim_last_change = "dd"
        notebook:delete_cell(notebook.active); return
      elseif pending == "y" and key == "y" then
        self.vim_yank = { notebook:copy_cell(notebook.active) }
        self.vim_registers[self.vim_register] = self.vim_yank
        self.app.status = "yanked current cell to " .. self.vim_register
        return
      elseif (pending == "d" or pending == "c" or pending == "y") and
             key == "i" then
        self.vim_text_object = { op = pending, inner = true }; return
      elseif (pending == "d" or pending == "c" or pending == "y") and
             key == "a" then
        self.vim_text_object = { op = pending, inner = false }; return
      end
    end
    if self.vim_scope == "notebook" and key == "b" then
      self.app:add_cell("code"); return
    elseif self.vim_scope == "notebook" and key == "a" then
      self.app:add_cell_above("code"); return
    elseif self.vim_scope == "notebook" and key == "M" then
      self.app:add_cell("markdown"); return
    end
    if self.vim_scope == "notebook" and
       (key == "+" or key == "=" or key == "-" or key == "0") then
      if key == "0" then self.app:set_ui_scale(1)
      elseif key == "-" then self.app:zoom_ui(-0.1)
      else self.app:zoom_ui(0.1) end
      return
    elseif self.vim_scope == "notebook" and (key == "j" or key == "k") then
      if self.nav_repeat and self.nav_repeat.key == key and
         (self.nav_repeat.kind == "cell" or
          self.nav_repeat.kind == "notebook") then return end
      notebook:move(key == "j" and 1 or -1)
      self.scroll_to_selected = true
      self.nav_repeat = { key = key, kind = "notebook",
        next = lovr.timer.getTime() + 0.35 }
      return
    elseif self.vim_scope == "notebook" and
           (key == "i" or key == "return") then
      local now = lovr.timer and lovr.timer.getTime and lovr.timer.getTime() or 0
      self.suppress_textinput_until = now + 0.15
      if self.app.nvim_default then
        self.app:open_nvim()
        return
      end
      self.vim_scope = "cell"
      self.vim_normal = true
      return
    end
    if key == "q" then
      if self.vim_recording then
        self.vim_macros.a = self.vim_recording
        self.vim_last_macro = self.vim_recording
        self.app.status = "recorded macro"
        self.vim_recording = nil
      else
        self.vim_recording = {}
        self.app.status = "recording macro"
      end
      return
    elseif key == "@" then
      self:play_macro(); return
    elseif key == "m" then
      self.vim_pending_mark = "set"; return
    elseif key == "'" then
      self.vim_pending_mark = "jump"; return
    elseif key == "." and self.vim_last_change then
      if self.vim_last_change == "x" then
        local cell = notebook.cells[notebook.active]
        if cell and cell.kind == "code" then cell.source = cell.source:sub(1, -2) end
      elseif self.vim_last_change == "J" then
        local cell = notebook.cells[notebook.active]
        notebook:push_undo()
        cell.source = cell.source:gsub("%s*\n%s*", " ")
        cell.cursor = #cell.source + 1
      elseif self.vim_last_change == "dd" then
        notebook:delete_cell(notebook.active)
      end
      return
    elseif key == "g" then
      self.vim_pending = "g"; return
    elseif key == "G" then
      notebook:select(#notebook.cells); self.scroll_to_selected = true; return
    elseif key == "0" then
      notebook.cells[notebook.active].cursor = 1; return
    elseif key == "$" then
      local cell = notebook.cells[notebook.active]
      cell.cursor = #cell.source + 1; return
    elseif key == "w" then
      local cell = notebook.cells[notebook.active]
      local rest = cell.source:sub(cell.cursor or 1)
      local offset = rest:find("%f[%w+]%w+")
      if offset then cell.cursor = (cell.cursor or 1) + offset - 1 end
      return
    elseif key == "b" then
      local cell = notebook.cells[notebook.active]
      local before = cell.source:sub(1, (cell.cursor or 1) - 1)
      local start_at = before:match(".*()%f[%w+]%w+")
      if start_at then cell.cursor = start_at end
      return
    elseif key == "J" then
      self.vim_last_change = "J"
      local cell = notebook.cells[notebook.active]
      notebook:push_undo()
      cell.source = cell.source:gsub("%s*\n%s*", " ")
      cell.cursor = #cell.source + 1
      return
    elseif key == "d" and not self.vim_visual then
      self.vim_pending = "d"; return
    elseif key == "c" and not self.vim_visual then
      self.vim_pending = "c"; return
    elseif key == "?" or (key == "/" and lovr.system and
      lovr.system.isKeyDown and
      (lovr.system.isKeyDown("lshift") or
       lovr.system.isKeyDown("rshift"))) then
      self.show_help = not self.show_help
      return
    elseif key == "/" then
      self.vim_search = ""
      return
    elseif key == "n" and self.vim_last_search then
      self:search_vim(self.vim_last_search)
      return
    elseif key == ":" then
      self.vim_command = ""
      return
    elseif key == "v" then
      local cell = notebook.cells[notebook.active]
      if cell.kind == "code" then
        self.vim_char_visual = true
        self.vim_char_anchor = cell.cursor or (#cell.source + 1)
        self.vim_visual = false
      end
      return
    elseif key == "h" then
      notebook:move_cursor(-1); return
    elseif key == "l" then
      notebook:move_cursor(1); return
    elseif self.vim_pending_register then
      if key:match("^[a-z]$") then
        self.vim_register = key
        self.app.status = "register " .. key
      end
      self.vim_pending_register = false
      return
    elseif key == '"' then
      self.vim_pending_register = true
      return
    elseif key == "escape" then
      self.vim_visual = false
      self.vim_anchor = nil
      self.vim_char_visual = false
      self.vim_char_anchor = nil
      if self.vim_scope == "cell" then self.vim_scope = "notebook" end
      return
    elseif key == "V" then
      self.vim_visual = not self.vim_visual
      self.vim_anchor = self.vim_visual and notebook.active or nil
      self.vim_char_visual = false
      return
    elseif key == "y" and self.vim_char_visual then
      self.vim_char_yank = notebook:selection_text(self.vim_char_anchor,
        notebook.cells[notebook.active].cursor)
      self.vim_char_visual = false
      self.vim_char_anchor = nil
      self.app.status = "yanked " .. #self.vim_char_yank .. " character(s)"
      return
    elseif key == "d" and self.vim_char_visual then
      notebook:push_undo()
      notebook:delete_range(self.vim_char_anchor,
        notebook.cells[notebook.active].cursor)
      self.vim_char_visual = false
      self.vim_char_anchor = nil
      return
    elseif key == "p" and not self.vim_char_visual and not self.vim_visual then
      self:run_without_focus()
      return
    elseif key == "p" and self.vim_char_yank and #self.vim_char_yank > 0 then
      notebook:push_undo()
      notebook:insert(self.vim_char_yank)
      return
    elseif key == "y" and self.vim_visual then
      local first = math.min(self.vim_anchor, notebook.active)
      local last = math.max(self.vim_anchor, notebook.active)
      self.vim_yank = {}
      for index = first, last do
        self.vim_yank[#self.vim_yank + 1] = notebook:copy_cell(index)
      end
      self.vim_registers[self.vim_register] = self.vim_yank
      self.vim_visual = false
      self.vim_anchor = nil
      self.app.status = "yanked " .. #self.vim_yank .. " cell(s) to " ..
        self.vim_register
      return
    elseif key == "d" and self.vim_visual then
      local first = math.min(self.vim_anchor, notebook.active)
      local last = math.max(self.vim_anchor, notebook.active)
      for _ = first, last do notebook:delete_cell(first) end
      self.vim_visual = false
      self.vim_anchor = nil
      return
    elseif key == "y" then
      self.vim_pending = "y"; return
    elseif key == "p" and (self.vim_registers[self.vim_register] or
                           self.vim_yank) then
      local cells = self.vim_registers[self.vim_register] or self.vim_yank
      for offset, cell in ipairs(cells) do
        notebook:insert_cell(notebook.active + offset,
          notebook:copy_cell(notebook.active))
        local target = notebook.cells[notebook.active + offset]
        if target then
          for field, value in pairs(cell) do target[field] = value end
        end
      end
      return
    elseif key == "A" or key == "I" then
      local cell = notebook:selected()
      local cursor = cell.cursor or (#cell.source + 1)
      if key == "A" then
        cell.cursor = cell.source:find("\n", cursor, true) or (#cell.source + 1)
      else
        cell.cursor = (cell.source:sub(1, cursor - 1):match(".*()\n") or 0) + 1
      end
      self.vim_normal = false
      return
    elseif key == "D" or key == "C" then
      local cell = notebook:selected()
      local cursor = cell.cursor or (#cell.source + 1)
      local line_end = cell.source:find("\n", cursor, true) or (#cell.source + 1)
      notebook:push_undo("delete to end of line")
      cell.source = cell.source:sub(1, cursor - 1) .. cell.source:sub(line_end)
      if key == "C" then self.vim_normal = false end
      return
    elseif key == "P" and self.vim_char_yank and #self.vim_char_yank > 0 then
      notebook:push_undo("paste before")
      notebook:insert(self.vim_char_yank)
      return
    elseif key == "%" then
      local target = notebook:matching_bracket()
      if target then notebook:selected().cursor = target end
      return
    elseif key == "*" then
      local cell = notebook:selected()
      local word = LSP.current_word(cell.source, cell.cursor)
      if word ~= "" then
        self.vim_last_search = word
        self:search_vim(word)
      end
      return
    elseif key == "Z" then
      self.vim_pending = "Z"; return
    elseif key == ">" or key == "<" then
      self.vim_pending = key; return
    elseif key == "i" or key == "a" or key == "return" then
      self.vim_scope = "cell"
      self.vim_normal = false
      return
    elseif key == "j" then
      if self.nav_repeat and self.nav_repeat.key == "j" then return end
      if not notebook:move_line(1) and notebook:move(1) then
        notebook:selected().cursor = 1
        self.scroll_to_selected = true
      end
      self.nav_repeat = { key = "j", kind = "line",
        next = lovr.timer.getTime() + 0.35 }
      return
    elseif key == "k" then
      if self.nav_repeat and self.nav_repeat.key == "k" then return end
      if not notebook:move_line(-1) and notebook:move(-1) then
        notebook:selected().cursor = #notebook:selected().source + 1
        self.scroll_to_selected = true
      end
      self.nav_repeat = { key = "k", kind = "line",
        next = lovr.timer.getTime() + 0.35 }
      return
    elseif key == "o" then
      notebook:add_cell("code"); self.vim_normal = false
      self.vim_scope = "cell"; return
    elseif key == "O" then
      notebook:add_cell_above("code"); self.vim_normal = false
      self.vim_scope = "cell"; return
    elseif key == "u" then
      self.app.status = notebook:undo() and "undo" or "nothing to undo"
      return
    elseif key == "x" or key == "X" then
      self.vim_last_change = key
      notebook:delete_character(key == "x")
      return
    end
  elseif self.app.vim_mode and key == "escape" then
    self.vim_normal = true
    self.vim_scope = "cell"
    return
  end
  if key == "escape" then
    if self.show_help then self.show_help = false; return end
    if self.show_palette then self.show_palette = false; return end
    if self.show_extensions then self.show_extensions = false; return end
    if self.show_outline then self.show_outline = false; return end
    if self.show_tree then self.show_tree = false; return end
    if self.hover then self.hover = nil; return end
  end
  if self.zen_mode and key == "escape" then
    self.zen_mode = false
    self.scroll = 0
    self.scroll_to_selected = true
    return
  end
  if self.completion then
    if key == "escape" then
      self.completion = nil
      return
    elseif key == "up" then
      self.completion.selected = math.max(1, self.completion.selected - 1)
      return
    elseif key == "down" then
      self.completion.selected = math.min(#self.completion.items,
        self.completion.selected + 1)
      return
    elseif key == "return" or key == "tab" then
      self:apply_completion()
      return
    end
  end
  if key == "space" and lovr.system and lovr.system.isKeyDown and
     (lovr.system.isKeyDown("lctrl") or lovr.system.isKeyDown("rctrl")) then
    self:open_completion()
    return
  end
  if self.show_palette then
    local commands = self:palette_commands()
    if key == "escape" or key == "f1" then
      self.show_palette = false
    elseif key == "backspace" then
      self.palette_query = self.palette_query:sub(1, -2)
      self.palette_selected = 1
    elseif key == "up" then
      self.palette_selected = math.max(1, self.palette_selected - 1)
    elseif key == "down" then
      self.palette_selected = math.min(#commands, self.palette_selected + 1)
    elseif key == "pageup" then
      self.palette_selected = math.max(1,
        self.palette_selected - PALETTE_PAGE_ROWS)
    elseif key == "pagedown" then
      self.palette_selected = math.min(#commands,
        self.palette_selected + PALETTE_PAGE_ROWS)
    elseif key == "home" then
      self.palette_selected = 1
    elseif key == "end" then
      self.palette_selected = math.max(1, #commands)
    elseif key == "return" and commands[self.palette_selected] then
      self:run_palette_command(commands[self.palette_selected].id)
    end
    self.palette_offset = palette_offset_for(self.palette_selected,
      #commands)
    return
  end
  if self.focused_widget then
    local widget = self.focused_widget
    local spec = widget.spec
    if key == "backspace" then
      local text = spec.value or ""
      local cut = #text
      while cut > 1 do
        local byte = text:byte(cut)
        if byte < 0x80 or byte >= 0xC0 then break end
        cut = cut - 1
      end
      spec.value = text:sub(1, cut - 1)
      return
    elseif key == "return" then
      spec._focused = false
      self.focused_widget = nil
      self.app:widget_event(widget.cell, spec,
        { type = "change", value = spec.value or "" })
      return
    elseif key == "escape" then
      spec.value = widget.original
      spec._focused = false
      self.focused_widget = nil
      return
    end
  end
  if key == "f1" then
    self.show_palette = not self.show_palette
    self.palette_query = ""
    self.palette_selected = 1
  elseif key == "f2" then
    if self.show_tree then self.show_tree = false else self:open_tree() end
  elseif key == "f3" then
    self.app.vim_mode = not self.app.vim_mode
    self.vim_normal = self.app.vim_mode
    self.vim_scope = self.app.vim_mode and "notebook" or "insert"
    self.app.status = self.app.vim_mode and "Vim on" or "Vim off"
  elseif key == "f4" then
    self.zen_mode = not self.zen_mode
    self.scroll = 0
    self.scroll_to_selected = true
  elseif key == "f5" then
    self.app:run()
  elseif key == "f6" then
    self.app:save()
  elseif key == "f7" then
    self.app:load()
  elseif key == "f8" then
    local cell = notebook:selected()
    if type(cell.scene) == "string" then
      self.app:reload_extension(cell.scene)
    else
      self.app.status = "no extension in selected cell"
    end
  elseif key == "f9" then
    self.app:reload_user_extensions()
  elseif key == "f10" then
    self.show_extensions = not self.show_extensions
  elseif key == "f11" then
    if self.show_outline then self.show_outline = false
    else self:open_outline() end
  elseif key == "f12" then
    self.show_help = not self.show_help
  elseif key == "tab" then
    if notebook:selected().kind == "code" or
       notebook:selected().kind == "markdown" then
      notebook:insert("  ")
    end
  elseif key == "backspace" then
    notebook:backspace()
  elseif key == "delete" then
    notebook:delete()
  elseif key == "left" then
    notebook:move_cursor(-1)
  elseif key == "right" then
    notebook:move_cursor(1)
  elseif key == "home" then
    notebook:cursor_home()
  elseif key == "end" then
    notebook:cursor_end()
  elseif key == "return" then
    if notebook:selected().kind == "code" or
       notebook:selected().kind == "markdown" then
      notebook:newline()
    end
  elseif key == "up" then
    notebook:move(-1)
  elseif key == "down" then
    notebook:move(1)
  end
end

function UI:set_widget_value(rect, x)
  local spec = rect.spec
  local fraction = (x - rect.track_x) / math.max(1, rect.track_w)
  fraction = math.max(0, math.min(1, fraction))
  local value = spec.min + (spec.max - spec.min) * fraction
  local step = spec.step or 0
  if step > 0 then
    value = math.floor((value - spec.min) / step + 0.5) * step + spec.min
    value = math.max(spec.min, math.min(spec.max, value))
  end
  spec.value = value
end

function UI:handle_widget(rect, cell_index, x, y)
  local spec = rect.spec
  self.app:notebook():select(cell_index)
  self.focused_surface = nil
  self.focused_output_cell = cell_index
  if spec.kind == "button" then
    self.app:widget_event(cell_index, spec, { type = "click" })
  elseif spec.kind == "checkbox" then
    self.app:widget_event(cell_index, spec, { type = "toggle" })
  elseif spec.kind == "select" then
    self.app:widget_event(cell_index, spec, { type = "next" })
  elseif spec.kind == "slider" then
    if rect.track_x and x >= rect.track_x - 8 then
      self.widget_drag = { cell = cell_index, rect = rect }
      self:set_widget_value(rect, x)
    end
  elseif spec.kind == "number" then
    local delta = 0
    if rect.minus and inside(x, y, rect.minus) then delta = -1 end
    if rect.plus and inside(x, y, rect.plus) then delta = 1 end
    if delta ~= 0 then
      spec.value = (spec.value or 0) + delta * (spec.step or 1)
      if spec.min then spec.value = math.max(spec.min, spec.value) end
      if spec.max then spec.value = math.min(spec.max, spec.value) end
      self.app:widget_event(cell_index, spec,
        { type = "change", value = spec.value })
    end
  end
end

function UI:mousepressed(x, y, button)
  if self.app.show_nvim then
    if self.app.nvim_inline and self.nvim_rect and
       not inside(x, y, self.nvim_rect) then
      self.app:leave_inline_nvim()
      self.suppress_nvim_open = true
      return
    end
    if self.app.nvim_view then
      self.app.nvim_view:mousepressed(x, y, button)
    end
    return
  end
  if button ~= 1 then return end
  if self.close_prompt then
    self.close_prompt = nil
    return
  end
  if self.show_stats then
    self.show_stats = false
    return
  end
  for index, rect in pairs(self.heading_rects) do
    if inside(x, y, rect) then
      local collapsed = self.app:notebook():toggle_collapsed(index)
      self.app.status = collapsed and "collapsed heading" or "expanded heading"
      return
    end
  end
  if self.hover then
    self.hover = nil
    return
  end
  if self.show_tree then
    for _, rect in ipairs(self.tree_rects) do
      if inside(x, y, rect) then
        if rect.index ~= nil then self.tree_selected = rect.index end
        if rect.action == "sort" then
          self.app:cycle_tree_sort()
        elseif rect.action == "new" then
          self.rename_prompt = {
            kind = "new-notebook", folder = self:tree_parent_path(),
            value = "untitled",
          }
        elseif rect.action == "rename" then
          self.rename_prompt = {
            old = rect.path,
            value = rect.kind == "directory" and rect.name or
              rect.name:gsub("%.luanb$", ""),
            kind = rect.kind == "directory" and "folder" or "notebook",
          }
        elseif rect.action == "folder" then
          self.folder_prompt = { value = "", parent = self:tree_parent_path() }
        elseif rect.action == "delete" then
          self.confirm_delete = {
            name = rect.name, path = rect.path,
            kind = rect.kind == "directory" and "folder" or "notebook",
          }
        elseif rect.kind == "directory" then
          self.app.tree_expanded[rect.path] =
            not self.app.tree_expanded[rect.path]
        elseif rect.path then
          self.app:open_path(rect.path)
          self.show_tree = false
        end
        return
      end
    end
  end
  if self.completion then
    for _, rect in ipairs(self.completion_rects) do
      if inside(x, y, rect) then
        self.completion.selected = rect.index
        self:apply_completion()
        return
      end
    end
    self.completion = nil
  end
  if self.show_palette then
    for _, rect in ipairs(self.palette_rects) do
      if inside(x, y, rect) then
        self:run_palette_command(rect.id)
        return
      end
    end
    return
  end
  if self.show_graph then
    for _, rect in ipairs(self.graph_rects) do
      if inside(x, y, rect) then
        self.show_graph = false
        self.app:open_title(rect.title)
        return
      end
    end
    return
  end
  if self.show_tags then
    for _, rect in ipairs(self.tag_rects) do
      if inside(x, y, rect) then
        self:open_tag(rect.tag, rect.notebook)
        return
      end
    end
    return
  end
  if self.show_find then
    for _, rect in ipairs(self.find_rects) do
      if inside(x, y, rect) then
        self:open_find_result(self.find_results[rect.index])
        return
      end
    end
    return
  end
  if self.show_global_find then
    for _, rect in ipairs(self.global_find_rects) do
      if inside(x, y, rect) then
        self:open_global_result(self.global_find_results[rect.index])
        return
      end
    end
    return
  end
  if self.show_help then
    self.show_help = false
    return
  end
  if self.show_outline then
    for _, rect in ipairs(self.outline_rects) do
      if inside(x, y, rect) then
        self.app:notebook():select(rect.index)
        self.show_outline = false
        self.app.status = "jumped to heading"
        return
      end
    end
  end
  if self.show_extensions then
    for _, rect in ipairs(self.permission_rects or {}) do
      if inside(x, y, rect) then
        self:toggle_permission(rect.id, rect.permission)
        return
      end
    end
    for _, rect in ipairs(self.extension_rects) do
      if inside(x, y, rect) then
        self:toggle_extension(rect.id)
        return
      end
    end
    return
  end
  for _, rect in ipairs(self.link_rects) do
    if inside(x, y, rect) then
      self.app:open_title(rect.target)
      return
    end
  end
  for _, rect in ipairs(self.task_rects) do
    if inside(x, y, rect) then
      local checked = self.app:notebook():toggle_task(rect.cell, rect.line)
      if checked ~= nil then
        self.app.status = checked and "checked task" or "unchecked task"
        return
      end
    end
  end
  for cell_index, controls in pairs(self.widget_rects) do
    for _, rect in ipairs(controls) do
      if inside(x, y, rect) then
        self:handle_widget(rect, cell_index, x, y)
        return
      end
    end
  end
  if self.focused_widget then
    self.focused_widget.spec._focused = false
    self.focused_widget = nil
  end
  for _, rect in pairs(self.scene_rects) do
    if inside(x, y, rect) then
      self.drag = rect
      self.focused_surface = rect.surface
      self.focused_output_cell = rect.cell._index
      self.app:notebook():select(rect.cell._index)
      rect.cell.cursor = 1
      if self.app.vim_mode then
        self.vim_scope = "cell"
        self.vim_normal = true
        self.vim_pending = nil
        self.vim_text_object = nil
        self.vim_pending_mark = nil
        self.vim_pending_register = false
        self.vim_command = nil
        self.vim_search = nil
      end
      rect.surface:pointer({
        type = "down",
        x = x - rect.x,
        y = y - rect.y,
        dx = 0,
        dy = 0,
      })
      return
    end
  end
  self.focused_surface = nil
  if self.buttons.run and inside(x, y, self.buttons.run) then
    self.app:run()
    return
  end
  if self.buttons.add and inside(x, y, self.buttons.add) then
    self.app:add_cell()
    return
  end
  for index, rect in pairs(self.output_toggle_rects) do
    if inside(x, y, rect) then
      local notebook = self.app:notebook()
      notebook:select(index)
      local expanded = notebook:toggle_output(index)
      self.app.status = expanded and "expanded output" or "collapsed output"
      return
    end
  end
  for index, rect in pairs(self.output_rects) do
    if inside(x, y, rect) then
      local was_active = self.app:notebook().active == index
      local target = self.app:notebook().cells[index]
      if target and target._source_y then
        local line = math.floor((y - target._source_y) / 21) + 1
        local lines = 1
        for _ in (target.source or ""):gmatch("\n") do lines = lines + 1 end
        line = math.max(1, math.min(line, lines))
        local start = 1
        for _ = 1, line - 1 do
          local newline = target.source:find("\n", start, true)
          if newline == nil then break end
          start = newline + 1
        end
        target.cursor = start
      end
      self.app:notebook():select(index)
      if self.app.vim_mode then
        self.vim_scope = "cell"
        self.vim_normal = not was_active
        self.vim_pending = nil
        self.vim_text_object = nil
        self.vim_pending_mark = nil
        self.vim_pending_register = false
        self.vim_command = nil
        self.vim_search = nil
      end
      self.focused_output_cell = index
      self.focused_surface = nil
      self.focused_widget = nil
      return
    end
  end
  for _, tab in ipairs(self.tabs) do
    if inside(x, y, tab) then
      self.app:set_tab(tab.index)
      return
    end
  end
  for index, rect in pairs(self.rects) do
    if inside(x, y, rect) then
      local was_active = self.app:notebook().active == index
      local target = self.app:notebook().cells[index]
      if target and target._source_y then
        local line = math.floor((y - target._source_y) / 21) + 1
        local lines = 1
        for _ in (target.source or ""):gmatch("\n") do lines = lines + 1 end
        line = math.max(1, math.min(line, lines))
        local start = 1
        for _ = 1, line - 1 do
          local newline = target.source:find("\n", start, true)
          if newline == nil then break end
          start = newline + 1
        end
        target.cursor = start
      end
      self.app:notebook():select(index)
      if self.app.vim_mode then
        -- Entering a cell starts in Vim normal mode, matching Neovim.
        self.vim_normal = true
        self.vim_scope = "cell"
        self.vim_pending = nil
        self.vim_text_object = nil
        self.vim_pending_mark = nil
        self.vim_pending_register = false
        self.vim_command = nil
        self.vim_search = nil
      end
      self.focused_output_cell = nil
      self.focused_surface = nil
      self.focused_widget = nil
      if self.suppress_nvim_open then
        self.suppress_nvim_open = false
      elseif self.app.nvim_default and target and
         (target.kind == "code" or target.kind == "markdown") then
        self.app:open_nvim()
      end
      return
    end
  end
end

function UI:mousemoved(x, y, dx, dy)
  if self.app.show_nvim then return end
  if self.widget_drag then
    self:set_widget_value(self.widget_drag.rect, x)
    return
  end
  if self.drag and self.drag.surface then
    local rect = self.drag
    rect.surface:pointer({
      type = "move",
      x = x - rect.x,
      y = y - rect.y,
      dx = dx or 0,
      dy = dy or 0,
    })
  end
end

function UI:mousereleased(x, y, button)
  if self.app.show_nvim then return end
  if button == 1 then
    if self.widget_drag then
      local drag = self.widget_drag
      self.widget_drag = nil
      self.app:widget_event(drag.cell, drag.rect.spec,
        { type = "change", value = drag.rect.spec.value })
      return
    end
    if self.drag and self.drag.surface then
      local rect = self.drag
      rect.surface:pointer({
        type = "up",
        x = x - rect.x,
        y = y - rect.y,
        dx = 0,
        dy = 0,
      })
    end
    self.drag = nil
  end
end

function UI:wheelmoved(dy)
  if self.app.show_nvim then
    if self.app.nvim_view then self.app.nvim_view:wheelmoved(dy) end
    return
  end
  local mx, my = lovr.system.getMousePosition()
  for _, rect in pairs(self.scene_rects) do
    if inside(mx, my, rect) then
      rect.surface:pointer({ type = "wheel", dy = dy })
      return
    end
  end
  self.scroll = math.max(0, math.min(self.max_scroll, self.scroll + dy * 28))
end

return UI
