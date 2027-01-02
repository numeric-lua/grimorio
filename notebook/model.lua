--
-- Notebook document model.  Pure Lua so it can be tested without LÖVR.
--
local Search = require("notebook.search")

local Notebook = {}
Notebook.__index = Notebook
local next_cell_id = 0

local function new_cell_id()
  next_cell_id = next_cell_id + 1
  return string.format("c%04d", next_cell_id)
end

local function cell(kind, source, id)
  return {
    id = id or new_cell_id(),
    kind = kind or "code",
    source = source or "",
    output = "",
    scene = nil,
    running = false,
    error = nil,
    cursor = #(source or "") + 1,
    widgets = {},
    collapsed = false,
    output_expanded = false,
  }
end

function Notebook.new(options)
  options = options or {}
  local self = setmetatable({
    name = options.name or "Untitled",
    cells = options.cells or { cell("code", "") },
    active = 1,
    dirty = false,
    undo_stack = {},
    redo_stack = {},
    history_nodes = {},
    history_current = nil,
    history_sequence = 0,
    history_dirty = false,
    history_pending_label = nil,
  }, Notebook)
  if #self.cells == 0 then
    self.cells[1] = cell("code", "")
  end
  local seen = {}
  for _, item in ipairs(self.cells) do
    if item.id == nil or seen[item.id] then item.id = new_cell_id() end
    seen[item.id] = true
    item.cursor = item.cursor or (#(item.source or "") + 1)
  end
  self.history_root = self:add_history_node(nil, "initial", self:snapshot())
  self.history_current = self.history_root
  return self
end

function Notebook:snapshot()
  local cells = {}
  for index, item in ipairs(self.cells) do
    cells[index] = {
      id = item.id, kind = item.kind, source = item.source, output = item.output,
      scene = item.scene, running = false, error = item.error,
      cursor = item.cursor, widgets = item.widgets,
      collapsed = item.collapsed, output_expanded = item.output_expanded,
      elapsed = item.elapsed,
    }
  end
  return { active = self.active, cells = cells }
end

function Notebook:copy_snapshot(snapshot)
  local cells = {}
  for index, item in ipairs(snapshot.cells) do
    local copy = {}
    for key, value in pairs(item) do copy[key] = value end
    cells[index] = copy
  end
  return { active = snapshot.active, cells = cells }
end

function Notebook:restore(snapshot)
  local copy = self:copy_snapshot(snapshot)
  self.cells = copy.cells
  self.active = copy.active
  self.dirty = true
end

function Notebook:add_history_node(parent, label, snapshot)
  self.history_sequence = self.history_sequence + 1
  local node = {
    id = self.history_sequence,
    parent = parent,
    children = {},
    snapshot = snapshot or self:snapshot(),
    label = label or "edit",
  }
  if parent then
    parent.children[#parent.children + 1] = node
    parent.active_child = node.id
  end
  self.history_nodes[#self.history_nodes + 1] = node
  return node
end

function Notebook:flush_history()
  if self.history_dirty then
    self:checkpoint_history(self.history_pending_label)
  end
end

function Notebook:checkpoint_history(label)
  local node = self:add_history_node(self.history_current,
    label or self.history_pending_label or "edit")
  self.history_current = node
  self.history_dirty = false
  self.history_pending_label = nil
  return node
end

function Notebook:push_undo(label)
  if self.history_dirty then
    self:checkpoint_history(self.history_pending_label)
  end
  self.history_pending_label = label or "edit"
  self.history_dirty = true
end

function Notebook:undo()
  if self.history_dirty then
    self:checkpoint_history(self.history_pending_label)
  end
  local current = self.history_current
  if current == nil or current.parent == nil then return false end
  current.parent.active_child = current.id
  self.history_current = current.parent
  self:restore(current.parent.snapshot)
  self.history_dirty = false
  self.history_pending_label = nil
  return true
end

function Notebook:redo()
  if self.history_dirty then
    self:checkpoint_history(self.history_pending_label)
  end
  local current = self.history_current
  if current == nil or #current.children == 0 then return false end
  local target
  for _, child in ipairs(current.children) do
    if child.id == current.active_child then target = child; break end
  end
  target = target or current.children[#current.children]
  self.history_current = target
  self:restore(target.snapshot)
  self.history_dirty = false
  self.history_pending_label = nil
  return true
end

function Notebook:reset_history()
  self.history_nodes = {}
  self.history_sequence = 0
  self.history_root = self:add_history_node(nil, "initial", self:snapshot())
  self.history_current = self.history_root
  self.history_dirty = false
  self.history_pending_label = nil
end

function Notebook:history_nodes_flat()
  local result = {}
  local function walk(node, depth)
    result[#result + 1] = { node = node, depth = depth,
      current = node == self.history_current }
    for _, child in ipairs(node.children) do walk(child, depth + 1) end
  end
  if self.history_root then walk(self.history_root, 0) end
  return result
end

function Notebook:restore_history(id)
  local target
  for _, node in ipairs(self.history_nodes) do
    if node.id == id then target = node; break end
  end
  if target == nil then return false end
  if target == self.history_current then return true end
  self.history_current = target
  self:restore(target.snapshot)
  self.history_dirty = false
  self.history_pending_label = nil
  return true
end

function Notebook:cell(index)
  return self.cells[index]
end

function Notebook:title()
  for _, cell in ipairs(self.cells) do
    if cell.kind == "markdown" then
      local title = cell.source:match("^%s*#%s+([^\n]+)")
      if title then
        title = title:gsub("%s+#*%s*$", ""):gsub("^%s+", ""):gsub("%s+$", "")
        if title ~= "" then return title end
      end
    end
  end
  return (self.name or "Untitled"):gsub("%.luanb$", "")
end

function Notebook:selected()
  return self.cells[self.active]
end

function Notebook:select(index)
  if type(index) ~= "number" or index < 1 or index > #self.cells then
    return false
  end
  self.active = index
  return true
end

function Notebook:duplicate(index)
  local source = self.cells[index] or self:selected()
  if source == nil then return nil end
  self:push_undo("duplicate cell")
  local copy = {}
  for key, value in pairs(source) do copy[key] = value end
  copy.id = new_cell_id()
  copy.running = false
  table.insert(self.cells, index + 1, copy)
  self.active = index + 1
  self.dirty = true
  return copy
end

function Notebook:set_title(title)
  title = tostring(title or ""):gsub("^%s+", ""):gsub("%s+$", "")
  title = title:gsub("\n.*$", "")
  if title == "" then return false end
  for _, item in ipairs(self.cells) do
    if item.kind == "markdown" then
      local indent = item.source:match("^(%s*)#%s+[^\n]*")
      if indent ~= nil then
        if self:title() == title then return false end
        local newline = item.source:find("\n", 1, true)
        local tail = newline ~= nil and item.source:sub(newline) or ""
        self:push_undo("rename title")
        item.source = indent .. "# " .. title .. tail
        self.dirty = true
        return true
      end
    end
  end
  self:push_undo("rename title")
  local new = cell("markdown", "# " .. title)
  table.insert(self.cells, 1, new)
  self.active = 1
  self.dirty = true
  return true
end

function Notebook:add_cell_above(kind)
  return self:add_cell(kind, math.max(0, (self.active or 1) - 1))
end

function Notebook:set_cell_kind(index, kind)
  local cell = self.cells[index]
  if cell == nil or (kind ~= "code" and kind ~= "markdown") then
    return false
  end
  self:push_undo("change cell kind")
  cell.kind = kind
  cell.output = ""
  cell.scene = nil
  cell.widgets = {}
  cell.error = nil
  self.dirty = true
  return true
end

function Notebook:move_cell_edge(edge)
  if #self.cells <= 1 then return false end
  local index = self.active
  local target = edge == "top" and 1 or #self.cells
  if index == target then return false end
  self:push_undo(edge == "top" and "move cell to top" or "move cell to bottom")
  local item = table.remove(self.cells, index)
  table.insert(self.cells, target, item)
  self.active = target
  self.dirty = true
  return true
end

function Notebook:split_cell()
  local index = self.active
  local item = self.cells[index]
  if item == nil then return false end
  local source = item.source or ""
  local cursor = math.max(1, math.min(#source + 1, item.cursor or 1))
  self:push_undo("split cell")
  item.source = source:sub(1, cursor - 1)
  item.output = ""
  item.scene = nil
  item.widgets = {}
  item.error = nil
  local next_item = cell(item.kind, source:sub(cursor))
  next_item.cursor = 1
  table.insert(self.cells, index + 1, next_item)
  self.active = index + 1
  self.dirty = true
  return true
end

function Notebook:join_cell_with_next()
  local index = self.active
  local item = self.cells[index]
  local next_item = self.cells[index + 1]
  if item == nil or next_item == nil or item.kind ~= next_item.kind then
    return false
  end
  self:push_undo("join cell with next")
  local separator = item.source ~= "" and next_item.source ~= "" and "\n" or ""
  local join_at = #(item.source or "")
  item.source = (item.source or "") .. separator .. (next_item.source or "")
  item.cursor = join_at + #separator + 1
  item.output = ""
  item.scene = nil
  item.widgets = {}
  item.error = nil
  table.remove(self.cells, index + 1)
  self.dirty = true
  return true
end

local function split_markdown_sections(notebook, sections, label)
  local item = notebook:selected()
  if item == nil or item.kind ~= "markdown" then return false end
  local cleaned = {}
  for _, section in ipairs(sections) do
    section = section:gsub("^%s*\n+", ""):gsub("\n+%s*$", "")
    if section ~= "" then cleaned[#cleaned + 1] = section end
  end
  sections = cleaned
  if #sections < 2 then return false end
  notebook:push_undo(label)
  item.source = sections[1]
  item.cursor = #item.source + 1
  item.output = ""
  item.scene = nil
  item.widgets = {}
  item.error = nil
  local index = notebook.active
  for offset = 2, #sections do
    local next_item = cell("markdown", sections[offset])
    next_item.cursor = #next_item.source + 1
    table.insert(notebook.cells, index + offset - 1, next_item)
  end
  notebook.dirty = true
  return true
end

function Notebook:join_cell_with_previous()
  local index = self.active
  local item = self.cells[index]
  local previous = self.cells[index - 1]
  if item == nil or previous == nil or item.kind ~= previous.kind then
    return false
  end
  self:push_undo("join cell with previous")
  local separator = previous.source ~= "" and item.source ~= "" and "\n" or ""
  previous.source = (previous.source or "") .. separator .. (item.source or "")
  previous.cursor = #previous.source + 1
  previous.output = ""
  previous.scene = nil
  previous.widgets = {}
  previous.error = nil
  table.remove(self.cells, index)
  self.active = index - 1
  self.dirty = true
  return true
end

function Notebook:join_adjacent_cells()
  local index = self.active
  local item = self.cells[index]
  if item == nil then return false end
  local first, last = index, index
  while self.cells[first - 1] ~= nil and
    self.cells[first - 1].kind == item.kind do first = first - 1 end
  while self.cells[last + 1] ~= nil and
    self.cells[last + 1].kind == item.kind do last = last + 1 end
  if first == last then return false end
  self:push_undo("join adjacent cells")
  local parts = {}
  for position = first, last do
    local source = self.cells[position].source or ""
    if source ~= "" then parts[#parts + 1] = source end
  end
  item = self.cells[first]
  item.source = table.concat(parts, "\n")
  item.cursor = #item.source + 1
  item.output = ""
  item.scene = nil
  item.widgets = {}
  item.error = nil
  for position = last, first + 1, -1 do table.remove(self.cells, position) end
  self.active = first
  self.dirty = true
  return true
end

function Notebook:split_markdown_blank_lines()
  local item = self:selected()
  if item == nil or item.kind ~= "markdown" then return false end
  local sections, current = {}, {}
  for line in ((item.source or "") .. "\n"):gmatch("(.-)\n") do
    if line:match("^%s*$") then
      if #current > 0 then
        sections[#sections + 1] = table.concat(current, "\n")
        current = {}
      end
    else
      current[#current + 1] = line
    end
  end
  if #current > 0 then
    sections[#sections + 1] = table.concat(current, "\n")
  end
  return split_markdown_sections(self, sections, "split at blank lines")
end

function Notebook:split_markdown_headings()
  local item = self:selected()
  if item == nil or item.kind ~= "markdown" then return false end
  local sections, current = {}, {}
  for line in ((item.source or "") .. "\n"):gmatch("(.-)\n") do
    if line:match("^%s*#+%s+") and #current > 0 then
      sections[#sections + 1] = table.concat(current, "\n")
      current = {}
    end
    current[#current + 1] = line
  end
  if #current > 0 then
    sections[#sections + 1] = table.concat(current, "\n")
  end
  return split_markdown_sections(self, sections, "split at headings")
end

function Notebook:split_markdown_rules()
  local item = self:selected()
  if item == nil or item.kind ~= "markdown" then return false end
  local sections, current = {}, {}
  for line in ((item.source or "") .. "\n"):gmatch("(.-)\n") do
    local rule = line:match("^%s*%-%-%-+%s*$") or
      line:match("^%s*%*%*%*+%s*$") or line:match("^%s*___+%s*$")
    if rule then
      if #current > 0 then
        sections[#sections + 1] = table.concat(current, "\n")
        current = {}
      end
    else
      current[#current + 1] = line
    end
  end
  if #current > 0 then
    sections[#sections + 1] = table.concat(current, "\n")
  end
  return split_markdown_sections(self, sections, "split at rules")
end

local function markdown_block_kind(line, kind, active)
  if kind == "blockquote" then
    return line:match("^%s*>") ~= nil
  elseif kind == "list" then
    return line:match("^%s*[-*+]%s+") ~= nil or
      line:match("^%s*%d+[%.%)]%s+") ~= nil
  elseif kind == "table" then
    return line:match("^%s*|") ~= nil
  elseif kind == "callout" then
    if active then return line:match("^%s*>") ~= nil end
    return line:match("^%s*>%s*%[!") ~= nil
  end
  return false
end

function Notebook:split_markdown_block(kind)
  local item = self:selected()
  if item == nil or item.kind ~= "markdown" then return false end
  local sections, current = {}, {}
  local was_block, in_fence, active = false, false, false
  for line in ((item.source or "") .. "\n"):gmatch("(.-)\n") do
    local inside
    if kind == "fence" then
      if line:match("^%s*```") or line:match("^%s*~~~") then
        inside = true
        in_fence = not in_fence
      else
        inside = in_fence
      end
    else
      inside = markdown_block_kind(line, kind, active)
      active = inside
    end
    if inside ~= was_block then
      if #current > 0 then
        sections[#sections + 1] = table.concat(current, "\n")
        current = {}
      end
      was_block = inside
    end
    current[#current + 1] = line
  end
  if #current > 0 then
    sections[#sections + 1] = table.concat(current, "\n")
  end
  return split_markdown_sections(self, sections, "split at " .. kind)
end

function Notebook:split_markdown_blockquotes()
  return self:split_markdown_block("blockquote")
end

function Notebook:split_markdown_lists()
  return self:split_markdown_block("list")
end

function Notebook:split_markdown_tables()
  return self:split_markdown_block("table")
end

function Notebook:split_markdown_fences()
  return self:split_markdown_block("fence")
end

function Notebook:split_markdown_callouts()
  return self:split_markdown_block("callout")
end

function Notebook:goto_cell_edge(edge)
  local target = edge == "first" and 1 or #self.cells
  if self.cells[target] == nil or self.active == target then return false end
  self.active = target
  return true
end

function Notebook:goto_kind_edge(kind, edge)
  if kind ~= "code" and kind ~= "markdown" then return false end
  local index = edge == "first" and 1 or #self.cells
  local step = edge == "first" and 1 or -1
  while index >= 1 and index <= #self.cells do
    if self.cells[index].kind == kind then
      if self.active == index then return false end
      self.active = index
      return true
    end
    index = index + step
  end
  return false
end

function Notebook:goto_error_cell(delta)
  if delta ~= 1 and delta ~= -1 then return false end
  local index = self.active + delta
  while index >= 1 and index <= #self.cells do
    local item = self.cells[index]
    if item.error ~= nil and item.error ~= "" then
      self.active = index
      return true
    end
    index = index + delta
  end
  return false
end

local function line_offsets(source)
  local offsets = { 1 }
  for position = 1, #source do
    if source:sub(position, position) == "\n" then
      offsets[#offsets + 1] = position + 1
    end
  end
  return offsets
end

local function task_line_done(line)
  local check = line:match("^%s*[-*+]%s+%[([ xX])%]%s+")
  if check == nil then return nil end
  return check ~= " "
end

function Notebook:goto_task_item(done, delta)
  if delta ~= 1 and delta ~= -1 then return false end
  local index = self.active
  local cell = self.cells[index]
  if cell == nil then return false end
  local source = cell.source or ""
  local cursor = math.max(1, math.min(#source + 1, cell.cursor or 1))
  local current_line = select(2, source:sub(1, cursor - 1):gsub("\n", "")) + 1
  local last = delta > 0 and #self.cells or 1
  for cell_index = index, last, delta do
    local item = self.cells[cell_index]
    if item ~= nil then
      local text = item.source or ""
      local offsets = line_offsets(text)
      local first_line = cell_index == index and
        (delta > 0 and current_line + 1 or current_line - 1) or
        (delta > 0 and 1 or #offsets)
      local final_line = delta > 0 and #offsets or 1
      for line_index = first_line, final_line, delta do
        local start = offsets[line_index]
        if start ~= nil then
          local stop = offsets[line_index + 1]
          local line = text:sub(start, (stop or (#text + 1)) - 1)
          local state = task_line_done(line)
          if state ~= nil and (done == nil or state == done) then
            self.active = cell_index
            item.cursor = start
            return true
          end
        end
      end
    end
  end
  return false
end

function Notebook:cursor_position()
  local cell = self:selected()
  if cell == nil then return nil end
  local source = cell.source or ""
  local cursor = math.max(1, math.min(#source + 1, cell.cursor or 1))
  local before = source:sub(1, cursor - 1)
  local line = select(2, before:gsub("\n", "")) + 1
  local last_newline = before:match(".*()\n") or 0
  local line_start = last_newline + 1
  local line_end = source:find("\n", line_start, true)
  local text = source:sub(line_start, (line_end or (#source + 1)) - 1)
  return line, cursor - last_newline, text
end

function Notebook:cell_word_count()
  local cell = self:selected()
  if cell == nil then return 0 end
  return select(2, (cell.source or ""):gsub("%S+", ""))
end

function Notebook:cell_line_count()
  local cell = self:selected()
  if cell == nil then return 0 end
  local source = cell.source or ""
  if source == "" then return 0 end
  return select(2, source:gsub("\n", "")) + 1
end

function Notebook:goto_content_cell(kind, delta)
  if delta ~= 1 and delta ~= -1 then return false end
  local index = self.active + delta
  while index >= 1 and index <= #self.cells do
    local item = self.cells[index]
    local match
    if kind == "output" then
      match = item.error ~= nil and item.error ~= "" or
        item.output ~= nil and item.output ~= ""
    elseif kind == "scene" then
      match = item.scene ~= nil
    elseif kind == "widgets" then
      match = item.widgets ~= nil and #item.widgets > 0
    elseif kind == "markdown" then
      match = item.kind == "markdown"
    elseif kind == "long-output" then
      if item.output ~= nil and item.output ~= "" then
        local lines = select(2, item.output:gsub("\n", ""))
        match = lines + 1 > 6
      end
    elseif kind == "running" then
      match = item.running == true
    end
    if match then
      self.active = index
      return true
    end
    index = index + delta
  end
  return false
end

function Notebook:goto_code_cell(delta)
  if delta ~= 1 and delta ~= -1 then return false end
  local index = self.active + delta
  while index >= 1 and index <= #self.cells do
    if self.cells[index].kind == "code" then
      self.active = index
      return true
    end
    index = index + delta
  end
  return false
end

function Notebook:delete_cell(index)
  if self.cells[index] == nil or #self.cells <= 1 then return false end
  self:push_undo("delete cell")
  table.remove(self.cells, index)
  self.active = math.max(1, math.min(self.active, #self.cells))
  self.dirty = true
  return true
end

function Notebook:insert_cell(index, cell)
  self:push_undo("insert cell")
  table.insert(self.cells, index, cell)
  self.active = index
  self.dirty = true
  return cell
end

function Notebook:copy_cell(index)
  local cell = self.cells[index]
  if cell == nil then return nil end
  return {
    id = new_cell_id(),
    kind = cell.kind,
    source = cell.source,
    output = "",
    scene = nil,
    widgets = {},
    collapsed = false,
    running = false,
  }
end

function Notebook:new_cell(kind, source)
  return cell(kind or "code", source or "")
end

local function is_word_byte(byte)
  return byte ~= nil and ((byte >= 48 and byte <= 57) or
    (byte >= 65 and byte <= 90) or (byte >= 97 and byte <= 122) or byte == 95)
end

local function word_boundary(source, cursor, delta)
  if delta > 0 then
    local position = math.max(1, math.min(#source + 1, cursor))
    while position <= #source and is_word_byte(source:byte(position)) do
      position = position + 1
    end
    while position <= #source and not is_word_byte(source:byte(position)) do
      position = position + 1
    end
    return position
  end
  local position = math.min(#source, cursor - 1)
  while position >= 1 and not is_word_byte(source:byte(position)) do
    position = position - 1
  end
  while position >= 1 and is_word_byte(source:byte(position)) do
    position = position - 1
  end
  return position + 1
end

local function line_bounds(source, cursor)
  local before = source:sub(1, math.max(0, cursor - 1))
  local last_newline = before:match(".*()\n")
  local start = (last_newline or 0) + 1
  local stop = source:find("\n", start, true)
  stop = (stop and stop - 1) or #source
  return start, stop
end

local function line_index(source, start)
  local index = 1
  for _ in source:sub(1, start - 1):gmatch("\n") do index = index + 1 end
  return index
end

function Notebook:add_cell(kind, after_index)
  self:push_undo("add cell")
  local index = (after_index or self.active or #self.cells) + 1
  index = math.max(1, math.min(#self.cells + 1, index))
  table.insert(self.cells, index, cell(kind or "code", ""))
  self.active = index
  self.dirty = true
  return self.cells[index]
end

function Notebook:move(delta)
  local target = self.active + delta
  if target >= 1 and target <= #self.cells then
    self.active = target
    return true
  end
  return false
end

function Notebook:selection_text(anchor, cursor)
  local first = math.min(anchor or 1, cursor or 1)
  local last = math.max(anchor or 1, cursor or 1)
  return self:selected().source:sub(first, last - 1)
end

function Notebook:matching_bracket(position)
  local source = self:selected().source
  position = position or self:selected().cursor or 1
  local pairs = { ["("] = ")", ["["] = "]", ["{"] = "}", [")"] = "(",
    ["]"] = "[", ["}"] = "{" }
  local char = source:sub(position, position)
  if char == "" or pairs[char] == nil then
    local line_start = (source:sub(1, position - 1):match(".*()\n") or 0) + 1
    local line_end = source:find("\n", position, true) or (#source + 1)
    local found = source:find("[%(%[%{%)%]%}]", position, false)
    if found == nil or found >= line_end then
      found = source:find("[%(%[%{%)%]%}]", line_start)
    end
    if found == nil or found >= line_end then return nil end
    position = found
    char = source:sub(position, position)
  end
  local target = pairs[char]
  local opening = char == "(" or char == "[" or char == "{"
  local depth = 0
  local step = opening and 1 or -1
  local index = position
  while index >= 1 and index <= #source do
    local current = source:sub(index, index)
    if current == char then depth = depth + 1
    elseif current == target then
      depth = depth - 1
      if depth == 0 then return index end
    end
    index = index + step
  end
  return nil
end

function Notebook:word_range(around)
  local cell = self:selected()
  if cell == nil then return nil end
  local source = cell.source
  local function word_at(position)
    local char = source:sub(position, position)
    return char ~= "" and char:match("[%w_]") ~= nil
  end
  local position = math.min(cell.cursor or 1, #source)
  if position < 1 then return nil end
  if not word_at(position) then
    while position <= #source and not word_at(position) do
      position = position + 1
    end
    if position > #source then
      position = math.min(cell.cursor or 1, #source)
      while position >= 1 and not word_at(position) do
        position = position - 1
      end
    end
  end
  if position < 1 or not word_at(position) then return nil end
  local first, last = position, position
  while first > 1 and word_at(first - 1) do first = first - 1 end
  while last < #source and word_at(last + 1) do last = last + 1 end
  if around then
    while last < #source and source:sub(last + 1, last + 1):match("%s") do
      last = last + 1
    end
  end
  return first, last
end

function Notebook:delimiter_range(open, close, around)
  local cell = self:selected()
  if cell == nil then return nil end
  local source = cell.source
  local cursor = cell.cursor or 1
  if open == '"' or open == "'" or open == "`" then
    local line_start = (source:sub(1, cursor - 1):match(".*()\n") or 0) + 1
    local line_end = source:find("\n", cursor, true) or (#source + 1)
    local opening
    local best
    local index = line_start
    while index < line_end do
      local char = source:sub(index, index)
      if char == open then
        local escaped = index > 1 and source:sub(index - 1, index - 1) == "\\"
        if not escaped then
          if opening == nil then
            opening = index
          else
            if opening <= cursor and cursor <= index then
              best = { opening, index }
            end
            opening = nil
          end
        end
      end
      index = index + 1
    end
    if best == nil then return nil end
    if around then return best[1], best[2] end
    return best[1] + 1, best[2] - 1
  end
  local pairs = { ["("] = ")", ["["] = "]", ["{"] = "}", ["<"] = ">" }
  if pairs[open] ~= close then return nil end
  local stack = {}
  local best
  local index = 1
  while index <= #source do
    local char = source:sub(index, index)
    if char == open then
      stack[#stack + 1] = index
    elseif char == close and #stack > 0 then
      local start = table.remove(stack)
      if start <= cursor and cursor <= index then
        if best == nil or start > best[1] then best = { start, index } end
      end
    end
    index = index + 1
  end
  if best == nil then return nil end
  if around then return best[1], best[2] end
  return best[1] + 1, best[2] - 1
end

function Notebook:delete_range(anchor, cursor)
  local first = math.min(anchor or 1, cursor or 1)
  local last = math.max(anchor or 1, cursor or 1)
  local cell = self:selected()
  cell.source = cell.source:sub(1, first - 1) .. cell.source:sub(last)
  cell.cursor = first
  self.dirty = true
end

function Notebook:insert(text)
  self:push_undo("insert text")
  local current = self:selected()
  if current.kind ~= "code" and current.kind ~= "markdown" then return end
  local cursor = current.cursor or (#current.source + 1)
  current.source = current.source:sub(1, cursor - 1) .. text ..
    current.source:sub(cursor)
  current.cursor = cursor + #text
  self.dirty = true
end

local function previous_start(text, cursor)
  local position = cursor - 1
  if position < 1 then return nil end
  while position > 1 do
    local byte = text:byte(position)
    if byte < 0x80 or byte >= 0xC0 then break end
    position = position - 1
  end
  return position
end

local function next_end(text, cursor)
  if cursor > #text then return #text + 1 end
  local position = cursor + 1
  while position <= #text do
    local byte = text:byte(position)
    if byte < 0x80 or byte >= 0xC0 then break end
    position = position + 1
  end
  return position
end

function Notebook:backspace()
  self:push_undo("backspace")
  local current = self:selected()
  if current.kind ~= "code" and current.kind ~= "markdown" then return end
  local cursor = current.cursor or (#current.source + 1)
  local start = previous_start(current.source, cursor)
  if start == nil then return end
  current.source = current.source:sub(1, start - 1) .. current.source:sub(cursor)
  current.cursor = start
  self.dirty = true
end

function Notebook:delete()
  local current = self:selected()
  if current.kind ~= "code" and current.kind ~= "markdown" then return end
  local cursor = current.cursor or (#current.source + 1)
  if cursor > #current.source then return end
  local finish = next_end(current.source, cursor)
  current.source = current.source:sub(1, cursor - 1) ..
    current.source:sub(finish)
  current.cursor = cursor
  self.dirty = true
end

function Notebook:delete_character(forward)
  local cell = self:selected()
  if cell == nil then return false end
  local source = cell.source or ""
  local cursor = math.max(1, math.min(cell.cursor or 1, #source + 1))
  local position = forward and cursor or cursor - 1
  if position < 1 or position > #source then return false end
  self:push_undo(forward and "delete character" or "delete previous character")
  cell.source = source:sub(1, position - 1) .. source:sub(position + 1)
  cell.cursor = math.min(position, #cell.source + 1)
  return true
end

function Notebook:move_line(delta)
  local cell = self:selected()
  if cell == nil then return false end
  local source = cell.source
  local cursor = cell.cursor or (#source + 1)
  local before = source:sub(1, cursor - 1)
  local line = select(2, before:gsub("\n", ""))
  local last_newline = before:match(".*()\n") or 0
  local column = cursor - last_newline - 1
  local target = line + delta
  local total_lines = select(2, source:gsub("\n", "")) + 1
  if target < 0 or target >= total_lines then return false end
  local line_start = 1
  for _ = 1, target do
    local newline = source:find("\n", line_start, true)
    if newline == nil then return false end
    line_start = newline + 1
  end
  local line_end = source:find("\n", line_start, true) or (#source + 1)
  cell.cursor = math.min(line_start + column, line_end)
  return true
end

function Notebook:shift_line(delta)
  if delta ~= 1 and delta ~= -1 then return false end
  local cell = self:selected()
  if cell == nil or (cell.kind ~= "code" and cell.kind ~= "markdown") then
    return false
  end
  local source = cell.source or ""
  local cursor = cell.cursor or (#source + 1)
  local start = line_bounds(source, cursor)
  local current = line_index(source, start)
  local target = current + delta
  local lines = {}
  for line in (source .. "\n"):gmatch("(.-)\n") do lines[#lines + 1] = line end
  if target < 1 or target > #lines then return false end
  local offset = cursor - start
  self:push_undo("move line")
  lines[current], lines[target] = lines[target], lines[current]
  cell.source = table.concat(lines, "\n")
  local new_start = 1
  for index = 1, target - 1 do new_start = new_start + #lines[index] + 1 end
  cell.cursor = math.min(#cell.source + 1, new_start + offset)
  self.dirty = true
  return true
end

function Notebook:duplicate_line()
  local cell = self:selected()
  if cell == nil or (cell.kind ~= "code" and cell.kind ~= "markdown") then
    return false
  end
  local source = cell.source or ""
  local cursor = cell.cursor or (#source + 1)
  local start, stop = line_bounds(source, cursor)
  local text = source:sub(start, stop)
  self:push_undo("duplicate line")
  cell.source = source:sub(1, stop) .. "\n" .. text .. source:sub(stop + 1)
  cell.cursor = math.min(#cell.source + 1, stop + 2 + (cursor - start))
  self.dirty = true
  return true
end

function Notebook:duplicate_line_above()
  local cell = self:selected()
  if cell == nil or (cell.kind ~= "code" and cell.kind ~= "markdown") then
    return false
  end
  local source = cell.source or ""
  local cursor = cell.cursor or (#source + 1)
  local start, stop = line_bounds(source, cursor)
  local text = source:sub(start, stop)
  self:push_undo("duplicate line above")
  cell.source = source:sub(1, start - 1) .. text .. "\n" .. source:sub(start)
  cell.cursor = math.min(#cell.source + 1, cursor + #text + 1)
  self.dirty = true
  return true
end

function Notebook:delete_current_line()
  local cell = self:selected()
  if cell == nil or (cell.kind ~= "code" and cell.kind ~= "markdown") then
    return false
  end
  local source = cell.source or ""
  local cursor = cell.cursor or (#source + 1)
  local start, stop = line_bounds(source, cursor)
  self:push_undo("delete line")
  if stop < #source then
    cell.source = source:sub(1, start - 1) .. source:sub(stop + 2)
    cell.cursor = math.min(#cell.source + 1, start)
  elseif start > 1 then
    cell.source = source:sub(1, start - 2)
    cell.cursor = math.min(#cell.source + 1, start - 1)
  else
    cell.source = ""
    cell.cursor = 1
  end
  self.dirty = true
  return true
end

function Notebook:join_line_with_previous()
  local cell = self:selected()
  if cell == nil or (cell.kind ~= "code" and cell.kind ~= "markdown") then
    return false
  end
  local source = cell.source or ""
  local cursor = cell.cursor or (#source + 1)
  local start, stop = line_bounds(source, cursor)
  if start <= 1 then return false end
  local previous_end = start - 2
  local previous_start = 1
  local found = source:sub(1, previous_end):match(".*()\n")
  if found ~= nil then previous_start = found + 1 end
  local previous = source:sub(previous_start, previous_end)
  local current = source:sub(start, stop)
  local separator = previous ~= "" and current ~= "" and " " or ""
  local join_at = #previous
  self:push_undo("join line with previous")
  cell.source = source:sub(1, previous_start - 1) .. previous .. separator ..
    current .. source:sub(stop + 1)
  cell.cursor = math.min(#cell.source + 1,
    previous_start + join_at + #separator + 1)
  self.dirty = true
  return true
end

function Notebook:insert_blank_line_above()
  local cell = self:selected()
  if cell == nil or (cell.kind ~= "code" and cell.kind ~= "markdown") then
    return false
  end
  local source = cell.source or ""
  local cursor = cell.cursor or (#source + 1)
  local start = line_bounds(source, cursor)
  self:push_undo("insert blank line above")
  cell.source = source:sub(1, start - 1) .. "\n" .. source:sub(start)
  cell.cursor = math.min(#cell.source + 1, cursor + 1)
  self.dirty = true
  return true
end

function Notebook:insert_blank_line_below()
  local cell = self:selected()
  if cell == nil or (cell.kind ~= "code" and cell.kind ~= "markdown") then
    return false
  end
  local source = cell.source or ""
  local cursor = cell.cursor or (#source + 1)
  local _, stop = line_bounds(source, cursor)
  self:push_undo("insert blank line below")
  cell.source = source:sub(1, stop) .. "\n" .. source:sub(stop + 1)
  cell.cursor = math.min(#cell.source + 1, stop + 2)
  self.dirty = true
  return true
end

function Notebook:toggle_comment()
  local cell = self:selected()
  if cell == nil or cell.kind ~= "code" then return false end
  local source = cell.source or ""
  local cursor = cell.cursor or (#source + 1)
  local start, stop = line_bounds(source, cursor)
  local line = source:sub(start, stop)
  local indent, rest = line:match("^(%s*)(.*)$")
  if rest == "" then return false end
  local replacement
  if rest:match("^%-%-") then
    replacement = indent .. rest:gsub("^%-%-%s?", "", 1)
  else
    replacement = indent .. "-- " .. rest
  end
  local delta = #replacement - #line
  self:push_undo("toggle line comment")
  cell.source = source:sub(1, start - 1) .. replacement .. source:sub(stop + 1)
  if cursor > start + #indent then
    cell.cursor = math.max(start + #indent,
      math.min(#cell.source + 1, cursor + delta))
  end
  self.dirty = true
  return true
end

function Notebook:indent_line(delta)
  if delta ~= 1 and delta ~= -1 then return false end
  local cell = self:selected()
  if cell == nil or (cell.kind ~= "code" and cell.kind ~= "markdown") then
    return false
  end
  local source = cell.source or ""
  local cursor = cell.cursor or (#source + 1)
  local start, stop = line_bounds(source, cursor)
  local line = source:sub(start, stop)
  local replacement, shift
  if delta > 0 then
    replacement = "  " .. line
    shift = 2
  else
    local indent, rest = line:match("^(\t+)(.*)$")
    if indent ~= nil then
      replacement = indent:sub(2) .. rest
      shift = -1
    else
      indent, rest = line:match("^(  )(.*)$")
      if indent == nil then indent, rest = line:match("^( )(.*)$") end
      if indent == nil then return false end
      replacement = rest
      shift = -#indent
    end
  end
  self:push_undo(delta > 0 and "indent line" or "outdent line")
  cell.source = source:sub(1, start - 1) .. replacement .. source:sub(stop + 1)
  cell.cursor = math.max(start, math.min(#cell.source + 1, cursor + shift))
  self.dirty = true
  return true
end

function Notebook:go_to_line(line)
  if type(line) ~= "number" or line < 1 then return false end
  local cell = self:selected()
  if cell == nil or (cell.kind ~= "code" and cell.kind ~= "markdown") then
    return false
  end
  local source = cell.source or ""
  local start = 1
  for _ = 1, line - 1 do
    local newline = source:find("\n", start, true)
    if newline == nil then return false end
    start = newline + 1
  end
  cell.cursor = start
  return true
end

local function inline_word_bounds(source, cursor)
  local function blank(byte)
    return byte == nil or byte == 32 or byte == 9 or byte == 10 or byte == 13
  end
  local start = math.min(math.max(1, cursor or 1), #source)
  if start >= 1 and blank(source:byte(start)) then start = start - 1 end
  if start < 1 or blank(source:byte(start)) then return nil end
  while start > 1 and not blank(source:byte(start - 1)) do
    start = start - 1
  end
  local stop = start
  while stop <= #source and not blank(source:byte(stop)) do
    stop = stop + 1
  end
  return start, stop - 1
end

function Notebook:toggle_inline(prefix, suffix, label)
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local cursor = cell.cursor or (#source + 1)
  local start, stop = inline_word_bounds(source, cursor)
  self:push_undo(label or "format inline")
  if start == nil then
    cell.source = source:sub(1, cursor - 1) .. prefix .. suffix ..
      source:sub(cursor)
    cell.cursor = cursor + #prefix
    self.dirty = true
    return true
  end
  local text = source:sub(start, stop)
  local offset = math.min(#text, math.max(0, cursor - start))
  local replacement
  if text:sub(1, #prefix) == prefix and
     text:sub(#text - #suffix + 1) == suffix then
    replacement = text:sub(#prefix + 1, #text - #suffix)
    offset = math.max(0, offset - #prefix)
  else
    replacement = prefix .. text .. suffix
    offset = offset + #prefix
  end
  cell.source = source:sub(1, start - 1) .. replacement ..
    source:sub(stop + 1)
  cell.cursor = start + offset
  self.dirty = true
  return true
end

function Notebook:toggle_block(kind)
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local cursor = cell.cursor or (#source + 1)
  local start, stop = line_bounds(source, cursor)
  local line = source:sub(start, stop)
  local indent, rest = line:match("^(%s*)(.*)$")
  local replacement
  local label
  if kind == "quote" then
    label = "toggle blockquote"
    if rest:match("^>%s?") then
      replacement = indent .. rest:gsub("^>%s?", "", 1)
    else
      replacement = indent .. "> " .. rest
    end
  elseif kind == "bullet" then
    label = "toggle bullet list"
    if rest:match("^[-*+]%s+") then
      replacement = indent .. rest:gsub("^[-*+]%s+", "", 1)
    else
      replacement = indent .. "- " .. rest
    end
  elseif kind == "ordered" then
    label = "toggle ordered list"
    if rest:match("^%d+%.%s+") then
      replacement = indent .. rest:gsub("^%d+%.%s+", "", 1)
    else
      replacement = indent .. "1. " .. rest
    end
  else
    return false
  end
  self:push_undo(label)
  local delta = #replacement - #line
  cell.source = source:sub(1, start - 1) .. replacement ..
    source:sub(stop + 1)
  if cursor > start + #indent then
    cell.cursor = math.max(start + #indent,
      math.min(#cell.source + 1, cursor + delta))
  end
  self.dirty = true
  return true
end

function Notebook:cycle_heading()
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local cursor = cell.cursor or (#source + 1)
  local start, stop = line_bounds(source, cursor)
  local line = source:sub(start, stop)
  local indent, rest = line:match("^(%s*)(.*)$")
  local level, body = rest:match("^(#+)%s+(.*)$")
  level = level and #level or 0
  body = body or rest
  local replacement
  if level == 0 then
    replacement = indent .. "# " .. body
  elseif level >= 3 then
    replacement = indent .. body
  else
    replacement = indent .. string.rep("#", level + 1) .. " " .. body
  end
  self:push_undo("cycle heading level")
  local delta = #replacement - #line
  cell.source = source:sub(1, start - 1) .. replacement ..
    source:sub(stop + 1)
  if cursor > start + #indent then
    cell.cursor = math.max(start + #indent,
      math.min(#cell.source + 1, cursor + delta))
  end
  self.dirty = true
  return true
end

function Notebook:insert_link(url)
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  url = tostring(url or ""):gsub("^%s+", ""):gsub("%s+$", "")
  if url == "" then return false end
  local source = cell.source or ""
  local cursor = cell.cursor or (#source + 1)
  local start, stop = inline_word_bounds(source, cursor)
  local label = start and source:sub(start, stop) or "link"
  local replacement = "[" .. label .. "](" .. url .. ")"
  self:push_undo("insert link")
  if start == nil then
    cell.source = source:sub(1, cursor - 1) .. replacement ..
      source:sub(cursor)
    cell.cursor = cursor + #replacement
  else
    cell.source = source:sub(1, start - 1) .. replacement ..
      source:sub(stop + 1)
    cell.cursor = start + #replacement
  end
  self.dirty = true
  return true
end

function Notebook:toggle_task_item()
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local cursor = cell.cursor or (#source + 1)
  local start, stop = line_bounds(source, cursor)
  local line = source:sub(start, stop)
  local indent, rest = line:match("^(%s*)(.*)$")
  local replacement
  if rest:match("^%- %[ %]%s+") then
    replacement = indent .. "- [x] " .. rest:gsub("^%- %[ %]%s+", "", 1)
  elseif rest:match("^%- %[[xX]%]%s+") then
    replacement = indent .. "- [ ] " ..
      rest:gsub("^%- %[[xX]%]%s+", "", 1)
  else
    replacement = indent .. "- [ ] " .. rest
  end
  self:push_undo("toggle task item")
  local delta = #replacement - #line
  cell.source = source:sub(1, start - 1) .. replacement ..
    source:sub(stop + 1)
  if cursor > start + #indent then
    cell.cursor = math.max(start + #indent,
      math.min(#cell.source + 1, cursor + delta))
  end
  self.dirty = true
  return true
end

function Notebook:set_current_line_style(style)
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local cursor = cell.cursor or (#source + 1)
  local start, stop = line_bounds(source, cursor)
  local line = source:sub(start, stop)
  if line:match("^%s*$") then return false end
  local indent, rest = line:match("^(%s*)(.*)$")
  local replacement
  if style == "ordered" then
    rest = rest:gsub("^#+%s+", ""):gsub("^>%s?", "")
      :gsub("^[-*+]%s+", ""):gsub("^%d+[%.%)]%s+", "")
    replacement = indent .. "1. " .. rest
  elseif style == "code" then
    if rest:match("^`.*`$") then rest = rest:sub(2, -2)
    else rest = "`" .. rest .. "`" end
    replacement = indent .. rest
  elseif style == "bold" then
    if rest:match("^%*%*.*%*%*$") then rest = rest:sub(3, -3)
    else rest = "**" .. rest .. "**" end
    replacement = indent .. rest
  elseif style == "italic" then
    if rest:match("^%*.*%*$") then rest = rest:sub(2, -2)
    else rest = "*" .. rest .. "*" end
    replacement = indent .. rest
  elseif style == "strike" then
    if rest:match("^~~.*~~$") then rest = rest:sub(3, -3)
    else rest = "~~" .. rest .. "~~" end
    replacement = indent .. rest
  else
    return false
  end
  if replacement == line then return false end
  self:push_undo("set line style")
  local delta = #replacement - #line
  cell.source = source:sub(1, start - 1) .. replacement ..
    source:sub(stop + 1)
  cell.cursor = math.max(start, math.min(#cell.source + 1, cursor + delta))
  self.dirty = true
  return true
end

function Notebook:set_current_line_prefix(mode)
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local cursor = cell.cursor or (#source + 1)
  local start, stop = line_bounds(source, cursor)
  local line = source:sub(start, stop)
  if line:match("^%s*$") then return false end
  local indent, rest = line:match("^(%s*)(.*)$")
  rest = rest:gsub("^#+%s+", ""):gsub("^>%s?", "")
    :gsub("^[-*+]%s+", ""):gsub("^%d+[%.%)]%s+", "")
  local prefix
  if mode == "h1" then prefix = "# "
  elseif mode == "h2" then prefix = "## "
  elseif mode == "h3" then prefix = "### "
  elseif mode == "h4" then prefix = "#### "
  elseif mode == "h5" then prefix = "##### "
  elseif mode == "h6" then prefix = "###### "
  elseif mode == "quote" then prefix = "> "
  elseif mode == "bullet" then prefix = "- "
  elseif mode == "rule" then prefix = "---"; rest = ""
  elseif mode == "plain" then prefix = ""
  else return false end
  local replacement = indent .. prefix .. rest
  if replacement == line then return false end
  self:push_undo("set line prefix")
  local delta = #replacement - #line
  cell.source = source:sub(1, start - 1) .. replacement ..
    source:sub(stop + 1)
  cell.cursor = math.max(start, math.min(#cell.source + 1, cursor + delta))
  self.dirty = true
  return true
end

function Notebook:trim_current_line()
  local cell = self:selected()
  if cell == nil or (cell.kind ~= "code" and cell.kind ~= "markdown") then
    return false
  end
  local source = cell.source or ""
  local cursor = cell.cursor or (#source + 1)
  local start, stop = line_bounds(source, cursor)
  local line = source:sub(start, stop)
  local changed = line:gsub("^%s+", ""):gsub("%s+$", "")
  if changed == line or changed == "" then return false end
  self:push_undo("trim current line")
  local delta = #changed - #line
  cell.source = source:sub(1, start - 1) .. changed .. source:sub(stop + 1)
  cell.cursor = math.max(start, math.min(#cell.source + 1, cursor + delta))
  self.dirty = true
  return true
end

function Notebook:transform_current_line_case(mode)
  local cell = self:selected()
  if cell == nil or (cell.kind ~= "code" and cell.kind ~= "markdown") then
    return false
  end
  local source = cell.source or ""
  local cursor = cell.cursor or (#source + 1)
  local start, stop = line_bounds(source, cursor)
  local line = source:sub(start, stop)
  local changed
  if mode == "upper" then
    changed = line:upper()
  elseif mode == "lower" then
    changed = line:lower()
  elseif mode == "title" then
    changed = line:gsub("(%a)([%w']*)", function(first, rest)
      return first:upper() .. rest:lower()
    end)
  elseif mode == "sentence" then
    changed = line:lower():gsub("^%s*%a", function(value)
      return value:upper()
    end)
  else
    return false
  end
  if changed == line then return false end
  self:push_undo("transform current line case")
  local delta = #changed - #line
  cell.source = source:sub(1, start - 1) .. changed .. source:sub(stop + 1)
  cell.cursor = math.max(start, math.min(#cell.source + 1, cursor + delta))
  self.dirty = true
  return true
end

local function replace_current_line(notebook, line, changed, label)
  local cell = notebook:selected()
  local source = cell.source or ""
  local cursor = cell.cursor or (#source + 1)
  local start, stop = line_bounds(source, cursor)
  if changed == line then return false end
  notebook:push_undo(label)
  local delta = #changed - #line
  cell.source = source:sub(1, start - 1) .. changed .. source:sub(stop + 1)
  cell.cursor = math.max(start, math.min(#cell.source + 1, cursor + delta))
  notebook.dirty = true
  return true
end

function Notebook:toggle_current_line_case()
  local cell = self:selected()
  if cell == nil or (cell.kind ~= "code" and cell.kind ~= "markdown") then
    return false
  end
  local source = cell.source or ""
  local cursor = cell.cursor or (#source + 1)
  local start, stop = line_bounds(source, cursor)
  local line = source:sub(start, stop)
  local changed = line:gsub("%a", function(value)
    if value == value:upper() then return value:lower() end
    return value:upper()
  end)
  return replace_current_line(self, line, changed, "toggle line case")
end

function Notebook:reverse_current_line()
  local cell = self:selected()
  if cell == nil or (cell.kind ~= "code" and cell.kind ~= "markdown") then
    return false
  end
  local source = cell.source or ""
  local cursor = cell.cursor or (#source + 1)
  local start, stop = line_bounds(source, cursor)
  local line = source:sub(start, stop)
  return replace_current_line(self, line, line:reverse(), "reverse line")
end

local function line_words(line)
  local words = {}
  for word in line:gmatch("%S+") do words[#words + 1] = word end
  return words
end

function Notebook:sort_current_line_words(mode)
  local cell = self:selected()
  if cell == nil or (cell.kind ~= "code" and cell.kind ~= "markdown") then
    return false
  end
  local source = cell.source or ""
  local cursor = cell.cursor or (#source + 1)
  local start, stop = line_bounds(source, cursor)
  local line = source:sub(start, stop)
  local words = line_words(line)
  if #words < 2 then return false end
  table.sort(words, function(a, b)
    if mode == "length" then
      if #a == #b then return a < b end
      return #a < #b
    end
    return a < b
  end)
  return replace_current_line(self, line, table.concat(words, " "),
    "sort line words")
end

function Notebook:dedupe_current_line_words()
  local cell = self:selected()
  if cell == nil or (cell.kind ~= "code" and cell.kind ~= "markdown") then
    return false
  end
  local source = cell.source or ""
  local cursor = cell.cursor or (#source + 1)
  local start, stop = line_bounds(source, cursor)
  local line = source:sub(start, stop)
  local words, seen = {}, {}
  for word in line:gmatch("%S+") do
    if not seen[word] then
      seen[word] = true
      words[#words + 1] = word
    end
  end
  if #words == #line_words(line) then return false end
  return replace_current_line(self, line, table.concat(words, " "),
    "dedupe line words")
end

function Notebook:set_current_line_task(done)
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local cursor = cell.cursor or (#source + 1)
  local start, stop = line_bounds(source, cursor)
  local line = source:sub(start, stop)
  local indent = line:match("^(%s*)")
  local rest = line:sub(#indent + 1)
  local check = done and "x" or " "
  local replacement
  local bullet, text = rest:match("^([-*+]%s+)(.*)$")
  if bullet ~= nil then
    text = text:gsub("^%[[ xX]%]%s*", "")
    replacement = indent .. bullet .. "[" .. check .. "] " .. text
  else
    replacement = indent .. "- [" .. check .. "] " .. rest
  end
  if replacement == line then return false end
  self:push_undo("set line task")
  local delta = #replacement - #line
  cell.source = source:sub(1, start - 1) .. replacement ..
    source:sub(stop + 1)
  cell.cursor = math.max(start, math.min(#cell.source + 1, cursor + delta))
  self.dirty = true
  return true
end

function Notebook:clear_current_line_task()
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local cursor = cell.cursor or (#source + 1)
  local start, stop = line_bounds(source, cursor)
  local line = source:sub(start, stop)
  local indent, marker, text =
    line:match("^(%s*)([-*+]%s+)%[[ xX]%]%s*(.*)$")
  if marker == nil then return false end
  local replacement = indent .. marker .. text
  self:push_undo("clear line task")
  local delta = #replacement - #line
  cell.source = source:sub(1, start - 1) .. replacement ..
    source:sub(stop + 1)
  cell.cursor = math.max(start, math.min(#cell.source + 1, cursor + delta))
  self.dirty = true
  return true
end

function Notebook:insert_task_line_below(done)
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local cursor = cell.cursor or (#source + 1)
  local start, stop = line_bounds(source, cursor)
  local line = source:sub(start, stop)
  local indent = line:match("^(%s*)")
  local check = done and "x" or " "
  local task = indent .. "- [" .. check .. "] "
  self:push_undo("insert task line")
  local at = stop + 1
  local insertion = "\n" .. task
  cell.source = source:sub(1, at - 1) .. insertion .. source:sub(at)
  cell.cursor = at + #insertion
  self.dirty = true
  return true
end

function Notebook:insert_snippet(text)
  local cell = self:selected()
  if cell == nil or (cell.kind ~= "code" and cell.kind ~= "markdown") then
    return false
  end
  text = tostring(text or "")
  if text == "" then return false end
  local source = cell.source or ""
  local cursor = cell.cursor or (#source + 1)
  self:push_undo("insert snippet")
  cell.source = source:sub(1, cursor - 1) .. text .. source:sub(cursor)
  cell.cursor = cursor + #text
  self.dirty = true
  return true
end

function Notebook:insert_markdown_block(kind, language)
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local cursor = cell.cursor or (#source + 1)
  local prefix = cursor > 1 and source:sub(cursor - 1, cursor - 1) ~= "\n"
    and "\n" or ""
  local block
  local caret
  if kind == "rule" then
    block = prefix .. "---\n"
    caret = #block
  elseif kind == "code" then
    language = tostring(language or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if language == "" then language = "lua" end
    block = prefix .. "```" .. language .. "\n\n```\n"
    caret = #prefix + #language + 4
  elseif kind == "table" then
    block = prefix ..
      "| Column | Column |\n| --- | --- |\n| Value | Value |\n"
    caret = #block
  else
    return false
  end
  self:push_undo("insert " .. kind)
  cell.source = source:sub(1, cursor - 1) .. block .. source:sub(cursor)
  cell.cursor = cursor + caret
  self.dirty = true
  return true
end

function Notebook:insert_callout(kind)
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local callouts = { note = "NOTE", tip = "TIP", important = "IMPORTANT",
    warning = "WARNING", caution = "CAUTION" }
  local label = callouts[kind]
  if label == nil then return false end
  local source = cell.source or ""
  local cursor = cell.cursor or (#source + 1)
  local prefix = cursor > 1 and source:sub(cursor - 1, cursor - 1) ~= "\n"
    and "\n" or ""
  local block = prefix .. "> [!" .. label .. "]\n> \n"
  self:push_undo("insert " .. kind .. " callout")
  cell.source = source:sub(1, cursor - 1) .. block .. source:sub(cursor)
  cell.cursor = cursor + #block
  self.dirty = true
  return true
end

function Notebook:insert_footnote()
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local highest = 0
  for _, item in ipairs(self.cells) do
    if item.kind == "markdown" then
      for number in (item.source or ""):gmatch("%[%^(%d+)%]") do
        highest = math.max(highest, tonumber(number) or 0)
      end
    end
  end
  local number = highest + 1
  local reference = "[^" .. number .. "]"
  local source = cell.source or ""
  local cursor = cell.cursor or (#source + 1)
  self:push_undo("insert footnote")
  cell.source = source:sub(1, cursor - 1) .. reference ..
    source:sub(cursor)
  local separator = cell.source == "" and "" or "\n\n"
  cell.source = cell.source .. separator .. reference .. ": "
  cell.cursor = cursor + #reference
  self.dirty = true
  return true
end

function Notebook:current_word()
  local cell = self:selected()
  if cell == nil then return nil end
  local source = cell.source or ""
  local start, stop = inline_word_bounds(source, cell.cursor or 1)
  if start == nil or stop < start then return nil end
  return source:sub(start, stop)
end

function Notebook:count_word_occurrences(word)
  local cell = self:selected()
  if cell == nil or word == nil or word == "" then return 0 end
  local count = 0
  for token in (cell.source or ""):gmatch("%S+") do
    if token == word then count = count + 1 end
  end
  return count
end

local function is_word_boundary(source, position, length)
  local before = position > 1 and source:sub(position - 1, position - 1) or ""
  local after = source:sub(position + length, position + length)
  return not before:match("[%w_]") and not after:match("[%w_]")
end

function Notebook:goto_word_occurrence(delta)
  if delta ~= 1 and delta ~= -1 then return false end
  local cell = self:selected()
  if cell == nil or (cell.kind ~= "code" and cell.kind ~= "markdown") then
    return false
  end
  local source = cell.source or ""
  local cursor = cell.cursor or (#source + 1)
  local start, stop = inline_word_bounds(source, cursor)
  if start == nil or stop < start then return false end
  local word = source:sub(start, stop)
  if delta > 0 then
    local position = stop + 1
    while true do
      local found = source:find(word, position, true)
      if found == nil then return false end
      if is_word_boundary(source, found, #word) then
        cell.cursor = found
        return true
      end
      position = found + 1
    end
  end
  local target, position = nil, 1
  while true do
    local found = source:find(word, position, true)
    if found == nil or found >= start then break end
    if is_word_boundary(source, found, #word) then target = found end
    position = found + 1
  end
  if target == nil then return false end
  cell.cursor = target
  return true
end

function Notebook:wrap_current_word(open_mark, close_mark)
  local cell = self:selected()
  if cell == nil or (cell.kind ~= "code" and cell.kind ~= "markdown") then
    return false
  end
  local source = cell.source or ""
  local cursor = cell.cursor or (#source + 1)
  local start, stop = inline_word_bounds(source, cursor)
  if start == nil or stop < start then return false end
  local word = source:sub(start, stop)
  local open_length, close_length = #open_mark, #close_mark
  if word:sub(1, open_length) == open_mark and
    word:sub(-close_length) == close_mark and
    #word > open_length + close_length then
    word = word:sub(open_length + 1, -close_length - 1)
  else
    word = open_mark .. word .. close_mark
  end
  self:push_undo("wrap current word")
  cell.source = source:sub(1, start - 1) .. word .. source:sub(stop + 1)
  cell.cursor = math.max(start, math.min(#cell.source + 1, cursor +
    #word - (stop - start + 1)))
  self.dirty = true
  return true
end

function Notebook:transform_current_word_naming(style)
  local cell = self:selected()
  if cell == nil or (cell.kind ~= "code" and cell.kind ~= "markdown") then
    return false
  end
  local source = cell.source or ""
  local cursor = cell.cursor or (#source + 1)
  local start, stop = inline_word_bounds(source, cursor)
  if start == nil or stop < start then return false end
  local word = source:sub(start, stop)
  local parts = {}
  for part in word:gmatch("[%a%d]+") do
    part = part:gsub("(%l)(%u)", "%1 %2")
    for piece in part:gmatch("%S+") do parts[#parts + 1] = piece:lower() end
  end
  if #parts == 0 then return false end
  local changed
  if style == "snake" then
    changed = table.concat(parts, "_")
  elseif style == "kebab" then
    changed = table.concat(parts, "-")
  elseif style == "constant" then
    changed = table.concat(parts, "_"):upper()
  elseif style == "camel" or style == "pascal" then
    local converted = {}
    for index, part in ipairs(parts) do
      if index == 1 and style == "camel" then
        converted[index] = part
      else
        converted[index] = part:sub(1, 1):upper() .. part:sub(2)
      end
    end
    changed = table.concat(converted)
  else
    return false
  end
  if changed == word then return false end
  self:push_undo("transform word naming")
  cell.source = source:sub(1, start - 1) .. changed .. source:sub(stop + 1)
  cell.cursor = math.max(start, math.min(#cell.source + 1, cursor +
    #changed - #word))
  self.dirty = true
  return true
end

local function paragraph_list(source)
  local list, init = {}, 1
  while true do
    local start, stop = source:find("\n%s*\n", init)
    local block_end = start ~= nil and start - 1 or #source
    local text = source:sub(init, block_end):gsub("^%s*\n+", "")
      :gsub("\n+%s*$", "")
    if text ~= "" then
      list[#list + 1] = { text = text, start = init, stop = block_end }
    end
    if start == nil then break end
    init = stop + 1
  end
  return list
end

local function paragraph_index(list, cursor)
  for index, paragraph in ipairs(list) do
    if cursor >= paragraph.start and cursor <= paragraph.stop + 1 then
      return index
    end
  end
  return #list > 0 and #list or nil
end

local function replace_paragraphs(notebook, list, index, trailing_newline, label)
  if #list == 0 then return false end
  local texts = {}
  for position, paragraph in ipairs(list) do
    texts[position] = paragraph.text
  end
  local source = table.concat(texts, "\n\n")
  if trailing_newline then source = source .. "\n" end
  local cell = notebook:selected()
  notebook:push_undo(label)
  cell.source = source
  local cursor = 1
  for position = 1, math.min(index or 1, #list) - 1 do
    cursor = cursor + #texts[position] + 2
  end
  cell.cursor = cursor
  notebook.dirty = true
  return true
end

function Notebook:current_paragraph_text()
  local cell = self:selected()
  if cell == nil or (cell.kind ~= "code" and cell.kind ~= "markdown") then
    return nil
  end
  local source = cell.source or ""
  local list = paragraph_list(source)
  local index = paragraph_index(list, cell.cursor or 1)
  if index == nil then return nil end
  return list[index].text
end

function Notebook:duplicate_current_paragraph()
  local cell = self:selected()
  if cell == nil or (cell.kind ~= "code" and cell.kind ~= "markdown") then
    return false
  end
  local source = cell.source or ""
  local list = paragraph_list(source)
  local index = paragraph_index(list, cell.cursor or 1)
  if index == nil then return false end
  table.insert(list, index + 1, { text = list[index].text })
  return replace_paragraphs(self, list, index + 1,
    source:sub(-1) == "\n", "duplicate paragraph")
end

function Notebook:delete_current_paragraph()
  local cell = self:selected()
  if cell == nil or (cell.kind ~= "code" and cell.kind ~= "markdown") then
    return false
  end
  local source = cell.source or ""
  local list = paragraph_list(source)
  local index = paragraph_index(list, cell.cursor or 1)
  if index == nil or #list <= 1 then return false end
  table.remove(list, index)
  if index > #list then index = #list end
  return replace_paragraphs(self, list, index, source:sub(-1) == "\n",
    "delete paragraph")
end

function Notebook:set_current_paragraph_callout(kind)
  local labels = { note = "NOTE", tip = "TIP", important = "IMPORTANT",
    warning = "WARNING", caution = "CAUTION" }
  local label = labels[kind]
  if label == nil then return false end
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local list = paragraph_list(source)
  local index = paragraph_index(list, cell.cursor or 1)
  if index == nil then return false end
  local body = {}
  for line in (list[index].text .. "\n"):gmatch("(.-)\n") do
    body[#body + 1] = "> " .. line
  end
  if #body > 0 and body[#body] == "> " then table.remove(body) end
  list[index].text = "> [!" .. label .. "]\n" .. table.concat(body, "\n")
  return replace_paragraphs(self, list, index, source:sub(-1) == "\n",
    "convert paragraph to " .. kind .. " callout")
end

function Notebook:style_current_paragraph(style)
  local cell = self:selected()
  if cell == nil or (cell.kind ~= "code" and cell.kind ~= "markdown") then
    return false
  end
  local source = cell.source or ""
  local list = paragraph_list(source)
  local index = paragraph_index(list, cell.cursor or 1)
  if index == nil then return false end
  local marker
  if style == "bold" then marker = "**"
  elseif style == "italic" then marker = "*"
  elseif style == "code" then marker = "`"
  elseif style == "strike" then marker = "~~"
  elseif style == "highlight" then marker = "=="
  else return false end
  local text = list[index].text
  local length = #marker
  if text:sub(1, length) == marker and text:sub(-length) == marker and
    #text > length * 2 then
    text = text:sub(length + 1, -length - 1)
  else
    text = marker .. text .. marker
  end
  list[index].text = text
  return replace_paragraphs(self, list, index, source:sub(-1) == "\n",
    "style paragraph")
end

local function replace_current_paragraph_text(notebook, text, label)
  local cell = notebook:selected()
  if cell == nil or (cell.kind ~= "code" and cell.kind ~= "markdown") then
    return false
  end
  local source = cell.source or ""
  local list = paragraph_list(source)
  local index = paragraph_index(list, cell.cursor or 1)
  if index == nil then return false end
  if list[index].text == text then return false end
  list[index].text = text
  return replace_paragraphs(notebook, list, index, source:sub(-1) == "\n",
    label)
end

function Notebook:join_current_paragraph_lines()
  local cell = self:selected()
  if cell == nil then return false end
  local text = self:current_paragraph_text()
  if text == nil then return false end
  return replace_current_paragraph_text(self,
    text:gsub("%s*\n%s*", " "), "join paragraph lines")
end

function Notebook:normalize_current_paragraph_spaces()
  local text = self:current_paragraph_text()
  if text == nil then return false end
  return replace_current_paragraph_text(self,
    text:gsub("%s+", " "), "normalize paragraph spaces")
end

function Notebook:split_current_paragraph_sentences()
  local text = self:current_paragraph_text()
  if text == nil then return false end
  local changed = text:gsub("([%.%!%?])%s+", "%1\n")
  return replace_current_paragraph_text(self, changed,
    "split paragraph sentences")
end

function Notebook:wrap_current_paragraph(width)
  if type(width) ~= "number" or width < 10 then return false end
  local text = self:current_paragraph_text()
  if text == nil then return false end
  local lines, line = {}, ""
  for word in text:gmatch("%S+") do
    if line == "" then
      line = word
    elseif #line + 1 + #word <= width then
      line = line .. " " .. word
    else
      lines[#lines + 1] = line
      line = word
    end
  end
  if line ~= "" then lines[#lines + 1] = line end
  return replace_current_paragraph_text(self, table.concat(lines, "\n"),
    "wrap paragraph")
end

function Notebook:transform_current_paragraph_case(mode)
  local cell = self:selected()
  if cell == nil or (cell.kind ~= "code" and cell.kind ~= "markdown") then
    return false
  end
  local source = cell.source or ""
  local list = paragraph_list(source)
  local index = paragraph_index(list, cell.cursor or 1)
  if index == nil then return false end
  local text = list[index].text
  local changed
  if mode == "upper" then
    changed = text:upper()
  elseif mode == "lower" then
    changed = text:lower()
  elseif mode == "title" then
    changed = text:gsub("(%a)([%w']*)", function(first, rest)
      return first:upper() .. rest:lower()
    end)
  elseif mode == "sentence" then
    changed = text:lower()
    changed = changed:gsub("^%s*%a", function(value) return value:upper() end)
    changed = changed:gsub("([%.%!%?]%s*%a)", function(value)
      return value:upper()
    end)
    changed = changed:gsub("(\n%s*%a)", function(value)
      return value:upper()
    end)
  elseif mode == "toggle" then
    changed = text:gsub("%a", function(value)
      if value == value:upper() then return value:lower() end
      return value:upper()
    end)
  else
    return false
  end
  if changed == text then return false end
  list[index].text = changed
  return replace_paragraphs(self, list, index, source:sub(-1) == "\n",
    "transform paragraph case")
end

function Notebook:set_current_paragraph_prefix(mode)
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local list = paragraph_list(source)
  local index = paragraph_index(list, cell.cursor or 1)
  if index == nil then return false end
  local paragraph = list[index]
  local lines, count = {}, 0
  for line in (paragraph.text .. "\n"):gmatch("(.-)\n") do
    local indent, rest = line:match("^(%s*)(.*)$")
    rest = rest:gsub("^#+%s+", ""):gsub("^>%s?", "")
      :gsub("^[-*+]%s+", ""):gsub("^%d+[%.%)]%s+", "")
    local prefix
    if mode == "h1" then prefix = "# "
    elseif mode == "h2" then prefix = "## "
    elseif mode == "h3" then prefix = "### "
    elseif mode == "h4" then prefix = "#### "
    elseif mode == "h5" then prefix = "##### "
    elseif mode == "quote" then prefix = "> "
    elseif mode == "bullet" then prefix = "- "
    elseif mode == "ordered" then
      count = count + 1
      prefix = count .. ". "
    elseif mode == "task" then prefix = "- [ ] "
    elseif mode == "plain" then prefix = ""
    else return false end
    lines[#lines + 1] = indent .. prefix .. rest
  end
  if #lines > 0 and lines[#lines] == "" then table.remove(lines) end
  paragraph.text = table.concat(lines, "\n")
  return replace_paragraphs(self, list, index, source:sub(-1) == "\n",
    "set paragraph prefix")
end

function Notebook:move_paragraph(delta)
  if delta ~= 1 and delta ~= -1 then return false end
  local cell = self:selected()
  if cell == nil or (cell.kind ~= "code" and cell.kind ~= "markdown") then
    return false
  end
  local source = cell.source or ""
  local list = paragraph_list(source)
  local index = paragraph_index(list, cell.cursor or 1)
  if index == nil then return false end
  local target = index + delta
  if target < 1 or target > #list then return false end
  list[index], list[target] = list[target], list[index]
  return replace_paragraphs(self, list, target, source:sub(-1) == "\n",
    "move paragraph")
end

function Notebook:merge_paragraph_with(delta)
  if delta ~= 1 and delta ~= -1 then return false end
  local cell = self:selected()
  if cell == nil or (cell.kind ~= "code" and cell.kind ~= "markdown") then
    return false
  end
  local source = cell.source or ""
  local list = paragraph_list(source)
  local index = paragraph_index(list, cell.cursor or 1)
  if index == nil then return false end
  local target = index + delta
  if target < 1 or target > #list then return false end
  local first, second = index, target
  if delta < 0 then first, second = target, index end
  list[first].text = list[first].text .. " " .. list[second].text
  table.remove(list, second)
  return replace_paragraphs(self, list, first, source:sub(-1) == "\n",
    "merge paragraph")
end

function Notebook:merge_all_paragraphs()
  local cell = self:selected()
  if cell == nil or (cell.kind ~= "code" and cell.kind ~= "markdown") then
    return false
  end
  local source = cell.source or ""
  local list = paragraph_list(source)
  if #list < 2 then return false end
  local texts = {}
  for _, paragraph in ipairs(list) do texts[#texts + 1] = paragraph.text end
  local merged = { { text = table.concat(texts, " ") } }
  return replace_paragraphs(self, merged, 1, source:sub(-1) == "\n",
    "merge all paragraphs")
end

function Notebook:reverse_paragraphs()
  local cell = self:selected()
  if cell == nil or (cell.kind ~= "code" and cell.kind ~= "markdown") then
    return false
  end
  local source = cell.source or ""
  local list = paragraph_list(source)
  if #list < 2 then return false end
  local reversed = {}
  for index = #list, 1, -1 do reversed[#reversed + 1] = list[index] end
  return replace_paragraphs(self, reversed, 1, source:sub(-1) == "\n",
    "reverse paragraphs")
end

function Notebook:sort_paragraphs()
  local cell = self:selected()
  if cell == nil or (cell.kind ~= "code" and cell.kind ~= "markdown") then
    return false
  end
  local source = cell.source or ""
  local list = paragraph_list(source)
  if #list < 2 then return false end
  table.sort(list, function(a, b) return a.text < b.text end)
  return replace_paragraphs(self, list, 1, source:sub(-1) == "\n",
    "sort paragraphs")
end

function Notebook:sort_paragraphs_by(mode)
  local cell = self:selected()
  if cell == nil or (cell.kind ~= "code" and cell.kind ~= "markdown") then
    return false
  end
  local source = cell.source or ""
  local list = paragraph_list(source)
  if #list < 2 then return false end
  local function words(text)
    return select(2, text:gsub("%S+", ""))
  end
  table.sort(list, function(a, b)
    if mode == "length" or mode == "length-desc" then
      if #a.text == #b.text then return a.text < b.text end
      if mode == "length-desc" then return #a.text > #b.text end
      return #a.text < #b.text
    elseif mode == "words" or mode == "words-desc" then
      local left, right = words(a.text), words(b.text)
      if left == right then return a.text < b.text end
      if mode == "words-desc" then return left > right end
      return left < right
    elseif mode == "nocase" then
      local left, right = a.text:lower(), b.text:lower()
      if left == right then return a.text < b.text end
      return left < right
    end
    return a.text < b.text
  end)
  return replace_paragraphs(self, list, 1, source:sub(-1) == "\n",
    "sort paragraphs " .. mode)
end

function Notebook:dedupe_paragraphs()
  local cell = self:selected()
  if cell == nil or (cell.kind ~= "code" and cell.kind ~= "markdown") then
    return false
  end
  local source = cell.source or ""
  local list = paragraph_list(source)
  if #list < 2 then return false end
  local seen, kept, removed = {}, {}, false
  for _, paragraph in ipairs(list) do
    if seen[paragraph.text] then removed = true
    else seen[paragraph.text] = true; kept[#kept + 1] = paragraph end
  end
  if not removed then return false end
  return replace_paragraphs(self, kept, 1, source:sub(-1) == "\n",
    "dedupe paragraphs")
end

function Notebook:duplicate_current_word()
  local cell = self:selected()
  if cell == nil or (cell.kind ~= "code" and cell.kind ~= "markdown") then
    return false
  end
  local source = cell.source or ""
  local cursor = cell.cursor or (#source + 1)
  local start, stop = inline_word_bounds(source, cursor)
  if start == nil or stop < start then return false end
  local word = source:sub(start, stop)
  self:push_undo("duplicate current word")
  cell.source = source:sub(1, stop) .. " " .. word .. source:sub(stop + 1)
  cell.cursor = start + #word + 2
  self.dirty = true
  return true
end

function Notebook:delete_current_word()
  local cell = self:selected()
  if cell == nil or (cell.kind ~= "code" and cell.kind ~= "markdown") then
    return false
  end
  local source = cell.source or ""
  local cursor = cell.cursor or (#source + 1)
  local start, stop = inline_word_bounds(source, cursor)
  if start == nil or stop < start then return false end
  local from, to = start, stop
  if source:sub(stop + 1, stop + 1):match("%s") then
    to = stop + 1
  elseif source:sub(start - 1, start - 1):match("%s") then
    from = start - 1
  end
  self:push_undo("delete current word")
  cell.source = source:sub(1, from - 1) .. source:sub(to + 1)
  cell.cursor = math.min(#cell.source + 1, from)
  self.dirty = true
  return true
end

function Notebook:reverse_current_word()
  local cell = self:selected()
  if cell == nil or (cell.kind ~= "code" and cell.kind ~= "markdown") then
    return false
  end
  local source = cell.source or ""
  local cursor = cell.cursor or (#source + 1)
  local start, stop = inline_word_bounds(source, cursor)
  if start == nil or stop < start then return false end
  local word = source:sub(start, stop):reverse()
  self:push_undo("reverse current word")
  cell.source = source:sub(1, start - 1) .. word .. source:sub(stop + 1)
  cell.cursor = start
  self.dirty = true
  return true
end

function Notebook:move_current_word(delta)
  if delta ~= 1 and delta ~= -1 then return false end
  local cell = self:selected()
  if cell == nil or (cell.kind ~= "code" and cell.kind ~= "markdown") then
    return false
  end
  local source = cell.source or ""
  local cursor = cell.cursor or (#source + 1)
  local start, stop = inline_word_bounds(source, cursor)
  if start == nil or stop < start then return false end
  local current = source:sub(start, stop)
  if delta < 0 then
    local position = start - 1
    while position >= 1 and source:sub(position, position):match("%s") do
      position = position - 1
    end
    local previous_start, previous_stop = inline_word_bounds(source, position)
    if previous_start == nil or previous_stop >= start then return false end
    local separator = source:sub(previous_stop + 1, start - 1)
    local previous = source:sub(previous_start, previous_stop)
    self:push_undo("move word left")
    cell.source = source:sub(1, previous_start - 1) .. current ..
      separator .. previous .. source:sub(stop + 1)
    cell.cursor = previous_start
  else
    local position = stop + 1
    while position <= #source and source:sub(position, position):match("%s") do
      position = position + 1
    end
    local next_start, next_stop = inline_word_bounds(source, position)
    if next_start == nil or next_start <= stop then return false end
    local separator = source:sub(stop + 1, next_start - 1)
    local next_word = source:sub(next_start, next_stop)
    self:push_undo("move word right")
    cell.source = source:sub(1, start - 1) .. next_word .. separator ..
      current .. source:sub(next_stop + 1)
    cell.cursor = start
  end
  self.dirty = true
  return true
end

function Notebook:style_current_word(style)
  local cell = self:selected()
  if cell == nil or (cell.kind ~= "code" and cell.kind ~= "markdown") then
    return false
  end
  local source = cell.source or ""
  local cursor = cell.cursor or (#source + 1)
  local start, stop = inline_word_bounds(source, cursor)
  if start == nil or stop < start then return false end
  local word = source:sub(start, stop)
  local marker
  if style == "bold" then marker = "**"
  elseif style == "italic" then marker = "*"
  elseif style == "code" then marker = "`"
  elseif style == "strike" then marker = "~~"
  elseif style == "highlight" then marker = "=="
  else return false end
  local length = #marker
  if word:sub(1, length) == marker and word:sub(-length) == marker and
    #word > length * 2 then
    word = word:sub(length + 1, -length - 1)
  else
    word = marker .. word .. marker
  end
  self:push_undo("style current word")
  cell.source = source:sub(1, start - 1) .. word .. source:sub(stop + 1)
  cell.cursor = math.max(start, math.min(#cell.source + 1, cursor +
    #word - (stop - start + 1)))
  self.dirty = true
  return true
end

function Notebook:transform_word(mode)
  local cell = self:selected()
  if cell == nil or (cell.kind ~= "code" and cell.kind ~= "markdown") then
    return false
  end
  local source = cell.source or ""
  local cursor = cell.cursor or (#source + 1)
  local start, stop = inline_word_bounds(source, cursor)
  if start == nil then return false end
  local text = source:sub(start, stop)
  local changed
  if mode == "upper" then
    changed = text:upper()
  elseif mode == "lower" then
    changed = text:lower()
  elseif mode == "title" then
    changed = text:gsub("(%a)([%w']*)", function(first, rest)
      return first:upper() .. rest:lower()
    end)
  else
    return false
  end
  if changed == text then return false end
  self:push_undo("transform word")
  cell.source = source:sub(1, start - 1) .. changed .. source:sub(stop + 1)
  local offset = math.min(#changed, math.max(0, cursor - start))
  cell.cursor = start + offset
  self.dirty = true
  return true
end

function Notebook:transform_cell_case(mode)
  local cell = self:selected()
  if cell == nil or (cell.kind ~= "code" and cell.kind ~= "markdown") then
    return false
  end
  local source = cell.source or ""
  local changed
  if mode == "upper" then
    changed = source:upper()
  elseif mode == "lower" then
    changed = source:lower()
  elseif mode == "title" then
    changed = source:gsub("(%a)([%w']*)", function(first, rest)
      return first:upper() .. rest:lower()
    end)
  elseif mode == "sentence" then
    changed = source:lower()
    changed = changed:gsub("^%s*%a", function(value) return value:upper() end)
    changed = changed:gsub("([%.%!%?]%s*%a)", function(value)
      return value:upper()
    end)
    changed = changed:gsub("(\n%s*%a)", function(value)
      return value:upper()
    end)
  elseif mode == "toggle" then
    changed = source:gsub("%a", function(value)
      if value == value:upper() then return value:lower() end
      return value:upper()
    end)
  else
    return false
  end
  if changed == source then return false end
  self:push_undo("transform cell case")
  cell.source = changed
  cell.cursor = math.min(cell.cursor or (#changed + 1), #changed + 1)
  self.dirty = true
  return true
end

function Notebook:normalize_typography(mode)
  local cell = self:selected()
  if cell == nil or (cell.kind ~= "code" and cell.kind ~= "markdown") then
    return false
  end
  local source = cell.source or ""
  local changed
  if mode == "quotes" then
    changed = source:gsub("\226\128\156", '"'):gsub("\226\128\157", '"')
      :gsub("\226\128\152", "'"):gsub("\226\128\153", "'")
  elseif mode == "dashes" then
    changed = source:gsub("\226\128\147", "-"):gsub("\226\128\148", "-")
  elseif mode == "ellipsis" then
    changed = source:gsub("\226\128\166", "...")
  elseif mode == "nbsp" then
    changed = source:gsub("\194\160", " ")
  elseif mode == "zero-width" then
    changed = source:gsub("\226\128\139", ""):gsub("\226\128\140", "")
      :gsub("\226\128\141", ""):gsub("\239\187\191", "")
  else
    return false
  end
  if changed == source then return false end
  self:push_undo("normalize typography")
  cell.source = changed
  cell.cursor = math.min(cell.cursor or (#changed + 1), #changed + 1)
  self.dirty = true
  return true
end

function Notebook:normalize_line_endings()
  local cell = self:selected()
  if cell == nil then return false end
  local source = cell.source or ""
  local changed = source:gsub("\r\n", "\n"):gsub("\r", "\n")
  if changed == source then return false end
  self:push_undo("normalize line endings")
  cell.source = changed
  cell.cursor = math.min(cell.cursor or (#changed + 1), #changed + 1)
  self.dirty = true
  return true
end

function Notebook:strip_utf8_bom()
  local cell = self:selected()
  if cell == nil then return false end
  local source = cell.source or ""
  if source:sub(1, 3) ~= "\239\187\191" then return false end
  self:push_undo("strip UTF-8 BOM")
  cell.source = source:sub(4)
  cell.cursor = math.max(1, (cell.cursor or 1) - 3)
  self.dirty = true
  return true
end

function Notebook:ensure_final_newline()
  local cell = self:selected()
  if cell == nil then return false end
  local source = cell.source or ""
  if source == "" or source:sub(-1) == "\n" then return false end
  self:push_undo("ensure final newline")
  cell.source = source .. "\n"
  self.dirty = true
  return true
end

function Notebook:remove_final_newline()
  local cell = self:selected()
  if cell == nil then return false end
  local source = cell.source or ""
  local changed = source:gsub("\n+$", "")
  if changed == source then return false end
  self:push_undo("remove final newline")
  cell.source = changed
  cell.cursor = math.min(cell.cursor or (#changed + 1), #changed + 1)
  self.dirty = true
  return true
end

function Notebook:collapse_blank_lines()
  local cell = self:selected()
  if cell == nil then return false end
  local source = cell.source or ""
  local changed = source:gsub("\n\n\n+", "\n\n")
  if changed == source then return false end
  self:push_undo("collapse blank lines")
  cell.source = changed
  cell.cursor = math.min(cell.cursor or (#changed + 1), #changed + 1)
  self.dirty = true
  return true
end

function Notebook:trim_trailing_whitespace()
  local cell = self:selected()
  if cell == nil or (cell.kind ~= "code" and cell.kind ~= "markdown") then
    return false
  end
  local source = cell.source or ""
  local cleaned = source:gsub("[ \t]+\n", "\n"):gsub("[ \t]+$", "")
  if cleaned == source then return false end
  self:push_undo("trim trailing whitespace")
  cell.source = cleaned
  cell.cursor = math.min(cell.cursor or (#cleaned + 1), #cleaned + 1)
  self.dirty = true
  return true
end

function Notebook:tabs_to_spaces()
  local cell = self:selected()
  if cell == nil or (cell.kind ~= "code" and cell.kind ~= "markdown") then
    return false
  end
  local source = cell.source or ""
  if not source:find("\t", 1, true) then return false end
  local cursor = cell.cursor or (#source + 1)
  local before = source:sub(1, cursor - 1):gsub("\t", "  ")
  self:push_undo("convert tabs to spaces")
  cell.source = source:gsub("\t", "  ")
  cell.cursor = #before + 1
  self.dirty = true
  return true
end

local function cell_lines(source)
  local trailing = source:sub(-1) == "\n"
  local lines = {}
  for line in (source .. "\n"):gmatch("(.-)\n") do
    lines[#lines + 1] = line
  end
  if trailing and #lines > 0 and lines[#lines] == "" then
    table.remove(lines)
  end
  return lines, trailing
end

local function replace_cell_lines(notebook, cell, lines, trailing, label)
  notebook:push_undo(label)
  cell.source = table.concat(lines, "\n") .. (trailing and "\n" or "")
  cell.cursor = 1
  notebook.dirty = true
  return true
end

local function is_table_row(line)
  return line:match("^%s*|.*|%s*$") ~= nil
end

local function parse_table_row(line)
  local leading, trailing = line:match("^(%s*)"), line:match("(%s*)$")
  local body = line:sub(#leading + 1, #line - #trailing)
  if body:sub(1, 1) ~= "|" or body:sub(-1) ~= "|" then return nil end
  local cells = {}
  for value in (body:sub(2, -2) .. "|"):gmatch("(.-)|") do
    cells[#cells + 1] = value
  end
  return { leading = leading, cells = cells, trailing = trailing }
end

local function render_table_row(row)
  return row.leading .. "|" .. table.concat(row.cells, "|") .. "|" ..
    row.trailing
end

local function is_table_delimiter(cells)
  for _, value in ipairs(cells) do
    if not value:match("^%s*:?%-+:?%s*$") then return false end
  end
  return #cells > 0
end

local function find_table(lines, index)
  if not is_table_row(lines[index]) then return nil end
  local first, last = index, index
  while first > 1 and is_table_row(lines[first - 1]) do first = first - 1 end
  while last < #lines and is_table_row(lines[last + 1]) do last = last + 1 end
  if last - first < 1 then return nil end
  local rows = {}
  for row_index = first, last do
    rows[#rows + 1] = parse_table_row(lines[row_index])
  end
  if rows[2] == nil or not is_table_delimiter(rows[2].cells) then
    return nil
  end
  return first, last, rows
end

local function table_column(line, cursor, start)
  local relative = math.max(1, (cursor or start) - start + 1)
  local column = 1
  for position in line:gmatch("()|") do
    if position < relative then column = column + 1 end
  end
  return math.max(1, column - 1)
end

local function table_context(notebook)
  local cell = notebook:selected()
  if cell == nil or cell.kind ~= "markdown" then return nil end
  local source = cell.source or ""
  local cursor = cell.cursor or (#source + 1)
  local start, stop = line_bounds(source, cursor)
  local lines, trailing = cell_lines(source)
  local index = line_index(source, start)
  local first, last, rows = find_table(lines, index)
  if first == nil then return nil end
  return cell, source, cursor, start, stop, lines, trailing, index, first,
    last, rows
end

function Notebook:insert_table_row()
  local cell, _, _, _, _, lines, trailing, index, first, last, rows =
    table_context(self)
  if cell == nil or index <= first + 1 or index > last then return false end
  local blanks = {}
  for _ = 1, #rows[index].cells do blanks[#blanks + 1] = "   " end
  local row = { leading = rows[index].leading, cells = blanks,
    trailing = rows[index].trailing }
  table.insert(lines, index + 1, render_table_row(row))
  return replace_cell_lines(self, cell, lines, trailing, "insert table row")
end

function Notebook:insert_table_column()
  local cell, _, cursor, start, _, lines, trailing, index, first, last, rows =
    table_context(self)
  if cell == nil then return false end
  local column = math.min(#rows[index].cells,
    table_column(lines[index], cursor, start))
  for row_index = first, last do
    local row = rows[row_index - first + 1]
    local value = row_index == first + 1 and " --- " or "   "
    table.insert(row.cells, column + 1, value)
    lines[row_index] = render_table_row(row)
  end
  return replace_cell_lines(self, cell, lines, trailing,
    "insert table column")
end

function Notebook:delete_table_row()
  local cell, _, _, _, _, lines, trailing, index, first, last =
    table_context(self)
  if cell == nil or index <= first + 1 then return false end
  table.remove(lines, index)
  return replace_cell_lines(self, cell, lines, trailing, "delete table row")
end

function Notebook:delete_table_column()
  local cell, _, cursor, start, _, lines, trailing, index, first, last, rows =
    table_context(self)
  if cell == nil or #rows[index].cells <= 1 then return false end
  local column = math.min(#rows[index].cells,
    table_column(lines[index], cursor, start))
  for row_index = first, last do
    local row = rows[row_index - first + 1]
    table.remove(row.cells, column)
    lines[row_index] = render_table_row(row)
  end
  return replace_cell_lines(self, cell, lines, trailing,
    "delete table column")
end

function Notebook:align_table_column()
  local cell, _, cursor, start, _, lines, trailing, index, first, last, rows =
    table_context(self)
  if cell == nil then return false end
  local column = math.min(#rows[index].cells,
    table_column(lines[index], cursor, start))
  local value = rows[2].cells[column]:match("^%s*(.-)%s*$")
  local next_value
  if value:match("^:%-+:$") then next_value = "---:"
  elseif value:match("^:%-+$") then next_value = ":---:"
  elseif value:match("^%-+:$") then next_value = "---"
  else next_value = ":---" end
  rows[2].cells[column] = " " .. next_value .. " "
  lines[first + 1] = render_table_row(rows[2])
  return replace_cell_lines(self, cell, lines, trailing,
    "cycle table alignment")
end

function Notebook:align_table_all(mode)
  local cell, _, _, _, _, lines, trailing, _, first, _, rows =
    table_context(self)
  if cell == nil then return false end
  local markers = { left = ":---", center = ":---:", right = "---:",
    default = "---" }
  for index, value in ipairs(rows[2].cells) do
    local marker
    if mode == "cycle" then
      value = value:match("^%s*(.-)%s*$")
      if value:match("^:%-+:$") then marker = "---:"
      elseif value:match("^:%-+$") then marker = ":---:"
      elseif value:match("^%-+:$") then marker = "---"
      else marker = ":---" end
    else
      marker = markers[mode]
    end
    rows[2].cells[index] = " " .. marker .. " "
  end
  lines[first + 1] = render_table_row(rows[2])
  return replace_cell_lines(self, cell, lines, trailing,
    "align table columns " .. mode)
end

function Notebook:move_table_column(delta)
  if delta ~= 1 and delta ~= -1 then return false end
  local cell, _, cursor, start, _, lines, trailing, index, first, last, rows =
    table_context(self)
  if cell == nil then return false end
  local column = math.min(#rows[index].cells,
    table_column(lines[index], cursor, start))
  local target = column + delta
  if target < 1 or target > #rows[index].cells then return false end
  for row_index = first, last do
    local row = rows[row_index - first + 1]
    row.cells[column], row.cells[target] =
      row.cells[target], row.cells[column]
    lines[row_index] = render_table_row(row)
  end
  return replace_cell_lines(self, cell, lines, trailing, "move table column")
end

function Notebook:duplicate_table_column()
  local cell, _, cursor, start, _, lines, trailing, index, first, last, rows =
    table_context(self)
  if cell == nil then return false end
  local column = math.min(#rows[index].cells,
    table_column(lines[index], cursor, start))
  for row_index = first, last do
    local row = rows[row_index - first + 1]
    table.insert(row.cells, column + 1, row.cells[column])
    lines[row_index] = render_table_row(row)
  end
  return replace_cell_lines(self, cell, lines, trailing,
    "duplicate table column")
end

function Notebook:delete_table()
  local cell, _, _, _, _, lines, trailing, _, first, last =
    table_context(self)
  if cell == nil then return false end
  for index = last, first, -1 do table.remove(lines, index) end
  return replace_cell_lines(self, cell, lines, trailing, "delete table")
end

function Notebook:clear_table_body()
  local cell, _, _, _, _, lines, trailing, _, first, last =
    table_context(self)
  if cell == nil or last < first + 2 then return false end
  for index = last, first + 2, -1 do table.remove(lines, index) end
  return replace_cell_lines(self, cell, lines, trailing, "clear table body")
end

local function trim_table_cell(value)
  return ((value or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

function Notebook:table_data()
  local cell, _, _, _, _, _, _, _, first, last, rows = table_context(self)
  if cell == nil then return nil, nil end
  local header, body = {}, {}
  for _, value in ipairs(rows[1].cells) do
    header[#header + 1] = trim_table_cell(value)
  end
  for row_index = first + 2, last do
    local values = {}
    for _, value in ipairs(rows[row_index - first + 1].cells) do
      values[#values + 1] = trim_table_cell(value)
    end
    body[#body + 1] = values
  end
  return header, body
end

function Notebook:table_shape()
  local header, body = self:table_data()
  if header == nil then return nil end
  return #body, #header
end

function Notebook:table_numeric_stats()
  local cell, _, cursor, start, _, lines, _, index, first, last, rows =
    table_context(self)
  if cell == nil then return nil end
  local column = math.min(#rows[1].cells,
    table_column(lines[index], cursor, start))
  local count, sum, minimum, maximum = 0, 0, nil, nil
  for row_index = first + 2, last do
    local row = rows[row_index - first + 1]
    local value = tonumber(trim_table_cell(row.cells[column] or ""))
    if value ~= nil then
      count = count + 1
      sum = sum + value
      minimum = minimum == nil and value or math.min(minimum, value)
      maximum = maximum == nil and value or math.max(maximum, value)
    end
  end
  if count == 0 then return 0, 0, nil, nil, nil end
  return count, sum, sum / count, minimum, maximum
end

function Notebook:table_column_stats()
  local cell, _, cursor, start, _, lines, _, index, first, last, rows =
    table_context(self)
  if cell == nil then return nil end
  local column = math.min(#rows[1].cells,
    table_column(lines[index], cursor, start))
  local values, unique, numbers, frequencies = {}, {}, {}, {}
  local mode, mode_count = nil, 0
  for row_index = first + 2, last do
    local row = rows[row_index - first + 1]
    local value = trim_table_cell(row.cells[column] or "")
    if value ~= "" then
      values[#values + 1] = value
      unique[value] = true
      frequencies[value] = (frequencies[value] or 0) + 1
      if frequencies[value] > mode_count then
        mode, mode_count = value, frequencies[value]
      end
      local number = tonumber(value)
      if number ~= nil then numbers[#numbers + 1] = number end
    end
  end
  local unique_count = 0
  for _ in pairs(unique) do unique_count = unique_count + 1 end
  table.sort(numbers)
  local median
  if #numbers > 0 then
    local middle = math.floor((#numbers + 1) / 2)
    if #numbers % 2 == 1 then
      median = numbers[middle]
    else
      median = (numbers[middle] + numbers[middle + 1]) / 2
    end
  end
  return #values, unique_count, #numbers, median, mode
end

function Notebook:table_json(objects)
  local header, body = self:table_data()
  if header == nil then return nil end
  local values = {}
  for _, row in ipairs(body) do
    if objects then
      local item = {}
      for index, key in ipairs(header) do item[key] = row[index] or "" end
      values[#values + 1] = item
    else
      values[#values + 1] = row
    end
  end
  return require("notebook.json").encode(values)
end

local function escape_table_html(value)
  return value:gsub("&", "&amp;"):gsub("<", "&lt;")
    :gsub(">", "&gt;"):gsub('"', "&quot;")
end

function Notebook:table_html()
  local header, body = self:table_data()
  if header == nil then return nil end
  local lines = { "<table>", "<thead><tr>" }
  for _, value in ipairs(header) do
    lines[#lines + 1] = "<th>" .. escape_table_html(value) .. "</th>"
  end
  lines[#lines + 1] = "</tr></thead><tbody>"
  for _, row in ipairs(body) do
    lines[#lines + 1] = "<tr>"
    for _, value in ipairs(row) do
      lines[#lines + 1] = "<td>" .. escape_table_html(value) .. "</td>"
    end
    lines[#lines + 1] = "</tr>"
  end
  lines[#lines + 1] = "</tbody></table>"
  return table.concat(lines, "\n")
end

function Notebook:table_lua()
  local _, body = self:table_data()
  if body == nil then return nil end
  local lines = { "{" }
  for _, row in ipairs(body) do
    local values = {}
    for _, value in ipairs(row) do values[#values + 1] = string.format("%q", value) end
    lines[#lines + 1] = "  { " .. table.concat(values, ", ") .. " },"
  end
  lines[#lines + 1] = "}"
  return table.concat(lines, "\n")
end

function Notebook:table_markdown_list()
  local header, body = self:table_data()
  if header == nil then return nil end
  local lines = {}
  for _, row in ipairs(body) do
    local parts = {}
    for index, key in ipairs(header) do
      local value = row[index] or ""
      if value ~= "" then parts[#parts + 1] = key .. ": " .. value end
    end
    if #parts > 0 then lines[#lines + 1] = "- " .. table.concat(parts, " · ") end
  end
  return table.concat(lines, "\n")
end

function Notebook:trim_table_cells()
  local cell, _, _, _, _, lines, trailing, _, first, last, rows =
    table_context(self)
  if cell == nil then return false end
  for row_index = first, last do
    local row = rows[row_index - first + 1]
    for index, value in ipairs(row.cells) do
      row.cells[index] = trim_table_cell(value)
    end
    lines[row_index] = render_table_row(row)
  end
  return replace_cell_lines(self, cell, lines, trailing, "trim table cells")
end

function Notebook:fill_table_headers()
  local cell, _, _, _, _, lines, trailing, _, first, _, rows =
    table_context(self)
  if cell == nil then return false end
  for index, value in ipairs(rows[1].cells) do
    if trim_table_cell(value) == "" then
      rows[1].cells[index] = " Column " .. index .. " "
    end
  end
  lines[first] = render_table_row(rows[1])
  return replace_cell_lines(self, cell, lines, trailing, "fill table headers")
end

function Notebook:title_table_headers()
  local cell, _, _, _, _, lines, trailing, _, first, _, rows =
    table_context(self)
  if cell == nil then return false end
  for index, value in ipairs(rows[1].cells) do
    local indent, text, suffix = value:match("^(%s*)(.-)(%s*)$")
    text = text:gsub("(%a)([%w']*)", function(first_word, rest)
      return first_word:upper() .. rest:lower()
    end)
    rows[1].cells[index] = indent .. text .. suffix
  end
  lines[first] = render_table_row(rows[1])
  return replace_cell_lines(self, cell, lines, trailing, "title table headers")
end

function Notebook:remove_empty_table_rows()
  local cell, _, _, _, _, lines, trailing, _, first, last, rows =
    table_context(self)
  if cell == nil then return false end
  local removed = false
  for row_index = last, first + 2, -1 do
    local row = rows[row_index - first + 1]
    local empty = true
    for _, value in ipairs(row.cells) do
      if trim_table_cell(value) ~= "" then empty = false; break end
    end
    if empty then table.remove(lines, row_index); removed = true end
  end
  if not removed then return false end
  return replace_cell_lines(self, cell, lines, trailing,
    "remove empty table rows")
end

function Notebook:remove_empty_table_columns()
  local cell, _, _, _, _, lines, trailing, _, first, last, rows =
    table_context(self)
  if cell == nil then return false end
  local count = #rows[1].cells
  local keep = {}
  for column = 1, count do
    local empty = true
    for row_index = first, last do
      if row_index ~= first + 1 then
        local row = rows[row_index - first + 1]
        if trim_table_cell(row.cells[column] or "") ~= "" then
          empty = false; break
        end
      end
    end
    if not empty then keep[#keep + 1] = column end
  end
  if #keep == 0 or #keep == count then return false end
  for row_index = first, last do
    local row = rows[row_index - first + 1]
    local cells = {}
    for _, column in ipairs(keep) do cells[#cells + 1] = row.cells[column] end
    row.cells = cells
    lines[row_index] = render_table_row(row)
  end
  return replace_cell_lines(self, cell, lines, trailing,
    "remove empty table columns")
end

function Notebook:table_delimited(separator)
  local cell, _, _, _, _, _, _, _, first, last, rows = table_context(self)
  if cell == nil then return nil end
  local lines = {}
  for row_index = first, last do
    if row_index == first + 1 then
      -- Delimiter row is not data.
    else
      local row = rows[row_index - first + 1]
      local values = {}
      for _, value in ipairs(row.cells) do
        value = value:gsub("^%s+", ""):gsub("%s+$", "")
        if separator == "," and
           (value:find(",", 1, true) or value:find('"', 1, true) or
            value:find("\n", 1, true)) then
          value = '"' .. value:gsub('"', '""') .. '"'
        end
        values[#values + 1] = value
      end
      lines[#lines + 1] = table.concat(values, separator)
    end
  end
  return table.concat(lines, "\n")
end

function Notebook:sort_table_columns(descending)
  local cell, _, _, _, _, lines, trailing, _, first, last, rows =
    table_context(self)
  if cell == nil then return false end
  local count = #rows[1].cells
  local order = {}
  for index = 1, count do order[index] = index end
  table.sort(order, function(a, b)
    local left = rows[1].cells[a]:gsub("^%s+", ""):gsub("%s+$", "")
    local right = rows[1].cells[b]:gsub("^%s+", ""):gsub("%s+$", "")
    if descending then return left > right end
    return left < right
  end)
  for row_index = first, last do
    local row = rows[row_index - first + 1]
    local cells = {}
    for _, column in ipairs(order) do cells[#cells + 1] = row.cells[column] end
    row.cells = cells
    lines[row_index] = render_table_row(row)
  end
  return replace_cell_lines(self, cell, lines, trailing,
    descending and "sort table columns descending" or
    "sort table columns ascending")
end

function Notebook:normalize_table()
  local cell, _, _, _, _, lines, trailing, _, first, last, rows =
    table_context(self)
  if cell == nil then return false end
  local count = 0
  for _, row in ipairs(rows) do count = math.max(count, #row.cells) end
  for row_index = first, last do
    local row = rows[row_index - first + 1]
    local delimiter = row_index == first + 1
    while #row.cells < count do
      row.cells[#row.cells + 1] = delimiter and " --- " or "   "
    end
    lines[row_index] = render_table_row(row)
  end
  return replace_cell_lines(self, cell, lines, trailing, "normalize table")
end

function Notebook:move_table_row(delta)
  if delta ~= 1 and delta ~= -1 then return false end
  local cell, _, _, _, _, lines, trailing, index, first, last =
    table_context(self)
  if cell == nil or index <= first + 1 then return false end
  local target = index + delta
  if target <= first + 1 or target > last then return false end
  lines[index], lines[target] = lines[target], lines[index]
  return replace_cell_lines(self, cell, lines, trailing, "move table row")
end

function Notebook:duplicate_table_row()
  local cell, _, _, _, _, lines, trailing, index, first =
    table_context(self)
  if cell == nil or index <= first + 1 then return false end
  table.insert(lines, index + 1, lines[index])
  return replace_cell_lines(self, cell, lines, trailing,
    "duplicate table row")
end

function Notebook:sort_table_rows_numeric(descending)
  local cell, _, cursor, start, _, lines, trailing, index, first, last =
    table_context(self)
  if cell == nil then return false end
  local column = math.min(#parse_table_row(lines[index]).cells,
    table_column(lines[index], cursor, start))
  local function value_of(line)
    local row = parse_table_row(line)
    return trim_table_cell(row and row.cells[column] or "")
  end
  local rows = {}
  for row_index = first + 2, last do
    rows[#rows + 1] = lines[row_index]
  end
  table.sort(rows, function(a, b)
    local left, right = value_of(a), value_of(b)
    local left_number, right_number = tonumber(left), tonumber(right)
    if left_number ~= nil and right_number ~= nil then
      if descending then return left_number > right_number end
      return left_number < right_number
    end
    if left_number ~= nil then return true end
    if right_number ~= nil then return false end
    if descending then return left > right end
    return left < right
  end)
  for offset, line in ipairs(rows) do
    lines[first + 1 + offset] = line
  end
  return replace_cell_lines(self, cell, lines, trailing,
    descending and "sort table rows numeric descending" or
    "sort table rows numeric ascending")
end

function Notebook:reverse_table_rows()
  local cell, _, _, _, _, lines, trailing, _, first, last =
    table_context(self)
  if cell == nil or last < first + 2 then return false end
  local rows = {}
  for row_index = first + 2, last do rows[#rows + 1] = lines[row_index] end
  for index = 1, #rows do
    lines[first + 1 + index] = rows[#rows - index + 1]
  end
  return replace_cell_lines(self, cell, lines, trailing, "reverse table rows")
end

function Notebook:dedupe_table_rows(by_column)
  local cell, _, cursor, start, _, lines, trailing, index, first, last =
    table_context(self)
  if cell == nil then return false end
  local column
  if by_column then
    column = math.min(#parse_table_row(lines[index]).cells,
      table_column(lines[index], cursor, start))
  end
  local seen, kept, removed = {}, {}, false
  for row_index = first + 2, last do
    local row = parse_table_row(lines[row_index])
    local key
    if column ~= nil then
      key = trim_table_cell(row.cells[column] or "")
    else
      local values = {}
      for _, value in ipairs(row.cells) do
        values[#values + 1] = trim_table_cell(value)
      end
      key = table.concat(values, "\0")
    end
    if seen[key] then
      removed = true
    else
      seen[key] = true
      kept[#kept + 1] = lines[row_index]
    end
  end
  if not removed then return false end
  local write = first + 2
  for _, line in ipairs(kept) do lines[write] = line; write = write + 1 end
  while #lines >= write and write <= last do
    table.remove(lines, write)
  end
  return replace_cell_lines(self, cell, lines, trailing,
    by_column and "dedupe table rows by column" or "dedupe table rows")
end

function Notebook:sort_table_rows(descending)
  local cell, _, cursor, start, _, lines, trailing, index, first, last =
    table_context(self)
  if cell == nil then return false end
  local column = math.min(#parse_table_row(lines[index]).cells,
    table_column(lines[index], cursor, start))
  local function key(line)
    local row = parse_table_row(line)
    local value = row and row.cells[column] or ""
    return value:gsub("^%s+", ""):gsub("%s+$", "")
  end
  local rows = {}
  for row_index = first + 2, last do
    rows[#rows + 1] = lines[row_index]
  end
  table.sort(rows, function(a, b)
    local left, right = key(a), key(b)
    if descending then return left > right end
    return left < right
  end)
  for offset, line in ipairs(rows) do
    lines[first + 1 + offset] = line
  end
  return replace_cell_lines(self, cell, lines, trailing,
    descending and "sort table rows descending" or "sort table rows ascending")
end

local function set_task_state(notebook, mode)
  local cell = notebook:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local lines, trailing = cell_lines(cell.source or "")
  local changed = false
  for index, line in ipairs(lines) do
    local prefix, check, space, text =
      line:match("^(%s*%-%s*)%[([ xX])%](%s*)(.*)$")
    if check ~= nil then
      local next_check = check
      if mode == "check" then next_check = "x"
      elseif mode == "uncheck" then next_check = " "
      elseif mode == "toggle" then
        next_check = check == " " and "x" or " "
      end
      if next_check ~= check then
        lines[index] = prefix .. "[" .. next_check .. "]" .. space .. text
        changed = true
      end
    end
  end
  if not changed then return false end
  return replace_cell_lines(notebook, cell, lines, trailing,
    "set task items " .. mode)
end

function Notebook:check_all_tasks() return set_task_state(self, "check") end
function Notebook:uncheck_all_tasks() return set_task_state(self, "uncheck") end
function Notebook:toggle_all_tasks() return set_task_state(self, "toggle") end

function Notebook:tasks_to_bullets()
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local lines, trailing = cell_lines(cell.source or "")
  local changed = false
  for index, line in ipairs(lines) do
    local prefix, check, space, text =
      line:match("^(%s*%-%s*)%[([ xX])%](%s*)(.*)$")
    if check ~= nil then
      lines[index] = prefix .. text
      changed = true
    end
  end
  if not changed then return false end
  return replace_cell_lines(self, cell, lines, trailing,
    "convert tasks to bullets")
end

function Notebook:bullets_to_tasks()
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local lines, trailing = cell_lines(cell.source or "")
  local changed = false
  for index, line in ipairs(lines) do
    local prefix, rest = line:match("^(%s*%-%s*)(.*)$")
    if prefix ~= nil and not rest:match("^%[") then
      lines[index] = prefix .. "[ ] " .. rest
      changed = true
    end
  end
  if not changed then return false end
  return replace_cell_lines(self, cell, lines, trailing,
    "convert bullets to tasks")
end

function Notebook:sort_cell_lines(descending)
  local cell = self:selected()
  if cell == nil or (cell.kind ~= "code" and cell.kind ~= "markdown") then
    return false
  end
  local lines, trailing = cell_lines(cell.source or "")
  table.sort(lines, function(a, b)
    if descending then return a > b end
    return a < b
  end)
  return replace_cell_lines(self, cell, lines, trailing,
    descending and "sort lines descending" or "sort lines ascending")
end

function Notebook:sort_cell_lines_by(mode)
  local cell = self:selected()
  if cell == nil or (cell.kind ~= "code" and cell.kind ~= "markdown") then
    return false
  end
  local lines, trailing = cell_lines(cell.source or "")
  table.sort(lines, function(a, b)
    if mode == "nocase" then
      local left, right = a:lower(), b:lower()
      if left == right then return a < b end
      return left < right
    elseif mode == "length-asc" or mode == "length-desc" then
      if #a == #b then return a < b end
      if mode == "length-desc" then return #a > #b end
      return #a < #b
    elseif mode == "numeric-asc" or mode == "numeric-desc" then
      local left, right = tonumber(a), tonumber(b)
      if left ~= nil and right ~= nil then
        if left == right then return a < b end
        if mode == "numeric-desc" then return left > right end
        return left < right
      end
      if left ~= nil then return true end
      if right ~= nil then return false end
      return a < b
    end
    return a < b
  end)
  return replace_cell_lines(self, cell, lines, trailing,
    "sort lines " .. mode)
end

function Notebook:reverse_cell_lines()
  local cell = self:selected()
  if cell == nil or (cell.kind ~= "code" and cell.kind ~= "markdown") then
    return false
  end
  local lines, trailing = cell_lines(cell.source or "")
  local reversed = {}
  for index = #lines, 1, -1 do reversed[#reversed + 1] = lines[index] end
  return replace_cell_lines(self, cell, reversed, trailing, "reverse lines")
end

function Notebook:dedupe_cell_lines()
  local cell = self:selected()
  if cell == nil or (cell.kind ~= "code" and cell.kind ~= "markdown") then
    return false
  end
  local lines, trailing = cell_lines(cell.source or "")
  local seen, unique = {}, {}
  for _, line in ipairs(lines) do
    if not seen[line] then
      seen[line] = true
      unique[#unique + 1] = line
    end
  end
  return replace_cell_lines(self, cell, unique, trailing, "dedupe lines")
end

function Notebook:remove_blank_lines()
  local cell = self:selected()
  if cell == nil or (cell.kind ~= "code" and cell.kind ~= "markdown") then
    return false
  end
  local lines, trailing = cell_lines(cell.source or "")
  local kept = {}
  for _, line in ipairs(lines) do
    if line:match("%S") then kept[#kept + 1] = line end
  end
  return replace_cell_lines(self, cell, kept, trailing, "remove blank lines")
end

local function list_parts(line)
  local indent, marker, space, text =
    line:match("^(%s*)([%-%*%+])(%s+)(.*)$")
  if marker == nil then
    indent, marker, space, text =
      line:match("^(%s*)(%d+[%.%)])(%s+)(.*)$")
  end
  if marker == nil then return nil end
  return indent, marker, space, text
end

function Notebook:indent_list_item(delta)
  if delta ~= 1 and delta ~= -1 then return false end
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local cursor = cell.cursor or (#source + 1)
  local start, stop = line_bounds(source, cursor)
  local line = source:sub(start, stop)
  local indent, marker, space, text = list_parts(line)
  if marker == nil then return false end
  local replacement
  if delta > 0 then
    replacement = "  " .. indent .. marker .. space .. text
  else
    local stripped = indent:gsub("^  ", "", 1)
    if stripped == indent then stripped = indent:gsub("^ ", "", 1) end
    if stripped == indent then return false end
    replacement = stripped .. marker .. space .. text
  end
  self:push_undo(delta > 0 and "indent list item" or "outdent list item")
  cell.source = source:sub(1, start - 1) .. replacement ..
    source:sub(stop + 1)
  cell.cursor = math.max(start, cursor + #replacement - #line)
  self.dirty = true
  return true
end

function Notebook:set_list_style(style)
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local cursor = cell.cursor or (#source + 1)
  local start, stop = line_bounds(source, cursor)
  local line = source:sub(start, stop)
  local indent, marker, space, text = list_parts(line)
  if marker == nil then return false end
  local replacement
  if style == "bullet" then
    replacement = indent .. "-" .. space .. text
  elseif style == "ordered" then
    replacement = indent .. "1." .. space .. text
  else
    return false
  end
  self:push_undo("change list style")
  cell.source = source:sub(1, start - 1) .. replacement ..
    source:sub(stop + 1)
  cell.cursor = math.max(start, cursor + #replacement - #line)
  self.dirty = true
  return true
end

function Notebook:renumber_ordered_list()
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local lines, trailing = cell_lines(cell.source or "")
  local counters = {}
  local changed = false
  for index, line in ipairs(lines) do
    local indent, marker, space, text = list_parts(line)
    if marker ~= nil and marker:match("^%d+[.)]$") then
      counters[indent] = (counters[indent] or 0) + 1
      local punctuation = marker:sub(-1)
      local replacement = indent .. counters[indent] .. punctuation .. space ..
        text
      if replacement ~= line then
        lines[index] = replacement
        changed = true
      end
    end
  end
  if not changed then return false end
  return replace_cell_lines(self, cell, lines, trailing,
    "renumber ordered list")
end

function Notebook:indent_cell(delta)
  if delta ~= 1 and delta ~= -1 then return false end
  local cell = self:selected()
  if cell == nil or (cell.kind ~= "code" and cell.kind ~= "markdown") then
    return false
  end
  local source = cell.source or ""
  local lines, trailing = cell_lines(source)
  local changed = false
  for index, line in ipairs(lines) do
    if line:match("%S") then
      if delta > 0 then
        lines[index] = "  " .. line
        changed = true
      else
        local stripped = line:gsub("^\t", "", 1):gsub("^  ", "", 1)
        if stripped == line then stripped = line:gsub("^ ", "", 1) end
        if stripped ~= line then
          lines[index] = stripped
          changed = true
        end
      end
    end
  end
  if not changed then return false end
  return replace_cell_lines(self, cell, lines, trailing,
    delta > 0 and "indent cell" or "outdent cell")
end

function Notebook:dedent_cell()
  local cell = self:selected()
  if cell == nil or (cell.kind ~= "code" and cell.kind ~= "markdown") then
    return false
  end
  local lines, trailing = cell_lines(cell.source or "")
  local minimum
  for _, line in ipairs(lines) do
    if line:match("%S") then
      local spaces = #(line:match("^ *"))
      minimum = minimum == nil and spaces or math.min(minimum, spaces)
    end
  end
  if minimum == nil or minimum == 0 then return false end
  for index, line in ipairs(lines) do
    if line:match("%S") then lines[index] = line:sub(minimum + 1) end
  end
  return replace_cell_lines(self, cell, lines, trailing, "dedent cell")
end

function Notebook:trim_leading_blank_lines()
  local cell = self:selected()
  if cell == nil or (cell.kind ~= "code" and cell.kind ~= "markdown") then
    return false
  end
  local lines, trailing = cell_lines(cell.source or "")
  local changed = false
  while #lines > 0 and not lines[1]:match("%S") do
    table.remove(lines, 1)
    changed = true
  end
  if not changed then return false end
  return replace_cell_lines(self, cell, lines, trailing,
    "trim leading blank lines")
end

function Notebook:trim_trailing_blank_lines()
  local cell = self:selected()
  if cell == nil or (cell.kind ~= "code" and cell.kind ~= "markdown") then
    return false
  end
  local lines, trailing = cell_lines(cell.source or "")
  local changed = false
  while #lines > 0 and not lines[#lines]:match("%S") do
    table.remove(lines)
    changed = true
  end
  if not changed then return false end
  return replace_cell_lines(self, cell, lines, trailing,
    "trim trailing blank lines")
end

function Notebook:move_word(delta)
  if delta ~= 1 and delta ~= -1 then return false end
  local cell = self:selected()
  if cell == nil or (cell.kind ~= "code" and cell.kind ~= "markdown") then
    return false
  end
  local source = cell.source or ""
  cell.cursor = word_boundary(source, cell.cursor or (#source + 1), delta)
  return true
end

function Notebook:delete_word(delta)
  if delta ~= 1 and delta ~= -1 then return false end
  local cell = self:selected()
  if cell == nil or (cell.kind ~= "code" and cell.kind ~= "markdown") then
    return false
  end
  local source = cell.source or ""
  local cursor = cell.cursor or (#source + 1)
  local target = word_boundary(source, cursor, delta)
  if target == cursor then return false end
  local first, last = math.min(cursor, target), math.max(cursor, target)
  self:push_undo(delta > 0 and "delete next word" or "delete previous word")
  cell.source = source:sub(1, first - 1) .. source:sub(last)
  cell.cursor = first
  self.dirty = true
  return true
end

function Notebook:cursor_cell_start()
  local cell = self:selected()
  if cell == nil then return false end
  cell.cursor = 1
  return true
end

function Notebook:cursor_cell_end()
  local cell = self:selected()
  if cell == nil then return false end
  cell.cursor = #(cell.source or "") + 1
  return true
end

function Notebook:join_line()
  local cell = self:selected()
  if cell == nil or (cell.kind ~= "code" and cell.kind ~= "markdown") then
    return false
  end
  local source = cell.source or ""
  local cursor = cell.cursor or (#source + 1)
  local start, stop = line_bounds(source, cursor)
  local newline = source:find("\n", stop + 1, true)
  if newline == nil then return false end
  local next_start = newline + 1
  local next_stop = source:find("\n", next_start, true)
  next_stop = (next_stop and next_stop - 1) or #source
  local next_text = source:sub(next_start, next_stop):gsub("^%s+", "")
  local separator = (#next_text > 0 and stop >= start) and " " or ""
  self:push_undo("join line")
  cell.source = source:sub(1, stop) .. separator .. next_text ..
    source:sub(next_stop + 1)
  cell.cursor = math.min(#cell.source + 1, stop + #separator + 1)
  self.dirty = true
  return true
end

local function heading_line_entries(source)
  local entries, offsets, fenced = {}, line_offsets(source), false
  for index = 1, #offsets do
    local start = offsets[index]
    local stop = offsets[index + 1]
    local line = source:sub(start, (stop or (#source + 1)) - 1)
    local fence = line:match("^%s*```") or line:match("^%s*~~~")
    if fence then
      fenced = not fenced
    elseif not fenced then
      local _, hashes = line:match("^%s*([%*~=`]*)(#+)%s+")
      if hashes ~= nil then
        entries[#entries + 1] = { line = index, start = start, level = #hashes }
      end
    end
  end
  return entries, offsets
end

local function section_bounds(source, cursor)
  local entries, offsets = heading_line_entries(source)
  local current
  for _, entry in ipairs(entries) do
    if entry.start <= cursor then current = entry else break end
  end
  if current == nil then return nil end
  local last_line = #offsets
  for _, entry in ipairs(entries) do
    if entry.start > current.start and entry.level <= current.level then
      last_line = entry.line - 1
      break
    end
  end
  local end_offset = (offsets[last_line + 1] or (#source + 1)) - 1
  while end_offset >= current.start and
    source:sub(end_offset, end_offset):match("%s") do
    end_offset = end_offset - 1
  end
  return current.start, end_offset
end

function Notebook:set_current_section_callout(kind)
  local labels = { note = "NOTE", tip = "TIP", important = "IMPORTANT",
    warning = "WARNING", caution = "CAUTION" }
  local label = labels[kind]
  if label == nil then return false end
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local start, stop = section_bounds(source, cell.cursor or 1)
  if start == nil then return false end
  local body = {}
  for line in (source:sub(start, stop) .. "\n"):gmatch("(.-)\n") do
    body[#body + 1] = "> " .. line
  end
  if #body > 0 and body[#body] == "> " then table.remove(body) end
  local changed = "> [!" .. label .. "]\n" .. table.concat(body, "\n")
  self:push_undo("convert section to " .. kind .. " callout")
  cell.source = source:sub(1, start - 1) .. changed .. source:sub(stop + 1)
  cell.cursor = start
  self.dirty = true
  return true
end

function Notebook:set_current_section_prefix(mode)
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local start, stop = section_bounds(source, cell.cursor or 1)
  if start == nil then return false end
  local text = source:sub(start, stop)
  local lines, count = {}, 0
  for line in (text .. "\n"):gmatch("(.-)\n") do
    local indent, rest = line:match("^(%s*)(.*)$")
    rest = rest:gsub("^#+%s+", ""):gsub("^>%s?", "")
      :gsub("^[-*+]%s+", ""):gsub("^%d+[%.%)]%s+", "")
    local prefix
    if mode == "quote" then prefix = "> "
    elseif mode == "bullet" then prefix = "- "
    elseif mode == "ordered" then
      count = count + 1
      prefix = count .. ". "
    elseif mode == "task" then prefix = "- [ ] "
    elseif mode == "plain" then prefix = ""
    else return false end
    lines[#lines + 1] = indent .. prefix .. rest
  end
  if #lines > 0 and lines[#lines] == "" then table.remove(lines) end
  local changed = table.concat(lines, "\n")
  if changed == text then return false end
  self:push_undo("set section prefix")
  cell.source = source:sub(1, start - 1) .. changed .. source:sub(stop + 1)
  cell.cursor = start
  self.dirty = true
  return true
end

function Notebook:style_current_section(style)
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local start, stop = section_bounds(source, cell.cursor or 1)
  if start == nil then return false end
  local marker
  if style == "bold" then marker = "**"
  elseif style == "italic" then marker = "*"
  elseif style == "code" then marker = "`"
  elseif style == "strike" then marker = "~~"
  elseif style == "highlight" then marker = "=="
  else return false end
  local text = source:sub(start, stop)
  local length = #marker
  if text:sub(1, length) == marker and text:sub(-length) == marker and
    #text > length * 2 then
    text = text:sub(length + 1, -length - 1)
  else
    text = marker .. text .. marker
  end
  self:push_undo("style section")
  cell.source = source:sub(1, start - 1) .. text .. source:sub(stop + 1)
  cell.cursor = math.min(#cell.source + 1, start + length)
  self.dirty = true
  return true
end

function Notebook:keep_current_section_body_sentence_word_band(key)
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local start, stop = section_bounds(source, cell.cursor or 1)
  if start == nil then return false end
  local text = source:sub(start, stop)
  local heading, body = text:match("^(.-)\n(.*)$")
  if heading == nil or not heading:match("^%s*#+%s+") then
    heading, body = "", text
  end
  if body == "" then return false end
  local changed = require("notebook.format").section_keep_sentences_in_word_count_band(body, key)
  if changed == nil or changed == "" or changed == body then return false end
  if heading ~= "" then changed = heading .. "\n" .. changed end
  return self:replace_current_section(changed)
end

function Notebook:remove_current_section_body_sentence_word_band(key)
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local start, stop = section_bounds(source, cell.cursor or 1)
  if start == nil then return false end
  local text = source:sub(start, stop)
  local heading, body = text:match("^(.-)\n(.*)$")
  if heading == nil or not heading:match("^%s*#+%s+") then
    heading, body = "", text
  end
  if body == "" then return false end
  local changed = require("notebook.format").section_remove_sentences_in_word_count_band(body, key)
  if changed == nil or changed == body then return false end
  if heading ~= "" then changed = heading .. "\n" .. changed end
  return self:replace_current_section(changed)
end

function Notebook:keep_current_section_body_marker_band(marker)
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local start, stop = section_bounds(source, cell.cursor or 1)
  if start == nil then return false end
  local text = source:sub(start, stop)
  local heading, body = text:match("^(.-)\n(.*)$")
  if heading == nil or not heading:match("^%s*#+%s+") then
    heading, body = "", text
  end
  if body == "" then return false end
  local changed = require("notebook.format").section_lines_with_marker(body, marker)
  if changed == nil or changed == "" or changed == body then return false end
  if heading ~= "" then changed = heading .. "\n" .. changed end
  return self:replace_current_section(changed)
end

function Notebook:remove_current_section_body_marker_band(marker)
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local start, stop = section_bounds(source, cell.cursor or 1)
  if start == nil then return false end
  local text = source:sub(start, stop)
  local heading, body = text:match("^(.-)\n(.*)$")
  if heading == nil or not heading:match("^%s*#+%s+") then
    heading, body = "", text
  end
  if body == "" then return false end
  local changed = require("notebook.format").section_remove_lines_with_marker(body, marker)
  if changed == nil or changed == body then return false end
  if heading ~= "" then changed = heading .. "\n" .. changed end
  return self:replace_current_section(changed)
end

function Notebook:keep_current_section_body_inline_markup_band(key)
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local start, stop = section_bounds(source, cell.cursor or 1)
  if start == nil then return false end
  local text = source:sub(start, stop)
  local heading, body = text:match("^(.-)\n(.*)$")
  if heading == nil or not heading:match("^%s*#+%s+") then
    heading, body = "", text
  end
  if body == "" then return false end
  local changed = require("notebook.format").section_inline_markup_lines(body, key)
  if changed == nil or changed == "" or changed == body then return false end
  if heading ~= "" then changed = heading .. "\n" .. changed end
  return self:replace_current_section(changed)
end

function Notebook:remove_current_section_body_inline_markup_band(key)
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local start, stop = section_bounds(source, cell.cursor or 1)
  if start == nil then return false end
  local text = source:sub(start, stop)
  local heading, body = text:match("^(.-)\n(.*)$")
  if heading == nil or not heading:match("^%s*#+%s+") then
    heading, body = "", text
  end
  if body == "" then return false end
  local changed = require("notebook.format").section_remove_inline_markup_lines(body, key)
  if changed == nil or changed == body then return false end
  if heading ~= "" then changed = heading .. "\n" .. changed end
  return self:replace_current_section(changed)
end

function Notebook:keep_current_section_body_line_ending_band(punctuation)
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local start, stop = section_bounds(source, cell.cursor or 1)
  if start == nil then return false end
  local text = source:sub(start, stop)
  local heading, body = text:match("^(.-)\n(.*)$")
  if heading == nil or not heading:match("^%s*#+%s+") then
    heading, body = "", text
  end
  if body == "" then return false end
  local changed = require("notebook.format").section_lines_ending_with(body, punctuation)
  if changed == nil or changed == "" or changed == body then return false end
  if heading ~= "" then changed = heading .. "\n" .. changed end
  return self:replace_current_section(changed)
end

function Notebook:remove_current_section_body_line_ending_band(punctuation)
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local start, stop = section_bounds(source, cell.cursor or 1)
  if start == nil then return false end
  local text = source:sub(start, stop)
  local heading, body = text:match("^(.-)\n(.*)$")
  if heading == nil or not heading:match("^%s*#+%s+") then
    heading, body = "", text
  end
  if body == "" then return false end
  local changed = require("notebook.format").section_remove_lines_ending_with(body, punctuation)
  if changed == nil or changed == body then return false end
  if heading ~= "" then changed = heading .. "\n" .. changed end
  return self:replace_current_section(changed)
end

function Notebook:keep_current_section_body_word_frequency_band(key)
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local start, stop = section_bounds(source, cell.cursor or 1)
  if start == nil then return false end
  local text = source:sub(start, stop)
  local heading, body = text:match("^(.-)\n(.*)$")
  if heading == nil or not heading:match("^%s*#+%s+") then
    heading, body = "", text
  end
  if body == "" then return false end
  local changed = require("notebook.format").section_keep_words_in_frequency_band(body, key)
  if changed == nil or changed == "" or changed == body then return false end
  if heading ~= "" then changed = heading .. "\n" .. changed end
  return self:replace_current_section(changed)
end

function Notebook:remove_current_section_body_word_frequency_band(key)
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local start, stop = section_bounds(source, cell.cursor or 1)
  if start == nil then return false end
  local text = source:sub(start, stop)
  local heading, body = text:match("^(.-)\n(.*)$")
  if heading == nil or not heading:match("^%s*#+%s+") then
    heading, body = "", text
  end
  if body == "" then return false end
  local changed = require("notebook.format").section_remove_words_in_frequency_band(body, key)
  if changed == nil or changed == body then return false end
  if heading ~= "" then changed = heading .. "\n" .. changed end
  return self:replace_current_section(changed)
end

function Notebook:keep_current_section_body_paragraph_length_band(key)
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local start, stop = section_bounds(source, cell.cursor or 1)
  if start == nil then return false end
  local text = source:sub(start, stop)
  local heading, body = text:match("^(.-)\n(.*)$")
  if heading == nil or not heading:match("^%s*#+%s+") then
    heading, body = "", text
  end
  if body == "" then return false end
  local changed = require("notebook.format").section_paragraphs_in_length_band(body, key)
  if changed == nil or changed == "" or changed == body then return false end
  if heading ~= "" then changed = heading .. "\n" .. changed end
  return self:replace_current_section(changed)
end

function Notebook:remove_current_section_body_paragraph_length_band(key)
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local start, stop = section_bounds(source, cell.cursor or 1)
  if start == nil then return false end
  local text = source:sub(start, stop)
  local heading, body = text:match("^(.-)\n(.*)$")
  if heading == nil or not heading:match("^%s*#+%s+") then
    heading, body = "", text
  end
  if body == "" then return false end
  local changed = require("notebook.format").section_remove_paragraphs_in_length_band(body, key)
  if changed == nil or changed == body then return false end
  if heading ~= "" then changed = heading .. "\n" .. changed end
  return self:replace_current_section(changed)
end

function Notebook:keep_current_section_body_word_length_band(key)
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local start, stop = section_bounds(source, cell.cursor or 1)
  if start == nil then return false end
  local text = source:sub(start, stop)
  local heading, body = text:match("^(.-)\n(.*)$")
  if heading == nil or not heading:match("^%s*#+%s+") then
    heading, body = "", text
  end
  if body == "" then return false end
  local changed = require("notebook.format").section_keep_words_in_word_length_band(body, key)
  if changed == nil or changed == "" or changed == body then return false end
  if heading ~= "" then changed = heading .. "\n" .. changed end
  return self:replace_current_section(changed)
end

function Notebook:keep_current_section_body_word_case_band(key)
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local start, stop = section_bounds(source, cell.cursor or 1)
  if start == nil then return false end
  local text = source:sub(start, stop)
  local heading, body = text:match("^(.-)\n(.*)$")
  if heading == nil or not heading:match("^%s*#+%s+") then
    heading, body = "", text
  end
  if body == "" then return false end
  local changed = require("notebook.format").section_words_in_case_band(body, key)
  if changed == nil or changed == "" or changed == body then return false end
  if heading ~= "" then changed = heading .. "\n" .. changed end
  return self:replace_current_section(changed)
end

function Notebook:keep_current_section_body_list_band(key)
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local start, stop = section_bounds(source, cell.cursor or 1)
  if start == nil then return false end
  local text = source:sub(start, stop)
  local heading, body = text:match("^(.-)\n(.*)$")
  if heading == nil or not heading:match("^%s*#+%s+") then
    heading, body = "", text
  end
  if body == "" then return false end
  local changed = require("notebook.format").section_list_lines(body, key)
  if changed == nil or changed == "" or changed == body then return false end
  if heading ~= "" then changed = heading .. "\n" .. changed end
  return self:replace_current_section(changed)
end

function Notebook:remove_current_section_body_list_band(key)
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local start, stop = section_bounds(source, cell.cursor or 1)
  if start == nil then return false end
  local text = source:sub(start, stop)
  local heading, body = text:match("^(.-)\n(.*)$")
  if heading == nil or not heading:match("^%s*#+%s+") then
    heading, body = "", text
  end
  if body == "" then return false end
  local changed = require("notebook.format").section_remove_list_lines(body, key)
  if changed == nil or changed == body then return false end
  if heading ~= "" then changed = heading .. "\n" .. changed end
  return self:replace_current_section(changed)
end

function Notebook:keep_current_section_body_sentence_ending_band(key)
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local start, stop = section_bounds(source, cell.cursor or 1)
  if start == nil then return false end
  local text = source:sub(start, stop)
  local heading, body = text:match("^(.-)\n(.*)$")
  if heading == nil or not heading:match("^%s*#+%s+") then
    heading, body = "", text
  end
  if body == "" then return false end
  local changed = require("notebook.format").section_sentences_with_ending(body, key)
  if changed == nil or changed == "" or changed == body then return false end
  if heading ~= "" then changed = heading .. "\n" .. changed end
  return self:replace_current_section(changed)
end

function Notebook:remove_current_section_body_sentence_ending_band(key)
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local start, stop = section_bounds(source, cell.cursor or 1)
  if start == nil then return false end
  local text = source:sub(start, stop)
  local heading, body = text:match("^(.-)\n(.*)$")
  if heading == nil or not heading:match("^%s*#+%s+") then
    heading, body = "", text
  end
  if body == "" then return false end
  local changed = require("notebook.format").section_remove_sentences_with_ending(body, key)
  if changed == nil or changed == body then return false end
  if heading ~= "" then changed = heading .. "\n" .. changed end
  return self:replace_current_section(changed)
end

function Notebook:keep_current_section_body_url_band(key)
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local start, stop = section_bounds(source, cell.cursor or 1)
  if start == nil then return false end
  local text = source:sub(start, stop)
  local heading, body = text:match("^(.-)\n(.*)$")
  if heading == nil or not heading:match("^%s*#+%s+") then
    heading, body = "", text
  end
  if body == "" then return false end
  local changed = require("notebook.format").section_url_lines(body, key)
  if changed == nil or changed == "" or changed == body then return false end
  if heading ~= "" then changed = heading .. "\n" .. changed end
  return self:replace_current_section(changed)
end

function Notebook:remove_current_section_body_url_band(key)
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local start, stop = section_bounds(source, cell.cursor or 1)
  if start == nil then return false end
  local text = source:sub(start, stop)
  local heading, body = text:match("^(.-)\n(.*)$")
  if heading == nil or not heading:match("^%s*#+%s+") then
    heading, body = "", text
  end
  if body == "" then return false end
  local changed = require("notebook.format").section_remove_url_lines(body, key)
  if changed == nil or changed == body then return false end
  if heading ~= "" then changed = heading .. "\n" .. changed end
  return self:replace_current_section(changed)
end

function Notebook:keep_current_section_body_whitespace_band(key)
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local start, stop = section_bounds(source, cell.cursor or 1)
  if start == nil then return false end
  local text = source:sub(start, stop)
  local heading, body = text:match("^(.-)\n(.*)$")
  if heading == nil or not heading:match("^%s*#+%s+") then
    heading, body = "", text
  end
  if body == "" then return false end
  local changed = require("notebook.format").section_whitespace_lines(body, key)
  if changed == nil or changed == "" or changed == body then return false end
  if heading ~= "" then changed = heading .. "\n" .. changed end
  return self:replace_current_section(changed)
end

function Notebook:remove_current_section_body_whitespace_band(key)
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local start, stop = section_bounds(source, cell.cursor or 1)
  if start == nil then return false end
  local text = source:sub(start, stop)
  local heading, body = text:match("^(.-)\n(.*)$")
  if heading == nil or not heading:match("^%s*#+%s+") then
    heading, body = "", text
  end
  if body == "" then return false end
  local changed = require("notebook.format").section_remove_whitespace_lines(body, key)
  if changed == nil or changed == body then return false end
  if heading ~= "" then changed = heading .. "\n" .. changed end
  return self:replace_current_section(changed)
end

function Notebook:keep_current_section_body_symbol_word_band(key)
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local start, stop = section_bounds(source, cell.cursor or 1)
  if start == nil then return false end
  local text = source:sub(start, stop)
  local heading, body = text:match("^(.-)\n(.*)$")
  if heading == nil or not heading:match("^%s*#+%s+") then
    heading, body = "", text
  end
  if body == "" then return false end
  local changed = require("notebook.format").section_words_with_symbol(body, key)
  if changed == nil or changed == "" or changed == body then return false end
  if heading ~= "" then changed = heading .. "\n" .. changed end
  return self:replace_current_section(changed)
end

function Notebook:remove_current_section_body_symbol_word_band(key)
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local start, stop = section_bounds(source, cell.cursor or 1)
  if start == nil then return false end
  local text = source:sub(start, stop)
  local heading, body = text:match("^(.-)\n(.*)$")
  if heading == nil or not heading:match("^%s*#+%s+") then
    heading, body = "", text
  end
  if body == "" then return false end
  local changed = require("notebook.format").section_remove_words_with_symbol(body, key)
  if changed == nil or changed == body then return false end
  if heading ~= "" then changed = heading .. "\n" .. changed end
  return self:replace_current_section(changed)
end

function Notebook:remove_current_section_body_word_case_band(key)
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local start, stop = section_bounds(source, cell.cursor or 1)
  if start == nil then return false end
  local text = source:sub(start, stop)
  local heading, body = text:match("^(.-)\n(.*)$")
  if heading == nil or not heading:match("^%s*#+%s+") then
    heading, body = "", text
  end
  if body == "" then return false end
  local changed = require("notebook.format").section_remove_words_in_case_band(body, key)
  if changed == nil or changed == body then return false end
  if heading ~= "" then changed = heading .. "\n" .. changed end
  return self:replace_current_section(changed)
end

function Notebook:remove_current_section_body_word_length_band(key)
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local start, stop = section_bounds(source, cell.cursor or 1)
  if start == nil then return false end
  local text = source:sub(start, stop)
  local heading, body = text:match("^(.-)\n(.*)$")
  if heading == nil or not heading:match("^%s*#+%s+") then
    heading, body = "", text
  end
  if body == "" then return false end
  local changed = require("notebook.format").section_remove_words_in_word_length_band(body, key)
  if changed == nil or changed == body then return false end
  if heading ~= "" then changed = heading .. "\n" .. changed end
  return self:replace_current_section(changed)
end

function Notebook:keep_current_section_body_sentence_length_band(key)
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local start, stop = section_bounds(source, cell.cursor or 1)
  if start == nil then return false end
  local text = source:sub(start, stop)
  local heading, body = text:match("^(.-)\n(.*)$")
  if heading == nil or not heading:match("^%s*#+%s+") then
    heading, body = "", text
  end
  if body == "" then return false end
  local changed = require("notebook.format").section_keep_sentences_in_length_band(body, key)
  if changed == nil or changed == "" or changed == body then return false end
  if heading ~= "" then changed = heading .. "\n" .. changed end
  return self:replace_current_section(changed)
end

function Notebook:remove_current_section_body_sentence_length_band(key)
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local start, stop = section_bounds(source, cell.cursor or 1)
  if start == nil then return false end
  local text = source:sub(start, stop)
  local heading, body = text:match("^(.-)\n(.*)$")
  if heading == nil or not heading:match("^%s*#+%s+") then
    heading, body = "", text
  end
  if body == "" then return false end
  local changed = require("notebook.format").section_remove_sentences_in_length_band(body, key)
  if changed == nil or changed == body then return false end
  if heading ~= "" then changed = heading .. "\n" .. changed end
  return self:replace_current_section(changed)
end

function Notebook:keep_current_section_body_paragraph_sentence_band(key)
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local start, stop = section_bounds(source, cell.cursor or 1)
  if start == nil then return false end
  local text = source:sub(start, stop)
  local heading, body = text:match("^(.-)\n(.*)$")
  if heading == nil or not heading:match("^%s*#+%s+") then
    heading, body = "", text
  end
  if body == "" then return false end
  local changed = require("notebook.format").section_paragraphs_in_sentence_count_band(body, key)
  if changed == nil or changed == "" or changed == body then return false end
  if heading ~= "" then changed = heading .. "\n" .. changed end
  return self:replace_current_section(changed)
end

function Notebook:remove_current_section_body_paragraph_sentence_band(key)
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local start, stop = section_bounds(source, cell.cursor or 1)
  if start == nil then return false end
  local text = source:sub(start, stop)
  local heading, body = text:match("^(.-)\n(.*)$")
  if heading == nil or not heading:match("^%s*#+%s+") then
    heading, body = "", text
  end
  if body == "" then return false end
  local changed = require("notebook.format").section_remove_paragraphs_in_sentence_count_band(body, key)
  if changed == nil or changed == body then return false end
  if heading ~= "" then changed = heading .. "\n" .. changed end
  return self:replace_current_section(changed)
end

function Notebook:keep_current_section_body_line_word_band(key)
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local start, stop = section_bounds(source, cell.cursor or 1)
  if start == nil then return false end
  local text = source:sub(start, stop)
  local heading, body = text:match("^(.-)\n(.*)$")
  if heading == nil or not heading:match("^%s*#+%s+") then
    heading, body = "", text
  end
  if body == "" then return false end
  local changed = require("notebook.format").section_lines_in_word_count_band(body, key)
  if changed == nil or changed == "" or changed == body then return false end
  if heading ~= "" then changed = heading .. "\n" .. changed end
  return self:replace_current_section(changed)
end

function Notebook:remove_current_section_body_line_word_band(key)
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local start, stop = section_bounds(source, cell.cursor or 1)
  if start == nil then return false end
  local text = source:sub(start, stop)
  local heading, body = text:match("^(.-)\n(.*)$")
  if heading == nil or not heading:match("^%s*#+%s+") then
    heading, body = "", text
  end
  if body == "" then return false end
  local changed = require("notebook.format").section_remove_lines_in_word_count_band(body, key)
  if changed == nil or changed == body then return false end
  if heading ~= "" then changed = heading .. "\n" .. changed end
  return self:replace_current_section(changed)
end

function Notebook:keep_current_section_body_paragraph_word_band(key)
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local start, stop = section_bounds(source, cell.cursor or 1)
  if start == nil then return false end
  local text = source:sub(start, stop)
  local heading, body = text:match("^(.-)\n(.*)$")
  if heading == nil or not heading:match("^%s*#+%s+") then
    heading, body = "", text
  end
  if body == "" then return false end
  local changed = require("notebook.format").section_paragraphs_in_word_count_band(body, key)
  if changed == nil or changed == "" or changed == body then return false end
  if heading ~= "" then changed = heading .. "\n" .. changed end
  return self:replace_current_section(changed)
end

function Notebook:remove_current_section_body_paragraph_word_band(key)
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local start, stop = section_bounds(source, cell.cursor or 1)
  if start == nil then return false end
  local text = source:sub(start, stop)
  local heading, body = text:match("^(.-)\n(.*)$")
  if heading == nil or not heading:match("^%s*#+%s+") then
    heading, body = "", text
  end
  if body == "" then return false end
  local changed = require("notebook.format").section_remove_paragraphs_in_word_count_band(body, key)
  if changed == nil or changed == body then return false end
  if heading ~= "" then changed = heading .. "\n" .. changed end
  return self:replace_current_section(changed)
end

function Notebook:keep_current_section_body_paragraph_line_band(key)
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local start, stop = section_bounds(source, cell.cursor or 1)
  if start == nil then return false end
  local text = source:sub(start, stop)
  local heading, body = text:match("^(.-)\n(.*)$")
  if heading == nil or not heading:match("^%s*#+%s+") then
    heading, body = "", text
  end
  if body == "" then return false end
  local changed = require("notebook.format").section_paragraphs_in_line_band(body, key)
  if changed == nil or changed == "" or changed == body then return false end
  if heading ~= "" then changed = heading .. "\n" .. changed end
  return self:replace_current_section(changed)
end

function Notebook:remove_current_section_body_paragraph_line_band(key)
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local start, stop = section_bounds(source, cell.cursor or 1)
  if start == nil then return false end
  local text = source:sub(start, stop)
  local heading, body = text:match("^(.-)\n(.*)$")
  if heading == nil or not heading:match("^%s*#+%s+") then
    heading, body = "", text
  end
  if body == "" then return false end
  local changed = require("notebook.format").section_remove_paragraphs_in_line_band(body, key)
  if changed == nil or changed == body then return false end
  if heading ~= "" then changed = heading .. "\n" .. changed end
  return self:replace_current_section(changed)
end

function Notebook:keep_current_section_body_length_bucket(key)
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local start, stop = section_bounds(source, cell.cursor or 1)
  if start == nil then return false end
  local text = source:sub(start, stop)
  local heading, body = text:match("^(.-)\n(.*)$")
  if heading == nil or not heading:match("^%s*#+%s+") then
    heading, body = "", text
  end
  if body == "" then return false end
  local changed = require("notebook.format").section_lines_in_length_bucket(body, key)
  if changed == nil or changed == "" or changed == body then return false end
  if heading ~= "" then changed = heading .. "\n" .. changed end
  return self:replace_current_section(changed)
end

function Notebook:remove_current_section_body_length_bucket(key)
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local start, stop = section_bounds(source, cell.cursor or 1)
  if start == nil then return false end
  local text = source:sub(start, stop)
  local heading, body = text:match("^(.-)\n(.*)$")
  if heading == nil or not heading:match("^%s*#+%s+") then
    heading, body = "", text
  end
  if body == "" then return false end
  local changed = require("notebook.format").section_remove_lines_in_length_bucket(body, key)
  if changed == nil or changed == body then return false end
  if heading ~= "" then changed = heading .. "\n" .. changed end
  return self:replace_current_section(changed)
end

function Notebook:keep_current_section_body_markup_lines(key)
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local start, stop = section_bounds(source, cell.cursor or 1)
  if start == nil then return false end
  local text = source:sub(start, stop)
  local heading, body = text:match("^(.-)\n(.*)$")
  if heading == nil or not heading:match("^%s*#+%s+") then
    heading, body = "", text
  end
  if body == "" then return false end
  local changed = require("notebook.format").section_markup_lines(body, key)
  if changed == nil or changed == "" or changed == body then return false end
  if heading ~= "" then changed = heading .. "\n" .. changed end
  return self:replace_current_section(changed)
end

function Notebook:remove_current_section_body_markup_lines(key)
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local start, stop = section_bounds(source, cell.cursor or 1)
  if start == nil then return false end
  local text = source:sub(start, stop)
  local heading, body = text:match("^(.-)\n(.*)$")
  if heading == nil or not heading:match("^%s*#+%s+") then
    heading, body = "", text
  end
  if body == "" then return false end
  local changed = require("notebook.format").section_remove_markup_lines(body, key)
  if changed == nil or changed == body then return false end
  if heading ~= "" then changed = heading .. "\n" .. changed end
  return self:replace_current_section(changed)
end

function Notebook:strip_current_section_body_numbering(mode)
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local start, stop = section_bounds(source, cell.cursor or 1)
  if start == nil then return false end
  local text = source:sub(start, stop)
  local heading, body = text:match("^(.-)\n(.*)$")
  if heading == nil or not heading:match("^%s*#+%s+") then
    heading, body = "", text
  end
  if body == "" then return false end
  local changed = require("notebook.format").section_strip_numbering(body, mode)
  if changed == nil or changed == body then return false end
  if heading ~= "" then changed = heading .. "\n" .. changed end
  return self:replace_current_section(changed)
end

function Notebook:number_current_section_body(mode)
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local start, stop = section_bounds(source, cell.cursor or 1)
  if start == nil then return false end
  local text = source:sub(start, stop)
  local heading, body = text:match("^(.-)\n(.*)$")
  if heading == nil or not heading:match("^%s*#+%s+") then
    heading, body = "", text
  end
  if body == "" then return false end
  local changed = require("notebook.format").section_numbered_body(body, mode)
  if changed == nil or changed == body then return false end
  if heading ~= "" then changed = heading .. "\n" .. changed end
  return self:replace_current_section(changed)
end

function Notebook:cleanup_current_section_body_text(mode)
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local start, stop = section_bounds(source, cell.cursor or 1)
  if start == nil then return false end
  local text = source:sub(start, stop)
  local heading, body = text:match("^(.-)\n(.*)$")
  if heading == nil or not heading:match("^%s*#+%s+") then
    heading, body = "", text
  end
  if body == "" then return false end
  local changed
  if mode == "capitalize" then
    changed = body:gsub("^%s*%a", string.upper)
    changed = changed:gsub("([%.%!%?]%s*%a)", string.upper)
  elseif mode == "periods" then
    changed = body:match("[%.%!%?]%s*$") and body or body .. "."
  elseif mode == "space-before-punctuation" then
    changed = body:gsub("%s+([%.%,%!%?%;:%:])", "%1")
  elseif mode == "space-after-sentence" then
    changed = body:gsub("([%.%!%?])(%a)", "%1 %2")
  elseif mode == "trim-line-ends" then
    changed = body:gsub("[ \t]+\n", "\n"):gsub("[ \t]+$", "")
  else
    return false
  end
  if changed == body then return false end
  if heading ~= "" then changed = heading .. "\n" .. changed end
  return self:replace_current_section(changed)
end

function Notebook:cleanup_current_section_body(mode)
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local start, stop = section_bounds(source, cell.cursor or 1)
  if start == nil then return false end
  local text = source:sub(start, stop)
  local heading, body = text:match("^(.-)\n(.*)$")
  if heading == nil or not heading:match("^%s*#+%s+") then
    heading, body = "", text
  end
  local changed = body
  if mode == "ltrim-blank" then
    changed = body:gsub("^\n+", "")
  elseif mode == "collapse-blank" then
    changed = body:gsub("\n\n+", "\n\n")
  elseif mode == "no-blank" then
    changed = body:gsub("\n+", "")
  elseif mode == "blank-after-heading" then
    if body:sub(1, 1) == "\n" then changed = body
    else changed = "\n" .. body end
  elseif mode == "unblank-after-heading" then
    if body:sub(1, 1) == "\n" then changed = body:sub(2)
    else changed = body end
  else
    return false
  end
  if changed == body then return false end
  if heading ~= "" then changed = heading .. "\n" .. changed end
  return self:replace_current_section(changed)
end

function Notebook:adjust_current_section_body_indent(mode)
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local start, stop = section_bounds(source, cell.cursor or 1)
  if start == nil then return false end
  local text = source:sub(start, stop)
  local heading, body = text:match("^(.-)\n(.*)$")
  if heading == nil or not heading:match("^%s*#+%s+") then
    heading, body = "", text
  end
  if body == "" then return false end
  local lines = {}
  for line in (body .. "\n"):gmatch("(.-)\n") do
    if mode == "indent" then
      if line:match("%S") then line = "  " .. line end
    elseif mode == "outdent" then
      if line:match("^  ") then line = line:sub(3) end
    elseif mode == "rtrim" then
      line = line:gsub("%s+$", "")
    elseif mode == "ltrim" then
      line = line:gsub("^%s+", "")
    elseif mode == "tabs" then
      line = line:gsub("\t", "  ")
    else
      return false
    end
    lines[#lines + 1] = line
  end
  if #lines > 0 and lines[#lines] == "" then table.remove(lines) end
  local changed = table.concat(lines, "\n")
  if changed == body then return false end
  if heading ~= "" then changed = heading .. "\n" .. changed end
  return self:replace_current_section(changed)
end

function Notebook:reflow_current_section_body(mode, width)
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local start, stop = section_bounds(source, cell.cursor or 1)
  if start == nil then return false end
  local text = source:sub(start, stop)
  local heading, body = text:match("^(.-)\n(.*)$")
  if heading == nil or not heading:match("^%s*#+%s+") then
    heading, body = "", text
  end
  if body == "" then return false end
  local changed
  if mode == "join" then
    changed = body:gsub("%s*\n%s*", " ")
  elseif mode == "normalize" then
    changed = body:gsub("%s+", " ")
  elseif mode == "sentences" then
    changed = body:gsub("([%.%!%?])%s+", "%1\n")
  elseif mode == "wrap" then
    if type(width) ~= "number" or width < 10 then return false end
    local lines, line = {}, ""
    for word in body:gmatch("%S+") do
      if line == "" then
        line = word
      elseif #line + 1 + #word <= width then
        line = line .. " " .. word
      else
        lines[#lines + 1] = line
        line = word
      end
    end
    if line ~= "" then lines[#lines + 1] = line end
    changed = table.concat(lines, "\n")
  else
    return false
  end
  if changed == body then return false end
  if heading ~= "" then changed = heading .. "\n" .. changed end
  return self:replace_current_section(changed)
end

function Notebook:arrange_current_section_body_lines(mode)
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local start, stop = section_bounds(source, cell.cursor or 1)
  if start == nil then return false end
  local text = source:sub(start, stop)
  local heading, body = text:match("^(.-)\n(.*)$")
  if heading == nil or not heading:match("^%s*#+%s+") then
    heading, body = "", text
  end
  local lines = {}
  for line in (body .. "\n"):gmatch("(.-)\n") do
    if line:match("%S") then lines[#lines + 1] = line end
  end
  if #lines < 2 then return false end
  if mode == "alpha" then
    table.sort(lines)
  elseif mode == "reverse" then
    local reversed = {}
    for index = #lines, 1, -1 do reversed[#reversed + 1] = lines[index] end
    lines = reversed
  elseif mode == "length" then
    table.sort(lines, function(a, b)
      if #a == #b then return a < b end
      return #a < #b
    end)
  elseif mode == "alpha_desc" then
    table.sort(lines, function(a, b) return a > b end)
  elseif mode == "length_desc" then
    table.sort(lines, function(a, b)
      if #a == #b then return a < b end
      return #a > #b
    end)
  elseif mode == "words_asc" then
    local function words(line) return select(2, line:gsub("%S+", "")) end
    table.sort(lines, function(a, b)
      local aw, bw = words(a), words(b)
      if aw == bw then return a < b end
      return aw < bw
    end)
  elseif mode == "words_desc" then
    local function words(line) return select(2, line:gsub("%S+", "")) end
    table.sort(lines, function(a, b)
      local aw, bw = words(a), words(b)
      if aw == bw then return a < b end
      return aw > bw
    end)
  elseif mode == "indent" then
    local function indent(line) return #(line:match("^%s*") or "") end
    table.sort(lines, function(a, b)
      local ai, bi = indent(a), indent(b)
      if ai == bi then return a < b end
      return ai < bi
    end)
  elseif mode == "dedupe" then
    local seen, unique = {}, {}
    for _, line in ipairs(lines) do
      if not seen[line] then
        seen[line] = true
        unique[#unique + 1] = line
      end
    end
    lines = unique
  elseif mode == "number" then
    for index, line in ipairs(lines) do
      lines[index] = index .. ". " .. line:gsub("^%s*%d+[%.%)]%s*", "")
    end
  else
    return false
  end
  local changed = table.concat(lines, "\n")
  if heading ~= "" then changed = heading .. "\n" .. changed end
  return self:replace_current_section(changed)
end

function Notebook:strip_current_section_body(mode)
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local start, stop = section_bounds(source, cell.cursor or 1)
  if start == nil then return false end
  local text = source:sub(start, stop)
  local heading, body = text:match("^(.-)\n(.*)$")
  if heading == nil or not heading:match("^%s*#+%s+") then
    heading, body = "", text
  end
  local changed
  if mode == "links" then
    changed = body:gsub("%[([^%]]*)%]%([^%)]*%)", "%1")
  elseif mode == "wiki" then
    changed = body:gsub("%[%[([^%]]*)%]%]", "%1")
  elseif mode == "tags" then
    changed = body:gsub("%s#[%w%-_]+", "")
  elseif mode == "emphasis" then
    changed = body:gsub("%*%*(.-)%*%*", "%1")
    changed = changed:gsub("~~(.-)~~", "%1")
    changed = changed:gsub("==(.-)==", "%1")
    changed = changed:gsub("%*(.-)%*", "%1")
  elseif mode == "code" then
    changed = body:gsub("`([^`]*)`", "%1")
  else
    return false
  end
  if changed == body then return false end
  if heading ~= "" then changed = heading .. "\n" .. changed end
  return self:replace_current_section(changed)
end

function Notebook:set_current_section_body_callout(kind)
  local labels = { note = "NOTE", tip = "TIP", important = "IMPORTANT",
    warning = "WARNING", caution = "CAUTION" }
  local label = labels[kind]
  if label == nil then return false end
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local start, stop = section_bounds(source, cell.cursor or 1)
  if start == nil then return false end
  local text = source:sub(start, stop)
  local heading, body = text:match("^(.-)\n(.*)$")
  if heading == nil or not heading:match("^%s*#+%s+") then
    heading, body = "", text
  end
  if body == "" then return false end
  local lines = {}
  for line in (body .. "\n"):gmatch("(.-)\n") do
    lines[#lines + 1] = "> " .. line
  end
  if #lines > 0 and lines[#lines] == "> " then table.remove(lines) end
  local callout = "> [!" .. label .. "]\n" .. table.concat(lines, "\n")
  local changed = heading ~= "" and heading .. "\n" .. callout or callout
  return self:replace_current_section(changed)
end

function Notebook:set_current_section_body_prefix(mode)
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local start, stop = section_bounds(source, cell.cursor or 1)
  if start == nil then return false end
  local text = source:sub(start, stop)
  local heading, body = text:match("^(.-)\n(.*)$")
  if heading == nil or not heading:match("^%s*#+%s+") then
    heading, body = "", text
  end
  if body == "" then return false end
  local lines, count = {}, 0
  for line in (body .. "\n"):gmatch("(.-)\n") do
    local indent, rest = line:match("^(%s*)(.*)$")
    rest = rest:gsub("^>%s?", ""):gsub("^[-*+]%s+", "")
      :gsub("^%d+[%.%)]%s+", ""):gsub("^%[%s*%]%s*", "")
    local prefix
    if mode == "quote" then prefix = "> "
    elseif mode == "bullet" then prefix = "- "
    elseif mode == "ordered" then
      count = count + 1
      prefix = count .. ". "
    elseif mode == "task" then prefix = "- [ ] "
    elseif mode == "plain" then prefix = ""
    else return false end
    lines[#lines + 1] = indent .. prefix .. rest
  end
  if #lines > 0 and lines[#lines] == "" then table.remove(lines) end
  local changed = table.concat(lines, "\n")
  if heading ~= "" then changed = heading .. "\n" .. changed end
  return self:replace_current_section(changed)
end

function Notebook:style_current_section_body(style)
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local start, stop = section_bounds(source, cell.cursor or 1)
  if start == nil then return false end
  local text = source:sub(start, stop)
  local heading, body = text:match("^(.-)\n(.*)$")
  if heading == nil or not heading:match("^%s*#+%s+") then
    heading, body = "", text
  end
  if body == "" then return false end
  local marker
  if style == "bold" then marker = "**"
  elseif style == "italic" then marker = "*"
  elseif style == "code" then marker = "`"
  elseif style == "strike" then marker = "~~"
  elseif style == "highlight" then marker = "=="
  else return false end
  local length = #marker
  if body:sub(1, length) == marker and body:sub(-length) == marker and
    #body > length * 2 then
    body = body:sub(length + 1, -length - 1)
  else
    body = marker .. body .. marker
  end
  local changed = heading ~= "" and heading .. "\n" .. body or body
  return self:replace_current_section(changed)
end

function Notebook:transform_current_section_body_case(mode)
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local start, stop = section_bounds(source, cell.cursor or 1)
  if start == nil then return false end
  local text = source:sub(start, stop)
  local heading, body = text:match("^(.-)\n(.*)$")
  if heading == nil or not heading:match("^%s*#+%s+") then
    heading, body = "", text
  end
  local changed = require("notebook.format").section_text_case(body, mode)
  if changed == nil or changed == body then return false end
  if heading ~= "" then changed = heading .. "\n" .. changed end
  return self:replace_current_section(changed)
end

function Notebook:arrange_section_paragraphs(mode)
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local start, stop = section_bounds(source, cell.cursor or 1)
  if start == nil then return false end
  local text = source:sub(start, stop)
  local heading, body = text:match("^(.-)\n(.*)$")
  if heading == nil or not heading:match("^%s*#+%s+") then
    heading, body = "", text
  end
  local paragraphs = {}
  for block in (body .. "\n\n"):gmatch("(.-)\n\n") do
    if block:match("%S") then paragraphs[#paragraphs + 1] = block end
  end
  if #paragraphs < 2 then return false end
  local function words(value) return select(2, value:gsub("%S+", "")) end
  if mode == "alpha" then
    table.sort(paragraphs)
  elseif mode == "reverse" then
    local reversed = {}
    for index = #paragraphs, 1, -1 do reversed[#reversed + 1] = paragraphs[index] end
    paragraphs = reversed
  elseif mode == "length" then
    table.sort(paragraphs, function(a, b)
      if #a == #b then return a < b end
      return #a < #b
    end)
  elseif mode == "words" then
    table.sort(paragraphs, function(a, b)
      local left, right = words(a), words(b)
      if left == right then return a < b end
      return left < right
    end)
  elseif mode == "alpha_desc" then
    table.sort(paragraphs, function(a, b) return a > b end)
  elseif mode == "length_desc" then
    table.sort(paragraphs, function(a, b)
      if #a == #b then return a < b end
      return #a > #b
    end)
  elseif mode == "words_desc" then
    table.sort(paragraphs, function(a, b)
      local left, right = words(a), words(b)
      if left == right then return a < b end
      return left > right
    end)
  elseif mode == "lines" then
    local function lines(value) return select(2, value:gsub("\n", "")) + 1 end
    table.sort(paragraphs, function(a, b)
      local left, right = lines(a), lines(b)
      if left == right then return a < b end
      return left < right
    end)
  elseif mode == "lines_desc" then
    local function lines(value) return select(2, value:gsub("\n", "")) + 1 end
    table.sort(paragraphs, function(a, b)
      local left, right = lines(a), lines(b)
      if left == right then return a < b end
      return left > right
    end)
  elseif mode == "dedupe" then
    local seen, unique = {}, {}
    for _, paragraph in ipairs(paragraphs) do
      if not seen[paragraph] then
        seen[paragraph] = true
        unique[#unique + 1] = paragraph
      end
    end
    paragraphs = unique
  else
    return false
  end
  local arranged = table.concat(paragraphs, "\n\n")
  if heading ~= "" then arranged = heading .. "\n" .. arranged end
  return self:replace_current_section(arranged)
end

function Notebook:replace_current_section(text)
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local start, stop = section_bounds(source, cell.cursor or 1)
  if start == nil or text == nil then return false end
  local current = source:sub(start, stop)
  if current == text then return false end
  self:push_undo("replace section")
  cell.source = source:sub(1, start - 1) .. text .. source:sub(stop + 1)
  cell.cursor = start
  self.dirty = true
  return true
end

function Notebook:transform_current_section_case(mode)
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local start, stop = section_bounds(source, cell.cursor or 1)
  if start == nil then return false end
  local text = source:sub(start, stop)
  local changed
  if mode == "upper" then
    changed = text:upper()
  elseif mode == "lower" then
    changed = text:lower()
  elseif mode == "title" then
    changed = text:gsub("(%a)([%w']*)", function(first, rest)
      return first:upper() .. rest:lower()
    end)
  elseif mode == "sentence" then
    changed = text:lower()
    changed = changed:gsub("^%s*%a", function(value) return value:upper() end)
    changed = changed:gsub("([%.%!%?]%s*%a)", function(value)
      return value:upper()
    end)
    changed = changed:gsub("(\n%s*%a)", function(value)
      return value:upper()
    end)
  elseif mode == "toggle" then
    changed = text:gsub("%a", function(value)
      if value == value:upper() then return value:lower() end
      return value:upper()
    end)
  else
    return false
  end
  if changed == text then return false end
  self:push_undo("transform section case")
  cell.source = source:sub(1, start - 1) .. changed .. source:sub(stop + 1)
  cell.cursor = start
  self.dirty = true
  return true
end

function Notebook:current_section_body()
  local text = self:current_section_text()
  if text == nil then return nil end
  local heading, body = text:match("^(.-)\n(.*)$")
  if heading == nil or not heading:match("^%s*#+%s+") then return text end
  return body
end

function Notebook:current_section_text()
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return nil end
  local source = cell.source or ""
  local start, stop = section_bounds(source, cell.cursor or 1)
  if start == nil then return nil end
  return source:sub(start, stop)
end

function Notebook:select_section_start()
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local start = section_bounds(cell.source or "", cell.cursor or 1)
  if start == nil then return false end
  cell.cursor = start
  return true
end

function Notebook:select_section_end()
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local _, stop = section_bounds(cell.source or "", cell.cursor or 1)
  if stop == nil then return false end
  cell.cursor = stop + 1
  return true
end

function Notebook:duplicate_section()
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local start, stop = section_bounds(source, cell.cursor or 1)
  if start == nil then return false end
  local section = source:sub(start, stop)
  self:push_undo("duplicate section")
  local insertion = "\n\n" .. section
  cell.source = source:sub(1, stop) .. insertion .. source:sub(stop + 1)
  cell.cursor = stop + 3
  self.dirty = true
  return true
end

function Notebook:delete_section()
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local start, stop = section_bounds(source, cell.cursor or 1)
  if start == nil then return false end
  local left = source:sub(1, start - 1):gsub("\n+$", "")
  local right = source:sub(stop + 1):gsub("^\n+", "")
  self:push_undo("delete section")
  if left == "" then
    cell.source = right
  elseif right == "" then
    cell.source = left
  else
    cell.source = left .. "\n\n" .. right
  end
  cell.cursor = math.min(#cell.source + 1, #left + 1)
  self.dirty = true
  return true
end

function Notebook:goto_related_section(relation)
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local entries = heading_line_entries(source)
  local current
  for index, entry in ipairs(entries) do
    if entry.start <= (cell.cursor or 1) then current = index else break end
  end
  if current == nil then return false end
  local target
  if relation == "parent" then
    for index = current - 1, 1, -1 do
      if entries[index].level < entries[current].level then
        target = entries[index]
        break
      end
    end
  elseif relation == "next-sibling" then
    for index = current + 1, #entries do
      if entries[index].level <= entries[current].level then
        if entries[index].level == entries[current].level then
          target = entries[index]
        end
        break
      end
    end
  elseif relation == "previous-sibling" then
    for index = current - 1, 1, -1 do
      if entries[index].level <= entries[current].level then
        if entries[index].level == entries[current].level then
          target = entries[index]
        end
        break
      end
    end
  elseif relation == "first-child" then
    if entries[current + 1] ~= nil and
      entries[current + 1].level > entries[current].level then
      target = entries[current + 1]
    end
  elseif relation == "last-child" then
    for index = current + 1, #entries do
      if entries[index].level <= entries[current].level then break end
      target = entries[index]
    end
  else
    return false
  end
  if target == nil then return false end
  cell.cursor = target.start
  return true
end

function Notebook:goto_heading_level(level, delta)
  if type(level) ~= "number" or level < 1 or level > 6 then return false end
  if delta ~= 1 and delta ~= -1 then return false end
  local index = self.active
  local cell = self.cells[index]
  if cell == nil then return false end
  local cursor = cell.cursor or 1
  local current_line = select(2, (cell.source or ""):sub(1, cursor - 1):gsub("\n", "")) + 1
  local last = delta > 0 and #self.cells or 1
  for cell_index = index, last, delta do
    local item = self.cells[cell_index]
    if item ~= nil and item.kind == "markdown" then
      local source = item.source or ""
      local offsets = line_offsets(source)
      local candidates, fenced = {}, false
      for line_index = 1, #offsets do
        local start = offsets[line_index]
        local stop = offsets[line_index + 1]
        local line = source:sub(start, (stop or (#source + 1)) - 1)
        local fence = line:match("^%s*```") or line:match("^%s*~~~")
        if fence then
          fenced = not fenced
        elseif not fenced then
          local hashes = line:match("^%s*(#+)%s+")
          if hashes ~= nil and #hashes == level then
            candidates[#candidates + 1] = { line = line_index, start = start }
          end
        end
      end
      if delta > 0 then
        for _, candidate in ipairs(candidates) do
          if cell_index ~= index or candidate.line > current_line then
            self.active = cell_index
            item.cursor = candidate.start
            return true
          end
        end
      else
        for candidate_index = #candidates, 1, -1 do
          local candidate = candidates[candidate_index]
          if cell_index ~= index or candidate.line < current_line then
            self.active = cell_index
            item.cursor = candidate.start
            return true
          end
        end
      end
    end
  end
  return false
end

function Notebook:move_cursor_line_start()
  local cell = self:selected()
  if cell == nil or (cell.kind ~= "code" and cell.kind ~= "markdown") then
    return false
  end
  local source = cell.source or ""
  local start = line_bounds(source, cell.cursor or 1)
  cell.cursor = start
  return true
end

function Notebook:move_cursor_line_end()
  local cell = self:selected()
  if cell == nil or (cell.kind ~= "code" and cell.kind ~= "markdown") then
    return false
  end
  local source = cell.source or ""
  local _, stop = line_bounds(source, cell.cursor or 1)
  cell.cursor = stop + 1
  return true
end

function Notebook:move_cursor_first_nonblank()
  local cell = self:selected()
  if cell == nil or (cell.kind ~= "code" and cell.kind ~= "markdown") then
    return false
  end
  local source = cell.source or ""
  local start, stop = line_bounds(source, cell.cursor or 1)
  local position = source:sub(start, stop):find("%S")
  cell.cursor = position ~= nil and (start + position - 1) or (stop + 1)
  return true
end

function Notebook:move_cursor_next_word()
  local cell = self:selected()
  if cell == nil or (cell.kind ~= "code" and cell.kind ~= "markdown") then
    return false
  end
  local source = cell.source or ""
  local cursor = math.max(1, cell.cursor or 1)
  if source:sub(cursor, cursor):match("%S") then
    local _, word_end = source:find("^%S+", cursor)
    cursor = (word_end or cursor) + 1
  end
  local position = source:find("%S+", cursor)
  if position == nil then return false end
  cell.cursor = position
  return true
end

function Notebook:move_cursor_previous_word()
  local cell = self:selected()
  if cell == nil or (cell.kind ~= "code" and cell.kind ~= "markdown") then
    return false
  end
  local source = cell.source or ""
  local cursor = math.max(1, cell.cursor or 1)
  local target
  for position in source:gmatch("()%S+") do
    if position < cursor then target = position else break end
  end
  if target == nil then return false end
  cell.cursor = target
  return true
end

function Notebook:move_cursor_cell_start()
  local cell = self:selected()
  if cell == nil or (cell.kind ~= "code" and cell.kind ~= "markdown") then
    return false
  end
  cell.cursor = 1
  return true
end

function Notebook:move_cursor_cell_end()
  local cell = self:selected()
  if cell == nil or (cell.kind ~= "code" and cell.kind ~= "markdown") then
    return false
  end
  cell.cursor = #(cell.source or "") + 1
  return true
end

function Notebook:move_cursor_next_line_start()
  local cell = self:selected()
  if cell == nil or (cell.kind ~= "code" and cell.kind ~= "markdown") then
    return false
  end
  local source = cell.source or ""
  local cursor = math.max(1, cell.cursor or 1)
  local newline = source:find("\n", cursor, true)
  if newline == nil then return false end
  cell.cursor = newline + 1
  return true
end

function Notebook:move_cursor_previous_line_start()
  local cell = self:selected()
  if cell == nil or (cell.kind ~= "code" and cell.kind ~= "markdown") then
    return false
  end
  local source = cell.source or ""
  local start = line_bounds(source, cell.cursor or 1)
  if start <= 1 then return false end
  local previous = source:sub(1, start - 2):match(".*()\n")
  cell.cursor = previous ~= nil and (previous + 1) or 1
  return true
end

function Notebook:move_cursor_next_paragraph()
  local cell = self:selected()
  if cell == nil or (cell.kind ~= "code" and cell.kind ~= "markdown") then
    return false
  end
  local source = cell.source or ""
  local cursor = math.max(1, cell.cursor or 1)
  local _, stop = source:find("\n%s*\n", cursor)
  if stop == nil then return false end
  cell.cursor = stop + 1
  return true
end

function Notebook:move_cursor_previous_paragraph()
  local cell = self:selected()
  if cell == nil or (cell.kind ~= "code" and cell.kind ~= "markdown") then
    return false
  end
  local source = cell.source or ""
  local cursor = math.max(1, cell.cursor or 1)
  local target, position = nil, 1
  while true do
    local _, stop = source:find("\n%s*\n", position)
    if stop == nil or stop >= cursor then break end
    target = stop
    position = stop + 1
  end
  if target == nil then return false end
  cell.cursor = target + 1
  return true
end

function Notebook:move_cursor_word_start()
  local cell = self:selected()
  if cell == nil or (cell.kind ~= "code" and cell.kind ~= "markdown") then
    return false
  end
  local source = cell.source or ""
  local cursor = math.max(1, math.min(#source + 1, cell.cursor or 1))
  if source:sub(cursor, cursor):match("%S") then
    local position = cursor
    while position > 1 and source:sub(position - 1, position - 1):match("%S") do
      position = position - 1
    end
    cell.cursor = position
    return true
  end
  local position = source:find("%S+", cursor)
  if position == nil then return false end
  cell.cursor = position
  return true
end

function Notebook:move_cursor_word_end()
  local cell = self:selected()
  if cell == nil or (cell.kind ~= "code" and cell.kind ~= "markdown") then
    return false
  end
  local source = cell.source or ""
  local cursor = math.max(1, math.min(#source + 1, cell.cursor or 1))
  local position = cursor
  if not source:sub(position, position):match("%S") then
    position = source:find("%S+", position)
    if position == nil then return false end
  end
  local stop = source:find("%s", position)
  cell.cursor = stop or (#source + 1)
  return true
end

function Notebook:move_cursor_next_sentence()
  local cell = self:selected()
  if cell == nil or (cell.kind ~= "code" and cell.kind ~= "markdown") then
    return false
  end
  local source = cell.source or ""
  local cursor = math.max(1, cell.cursor or 1)
  local _, stop = source:find("[%.%!%?]%s+", cursor)
  if stop == nil then return false end
  cell.cursor = stop + 1
  return true
end

function Notebook:move_cursor_previous_sentence()
  local cell = self:selected()
  if cell == nil or (cell.kind ~= "code" and cell.kind ~= "markdown") then
    return false
  end
  local source = cell.source or ""
  local cursor = math.max(1, cell.cursor or 1)
  local stops, position = {}, 1
  while true do
    local _, stop = source:find("[%.%!%?]%s+", position)
    if stop == nil or stop >= cursor then break end
    stops[#stops + 1] = stop
    position = stop + 1
  end
  if #stops < 2 then return false end
  cell.cursor = stops[#stops - 1] + 1
  return true
end

local function link_positions(source, kind)
  local positions = {}
  if kind == "wiki" or kind == "any" then
    local position = 1
    while true do
      local start = source:find("[[", position, true)
      if start == nil then break end
      local closing = source:find("]]", start + 2, true)
      if closing == nil then break end
      positions[#positions + 1] = start
      position = closing + 2
    end
  end
  if kind == "inline" or kind == "any" then
    local position = 1
    while true do
      local start = source:find("[", position, true)
      if start == nil then break end
      local previous = start > 1 and source:sub(start - 1, start - 1) or ""
      if previous ~= "[" then
        local rest = source:sub(start)
        local label, target = rest:match("^%[([^%]]-)%]%(([^%)]-)%)")
        if label ~= nil then
          positions[#positions + 1] = start
          position = start + #label + #target + 4
        else
          position = start + 1
        end
      else
        position = start + 1
      end
    end
  end
  table.sort(positions)
  return positions
end

function Notebook:goto_markdown_link(kind, delta)
  if delta ~= 1 and delta ~= -1 then return false end
  local cell = self:selected()
  if cell == nil or cell.kind ~= "markdown" then return false end
  local source = cell.source or ""
  local cursor = math.max(1, math.min(#source + 1, cell.cursor or 1))
  local positions = link_positions(source, kind)
  if delta > 0 then
    for _, position in ipairs(positions) do
      if position > cursor then cell.cursor = position; return true end
    end
  else
    for index = #positions, 1, -1 do
      local position = positions[index]
      if position < cursor then cell.cursor = position; return true end
    end
  end
  return false
end

function Notebook:move_cursor(delta)
  local current = self:selected()
  if current.kind ~= "code" and current.kind ~= "markdown" then return end
  local cursor = current.cursor or (#current.source + 1)
  if delta < 0 then
    for _ = 1, -delta do
      local start = previous_start(current.source, cursor)
      if start == nil then break end
      cursor = start
    end
  else
    for _ = 1, delta do
      if cursor > #current.source then break end
      cursor = next_end(current.source, cursor)
    end
  end
  current.cursor = math.max(1, math.min(#current.source + 1, cursor))
end

function Notebook:cursor_home()
  local current = self:selected()
  if current.kind ~= "code" and current.kind ~= "markdown" then return end
  local before = current.source:sub(1, (current.cursor or 1) - 1)
  local newline = before:match(".*()\n")
  current.cursor = (newline or 0) + 1
end

function Notebook:cursor_end()
  local current = self:selected()
  if current.kind ~= "code" and current.kind ~= "markdown" then return end
  local after = current.source:sub(current.cursor or (#current.source + 1))
  local newline = after:find("\n", 1, true)
  current.cursor = (newline and current.cursor + newline - 1) or
    (#current.source + 1)
end

function Notebook.heading_level(cell)
  if cell == nil or cell.kind ~= "markdown" then return nil end
  local hashes = cell.source:match("^(#+)%s+")
  return hashes and #hashes or nil
end

function Notebook:headings()
  local result = {}
  for index, cell in ipairs(self.cells) do
    local level = Notebook.heading_level(cell)
    if level then
      local text = cell.source:gsub("^#+%s*", ""):gsub("\n.*$", "")
      result[#result + 1] = {
        index = index,
        level = level,
        text = text,
        collapsed = cell.collapsed == true,
      }
    end
  end
  return result
end

function Notebook:toggle_collapsed(index)
  local cell = self.cells[index]
  if cell then self:push_undo() end
  if cell == nil or Notebook.heading_level(cell) == nil then return false end
  cell.collapsed = not cell.collapsed
  self.dirty = true
  return cell.collapsed
end

-- Return the nearest heading cell after (delta > 0) or before (delta < 0) the
-- selected cell.  This is navigation only; it never changes the document.
function Notebook:heading_relative(delta)
  local headings = self:headings()
  if #headings == 0 then return nil end
  if delta > 0 then
    for _, heading in ipairs(headings) do
      if heading.index > self.active then return heading.index end
    end
  else
    for index = #headings, 1, -1 do
      if headings[index].index < self.active then return headings[index].index end
    end
  end
  return nil
end

-- Collapse or expand every heading in one undoable change.  Returns false when
-- all headings already have the requested state, so callers can report a no-op.
function Notebook:set_headings_collapsed(collapsed)
  local changed = false
  for _, cell in ipairs(self.cells) do
    if Notebook.heading_level(cell) ~= nil and
       (cell.collapsed == true) ~= collapsed then
      changed = true
      break
    end
  end
  if not changed then return false end
  self:push_undo(collapsed and "collapse all headings" or "expand all headings")
  for _, cell in ipairs(self.cells) do
    if Notebook.heading_level(cell) ~= nil then
      cell.collapsed = collapsed
    end
  end
  self.dirty = true
  return true
end

-- Toggle one Markdown task-list checkbox by source line.  Only the marker
-- character changes, so indentation, list kind, and trailing text are kept.
function Notebook:toggle_task(index, line_index)
  local cell = self.cells[index]
  if cell == nil or cell.kind ~= "markdown" then return nil end
  local lines = {}
  for line in ((cell.source or "") .. "\n"):gmatch("(.-)\n") do
    lines[#lines + 1] = line
  end
  local line = lines[line_index]
  if line == nil then return nil end
  local prefix, checkbox, suffix =
    line:match("^(%s*[-*+]%s+%[)([ xX])(%].*)$")
  if prefix == nil then return nil end
  local checked = checkbox:lower() == "x"
  self:push_undo("toggle task")
  lines[line_index] = prefix .. (checked and " " or "x") .. suffix
  cell.source = table.concat(lines, "\n")
  self.dirty = true
  return not checked
end

local OUTPUT_PREVIEW_LINES = 6

function Notebook.output_line_count(cell)
  if type(cell) ~= "table" or type(cell.output) ~= "string" or
     cell.output == "" then
    return 0
  end
  local count = 1
  for _ in cell.output:gmatch("\n") do count = count + 1 end
  return count
end

function Notebook.output_lines_shown(cell)
  local total = Notebook.output_line_count(cell)
  if total == 0 then return 0, 0 end
  if cell.output_expanded then return total, total end
  return math.min(total, OUTPUT_PREVIEW_LINES), total
end

function Notebook:toggle_output(index, expanded)
  local cell = self.cells[index]
  if cell == nil then return false end
  if expanded == nil then expanded = not cell.output_expanded end
  if Notebook.output_line_count(cell) > OUTPUT_PREVIEW_LINES then
    self:push_undo("toggle output")
  end
  cell.output_expanded = expanded and true or false
  self.dirty = true
  return cell.output_expanded
end

function Notebook:set_outputs_expanded(expanded)
  local changed = false
  for _, cell in ipairs(self.cells) do
    if Notebook.output_line_count(cell) > OUTPUT_PREVIEW_LINES and
       (cell.output_expanded == true) ~= expanded then
      changed = true
      break
    end
  end
  if not changed then return false end
  self:push_undo(expanded and "expand all outputs" or "collapse all outputs")
  for _, cell in ipairs(self.cells) do
    if Notebook.output_line_count(cell) > OUTPUT_PREVIEW_LINES then
      cell.output_expanded = expanded
    end
  end
  self.dirty = true
  return true
end

function Notebook:newline()
  self:push_undo("newline")
  self:insert("\n")
end

function Notebook:set_result(cell_index, result)
  local current = self.cells[cell_index]
  if current == nil then return end
  current.running = false
  current.output = result.output or ""
  current.error = result.ok == false and result.value or nil
  current.scene = result.scene
  current.widgets = result.widgets or {}
  current.elapsed = type(result.elapsed) == "number" and result.elapsed or nil
  if result.ok and result.value and result.value ~= "" and current.output == "" then
    current.output = tostring(result.value)
  end
end

function Notebook:apply_widget_result(index, result)
  local current = self.cells[index]
  if current == nil then return end
  current.running = false
  current.widgets = result.widgets or current.widgets or {}
  if result.output and result.output ~= "" then
    current.output = current.output == "" and result.output or
      current.output .. "\n" .. result.output
  end
  if result.ok == false then
    current.error = result.value or "widget callback failed"
  end
end

function Notebook.demo()
  local first = Notebook.new({
    name = "welcome.luanb",
    cells = {
      cell("code", [[
print("hello from Grimório")
print("press F5 to run a cell")]]),
      cell("code", [[
local total = 0
for i = 1, 10 do total = total + i end
print("sum 1..10 =", total)
return total]]),
      cell("code", [[
-- A cell may return a scene request.
return { scene = "cube" }]]),
      cell("code", [[
-- A renderer-agnostic luaplotlib scene table.
local xs, ys = {}, {}
for i = 1, 80 do
  local x = (i - 1) * 0.1
  xs[i] = x
  ys[i] = math.sin(x)
end
return { scene = {
  type = "luaplotlib", width = 800, height = 300,
  title = "sin(x)", xlabel = "x", ylabel = "y",
  xlim = { 0, 8 }, ylim = { -1.2, 1.2 }, grid = true,
  series = {
    { kind = "line", x = xs, y = ys,
      style = { color = "#1f77b4", alpha = 1, label = "sin" } },
    { kind = "scatter", x = { 0, math.pi / 2, math.pi },
      y = { 0, 1, 0 },
      style = { color = "#ff7f0e", radius = 5, label = "samples" } },
  },
} }]]),
      cell("markdown", "## More plots\nThe renderer accepts Cartesian line, scatter, bar, and histogram series plus polar line, scatter, and bar scenes. Each cell returns a plain Lua table, so scenes are testable without a GPU."),
      cell("code", [[
-- Bar chart.
return { scene = {
  type = "luaplotlib", width = 800, height = 300,
  title = "weekly totals", xlabel = "day", ylabel = "count", grid = true,
  xlim = { 0, 6 }, ylim = { 0, 10 },
  series = {
    { kind = "bar", x = { 1, 2, 3, 4, 5 },
      y = { 3, 7, 4, 9, 5 }, width = 0.7,
      style = { color = "#2ca02c", alpha = 1, label = "count" } },
  },
} }]]),
      cell("code", [[
-- Histogram from precomputed edges and counts.
local edges, counts = {}, {}
for i = 1, 17 do edges[i] = (i - 1) * 0.25 end
for i = 1, 16 do
  counts[i] = math.floor(10 * math.exp(-((edges[i] - 2) ^ 2)))
end
return { scene = {
  type = "luaplotlib", width = 800, height = 300,
  title = "histogram", xlabel = "value", ylabel = "frequency", grid = true,
  xlim = { 0, 4 }, ylim = { 0, 11 },
  series = {
    { kind = "hist", edges = edges, counts = counts,
      style = { color = "#9467bd", alpha = 1, label = "samples" } },
  },
} }]]),
      cell("code", [[
-- Multiple lines and a scatter overlay.
local xs = {}
for i = 1, 120 do xs[i] = i * 0.05 end
local sin, cos = {}, {}
for i = 1, #xs do
  sin[i] = math.sin(xs[i])
  cos[i] = math.cos(xs[i])
end
return { scene = {
  type = "luaplotlib", width = 800, height = 320,
  title = "trigonometric pair", xlabel = "x", ylabel = "y",
  xlim = { 0, 6 }, ylim = { -1.2, 1.2 }, grid = true,
  series = {
    { kind = "line", x = xs, y = sin,
      style = { color = "#1f77b4", alpha = 1, label = "sin" } },
    { kind = "line", x = xs, y = cos,
      style = { color = "#d62728", alpha = 1, label = "cos" } },
    { kind = "scatter", x = { 0, math.pi }, y = { 0, 0 },
      style = { color = "#ff7f0e", radius = 5 } },
  },
} }]]),
      cell("code", [[
-- Polar scene IR: the live viewport and the HTML export share the geometry.
local theta, r = {}, {}
for i = 1, 160 do
  local angle = (i - 1) * 2 * math.pi / 160
  theta[i] = angle
  r[i] = 1.4 + 0.5 * math.sin(4 * angle)
end
return { scene = {
  type = "luaplotlib", orientation = "polar",
  title = "polar rose", width = 800, height = 320,
  polar = {
    theta_zero = 0, theta_direction = "counterclockwise", rmax = 2,
    theta_ticks = {
      { value = 0, label = "0" }, { value = math.pi / 2, label = "90" },
      { value = math.pi, label = "180" },
      { value = 3 * math.pi / 2, label = "270" },
    },
    r_ticks = {
      { value = 0.5, label = "0.5" }, { value = 1, label = "1" },
      { value = 1.5, label = "1.5" }, { value = 2, label = "2" },
    },
    series = {
      { kind = "line", theta = theta, r = r,
        style = { color = "#1f77b4", label = "rose" } },
      { kind = "scatter", theta = { 0, math.pi / 2, math.pi },
        r = { 1, 2, 1 },
        style = { color = "#ff7f0e", radius = 5, label = "samples" } },
      { kind = "bar", theta = { math.pi / 4 }, r = { 1.5 },
        widths = { 0.45 }, colors = { "#2ca02c" } },
    },
  },
} }]]),
      cell("code", [[
-- Polar heatmap, contour, and colorbar IR.
local rows, cols = 5, 8
local values = {}
for row = 1, rows do
  values[row] = {}
  for col = 1, cols do
    local radius = (row - 1) / (rows - 1)
    local angle = (col - 1) * 2 * math.pi / cols
    values[row][col] = 0.5 + 0.5 * math.sin(3 * angle) * radius
  end
end
return { scene = {
  type = "luaplotlib", orientation = "polar",
  title = "polar heatmap", width = 800, height = 320,
  polar = {
    theta_zero = 0, theta_direction = "counterclockwise", rmax = 2,
    theta_ticks = {
      { value = 0, label = "0" }, { value = math.pi / 2, label = "90" },
      { value = math.pi, label = "180" },
      { value = 3 * math.pi / 2, label = "270" },
    },
    r_ticks = {
      { value = 0.5, label = "0.5" }, { value = 1, label = "1" },
      { value = 1.5, label = "1.5" }, { value = 2, label = "2" },
    },
    heatmaps = { {
      rows = rows, cols = cols, values = values,
      vmin = 0, vmax = 1, rmin = 0, rmax = 2,
      theta_min = 0, theta_max = 2 * math.pi,
      alpha = 1, label = "density", colorbar = true,
    } },
    contours = { {
      rows = rows, cols = cols,
      levels = {
        { level = 0.25, segments = {
          { 0, 0.8, 1.2, 1.2 }, { 2.4, 0.8, 3.8, 1.2 } } },
        { level = 0.75, segments = {
          { 0.4, 1.2, 1.6, 1.6 }, { 2.8, 1.0, 4.2, 1.4 } } },
      },
      labels = true,
      style = { color = "#ffd166", linewidth = 1.5, alpha = 0.95,
        linestyle = "dashed", label = "isolines" },
    } },
    colorbar = { orientation = "vertical", vmin = 0, vmax = 1,
      ticks = { 0, 0.5, 1 }, label = "density" },
  },
} }]]),
      cell("code", [[
-- Extensions are discovered from the extensions/ directory.
return { scene = "grid" }]]),
      cell("code", [[
-- Widgets are declared in the kernel and rendered by the host.
widgets.slider({ label = "gain", min = 0, max = 10, value = 3,
  on_change = function(value) print("gain", value) end })
widgets.button({ label = "Ping",
  on_click = function() print("pong") end })
widgets.checkbox({ label = "enabled", value = true })
widgets.select({ label = "mode", options = { "fast", "slow" }, value = "fast" })
widgets.text({ label = "name", value = "notebook",
  on_change = function(value) print("name", value) end })
widgets.shader({ label = "Star Nest", shader = "star_nest", height = 180 })]]),
      cell("markdown", "# A 3D notebook\n\nA notebook is a list of cells. Code cells share one persistent kernel; markdown cells render prose and math.\n\n## Math\nInline: $E = mc^2$ and $\\alpha + \\beta = \\pi$.\n\n$$\\left(\\frac{a}{b}\\right)$$\n$$\\mathbf{F}=m\\mathbf{a}$$\n$$\\sqrt{x}$$\n$$\\begin{matrix}a & b \\\\ c & d\\end{matrix}$$\n\n## Keyboard\n- **F5** run the selected cell\n- **F6 / F7** save and load\n- **F10** extensions\n- **F1** shortcut help\n\n## Links\nThis notebook links to [[Second kernel]]; click the colored wiki link in the preview to open it.\n\nTags: #lua #notebook — press **Ctrl+T** for a filterable tag index.\n\n## Collapsible section\nClick the heading arrow to fold the following cells. Add your own plots by returning `{ scene = { ... } }` from a code cell."),
      cell("code", [[
-- Large polar heatmap: fields above the paint cap are sampled into blocks.
local rows, cols = 96, 96
local values = {}
for row = 1, rows do
  values[row] = {}
  for col = 1, cols do
    local radius = (row - 1) / (rows - 1)
    local angle = (col - 1) * 2 * math.pi / cols
    values[row][col] = 0.5 + 0.5 * math.sin(3 * angle) * radius
  end
end
return { scene = {
  type = "luaplotlib", orientation = "polar",
  title = "large polar heatmap", width = 800, height = 320,
  polar = {
    theta_zero = 0, theta_direction = "counterclockwise", rmax = 2,
    theta_ticks = {
      { value = 0, label = "0" }, { value = math.pi / 2, label = "90" },
      { value = math.pi, label = "180" },
      { value = 3 * math.pi / 2, label = "270" },
    },
    r_ticks = {
      { value = 0.5, label = "0.5" }, { value = 1, label = "1" },
      { value = 1.5, label = "1.5" }, { value = 2, label = "2" },
    },
    heatmaps = { {
      rows = rows, cols = cols, values = values,
      vmin = 0, vmax = 1, rmin = 0, rmax = 2,
      theta_min = 0, theta_max = 2 * math.pi,
      alpha = 1, label = "density", colorbar = true,
    } },
    colorbar = { orientation = "vertical", vmin = 0, vmax = 1,
      ticks = { 0, 0.5, 1 }, label = "density" },
  },
} }]]),
      cell("code", [[
-- Polar quiver: local tangential/radial components, decimated for display.
local theta, r, u, v = {}, {}, {}, {}
for i = 1, 48 do
  local angle = (i - 1) * 2 * math.pi / 48
  theta[i] = angle
  r[i] = 1.6
  u[i] = math.cos(3 * angle)
  v[i] = math.sin(3 * angle)
end
return { scene = {
  type = "luaplotlib", orientation = "polar",
  title = "polar quiver", width = 800, height = 320,
  polar = {
    theta_zero = 0, theta_direction = "counterclockwise", rmax = 2,
    theta_ticks = {
      { value = 0, label = "0" }, { value = math.pi / 2, label = "90" },
      { value = math.pi, label = "180" },
      { value = 3 * math.pi / 2, label = "270" },
    },
    r_ticks = {
      { value = 0.5, label = "0.5" }, { value = 1, label = "1" },
      { value = 1.5, label = "1.5" }, { value = 2, label = "2" },
    },
    series = {
      { kind = "quiver", theta = theta, r = r, u = u, v = v,
        scale = 14, pivot = "middle", max_arrows = 12,
        style = { color = "#e45756", linewidth = 1.4, head = 5,
          alpha = 0.95, label = "flow" } },
    },
  },
} }]]),
      cell("code", [[
-- Polar streamplot: integrated streamlines with mid-line arrows.
local lines = {}
for k = 1, 2 do
  local line, arrows = { theta = {}, r = {} }, {}
  for i = 1, 24 do
    local angle = (k - 1) * math.pi + (i - 1) * 0.18
    local radius = 0.5 + 0.04 * (i - 1) + 0.35 * (k - 1)
    line.theta[i] = angle
    line.r[i] = radius
    if i == 12 then
      local next_angle = angle + 0.18
      local next_radius = radius + 0.04
      local x1, y1 = radius * math.cos(angle), -radius * math.sin(angle)
      local x2 = next_radius * math.cos(next_angle)
      local y2 = -next_radius * math.sin(next_angle)
      arrows[1] = { theta = angle, r = radius,
        angle = math.deg(math.atan2(y2 - y1, x2 - x1)) }
    end
  end
  line.arrows = arrows
  lines[k] = line
end
return { scene = {
  type = "luaplotlib", orientation = "polar",
  title = "polar streamplot", width = 800, height = 320,
  polar = {
    theta_zero = 0, theta_direction = "counterclockwise", rmax = 2.4,
    theta_ticks = {
      { value = 0, label = "0" }, { value = math.pi / 2, label = "90" },
      { value = math.pi, label = "180" },
      { value = 3 * math.pi / 2, label = "270" },
    },
    r_ticks = {
      { value = 1, label = "1" }, { value = 2, label = "2" },
    },
    series = {
      { kind = "streamplot",
        theta = { 0, math.pi / 2, math.pi, 3 * math.pi / 2, 2 * math.pi },
        r = { 0.25, 0.75, 1.25, 1.75, 2.25 },
        lines = lines, periodic = true, density = 1,
        step = 0.08, step_mode = "explicit", resolved_step = 0.08,
        step_unit = "data_radius_units", max_steps = 300,
        max_lines = 16, max_points = 800, head = 6, truncated = false,
        style = { color = "#2ca02c", linewidth = 1.5, alpha = 0.95,
          label = "flow" } },
    },
  },
} }]]),
      cell("code", [[
-- Polar streamplot clip: lines outside rmax are cut at the frame, and a
-- dashed style splits the visible runs instead of drawing past the circle.
local lines = {
  { theta = { 0.0, 0.4, 0.8, 1.2 }, r = { 0.8, 1.2, 1.6, 2.0 },
    arrows = { { theta = 0.6, r = 1.4, angle = 35 } } },
  { theta = { 2.2, 2.5, 2.8, 3.1 }, r = { 1.2, 2.0, 2.6, 3.2 },
    arrows = { { theta = 2.5, r = 2.0, angle = 120 } } },
}
return { scene = {
  type = "luaplotlib", orientation = "polar",
  title = "polar streamplot clip", width = 800, height = 320,
  polar = {
    theta_zero = 0, theta_direction = "counterclockwise", rmax = 2,
    theta_ticks = {
      { value = 0, label = "0" }, { value = math.pi / 2, label = "90" },
      { value = math.pi, label = "180" },
      { value = 3 * math.pi / 2, label = "270" },
    },
    r_ticks = { { value = 1, label = "1" }, { value = 2, label = "2" } },
    series = {
      { kind = "streamplot",
        theta = { 0, math.pi / 2, math.pi, 3 * math.pi / 2, 2 * math.pi },
        r = { 0.25, 0.75, 1.25, 1.75 },
        lines = lines, arrows = true, head = 6, density = 1,
        step = 0.08, step_mode = "explicit", resolved_step = 0.08,
        max_steps = 300, max_lines = 16, max_points = 800,
        periodic = false, truncated = false,
        style = { color = "#b279a2", linewidth = 1.6, alpha = 0.9,
          linestyle = "dashed", label = "clipped flow" } },
    },
  },
} }]]),
      cell("markdown", "# Markdown checklist\n\n- [x] render inline math and **emphasis**\n- [x] preview links such as [[Second kernel]]\n- [ ] add `docs` for your own notebook\n\nChecklists preview as [x]/[ ] markers; click a marker to toggle the source item. The export shows disabled HTML checkboxes."),
      cell("code", [[
-- Long output stays compact until you expand it.
for line = 1, 12 do
  print(string.format("output line %02d", line))
end]]),
      cell("markdown", [[# Tables and nested lists

| Feature | Syntax | Status |
| :--- | :--- | ---: |
| **Tables** | pipe rows | ready |
| *Nested lists* | indentation | ready |
| ~~Old~~ | strikethrough | 12 |

- Notebooks
  - cells
    1. nested ordered item
    2. second item
  - tasks
- [x] tables keep their alignment
- [ ] try `Alt+R` in find]]),
      cell("markdown", [[# Pattern search

Press **Ctrl+F** for notebook search or **Ctrl+H** for replace, then **Alt+R** to switch from literal text to Lua patterns. `%d+` matches a run of digits, and `%1` expands the first capture in a replacement.]]),
      cell("markdown", [[# Inline details

Use ==highlight== for a marker, bare links such as https://love2d.org, and a backslash to keep punctuation literal: \*star\*, \[brackets\], and \_underscore\_.

Press **Alt+L** in find or replace to limit the search to the selected cell.

> Quotes can nest.
> > A nested quote is indented one level deeper.
> Back at the outer level.

> [!NOTE]
> Callouts use GitHub alert syntax and render in the preview, export, and browser.

Notebook
: a definition list pairs a term with indented description lines]]),
      cell("markdown", [[# Footnotes

Markdown footnotes use `[^label]` for the reference and a `[^label]: text` line for the note. The same note renders in the live preview, the static HTML export, and the browser front-end.[^workflow]

[^workflow]: Footnote definitions can contain **emphasis**, `inline code`, and links.]]),
      cell("markdown", [[# Notebook workflow

- **Ctrl+Shift+F5** restarts the kernel and runs every code cell.
- **Ctrl+Shift+C** copies the selected cell source; **Ctrl+Alt+C** copies its text output.
- **Ctrl+Alt+Enter** runs the selected cell and every code cell below it; **Ctrl+Alt+Up** runs the selected cell and everything above it.
- **Ctrl+V** pastes the clipboard at the caret.
- **Ctrl+Alt+X** clears the selected cell output; **Ctrl+Alt+T** reopens the last closed tab.
- **Ctrl+Alt+G** jumps to a cell number; **Alt+D** duplicates the selected cell.
- **Ctrl+Alt+W** closes every other clean tab and keeps unsaved ones open.
- **Ctrl+Alt+S** saves every dirty tab; **Ctrl+Alt+K** restarts every kernel.
- Palette actions expand or collapse every long output at once.
- **Alt+Up / Alt+Down** moves the selected cell.
- **Ctrl+/** comments the current code line; **Alt+Shift+Up/Down** moves it, **Ctrl+Shift+D** duplicates it, and **Ctrl+] / [** indent or outdent.
- **Ctrl+Alt+L** jumps to a line in the selected cell.
- **Ctrl+Left/Right**, **Ctrl+Backspace/Delete**, **Ctrl+Home/End**, and **Ctrl+J** handle word movement/deletion, cell bounds, and line joining.
- **Ctrl+Shift+Up / Ctrl+Shift+Down** jumps between headings, and the command palette can collapse or expand every heading at once.
- **F11** opens the heading outline; type to filter it and press Enter to jump.]]),
      cell("code", [[
-- A molecular scene: ball-and-stick atoms/bonds, a cartoon ribbon, and a
-- translucent surface.  Drag to orbit, wheel to zoom, and press r to reset.
return { scene = {
  type = "molecule", version = 1, frame = 1, n_frames = 1,
  atoms = {
    { index = 1, x = 0, y = 0, z = 0, element = "C", radius = 1.7,
      color = { 0.56, 0.56, 0.56 } },
    { index = 2, x = 1.4, y = 0, z = 0, element = "O", radius = 1.52,
      color = { 1.0, 0.05, 0.05 } },
    { index = 3, x = -1.0, y = 1.0, z = 0, element = "H", radius = 1.2,
      color = { 1.0, 1.0, 1.0 } },
  },
  bonds = {
    { i = 1, j = 2, order = 1 },
    { i = 1, j = 3, order = 1 },
  },
  representations = {
    { kind = "ball-and-stick", radius = 0.3, bond_radius = 0.12,
      atoms = { 1, 2, 3 } },
    { kind = "cartoon", radius = 0, bond_radius = 0, atoms = {},
      segments = {
        { structure = "H", color = { 0.86, 0.34, 0.34 }, quads = 3,
          points = {
            { 0, 0, 0 }, { 0.8, 0, 0 },
            { 0, 0.8, 0.4 }, { 0.8, 0.8, 0.4 },
            { 0, 1.6, 0.8 }, { 0.8, 1.6, 0.8 },
            { 0, 2.4, 1.2 }, { 0.8, 2.4, 1.2 },
          } },
      } },
    { kind = "surface", radius = 0, bond_radius = 0, atoms = {},
      color = { 0.72, 0.75, 0.80 },
      triangles = {
        { -1.2, -1.2, 0, -0.4, -1.2, 0, -0.8, -0.4, 0 },
        { -1.2, -1.2, 0, -0.8, -0.4, 0, -1.2, -0.4, 0 },
      } },
  },
  center = { 0.2, 0.33, 0 }, radius = 1.8,
} }]]),
    },
  })
  local second = Notebook.new({
    name = "second-kernel.luanb",
    cells = {
      cell("markdown", "# Second kernel"),
      cell("code", [[
-- This kernel has its own globals and lifetime.
counter = 0
counter = counter + 1
print("counter =", counter)]]),
    },
  })
  return { first, second }
end

function Notebook:replace_all(find, replacement, options)
  if type(find) ~= "string" or find == "" then return 0, false end
  local total, changed = Search.replace_cells(self.cells, find,
    replacement or "", options)
  if changed then
    self:push_undo("replace in notebook")
    self.dirty = true
  end
  return total, changed
end

return Notebook
