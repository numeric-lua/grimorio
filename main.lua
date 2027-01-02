--
-- grimorio: a LÖVR-hosted notebook shell.
--
-- The host owns graphics and input.  On desktop each notebook gets a
-- persistent LÖVR thread with its own Lua state; on web/WASM, where LÖVR
-- disables threads, cells run inline through the same Lua 5.1-safe engine.
-- See notebook/supervisor.lua, notebook/inline_supervisor.lua, and
-- kernel/engine.lua.
--
local Notebook = require("notebook.model")
local NvimBuffer = require("notebook.nvim.buffer")
local Supervisor = require("notebook.supervisor")
local InlineSupervisor = require("notebook.inline_supervisor")
local ProcessSupervisor = require("notebook.process_supervisor")
local RemoteSupervisor = require("notebook.remote_supervisor")
local Runtime = require("notebook.runtime")
local Format = require("notebook.format")
local Extensions = require("extensions")
local UI = require("ui.notebook")
local Theme = require("ui.theme")
local LspClient = require("notebook.lsp_client")
local LspEdits = require("notebook.lsp_edits")

local App = {}
App.__index = App

local function cell_label(index)
  return string.format("In [%d]", index)
end

function App:new(notebooks)
  local self = setmetatable({
    notebooks = notebooks,
    active = 1,
    scroll = 0,
    status = "ready",
    pending = {},
    kernel_keys = setmetatable({}, { __mode = "k" }),
    next_kernel_key = 1,
    ui = nil,
    font = nil,
    title_font = nil,
    supervisor = nil,
    vim_mode = true,
    lsp = nil,
    lsp_thread = nil,
    lsp_in = nil,
    lsp_out = nil,
  }, App)
  self.lsp_diagnostics = {}
  if Runtime.has_threads() then
    self.lsp_in = lovr.thread.getChannel("grimorio:lsp:in")
    self.lsp_out = lovr.thread.getChannel("grimorio:lsp:out")
    self.lsp_thread = lovr.thread.newThread("notebook/lsp_worker.lua")
    self.lsp_thread:start("grimorio:lsp:in", "grimorio:lsp:out")
    self.lsp = LspClient.new({
      send = function(bytes) self.lsp_in:push(bytes) end,
      on_initialized = function() self.lsp_ready = true end,
      on_diagnostics = function(uri, items) self.lsp_diagnostics[uri] = items end,
    })
    self.lsp:initialize("luanb:///")
  end
  self.ui_scale = 1
  self.nvim_inline = false
  self.nvim_inline_original = nil
  self._nvim_undo_started = false
  self._nvim_sync_at = 0
  self._nvim_pending_hide = false
  self._nvim_hidden_cell = nil
  self.nvim_delete_prompt = nil
  self.autosave_at = 0
  self.closed_notebooks = {}
  self.recent_paths = {}
  local recent_ok, recent_text = pcall(lovr.filesystem.read, "recent.json")
  if recent_ok and recent_text then
    self.recent_paths = Format.decode_recent(recent_text)
  end
  local scale_ok, scale_value = pcall(lovr.filesystem.read, "ui_scale.txt")
  if scale_ok and tonumber(scale_value) then
    self.ui_scale = math.max(0.7, math.min(2, tonumber(scale_value)))
  end
  self.tree_expanded = { notebooks = true }
  self.tree_sort = "name"
  local sort_ok, sort_value = pcall(lovr.filesystem.read, "tree_sort.txt")
  if sort_ok and (sort_value == "name" or sort_value == "name-desc" or
      sort_value == "recent") then
    self.tree_sort = sort_value
  end
  local kernel_mode = os.getenv("LUANB_KERNEL_MODE")
  local remote_url = os.getenv("LUANB_REMOTE_URL")
  if remote_url == nil and Runtime.is_web() then
    local ok, value = pcall(lovr.filesystem.read, "remote.txt")
    if ok and value then remote_url = value:gsub("%s+$", "") end
  end
  local process_requested = kernel_mode == "process"
  if process_requested and not ProcessSupervisor.supported() then
    print("process kernels are unavailable on this platform; using inline")
    process_requested = false
  end
  local remote_requested = kernel_mode == "remote" or
    (Runtime.is_web() and remote_url ~= nil)
  local remote_transport = nil
  if remote_requested then
    if remote_url == nil then
      print("remote kernels require LUANB_REMOTE_URL or remote.txt")
    elseif Runtime.is_web() then
      local ok, transport = pcall(function()
        return require("notebook.browser_transport").new(remote_url)
      end)
      if ok then remote_transport = transport
      else print("browser WebSocket bridge unavailable: " .. tostring(transport)) end
    elseif Runtime.has_ffi() then
      local ok, transport = pcall(function()
        return require("notebook.websocket_transport").new(remote_url)
      end)
      if ok then remote_transport = transport
      else print("remote kernel connection failed: " .. tostring(transport)) end
    else
      print("remote kernels require LuaJIT ffi")
    end
  end
  local inline_requested = kernel_mode == "inline" or
    (not remote_transport and not Runtime.has_threads())
  local on_result = function(kernel_id, request, message)
    self:on_result(kernel_id, request, message)
  end
  local on_error = function(kernel_id, message)
    self.status = "kernel " .. tostring(kernel_id) .. " error: " ..
      tostring(message)
    print("KERNEL_ERROR=" .. tostring(message))
  end
  if remote_transport then
    self.supervisor = RemoteSupervisor.new({
      transport = remote_transport,
      on_result = on_result,
      on_error = on_error,
    })
  else
    local SupervisorClass
    if process_requested then
      SupervisorClass = ProcessSupervisor
    elseif inline_requested then
      SupervisorClass = InlineSupervisor
    else
      SupervisorClass = Supervisor
    end
    self.supervisor = SupervisorClass.new({
      root = lovr.filesystem.getSource(),
      memory_kb = tonumber(os.getenv("LUANB_KERNEL_MEMORY_KB") or "") or 524288,
      cpu_seconds = tonumber(os.getenv("LUANB_KERNEL_CPU_SECONDS") or "") or 12,
      on_result = on_result,
      on_error = on_error,
    })
  end
  return self
end

function App:ensure_canvas(width, height)
  if self.canvas and self.canvas_width == width and self.canvas_height == height then
    return self.canvas, self.canvas_pass
  end
  self.canvas = lovr.graphics.newTexture(width, height, {
    format = "rgba8", mipmaps = false, samples = 1,
    usage = { "sample", "render", "transfer" },
  })
  self.canvas_pass = lovr.graphics.newPass(self.canvas)
  self.canvas_width, self.canvas_height = width, height
  return self.canvas, self.canvas_pass
end

function App:notebook()
  return self.notebooks[self.active]
end

-- Kernel ids follow notebook objects, not tab indexes.  Closing or reordering a
-- tab therefore leaves every other notebook's persistent kernel attached to the
-- notebook it belongs to.
function App:kernel_id(notebook)
  notebook = notebook or self:notebook()
  if notebook == nil then return nil end
  local id = self.kernel_keys[notebook]
  if id == nil then
    id = "nb" .. self.next_kernel_key
    self.next_kernel_key = self.next_kernel_key + 1
    self.kernel_keys[notebook] = id
  end
  return id
end

function App:close_notebook(index, force)
  index = index or self.active
  local notebook = self.notebooks[index]
  if notebook == nil then return false, "no notebook" end
  if notebook.dirty and not force then return false, "unsaved changes" end
  if self.supervisor and self.supervisor.stop then
    self.supervisor:stop(self:kernel_id(notebook))
  end
  self.kernel_keys[notebook] = nil
  self.closed_notebooks[#self.closed_notebooks + 1] = {
    notebook = notebook, index = index,
  }
  if #self.closed_notebooks > 10 then table.remove(self.closed_notebooks, 1) end
  table.remove(self.notebooks, index)
  for request, target in pairs(self.pending) do
    if target.notebook == index then
      self.pending[request] = nil
    elseif target.notebook > index then
      target.notebook = target.notebook - 1
    end
  end
  if #self.notebooks == 0 then
    self:new_notebook()
  elseif self.active > index then
    self.active = self.active - 1
    if self.ui then self.ui.scroll_to_selected = true end
  elseif self.active == index then
    self.active = math.max(1, math.min(index, #self.notebooks))
    if self.ui then self.ui.scroll_to_selected = true end
  end
  self:save_session()
  self.status = "closed " .. notebook.name
  return true
end

function App:save_and_close(index)
  index = index or self.active
  local notebook = self.notebooks[index]
  if notebook == nil then return false, "no notebook" end
  self:save()
  if notebook.dirty then
    self.status = "save failed; notebook kept open"
    return false, "save failed"
  end
  return self:close_notebook(index, true)
end

function App:reopen_closed_notebook()
  local entry = table.remove(self.closed_notebooks)
  if entry == nil then
    self.status = "no closed notebook to reopen"
    return false
  end
  local notebook = entry.notebook
  self.notebooks[#self.notebooks + 1] = notebook
  self.active = #self.notebooks
  if self.supervisor and self.supervisor.open then
    self.supervisor:open(self:kernel_id(notebook))
  end
  if self.ui then self.ui.scroll_to_selected = true end
  self:save_session()
  self.status = "reopened " .. notebook.name
  return true
end

-- Close every other tab that has no unsaved changes.  Dirty tabs are kept and
-- reported instead of opening one prompt per tab.
function App:close_other_notebooks()
  local keep = self.active
  local closed, kept = 0, 0
  for index = #self.notebooks, 1, -1 do
    if index ~= keep then
      local notebook = self.notebooks[index]
      if notebook.dirty then
        kept = kept + 1
      else
        self:close_notebook(index, true)
        closed = closed + 1
        if index < keep then keep = keep - 1 end
      end
    end
  end
  self.active = keep
  if closed == 0 and kept == 0 then
    self.status = "no other tabs are open"
  elseif kept > 0 then
    self.status = string.format("closed %d clean tab(s); kept %d unsaved",
      closed, kept)
  else
    self.status = string.format("closed %d other tab(s)", closed)
  end
  return closed, kept
end

function App:session_paths()
  local paths, active_path = {}, nil
  for index, notebook in ipairs(self.notebooks) do
    if notebook._path then
      paths[#paths + 1] = notebook._path
      if index == self.active then active_path = notebook._path end
    end
  end
  return paths, active_path
end

function App:save_session()
  if not (lovr and lovr.filesystem) then return end
  local paths, active_path = self:session_paths()
  if #paths == 0 then
    pcall(lovr.filesystem.remove, "session.json")
    return
  end
  pcall(lovr.filesystem.write, "session.json",
    Format.encode_session(paths, active_path))
end

function App:restore_session()
  if not (lovr and lovr.filesystem) then return end
  local text = lovr.filesystem.read("session.json")
  if text == nil then return end
  local paths, active_path = Format.decode_session(text)
  if paths == nil then return end
  for _, path in ipairs(paths) do self:open_path(path) end
  if active_path then
    for index, notebook in ipairs(self.notebooks) do
      if notebook._path == active_path then self:set_tab(index); break end
    end
  end
  if #paths > 0 then self.status = "restored session" end
end

function App:clear_session()
  if lovr and lovr.filesystem then
    pcall(lovr.filesystem.remove, "session.json")
  end
  self.status = "cleared session"
end

function App:set_tab(index)
  if index < 1 or index > #self.notebooks then return end
  self.active = index
  self.scroll = 0
  self.status = self.notebooks[index].name
end

function App:activate_tab_number(number)
  number = tonumber(number)
  if number == nil or number < 1 or number > #self.notebooks then
    self.status = "no tab " .. tostring(number)
    return false
  end
  self:set_tab(number)
  return true
end

function App:move_tab(delta)
  local from = self.active
  local to = from + delta
  if to < 1 or to > #self.notebooks then
    self.status = "tab is already at the edge"
    return false
  end
  local notebook = table.remove(self.notebooks, from)
  table.insert(self.notebooks, to, notebook)
  for _, target in pairs(self.pending) do
    local index = target.notebook
    if index == from then
      target.notebook = to
    elseif from < to and index > from and index <= to then
      target.notebook = index - 1
    elseif to < from and index >= to and index < from then
      target.notebook = index + 1
    end
  end
  for _, closed in ipairs(self.closed_notebooks or {}) do
    local index = closed.index
    if index == from then
      closed.index = to
    elseif from < to and index > from and index <= to then
      closed.index = index - 1
    elseif to < from and index >= to and index < from then
      closed.index = index + 1
    end
  end
  self.active = to
  self:save_session()
  self.status = string.format("moved tab to position %d", to)
  return true
end

function App:close_tabs_side(direction)
  local indices = {}
  if direction == "right" then
    for index = #self.notebooks, self.active + 1, -1 do
      indices[#indices + 1] = index
    end
  else
    for index = self.active - 1, 1, -1 do
      indices[#indices + 1] = index
    end
  end
  local closed, kept = 0, 0
  for _, index in ipairs(indices) do
    local notebook = self.notebooks[index]
    if notebook.dirty then
      kept = kept + 1
    else
      self:close_notebook(index, true)
      closed = closed + 1
    end
  end
  if closed == 0 and kept == 0 then
    self.status = "no tabs on that side"
  elseif kept > 0 then
    self.status = string.format("closed %d clean tab(s); kept %d unsaved",
      closed, kept)
  else
    self.status = string.format("closed %d tab(s) to the %s", closed, direction)
  end
  return closed, kept
end

function App:rename_symbol(old_word, new_word)
  local notebook = self:notebook()
  local cell = notebook.cells[notebook.active]
  if cell == nil or old_word == nil or old_word == "" or new_word == "" then
    return
  end
  local source = cell.source
  local line = select(2, source:gsub("\n", ""))
  local last_newline = source:match(".*()\n") or 0
  local character = #source - last_newline
  local uri = "luanb:///notebooks/" .. notebook.name .. "?cell=" .. cell.id
  if self.lsp_ready then
    self.lsp:request("textDocument/rename", {
      textDocument = { uri = uri },
      position = { line = line, character = character },
      newName = new_word,
    }, function(result)
      if result and result.changes then
        local count = LspEdits.apply(notebook, result.changes)
        self.status = "renamed " .. count .. " occurrence(s)"
      else
        self.status = "LSP rename failed"
      end
    end)
  else
    notebook:push_undo()
    local count = require("notebook.editor_text").rename(notebook, old_word,
      new_word)
    self.status = "renamed " .. count .. " occurrence(s) locally"
  end
end

function App:server_diagnostic(cell)
  local uri = "luanb:///notebooks/" .. self:notebook().name .. "?cell=" ..
    tostring(cell.id)
  local items = self.lsp_diagnostics and self.lsp_diagnostics[uri]
  return items and items[1] or nil
end

function App:library_items(filter)
  self.tree_expanded = self.tree_expanded or { notebooks = true }
  local filtering = type(filter) == "string" and filter:match("%S") ~= nil
  local entries = Format.list_tree(self.tree_expanded, "notebooks", 0,
    filtering, self.tree_sort)
  if not filtering then return entries end
  return Format.filter_entries(entries, filter)
end

function App:cycle_tree_sort()
  local modes = { "name", "name-desc", "recent" }
  local next_mode = modes[1]
  for index, mode in ipairs(modes) do
    if mode == self.tree_sort then
      next_mode = modes[index % #modes + 1]
      break
    end
  end
  self.tree_sort = next_mode
  pcall(lovr.filesystem.write, "tree_sort.txt", next_mode)
  self.status = "filetree sort: " .. Format.tree_sort_label(next_mode)
end

function App:new_notebook(folder, requested_name)
  folder = folder or "notebooks"
  local path, name
  if requested_name ~= nil and requested_name:match("%S") then
    path, name = Format.unique_notebook_path(folder, requested_name)
    if path == nil then
      self.status = "create failed: " .. tostring(name)
      return
    end
  else
    local index = 1
    while lovr.filesystem.read(folder .. "/untitled-" .. index .. ".luanb") do
      index = index + 1
    end
    name = "untitled-" .. index .. ".luanb"
    path = folder .. "/" .. name
  end
  local notebook = Notebook.new({
    name = name,
    cells = { { kind = "code", source = "print('new notebook')" } },
  })
  local saved, err = Format.save_in(notebook, folder)
  if saved == nil then
    self.status = "create failed: " .. tostring(err)
    return
  end
  notebook._path = saved
  self.notebooks[#self.notebooks + 1] = notebook
  self.active = #self.notebooks
  self.supervisor:open(self:kernel_id(notebook))
  self.status = "created " .. saved
end

function App:move_notebook(path, folder)
  local target, err = Format.move_path(path, folder)
  if target == nil then
    self.status = "move failed: " .. tostring(err)
    return false
  end
  for _, notebook in ipairs(self.notebooks) do
    if notebook._path == path then notebook._path = target; break end
  end
  self.status = "moved notebook to " .. target
  return true
end

function App:duplicate_notebook()
  local notebook = self:notebook()
  if notebook == nil or notebook._path == nil then
    self.status = "no saved notebook to duplicate"
    return false
  end
  local target, err = Format.duplicate_path(notebook._path)
  if target == nil then
    self.status = "duplicate failed: " .. tostring(err)
    return false
  end
  local duplicate, load_err = Format.load_path(target)
  if duplicate == nil then
    self.status = "duplicate failed: " .. tostring(load_err)
    return false
  end
  duplicate.name = target:match("([^/]+)$")
  self.notebooks[#self.notebooks + 1] = duplicate
  self.active = #self.notebooks
  self.supervisor:open(self:kernel_id(duplicate))
  self.status = "duplicated notebook to " .. target
  return true
end

function App:rename_title(title)
  local changed = self:notebook():set_title(title)
  self.status = changed and "renamed notebook title" or
    "title unchanged or invalid"
  return changed
end

function App:create_folder(name, parent)
  local path, err = Format.create_folder(name, parent)
  if path == nil then self.status = "folder failed: " .. tostring(err); return end
  self.tree_expanded[path] = true
  self.status = "created " .. path
end

function App:rename_folder(path, new_name)
  local new_path, err = Format.rename_folder(path, new_name)
  if new_path == nil then
    self.status = "rename failed: " .. tostring(err)
    return
  end
  local prefix = path .. "/"
  local updates = {}
  for key, value in pairs(self.tree_expanded or {}) do
    if key == path or key:sub(1, #prefix) == prefix then
      updates[#updates + 1] = { key = key, value = value }
    end
  end
  for _, item in ipairs(updates) do
    self.tree_expanded[item.key] = nil
    local suffix = item.key == path and "" or item.key:sub(#path + 1)
    self.tree_expanded[new_path .. suffix] = item.value
  end
  for _, notebook in ipairs(self.notebooks) do
    if notebook._path == path or
       (notebook._path and notebook._path:sub(1, #prefix) == prefix) then
      notebook._path = new_path ..
        (notebook._path == path and "" or notebook._path:sub(#path + 1))
    end
  end
  self.status = "renamed folder to " .. new_path
end

function App:set_folders_expanded(expanded)
  if not expanded then
    self.tree_expanded = {}
    self.status = "collapsed all folders"
    return true
  end
  local entries = Format.list_tree({}, "notebooks", 0, true, self.tree_sort)
  local count = 0
  for _, entry in ipairs(entries) do
    if entry.kind == "directory" then
      self.tree_expanded[entry.path] = true
      count = count + 1
    end
  end
  self.status = "expanded " .. count .. " folder(s)"
  return true
end

function App:rename_notebook(old_path, new_name)
  local new_path, err = Format.rename_path(old_path, new_name)
  if new_path == nil then
    self.status = "rename failed: " .. tostring(err)
    return
  end
  local basename = new_path:match("([^/]+)$")
  for _, notebook in ipairs(self.notebooks) do
    if notebook._path == old_path then
      notebook._path = new_path
      notebook.name = basename
      break
    end
  end
  self.status = "renamed to " .. new_path
end

function App:delete_notebook(path)
  local ok, err = Format.delete_path(path)
  if not ok then self.status = "delete failed: " .. tostring(err); return end
  for index, notebook in ipairs(self.notebooks) do
    if notebook._path == path then
      self:close_notebook(index, true)
      break
    end
  end
  local prefix = path .. "/"
  for key in pairs(self.tree_expanded or {}) do
    if key == path or key:sub(1, #prefix) == prefix then
      self.tree_expanded[key] = nil
    end
  end
  self.status = "deleted " .. path
end

function App:autosave_tick()
  local notebook = self:notebook()
  if notebook == nil or not notebook.dirty then return end
  local now = lovr.timer.getTime()
  if now - (self.autosave_at or 0) < 20 then return end
  self.autosave_at = now
  local path, err = Format.write_autosave(notebook)
  if path then
    self.status = "autosaved backup"
  elseif err then
    self.status = "autosave failed: " .. tostring(err)
  end
end

function App:recover_autosave()
  local notebook, err = Format.load_autosave(self:notebook())
  if notebook == nil then
    self.status = "no autosave: " .. tostring(err)
    return
  end
  notebook._path = nil
  self.notebooks[#self.notebooks + 1] = notebook
  self.active = #self.notebooks
  self.supervisor:open(self:kernel_id(notebook))
  self.status = "recovered autosave"
end

function App:remember_recent(path)
  if type(path) ~= "string" or path == "" then return end
  local updated = { path }
  for _, value in ipairs(self.recent_paths) do
    if value ~= path and #updated < 10 then updated[#updated + 1] = value end
  end
  self.recent_paths = updated
  pcall(lovr.filesystem.write, "recent.json",
    Format.encode_recent(self.recent_paths))
end

function App:clear_recent()
  self.recent_paths = {}
  pcall(lovr.filesystem.remove, "recent.json")
  self.status = "cleared recent notebooks"
end

function App:open_path(path)
  local existing
  for index, notebook in ipairs(self.notebooks) do
    if notebook._path == path then existing = index; break end
  end
  if existing then
    self:set_tab(existing)
    return
  end
  local notebook, err = Format.load_path(path)
  if notebook == nil then
    self.status = "open failed: " .. tostring(err)
    return
  end
  self.notebooks[#self.notebooks + 1] = notebook
  self.active = #self.notebooks
  self.supervisor:open(self:kernel_id(notebook))
  self:save_session()
  self:remember_recent(path)
  self.status = "opened " .. notebook.name
end

function App:open_all_kernels()
  for _, notebook in ipairs(self.notebooks) do
    self.supervisor:open(self:kernel_id(notebook))
  end
end

function App:run_next()
  self:run()
  local notebook = self:notebook()
  if notebook.active < #notebook.cells then
    notebook:move(1)
    self.ui.scroll_to_selected = true
    self.status = "running; selected next cell"
  else
    self.status = "running last cell"
  end
end

function App:run_and_insert()
  local notebook = self:notebook()
  local cell = notebook:selected()
  if cell == nil or cell.kind ~= "code" then
    self.status = "markdown cells are not executable"
    return false
  end
  if cell.running then
    self.status = "cell is already running"
    return false
  end
  local index = notebook.active
  self:run()
  if not cell.running then return false end
  notebook:add_cell("code")
  self.ui.scroll_to_selected = true
  self.status = "running cell " .. tostring(index) .. "; inserted cell below"
  return true
end

function App:clear_and_rerun()
  local notebook = self:notebook()
  local cell = notebook:selected()
  if cell == nil or cell.kind ~= "code" then
    self.status = "markdown cells are not executable"
    return false
  end
  if cell.running then
    self.status = "cell is already running"
    return false
  end
  local index = notebook.active
  self:run()
  self.status = "cleared output and rerunning cell " .. tostring(index)
  return true
end

function App:stop_run_all()
  if self._run_all_position == nil then
    self.status = "no run-all queue"
    return false
  end
  self._run_all_position = nil
  self._run_all_stop = nil
  self.status = "stopped run-all queue; the running cell may finish"
  return true
end

function App:restart_and_clear()
  if not self:restart_kernel() then return false end
  self:clear_outputs()
  self.status = "kernel restarted; outputs cleared"
  return true
end

function App:run()
  local notebook = self:notebook()
  local index = notebook.active
  local cell = notebook.cells[index]
  if cell.kind ~= "code" then
    self.status = "markdown cells are not executable"
    return
  end
  if cell.running then
    self.status = "cell is already running"
    return
  end
  cell.running = true
  cell.output = ""
  cell.error = nil
  cell.scene = nil
  cell.elapsed = nil
  local cell_token = self.active .. ":" .. index
  local request, err = self.supervisor:run(self:kernel_id(notebook), cell.source,
    cell_token)
  if request == nil then
    cell.running = false
    self.status = "kernel error: " .. tostring(err)
    return
  end
  self.pending[request] = { notebook = self.active, cell = index,
    kind = "run", started = lovr.timer.getTime() }
  self.status = "running " .. cell_label(index)
end

function App:on_result(kernel_id, request, message)
  local target = self.pending[message.id]
  self.pending[message.id] = nil
  if target == nil then return end
  local notebook = self.notebooks[target.notebook]
  if notebook == nil then return end
  if target.kind == "widget" then
    notebook:apply_widget_result(target.cell, message)
  else
    notebook:set_result(target.cell, message)
  end
  local elapsed = type(message.elapsed) == "number" and
    Format.duration(message.elapsed) or nil
  local timing = elapsed ~= nil and (" (" .. elapsed .. ")") or ""
  if message.ok == false then
    self.status = "error in " .. cell_label(target.cell) .. timing
  else
    self.status = "finished " .. cell_label(target.cell) .. timing
  end
  if self._run_all_position ~= nil then self:_run_next_all() end
end

function App:widget_event(cell_index, spec, event)
  local cell = self:notebook().cells[cell_index]
  if cell then cell.running = true end
  local cell_token = self.active .. ":" .. cell_index
  local request, err = self.supervisor:widget(self:kernel_id(self:notebook()),
    cell_token,
    spec.id, event)
  if request == nil then
    if cell then cell.running = false end
    self.status = "widget error: " .. tostring(err)
    return
  end
  self.pending[request] = { notebook = self.active, cell = cell_index,
    kind = "widget", started = lovr.timer.getTime() }
  self.status = "widget " .. tostring(spec.id)
end

function App:reload_user_extensions()
  local loaded, errors = Extensions.discover_user()
  self.status = string.format("loaded %d user extension(s)", #loaded)
  if #errors > 0 then
    self.status = self.status .. "; " .. #errors .. " error(s)"
  end
end

function App:reload_extension(id)
  local renderer, err = Extensions.reload(id)
  if renderer then self.last_reload = id end
  if renderer == nil then
    self.status = "reload failed: " .. tostring(err)
  else
    self.status = "reloaded " .. id .. " extension"
  end
end

function App:set_ui_scale(scale, persist)
  scale = tonumber(scale) or 1
  self.ui_scale = math.max(0.7, math.min(2, scale))
  if persist ~= false then
    pcall(lovr.filesystem.write, "ui_scale.txt", tostring(self.ui_scale))
  end
  self.status = string.format("UI scale %.0f%%", self.ui_scale * 100)
end

function App:zoom_ui(delta)
  self:set_ui_scale(self.ui_scale + delta)
end

function App:add_cell(kind)
  self:notebook():add_cell(kind or "code")
  self.status = "new " .. (kind or "code") .. " cell below"
end

function App:add_cell_above(kind)
  self:notebook():add_cell_above(kind or "code")
  self.status = "new " .. (kind or "code") .. " cell above"
end

function App:delete_cell()
  local notebook = self:notebook()
  local index = notebook.active
  notebook:delete_cell(index)
  self.status = "deleted cell"
end

function App:set_cell_kind(kind)
  local notebook = self:notebook()
  if notebook:set_cell_kind(notebook.active, kind) then
    self.status = "cell is " .. kind
  end
end

function App:toggle_nvim_default()
  self.nvim_default = not self.nvim_default
  pcall(lovr.filesystem.write, "nvim_default.txt",
    self.nvim_default and "1" or "0")
  self.status = "Neovim for code cells " ..
    (self.nvim_default and "enabled" or "disabled")
end

function App:duplicate_cell()
  self:notebook():duplicate(self:notebook().active)
  self.scroll_to_selected = true
  self.status = "duplicated cell"
end

function App:toggle_markdown_format(prefix, suffix, label)
  local changed = self:notebook():toggle_inline(prefix, suffix, label)
  self.status = changed and ((label or "format") .. " toggled") or
    "markdown cells only"
end

function App:toggle_markdown_block(kind)
  local changed = self:notebook():toggle_block(kind)
  self.status = changed and ("toggled " .. kind .. " line") or
    "markdown cells only"
end

function App:cycle_markdown_heading()
  local changed = self:notebook():cycle_heading()
  self.status = changed and "cycled heading level" or "markdown cells only"
end

function App:insert_markdown_link(url)
  local changed = self:notebook():insert_link(url)
  self.status = changed and "inserted link" or "link needs a URL"
end

function App:toggle_task_item()
  local changed = self:notebook():toggle_task_item()
  self.status = changed and "toggled task item" or "markdown cells only"
end

function App:insert_markdown_block(kind, language)
  local changed = self:notebook():insert_markdown_block(kind, language)
  self.status = changed and ("inserted " .. kind) or "markdown cells only"
end

function App:check_all_tasks()
  local changed = self:notebook():check_all_tasks()
  self.status = changed and "checked all task items" or "no task items found"
end

function App:uncheck_all_tasks()
  local changed = self:notebook():uncheck_all_tasks()
  self.status = changed and "unchecked all task items" or "no task items found"
end

function App:toggle_all_tasks()
  local changed = self:notebook():toggle_all_tasks()
  self.status = changed and "toggled all task items" or "no task items found"
end

function App:tasks_to_bullets()
  local changed = self:notebook():tasks_to_bullets()
  self.status = changed and "converted tasks to bullets" or
    "no task items found"
end

function App:bullets_to_tasks()
  local changed = self:notebook():bullets_to_tasks()
  self.status = changed and "converted bullets to tasks" or
    "no bullet items found"
end

function App:insert_snippet(text, label)
  local changed = self:notebook():insert_snippet(text)
  self.status = changed and ("inserted " .. label) or "cannot insert here"
end

function App:insert_date()
  self:insert_snippet(os.date("%Y-%m-%d"), "date")
end

function App:insert_time()
  self:insert_snippet(os.date("%H:%M"), "time")
end

function App:insert_timestamp()
  self:insert_snippet(os.date("%Y-%m-%dT%H:%M:%S"), "timestamp")
end

function App:notebook_counts()
  local counts = { cells = 0, code = 0, markdown = 0, lines = 0, chars = 0,
    outputs = 0, errors = 0, scenes = 0, widgets = 0, tags = 0 }
  for _, cell in ipairs(self:notebook().cells) do
    counts.cells = counts.cells + 1
    if cell.kind == "code" then
      counts.code = counts.code + 1
    elseif cell.kind == "markdown" then
      counts.markdown = counts.markdown + 1
    end
    local source = cell.source or ""
    counts.chars = counts.chars + #source
    if source ~= "" then
      counts.lines = counts.lines + select(2, source:gsub("\n", "")) + 1
    end
    if cell.output ~= nil and cell.output ~= "" then
      counts.outputs = counts.outputs + 1
    end
    if cell.error ~= nil and cell.error ~= "" then
      counts.errors = counts.errors + 1
    end
    if cell.scene ~= nil then counts.scenes = counts.scenes + 1 end
    counts.widgets = counts.widgets + #(cell.widgets or {})
  end
  counts.tags = #require("notebook.format").tag_index({ self:notebook() })
  return counts
end

function App:insert_cell_count()
  self:insert_snippet(tostring(self:notebook_counts().cells) .. " cells",
    "cell count")
end

function App:insert_code_cell_count()
  self:insert_snippet(tostring(self:notebook_counts().code) .. " code cells",
    "code cell count")
end

function App:insert_markdown_cell_count()
  self:insert_snippet(tostring(self:notebook_counts().markdown) ..
    " markdown cells", "markdown cell count")
end

function App:insert_source_line_count()
  self:insert_snippet(tostring(self:notebook_counts().lines) .. " source lines",
    "source line count")
end

function App:insert_source_char_count()
  self:insert_snippet(tostring(self:notebook_counts().chars) ..
    " source characters", "source character count")
end

function App:insert_output_cell_count()
  self:insert_snippet(tostring(self:notebook_counts().outputs) ..
    " output cells", "output cell count")
end

function App:insert_error_cell_count()
  self:insert_snippet(tostring(self:notebook_counts().errors) ..
    " error cells", "error cell count")
end

function App:insert_scene_cell_count()
  self:insert_snippet(tostring(self:notebook_counts().scenes) ..
    " scene cells", "scene cell count")
end

function App:insert_widget_count()
  self:insert_snippet(tostring(self:notebook_counts().widgets) ..
    " widgets", "widget count")
end

function App:insert_tag_count()
  self:insert_snippet(tostring(self:notebook_counts().tags) .. " tags",
    "tag count")
end

function App:task_stats()
  return require("notebook.format").task_stats(self:notebook().cells)
end

function App:insert_task_total()
  local total = self:task_stats()
  self:insert_snippet(tostring(total) .. " task items", "task item count")
end

function App:insert_task_done()
  local _, done = self:task_stats()
  self:insert_snippet(tostring(done) .. " completed tasks",
    "completed task count")
end

function App:insert_task_open()
  local _, _, open = self:task_stats()
  self:insert_snippet(tostring(open) .. " open tasks", "open task count")
end

function App:insert_task_percent()
  local _, _, _, percent = self:task_stats()
  self:insert_snippet(tostring(percent) .. "% tasks complete",
    "task completion percent")
end

function App:insert_task_summary()
  local total, done, _, percent = self:task_stats()
  self:insert_snippet(string.format("%d/%d tasks done (%d%%)", done, total,
    percent), "task summary")
end

function App:insert_tag_list()
  local text = require("notebook.format").tag_summary(
    self:notebook().cells, "list")
  if text == nil or text == "" then
    self.status = "notebook has no tags"
    return
  end
  self:insert_snippet(text, "tag list")
end

function App:insert_tag_inline()
  local text = require("notebook.format").tag_summary(
    self:notebook().cells, "inline")
  if text == nil or text == "" then
    self.status = "notebook has no tags"
    return
  end
  self:insert_snippet(text, "inline tags")
end

function App:insert_tag_frequency()
  local text = require("notebook.format").tag_summary(
    self:notebook().cells, "frequency")
  if text == nil or text == "" then
    self.status = "notebook has no tags"
    return
  end
  self:insert_snippet(text, "tag frequency list")
end

function App:insert_first_tag()
  local text = require("notebook.format").tag_summary(
    self:notebook().cells, "first")
  if text == nil then
    self.status = "notebook has no tags"
    return
  end
  self:insert_snippet(text, "first tag")
end

function App:insert_last_tag()
  local text = require("notebook.format").tag_summary(
    self:notebook().cells, "last")
  if text == nil then
    self.status = "notebook has no tags"
    return
  end
  self:insert_snippet(text, "last tag")
end

function App:insert_wiki_link_list()
  local text = require("notebook.format").wiki_link_summary(
    self:notebook().cells, "list")
  if text == nil or text == "" then
    self.status = "notebook has no wiki links"
    return
  end
  self:insert_snippet(text, "wiki link list")
end

function App:insert_wiki_link_inline()
  local text = require("notebook.format").wiki_link_summary(
    self:notebook().cells, "inline")
  if text == nil or text == "" then
    self.status = "notebook has no wiki links"
    return
  end
  self:insert_snippet(text, "inline wiki links")
end

function App:insert_wiki_link_count()
  self:insert_snippet(tostring(require("notebook.format").wiki_link_summary(
    self:notebook().cells, "count")) .. " wiki links", "wiki link count")
end

function App:insert_first_wiki_link()
  local text = require("notebook.format").wiki_link_summary(
    self:notebook().cells, "first")
  if text == nil then
    self.status = "notebook has no wiki links"
    return
  end
  self:insert_snippet(text, "first wiki link")
end

function App:insert_last_wiki_link()
  local text = require("notebook.format").wiki_link_summary(
    self:notebook().cells, "last")
  if text == nil then
    self.status = "notebook has no wiki links"
    return
  end
  self:insert_snippet(text, "last wiki link")
end

function App:insert_heading_toc()
  local text = require("notebook.format").heading_summary(
    self:notebook().cells, "toc")
  if text == nil or text == "" then
    self.status = "notebook has no headings"
    return
  end
  self:insert_snippet(text, "heading table of contents")
end

function App:insert_heading_outline()
  local text = require("notebook.format").heading_summary(
    self:notebook().cells, "outline")
  if text == nil or text == "" then
    self.status = "notebook has no headings"
    return
  end
  self:insert_snippet(text, "heading outline")
end

function App:heading_at_cursor()
  local notebook = self:notebook()
  local cell = notebook:selected()
  return require("notebook.format").heading_at(notebook.cells,
    notebook.active, cell.cursor or 1)
end

function App:insert_heading_trail()
  local heading = self:heading_at_cursor()
  if heading == nil then
    self.status = "no heading before cursor"
    return
  end
  self:insert_snippet(heading.trail, "heading trail")
end

function App:insert_current_heading_text()
  local heading = self:heading_at_cursor()
  if heading == nil then
    self.status = "no heading before cursor"
    return
  end
  self:insert_snippet(heading.text, "current heading text")
end

function App:insert_current_heading_level()
  local heading = self:heading_at_cursor()
  if heading == nil then
    self.status = "no heading before cursor"
    return
  end
  self:insert_snippet("H" .. heading.level, "current heading level")
end

function App:insert_parent_heading()
  local heading = self:heading_at_cursor()
  if heading == nil or heading.parent == nil then
    self.status = "no parent heading"
    return
  end
  self:insert_snippet(heading.parent, "parent heading text")
end

function App:insert_heading_anchor()
  local heading = self:heading_at_cursor()
  if heading == nil then
    self.status = "no heading before cursor"
    return
  end
  self:insert_snippet("#" .. heading.id, "heading anchor")
end

function App:insert_heading_link(mode, label)
  local heading = self:heading_at_cursor()
  if heading == nil then
    self.status = "no heading before cursor"
    return
  end
  local text = require("notebook.format").heading_link(heading, mode)
  self:insert_snippet(text, label)
end

function App:insert_heading_markdown_link()
  self:insert_heading_link("markdown", "heading Markdown link")
end

function App:insert_heading_wiki_link()
  self:insert_heading_link("wiki", "heading wiki link")
end

function App:insert_heading_reference()
  self:insert_heading_link("reference", "heading reference definition")
end

function App:copy_heading_wiki_link()
  local heading = self:heading_at_cursor()
  if heading == nil then
    self.status = "no heading before cursor"
    return false
  end
  local ok = copy_text(require("notebook.format").heading_link(heading, "wiki"))
  self.status = ok and "copied heading wiki link" or
    "clipboard is unavailable"
  return ok
end

function App:copy_heading_reference()
  local heading = self:heading_at_cursor()
  if heading == nil then
    self.status = "no heading before cursor"
    return false
  end
  local ok = copy_text(require("notebook.format").heading_link(
    heading, "reference"))
  self.status = ok and "copied heading reference" or
    "clipboard is unavailable"
  return ok
end

function App:copy_heading_trail()
  local heading = self:heading_at_cursor()
  if heading == nil then
    self.status = "no heading before cursor"
    return false
  end
  local ok = copy_text(heading.trail)
  self.status = ok and "copied heading trail" or "clipboard is unavailable"
  return ok
end

function App:copy_heading_text()
  local heading = self:heading_at_cursor()
  if heading == nil then
    self.status = "no heading before cursor"
    return false
  end
  local ok = copy_text(heading.text)
  self.status = ok and "copied heading text" or "clipboard is unavailable"
  return ok
end

function App:copy_parent_heading()
  local heading = self:heading_at_cursor()
  if heading == nil or heading.parent == nil then
    self.status = "no parent heading"
    return false
  end
  local ok = copy_text(heading.parent)
  self.status = ok and "copied parent heading" or "clipboard is unavailable"
  return ok
end

function App:copy_heading_anchor()
  local heading = self:heading_at_cursor()
  if heading == nil then
    self.status = "no heading before cursor"
    return false
  end
  local ok = copy_text("#" .. heading.id)
  self.status = ok and "copied heading anchor" or "clipboard is unavailable"
  return ok
end

function App:copy_heading_markdown_link()
  local heading = self:heading_at_cursor()
  if heading == nil then
    self.status = "no heading before cursor"
    return false
  end
  local ok = copy_text(require("notebook.format").heading_link(
    heading, "markdown"))
  self.status = ok and "copied heading link" or "clipboard is unavailable"
  return ok
end

function App:insert_heading_level_count(level)
  local count = require("notebook.format").heading_level_count(
    self:notebook().cells, level)
  self:insert_snippet(tostring(count) .. " H" .. level .. " headings",
    "H" .. level .. " heading count")
end

function App:insert_h6_count()
  self:insert_heading_level_count(6)
end

function App:insert_major_heading_count()
  local counts = require("notebook.format").heading_level_stats(
    self:notebook().cells)
  local count = (counts[1] or 0) + (counts[2] or 0)
  self:insert_snippet(tostring(count) .. " H1/H2 headings",
    "H1/H2 heading count")
end

function App:insert_deepest_heading_level()
  local _, deepest = require("notebook.format").heading_level_stats(
    self:notebook().cells)
  if deepest == nil then
    self.status = "notebook has no headings"
    return
  end
  self:insert_snippet("H" .. deepest, "deepest heading level")
end

function App:insert_shallowest_heading_level()
  local _, _, shallowest = require("notebook.format").heading_level_stats(
    self:notebook().cells)
  if shallowest == nil then
    self.status = "notebook has no headings"
    return
  end
  self:insert_snippet("H" .. shallowest, "shallowest heading level")
end

function App:insert_most_common_heading_level()
  local _, _, _, common = require("notebook.format").heading_level_stats(
    self:notebook().cells)
  if common == nil then
    self.status = "notebook has no headings"
    return
  end
  self:insert_snippet("H" .. common, "most common heading level")
end

function App:insert_h1_count() self:insert_heading_level_count(1) end
function App:insert_h2_count() self:insert_heading_level_count(2) end
function App:insert_h3_count() self:insert_heading_level_count(3) end
function App:insert_h4_count() self:insert_heading_level_count(4) end
function App:insert_h5_count() self:insert_heading_level_count(5) end

function App:insert_heading_count()
  self:insert_snippet(tostring(require("notebook.format").heading_summary(
    self:notebook().cells, "count")) .. " headings", "heading count")
end

function App:insert_first_heading()
  local text = require("notebook.format").heading_summary(
    self:notebook().cells, "first")
  if text == nil then
    self.status = "notebook has no headings"
    return
  end
  self:insert_snippet(text, "first heading")
end

function App:insert_last_heading()
  local text = require("notebook.format").heading_summary(
    self:notebook().cells, "last")
  if text == nil then
    self.status = "notebook has no headings"
    return
  end
  self:insert_snippet(text, "last heading")
end

function App:line_metrics()
  local _, _, text = self:notebook():cursor_position()
  if text == nil then return nil end
  return require("notebook.format").line_metrics(text)
end

function App:insert_first_line_word()
  local first, _, count = self:line_metrics()
  if count == nil then
    self.status = "no active cell"
    return
  elseif first == nil then
    self.status = "current line has no words"
    return
  end
  self:insert_snippet(first, "first line word")
end

function App:insert_last_line_word()
  local _, last = self:line_metrics()
  if last == nil then
    self.status = "current line has no words"
    return
  end
  self:insert_snippet(last, "last line word")
end

function App:insert_line_word_count()
  local _, _, count = self:line_metrics()
  self:insert_snippet(tostring(count or 0) .. " line words",
    "line word count")
end

function App:insert_line_char_count()
  local _, _, _, chars = self:line_metrics()
  self:insert_snippet(tostring(chars or 0) .. " line characters",
    "line character count")
end

function App:insert_line_nonspace_count()
  local _, _, _, _, nonspace = self:line_metrics()
  self:insert_snippet(tostring(nonspace or 0) .. " non-space characters",
    "line non-space count")
end

function App:goto_markdown_link(kind, delta, label)
  local changed = self:notebook():goto_markdown_link(kind, delta)
  local direction = delta > 0 and "next" or "previous"
  self.status = changed and ("selected " .. direction .. " " .. label) or
    ("no " .. label .. " in that direction")
end

function App:next_inline_link() self:goto_markdown_link("inline", 1, "inline link") end
function App:previous_inline_link()
  self:goto_markdown_link("inline", -1, "inline link")
end
function App:next_wiki_link() self:goto_markdown_link("wiki", 1, "wiki link") end
function App:previous_wiki_link()
  self:goto_markdown_link("wiki", -1, "wiki link")
end
function App:next_any_link() self:goto_markdown_link("any", 1, "link") end
function App:previous_any_link()
  self:goto_markdown_link("any", -1, "link")
end

function App:cursor_previous_paragraph()
  local changed = self:notebook():move_cursor_previous_paragraph()
  self.status = changed and "moved to previous paragraph" or
    "no previous paragraph"
end

function App:cursor_word_start()
  local changed = self:notebook():move_cursor_word_start()
  self.status = changed and "moved to word start" or "no word"
end

function App:cursor_word_end()
  local changed = self:notebook():move_cursor_word_end()
  self.status = changed and "moved to word end" or "no word"
end

function App:cursor_next_sentence()
  local changed = self:notebook():move_cursor_next_sentence()
  self.status = changed and "moved to next sentence" or "no next sentence"
end

function App:cursor_previous_sentence()
  local changed = self:notebook():move_cursor_previous_sentence()
  self.status = changed and "moved to previous sentence" or
    "no previous sentence"
end

function App:section_callout(kind, label)
  local changed = self:notebook():set_current_section_callout(kind)
  self.status = changed and ("converted section to " .. label .. " callout") or
    "section unchanged"
end

function App:section_note() self:section_callout("note", "note") end
function App:section_tip() self:section_callout("tip", "tip") end
function App:section_important()
  self:section_callout("important", "important")
end
function App:section_warning() self:section_callout("warning", "warning") end
function App:section_caution() self:section_callout("caution", "caution") end

function App:set_section_prefix(mode, label)
  local changed = self:notebook():set_current_section_prefix(mode)
  self.status = changed and ("converted section to " .. label) or
    "section unchanged"
end

function App:section_to_quote()
  self:set_section_prefix("quote", "blockquote")
end
function App:section_to_bullets()
  self:set_section_prefix("bullet", "bullet list")
end
function App:section_to_ordered()
  self:set_section_prefix("ordered", "ordered list")
end
function App:section_to_tasks()
  self:set_section_prefix("task", "task list")
end
function App:section_to_plain()
  self:set_section_prefix("plain", "plain text")
end

function App:style_section(style, label)
  local changed = self:notebook():style_current_section(style)
  self.status = changed and ("styled section as " .. label) or
    "section unchanged"
end

function App:section_bold() self:style_section("bold", "bold") end
function App:section_italic() self:style_section("italic", "italic") end
function App:section_code() self:style_section("code", "inline code") end
function App:section_strike() self:style_section("strike", "strikethrough") end
function App:section_highlight() self:style_section("highlight", "highlight") end

function App:transform_section_case(mode, label)
  local changed = self:notebook():transform_current_section_case(mode)
  self.status = changed and (label .. " applied to section") or
    "section unchanged"
end

function App:section_upper() self:transform_section_case("upper", "uppercase") end
function App:section_lower() self:transform_section_case("lower", "lowercase") end
function App:section_title() self:transform_section_case("title", "title case") end
function App:section_sentence()
  self:transform_section_case("sentence", "sentence case")
end
function App:section_toggle() self:transform_section_case("toggle", "toggle case") end

function App:goto_related_section(relation, label)
  local changed = self:notebook():goto_related_section(relation)
  self.status = changed and ("selected " .. label) or
    ("no " .. label)
end

function App:section_parent()
  self:goto_related_section("parent", "parent section")
end
function App:section_next_sibling()
  self:goto_related_section("next-sibling", "next sibling section")
end
function App:section_previous_sibling()
  self:goto_related_section("previous-sibling", "previous sibling section")
end
function App:section_first_child()
  self:goto_related_section("first-child", "first child section")
end
function App:section_last_child()
  self:goto_related_section("last-child", "last child section")
end

function App:select_section_start()
  local changed = self:notebook():select_section_start()
  self.status = changed and "selected section start" or "no heading section"
end

function App:select_section_end()
  local changed = self:notebook():select_section_end()
  self.status = changed and "selected section end" or "no heading section"
end

function App:insert_section_stat(key, label)
  local text = self:notebook():current_section_text()
  if text == nil then
    self.status = "no heading section"
    return
  end
  local stats = require("notebook.format").section_stats(text)
  self:insert_snippet(tostring(stats[key]), label)
end

function App:insert_section_characters()
  self:insert_section_stat("characters", "section character count")
end
function App:insert_section_words()
  self:insert_section_stat("words", "section word count")
end
function App:insert_section_lines()
  self:insert_section_stat("lines", "section line count")
end
function App:insert_section_paragraphs()
  self:insert_section_stat("paragraphs", "section paragraph count")
end
function App:insert_section_headings()
  self:insert_section_stat("headings", "section heading count")
end

function App:insert_section_markup_stat(key, label)
  local text = self:notebook():current_section_text()
  if text == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_markup_stats(text)[key]
  self:insert_snippet(tostring(value), label)
end

function App:insert_section_markdown_links()
  self:insert_section_markup_stat("markdown_links",
    "section Markdown link count")
end
function App:insert_section_wiki_links()
  self:insert_section_markup_stat("wiki_links", "section wiki link count")
end
function App:insert_section_tags()
  self:insert_section_markup_stat("tags", "section tag count")
end
function App:insert_section_code_fences()
  self:insert_section_markup_stat("code_fences", "section code fence count")
end
function App:insert_section_table_rows()
  self:insert_section_markup_stat("table_rows", "section table row count")
end

function App:insert_section_paragraph_stat(key, label, pattern)
  local text = self:notebook():current_section_text()
  if text == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_paragraph_stats(text)[key]
  if pattern ~= nil then value = string.format(pattern, value) end
  self:insert_snippet(tostring(value), label)
end

function App:insert_section_longest_paragraph()
  self:insert_section_paragraph_stat("longest_paragraph_words",
    "section longest paragraph length")
end
function App:insert_section_shortest_paragraph()
  self:insert_section_paragraph_stat("shortest_paragraph_words",
    "section shortest paragraph length")
end
function App:insert_section_average_paragraph()
  self:insert_section_paragraph_stat("average_paragraph_words",
    "section average paragraph length", "%.1f")
end
function App:insert_section_longest_paragraph_text()
  self:insert_section_paragraph_stat("longest_paragraph_text",
    "section longest paragraph text")
end
function App:insert_section_paragraphs_per_heading()
  self:insert_section_paragraph_stat("paragraphs_per_heading",
    "section paragraphs per heading", "%.1f")
end

function App:insert_section_sentence_stat(key, label, pattern)
  local text = self:notebook():current_section_text()
  if text == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_sentence_stats(text)[key]
  if pattern ~= nil then value = string.format(pattern, value) end
  self:insert_snippet(tostring(value), label)
end

function App:insert_section_longest_sentence()
  self:insert_section_sentence_stat("longest_sentence_words",
    "section longest sentence length")
end
function App:insert_section_shortest_sentence()
  self:insert_section_sentence_stat("shortest_sentence_words",
    "section shortest sentence length")
end
function App:insert_section_longest_sentence_text()
  self:insert_section_sentence_stat("longest_sentence_text",
    "section longest sentence text")
end
function App:insert_section_sentences_per_paragraph()
  self:insert_section_sentence_stat("sentences_per_paragraph",
    "section sentences per paragraph", "%.1f")
end
function App:insert_section_long_sentences()
  self:insert_section_sentence_stat("long_sentence_count",
    "section long sentence count")
end

function App:insert_section_line_stat(key, label, pattern)
  local text = self:notebook():current_section_text()
  if text == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_line_stats(text)[key]
  if pattern ~= nil then value = string.format(pattern, value) end
  self:insert_snippet(tostring(value), label)
end

function App:insert_section_shortest_line()
  self:insert_section_line_stat("shortest_line_length",
    "section shortest line length")
end
function App:insert_section_average_line()
  self:insert_section_line_stat("average_line_length",
    "section average line length", "%.1f")
end
function App:insert_section_blank_lines()
  self:insert_section_line_stat("blank_lines", "section blank line count")
end
function App:insert_section_nonblank_lines()
  self:insert_section_line_stat("nonblank_lines",
    "section nonblank line count")
end
function App:insert_section_longest_line_text()
  self:insert_section_line_stat("longest_line_text",
    "section longest line text")
end

function App:insert_section_metric(key, label, pattern)
  local text = self:notebook():current_section_text()
  if text == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_stats(text)[key]
  if value == nil then
    self.status = "section has no words"
    return
  end
  if pattern ~= nil then value = string.format(pattern, value) end
  self:insert_snippet(tostring(value), label)
end

function App:insert_section_unique_words()
  self:insert_section_metric("unique_words", "section unique word count")
end
function App:insert_section_longest_line()
  self:insert_section_metric("longest_line", "section longest line")
end
function App:insert_section_average_word_length()
  self:insert_section_metric("average_word_length",
    "section average word length", "%.1f")
end
function App:insert_section_sentences()
  self:insert_section_metric("sentences", "section sentence count")
end
function App:insert_section_reading_time()
  self:insert_section_metric("reading_minutes",
    "section reading time", "%.1f min")
end
function App:insert_section_longest_word()
  self:insert_section_metric("longest_word", "section longest word")
end
function App:insert_section_shortest_word()
  self:insert_section_metric("shortest_word", "section shortest word")
end
function App:insert_section_average_sentence_length()
  self:insert_section_metric("average_sentence_length",
    "section average sentence length", "%.1f")
end
function App:insert_section_type_token_ratio()
  self:insert_section_metric("type_token_ratio",
    "section type-token ratio", "%.2f")
end
function App:insert_section_common_word()
  self:insert_section_metric("most_common_word", "section most common word")
end
function App:insert_section_second_common_word()
  self:insert_section_metric("second_common_word",
    "section second most common word")
end
function App:insert_section_least_common_word()
  self:insert_section_metric("least_common_word",
    "section least common word")
end
function App:insert_section_hapax_count()
  self:insert_section_metric("hapax_count", "section hapax count")
end
function App:insert_section_longest_word_length()
  self:insert_section_metric("longest_word_length",
    "section longest word length")
end
function App:insert_section_shortest_word_length()
  self:insert_section_metric("shortest_word_length",
    "section shortest word length")
end

function App:strip_section_body_markup(mode, label)
  local changed = self:notebook():strip_current_section_body(mode)
  self.status = changed and ("stripped section body " .. label) or
    "section body unchanged"
end

function App:strip_section_body_links()
  self:strip_section_body_markup("links", "Markdown links")
end
function App:strip_section_body_wiki_links()
  self:strip_section_body_markup("wiki", "wiki links")
end
function App:strip_section_body_tags()
  self:strip_section_body_markup("tags", "tags")
end
function App:strip_section_body_emphasis()
  self:strip_section_body_markup("emphasis", "emphasis")
end
function App:strip_section_body_code()
  self:strip_section_body_markup("code", "inline code")
end

function App:copy_section_body_markup(mode, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return false
  end
  local exported = require("notebook.format").section_markup_export(body, mode)
  local ok = copy_text(exported)
  self.status = ok and ("copied section body " .. label) or
    "clipboard is unavailable"
  return ok
end

function App:copy_section_body_markdown_links()
  return self:copy_section_body_markup("markdown-links", "Markdown links")
end
function App:copy_section_body_wiki_links()
  return self:copy_section_body_markup("wiki-links", "wiki links")
end
function App:copy_section_body_tags()
  return self:copy_section_body_markup("tags", "tags")
end
function App:copy_section_body_code_fences()
  return self:copy_section_body_markup("fences", "code blocks")
end
function App:copy_section_body_tables()
  return self:copy_section_body_markup("tables", "table rows")
end

function App:reflow_section_body(mode, label, width)
  local changed = self:notebook():reflow_current_section_body(mode, width)
  self.status = changed and ("section body " .. label) or
    "section body unchanged"
end

function App:section_body_join() self:reflow_section_body("join", "joined") end
function App:section_body_normalize()
  self:reflow_section_body("normalize", "normalized")
end
function App:section_body_sentences()
  self:reflow_section_body("sentences", "split into sentences")
end
function App:section_body_wrap_60()
  self:reflow_section_body("wrap", "wrapped at 60 columns", 60)
end
function App:section_body_wrap_70()
  self:reflow_section_body("wrap", "wrapped at 70 columns", 70)
end
function App:section_body_wrap_90()
  self:reflow_section_body("wrap", "wrapped at 90 columns", 90)
end
function App:section_body_wrap_100()
  self:reflow_section_body("wrap", "wrapped at 100 columns", 100)
end
function App:section_body_wrap_120()
  self:reflow_section_body("wrap", "wrapped at 120 columns", 120)
end

function App:section_body_wrap_72()
  self:reflow_section_body("wrap", "wrapped at 72 columns", 72)
end
function App:section_body_wrap_80()
  self:reflow_section_body("wrap", "wrapped at 80 columns", 80)
end

function App:arrange_section_body_lines(mode, label)
  local changed = self:notebook():arrange_current_section_body_lines(mode)
  self.status = changed and ("section body lines " .. label) or
    "section body unchanged"
end

function App:arrange_section_body_lines_alpha()
  self:arrange_section_body_lines("alpha", "sorted alphabetically")
end
function App:arrange_section_body_lines_reverse()
  self:arrange_section_body_lines("reverse", "reversed")
end
function App:arrange_section_body_lines_length()
  self:arrange_section_body_lines("length", "sorted by length")
end
function App:arrange_section_body_lines_dedupe()
  self:arrange_section_body_lines("dedupe", "deduplicated")
end
function App:arrange_section_body_lines_number()
  self:arrange_section_body_lines("number", "numbered")
end
function App:arrange_section_body_lines_alpha_desc()
  self:arrange_section_body_lines("alpha_desc", "sorted reverse alphabetically")
end
function App:arrange_section_body_lines_length_desc()
  self:arrange_section_body_lines("length_desc", "sorted by length descending")
end
function App:arrange_section_body_lines_words_asc()
  self:arrange_section_body_lines("words_asc", "sorted by word count")
end
function App:arrange_section_body_lines_words_desc()
  self:arrange_section_body_lines("words_desc",
    "sorted by word count descending")
end
function App:arrange_section_body_lines_indent()
  self:arrange_section_body_lines("indent", "sorted by indentation")
end

function App:cleanup_section_body_text(mode, label)
  local changed = self:notebook():cleanup_current_section_body_text(mode)
  self.status = changed and ("section body " .. label) or
    "section body unchanged"
end

function App:capitalize_section_body_sentences()
  self:cleanup_section_body_text("capitalize", "sentences capitalized")
end
function App:add_section_body_period()
  self:cleanup_section_body_text("periods", "given a final period")
end
function App:remove_section_body_space_before_punctuation()
  self:cleanup_section_body_text("space-before-punctuation",
    "spaces before punctuation removed")
end
function App:fix_section_body_space_after_sentence()
  self:cleanup_section_body_text("space-after-sentence",
    "spaces after sentence punctuation fixed")
end
function App:trim_section_body_line_ends()
  self:cleanup_section_body_text("trim-line-ends", "line-ending whitespace trimmed")
end

function App:cleanup_section_body(mode, label)
  local changed = self:notebook():cleanup_current_section_body(mode)
  self.status = changed and ("section body " .. label) or
    "section body unchanged"
end

function App:trim_section_body_leading_blanks()
  self:cleanup_section_body("ltrim-blank", "leading blank lines removed")
end
function App:collapse_section_body_blanks()
  self:cleanup_section_body("collapse-blank", "blank lines collapsed")
end
function App:remove_section_body_blanks()
  self:cleanup_section_body("no-blank", "blank lines removed")
end
function App:blank_after_section_heading()
  self:cleanup_section_body("blank-after-heading",
    "separated from heading by blank line")
end
function App:unblank_after_section_heading()
  self:cleanup_section_body("unblank-after-heading",
    "blank line after heading removed")
end

function App:adjust_section_body_indent(mode, label)
  local changed = self:notebook():adjust_current_section_body_indent(mode)
  self.status = changed and ("section body lines " .. label) or
    "section body unchanged"
end

function App:indent_section_body()
  self:adjust_section_body_indent("indent", "indented by two spaces")
end
function App:outdent_section_body()
  self:adjust_section_body_indent("outdent", "outdented by two spaces")
end
function App:trim_section_body_trailing()
  self:adjust_section_body_indent("rtrim", "trailing whitespace trimmed")
end
function App:trim_section_body_leading()
  self:adjust_section_body_indent("ltrim", "leading whitespace trimmed")
end
function App:expand_section_body_tabs()
  self:adjust_section_body_indent("tabs", "tabs expanded to two spaces")
end

function App:insert_section_body_special_line(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local number = require("notebook.format").section_special_lines(body)[key]
  if number == nil then
    self.status = "section body has no matching line"
    return
  end
  self:insert_snippet(tostring(number), label)
end

function App:insert_section_body_first_blank_line()
  self:insert_section_body_special_line("first_blank",
    "section body first blank line")
end
function App:insert_section_body_last_blank_line()
  self:insert_section_body_special_line("last_blank",
    "section body last blank line")
end
function App:insert_section_body_first_indented_line()
  self:insert_section_body_special_line("first_indented",
    "section body first indented line")
end
function App:insert_section_body_first_trailing_line()
  self:insert_section_body_special_line("first_trailing",
    "section body first trailing-whitespace line")
end
function App:insert_section_body_first_tab_line()
  self:insert_section_body_special_line("first_tab",
    "section body first tab line")
end

function App:insert_section_body_line_percentage(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_line_percentages(body)[key]
  self:insert_snippet(string.format("%.1f%%", value), label)
end

function App:insert_section_body_blank_percentage()
  self:insert_section_body_line_percentage("blank",
    "section body blank line percentage")
end
function App:insert_section_body_nonblank_percentage()
  self:insert_section_body_line_percentage("nonblank",
    "section body nonblank line percentage")
end
function App:insert_section_body_indented_percentage()
  self:insert_section_body_line_percentage("indented",
    "section body indented line percentage")
end
function App:insert_section_body_trailing_percentage()
  self:insert_section_body_line_percentage("trailing",
    "section body trailing whitespace line percentage")
end
function App:insert_section_body_tabs_percentage()
  self:insert_section_body_line_percentage("tabs",
    "section body tab line percentage")
end

function App:insert_section_body_indent(key, label, pattern)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_indent_stats(body)[key]
  if pattern ~= nil then value = string.format(pattern, value) end
  self:insert_snippet(tostring(value), label)
end

function App:insert_section_body_first_line_indent()
  self:insert_section_body_indent("first",
    "section body first line indentation")
end
function App:insert_section_body_last_line_indent()
  self:insert_section_body_indent("last",
    "section body last line indentation")
end
function App:insert_section_body_shortest_line_indent()
  self:insert_section_body_indent("shortest",
    "section body shortest line indentation")
end
function App:insert_section_body_longest_line_indent()
  self:insert_section_body_indent("longest",
    "section body longest line indentation")
end
function App:insert_section_body_average_line_indent()
  self:insert_section_body_indent("average",
    "section body average line indentation", "%.1f")
end

function App:insert_section_body_line_number(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local number = require("notebook.format").section_line_numbers(body)[key]
  if number == nil then
    self.status = "section body has no lines"
    return
  end
  self:insert_snippet(tostring(number), label)
end

function App:insert_section_body_first_line_number()
  self:insert_section_body_line_number("first",
    "section body first line number")
end
function App:insert_section_body_last_line_number()
  self:insert_section_body_line_number("last",
    "section body last line number")
end
function App:insert_section_body_shortest_line_number()
  self:insert_section_body_line_number("shortest",
    "section body shortest line number")
end
function App:insert_section_body_longest_line_number()
  self:insert_section_body_line_number("longest",
    "section body longest line number")
end
function App:insert_section_body_middle_line_number()
  self:insert_section_body_line_number("middle",
    "section body middle line number")
end

function App:insert_section_body_paragraph_column(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local column = require("notebook.format").section_paragraph_columns(body)[key]
  if column == nil then
    self.status = "section body has no paragraphs"
    return
  end
  self:insert_snippet(tostring(column), label)
end

function App:insert_section_body_first_paragraph_column()
  self:insert_section_body_paragraph_column("first",
    "section body first paragraph column")
end
function App:insert_section_body_last_paragraph_column()
  self:insert_section_body_paragraph_column("last",
    "section body last paragraph column")
end
function App:insert_section_body_shortest_paragraph_column()
  self:insert_section_body_paragraph_column("shortest",
    "section body shortest paragraph column")
end
function App:insert_section_body_longest_paragraph_column()
  self:insert_section_body_paragraph_column("longest",
    "section body longest paragraph column")
end
function App:insert_section_body_middle_paragraph_column()
  self:insert_section_body_paragraph_column("middle",
    "section body middle paragraph column")
end

function App:insert_section_body_sentence_column(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local column = require("notebook.format").section_sentence_columns(body)[key]
  if column == nil then
    self.status = "section body has no sentences"
    return
  end
  self:insert_snippet(tostring(column), label)
end

function App:insert_section_body_first_sentence_column()
  self:insert_section_body_sentence_column("first",
    "section body first sentence column")
end
function App:insert_section_body_last_sentence_column()
  self:insert_section_body_sentence_column("last",
    "section body last sentence column")
end
function App:insert_section_body_shortest_sentence_column()
  self:insert_section_body_sentence_column("shortest",
    "section body shortest sentence column")
end
function App:insert_section_body_longest_sentence_column()
  self:insert_section_body_sentence_column("longest",
    "section body longest sentence column")
end
function App:insert_section_body_middle_sentence_column()
  self:insert_section_body_sentence_column("middle",
    "section body middle sentence column")
end

function App:insert_section_body_sentence_line(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local line = require("notebook.format").section_sentence_lines(body)[key]
  if line == nil then
    self.status = "section body has no sentences"
    return
  end
  self:insert_snippet(tostring(line), label)
end

function App:insert_section_body_first_sentence_line()
  self:insert_section_body_sentence_line("first",
    "section body first sentence line")
end
function App:insert_section_body_last_sentence_line()
  self:insert_section_body_sentence_line("last",
    "section body last sentence line")
end
function App:insert_section_body_shortest_sentence_line()
  self:insert_section_body_sentence_line("shortest",
    "section body shortest sentence line")
end
function App:insert_section_body_longest_sentence_line()
  self:insert_section_body_sentence_line("longest",
    "section body longest sentence line")
end
function App:insert_section_body_middle_sentence_line()
  self:insert_section_body_sentence_line("middle",
    "section body middle sentence line")
end

function App:insert_section_body_paragraph_line(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local line = require("notebook.format").section_paragraph_lines(body)[key]
  if line == nil then
    self.status = "section body has no paragraphs"
    return
  end
  self:insert_snippet(tostring(line), label)
end

function App:insert_section_body_first_paragraph_line()
  self:insert_section_body_paragraph_line("first",
    "section body first paragraph line")
end
function App:insert_section_body_last_paragraph_line()
  self:insert_section_body_paragraph_line("last",
    "section body last paragraph line")
end
function App:insert_section_body_shortest_paragraph_line()
  self:insert_section_body_paragraph_line("shortest",
    "section body shortest paragraph line")
end
function App:insert_section_body_longest_paragraph_line()
  self:insert_section_body_paragraph_line("longest",
    "section body longest paragraph line")
end
function App:insert_section_body_middle_paragraph_line()
  self:insert_section_body_paragraph_line("middle",
    "section body middle paragraph line")
end

function App:insert_section_body_word_column(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local column = require("notebook.format").section_word_column(body, key)
  if column == nil then
    self.status = "section body has no words"
    return
  end
  self:insert_snippet(tostring(column), label)
end

function App:insert_section_body_first_word_column()
  self:insert_section_body_word_column("first",
    "section body first word column")
end
function App:insert_section_body_last_word_column()
  self:insert_section_body_word_column("last", "section body last word column")
end
function App:insert_section_body_longest_word_column()
  self:insert_section_body_word_column("longest",
    "section body longest word column")
end
function App:insert_section_body_shortest_word_column()
  self:insert_section_body_word_column("shortest",
    "section body shortest word column")
end
function App:insert_section_body_common_word_column()
  self:insert_section_body_word_column("common",
    "section body most common word column")
end

function App:insert_section_body_word_line(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local line = require("notebook.format").section_word_line(body, key)
  if line == nil then
    self.status = "section body has no words"
    return
  end
  self:insert_snippet(tostring(line), label)
end

function App:insert_section_body_first_word_line()
  self:insert_section_body_word_line("first", "section body first word line")
end
function App:insert_section_body_last_word_line()
  self:insert_section_body_word_line("last", "section body last word line")
end
function App:insert_section_body_longest_word_line()
  self:insert_section_body_word_line("longest",
    "section body longest word line")
end
function App:insert_section_body_shortest_word_line()
  self:insert_section_body_word_line("shortest",
    "section body shortest word line")
end
function App:insert_section_body_common_word_line()
  self:insert_section_body_word_line("common",
    "section body most common word line")
end

function App:insert_section_body_word_occurrences(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local count = require("notebook.format").section_word_occurrence_count(body, key)
  if count == nil then
    self.status = "section body has no words"
    return
  end
  self:insert_snippet(tostring(count), label)
end

function App:insert_section_body_first_word_occurrences()
  self:insert_section_body_word_occurrences("first",
    "section body first word occurrences")
end
function App:insert_section_body_last_word_occurrences()
  self:insert_section_body_word_occurrences("last",
    "section body last word occurrences")
end
function App:insert_section_body_longest_word_occurrences()
  self:insert_section_body_word_occurrences("longest",
    "section body longest word occurrences")
end
function App:insert_section_body_shortest_word_occurrences()
  self:insert_section_body_word_occurrences("shortest",
    "section body shortest word occurrences")
end
function App:insert_section_body_common_word_occurrences()
  self:insert_section_body_word_occurrences("common",
    "section body most common word occurrences")
end

function App:copy_section_body_line_extreme(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return false
  end
  local line = require("notebook.format").section_line_extremes(body)[key]
  if line == nil then
    self.status = "section body has no lines"
    return false
  end
  local ok = copy_text(line)
  self.status = ok and ("copied section body " .. label) or
    "clipboard is unavailable"
  return ok
end

function App:copy_section_body_first_line()
  return self:copy_section_body_line_extreme("first", "first line")
end
function App:copy_section_body_last_line()
  return self:copy_section_body_line_extreme("last", "last line")
end
function App:copy_section_body_shortest_line()
  return self:copy_section_body_line_extreme("shortest", "shortest line")
end
function App:copy_section_body_longest_line()
  return self:copy_section_body_line_extreme("longest", "longest line")
end
function App:copy_section_body_middle_line()
  return self:copy_section_body_line_extreme("middle", "middle line")
end

function App:copy_section_body_paragraph_extreme(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return false
  end
  local paragraph = require("notebook.format").section_paragraph_extremes(body)[key]
  if paragraph == nil then
    self.status = "section body has no paragraphs"
    return false
  end
  local ok = copy_text(paragraph)
  self.status = ok and ("copied section body " .. label) or
    "clipboard is unavailable"
  return ok
end

function App:copy_section_body_first_paragraph()
  return self:copy_section_body_paragraph_extreme("first", "first paragraph")
end
function App:copy_section_body_last_paragraph()
  return self:copy_section_body_paragraph_extreme("last", "last paragraph")
end
function App:copy_section_body_shortest_paragraph()
  return self:copy_section_body_paragraph_extreme("shortest", "shortest paragraph")
end
function App:copy_section_body_longest_paragraph()
  return self:copy_section_body_paragraph_extreme("longest", "longest paragraph")
end
function App:copy_section_body_middle_paragraph()
  return self:copy_section_body_paragraph_extreme("middle", "middle paragraph")
end

function App:insert_section_body_numbered(mode, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_numbered_body(body, mode)
  self:insert_snippet(value, label)
end

function App:insert_section_body_with_line_numbers()
  self:insert_section_body_numbered("left",
    "section body with line numbers")
end
function App:insert_section_body_with_zero_padded_lines()
  self:insert_section_body_numbered("zero",
    "section body with zero-padded line numbers")
end
function App:insert_section_body_with_right_aligned_lines()
  self:insert_section_body_numbered("right",
    "section body with right-aligned line numbers")
end
function App:insert_section_body_with_nonblank_line_numbers()
  self:insert_section_body_numbered("nonblank",
    "section body with nonblank line numbers")
end
function App:insert_section_body_renumbered_nonblank()
  self:insert_section_body_numbered("renumber",
    "section body renumbered without blanks")
end

function App:keep_section_body_markup_lines(key, label)
  local changed = self:notebook():keep_current_section_body_markup_lines(key)
  self.status = changed and ("section body " .. label) or
    "section body unchanged"
end

function App:keep_section_body_heading_lines()
  self:keep_section_body_markup_lines("heading",
    "kept only heading lines")
end
function App:keep_section_body_list_lines()
  self:keep_section_body_markup_lines("list", "kept only list lines")
end
function App:keep_section_body_quote_lines()
  self:keep_section_body_markup_lines("quote", "kept only quote lines")
end
function App:keep_section_body_fence_lines()
  self:keep_section_body_markup_lines("fence",
    "kept only code fence lines")
end
function App:keep_section_body_table_lines()
  self:keep_section_body_markup_lines("table", "kept only table lines")
end

function App:remove_section_body_markup_lines(key, label)
  local changed = self:notebook():remove_current_section_body_markup_lines(key)
  self.status = changed and ("section body " .. label) or
    "section body unchanged"
end

function App:remove_section_body_heading_lines()
  self:remove_section_body_markup_lines("heading", "heading lines removed")
end
function App:remove_section_body_list_lines()
  self:remove_section_body_markup_lines("list", "list lines removed")
end
function App:remove_section_body_quote_lines()
  self:remove_section_body_markup_lines("quote", "quote lines removed")
end
function App:remove_section_body_fence_lines()
  self:remove_section_body_markup_lines("fence", "code fence lines removed")
end
function App:remove_section_body_table_lines()
  self:remove_section_body_markup_lines("table", "table lines removed")
end

function App:insert_section_body_markup_lines(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_markup_lines(body, key)
  self:insert_snippet(value, label)
end

function App:insert_section_body_heading_lines()
  self:insert_section_body_markup_lines("heading", "section body heading lines")
end
function App:insert_section_body_list_lines()
  self:insert_section_body_markup_lines("list", "section body list lines")
end
function App:insert_section_body_quote_lines()
  self:insert_section_body_markup_lines("quote", "section body quote lines")
end
function App:insert_section_body_fence_lines()
  self:insert_section_body_markup_lines("fence", "section body code fence lines")
end
function App:insert_section_body_table_lines()
  self:insert_section_body_markup_lines("table", "section body table lines")
end

function App:copy_section_body_markup_lines(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return false
  end
  local value = require("notebook.format").section_markup_lines(body, key)
  local ok = copy_text(value)
  self.status = ok and ("copied section body " .. label) or
    "clipboard is unavailable"
  return ok
end

function App:copy_section_body_heading_lines()
  return self:copy_section_body_markup_lines("heading", "heading lines")
end
function App:copy_section_body_list_lines()
  return self:copy_section_body_markup_lines("list", "list lines")
end
function App:copy_section_body_quote_lines()
  return self:copy_section_body_markup_lines("quote", "quote lines")
end
function App:copy_section_body_fence_lines()
  return self:copy_section_body_markup_lines("fence", "code fence lines")
end
function App:copy_section_body_table_lines()
  return self:copy_section_body_markup_lines("table", "table lines")
end

function App:keep_section_body_lines_by_length(key, label)
  local changed = self:notebook():keep_current_section_body_length_bucket(key)
  self.status = changed and ("section body " .. label) or
    "section body unchanged"
end

function App:keep_section_body_short_lines()
  self:keep_section_body_lines_by_length("short",
    "kept only lines up to 20 characters")
end
function App:keep_section_body_medium_lines()
  self:keep_section_body_lines_by_length("medium",
    "kept only lines with 21-40 characters")
end
function App:keep_section_body_long_lines()
  self:keep_section_body_lines_by_length("long",
    "kept only lines with 41-80 characters")
end
function App:keep_section_body_very_long_lines()
  self:keep_section_body_lines_by_length("very_long",
    "kept only lines with 81-120 characters")
end
function App:keep_section_body_huge_lines()
  self:keep_section_body_lines_by_length("huge",
    "kept only lines over 120 characters")
end

function App:insert_section_body_sentence_word_count(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_sentence_word_count_counts(body)[key]
  self:insert_snippet(tostring(value), label)
end

function App:insert_section_body_tiny_sentence_count()
  self:insert_section_body_sentence_word_count("tiny",
    "section body 1-5 word sentence count")
end
function App:insert_section_body_short_sentence_count()
  self:insert_section_body_sentence_word_count("short",
    "section body 6-10 word sentence count")
end
function App:insert_section_body_medium_sentence_count()
  self:insert_section_body_sentence_word_count("medium",
    "section body 11-20 word sentence count")
end
function App:insert_section_body_long_sentence_band_count()
  self:insert_section_body_sentence_word_count("long",
    "section body 21-40 word sentence count")
end
function App:insert_section_body_huge_sentence_count()
  self:insert_section_body_sentence_word_count("huge",
    "section body 41+ word sentence count")
end

function App:insert_section_body_sentence_word_percentage(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_sentence_word_count_percentages(body)[key]
  self:insert_snippet(string.format("%.1f%%", value), label)
end

function App:insert_section_body_tiny_sentence_percentage()
  self:insert_section_body_sentence_word_percentage("tiny",
    "section body 1-5 word sentence percentage")
end
function App:insert_section_body_short_sentence_percentage()
  self:insert_section_body_sentence_word_percentage("short",
    "section body 6-10 word sentence percentage")
end
function App:insert_section_body_medium_sentence_percentage()
  self:insert_section_body_sentence_word_percentage("medium",
    "section body 11-20 word sentence percentage")
end
function App:insert_section_body_long_sentence_band_percentage()
  self:insert_section_body_sentence_word_percentage("long",
    "section body 21-40 word sentence percentage")
end
function App:insert_section_body_huge_sentence_percentage()
  self:insert_section_body_sentence_word_percentage("huge",
    "section body 41+ word sentence percentage")
end

function App:insert_section_body_sentences_by_words(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_sentences_in_word_count_band(body, key)
  self:insert_snippet(value, label)
end

function App:insert_section_body_tiny_sentences()
  self:insert_section_body_sentences_by_words("tiny",
    "section body 1-5 word sentences")
end
function App:insert_section_body_short_sentences()
  self:insert_section_body_sentences_by_words("short",
    "section body 6-10 word sentences")
end
function App:insert_section_body_medium_sentences()
  self:insert_section_body_sentences_by_words("medium",
    "section body 11-20 word sentences")
end
function App:insert_section_body_long_sentences_band()
  self:insert_section_body_sentences_by_words("long",
    "section body 21-40 word sentences")
end
function App:insert_section_body_huge_sentences()
  self:insert_section_body_sentences_by_words("huge",
    "section body 41+ word sentences")
end

function App:insert_section_body_paragraph_word_percentage(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_paragraph_word_count_percentages(body)[key]
  self:insert_snippet(string.format("%.1f%%", value), label)
end

function App:insert_section_body_1_10_word_paragraph_percentage()
  self:insert_section_body_paragraph_word_percentage("tiny",
    "section body 1-10 word paragraph percentage")
end
function App:insert_section_body_11_25_word_paragraph_percentage()
  self:insert_section_body_paragraph_word_percentage("short",
    "section body 11-25 word paragraph percentage")
end
function App:insert_section_body_26_50_word_paragraph_percentage()
  self:insert_section_body_paragraph_word_percentage("medium",
    "section body 26-50 word paragraph percentage")
end
function App:insert_section_body_51_100_word_paragraph_percentage()
  self:insert_section_body_paragraph_word_percentage("long",
    "section body 51-100 word paragraph percentage")
end
function App:insert_section_body_101_plus_word_paragraph_percentage()
  self:insert_section_body_paragraph_word_percentage("huge",
    "section body 101+ word paragraph percentage")
end

function App:insert_section_body_paragraph_word_count(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_paragraph_word_count_counts(body)[key]
  self:insert_snippet(tostring(value), label)
end

function App:insert_section_body_1_10_word_paragraph_count()
  self:insert_section_body_paragraph_word_count("tiny",
    "section body 1-10 word paragraph count")
end
function App:insert_section_body_11_25_word_paragraph_count()
  self:insert_section_body_paragraph_word_count("short",
    "section body 11-25 word paragraph count")
end
function App:insert_section_body_26_50_word_paragraph_count()
  self:insert_section_body_paragraph_word_count("medium",
    "section body 26-50 word paragraph count")
end
function App:insert_section_body_51_100_word_paragraph_count()
  self:insert_section_body_paragraph_word_count("long",
    "section body 51-100 word paragraph count")
end
function App:insert_section_body_101_plus_word_paragraph_count()
  self:insert_section_body_paragraph_word_count("huge",
    "section body 101+ word paragraph count")
end

function App:keep_section_body_paragraphs_by_word_count(key, label)
  local changed = self:notebook():keep_current_section_body_paragraph_word_band(key)
  self.status = changed and ("section body " .. label) or
    "section body unchanged"
end

function App:keep_section_body_paragraphs_1_10_words()
  self:keep_section_body_paragraphs_by_word_count("tiny",
    "kept only 1-10 word paragraphs")
end
function App:keep_section_body_paragraphs_11_25_words()
  self:keep_section_body_paragraphs_by_word_count("short",
    "kept only 11-25 word paragraphs")
end
function App:keep_section_body_paragraphs_26_50_words()
  self:keep_section_body_paragraphs_by_word_count("medium",
    "kept only 26-50 word paragraphs")
end
function App:keep_section_body_paragraphs_51_100_words()
  self:keep_section_body_paragraphs_by_word_count("long",
    "kept only 51-100 word paragraphs")
end
function App:keep_section_body_paragraphs_101_plus_words()
  self:keep_section_body_paragraphs_by_word_count("huge",
    "kept only 101+ word paragraphs")
end

function App:remove_section_body_paragraphs_by_word_count(key, label)
  local changed = self:notebook():remove_current_section_body_paragraph_word_band(key)
  self.status = changed and ("section body " .. label) or
    "section body unchanged"
end

function App:remove_section_body_paragraphs_1_10_words()
  self:remove_section_body_paragraphs_by_word_count("tiny",
    "1-10 word paragraphs removed")
end
function App:remove_section_body_paragraphs_11_25_words()
  self:remove_section_body_paragraphs_by_word_count("short",
    "11-25 word paragraphs removed")
end
function App:remove_section_body_paragraphs_26_50_words()
  self:remove_section_body_paragraphs_by_word_count("medium",
    "26-50 word paragraphs removed")
end
function App:remove_section_body_paragraphs_51_100_words()
  self:remove_section_body_paragraphs_by_word_count("long",
    "51-100 word paragraphs removed")
end
function App:remove_section_body_paragraphs_101_plus_words()
  self:remove_section_body_paragraphs_by_word_count("huge",
    "101+ word paragraphs removed")
end

function App:insert_section_body_paragraphs_by_word_count(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_paragraphs_in_word_count_band(body, key)
  self:insert_snippet(value, label)
end

function App:insert_section_body_paragraphs_1_10_words()
  self:insert_section_body_paragraphs_by_word_count("tiny",
    "section body 1-10 word paragraphs")
end
function App:insert_section_body_paragraphs_11_25_words()
  self:insert_section_body_paragraphs_by_word_count("short",
    "section body 11-25 word paragraphs")
end
function App:insert_section_body_paragraphs_26_50_words()
  self:insert_section_body_paragraphs_by_word_count("medium",
    "section body 26-50 word paragraphs")
end
function App:insert_section_body_paragraphs_51_100_words()
  self:insert_section_body_paragraphs_by_word_count("long",
    "section body 51-100 word paragraphs")
end
function App:insert_section_body_paragraphs_101_plus_words()
  self:insert_section_body_paragraphs_by_word_count("huge",
    "section body 101+ word paragraphs")
end

function App:keep_section_body_paragraphs_by_sentence_count(key, label)
  local changed = self:notebook():keep_current_section_body_paragraph_sentence_band(key)
  self.status = changed and ("section body " .. label) or
    "section body unchanged"
end

function App:keep_section_body_one_sentence_paragraphs()
  self:keep_section_body_paragraphs_by_sentence_count("one",
    "kept only 1-sentence paragraphs")
end
function App:keep_section_body_two_sentence_paragraphs()
  self:keep_section_body_paragraphs_by_sentence_count("two",
    "kept only 2-sentence paragraphs")
end
function App:keep_section_body_three_to_five_sentence_paragraphs()
  self:keep_section_body_paragraphs_by_sentence_count("three_five",
    "kept only 3-5 sentence paragraphs")
end
function App:keep_section_body_six_to_ten_sentence_paragraphs()
  self:keep_section_body_paragraphs_by_sentence_count("six_ten",
    "kept only 6-10 sentence paragraphs")
end
function App:keep_section_body_eleven_plus_sentence_paragraphs()
  self:keep_section_body_paragraphs_by_sentence_count("eleven_plus",
    "kept only 11+ sentence paragraphs")
end

function App:keep_section_body_words_by_length(key, label)
  local changed = self:notebook():keep_current_section_body_word_length_band(key)
  self.status = changed and ("section body " .. label) or
    "section body unchanged"
end

function App:keep_section_body_1_2_char_words()
  self:keep_section_body_words_by_length("tiny", "kept only 1-2 character words")
end
function App:keep_section_body_3_4_char_words()
  self:keep_section_body_words_by_length("small", "kept only 3-4 character words")
end
function App:keep_section_body_5_6_char_words()
  self:keep_section_body_words_by_length("medium", "kept only 5-6 character words")
end
function App:keep_section_body_7_10_char_words()
  self:keep_section_body_words_by_length("long", "kept only 7-10 character words")
end
function App:keep_section_body_11_plus_char_words()
  self:keep_section_body_words_by_length("huge", "kept only 11+ character words")
end

function App:remove_section_body_words_by_length(key, label)
  local changed = self:notebook():remove_current_section_body_word_length_band(key)
  self.status = changed and ("section body " .. label) or
    "section body unchanged"
end

function App:remove_section_body_1_2_char_words()
  self:remove_section_body_words_by_length("tiny", "1-2 character words removed")
end
function App:remove_section_body_3_4_char_words()
  self:remove_section_body_words_by_length("small", "3-4 character words removed")
end
function App:remove_section_body_5_6_char_words()
  self:remove_section_body_words_by_length("medium", "5-6 character words removed")
end
function App:remove_section_body_7_10_char_words()
  self:remove_section_body_words_by_length("long", "7-10 character words removed")
end
function App:remove_section_body_11_plus_char_words()
  self:remove_section_body_words_by_length("huge", "11+ character words removed")
end

function App:keep_section_body_sentences_by_length(key, label)
  local changed = self:notebook():keep_current_section_body_sentence_length_band(key)
  self.status = changed and ("section body " .. label) or
    "section body unchanged"
end

function App:keep_section_body_up_to_40_char_sentences()
  self:keep_section_body_sentences_by_length("short",
    "kept only sentences up to 40 characters")
end
function App:keep_section_body_41_80_char_sentences()
  self:keep_section_body_sentences_by_length("medium",
    "kept only sentences with 41-80 characters")
end
function App:keep_section_body_81_120_char_sentences()
  self:keep_section_body_sentences_by_length("long",
    "kept only sentences with 81-120 characters")
end
function App:keep_section_body_121_200_char_sentences()
  self:keep_section_body_sentences_by_length("very_long",
    "kept only sentences with 121-200 characters")
end
function App:keep_section_body_over_200_char_sentences()
  self:keep_section_body_sentences_by_length("huge",
    "kept only sentences over 200 characters")
end

function App:remove_section_body_sentences_by_length(key, label)
  local changed = self:notebook():remove_current_section_body_sentence_length_band(key)
  self.status = changed and ("section body " .. label) or
    "section body unchanged"
end

function App:remove_section_body_up_to_40_char_sentences()
  self:remove_section_body_sentences_by_length("short",
    "sentences up to 40 characters removed")
end
function App:remove_section_body_41_80_char_sentences()
  self:remove_section_body_sentences_by_length("medium",
    "sentences with 41-80 characters removed")
end
function App:remove_section_body_81_120_char_sentences()
  self:remove_section_body_sentences_by_length("long",
    "sentences with 81-120 characters removed")
end
function App:remove_section_body_121_200_char_sentences()
  self:remove_section_body_sentences_by_length("very_long",
    "sentences with 121-200 characters removed")
end
function App:remove_section_body_over_200_char_sentences()
  self:remove_section_body_sentences_by_length("huge",
    "sentences over 200 characters removed")
end

function App:insert_section_body_sentence_length_percentage(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_sentence_length_percentages(body)[key]
  self:insert_snippet(string.format("%.1f%%", value), label)
end

function App:insert_section_body_up_to_40_char_sentence_percentage()
  self:insert_section_body_sentence_length_percentage("short",
    "section body sentences up to 40 characters percentage")
end
function App:insert_section_body_41_80_char_sentence_percentage()
  self:insert_section_body_sentence_length_percentage("medium",
    "section body sentences with 41-80 characters percentage")
end
function App:insert_section_body_81_120_char_sentence_percentage()
  self:insert_section_body_sentence_length_percentage("long",
    "section body sentences with 81-120 characters percentage")
end
function App:insert_section_body_121_200_char_sentence_percentage()
  self:insert_section_body_sentence_length_percentage("very_long",
    "section body sentences with 121-200 characters percentage")
end
function App:insert_section_body_over_200_char_sentence_percentage()
  self:insert_section_body_sentence_length_percentage("huge",
    "section body sentences over 200 characters percentage")
end

function App:insert_section_body_sentence_length_count(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_sentence_length_counts(body)[key]
  self:insert_snippet(tostring(value), label)
end

function App:insert_section_body_up_to_40_char_sentence_count()
  self:insert_section_body_sentence_length_count("short",
    "section body sentences up to 40 characters count")
end
function App:insert_section_body_41_80_char_sentence_count()
  self:insert_section_body_sentence_length_count("medium",
    "section body sentences with 41-80 characters count")
end
function App:insert_section_body_81_120_char_sentence_count()
  self:insert_section_body_sentence_length_count("long",
    "section body sentences with 81-120 characters count")
end
function App:insert_section_body_121_200_char_sentence_count()
  self:insert_section_body_sentence_length_count("very_long",
    "section body sentences with 121-200 characters count")
end
function App:insert_section_body_over_200_char_sentence_count()
  self:insert_section_body_sentence_length_count("huge",
    "section body sentences over 200 characters count")
end

function App:insert_section_body_sentences_by_length(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_sentences_in_length_band(body, key)
  self:insert_snippet(value, label)
end

function App:insert_section_body_up_to_40_char_sentences()
  self:insert_section_body_sentences_by_length("short",
    "section body sentences up to 40 characters")
end
function App:insert_section_body_41_80_char_sentences()
  self:insert_section_body_sentences_by_length("medium",
    "section body sentences with 41-80 characters")
end
function App:insert_section_body_81_120_char_sentences()
  self:insert_section_body_sentences_by_length("long",
    "section body sentences with 81-120 characters")
end
function App:insert_section_body_121_200_char_sentences()
  self:insert_section_body_sentences_by_length("very_long",
    "section body sentences with 121-200 characters")
end
function App:insert_section_body_over_200_char_sentences()
  self:insert_section_body_sentences_by_length("huge",
    "section body sentences over 200 characters")
end

function App:copy_section_body_sentences_by_length(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return false
  end
  local value = require("notebook.format").section_sentences_in_length_band(body, key)
  local ok = copy_text(value)
  self.status = ok and ("copied section body " .. label) or
    "clipboard is unavailable"
  return ok
end

function App:copy_section_body_up_to_40_char_sentences()
  return self:copy_section_body_sentences_by_length("short",
    "sentences up to 40 characters")
end
function App:copy_section_body_41_80_char_sentences()
  return self:copy_section_body_sentences_by_length("medium",
    "sentences with 41-80 characters")
end
function App:copy_section_body_81_120_char_sentences()
  return self:copy_section_body_sentences_by_length("long",
    "sentences with 81-120 characters")
end
function App:copy_section_body_121_200_char_sentences()
  return self:copy_section_body_sentences_by_length("very_long",
    "sentences with 121-200 characters")
end
function App:copy_section_body_over_200_char_sentences()
  return self:copy_section_body_sentences_by_length("huge",
    "sentences over 200 characters")
end

function App:remove_section_body_paragraphs_by_sentence_count(key, label)
  local changed = self:notebook():remove_current_section_body_paragraph_sentence_band(key)
  self.status = changed and ("section body " .. label) or
    "section body unchanged"
end

function App:remove_section_body_one_sentence_paragraphs()
  self:remove_section_body_paragraphs_by_sentence_count("one",
    "1-sentence paragraphs removed")
end
function App:remove_section_body_two_sentence_paragraphs()
  self:remove_section_body_paragraphs_by_sentence_count("two",
    "2-sentence paragraphs removed")
end
function App:remove_section_body_three_to_five_sentence_paragraphs()
  self:remove_section_body_paragraphs_by_sentence_count("three_five",
    "3-5 sentence paragraphs removed")
end
function App:remove_section_body_six_to_ten_sentence_paragraphs()
  self:remove_section_body_paragraphs_by_sentence_count("six_ten",
    "6-10 sentence paragraphs removed")
end
function App:remove_section_body_eleven_plus_sentence_paragraphs()
  self:remove_section_body_paragraphs_by_sentence_count("eleven_plus",
    "11+ sentence paragraphs removed")
end

function App:insert_section_body_paragraph_sentence_percentage(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_paragraph_sentence_count_percentages(body)[key]
  self:insert_snippet(string.format("%.1f%%", value), label)
end

function App:insert_section_body_one_sentence_paragraph_percentage()
  self:insert_section_body_paragraph_sentence_percentage("one",
    "section body 1-sentence paragraph percentage")
end
function App:insert_section_body_two_sentence_paragraph_percentage()
  self:insert_section_body_paragraph_sentence_percentage("two",
    "section body 2-sentence paragraph percentage")
end
function App:insert_section_body_three_to_five_sentence_paragraph_percentage()
  self:insert_section_body_paragraph_sentence_percentage("three_five",
    "section body 3-5 sentence paragraph percentage")
end
function App:insert_section_body_six_to_ten_sentence_paragraph_percentage()
  self:insert_section_body_paragraph_sentence_percentage("six_ten",
    "section body 6-10 sentence paragraph percentage")
end
function App:insert_section_body_eleven_plus_sentence_paragraph_percentage()
  self:insert_section_body_paragraph_sentence_percentage("eleven_plus",
    "section body 11+ sentence paragraph percentage")
end

function App:insert_section_body_paragraph_sentence_count(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_paragraph_sentence_count_counts(body)[key]
  self:insert_snippet(tostring(value), label)
end

function App:insert_section_body_one_sentence_paragraph_count()
  self:insert_section_body_paragraph_sentence_count("one",
    "section body 1-sentence paragraph count")
end
function App:insert_section_body_two_sentence_paragraph_count()
  self:insert_section_body_paragraph_sentence_count("two",
    "section body 2-sentence paragraph count")
end
function App:insert_section_body_three_to_five_sentence_paragraph_count()
  self:insert_section_body_paragraph_sentence_count("three_five",
    "section body 3-5 sentence paragraph count")
end
function App:insert_section_body_six_to_ten_sentence_paragraph_count()
  self:insert_section_body_paragraph_sentence_count("six_ten",
    "section body 6-10 sentence paragraph count")
end
function App:insert_section_body_eleven_plus_sentence_paragraph_count()
  self:insert_section_body_paragraph_sentence_count("eleven_plus",
    "section body 11+ sentence paragraph count")
end

function App:keep_section_body_paragraphs_by_length(key, label)
  local changed = self:notebook():keep_current_section_body_paragraph_length_band(key)
  self.status = changed and ("section body " .. label) or
    "section body unchanged"
end

function App:keep_section_body_up_to_80_char_paragraphs()
  self:keep_section_body_paragraphs_by_length("short",
    "kept only paragraphs up to 80 characters")
end
function App:keep_section_body_81_200_char_paragraphs()
  self:keep_section_body_paragraphs_by_length("medium",
    "kept only paragraphs with 81-200 characters")
end
function App:keep_section_body_201_500_char_paragraphs()
  self:keep_section_body_paragraphs_by_length("long",
    "kept only paragraphs with 201-500 characters")
end
function App:keep_section_body_501_1000_char_paragraphs()
  self:keep_section_body_paragraphs_by_length("very_long",
    "kept only paragraphs with 501-1000 characters")
end
function App:keep_section_body_over_1000_char_paragraphs()
  self:keep_section_body_paragraphs_by_length("huge",
    "kept only paragraphs over 1000 characters")
end

function App:remove_section_body_paragraphs_by_length(key, label)
  local changed = self:notebook():remove_current_section_body_paragraph_length_band(key)
  self.status = changed and ("section body " .. label) or
    "section body unchanged"
end

function App:remove_section_body_up_to_80_char_paragraphs()
  self:remove_section_body_paragraphs_by_length("short",
    "paragraphs up to 80 characters removed")
end
function App:remove_section_body_81_200_char_paragraphs()
  self:remove_section_body_paragraphs_by_length("medium",
    "paragraphs with 81-200 characters removed")
end
function App:remove_section_body_201_500_char_paragraphs()
  self:remove_section_body_paragraphs_by_length("long",
    "paragraphs with 201-500 characters removed")
end
function App:remove_section_body_501_1000_char_paragraphs()
  self:remove_section_body_paragraphs_by_length("very_long",
    "paragraphs with 501-1000 characters removed")
end
function App:remove_section_body_over_1000_char_paragraphs()
  self:remove_section_body_paragraphs_by_length("huge",
    "paragraphs over 1000 characters removed")
end

function App:insert_section_body_paragraph_length_percentage(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_paragraph_length_percentages(body)[key]
  self:insert_snippet(string.format("%.1f%%", value), label)
end

function App:insert_section_body_up_to_80_char_paragraph_percentage()
  self:insert_section_body_paragraph_length_percentage("short",
    "section body paragraphs up to 80 characters percentage")
end
function App:insert_section_body_81_200_char_paragraph_percentage()
  self:insert_section_body_paragraph_length_percentage("medium",
    "section body paragraphs with 81-200 characters percentage")
end
function App:insert_section_body_201_500_char_paragraph_percentage()
  self:insert_section_body_paragraph_length_percentage("long",
    "section body paragraphs with 201-500 characters percentage")
end
function App:insert_section_body_501_1000_char_paragraph_percentage()
  self:insert_section_body_paragraph_length_percentage("very_long",
    "section body paragraphs with 501-1000 characters percentage")
end
function App:insert_section_body_over_1000_char_paragraph_percentage()
  self:insert_section_body_paragraph_length_percentage("huge",
    "section body paragraphs over 1000 characters percentage")
end

function App:insert_section_body_paragraph_length_count(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_paragraph_length_counts(body)[key]
  self:insert_snippet(tostring(value), label)
end

function App:insert_section_body_up_to_80_char_paragraph_count()
  self:insert_section_body_paragraph_length_count("short",
    "section body paragraphs up to 80 characters count")
end
function App:insert_section_body_81_200_char_paragraph_count()
  self:insert_section_body_paragraph_length_count("medium",
    "section body paragraphs with 81-200 characters count")
end
function App:insert_section_body_201_500_char_paragraph_count()
  self:insert_section_body_paragraph_length_count("long",
    "section body paragraphs with 201-500 characters count")
end
function App:insert_section_body_501_1000_char_paragraph_count()
  self:insert_section_body_paragraph_length_count("very_long",
    "section body paragraphs with 501-1000 characters count")
end
function App:insert_section_body_over_1000_char_paragraph_count()
  self:insert_section_body_paragraph_length_count("huge",
    "section body paragraphs over 1000 characters count")
end

function App:insert_section_body_paragraphs_by_length(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_paragraphs_in_length_band(body, key)
  self:insert_snippet(value, label)
end

function App:insert_section_body_up_to_80_char_paragraphs()
  self:insert_section_body_paragraphs_by_length("short",
    "section body paragraphs up to 80 characters")
end
function App:insert_section_body_81_200_char_paragraphs()
  self:insert_section_body_paragraphs_by_length("medium",
    "section body paragraphs with 81-200 characters")
end
function App:insert_section_body_201_500_char_paragraphs()
  self:insert_section_body_paragraphs_by_length("long",
    "section body paragraphs with 201-500 characters")
end
function App:insert_section_body_501_1000_char_paragraphs()
  self:insert_section_body_paragraphs_by_length("very_long",
    "section body paragraphs with 501-1000 characters")
end
function App:insert_section_body_over_1000_char_paragraphs()
  self:insert_section_body_paragraphs_by_length("huge",
    "section body paragraphs over 1000 characters")
end

function App:copy_section_body_paragraphs_by_length(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return false
  end
  local value = require("notebook.format").section_paragraphs_in_length_band(body, key)
  local ok = copy_text(value)
  self.status = ok and ("copied section body " .. label) or
    "clipboard is unavailable"
  return ok
end

function App:copy_section_body_up_to_80_char_paragraphs()
  return self:copy_section_body_paragraphs_by_length("short",
    "paragraphs up to 80 characters")
end
function App:copy_section_body_81_200_char_paragraphs()
  return self:copy_section_body_paragraphs_by_length("medium",
    "paragraphs with 81-200 characters")
end
function App:copy_section_body_201_500_char_paragraphs()
  return self:copy_section_body_paragraphs_by_length("long",
    "paragraphs with 201-500 characters")
end
function App:copy_section_body_501_1000_char_paragraphs()
  return self:copy_section_body_paragraphs_by_length("very_long",
    "paragraphs with 501-1000 characters")
end
function App:copy_section_body_over_1000_char_paragraphs()
  return self:copy_section_body_paragraphs_by_length("huge",
    "paragraphs over 1000 characters")
end

function App:insert_section_body_paragraphs_by_sentence_count(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_paragraphs_in_sentence_count_band(body, key)
  self:insert_snippet(value, label)
end

function App:insert_section_body_one_sentence_paragraphs()
  self:insert_section_body_paragraphs_by_sentence_count("one",
    "section body 1-sentence paragraphs")
end
function App:insert_section_body_two_sentence_paragraphs()
  self:insert_section_body_paragraphs_by_sentence_count("two",
    "section body 2-sentence paragraphs")
end
function App:insert_section_body_three_to_five_sentence_paragraphs()
  self:insert_section_body_paragraphs_by_sentence_count("three_five",
    "section body 3-5 sentence paragraphs")
end
function App:insert_section_body_six_to_ten_sentence_paragraphs()
  self:insert_section_body_paragraphs_by_sentence_count("six_ten",
    "section body 6-10 sentence paragraphs")
end
function App:insert_section_body_eleven_plus_sentence_paragraphs()
  self:insert_section_body_paragraphs_by_sentence_count("eleven_plus",
    "section body 11+ sentence paragraphs")
end

function App:copy_section_body_paragraphs_by_sentence_count(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return false
  end
  local value = require("notebook.format").section_paragraphs_in_sentence_count_band(body, key)
  local ok = copy_text(value)
  self.status = ok and ("copied section body " .. label) or
    "clipboard is unavailable"
  return ok
end

function App:copy_section_body_one_sentence_paragraphs()
  return self:copy_section_body_paragraphs_by_sentence_count("one",
    "1-sentence paragraphs")
end
function App:copy_section_body_two_sentence_paragraphs()
  return self:copy_section_body_paragraphs_by_sentence_count("two",
    "2-sentence paragraphs")
end
function App:copy_section_body_three_to_five_sentence_paragraphs()
  return self:copy_section_body_paragraphs_by_sentence_count("three_five",
    "3-5 sentence paragraphs")
end
function App:copy_section_body_six_to_ten_sentence_paragraphs()
  return self:copy_section_body_paragraphs_by_sentence_count("six_ten",
    "6-10 sentence paragraphs")
end
function App:copy_section_body_eleven_plus_sentence_paragraphs()
  return self:copy_section_body_paragraphs_by_sentence_count("eleven_plus",
    "11+ sentence paragraphs")
end

function App:copy_section_body_paragraphs_by_word_count(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return false
  end
  local value = require("notebook.format").section_paragraphs_in_word_count_band(body, key)
  local ok = copy_text(value)
  self.status = ok and ("copied section body " .. label) or
    "clipboard is unavailable"
  return ok
end

function App:copy_section_body_paragraphs_1_10_words()
  return self:copy_section_body_paragraphs_by_word_count("tiny",
    "1-10 word paragraphs")
end
function App:copy_section_body_paragraphs_11_25_words()
  return self:copy_section_body_paragraphs_by_word_count("short",
    "11-25 word paragraphs")
end
function App:copy_section_body_paragraphs_26_50_words()
  return self:copy_section_body_paragraphs_by_word_count("medium",
    "26-50 word paragraphs")
end
function App:copy_section_body_paragraphs_51_100_words()
  return self:copy_section_body_paragraphs_by_word_count("long",
    "51-100 word paragraphs")
end
function App:copy_section_body_paragraphs_101_plus_words()
  return self:copy_section_body_paragraphs_by_word_count("huge",
    "101+ word paragraphs")
end

function App:keep_section_body_sentences_by_words(key, label)
  local changed = self:notebook():keep_current_section_body_sentence_word_band(key)
  self.status = changed and ("section body " .. label) or
    "section body unchanged"
end

function App:keep_section_body_tiny_sentences()
  self:keep_section_body_sentences_by_words("tiny",
    "kept only 1-5 word sentences")
end
function App:keep_section_body_short_sentences()
  self:keep_section_body_sentences_by_words("short",
    "kept only 6-10 word sentences")
end
function App:keep_section_body_medium_sentences()
  self:keep_section_body_sentences_by_words("medium",
    "kept only 11-20 word sentences")
end
function App:keep_section_body_long_sentences_band()
  self:keep_section_body_sentences_by_words("long",
    "kept only 21-40 word sentences")
end
function App:keep_section_body_huge_sentences()
  self:keep_section_body_sentences_by_words("huge",
    "kept only 41+ word sentences")
end

function App:remove_section_body_sentences_by_words(key, label)
  local changed = self:notebook():remove_current_section_body_sentence_word_band(key)
  self.status = changed and ("section body " .. label) or
    "section body unchanged"
end

function App:remove_section_body_tiny_sentences()
  self:remove_section_body_sentences_by_words("tiny",
    "1-5 word sentences removed")
end
function App:remove_section_body_short_sentences()
  self:remove_section_body_sentences_by_words("short",
    "6-10 word sentences removed")
end
function App:remove_section_body_medium_sentences()
  self:remove_section_body_sentences_by_words("medium",
    "11-20 word sentences removed")
end
function App:remove_section_body_long_sentences_band()
  self:remove_section_body_sentences_by_words("long",
    "21-40 word sentences removed")
end
function App:remove_section_body_huge_sentences()
  self:remove_section_body_sentences_by_words("huge",
    "41+ word sentences removed")
end

function App:copy_section_body_sentences_by_words(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return false
  end
  local value = require("notebook.format").section_sentences_in_word_count_band(body, key)
  local ok = copy_text(value)
  self.status = ok and ("copied section body " .. label) or
    "clipboard is unavailable"
  return ok
end

function App:copy_section_body_tiny_sentences()
  return self:copy_section_body_sentences_by_words("tiny", "1-5 word sentences")
end
function App:copy_section_body_short_sentences()
  return self:copy_section_body_sentences_by_words("short", "6-10 word sentences")
end
function App:copy_section_body_medium_sentences()
  return self:copy_section_body_sentences_by_words("medium", "11-20 word sentences")
end
function App:copy_section_body_long_sentences_band()
  return self:copy_section_body_sentences_by_words("long", "21-40 word sentences")
end
function App:copy_section_body_huge_sentences()
  return self:copy_section_body_sentences_by_words("huge", "41+ word sentences")
end

function App:keep_section_body_paragraphs_by_lines(key, label)
  local changed = self:notebook():keep_current_section_body_paragraph_line_band(key)
  self.status = changed and ("section body " .. label) or
    "section body unchanged"
end

function App:keep_section_body_one_line_paragraphs()
  self:keep_section_body_paragraphs_by_lines("one",
    "kept only 1-line paragraphs")
end
function App:keep_section_body_two_line_paragraphs()
  self:keep_section_body_paragraphs_by_lines("two",
    "kept only 2-line paragraphs")
end
function App:keep_section_body_three_to_five_line_paragraphs()
  self:keep_section_body_paragraphs_by_lines("three_five",
    "kept only 3-5 line paragraphs")
end
function App:keep_section_body_six_to_ten_line_paragraphs()
  self:keep_section_body_paragraphs_by_lines("six_ten",
    "kept only 6-10 line paragraphs")
end
function App:keep_section_body_eleven_plus_line_paragraphs()
  self:keep_section_body_paragraphs_by_lines("eleven_plus",
    "kept only 11+ line paragraphs")
end

function App:remove_section_body_paragraphs_by_lines(key, label)
  local changed = self:notebook():remove_current_section_body_paragraph_line_band(key)
  self.status = changed and ("section body " .. label) or
    "section body unchanged"
end

function App:remove_section_body_one_line_paragraphs()
  self:remove_section_body_paragraphs_by_lines("one",
    "1-line paragraphs removed")
end
function App:remove_section_body_two_line_paragraphs()
  self:remove_section_body_paragraphs_by_lines("two",
    "2-line paragraphs removed")
end
function App:remove_section_body_three_to_five_line_paragraphs()
  self:remove_section_body_paragraphs_by_lines("three_five",
    "3-5 line paragraphs removed")
end
function App:remove_section_body_six_to_ten_line_paragraphs()
  self:remove_section_body_paragraphs_by_lines("six_ten",
    "6-10 line paragraphs removed")
end
function App:remove_section_body_eleven_plus_line_paragraphs()
  self:remove_section_body_paragraphs_by_lines("eleven_plus",
    "11+ line paragraphs removed")
end

function App:insert_section_body_paragraphs_by_lines(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_paragraphs_in_line_band(body, key)
  self:insert_snippet(value, label)
end

function App:insert_section_body_one_line_paragraphs()
  self:insert_section_body_paragraphs_by_lines("one",
    "section body 1-line paragraphs")
end
function App:insert_section_body_two_line_paragraphs()
  self:insert_section_body_paragraphs_by_lines("two",
    "section body 2-line paragraphs")
end
function App:insert_section_body_three_to_five_line_paragraphs()
  self:insert_section_body_paragraphs_by_lines("three_five",
    "section body 3-5 line paragraphs")
end
function App:insert_section_body_six_to_ten_line_paragraphs()
  self:insert_section_body_paragraphs_by_lines("six_ten",
    "section body 6-10 line paragraphs")
end
function App:insert_section_body_eleven_plus_line_paragraphs()
  self:insert_section_body_paragraphs_by_lines("eleven_plus",
    "section body 11+ line paragraphs")
end

function App:copy_section_body_paragraphs_by_lines(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return false
  end
  local value = require("notebook.format").section_paragraphs_in_line_band(body, key)
  local ok = copy_text(value)
  self.status = ok and ("copied section body " .. label) or
    "clipboard is unavailable"
  return ok
end

function App:copy_section_body_one_line_paragraphs()
  return self:copy_section_body_paragraphs_by_lines("one",
    "1-line paragraphs")
end
function App:copy_section_body_two_line_paragraphs()
  return self:copy_section_body_paragraphs_by_lines("two",
    "2-line paragraphs")
end
function App:copy_section_body_three_to_five_line_paragraphs()
  return self:copy_section_body_paragraphs_by_lines("three_five",
    "3-5 line paragraphs")
end
function App:copy_section_body_six_to_ten_line_paragraphs()
  return self:copy_section_body_paragraphs_by_lines("six_ten",
    "6-10 line paragraphs")
end
function App:copy_section_body_eleven_plus_line_paragraphs()
  return self:copy_section_body_paragraphs_by_lines("eleven_plus",
    "11+ line paragraphs")
end

function App:insert_section_body_paragraph_line_percentage(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_paragraph_line_percentages(body)[key]
  self:insert_snippet(string.format("%.1f%%", value), label)
end

function App:insert_section_body_one_line_paragraph_percentage()
  self:insert_section_body_paragraph_line_percentage("one",
    "section body 1-line paragraph percentage")
end
function App:insert_section_body_two_line_paragraph_percentage()
  self:insert_section_body_paragraph_line_percentage("two",
    "section body 2-line paragraph percentage")
end
function App:insert_section_body_three_to_five_line_paragraph_percentage()
  self:insert_section_body_paragraph_line_percentage("three_five",
    "section body 3-5 line paragraph percentage")
end
function App:insert_section_body_six_to_ten_line_paragraph_percentage()
  self:insert_section_body_paragraph_line_percentage("six_ten",
    "section body 6-10 line paragraph percentage")
end
function App:insert_section_body_eleven_plus_line_paragraph_percentage()
  self:insert_section_body_paragraph_line_percentage("eleven_plus",
    "section body 11+ line paragraph percentage")
end

function App:insert_section_body_paragraph_line_count(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_paragraph_line_counts(body)[key]
  self:insert_snippet(tostring(value), label)
end

function App:insert_section_body_one_line_paragraph_count()
  self:insert_section_body_paragraph_line_count("one",
    "section body 1-line paragraph count")
end
function App:insert_section_body_two_line_paragraph_count()
  self:insert_section_body_paragraph_line_count("two",
    "section body 2-line paragraph count")
end
function App:insert_section_body_three_to_five_line_paragraph_count()
  self:insert_section_body_paragraph_line_count("three_five",
    "section body 3-5 line paragraph count")
end
function App:insert_section_body_six_to_ten_line_paragraph_count()
  self:insert_section_body_paragraph_line_count("six_ten",
    "section body 6-10 line paragraph count")
end
function App:insert_section_body_eleven_plus_line_paragraph_count()
  self:insert_section_body_paragraph_line_count("eleven_plus",
    "section body 11+ line paragraph count")
end

function App:insert_section_body_word_length_band(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_words_in_word_length_band(body, key)
  self:insert_snippet(value, label)
end

function App:insert_section_body_1_2_words()
  self:insert_section_body_word_length_band("tiny",
    "section body 1-2 character words")
end
function App:insert_section_body_3_4_words()
  self:insert_section_body_word_length_band("small",
    "section body 3-4 character words")
end
function App:insert_section_body_5_6_words()
  self:insert_section_body_word_length_band("medium",
    "section body 5-6 character words")
end
function App:insert_section_body_7_10_words()
  self:insert_section_body_word_length_band("long",
    "section body 7-10 character words")
end
function App:insert_section_body_11_plus_words()
  self:insert_section_body_word_length_band("huge",
    "section body 11+ character words")
end

function App:copy_section_body_word_length_band(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return false
  end
  local value = require("notebook.format").section_words_in_word_length_band(body, key)
  local ok = copy_text(value)
  self.status = ok and ("copied section body " .. label) or
    "clipboard is unavailable"
  return ok
end

function App:copy_section_body_1_2_words()
  return self:copy_section_body_word_length_band("tiny",
    "1-2 character words")
end
function App:copy_section_body_3_4_words()
  return self:copy_section_body_word_length_band("small",
    "3-4 character words")
end
function App:copy_section_body_5_6_words()
  return self:copy_section_body_word_length_band("medium",
    "5-6 character words")
end
function App:copy_section_body_7_10_words()
  return self:copy_section_body_word_length_band("long",
    "7-10 character words")
end
function App:copy_section_body_11_plus_words()
  return self:copy_section_body_word_length_band("huge",
    "11+ character words")
end

function App:insert_section_body_word_length_count(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_word_length_counts(body)[key]
  self:insert_snippet(tostring(value), label)
end

function App:insert_section_body_tiny_word_count()
  self:insert_section_body_word_length_count("tiny",
    "section body 1-2 character word count")
end
function App:insert_section_body_small_word_count()
  self:insert_section_body_word_length_count("small",
    "section body 3-4 character word count")
end
function App:insert_section_body_medium_word_count()
  self:insert_section_body_word_length_count("medium",
    "section body 5-6 character word count")
end
function App:insert_section_body_long_word_length_count()
  self:insert_section_body_word_length_count("long",
    "section body 7-10 character word count")
end
function App:insert_section_body_huge_word_count()
  self:insert_section_body_word_length_count("huge",
    "section body 11+ character word count")
end

function App:insert_section_body_word_length_percentage(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_word_length_percentages(body)[key]
  self:insert_snippet(string.format("%.1f%%", value), label)
end

function App:insert_section_body_tiny_word_percentage()
  self:insert_section_body_word_length_percentage("tiny",
    "section body 1-2 character word percentage")
end
function App:insert_section_body_small_word_percentage()
  self:insert_section_body_word_length_percentage("small",
    "section body 3-4 character word percentage")
end
function App:insert_section_body_medium_word_percentage()
  self:insert_section_body_word_length_percentage("medium",
    "section body 5-6 character word percentage")
end
function App:insert_section_body_long_word_length_percentage()
  self:insert_section_body_word_length_percentage("long",
    "section body 7-10 character word percentage")
end
function App:insert_section_body_huge_word_percentage()
  self:insert_section_body_word_length_percentage("huge",
    "section body 11+ character word percentage")
end

function App:insert_section_body_words_by_length(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_words_in_length_bucket(body, key)
  self:insert_snippet(value, label)
end

function App:insert_section_body_short_words()
  self:insert_section_body_words_by_length("short",
    "section body words up to 3 characters")
end
function App:insert_section_body_medium_words()
  self:insert_section_body_words_by_length("medium",
    "section body words with 4-6 characters")
end
function App:insert_section_body_long_words()
  self:insert_section_body_words_by_length("long",
    "section body words with 7-10 characters")
end
function App:insert_section_body_very_long_words()
  self:insert_section_body_words_by_length("very_long",
    "section body words with 11-15 characters")
end
function App:insert_section_body_huge_words()
  self:insert_section_body_words_by_length("huge",
    "section body words over 15 characters")
end

function App:copy_section_body_words_by_length(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return false
  end
  local value = require("notebook.format").section_words_in_length_bucket(body, key)
  local ok = copy_text(value)
  self.status = ok and ("copied section body " .. label) or
    "clipboard is unavailable"
  return ok
end

function App:copy_section_body_short_words()
  return self:copy_section_body_words_by_length("short",
    "words up to 3 characters")
end
function App:copy_section_body_medium_words()
  return self:copy_section_body_words_by_length("medium",
    "words with 4-6 characters")
end
function App:copy_section_body_long_words()
  return self:copy_section_body_words_by_length("long",
    "words with 7-10 characters")
end
function App:copy_section_body_very_long_words()
  return self:copy_section_body_words_by_length("very_long",
    "words with 11-15 characters")
end
function App:copy_section_body_huge_words()
  return self:copy_section_body_words_by_length("huge",
    "words over 15 characters")
end

function App:keep_section_body_lines_by_word_count(key, label)
  local changed = self:notebook():keep_current_section_body_line_word_band(key)
  self.status = changed and ("section body " .. label) or
    "section body unchanged"
end

function App:keep_section_body_lines_1_3_words()
  self:keep_section_body_lines_by_word_count("tiny",
    "kept only 1-3 word lines")
end
function App:keep_section_body_lines_4_6_words()
  self:keep_section_body_lines_by_word_count("short",
    "kept only 4-6 word lines")
end
function App:keep_section_body_lines_7_10_words()
  self:keep_section_body_lines_by_word_count("medium",
    "kept only 7-10 word lines")
end
function App:keep_section_body_lines_11_15_words()
  self:keep_section_body_lines_by_word_count("long",
    "kept only 11-15 word lines")
end
function App:keep_section_body_lines_16_plus_words()
  self:keep_section_body_lines_by_word_count("huge",
    "kept only 16+ word lines")
end

function App:remove_section_body_lines_by_word_count(key, label)
  local changed = self:notebook():remove_current_section_body_line_word_band(key)
  self.status = changed and ("section body " .. label) or
    "section body unchanged"
end

function App:remove_section_body_lines_1_3_words()
  self:remove_section_body_lines_by_word_count("tiny",
    "1-3 word lines removed")
end
function App:remove_section_body_lines_4_6_words()
  self:remove_section_body_lines_by_word_count("short",
    "4-6 word lines removed")
end
function App:remove_section_body_lines_7_10_words()
  self:remove_section_body_lines_by_word_count("medium",
    "7-10 word lines removed")
end
function App:remove_section_body_lines_11_15_words()
  self:remove_section_body_lines_by_word_count("long",
    "11-15 word lines removed")
end
function App:remove_section_body_lines_16_plus_words()
  self:remove_section_body_lines_by_word_count("huge",
    "16+ word lines removed")
end

function App:keep_section_body_words_by_frequency(key, label)
  local changed = self:notebook():keep_current_section_body_word_frequency_band(key)
  self.status = changed and ("section body " .. label) or
    "section body unchanged"
end

function App:keep_section_body_two_occurrence_words()
  self:keep_section_body_words_by_frequency("two", "kept only words occurring twice")
end
function App:keep_section_body_three_to_five_occurrence_words()
  self:keep_section_body_words_by_frequency("three_five",
    "kept only words occurring 3-5 times")
end
function App:keep_section_body_six_to_ten_occurrence_words()
  self:keep_section_body_words_by_frequency("six_ten",
    "kept only words occurring 6-10 times")
end
function App:keep_section_body_eleven_to_twenty_occurrence_words()
  self:keep_section_body_words_by_frequency("eleven_twenty",
    "kept only words occurring 11-20 times")
end
function App:keep_section_body_twenty_one_plus_occurrence_words()
  self:keep_section_body_words_by_frequency("twenty_one_plus",
    "kept only words occurring 21+ times")
end

function App:remove_section_body_words_by_frequency(key, label)
  local changed = self:notebook():remove_current_section_body_word_frequency_band(key)
  self.status = changed and ("section body " .. label) or
    "section body unchanged"
end

function App:remove_section_body_two_occurrence_words()
  self:remove_section_body_words_by_frequency("two", "words occurring twice removed")
end
function App:remove_section_body_three_to_five_occurrence_words()
  self:remove_section_body_words_by_frequency("three_five",
    "words occurring 3-5 times removed")
end
function App:remove_section_body_six_to_ten_occurrence_words()
  self:remove_section_body_words_by_frequency("six_ten",
    "words occurring 6-10 times removed")
end
function App:remove_section_body_eleven_to_twenty_occurrence_words()
  self:remove_section_body_words_by_frequency("eleven_twenty",
    "words occurring 11-20 times removed")
end
function App:remove_section_body_twenty_one_plus_occurrence_words()
  self:remove_section_body_words_by_frequency("twenty_one_plus",
    "words occurring 21+ times removed")
end

function App:keep_section_body_words_with_symbol(key, label)
  local changed = self:notebook():keep_current_section_body_symbol_word_band(key)
  self.status = changed and ("section body " .. label) or
    "section body unchanged"
end

function App:keep_section_body_hyphenated_words()
  self:keep_section_body_words_with_symbol("hyphen",
    "kept only hyphenated words")
end
function App:keep_section_body_underscored_words()
  self:keep_section_body_words_with_symbol("underscore",
    "kept only underscored words")
end
function App:keep_section_body_apostrophe_words()
  self:keep_section_body_words_with_symbol("apostrophe",
    "kept only apostrophe words")
end
function App:keep_section_body_dotted_words()
  self:keep_section_body_words_with_symbol("dot", "kept only dotted words")
end
function App:keep_section_body_slashed_words()
  self:keep_section_body_words_with_symbol("slash", "kept only slashed words")
end

function App:remove_section_body_words_with_symbol(key, label)
  local changed = self:notebook():remove_current_section_body_symbol_word_band(key)
  self.status = changed and ("section body " .. label) or
    "section body unchanged"
end

function App:remove_section_body_hyphenated_words()
  self:remove_section_body_words_with_symbol("hyphen",
    "hyphenated words removed")
end
function App:remove_section_body_underscored_words()
  self:remove_section_body_words_with_symbol("underscore",
    "underscored words removed")
end
function App:remove_section_body_apostrophe_words()
  self:remove_section_body_words_with_symbol("apostrophe",
    "apostrophe words removed")
end
function App:remove_section_body_dotted_words()
  self:remove_section_body_words_with_symbol("dot", "dotted words removed")
end
function App:remove_section_body_slashed_words()
  self:remove_section_body_words_with_symbol("slash", "slashed words removed")
end

function App:insert_section_body_symbol_word_percentage(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_symbol_word_percentages(body)[key]
  self:insert_snippet(string.format("%.1f%%", value), label)
end

function App:insert_section_body_hyphenated_word_percentage()
  self:insert_section_body_symbol_word_percentage("hyphen",
    "section body hyphenated word percentage")
end
function App:insert_section_body_underscored_word_percentage()
  self:insert_section_body_symbol_word_percentage("underscore",
    "section body underscored word percentage")
end
function App:insert_section_body_apostrophe_word_percentage()
  self:insert_section_body_symbol_word_percentage("apostrophe",
    "section body apostrophe word percentage")
end
function App:insert_section_body_dotted_word_percentage()
  self:insert_section_body_symbol_word_percentage("dot",
    "section body dotted word percentage")
end
function App:insert_section_body_slashed_word_percentage()
  self:insert_section_body_symbol_word_percentage("slash",
    "section body slashed word percentage")
end

function App:insert_section_body_symbol_word_count(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_symbol_word_counts(body)[key]
  self:insert_snippet(tostring(value), label)
end

function App:insert_section_body_hyphenated_word_count()
  self:insert_section_body_symbol_word_count("hyphen",
    "section body hyphenated word count")
end
function App:insert_section_body_underscored_word_count()
  self:insert_section_body_symbol_word_count("underscore",
    "section body underscored word count")
end
function App:insert_section_body_apostrophe_word_count()
  self:insert_section_body_symbol_word_count("apostrophe",
    "section body apostrophe word count")
end
function App:insert_section_body_dotted_word_count()
  self:insert_section_body_symbol_word_count("dot",
    "section body dotted word count")
end
function App:insert_section_body_slashed_word_count()
  self:insert_section_body_symbol_word_count("slash",
    "section body slashed word count")
end

function App:insert_section_body_words_with_symbol(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_words_with_symbol(body, key)
  self:insert_snippet(value, label)
end

function App:insert_section_body_hyphenated_words()
  self:insert_section_body_words_with_symbol("hyphen",
    "section body hyphenated words")
end
function App:insert_section_body_underscored_words()
  self:insert_section_body_words_with_symbol("underscore",
    "section body underscored words")
end
function App:insert_section_body_apostrophe_words()
  self:insert_section_body_words_with_symbol("apostrophe",
    "section body apostrophe words")
end
function App:insert_section_body_dotted_words()
  self:insert_section_body_words_with_symbol("dot", "section body dotted words")
end
function App:insert_section_body_slashed_words()
  self:insert_section_body_words_with_symbol("slash",
    "section body slashed words")
end

function App:keep_section_body_whitespace_lines(key, label)
  local changed = self:notebook():keep_current_section_body_whitespace_band(key)
  self.status = changed and ("section body " .. label) or
    "section body unchanged"
end

function App:keep_section_body_indented_lines()
  self:keep_section_body_whitespace_lines("indent", "kept only indented lines")
end
function App:keep_section_body_trailing_whitespace_lines()
  self:keep_section_body_whitespace_lines("trailing",
    "kept only trailing-whitespace lines")
end
function App:keep_section_body_tab_lines()
  self:keep_section_body_whitespace_lines("tab", "kept only tab lines")
end
function App:keep_section_body_double_space_lines()
  self:keep_section_body_whitespace_lines("double_space",
    "kept only double-space lines")
end
function App:keep_section_body_whitespace_only_lines()
  self:keep_section_body_whitespace_lines("whitespace_only",
    "kept only whitespace-only lines")
end

function App:remove_section_body_whitespace_lines(key, label)
  local changed = self:notebook():remove_current_section_body_whitespace_band(key)
  self.status = changed and ("section body " .. label) or
    "section body unchanged"
end

function App:remove_section_body_indented_lines()
  self:remove_section_body_whitespace_lines("indent", "indented lines removed")
end
function App:remove_section_body_trailing_whitespace_lines()
  self:remove_section_body_whitespace_lines("trailing",
    "trailing-whitespace lines removed")
end
function App:remove_section_body_tab_lines()
  self:remove_section_body_whitespace_lines("tab", "tab lines removed")
end
function App:remove_section_body_double_space_lines()
  self:remove_section_body_whitespace_lines("double_space",
    "double-space lines removed")
end
function App:remove_section_body_whitespace_only_lines()
  self:remove_section_body_whitespace_lines("whitespace_only",
    "whitespace-only lines removed")
end

function App:insert_section_body_whitespace_line_percentage(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_whitespace_line_percentages(body)[key]
  self:insert_snippet(string.format("%.1f%%", value), label)
end

function App:insert_section_body_indented_line_percentage()
  self:insert_section_body_whitespace_line_percentage("indent",
    "section body indented line percentage")
end
function App:insert_section_body_trailing_whitespace_line_percentage()
  self:insert_section_body_whitespace_line_percentage("trailing",
    "section body trailing-whitespace line percentage")
end
function App:insert_section_body_tab_line_percentage()
  self:insert_section_body_whitespace_line_percentage("tab",
    "section body tab line percentage")
end
function App:insert_section_body_double_space_line_percentage()
  self:insert_section_body_whitespace_line_percentage("double_space",
    "section body double-space line percentage")
end
function App:insert_section_body_whitespace_only_line_percentage()
  self:insert_section_body_whitespace_line_percentage("whitespace_only",
    "section body whitespace-only line percentage")
end

function App:insert_section_body_whitespace_line_count(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_whitespace_line_counts(body)[key]
  self:insert_snippet(tostring(value), label)
end

function App:insert_section_body_indented_line_count()
  self:insert_section_body_whitespace_line_count("indent",
    "section body indented line count")
end
function App:insert_section_body_trailing_whitespace_line_count()
  self:insert_section_body_whitespace_line_count("trailing",
    "section body trailing-whitespace line count")
end
function App:insert_section_body_tab_line_count()
  self:insert_section_body_whitespace_line_count("tab",
    "section body tab line count")
end
function App:insert_section_body_double_space_line_count()
  self:insert_section_body_whitespace_line_count("double_space",
    "section body double-space line count")
end
function App:insert_section_body_whitespace_only_line_count()
  self:insert_section_body_whitespace_line_count("whitespace_only",
    "section body whitespace-only line count")
end

function App:insert_section_body_whitespace_lines(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_whitespace_lines(body, key)
  self:insert_snippet(value, label)
end

function App:insert_section_body_indented_lines()
  self:insert_section_body_whitespace_lines("indent",
    "section body indented lines")
end
function App:insert_section_body_trailing_whitespace_lines()
  self:insert_section_body_whitespace_lines("trailing",
    "section body trailing-whitespace lines")
end
function App:insert_section_body_tab_lines()
  self:insert_section_body_whitespace_lines("tab", "section body tab lines")
end
function App:insert_section_body_double_space_lines()
  self:insert_section_body_whitespace_lines("double_space",
    "section body double-space lines")
end
function App:insert_section_body_whitespace_only_lines()
  self:insert_section_body_whitespace_lines("whitespace_only",
    "section body whitespace-only lines")
end

function App:keep_section_body_sentences_with_ending(key, label)
  local changed = self:notebook():keep_current_section_body_sentence_ending_band(key)
  self.status = changed and ("section body " .. label) or
    "section body unchanged"
end

function App:keep_section_body_period_sentences()
  self:keep_section_body_sentences_with_ending("period",
    "kept only period-ending sentences")
end
function App:keep_section_body_ellipsis_sentences()
  self:keep_section_body_sentences_with_ending("ellipsis",
    "kept only ellipsis-ending sentences")
end
function App:keep_section_body_question_sentences()
  self:keep_section_body_sentences_with_ending("question",
    "kept only question-ending sentences")
end
function App:keep_section_body_exclamation_sentences()
  self:keep_section_body_sentences_with_ending("exclamation",
    "kept only exclamation-ending sentences")
end
function App:keep_section_body_mixed_ending_sentences()
  self:keep_section_body_sentences_with_ending("mixed",
    "kept only mixed-ending sentences")
end

function App:remove_section_body_sentences_with_ending(key, label)
  local changed = self:notebook():remove_current_section_body_sentence_ending_band(key)
  self.status = changed and ("section body " .. label) or
    "section body unchanged"
end

function App:remove_section_body_period_sentences()
  self:remove_section_body_sentences_with_ending("period",
    "period-ending sentences removed")
end
function App:remove_section_body_ellipsis_sentences()
  self:remove_section_body_sentences_with_ending("ellipsis",
    "ellipsis-ending sentences removed")
end
function App:remove_section_body_question_sentences()
  self:remove_section_body_sentences_with_ending("question",
    "question-ending sentences removed")
end
function App:remove_section_body_exclamation_sentences()
  self:remove_section_body_sentences_with_ending("exclamation",
    "exclamation-ending sentences removed")
end
function App:remove_section_body_mixed_ending_sentences()
  self:remove_section_body_sentences_with_ending("mixed",
    "mixed-ending sentences removed")
end

function App:insert_section_body_sentence_ending_percentage(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_sentence_ending_percentages(body)[key]
  self:insert_snippet(string.format("%.1f%%", value), label)
end

function App:insert_section_body_period_sentence_percentage()
  self:insert_section_body_sentence_ending_percentage("period",
    "section body period-ending sentence percentage")
end
function App:insert_section_body_ellipsis_sentence_percentage()
  self:insert_section_body_sentence_ending_percentage("ellipsis",
    "section body ellipsis-ending sentence percentage")
end
function App:insert_section_body_question_sentence_percentage()
  self:insert_section_body_sentence_ending_percentage("question",
    "section body question-ending sentence percentage")
end
function App:insert_section_body_exclamation_sentence_percentage()
  self:insert_section_body_sentence_ending_percentage("exclamation",
    "section body exclamation-ending sentence percentage")
end
function App:insert_section_body_mixed_ending_sentence_percentage()
  self:insert_section_body_sentence_ending_percentage("mixed",
    "section body mixed-ending sentence percentage")
end

function App:insert_section_body_sentence_ending_count(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_sentence_ending_counts(body)[key]
  self:insert_snippet(tostring(value), label)
end

function App:insert_section_body_period_sentence_count()
  self:insert_section_body_sentence_ending_count("period",
    "section body period-ending sentence count")
end
function App:insert_section_body_ellipsis_sentence_count()
  self:insert_section_body_sentence_ending_count("ellipsis",
    "section body ellipsis-ending sentence count")
end
function App:insert_section_body_question_sentence_count()
  self:insert_section_body_sentence_ending_count("question",
    "section body question-ending sentence count")
end
function App:insert_section_body_exclamation_sentence_count()
  self:insert_section_body_sentence_ending_count("exclamation",
    "section body exclamation-ending sentence count")
end
function App:insert_section_body_mixed_ending_sentence_count()
  self:insert_section_body_sentence_ending_count("mixed",
    "section body mixed-ending sentence count")
end

function App:insert_section_body_sentences_with_ending(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_sentences_with_ending(body, key)
  self:insert_snippet(value, label)
end

function App:insert_section_body_period_sentences()
  self:insert_section_body_sentences_with_ending("period",
    "section body period-ending sentences")
end
function App:insert_section_body_ellipsis_sentences()
  self:insert_section_body_sentences_with_ending("ellipsis",
    "section body ellipsis-ending sentences")
end
function App:insert_section_body_question_sentences()
  self:insert_section_body_sentences_with_ending("question",
    "section body question-ending sentences")
end
function App:insert_section_body_exclamation_sentences()
  self:insert_section_body_sentences_with_ending("exclamation",
    "section body exclamation-ending sentences")
end
function App:insert_section_body_mixed_ending_sentences()
  self:insert_section_body_sentences_with_ending("mixed",
    "section body mixed-ending sentences")
end

function App:keep_section_body_list_lines(key, label)
  local changed = self:notebook():keep_current_section_body_list_band(key)
  self.status = changed and ("section body " .. label) or
    "section body unchanged"
end

function App:keep_section_body_dash_list_lines()
  self:keep_section_body_list_lines("dash", "kept only dash list lines")
end
function App:keep_section_body_asterisk_list_lines()
  self:keep_section_body_list_lines("asterisk",
    "kept only asterisk list lines")
end
function App:keep_section_body_plus_list_lines()
  self:keep_section_body_list_lines("plus", "kept only plus list lines")
end
function App:keep_section_body_ordered_dot_list_lines()
  self:keep_section_body_list_lines("ordered_dot",
    "kept only ordered-dot list lines")
end
function App:keep_section_body_ordered_paren_list_lines()
  self:keep_section_body_list_lines("ordered_paren",
    "kept only ordered-paren list lines")
end

function App:remove_section_body_list_lines(key, label)
  local changed = self:notebook():remove_current_section_body_list_band(key)
  self.status = changed and ("section body " .. label) or
    "section body unchanged"
end

function App:remove_section_body_dash_list_lines()
  self:remove_section_body_list_lines("dash", "dash list lines removed")
end
function App:remove_section_body_asterisk_list_lines()
  self:remove_section_body_list_lines("asterisk",
    "asterisk list lines removed")
end
function App:remove_section_body_plus_list_lines()
  self:remove_section_body_list_lines("plus", "plus list lines removed")
end
function App:remove_section_body_ordered_dot_list_lines()
  self:remove_section_body_list_lines("ordered_dot",
    "ordered-dot list lines removed")
end
function App:remove_section_body_ordered_paren_list_lines()
  self:remove_section_body_list_lines("ordered_paren",
    "ordered-paren list lines removed")
end

function App:insert_section_body_list_line_percentage(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_list_line_percentages(body)[key]
  self:insert_snippet(string.format("%.1f%%", value), label)
end

function App:insert_section_body_dash_list_line_percentage()
  self:insert_section_body_list_line_percentage("dash",
    "section body dash list line percentage")
end
function App:insert_section_body_asterisk_list_line_percentage()
  self:insert_section_body_list_line_percentage("asterisk",
    "section body asterisk list line percentage")
end
function App:insert_section_body_plus_list_line_percentage()
  self:insert_section_body_list_line_percentage("plus",
    "section body plus list line percentage")
end
function App:insert_section_body_ordered_dot_list_line_percentage()
  self:insert_section_body_list_line_percentage("ordered_dot",
    "section body ordered-dot list line percentage")
end
function App:insert_section_body_ordered_paren_list_line_percentage()
  self:insert_section_body_list_line_percentage("ordered_paren",
    "section body ordered-paren list line percentage")
end

function App:insert_section_body_list_line_count(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_list_line_counts(body)[key]
  self:insert_snippet(tostring(value), label)
end

function App:insert_section_body_dash_list_line_count()
  self:insert_section_body_list_line_count("dash",
    "section body dash list line count")
end
function App:insert_section_body_asterisk_list_line_count()
  self:insert_section_body_list_line_count("asterisk",
    "section body asterisk list line count")
end
function App:insert_section_body_plus_list_line_count()
  self:insert_section_body_list_line_count("plus",
    "section body plus list line count")
end
function App:insert_section_body_ordered_dot_list_line_count()
  self:insert_section_body_list_line_count("ordered_dot",
    "section body ordered-dot list line count")
end
function App:insert_section_body_ordered_paren_list_line_count()
  self:insert_section_body_list_line_count("ordered_paren",
    "section body ordered-paren list line count")
end

function App:insert_section_body_list_lines(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_list_lines(body, key)
  self:insert_snippet(value, label)
end

function App:insert_section_body_dash_list_lines()
  self:insert_section_body_list_lines("dash", "section body dash list lines")
end
function App:insert_section_body_asterisk_list_lines()
  self:insert_section_body_list_lines("asterisk",
    "section body asterisk list lines")
end
function App:insert_section_body_plus_list_lines()
  self:insert_section_body_list_lines("plus", "section body plus list lines")
end
function App:insert_section_body_ordered_dot_list_lines()
  self:insert_section_body_list_lines("ordered_dot",
    "section body ordered-dot list lines")
end
function App:insert_section_body_ordered_paren_list_lines()
  self:insert_section_body_list_lines("ordered_paren",
    "section body ordered-paren list lines")
end

function App:copy_section_body_heading_level_lines(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return false
  end
  local value = require("notebook.format").section_heading_level_lines(body, key)
  local ok = copy_text(value)
  self.status = ok and ("copied section body " .. label) or
    "clipboard is unavailable"
  return ok
end

function App:copy_section_body_h1_lines()
  return self:copy_section_body_heading_level_lines("h1", "H1 heading lines")
end
function App:copy_section_body_h2_lines()
  return self:copy_section_body_heading_level_lines("h2", "H2 heading lines")
end
function App:copy_section_body_h3_lines()
  return self:copy_section_body_heading_level_lines("h3", "H3 heading lines")
end
function App:copy_section_body_h4_lines()
  return self:copy_section_body_heading_level_lines("h4", "H4 heading lines")
end
function App:copy_section_body_h5_plus_lines()
  return self:copy_section_body_heading_level_lines("h5_plus",
    "H5+ heading lines")
end

function App:copy_section_body_list_lines(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return false
  end
  local value = require("notebook.format").section_list_lines(body, key)
  local ok = copy_text(value)
  self.status = ok and ("copied section body " .. label) or
    "clipboard is unavailable"
  return ok
end

function App:copy_section_body_dash_list_lines()
  return self:copy_section_body_list_lines("dash", "dash list lines")
end
function App:copy_section_body_asterisk_list_lines()
  return self:copy_section_body_list_lines("asterisk", "asterisk list lines")
end
function App:copy_section_body_plus_list_lines()
  return self:copy_section_body_list_lines("plus", "plus list lines")
end
function App:copy_section_body_ordered_dot_list_lines()
  return self:copy_section_body_list_lines("ordered_dot",
    "ordered-dot list lines")
end
function App:copy_section_body_ordered_paren_list_lines()
  return self:copy_section_body_list_lines("ordered_paren",
    "ordered-paren list lines")
end

function App:copy_section_body_sentences_with_ending(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return false
  end
  local value = require("notebook.format").section_sentences_with_ending(body, key)
  local ok = copy_text(value)
  self.status = ok and ("copied section body " .. label) or
    "clipboard is unavailable"
  return ok
end

function App:copy_section_body_period_sentences()
  return self:copy_section_body_sentences_with_ending("period",
    "period-ending sentences")
end
function App:copy_section_body_ellipsis_sentences()
  return self:copy_section_body_sentences_with_ending("ellipsis",
    "ellipsis-ending sentences")
end
function App:copy_section_body_question_sentences()
  return self:copy_section_body_sentences_with_ending("question",
    "question-ending sentences")
end
function App:copy_section_body_exclamation_sentences()
  return self:copy_section_body_sentences_with_ending("exclamation",
    "exclamation-ending sentences")
end
function App:copy_section_body_mixed_ending_sentences()
  return self:copy_section_body_sentences_with_ending("mixed",
    "mixed-ending sentences")
end

function App:keep_section_body_url_lines(key, label)
  local changed = self:notebook():keep_current_section_body_url_band(key)
  self.status = changed and ("section body " .. label) or
    "section body unchanged"
end

function App:keep_section_body_http_url_lines()
  self:keep_section_body_url_lines("http", "kept only HTTP URL lines")
end
function App:keep_section_body_https_url_lines()
  self:keep_section_body_url_lines("https", "kept only HTTPS URL lines")
end
function App:keep_section_body_ftp_url_lines()
  self:keep_section_body_url_lines("ftp", "kept only FTP URL lines")
end
function App:keep_section_body_mailto_url_lines()
  self:keep_section_body_url_lines("mailto", "kept only mailto lines")
end
function App:keep_section_body_file_url_lines()
  self:keep_section_body_url_lines("file", "kept only file URL lines")
end

function App:remove_section_body_url_lines(key, label)
  local changed = self:notebook():remove_current_section_body_url_band(key)
  self.status = changed and ("section body " .. label) or
    "section body unchanged"
end

function App:remove_section_body_http_url_lines()
  self:remove_section_body_url_lines("http", "HTTP URL lines removed")
end
function App:remove_section_body_https_url_lines()
  self:remove_section_body_url_lines("https", "HTTPS URL lines removed")
end
function App:remove_section_body_ftp_url_lines()
  self:remove_section_body_url_lines("ftp", "FTP URL lines removed")
end
function App:remove_section_body_mailto_url_lines()
  self:remove_section_body_url_lines("mailto", "mailto lines removed")
end
function App:remove_section_body_file_url_lines()
  self:remove_section_body_url_lines("file", "file URL lines removed")
end

function App:insert_section_body_url_line_percentage(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_url_line_percentages(body)[key]
  self:insert_snippet(string.format("%.1f%%", value), label)
end

function App:insert_section_body_http_url_line_percentage()
  self:insert_section_body_url_line_percentage("http",
    "section body HTTP URL line percentage")
end
function App:insert_section_body_https_url_line_percentage()
  self:insert_section_body_url_line_percentage("https",
    "section body HTTPS URL line percentage")
end
function App:insert_section_body_ftp_url_line_percentage()
  self:insert_section_body_url_line_percentage("ftp",
    "section body FTP URL line percentage")
end
function App:insert_section_body_mailto_url_line_percentage()
  self:insert_section_body_url_line_percentage("mailto",
    "section body mailto line percentage")
end
function App:insert_section_body_file_url_line_percentage()
  self:insert_section_body_url_line_percentage("file",
    "section body file URL line percentage")
end

function App:insert_section_body_url_line_count(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_url_line_counts(body)[key]
  self:insert_snippet(tostring(value), label)
end

function App:insert_section_body_http_url_line_count()
  self:insert_section_body_url_line_count("http",
    "section body HTTP URL line count")
end
function App:insert_section_body_https_url_line_count()
  self:insert_section_body_url_line_count("https",
    "section body HTTPS URL line count")
end
function App:insert_section_body_ftp_url_line_count()
  self:insert_section_body_url_line_count("ftp",
    "section body FTP URL line count")
end
function App:insert_section_body_mailto_url_line_count()
  self:insert_section_body_url_line_count("mailto",
    "section body mailto line count")
end
function App:insert_section_body_file_url_line_count()
  self:insert_section_body_url_line_count("file",
    "section body file URL line count")
end

function App:insert_section_body_url_lines(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_url_lines(body, key)
  self:insert_snippet(value, label)
end

function App:insert_section_body_http_url_lines()
  self:insert_section_body_url_lines("http", "section body HTTP URL lines")
end
function App:insert_section_body_https_url_lines()
  self:insert_section_body_url_lines("https", "section body HTTPS URL lines")
end
function App:insert_section_body_ftp_url_lines()
  self:insert_section_body_url_lines("ftp", "section body FTP URL lines")
end
function App:insert_section_body_mailto_url_lines()
  self:insert_section_body_url_lines("mailto", "section body mailto lines")
end
function App:insert_section_body_file_url_lines()
  self:insert_section_body_url_lines("file", "section body file URL lines")
end

function App:copy_section_body_url_lines(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return false
  end
  local value = require("notebook.format").section_url_lines(body, key)
  local ok = copy_text(value)
  self.status = ok and ("copied section body " .. label) or
    "clipboard is unavailable"
  return ok
end

function App:copy_section_body_http_url_lines()
  return self:copy_section_body_url_lines("http", "HTTP URL lines")
end
function App:copy_section_body_https_url_lines()
  return self:copy_section_body_url_lines("https", "HTTPS URL lines")
end
function App:copy_section_body_ftp_url_lines()
  return self:copy_section_body_url_lines("ftp", "FTP URL lines")
end
function App:copy_section_body_mailto_url_lines()
  return self:copy_section_body_url_lines("mailto", "mailto lines")
end
function App:copy_section_body_file_url_lines()
  return self:copy_section_body_url_lines("file", "file URL lines")
end

function App:copy_section_body_whitespace_lines(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return false
  end
  local value = require("notebook.format").section_whitespace_lines(body, key)
  local ok = copy_text(value)
  self.status = ok and ("copied section body " .. label) or
    "clipboard is unavailable"
  return ok
end

function App:copy_section_body_indented_lines()
  return self:copy_section_body_whitespace_lines("indent", "indented lines")
end
function App:copy_section_body_trailing_whitespace_lines()
  return self:copy_section_body_whitespace_lines("trailing",
    "trailing-whitespace lines")
end
function App:copy_section_body_tab_lines()
  return self:copy_section_body_whitespace_lines("tab", "tab lines")
end
function App:copy_section_body_double_space_lines()
  return self:copy_section_body_whitespace_lines("double_space",
    "double-space lines")
end
function App:copy_section_body_whitespace_only_lines()
  return self:copy_section_body_whitespace_lines("whitespace_only",
    "whitespace-only lines")
end

function App:copy_section_body_words_with_symbol(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return false
  end
  local value = require("notebook.format").section_words_with_symbol(body, key)
  local ok = copy_text(value)
  self.status = ok and ("copied section body " .. label) or
    "clipboard is unavailable"
  return ok
end

function App:copy_section_body_hyphenated_words()
  return self:copy_section_body_words_with_symbol("hyphen", "hyphenated words")
end
function App:copy_section_body_underscored_words()
  return self:copy_section_body_words_with_symbol("underscore",
    "underscored words")
end
function App:copy_section_body_apostrophe_words()
  return self:copy_section_body_words_with_symbol("apostrophe",
    "apostrophe words")
end
function App:copy_section_body_dotted_words()
  return self:copy_section_body_words_with_symbol("dot", "dotted words")
end
function App:copy_section_body_slashed_words()
  return self:copy_section_body_words_with_symbol("slash", "slashed words")
end

function App:keep_section_body_words_in_case_band(key, label)
  local changed = self:notebook():keep_current_section_body_word_case_band(key)
  self.status = changed and ("section body " .. label) or
    "section body unchanged"
end

function App:keep_section_body_uppercase_words()
  self:keep_section_body_words_in_case_band("uppercase",
    "kept only uppercase words")
end
function App:keep_section_body_lowercase_words()
  self:keep_section_body_words_in_case_band("lowercase",
    "kept only lowercase words")
end
function App:keep_section_body_capitalized_words()
  self:keep_section_body_words_in_case_band("capitalized",
    "kept only capitalized words")
end
function App:keep_section_body_mixed_case_words()
  self:keep_section_body_words_in_case_band("mixed",
    "kept only mixed-case words")
end
function App:keep_section_body_numeric_words()
  self:keep_section_body_words_in_case_band("numeric",
    "kept only numeric words")
end

function App:remove_section_body_words_in_case_band(key, label)
  local changed = self:notebook():remove_current_section_body_word_case_band(key)
  self.status = changed and ("section body " .. label) or
    "section body unchanged"
end

function App:remove_section_body_uppercase_words()
  self:remove_section_body_words_in_case_band("uppercase",
    "uppercase words removed")
end
function App:remove_section_body_lowercase_words()
  self:remove_section_body_words_in_case_band("lowercase",
    "lowercase words removed")
end
function App:remove_section_body_capitalized_words()
  self:remove_section_body_words_in_case_band("capitalized",
    "capitalized words removed")
end
function App:remove_section_body_mixed_case_words()
  self:remove_section_body_words_in_case_band("mixed",
    "mixed-case words removed")
end
function App:remove_section_body_numeric_words()
  self:remove_section_body_words_in_case_band("numeric",
    "numeric words removed")
end

function App:insert_section_body_word_case_percentage(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_word_case_percentages(body)[key]
  self:insert_snippet(string.format("%.1f%%", value), label)
end

function App:insert_section_body_uppercase_word_percentage()
  self:insert_section_body_word_case_percentage("uppercase",
    "section body uppercase word percentage")
end
function App:insert_section_body_lowercase_word_percentage()
  self:insert_section_body_word_case_percentage("lowercase",
    "section body lowercase word percentage")
end
function App:insert_section_body_mixed_case_word_percentage()
  self:insert_section_body_word_case_percentage("mixed",
    "section body mixed-case word percentage")
end
function App:insert_section_body_alphabetic_word_percentage()
  self:insert_section_body_word_case_percentage("alpha",
    "section body alphabetic word percentage")
end
function App:insert_section_body_digit_only_word_percentage()
  self:insert_section_body_word_case_percentage("digit_only",
    "section body digit-only word percentage")
end

function App:insert_section_body_word_case_count(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_word_case_counts(body)[key]
  self:insert_snippet(tostring(value), label)
end

function App:insert_section_body_uppercase_word_count()
  self:insert_section_body_word_case_count("uppercase",
    "section body uppercase word count")
end
function App:insert_section_body_lowercase_word_count()
  self:insert_section_body_word_case_count("lowercase",
    "section body lowercase word count")
end
function App:insert_section_body_capitalized_word_count()
  self:insert_section_body_word_case_count("capitalized",
    "section body capitalized word count")
end
function App:insert_section_body_mixed_case_word_count()
  self:insert_section_body_word_case_count("mixed",
    "section body mixed-case word count")
end
function App:insert_section_body_numeric_word_count()
  self:insert_section_body_word_case_count("numeric",
    "section body numeric word count")
end

function App:insert_section_body_words_in_case_band(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_words_in_case_band(body, key)
  self:insert_snippet(value, label)
end

function App:insert_section_body_uppercase_words()
  self:insert_section_body_words_in_case_band("uppercase",
    "section body uppercase words")
end
function App:insert_section_body_lowercase_words()
  self:insert_section_body_words_in_case_band("lowercase",
    "section body lowercase words")
end
function App:insert_section_body_capitalized_words()
  self:insert_section_body_words_in_case_band("capitalized",
    "section body capitalized words")
end
function App:insert_section_body_mixed_case_words()
  self:insert_section_body_words_in_case_band("mixed",
    "section body mixed-case words")
end
function App:insert_section_body_numeric_words()
  self:insert_section_body_words_in_case_band("numeric",
    "section body numeric words")
end

function App:copy_section_body_words_in_case_band(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return false
  end
  local value = require("notebook.format").section_words_in_case_band(body, key)
  local ok = copy_text(value)
  self.status = ok and ("copied section body " .. label) or
    "clipboard is unavailable"
  return ok
end

function App:copy_section_body_uppercase_words()
  return self:copy_section_body_words_in_case_band("uppercase",
    "uppercase words")
end
function App:copy_section_body_lowercase_words()
  return self:copy_section_body_words_in_case_band("lowercase",
    "lowercase words")
end
function App:copy_section_body_capitalized_words()
  return self:copy_section_body_words_in_case_band("capitalized",
    "capitalized words")
end
function App:copy_section_body_mixed_case_words()
  return self:copy_section_body_words_in_case_band("mixed", "mixed-case words")
end
function App:copy_section_body_numeric_words()
  return self:copy_section_body_words_in_case_band("numeric", "numeric words")
end

function App:keep_section_body_inline_markup_lines(key, label)
  local changed = self:notebook():keep_current_section_body_inline_markup_band(key)
  self.status = changed and ("section body " .. label) or
    "section body unchanged"
end

function App:keep_section_body_markdown_link_lines()
  self:keep_section_body_inline_markup_lines("link",
    "kept only Markdown link lines")
end
function App:keep_section_body_wiki_link_lines()
  self:keep_section_body_inline_markup_lines("wiki",
    "kept only wiki link lines")
end
function App:keep_section_body_tag_lines()
  self:keep_section_body_inline_markup_lines("tag", "kept only tag lines")
end
function App:keep_section_body_inline_code_lines()
  self:keep_section_body_inline_markup_lines("code",
    "kept only inline code lines")
end
function App:keep_section_body_emphasis_lines()
  self:keep_section_body_inline_markup_lines("emphasis",
    "kept only emphasis lines")
end

function App:remove_section_body_inline_markup_lines(key, label)
  local changed = self:notebook():remove_current_section_body_inline_markup_band(key)
  self.status = changed and ("section body " .. label) or
    "section body unchanged"
end

function App:remove_section_body_markdown_link_lines()
  self:remove_section_body_inline_markup_lines("link",
    "Markdown link lines removed")
end
function App:remove_section_body_wiki_link_lines()
  self:remove_section_body_inline_markup_lines("wiki",
    "wiki link lines removed")
end
function App:remove_section_body_tag_lines()
  self:remove_section_body_inline_markup_lines("tag", "tag lines removed")
end
function App:remove_section_body_inline_code_lines()
  self:remove_section_body_inline_markup_lines("code",
    "inline code lines removed")
end
function App:remove_section_body_emphasis_lines()
  self:remove_section_body_inline_markup_lines("emphasis",
    "emphasis lines removed")
end

function App:insert_section_body_inline_markup_line_percentage(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_inline_markup_line_percentages(body)[key]
  self:insert_snippet(string.format("%.1f%%", value), label)
end

function App:insert_section_body_markdown_link_line_percentage()
  self:insert_section_body_inline_markup_line_percentage("link",
    "section body Markdown link line percentage")
end
function App:insert_section_body_wiki_link_line_percentage()
  self:insert_section_body_inline_markup_line_percentage("wiki",
    "section body wiki link line percentage")
end
function App:insert_section_body_tag_line_percentage()
  self:insert_section_body_inline_markup_line_percentage("tag",
    "section body tag line percentage")
end
function App:insert_section_body_inline_code_line_percentage()
  self:insert_section_body_inline_markup_line_percentage("code",
    "section body inline code line percentage")
end
function App:insert_section_body_emphasis_line_percentage()
  self:insert_section_body_inline_markup_line_percentage("emphasis",
    "section body emphasis line percentage")
end

function App:insert_section_body_inline_markup_line_count(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_inline_markup_line_counts(body)[key]
  self:insert_snippet(tostring(value), label)
end

function App:insert_section_body_markdown_link_line_count()
  self:insert_section_body_inline_markup_line_count("link",
    "section body Markdown link line count")
end
function App:insert_section_body_wiki_link_line_count()
  self:insert_section_body_inline_markup_line_count("wiki",
    "section body wiki link line count")
end
function App:insert_section_body_tag_line_count()
  self:insert_section_body_inline_markup_line_count("tag",
    "section body tag line count")
end
function App:insert_section_body_inline_code_line_count()
  self:insert_section_body_inline_markup_line_count("code",
    "section body inline code line count")
end
function App:insert_section_body_emphasis_line_count()
  self:insert_section_body_inline_markup_line_count("emphasis",
    "section body emphasis line count")
end

function App:insert_section_body_inline_markup_lines(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_inline_markup_lines(body, key)
  self:insert_snippet(value, label)
end

function App:insert_section_body_markdown_link_lines()
  self:insert_section_body_inline_markup_lines("link",
    "section body Markdown link lines")
end
function App:insert_section_body_wiki_link_lines()
  self:insert_section_body_inline_markup_lines("wiki",
    "section body wiki link lines")
end
function App:insert_section_body_tag_lines()
  self:insert_section_body_inline_markup_lines("tag",
    "section body tag lines")
end
function App:insert_section_body_inline_code_lines()
  self:insert_section_body_inline_markup_lines("code",
    "section body inline code lines")
end
function App:insert_section_body_emphasis_lines()
  self:insert_section_body_inline_markup_lines("emphasis",
    "section body emphasis lines")
end

function App:copy_section_body_inline_markup_lines(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return false
  end
  local value = require("notebook.format").section_inline_markup_lines(body, key)
  local ok = copy_text(value)
  self.status = ok and ("copied section body " .. label) or
    "clipboard is unavailable"
  return ok
end

function App:copy_section_body_markdown_link_lines()
  return self:copy_section_body_inline_markup_lines("link", "Markdown link lines")
end
function App:copy_section_body_wiki_link_lines()
  return self:copy_section_body_inline_markup_lines("wiki", "wiki link lines")
end
function App:copy_section_body_tag_lines()
  return self:copy_section_body_inline_markup_lines("tag", "tag lines")
end
function App:copy_section_body_inline_code_lines()
  return self:copy_section_body_inline_markup_lines("code", "inline code lines")
end
function App:copy_section_body_emphasis_lines()
  return self:copy_section_body_inline_markup_lines("emphasis", "emphasis lines")
end

function App:keep_section_body_lines_with_marker(marker, label)
  local changed = self:notebook():keep_current_section_body_marker_band(marker)
  self.status = changed and ("section body " .. label) or
    "section body unchanged"
end

function App:keep_section_body_todo_lines()
  self:keep_section_body_lines_with_marker("TODO", "kept only TODO lines")
end
function App:keep_section_body_fixme_lines()
  self:keep_section_body_lines_with_marker("FIXME", "kept only FIXME lines")
end
function App:keep_section_body_note_lines()
  self:keep_section_body_lines_with_marker("NOTE", "kept only NOTE lines")
end
function App:keep_section_body_warning_lines()
  self:keep_section_body_lines_with_marker("WARNING", "kept only WARNING lines")
end
function App:keep_section_body_hack_lines()
  self:keep_section_body_lines_with_marker("HACK", "kept only HACK lines")
end

function App:remove_section_body_lines_with_marker(marker, label)
  local changed = self:notebook():remove_current_section_body_marker_band(marker)
  self.status = changed and ("section body " .. label) or
    "section body unchanged"
end

function App:remove_section_body_todo_lines()
  self:remove_section_body_lines_with_marker("TODO", "TODO lines removed")
end
function App:remove_section_body_fixme_lines()
  self:remove_section_body_lines_with_marker("FIXME", "FIXME lines removed")
end
function App:remove_section_body_note_lines()
  self:remove_section_body_lines_with_marker("NOTE", "NOTE lines removed")
end
function App:remove_section_body_warning_lines()
  self:remove_section_body_lines_with_marker("WARNING", "WARNING lines removed")
end
function App:remove_section_body_hack_lines()
  self:remove_section_body_lines_with_marker("HACK", "HACK lines removed")
end

function App:insert_section_body_marker_line_percentage(marker, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_marker_line_percentages(body)[marker:lower()]
  self:insert_snippet(string.format("%.1f%%", value), label)
end

function App:insert_section_body_todo_line_percentage()
  self:insert_section_body_marker_line_percentage("TODO",
    "section body TODO line percentage")
end
function App:insert_section_body_fixme_line_percentage()
  self:insert_section_body_marker_line_percentage("FIXME",
    "section body FIXME line percentage")
end
function App:insert_section_body_note_line_percentage()
  self:insert_section_body_marker_line_percentage("NOTE",
    "section body NOTE line percentage")
end
function App:insert_section_body_warning_line_percentage()
  self:insert_section_body_marker_line_percentage("WARNING",
    "section body WARNING line percentage")
end
function App:insert_section_body_hack_line_percentage()
  self:insert_section_body_marker_line_percentage("HACK",
    "section body HACK line percentage")
end

function App:insert_section_body_marker_line_count(marker, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_marker_line_counts(body)[marker:lower()]
  self:insert_snippet(tostring(value), label)
end

function App:insert_section_body_todo_line_count()
  self:insert_section_body_marker_line_count("TODO",
    "section body TODO line count")
end
function App:insert_section_body_fixme_line_count()
  self:insert_section_body_marker_line_count("FIXME",
    "section body FIXME line count")
end
function App:insert_section_body_note_line_count()
  self:insert_section_body_marker_line_count("NOTE",
    "section body NOTE line count")
end
function App:insert_section_body_warning_line_count()
  self:insert_section_body_marker_line_count("WARNING",
    "section body WARNING line count")
end
function App:insert_section_body_hack_line_count()
  self:insert_section_body_marker_line_count("HACK",
    "section body HACK line count")
end

function App:insert_section_body_lines_with_marker(marker, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_lines_with_marker(body, marker)
  self:insert_snippet(value, label)
end

function App:insert_section_body_todo_lines()
  self:insert_section_body_lines_with_marker("TODO", "section body TODO lines")
end
function App:insert_section_body_fixme_lines()
  self:insert_section_body_lines_with_marker("FIXME", "section body FIXME lines")
end
function App:insert_section_body_note_lines()
  self:insert_section_body_lines_with_marker("NOTE", "section body NOTE lines")
end
function App:insert_section_body_warning_lines()
  self:insert_section_body_lines_with_marker("WARNING", "section body WARNING lines")
end
function App:insert_section_body_hack_lines()
  self:insert_section_body_lines_with_marker("HACK", "section body HACK lines")
end

function App:copy_section_body_lines_with_marker(marker, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return false
  end
  local value = require("notebook.format").section_lines_with_marker(body, marker)
  local ok = copy_text(value)
  self.status = ok and ("copied section body " .. label) or
    "clipboard is unavailable"
  return ok
end

function App:copy_section_body_todo_lines()
  return self:copy_section_body_lines_with_marker("TODO", "TODO lines")
end
function App:copy_section_body_fixme_lines()
  return self:copy_section_body_lines_with_marker("FIXME", "FIXME lines")
end
function App:copy_section_body_note_lines()
  return self:copy_section_body_lines_with_marker("NOTE", "NOTE lines")
end
function App:copy_section_body_warning_lines()
  return self:copy_section_body_lines_with_marker("WARNING", "WARNING lines")
end
function App:copy_section_body_hack_lines()
  return self:copy_section_body_lines_with_marker("HACK", "HACK lines")
end

function App:keep_section_body_lines_ending_with(punctuation, label)
  local changed = self:notebook():keep_current_section_body_line_ending_band(punctuation)
  self.status = changed and ("section body " .. label) or
    "section body unchanged"
end

function App:keep_section_body_period_lines()
  self:keep_section_body_lines_ending_with(".", "kept only period-ending lines")
end
function App:keep_section_body_question_lines()
  self:keep_section_body_lines_ending_with("?", "kept only question-ending lines")
end
function App:keep_section_body_exclamation_lines()
  self:keep_section_body_lines_ending_with("!", "kept only exclamation-ending lines")
end
function App:keep_section_body_colon_lines()
  self:keep_section_body_lines_ending_with(":", "kept only colon-ending lines")
end
function App:keep_section_body_semicolon_lines()
  self:keep_section_body_lines_ending_with(";", "kept only semicolon-ending lines")
end

function App:remove_section_body_lines_ending_with(punctuation, label)
  local changed = self:notebook():remove_current_section_body_line_ending_band(punctuation)
  self.status = changed and ("section body " .. label) or
    "section body unchanged"
end

function App:remove_section_body_period_lines()
  self:remove_section_body_lines_ending_with(".", "period-ending lines removed")
end
function App:remove_section_body_question_lines()
  self:remove_section_body_lines_ending_with("?", "question-ending lines removed")
end
function App:remove_section_body_exclamation_lines()
  self:remove_section_body_lines_ending_with("!", "exclamation-ending lines removed")
end
function App:remove_section_body_colon_lines()
  self:remove_section_body_lines_ending_with(":", "colon-ending lines removed")
end
function App:remove_section_body_semicolon_lines()
  self:remove_section_body_lines_ending_with(";", "semicolon-ending lines removed")
end

function App:insert_section_body_line_ending_percentage(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_line_ending_percentages(body)[key]
  self:insert_snippet(string.format("%.1f%%", value), label)
end

function App:insert_section_body_period_line_percentage()
  self:insert_section_body_line_ending_percentage("period",
    "section body period-ending line percentage")
end
function App:insert_section_body_question_line_percentage()
  self:insert_section_body_line_ending_percentage("question",
    "section body question-ending line percentage")
end
function App:insert_section_body_exclamation_line_percentage()
  self:insert_section_body_line_ending_percentage("exclamation",
    "section body exclamation-ending line percentage")
end
function App:insert_section_body_colon_line_percentage()
  self:insert_section_body_line_ending_percentage("colon",
    "section body colon-ending line percentage")
end
function App:insert_section_body_semicolon_line_percentage()
  self:insert_section_body_line_ending_percentage("semicolon",
    "section body semicolon-ending line percentage")
end

function App:insert_section_body_line_ending_count(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_line_ending_counts(body)[key]
  self:insert_snippet(tostring(value), label)
end

function App:insert_section_body_period_line_count()
  self:insert_section_body_line_ending_count("period",
    "section body period-ending line count")
end
function App:insert_section_body_question_line_count()
  self:insert_section_body_line_ending_count("question",
    "section body question-ending line count")
end
function App:insert_section_body_exclamation_line_count()
  self:insert_section_body_line_ending_count("exclamation",
    "section body exclamation-ending line count")
end
function App:insert_section_body_colon_line_count()
  self:insert_section_body_line_ending_count("colon",
    "section body colon-ending line count")
end
function App:insert_section_body_semicolon_line_count()
  self:insert_section_body_line_ending_count("semicolon",
    "section body semicolon-ending line count")
end

function App:insert_section_body_lines_ending_with(punctuation, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_lines_ending_with(body, punctuation)
  self:insert_snippet(value, label)
end

function App:insert_section_body_period_lines()
  self:insert_section_body_lines_ending_with(".", "section body period-ending lines")
end
function App:insert_section_body_question_lines()
  self:insert_section_body_lines_ending_with("?", "section body question-ending lines")
end
function App:insert_section_body_exclamation_lines()
  self:insert_section_body_lines_ending_with("!", "section body exclamation-ending lines")
end
function App:insert_section_body_colon_lines()
  self:insert_section_body_lines_ending_with(":", "section body colon-ending lines")
end
function App:insert_section_body_semicolon_lines()
  self:insert_section_body_lines_ending_with(";", "section body semicolon-ending lines")
end

function App:copy_section_body_lines_ending_with(punctuation, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return false
  end
  local value = require("notebook.format").section_lines_ending_with(body, punctuation)
  local ok = copy_text(value)
  self.status = ok and ("copied section body " .. label) or
    "clipboard is unavailable"
  return ok
end

function App:copy_section_body_period_lines()
  return self:copy_section_body_lines_ending_with(".", "period-ending lines")
end
function App:copy_section_body_question_lines()
  return self:copy_section_body_lines_ending_with("?", "question-ending lines")
end
function App:copy_section_body_exclamation_lines()
  return self:copy_section_body_lines_ending_with("!", "exclamation-ending lines")
end
function App:copy_section_body_colon_lines()
  return self:copy_section_body_lines_ending_with(":", "colon-ending lines")
end
function App:copy_section_body_semicolon_lines()
  return self:copy_section_body_lines_ending_with(";", "semicolon-ending lines")
end

function App:insert_section_body_words_by_frequency(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_words_in_frequency_band(body, key)
  self:insert_snippet(value, label)
end

function App:insert_section_body_two_occurrence_words()
  self:insert_section_body_words_by_frequency("two",
    "section body words occurring twice")
end
function App:insert_section_body_three_to_five_occurrence_words()
  self:insert_section_body_words_by_frequency("three_five",
    "section body words occurring 3-5 times")
end
function App:insert_section_body_six_to_ten_occurrence_words()
  self:insert_section_body_words_by_frequency("six_ten",
    "section body words occurring 6-10 times")
end
function App:insert_section_body_eleven_to_twenty_occurrence_words()
  self:insert_section_body_words_by_frequency("eleven_twenty",
    "section body words occurring 11-20 times")
end
function App:insert_section_body_twenty_one_plus_occurrence_words()
  self:insert_section_body_words_by_frequency("twenty_one_plus",
    "section body words occurring 21+ times")
end

function App:copy_section_body_words_by_frequency(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return false
  end
  local value = require("notebook.format").section_words_in_frequency_band(body, key)
  local ok = copy_text(value)
  self.status = ok and ("copied section body " .. label) or
    "clipboard is unavailable"
  return ok
end

function App:copy_section_body_two_occurrence_words()
  return self:copy_section_body_words_by_frequency("two",
    "words occurring twice")
end
function App:copy_section_body_three_to_five_occurrence_words()
  return self:copy_section_body_words_by_frequency("three_five",
    "words occurring 3-5 times")
end
function App:copy_section_body_six_to_ten_occurrence_words()
  return self:copy_section_body_words_by_frequency("six_ten",
    "words occurring 6-10 times")
end
function App:copy_section_body_eleven_to_twenty_occurrence_words()
  return self:copy_section_body_words_by_frequency("eleven_twenty",
    "words occurring 11-20 times")
end
function App:copy_section_body_twenty_one_plus_occurrence_words()
  return self:copy_section_body_words_by_frequency("twenty_one_plus",
    "words occurring 21+ times")
end

function App:insert_section_body_word_frequency_percentage(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_word_frequency_band_percentages(body)[key]
  self:insert_snippet(string.format("%.1f%%", value), label)
end

function App:insert_section_body_two_occurrence_word_percentage()
  self:insert_section_body_word_frequency_percentage("two",
    "section body words occurring twice percentage")
end
function App:insert_section_body_three_to_five_occurrence_word_percentage()
  self:insert_section_body_word_frequency_percentage("three_five",
    "section body words occurring 3-5 times percentage")
end
function App:insert_section_body_six_to_ten_occurrence_word_percentage()
  self:insert_section_body_word_frequency_percentage("six_ten",
    "section body words occurring 6-10 times percentage")
end
function App:insert_section_body_eleven_to_twenty_occurrence_word_percentage()
  self:insert_section_body_word_frequency_percentage("eleven_twenty",
    "section body words occurring 11-20 times percentage")
end
function App:insert_section_body_twenty_one_plus_occurrence_word_percentage()
  self:insert_section_body_word_frequency_percentage("twenty_one_plus",
    "section body words occurring 21+ times percentage")
end

function App:insert_section_body_word_frequency_count(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_word_frequency_band_counts(body)[key]
  self:insert_snippet(tostring(value), label)
end

function App:insert_section_body_two_occurrence_word_count()
  self:insert_section_body_word_frequency_count("two",
    "section body words occurring twice count")
end
function App:insert_section_body_three_to_five_occurrence_word_count()
  self:insert_section_body_word_frequency_count("three_five",
    "section body words occurring 3-5 times count")
end
function App:insert_section_body_six_to_ten_occurrence_word_count()
  self:insert_section_body_word_frequency_count("six_ten",
    "section body words occurring 6-10 times count")
end
function App:insert_section_body_eleven_to_twenty_occurrence_word_count()
  self:insert_section_body_word_frequency_count("eleven_twenty",
    "section body words occurring 11-20 times count")
end
function App:insert_section_body_twenty_one_plus_occurrence_word_count()
  self:insert_section_body_word_frequency_count("twenty_one_plus",
    "section body words occurring 21+ times count")
end

function App:insert_section_body_line_word_percentage(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_line_word_count_percentages(body)[key]
  self:insert_snippet(string.format("%.1f%%", value), label)
end

function App:insert_section_body_1_3_word_line_percentage()
  self:insert_section_body_line_word_percentage("tiny",
    "section body 1-3 word line percentage")
end
function App:insert_section_body_4_6_word_line_percentage()
  self:insert_section_body_line_word_percentage("short",
    "section body 4-6 word line percentage")
end
function App:insert_section_body_7_10_word_line_percentage()
  self:insert_section_body_line_word_percentage("medium",
    "section body 7-10 word line percentage")
end
function App:insert_section_body_11_15_word_line_percentage()
  self:insert_section_body_line_word_percentage("long",
    "section body 11-15 word line percentage")
end
function App:insert_section_body_16_plus_word_line_percentage()
  self:insert_section_body_line_word_percentage("huge",
    "section body 16+ word line percentage")
end

function App:insert_section_body_line_word_count(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_line_word_count_counts(body)[key]
  self:insert_snippet(tostring(value), label)
end

function App:insert_section_body_1_3_word_line_count()
  self:insert_section_body_line_word_count("tiny",
    "section body 1-3 word line count")
end
function App:insert_section_body_4_6_word_line_count()
  self:insert_section_body_line_word_count("short",
    "section body 4-6 word line count")
end
function App:insert_section_body_7_10_word_line_count()
  self:insert_section_body_line_word_count("medium",
    "section body 7-10 word line count")
end
function App:insert_section_body_11_15_word_line_count()
  self:insert_section_body_line_word_count("long",
    "section body 11-15 word line count")
end
function App:insert_section_body_16_plus_word_line_count()
  self:insert_section_body_line_word_count("huge",
    "section body 16+ word line count")
end

function App:insert_section_body_lines_by_word_count(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_lines_in_word_count_band(body, key)
  self:insert_snippet(value, label)
end

function App:insert_section_body_lines_1_3_words()
  self:insert_section_body_lines_by_word_count("tiny", "section body 1-3 word lines")
end
function App:insert_section_body_lines_4_6_words()
  self:insert_section_body_lines_by_word_count("short", "section body 4-6 word lines")
end
function App:insert_section_body_lines_7_10_words()
  self:insert_section_body_lines_by_word_count("medium", "section body 7-10 word lines")
end
function App:insert_section_body_lines_11_15_words()
  self:insert_section_body_lines_by_word_count("long", "section body 11-15 word lines")
end
function App:insert_section_body_lines_16_plus_words()
  self:insert_section_body_lines_by_word_count("huge", "section body 16+ word lines")
end

function App:copy_section_body_lines_by_word_count(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return false
  end
  local value = require("notebook.format").section_lines_in_word_count_band(body, key)
  local ok = copy_text(value)
  self.status = ok and ("copied section body " .. label) or
    "clipboard is unavailable"
  return ok
end

function App:copy_section_body_lines_1_3_words()
  return self:copy_section_body_lines_by_word_count("tiny", "1-3 word lines")
end
function App:copy_section_body_lines_4_6_words()
  return self:copy_section_body_lines_by_word_count("short", "4-6 word lines")
end
function App:copy_section_body_lines_7_10_words()
  return self:copy_section_body_lines_by_word_count("medium", "7-10 word lines")
end
function App:copy_section_body_lines_11_15_words()
  return self:copy_section_body_lines_by_word_count("long", "11-15 word lines")
end
function App:copy_section_body_lines_16_plus_words()
  return self:copy_section_body_lines_by_word_count("huge", "16+ word lines")
end

function App:remove_section_body_lines_by_length(key, label)
  local changed = self:notebook():remove_current_section_body_length_bucket(key)
  self.status = changed and ("section body " .. label) or
    "section body unchanged"
end

function App:remove_section_body_short_lines()
  self:remove_section_body_lines_by_length("short",
    "lines up to 20 characters removed")
end
function App:remove_section_body_medium_lines()
  self:remove_section_body_lines_by_length("medium",
    "lines with 21-40 characters removed")
end
function App:remove_section_body_long_lines()
  self:remove_section_body_lines_by_length("long",
    "lines with 41-80 characters removed")
end
function App:remove_section_body_very_long_lines()
  self:remove_section_body_lines_by_length("very_long",
    "lines with 81-120 characters removed")
end
function App:remove_section_body_huge_lines()
  self:remove_section_body_lines_by_length("huge",
    "lines over 120 characters removed")
end

function App:insert_section_body_lines_by_length(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_lines_in_length_bucket(body, key)
  self:insert_snippet(value, label)
end

function App:insert_section_body_short_lines()
  self:insert_section_body_lines_by_length("short",
    "section body lines up to 20 characters")
end
function App:insert_section_body_medium_lines()
  self:insert_section_body_lines_by_length("medium",
    "section body lines with 21-40 characters")
end
function App:insert_section_body_long_lines()
  self:insert_section_body_lines_by_length("long",
    "section body lines with 41-80 characters")
end
function App:insert_section_body_very_long_lines()
  self:insert_section_body_lines_by_length("very_long",
    "section body lines with 81-120 characters")
end
function App:insert_section_body_huge_lines()
  self:insert_section_body_lines_by_length("huge",
    "section body lines over 120 characters")
end

function App:copy_section_body_lines_by_length(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return false
  end
  local value = require("notebook.format").section_lines_in_length_bucket(body, key)
  local ok = copy_text(value)
  self.status = ok and ("copied section body " .. label) or
    "clipboard is unavailable"
  return ok
end

function App:copy_section_body_short_lines()
  return self:copy_section_body_lines_by_length("short",
    "lines up to 20 characters")
end
function App:copy_section_body_medium_lines()
  return self:copy_section_body_lines_by_length("medium",
    "lines with 21-40 characters")
end
function App:copy_section_body_long_lines()
  return self:copy_section_body_lines_by_length("long",
    "lines with 41-80 characters")
end
function App:copy_section_body_very_long_lines()
  return self:copy_section_body_lines_by_length("very_long",
    "lines with 81-120 characters")
end
function App:copy_section_body_huge_lines()
  return self:copy_section_body_lines_by_length("huge",
    "lines over 120 characters")
end

function App:insert_section_body_line_length_count(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_line_length_counts(body)[key]
  self:insert_snippet(tostring(value), label)
end

function App:insert_section_body_short_line_count()
  self:insert_section_body_line_length_count("short",
    "section body up to 20 character line count")
end
function App:insert_section_body_medium_line_count()
  self:insert_section_body_line_length_count("medium",
    "section body 21-40 character line count")
end
function App:insert_section_body_long_line_count()
  self:insert_section_body_line_length_count("long",
    "section body 41-80 character line count")
end
function App:insert_section_body_very_long_line_count()
  self:insert_section_body_line_length_count("very_long",
    "section body 81-120 character line count")
end
function App:insert_section_body_huge_line_count()
  self:insert_section_body_line_length_count("huge",
    "section body over 120 character line count")
end

function App:insert_section_body_line_length_percentage(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_line_length_percentages(body)[key]
  self:insert_snippet(string.format("%.1f%%", value), label)
end

function App:insert_section_body_short_line_length_percentage()
  self:insert_section_body_line_length_percentage("short",
    "section body short line percentage")
end
function App:insert_section_body_medium_line_length_percentage()
  self:insert_section_body_line_length_percentage("medium",
    "section body medium line percentage")
end
function App:insert_section_body_long_line_length_percentage()
  self:insert_section_body_line_length_percentage("long",
    "section body long line percentage")
end
function App:insert_section_body_very_long_line_percentage()
  self:insert_section_body_line_length_percentage("very_long",
    "section body very long line percentage")
end
function App:insert_section_body_huge_line_percentage()
  self:insert_section_body_line_length_percentage("huge",
    "section body huge line percentage")
end

function App:insert_section_body_markup_percentage(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_markup_line_percentages(body)[key]
  self:insert_snippet(string.format("%.1f%%", value), label)
end

function App:insert_section_body_heading_line_percentage()
  self:insert_section_body_markup_percentage("heading",
    "section body heading line percentage")
end
function App:insert_section_body_list_line_percentage()
  self:insert_section_body_markup_percentage("list",
    "section body list line percentage")
end
function App:insert_section_body_quote_line_percentage()
  self:insert_section_body_markup_percentage("quote",
    "section body quote line percentage")
end
function App:insert_section_body_fence_line_percentage()
  self:insert_section_body_markup_percentage("fence",
    "section body code fence line percentage")
end
function App:insert_section_body_table_line_percentage()
  self:insert_section_body_markup_percentage("table",
    "section body table line percentage")
end

function App:insert_section_body_word_percentage(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_word_percentages(body)[key]
  self:insert_snippet(string.format("%.1f%%", value), label)
end

function App:insert_section_body_hapax_percentage()
  self:insert_section_body_word_percentage("hapax",
    "section body hapax word percentage")
end
function App:insert_section_body_long_word_percentage()
  self:insert_section_body_word_percentage("long",
    "section body long word percentage")
end
function App:insert_section_body_short_word_percentage()
  self:insert_section_body_word_percentage("short",
    "section body short word percentage")
end
function App:insert_section_body_capitalized_percentage()
  self:insert_section_body_word_percentage("capitalized",
    "section body capitalized word percentage")
end
function App:insert_section_body_numeric_word_percentage()
  self:insert_section_body_word_percentage("numeric",
    "section body numeric word percentage")
end

function App:insert_section_body_text_case(mode, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_text_case(body, mode)
  self:insert_snippet(value, label)
end

function App:insert_section_body_uppercase()
  self:insert_section_body_text_case("upper",
    "section body in uppercase")
end
function App:insert_section_body_lowercase()
  self:insert_section_body_text_case("lower",
    "section body in lowercase")
end
function App:insert_section_body_titlecase()
  self:insert_section_body_text_case("title",
    "section body in title case")
end
function App:insert_section_body_sentencecase()
  self:insert_section_body_text_case("sentence",
    "section body in sentence case")
end
function App:insert_section_body_togglecase()
  self:insert_section_body_text_case("toggle",
    "section body in toggle case")
end

function App:copy_section_body_text_case(mode, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return false
  end
  local value = require("notebook.format").section_text_case(body, mode)
  local ok = copy_text(value)
  self.status = ok and ("copied section body " .. label) or
    "clipboard is unavailable"
  return ok
end

function App:copy_section_body_uppercase()
  return self:copy_section_body_text_case("upper", "in uppercase")
end
function App:copy_section_body_lowercase()
  return self:copy_section_body_text_case("lower", "in lowercase")
end
function App:copy_section_body_titlecase()
  return self:copy_section_body_text_case("title", "in title case")
end
function App:copy_section_body_sentencecase()
  return self:copy_section_body_text_case("sentence", "in sentence case")
end
function App:copy_section_body_togglecase()
  return self:copy_section_body_text_case("toggle", "in toggle case")
end

function App:insert_section_body_words_slice(mode, count, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local format = require("notebook.format")
  local value
  if mode == "head" then
    value = format.section_head_words(body, count)
  else
    value = format.section_tail_words(body, count)
  end
  self:insert_snippet(value, label)
end

function App:insert_section_body_first_10_words()
  self:insert_section_body_words_slice("head", 10, "section body first 10 words")
end
function App:insert_section_body_first_25_words()
  self:insert_section_body_words_slice("head", 25, "section body first 25 words")
end
function App:insert_section_body_first_50_words()
  self:insert_section_body_words_slice("head", 50, "section body first 50 words")
end
function App:insert_section_body_last_10_words()
  self:insert_section_body_words_slice("tail", 10, "section body last 10 words")
end
function App:insert_section_body_last_25_words()
  self:insert_section_body_words_slice("tail", 25, "section body last 25 words")
end

function App:copy_section_body_words_slice(mode, count, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return false
  end
  local format = require("notebook.format")
  local value
  if mode == "head" then
    value = format.section_head_words(body, count)
  else
    value = format.section_tail_words(body, count)
  end
  local ok = copy_text(value)
  self.status = ok and ("copied section body " .. label) or
    "clipboard is unavailable"
  return ok
end

function App:copy_section_body_first_10_words()
  return self:copy_section_body_words_slice("head", 10, "first 10 words")
end
function App:copy_section_body_first_25_words()
  return self:copy_section_body_words_slice("head", 25, "first 25 words")
end
function App:copy_section_body_first_50_words()
  return self:copy_section_body_words_slice("head", 50, "first 50 words")
end
function App:copy_section_body_last_10_words()
  return self:copy_section_body_words_slice("tail", 10, "last 10 words")
end
function App:copy_section_body_last_25_words()
  return self:copy_section_body_words_slice("tail", 25, "last 25 words")
end

function App:insert_section_body_sentences_slice(mode, count, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local format = require("notebook.format")
  local value
  if mode == "head" then
    value = format.section_head_sentences(body, count)
  else
    value = format.section_tail_sentences(body, count)
  end
  self:insert_snippet(value, label)
end

function App:insert_section_body_first_3_sentences()
  self:insert_section_body_sentences_slice("head", 3,
    "section body first 3 sentences")
end
function App:insert_section_body_first_5_sentences()
  self:insert_section_body_sentences_slice("head", 5,
    "section body first 5 sentences")
end
function App:insert_section_body_first_10_sentences()
  self:insert_section_body_sentences_slice("head", 10,
    "section body first 10 sentences")
end
function App:insert_section_body_last_5_sentences()
  self:insert_section_body_sentences_slice("tail", 5,
    "section body last 5 sentences")
end
function App:insert_section_body_last_10_sentences()
  self:insert_section_body_sentences_slice("tail", 10,
    "section body last 10 sentences")
end

function App:copy_section_body_sentences_slice(mode, count, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return false
  end
  local format = require("notebook.format")
  local value
  if mode == "head" then
    value = format.section_head_sentences(body, count)
  else
    value = format.section_tail_sentences(body, count)
  end
  local ok = copy_text(value)
  self.status = ok and ("copied section body " .. label) or
    "clipboard is unavailable"
  return ok
end

function App:copy_section_body_first_3_sentences()
  return self:copy_section_body_sentences_slice("head", 3,
    "first 3 sentences")
end
function App:copy_section_body_first_5_sentences()
  return self:copy_section_body_sentences_slice("head", 5,
    "first 5 sentences")
end
function App:copy_section_body_first_10_sentences()
  return self:copy_section_body_sentences_slice("head", 10,
    "first 10 sentences")
end
function App:copy_section_body_last_5_sentences()
  return self:copy_section_body_sentences_slice("tail", 5,
    "last 5 sentences")
end
function App:copy_section_body_last_10_sentences()
  return self:copy_section_body_sentences_slice("tail", 10,
    "last 10 sentences")
end

function App:insert_section_body_paragraphs_slice(mode, count, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local format = require("notebook.format")
  local value
  if mode == "head" then
    value = format.section_head_paragraphs(body, count)
  else
    value = format.section_tail_paragraphs(body, count)
  end
  self:insert_snippet(value, label)
end

function App:insert_section_body_first_paragraph_block()
  self:insert_section_body_paragraphs_slice("head", 1,
    "section body first paragraph")
end
function App:insert_section_body_first_3_paragraphs()
  self:insert_section_body_paragraphs_slice("head", 3,
    "section body first 3 paragraphs")
end
function App:insert_section_body_first_5_paragraphs()
  self:insert_section_body_paragraphs_slice("head", 5,
    "section body first 5 paragraphs")
end
function App:insert_section_body_last_3_paragraphs()
  self:insert_section_body_paragraphs_slice("tail", 3,
    "section body last 3 paragraphs")
end
function App:insert_section_body_last_5_paragraphs()
  self:insert_section_body_paragraphs_slice("tail", 5,
    "section body last 5 paragraphs")
end

function App:copy_section_body_paragraphs_slice(mode, count, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return false
  end
  local format = require("notebook.format")
  local value
  if mode == "head" then
    value = format.section_head_paragraphs(body, count)
  else
    value = format.section_tail_paragraphs(body, count)
  end
  local ok = copy_text(value)
  self.status = ok and ("copied section body " .. label) or
    "clipboard is unavailable"
  return ok
end

function App:copy_section_body_first_paragraph_block()
  return self:copy_section_body_paragraphs_slice("head", 1,
    "first paragraph")
end
function App:copy_section_body_first_3_paragraphs()
  return self:copy_section_body_paragraphs_slice("head", 3,
    "first 3 paragraphs")
end
function App:copy_section_body_first_5_paragraphs()
  return self:copy_section_body_paragraphs_slice("head", 5,
    "first 5 paragraphs")
end
function App:copy_section_body_last_3_paragraphs()
  return self:copy_section_body_paragraphs_slice("tail", 3,
    "last 3 paragraphs")
end
function App:copy_section_body_last_5_paragraphs()
  return self:copy_section_body_paragraphs_slice("tail", 5,
    "last 5 paragraphs")
end

function App:insert_section_body_lines_slice(mode, count, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local format = require("notebook.format")
  local value
  if mode == "head" then
    value = format.section_head_lines(body, count)
  else
    value = format.section_tail_lines(body, count)
  end
  self:insert_snippet(value, label)
end

function App:insert_section_body_first_3_lines()
  self:insert_section_body_lines_slice("head", 3, "section body first 3 lines")
end
function App:insert_section_body_first_5_lines()
  self:insert_section_body_lines_slice("head", 5, "section body first 5 lines")
end
function App:insert_section_body_first_10_lines()
  self:insert_section_body_lines_slice("head", 10, "section body first 10 lines")
end
function App:insert_section_body_last_5_lines()
  self:insert_section_body_lines_slice("tail", 5, "section body last 5 lines")
end
function App:insert_section_body_last_10_lines()
  self:insert_section_body_lines_slice("tail", 10, "section body last 10 lines")
end

function App:copy_section_body_lines_slice(mode, count, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return false
  end
  local format = require("notebook.format")
  local value
  if mode == "head" then
    value = format.section_head_lines(body, count)
  else
    value = format.section_tail_lines(body, count)
  end
  local ok = copy_text(value)
  self.status = ok and ("copied section body " .. label) or
    "clipboard is unavailable"
  return ok
end

function App:copy_section_body_first_3_lines()
  return self:copy_section_body_lines_slice("head", 3, "first 3 lines")
end
function App:copy_section_body_first_5_lines()
  return self:copy_section_body_lines_slice("head", 5, "first 5 lines")
end
function App:copy_section_body_first_10_lines()
  return self:copy_section_body_lines_slice("head", 10, "first 10 lines")
end
function App:copy_section_body_last_5_lines()
  return self:copy_section_body_lines_slice("tail", 5, "last 5 lines")
end
function App:copy_section_body_last_10_lines()
  return self:copy_section_body_lines_slice("tail", 10, "last 10 lines")
end

function App:strip_section_body_numbering(mode, label)
  local changed = self:notebook():strip_current_section_body_numbering(mode)
  self.status = changed and ("section body " .. label) or
    "section body unchanged"
end

function App:strip_section_body_colon_numbers()
  self:strip_section_body_numbering("colon", "colon numbers stripped")
end
function App:strip_section_body_dot_numbers()
  self:strip_section_body_numbering("dot", "dot numbers stripped")
end
function App:strip_section_body_paren_numbers()
  self:strip_section_body_numbering("paren", "parenthesized numbers stripped")
end
function App:strip_section_body_pipe_numbers()
  self:strip_section_body_numbering("pipe", "pipe numbers stripped")
end
function App:strip_section_body_any_numbers()
  self:strip_section_body_numbering("any", "number prefixes stripped")
end

function App:number_section_body(mode, label)
  local changed = self:notebook():number_current_section_body(mode)
  self.status = changed and ("section body " .. label) or
    "section body unchanged"
end

function App:number_section_body_lines()
  self:number_section_body("left", "numbered")
end
function App:number_section_body_zero_padded_lines()
  self:number_section_body("zero", "numbered with zero padding")
end
function App:number_section_body_right_aligned_lines()
  self:number_section_body("right", "numbered and right aligned")
end
function App:number_section_body_nonblank()
  self:number_section_body("nonblank",
    "nonblank lines numbered in place")
end
function App:renumber_section_body_nonblank()
  self:number_section_body("renumber",
    "nonblank lines renumbered")
end

function App:copy_section_body_numbered(mode, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return false
  end
  local value = require("notebook.format").section_numbered_body(body, mode)
  local ok = copy_text(value)
  self.status = ok and ("copied section body " .. label) or
    "clipboard is unavailable"
  return ok
end

function App:copy_section_body_with_line_numbers()
  return self:copy_section_body_numbered("left", "with line numbers")
end
function App:copy_section_body_with_zero_padded_lines()
  return self:copy_section_body_numbered("zero",
    "with zero-padded line numbers")
end
function App:copy_section_body_with_right_aligned_lines()
  return self:copy_section_body_numbered("right",
    "with right-aligned line numbers")
end
function App:copy_section_body_with_nonblank_line_numbers()
  return self:copy_section_body_numbered("nonblank",
    "with nonblank line numbers")
end
function App:copy_section_body_renumbered_nonblank()
  return self:copy_section_body_numbered("renumber",
    "renumbered nonblank lines")
end

function App:insert_section_body_summary_yaml(kind, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_summary_yaml(body, kind)
  self:insert_snippet(value, label)
end

function App:insert_section_body_overview_yaml()
  self:insert_section_body_summary_yaml("overview",
    "section body overview summary YAML")
end
function App:insert_section_body_line_yaml()
  self:insert_section_body_summary_yaml("line",
    "section body line summary YAML")
end
function App:insert_section_body_vocabulary_yaml()
  self:insert_section_body_summary_yaml("vocabulary",
    "section body vocabulary summary YAML")
end
function App:insert_section_body_sentence_yaml()
  self:insert_section_body_summary_yaml("sentence",
    "section body sentence summary YAML")
end
function App:insert_section_body_paragraph_yaml()
  self:insert_section_body_summary_yaml("paragraph",
    "section body paragraph summary YAML")
end

function App:copy_section_body_summary_yaml(kind, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return false
  end
  local value = require("notebook.format").section_summary_yaml(body, kind)
  local ok = copy_text(value)
  self.status = ok and ("copied section body " .. label .. " as YAML") or
    "clipboard is unavailable"
  return ok
end

function App:copy_section_body_overview_yaml()
  return self:copy_section_body_summary_yaml("overview", "overview summary")
end
function App:copy_section_body_line_yaml()
  return self:copy_section_body_summary_yaml("line", "line summary")
end
function App:copy_section_body_vocabulary_yaml()
  return self:copy_section_body_summary_yaml("vocabulary", "vocabulary summary")
end
function App:copy_section_body_sentence_yaml()
  return self:copy_section_body_summary_yaml("sentence", "sentence summary")
end
function App:copy_section_body_paragraph_yaml()
  return self:copy_section_body_summary_yaml("paragraph", "paragraph summary")
end

function App:insert_section_body_summary_html(kind, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_summary_html(body, kind)
  self:insert_snippet(value, label)
end

function App:insert_section_body_overview_html()
  self:insert_section_body_summary_html("overview",
    "section body overview summary HTML")
end
function App:insert_section_body_line_html()
  self:insert_section_body_summary_html("line",
    "section body line summary HTML")
end
function App:insert_section_body_vocabulary_html()
  self:insert_section_body_summary_html("vocabulary",
    "section body vocabulary summary HTML")
end
function App:insert_section_body_sentence_html()
  self:insert_section_body_summary_html("sentence",
    "section body sentence summary HTML")
end
function App:insert_section_body_paragraph_html()
  self:insert_section_body_summary_html("paragraph",
    "section body paragraph summary HTML")
end

function App:copy_section_body_summary_html(kind, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return false
  end
  local value = require("notebook.format").section_summary_html(body, kind)
  local ok = copy_text(value)
  self.status = ok and ("copied section body " .. label .. " as HTML") or
    "clipboard is unavailable"
  return ok
end

function App:copy_section_body_overview_html()
  return self:copy_section_body_summary_html("overview", "overview summary")
end
function App:copy_section_body_line_html()
  return self:copy_section_body_summary_html("line", "line summary")
end
function App:copy_section_body_vocabulary_html()
  return self:copy_section_body_summary_html("vocabulary", "vocabulary summary")
end
function App:copy_section_body_sentence_html()
  return self:copy_section_body_summary_html("sentence", "sentence summary")
end
function App:copy_section_body_paragraph_html()
  return self:copy_section_body_summary_html("paragraph", "paragraph summary")
end

function App:insert_section_body_summary_tsv(kind, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_summary_tsv(body, kind)
  self:insert_snippet(value, label)
end

function App:insert_section_body_overview_tsv()
  self:insert_section_body_summary_tsv("overview",
    "section body overview summary TSV")
end
function App:insert_section_body_line_tsv()
  self:insert_section_body_summary_tsv("line",
    "section body line summary TSV")
end
function App:insert_section_body_vocabulary_tsv()
  self:insert_section_body_summary_tsv("vocabulary",
    "section body vocabulary summary TSV")
end
function App:insert_section_body_sentence_tsv()
  self:insert_section_body_summary_tsv("sentence",
    "section body sentence summary TSV")
end
function App:insert_section_body_paragraph_tsv()
  self:insert_section_body_summary_tsv("paragraph",
    "section body paragraph summary TSV")
end

function App:copy_section_body_summary_tsv(kind, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return false
  end
  local value = require("notebook.format").section_summary_tsv(body, kind)
  local ok = copy_text(value)
  self.status = ok and ("copied section body " .. label .. " as TSV") or
    "clipboard is unavailable"
  return ok
end

function App:copy_section_body_overview_tsv()
  return self:copy_section_body_summary_tsv("overview", "overview summary")
end
function App:copy_section_body_line_tsv()
  return self:copy_section_body_summary_tsv("line", "line summary")
end
function App:copy_section_body_vocabulary_tsv()
  return self:copy_section_body_summary_tsv("vocabulary", "vocabulary summary")
end
function App:copy_section_body_sentence_tsv()
  return self:copy_section_body_summary_tsv("sentence", "sentence summary")
end
function App:copy_section_body_paragraph_tsv()
  return self:copy_section_body_summary_tsv("paragraph", "paragraph summary")
end

function App:insert_section_body_summary_csv(kind, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_summary_csv(body, kind)
  self:insert_snippet(value, label)
end

function App:insert_section_body_overview_csv()
  self:insert_section_body_summary_csv("overview",
    "section body overview summary CSV")
end
function App:insert_section_body_line_csv()
  self:insert_section_body_summary_csv("line",
    "section body line summary CSV")
end
function App:insert_section_body_vocabulary_csv()
  self:insert_section_body_summary_csv("vocabulary",
    "section body vocabulary summary CSV")
end
function App:insert_section_body_sentence_csv()
  self:insert_section_body_summary_csv("sentence",
    "section body sentence summary CSV")
end
function App:insert_section_body_paragraph_csv()
  self:insert_section_body_summary_csv("paragraph",
    "section body paragraph summary CSV")
end

function App:copy_section_body_summary_csv(kind, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return false
  end
  local value = require("notebook.format").section_summary_csv(body, kind)
  local ok = copy_text(value)
  self.status = ok and ("copied section body " .. label .. " as CSV") or
    "clipboard is unavailable"
  return ok
end

function App:copy_section_body_overview_csv()
  return self:copy_section_body_summary_csv("overview", "overview summary")
end
function App:copy_section_body_line_csv()
  return self:copy_section_body_summary_csv("line", "line summary")
end
function App:copy_section_body_vocabulary_csv()
  return self:copy_section_body_summary_csv("vocabulary", "vocabulary summary")
end
function App:copy_section_body_sentence_csv()
  return self:copy_section_body_summary_csv("sentence", "sentence summary")
end
function App:copy_section_body_paragraph_csv()
  return self:copy_section_body_summary_csv("paragraph", "paragraph summary")
end

function App:insert_section_body_summary_table(kind, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_summary_table(body, kind)
  self:insert_snippet(value, label)
end

function App:insert_section_body_overview_table()
  self:insert_section_body_summary_table("overview",
    "section body overview summary table")
end
function App:insert_section_body_line_table()
  self:insert_section_body_summary_table("line",
    "section body line summary table")
end
function App:insert_section_body_vocabulary_table()
  self:insert_section_body_summary_table("vocabulary",
    "section body vocabulary summary table")
end
function App:insert_section_body_sentence_table()
  self:insert_section_body_summary_table("sentence",
    "section body sentence summary table")
end
function App:insert_section_body_paragraph_table()
  self:insert_section_body_summary_table("paragraph",
    "section body paragraph summary table")
end

function App:copy_section_body_summary_table(kind, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return false
  end
  local value = require("notebook.format").section_summary_table(body, kind)
  local ok = copy_text(value)
  self.status = ok and ("copied section body " .. label .. " as table") or
    "clipboard is unavailable"
  return ok
end

function App:copy_section_body_overview_table()
  return self:copy_section_body_summary_table("overview", "overview summary")
end
function App:copy_section_body_line_table()
  return self:copy_section_body_summary_table("line", "line summary")
end
function App:copy_section_body_vocabulary_table()
  return self:copy_section_body_summary_table("vocabulary", "vocabulary summary")
end
function App:copy_section_body_sentence_table()
  return self:copy_section_body_summary_table("sentence", "sentence summary")
end
function App:copy_section_body_paragraph_table()
  return self:copy_section_body_summary_table("paragraph",
    "paragraph summary")
end

function App:insert_section_body_summary_json(kind, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_summary_json(body, kind)
  self:insert_snippet(value, label)
end

function App:insert_section_body_overview_json()
  self:insert_section_body_summary_json("overview",
    "section body overview summary JSON")
end
function App:insert_section_body_line_json()
  self:insert_section_body_summary_json("line",
    "section body line summary JSON")
end
function App:insert_section_body_vocabulary_json()
  self:insert_section_body_summary_json("vocabulary",
    "section body vocabulary summary JSON")
end
function App:insert_section_body_sentence_json()
  self:insert_section_body_summary_json("sentence",
    "section body sentence summary JSON")
end
function App:insert_section_body_paragraph_json()
  self:insert_section_body_summary_json("paragraph",
    "section body paragraph summary JSON")
end

function App:copy_section_body_summary_json(kind, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return false
  end
  local value = require("notebook.format").section_summary_json(body, kind)
  local ok = copy_text(value)
  self.status = ok and ("copied section body " .. label .. " as JSON") or
    "clipboard is unavailable"
  return ok
end

function App:copy_section_body_overview_json()
  return self:copy_section_body_summary_json("overview", "overview summary")
end
function App:copy_section_body_line_json()
  return self:copy_section_body_summary_json("line", "line summary")
end
function App:copy_section_body_vocabulary_summary_json()
  return self:copy_section_body_summary_json("vocabulary",
    "vocabulary summary")
end
function App:copy_section_body_sentence_json()
  return self:copy_section_body_summary_json("sentence", "sentence summary")
end
function App:copy_section_body_paragraph_json()
  return self:copy_section_body_summary_json("paragraph",
    "paragraph summary")
end

function App:insert_section_body_summary(formatter, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local summary = require("notebook.format")[formatter](body)
  self:insert_snippet(summary, label)
end

function App:insert_section_body_overview_summary()
  self:insert_section_body_summary("section_overview_summary",
    "section body overview summary")
end
function App:insert_section_body_line_summary()
  self:insert_section_body_summary("section_line_summary",
    "section body line summary")
end
function App:insert_section_body_vocabulary_summary()
  self:insert_section_body_summary("section_vocabulary_summary",
    "section body vocabulary summary")
end
function App:insert_section_body_sentence_summary()
  self:insert_section_body_summary("section_sentence_summary",
    "section body sentence summary")
end
function App:insert_section_body_paragraph_summary()
  self:insert_section_body_summary("section_paragraph_summary",
    "section body paragraph summary")
end

function App:copy_section_body_summary(formatter, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return false
  end
  local summary = require("notebook.format")[formatter](body)
  local ok = copy_text(summary)
  self.status = ok and ("copied section body " .. label) or
    "clipboard is unavailable"
  return ok
end

function App:copy_section_body_overview_summary()
  return self:copy_section_body_summary("section_overview_summary",
    "overview summary")
end
function App:copy_section_body_line_summary()
  return self:copy_section_body_summary("section_line_summary",
    "line summary")
end
function App:copy_section_body_vocabulary_summary()
  return self:copy_section_body_summary("section_vocabulary_summary",
    "vocabulary summary")
end
function App:copy_section_body_sentence_summary()
  return self:copy_section_body_summary("section_sentence_summary",
    "sentence summary")
end
function App:copy_section_body_paragraph_summary()
  return self:copy_section_body_summary("section_paragraph_summary",
    "paragraph summary")
end

function App:copy_section_body_sentence_extreme(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return false
  end
  local sentence = require("notebook.format").section_sentence_extremes(body)[key]
  if sentence == nil then
    self.status = "section body has no sentences"
    return false
  end
  local ok = copy_text(sentence)
  self.status = ok and ("copied section body " .. label) or
    "clipboard is unavailable"
  return ok
end

function App:copy_section_body_first_sentence()
  return self:copy_section_body_sentence_extreme("first", "first sentence")
end
function App:copy_section_body_last_sentence()
  return self:copy_section_body_sentence_extreme("last", "last sentence")
end
function App:copy_section_body_shortest_sentence()
  return self:copy_section_body_sentence_extreme("shortest", "shortest sentence")
end
function App:copy_section_body_longest_sentence()
  return self:copy_section_body_sentence_extreme("longest", "longest sentence")
end
function App:copy_section_body_middle_sentence()
  return self:copy_section_body_sentence_extreme("middle", "middle sentence")
end

function App:copy_section_body_word(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return false
  end
  local word = require("notebook.format").section_word_extremes(body)[key]
  if word == nil then
    self.status = "section body has no words"
    return false
  end
  local ok = copy_text(word)
  self.status = ok and ("copied section body " .. label) or
    "clipboard is unavailable"
  return ok
end

function App:copy_section_body_first_word()
  return self:copy_section_body_word("first", "first word")
end
function App:copy_section_body_last_word()
  return self:copy_section_body_word("last", "last word")
end
function App:copy_section_body_longest_word()
  return self:copy_section_body_word("longest", "longest word")
end
function App:copy_section_body_shortest_word()
  return self:copy_section_body_word("shortest", "shortest word")
end
function App:copy_section_body_common_word()
  return self:copy_section_body_word("common", "most common word")
end

function App:copy_section_body_paragraphs(mode, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return false
  end
  local exported = require("notebook.format").section_paragraph_export(
    body, mode)
  if exported == nil then
    self.status = "unsupported paragraph format"
    return false
  end
  local ok = copy_text(exported)
  self.status = ok and ("copied section body paragraphs " .. label) or
    "clipboard is unavailable"
  return ok
end

function App:copy_section_body_paragraphs_list()
  return self:copy_section_body_paragraphs("list", "as list")
end
function App:copy_section_body_paragraphs_numbered()
  return self:copy_section_body_paragraphs("numbered", "numbered")
end
function App:copy_section_body_paragraphs_unique()
  return self:copy_section_body_paragraphs("unique", "unique")
end
function App:copy_section_body_paragraphs_long()
  return self:copy_section_body_paragraphs("long", "long")
end
function App:copy_section_body_paragraphs_counts()
  return self:copy_section_body_paragraphs("counts", "with word counts")
end

function App:copy_section_body_sentences(mode, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return false
  end
  local exported = require("notebook.format").section_sentence_export(body, mode)
  if exported == nil then
    self.status = "unsupported sentence format"
    return false
  end
  local ok = copy_text(exported)
  self.status = ok and ("copied section body sentences " .. label) or
    "clipboard is unavailable"
  return ok
end

function App:copy_section_body_sentences_list()
  return self:copy_section_body_sentences("list", "as list")
end
function App:copy_section_body_sentences_numbered()
  return self:copy_section_body_sentences("numbered", "numbered")
end
function App:copy_section_body_sentences_unique()
  return self:copy_section_body_sentences("unique", "unique")
end
function App:copy_section_body_sentences_long()
  return self:copy_section_body_sentences("long", "with long sentences")
end
function App:copy_section_body_sentences_counts()
  return self:copy_section_body_sentences("counts", "with word counts")
end

function App:copy_section_body_format(mode, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return false
  end
  local exported = require("notebook.format").paragraph_export(body, mode)
  if exported == nil then
    self.status = "unsupported body format"
    return false
  end
  local ok = copy_text(exported)
  self.status = ok and ("copied section body as " .. label) or
    "clipboard is unavailable"
  return ok
end

function App:copy_section_body_json()
  return self:copy_section_body_format("json", "JSON string")
end
function App:copy_section_body_code()
  return self:copy_section_body_format("code", "inline code")
end
function App:copy_section_body_numbered()
  return self:copy_section_body_format("numbered", "numbered lines")
end
function App:copy_section_body_html_pre()
  return self:copy_section_body_format("html-pre", "HTML pre")
end
function App:copy_section_body_fence()
  return self:copy_section_body_format("fence", "fenced block")
end

function App:insert_section_body_paragraph_stat(key, label, pattern)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_paragraph_stats(body)[key]
  if pattern ~= nil then value = string.format(pattern, value) end
  self:insert_snippet(tostring(value), label)
end

function App:insert_section_body_longest_paragraph()
  self:insert_section_body_paragraph_stat("longest_paragraph_words",
    "section body longest paragraph length")
end
function App:insert_section_body_shortest_paragraph()
  self:insert_section_body_paragraph_stat("shortest_paragraph_words",
    "section body shortest paragraph length")
end
function App:insert_section_body_average_paragraph()
  self:insert_section_body_paragraph_stat("average_paragraph_words",
    "section body average paragraph length", "%.1f")
end
function App:insert_section_body_longest_paragraph_text()
  self:insert_section_body_paragraph_stat("longest_paragraph_text",
    "section body longest paragraph text")
end
function App:insert_section_body_paragraphs_per_heading()
  self:insert_section_body_paragraph_stat("paragraphs_per_heading",
    "section body paragraphs per heading", "%.1f")
end

function App:insert_section_body_sentence_stat(key, label, pattern)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_sentence_stats(body)[key]
  if pattern ~= nil then value = string.format(pattern, value) end
  self:insert_snippet(tostring(value), label)
end

function App:insert_section_body_longest_sentence()
  self:insert_section_body_sentence_stat("longest_sentence_words",
    "section body longest sentence length")
end
function App:insert_section_body_shortest_sentence()
  self:insert_section_body_sentence_stat("shortest_sentence_words",
    "section body shortest sentence length")
end
function App:insert_section_body_longest_sentence_text()
  self:insert_section_body_sentence_stat("longest_sentence_text",
    "section body longest sentence text")
end
function App:insert_section_body_sentences_per_paragraph()
  self:insert_section_body_sentence_stat("sentences_per_paragraph",
    "section body sentences per paragraph", "%.1f")
end
function App:insert_section_body_long_sentences()
  self:insert_section_body_sentence_stat("long_sentence_count",
    "section body long sentence count")
end

function App:insert_section_body_line_stat(key, label, pattern)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_line_stats(body)[key]
  if pattern ~= nil then value = string.format(pattern, value) end
  self:insert_snippet(tostring(value), label)
end

function App:insert_section_body_shortest_line()
  self:insert_section_body_line_stat("shortest_line_length",
    "section body shortest line length")
end
function App:insert_section_body_average_line()
  self:insert_section_body_line_stat("average_line_length",
    "section body average line length", "%.1f")
end
function App:insert_section_body_blank_lines()
  self:insert_section_body_line_stat("blank_lines",
    "section body blank line count")
end
function App:insert_section_body_nonblank_lines()
  self:insert_section_body_line_stat("nonblank_lines",
    "section body nonblank line count")
end
function App:insert_section_body_longest_line_text()
  self:insert_section_body_line_stat("longest_line_text",
    "section body longest line text")
end

function App:insert_section_body_word_ranking(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_stats(body)[key]
  if value == nil then
    self.status = "section body has no words"
    return
  end
  self:insert_snippet(tostring(value), label)
end

function App:insert_section_body_second_common_word()
  self:insert_section_body_word_ranking("second_common_word",
    "section body second most common word")
end
function App:insert_section_body_least_common_word()
  self:insert_section_body_word_ranking("least_common_word",
    "section body least common word")
end
function App:insert_section_body_hapax_count()
  self:insert_section_body_word_ranking("hapax_count",
    "section body hapax count")
end
function App:insert_section_body_longest_word_length()
  self:insert_section_body_word_ranking("longest_word_length",
    "section body longest word length")
end
function App:insert_section_body_shortest_word_length()
  self:insert_section_body_word_ranking("shortest_word_length",
    "section body shortest word length")
end

function App:copy_section_body_vocabulary(mode, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return false
  end
  local exported = require("notebook.format").section_vocabulary_export(
    body, mode)
  if exported == nil then
    self.status = "unsupported vocabulary format"
    return false
  end
  local ok = copy_text(exported)
  self.status = ok and ("copied section body vocabulary " .. label) or
    "clipboard is unavailable"
  return ok
end

function App:copy_section_body_vocabulary_frequency()
  return self:copy_section_body_vocabulary("frequency", "by frequency")
end
function App:copy_section_body_vocabulary_top()
  return self:copy_section_body_vocabulary("top", "top 10")
end
function App:copy_section_body_vocabulary_alphabetical()
  return self:copy_section_body_vocabulary("alphabetical", "alphabetically")
end
function App:copy_section_body_vocabulary_hapax()
  return self:copy_section_body_vocabulary("hapax", "hapax words")
end
function App:copy_section_body_vocabulary_json()
  return self:copy_section_body_vocabulary("json", "as JSON")
end

function App:insert_section_body_metric(key, label, pattern)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_stats(body)[key]
  if value == nil then
    self.status = "section body has no words"
    return
  end
  if pattern ~= nil then value = string.format(pattern, value) end
  self:insert_snippet(tostring(value), label)
end

function App:insert_section_body_unique_words()
  self:insert_section_body_metric("unique_words",
    "section body unique word count")
end
function App:insert_section_body_longest_line()
  self:insert_section_body_metric("longest_line",
    "section body longest line length")
end
function App:insert_section_body_average_word_length()
  self:insert_section_body_metric("average_word_length",
    "section body average word length", "%.1f")
end
function App:insert_section_body_sentences()
  self:insert_section_body_metric("sentences", "section body sentence count")
end
function App:insert_section_body_reading_time()
  self:insert_section_body_metric("reading_minutes",
    "section body reading time", "%.1f min")
end

function App:insert_section_body_markup_stat(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_markup_stats(body)[key]
  self:insert_snippet(tostring(value), label)
end

function App:insert_section_body_markdown_links()
  self:insert_section_body_markup_stat("markdown_links",
    "section body Markdown link count")
end
function App:insert_section_body_wiki_links()
  self:insert_section_body_markup_stat("wiki_links",
    "section body wiki link count")
end
function App:insert_section_body_tags()
  self:insert_section_body_markup_stat("tags", "section body tag count")
end
function App:insert_section_body_code_fences()
  self:insert_section_body_markup_stat("code_fences",
    "section body code fence count")
end
function App:insert_section_body_table_rows()
  self:insert_section_body_markup_stat("table_rows",
    "section body table row count")
end

function App:insert_section_body_stat(key, label)
  local body = self:notebook():current_section_body()
  if body == nil then
    self.status = "no heading section"
    return
  end
  local value = require("notebook.format").section_stats(body)[key]
  self:insert_snippet(tostring(value), label)
end

function App:insert_section_body_characters()
  self:insert_section_body_stat("characters", "section body character count")
end
function App:insert_section_body_words()
  self:insert_section_body_stat("words", "section body word count")
end
function App:insert_section_body_lines()
  self:insert_section_body_stat("lines", "section body line count")
end
function App:insert_section_body_paragraphs()
  self:insert_section_body_stat("paragraphs", "section body paragraph count")
end
function App:insert_section_body_headings()
  self:insert_section_body_stat("headings", "section body heading count")
end

function App:section_body_callout(kind, label)
  local changed = self:notebook():set_current_section_body_callout(kind)
  self.status = changed and ("section body converted to " .. label .. " callout") or
    "section body unchanged"
end

function App:section_body_note() self:section_body_callout("note", "note") end
function App:section_body_tip() self:section_body_callout("tip", "tip") end
function App:section_body_important()
  self:section_body_callout("important", "important")
end
function App:section_body_warning()
  self:section_body_callout("warning", "warning")
end
function App:section_body_caution()
  self:section_body_callout("caution", "caution")
end

function App:set_section_body_prefix(mode, label)
  local changed = self:notebook():set_current_section_body_prefix(mode)
  self.status = changed and ("section body converted to " .. label) or
    "section body unchanged"
end

function App:section_body_quote()
  self:set_section_body_prefix("quote", "blockquote")
end
function App:section_body_bullets()
  self:set_section_body_prefix("bullet", "bullet list")
end
function App:section_body_ordered()
  self:set_section_body_prefix("ordered", "ordered list")
end
function App:section_body_tasks()
  self:set_section_body_prefix("task", "task list")
end
function App:section_body_plain()
  self:set_section_body_prefix("plain", "plain text")
end

function App:style_section_body(style, label)
  local changed = self:notebook():style_current_section_body(style)
  self.status = changed and ("section body styled as " .. label) or
    "section body unchanged"
end

function App:section_body_bold() self:style_section_body("bold", "bold") end
function App:section_body_italic() self:style_section_body("italic", "italic") end
function App:section_body_code() self:style_section_body("code", "inline code") end
function App:section_body_strike()
  self:style_section_body("strike", "strikethrough")
end
function App:section_body_highlight()
  self:style_section_body("highlight", "highlight")
end

function App:transform_section_body_case(mode, label)
  local changed = self:notebook():transform_current_section_body_case(mode)
  self.status = changed and ("section body " .. label) or
    "section body unchanged"
end

function App:section_body_upper()
  self:transform_section_body_case("upper", "uppercased")
end
function App:section_body_lower()
  self:transform_section_body_case("lower", "lowercased")
end
function App:section_body_title()
  self:transform_section_body_case("title", "title-cased")
end
function App:section_body_sentence()
  self:transform_section_body_case("sentence", "sentence-cased")
end
function App:section_body_toggle()
  self:transform_section_body_case("toggle", "case toggled")
end

function App:arrange_section(mode, label)
  local changed = self:notebook():arrange_section_paragraphs(mode)
  self.status = changed and ("section paragraphs " .. label) or
    "section unchanged"
end

function App:arrange_section_alpha()
  self:arrange_section("alpha", "sorted alphabetically")
end
function App:arrange_section_reverse()
  self:arrange_section("reverse", "reversed")
end
function App:arrange_section_length()
  self:arrange_section("length", "sorted by length")
end
function App:arrange_section_words()
  self:arrange_section("words", "sorted by word count")
end
function App:arrange_section_dedupe()
  self:arrange_section("dedupe", "deduplicated")
end
function App:arrange_section_alpha_desc()
  self:arrange_section("alpha_desc", "sorted reverse alphabetically")
end
function App:arrange_section_length_desc()
  self:arrange_section("length_desc", "sorted by length descending")
end
function App:arrange_section_words_desc()
  self:arrange_section("words_desc", "sorted by word count descending")
end
function App:arrange_section_lines()
  self:arrange_section("lines", "sorted by line count")
end
function App:arrange_section_lines_desc()
  self:arrange_section("lines_desc", "sorted by line count descending")
end

function App:strip_section_markup(mode, label)
  local text = self:notebook():current_section_text()
  if text == nil then
    self.status = "no heading section"
    return
  end
  local stripped = require("notebook.format").section_strip(text, mode)
  local changed = self:notebook():replace_current_section(stripped)
  self.status = changed and ("stripped section " .. label) or
    "section unchanged"
end

function App:strip_section_links()
  self:strip_section_markup("links", "Markdown links")
end
function App:strip_section_wiki_links()
  self:strip_section_markup("wiki", "wiki links")
end
function App:strip_section_tags()
  self:strip_section_markup("tags", "tags")
end
function App:strip_section_emphasis()
  self:strip_section_markup("emphasis", "emphasis")
end
function App:strip_section_code()
  self:strip_section_markup("code", "inline code")
end

function App:copy_section_markup(mode, label)
  local text = self:notebook():current_section_text()
  if text == nil then
    self.status = "no heading section"
    return false
  end
  local exported = require("notebook.format").section_markup_export(text, mode)
  local ok = copy_text(exported)
  self.status = ok and ("copied section " .. label) or
    "clipboard is unavailable"
  return ok
end

function App:copy_section_markdown_links()
  return self:copy_section_markup("markdown-links", "Markdown links")
end
function App:copy_section_wiki_links()
  return self:copy_section_markup("wiki-links", "wiki links")
end
function App:copy_section_tags()
  return self:copy_section_markup("tags", "tags")
end
function App:copy_section_code_fences()
  return self:copy_section_markup("fences", "code blocks")
end
function App:copy_section_tables()
  return self:copy_section_markup("tables", "table rows")
end

function App:copy_section_vocabulary(mode, label)
  local text = self:notebook():current_section_text()
  if text == nil then
    self.status = "no heading section"
    return false
  end
  local exported = require("notebook.format").section_vocabulary_export(text, mode)
  if exported == nil then
    self.status = "unsupported vocabulary format"
    return false
  end
  local ok = copy_text(exported)
  self.status = ok and ("copied section vocabulary " .. label) or
    "clipboard is unavailable"
  return ok
end

function App:copy_section_vocabulary_frequency()
  return self:copy_section_vocabulary("frequency", "by frequency")
end
function App:copy_section_vocabulary_top()
  return self:copy_section_vocabulary("top", "top 10")
end
function App:copy_section_vocabulary_alphabetical()
  return self:copy_section_vocabulary("alphabetical", "alphabetically")
end
function App:copy_section_vocabulary_hapax()
  return self:copy_section_vocabulary("hapax", "hapax words")
end
function App:copy_section_vocabulary_json()
  return self:copy_section_vocabulary("json", "as JSON")
end

function App:copy_section_format(mode, label)
  local text = self:notebook():current_section_text()
  if text == nil then
    self.status = "no heading section"
    return false
  end
  text = require("notebook.format").paragraph_export(text, mode)
  if text == nil then
    self.status = "unsupported section format"
    return false
  end
  local ok = copy_text(text)
  self.status = ok and ("copied section as " .. label) or
    "clipboard is unavailable"
  return ok
end

function App:copy_section_json()
  return self:copy_section_format("json", "JSON string")
end
function App:copy_section_code()
  return self:copy_section_format("code", "inline code")
end
function App:copy_section_numbered()
  return self:copy_section_format("numbered", "numbered lines")
end
function App:copy_section_html_pre()
  return self:copy_section_format("html-pre", "HTML pre")
end
function App:copy_section_fence()
  return self:copy_section_format("fence", "fenced block")
end

function App:copy_section()
  local text = self:notebook():current_section_text()
  if text == nil then
    self.status = "no heading section"
    return false
  end
  local ok = copy_text(text)
  self.status = ok and "copied section" or "clipboard is unavailable"
  return ok
end

function App:duplicate_section()
  local changed = self:notebook():duplicate_section()
  self.status = changed and "duplicated section" or "no heading section"
end

function App:delete_section()
  local changed = self:notebook():delete_section()
  self.status = changed and "deleted section" or "no heading section"
end

function App:goto_heading_level(level, delta)
  local changed = self:notebook():goto_heading_level(level, delta)
  local direction = delta > 0 and "next" or "previous"
  self.status = changed and ("selected " .. direction .. " H" .. level) or
    ("no H" .. level .. " in that direction")
end

function App:next_h1() self:goto_heading_level(1, 1) end
function App:previous_h1() self:goto_heading_level(1, -1) end
function App:next_h2() self:goto_heading_level(2, 1) end
function App:previous_h2() self:goto_heading_level(2, -1) end
function App:next_h3() self:goto_heading_level(3, 1) end
function App:previous_h3() self:goto_heading_level(3, -1) end
function App:next_h4() self:goto_heading_level(4, 1) end
function App:previous_h4() self:goto_heading_level(4, -1) end
function App:next_h5() self:goto_heading_level(5, 1) end
function App:previous_h5() self:goto_heading_level(5, -1) end

function App:cursor_cell_start()
  local changed = self:notebook():move_cursor_cell_start()
  self.status = changed and "moved to cell start" or "no active cell"
end

function App:cursor_cell_end()
  local changed = self:notebook():move_cursor_cell_end()
  self.status = changed and "moved to cell end" or "no active cell"
end

function App:cursor_next_line()
  local changed = self:notebook():move_cursor_next_line_start()
  self.status = changed and "moved to next line" or "no next line"
end

function App:cursor_previous_line()
  local changed = self:notebook():move_cursor_previous_line_start()
  self.status = changed and "moved to previous line" or "no previous line"
end

function App:cursor_next_paragraph()
  local changed = self:notebook():move_cursor_next_paragraph()
  self.status = changed and "moved to next paragraph" or "no next paragraph"
end

function App:cursor_line_start()
  local changed = self:notebook():move_cursor_line_start()
  self.status = changed and "moved to line start" or "no active cell"
end

function App:cursor_line_end()
  local changed = self:notebook():move_cursor_line_end()
  self.status = changed and "moved to line end" or "no active cell"
end

function App:cursor_first_nonblank()
  local changed = self:notebook():move_cursor_first_nonblank()
  self.status = changed and "moved to first non-blank" or "no active cell"
end

function App:cursor_next_word()
  local changed = self:notebook():move_cursor_next_word()
  self.status = changed and "moved to next word" or "no next word"
end

function App:cursor_previous_word()
  local changed = self:notebook():move_cursor_previous_word()
  self.status = changed and "moved to previous word" or "no previous word"
end

function App:insert_cursor_line()
  local line = self:notebook():cursor_position()
  if line == nil then
    self.status = "no active cell"
    return
  end
  self:insert_snippet(tostring(line), "cursor line")
end

function App:insert_cursor_column()
  local _, column = self:notebook():cursor_position()
  if column == nil then
    self.status = "no active cell"
    return
  end
  self:insert_snippet(tostring(column), "cursor column")
end

function App:insert_current_line_text()
  local _, _, text = self:notebook():cursor_position()
  if text == nil or text == "" then
    self.status = "current line is empty"
    return
  end
  self:insert_snippet(text, "current line text")
end

function App:insert_cell_word_count()
  self:insert_snippet(tostring(self:notebook():cell_word_count()) ..
    " words", "cell word count")
end

function App:insert_cell_line_count()
  self:insert_snippet(tostring(self:notebook():cell_line_count()) ..
    " lines", "cell line count")
end

function App:insert_notebook_path()
  local path = self:notebook_path_text()
  if path == nil then
    self.status = "notebook has no saved path"
    return
  end
  self:insert_snippet(path, "notebook path")
end

function App:insert_save_directory()
  self:insert_snippet(self:save_directory_path(), "save directory")
end

function App:insert_exports_directory()
  self:insert_snippet(self:exports_directory_path(), "exports directory")
end

function App:insert_title_text()
  self:insert_snippet(self:notebook():title(), "notebook title")
end

function App:insert_cell_kind()
  local kind = self:notebook():selected().kind
  self:insert_snippet(kind, "cell kind")
end

function App:insert_date_utc()
  self:insert_snippet(os.date("!%Y-%m-%d"), "UTC date")
end

function App:insert_time_utc()
  self:insert_snippet(os.date("!%H:%M"), "UTC time")
end

function App:insert_timestamp_utc()
  self:insert_snippet(os.date("!%Y-%m-%dT%H:%M:%SZ"), "UTC timestamp")
end

function App:insert_filename()
  local name = self:notebook().name
  if name == nil or name == "" then
    self.status = "notebook has no filename"
    return
  end
  self:insert_snippet(name, "notebook filename")
end

function App:insert_cell_number()
  local number = self:notebook().active
  self:insert_snippet("cell " .. tostring(number), "cell number")
end

function App:insert_title_heading()
  local notebook = self:notebook()
  if notebook:selected().kind ~= "markdown" then
    self.status = "title heading requires a Markdown cell"
    return
  end
  self:insert_snippet("# " .. notebook:title() .. "\n\n", "title heading")
end

function App:insert_title_link()
  local notebook = self:notebook()
  if notebook:selected().kind ~= "markdown" then
    self.status = "title link requires a Markdown cell"
    return
  end
  self:insert_snippet("[[" .. notebook:title() .. "]]", "title link")
end

function App:insert_callout(kind)
  local changed = self:notebook():insert_callout(kind)
  self.status = changed and ("inserted " .. kind .. " callout") or
    "callouts require a Markdown cell"
end

function App:insert_footnote()
  local changed = self:notebook():insert_footnote()
  self.status = changed and "inserted footnote" or "markdown cells only"
end

function App:set_current_line_style(style, label)
  local changed = self:notebook():set_current_line_style(style)
  self.status = changed and ("applied " .. label .. " to line") or
    "line unchanged"
end

function App:line_to_ordered()
  self:set_current_line_style("ordered", "ordered list")
end

function App:line_to_code()
  self:set_current_line_style("code", "inline code")
end

function App:line_to_bold()
  self:set_current_line_style("bold", "bold")
end

function App:line_to_italic()
  self:set_current_line_style("italic", "italic")
end

function App:line_to_strike()
  self:set_current_line_style("strike", "strikethrough")
end

function App:set_current_line_prefix(mode, label)
  local changed = self:notebook():set_current_line_prefix(mode)
  self.status = changed and ("converted line to " .. label) or
    "line unchanged"
end

function App:line_to_h1() self:set_current_line_prefix("h1", "H1 heading") end
function App:line_to_h2() self:set_current_line_prefix("h2", "H2 heading") end
function App:line_to_h3() self:set_current_line_prefix("h3", "H3 heading") end
function App:line_to_h4() self:set_current_line_prefix("h4", "H4 heading") end
function App:line_to_h5() self:set_current_line_prefix("h5", "H5 heading") end
function App:line_to_h6() self:set_current_line_prefix("h6", "H6 heading") end
function App:line_to_rule()
  self:set_current_line_prefix("rule", "horizontal rule")
end
function App:line_to_plain()
  self:set_current_line_prefix("plain", "plain text")
end

function App:line_to_quote()
  self:set_current_line_prefix("quote", "blockquote")
end
function App:line_to_bullet()
  self:set_current_line_prefix("bullet", "bullet")
end

function App:toggle_current_line_case()
  local changed = self:notebook():toggle_current_line_case()
  self.status = changed and "toggled current line case" or "line unchanged"
end

function App:reverse_current_line()
  local changed = self:notebook():reverse_current_line()
  self.status = changed and "reversed current line" or "line unchanged"
end

function App:sort_current_line_words(mode, label)
  local changed = self:notebook():sort_current_line_words(mode)
  self.status = changed and ("sorted line words " .. label) or
    "line needs at least two words"
end

function App:dedupe_current_line_words()
  local changed = self:notebook():dedupe_current_line_words()
  self.status = changed and "removed duplicate line words" or
    "no duplicate words"
end

function App:trim_current_line()
  local changed = self:notebook():trim_current_line()
  self.status = changed and "trimmed current line" or "line unchanged"
end

function App:transform_current_line_case(mode, label)
  local changed = self:notebook():transform_current_line_case(mode)
  self.status = changed and (label .. " applied to line") or "line unchanged"
end

function App:copy_current_word(mode, label)
  local word = self:notebook():current_word()
  if word == nil then
    self.status = "no word at cursor"
    return false
  end
  local text = require("notebook.format").word_export(word, mode)
  if text == nil then
    self.status = "unsupported word format"
    return false
  end
  local ok = copy_text(text)
  self.status = ok and ("copied word as " .. label) or
    "clipboard is unavailable"
  return ok
end

function App:copy_word_plain()
  return self:copy_current_word("plain", "plain text")
end

function App:copy_word_json()
  return self:copy_current_word("json", "JSON string")
end

function App:copy_word_code()
  return self:copy_current_word("code", "inline code")
end

function App:copy_word_quote()
  return self:copy_current_word("quote", "quoted text")
end

function App:cut_current_word()
  local word = self:notebook():current_word()
  if word == nil then
    self.status = "no word at cursor"
    return false
  end
  if not copy_text(word) then
    self.status = "clipboard is unavailable"
    return false
  end
  self:notebook():delete_current_word()
  self.status = "cut current word"
  return true
end

function App:goto_word_occurrence(delta)
  local changed = self:notebook():goto_word_occurrence(delta)
  local direction = delta > 0 and "next" or "previous"
  self.status = changed and ("selected " .. direction .. " occurrence") or
    "no word occurrence in that direction"
end

function App:next_word_occurrence() self:goto_word_occurrence(1) end
function App:previous_word_occurrence() self:goto_word_occurrence(-1) end

function App:word_metrics()
  local word = self:notebook():current_word()
  if word == nil then return nil end
  return require("notebook.format").word_metrics(word)
end

function App:insert_word_length()
  local length = self:word_metrics()
  if length == nil then
    self.status = "no word at cursor"
    return
  end
  self:insert_snippet(tostring(length) .. " word characters",
    "word length")
end

function App:insert_word_letter_count()
  local _, letters = self:word_metrics()
  if letters == nil then
    self.status = "no word at cursor"
    return
  end
  self:insert_snippet(tostring(letters) .. " word letters",
    "word letter count")
end

function App:insert_word_digit_count()
  local _, _, digits = self:word_metrics()
  if digits == nil then
    self.status = "no word at cursor"
    return
  end
  self:insert_snippet(tostring(digits) .. " word digits",
    "word digit count")
end

function App:insert_word_upper_count()
  local _, _, _, upper = self:word_metrics()
  if upper == nil then
    self.status = "no word at cursor"
    return
  end
  self:insert_snippet(tostring(upper) .. " uppercase letters",
    "word uppercase count")
end

function App:insert_word_lower_count()
  local _, _, _, _, lower = self:word_metrics()
  if lower == nil then
    self.status = "no word at cursor"
    return
  end
  self:insert_snippet(tostring(lower) .. " lowercase letters",
    "word lowercase count")
end

function App:insert_word_occurrence_count()
  local word = self:notebook():current_word()
  if word == nil then
    self.status = "no word at cursor"
    return
  end
  self:insert_snippet(tostring(self:notebook():count_word_occurrences(word)) ..
    " occurrences", "word occurrence count")
end

function App:insert_unique_word_count()
  local cell = self:notebook():selected()
  local unique = require("notebook.format").word_stats(cell.source or "")
  self:insert_snippet(tostring(unique) .. " unique words", "unique word count")
end

function App:insert_most_frequent_word()
  local cell = self:notebook():selected()
  local _, _, most, count = require("notebook.format").word_stats(
    cell.source or "")
  if most == nil then
    self.status = "cell has no words"
    return
  end
  self:insert_snippet(string.format("%s (%d)", most, count), "most frequent word")
end

function App:wrap_word(open_mark, close_mark, label)
  local changed = self:notebook():wrap_current_word(open_mark, close_mark)
  self.status = changed and ("wrapped word in " .. label) or
    "no word at cursor"
end

function App:word_double_quote()
  self:wrap_word('"', '"', "double quotes")
end
function App:word_single_quote()
  self:wrap_word("'", "'", "single quotes")
end
function App:word_parentheses() self:wrap_word("(", ")", "parentheses") end
function App:word_brackets() self:wrap_word("[", "]", "brackets") end
function App:word_braces() self:wrap_word("{", "}", "braces") end

function App:word_naming(style, label)
  local changed = self:notebook():transform_current_word_naming(style)
  self.status = changed and ("converted word to " .. label) or
    "word unchanged"
end

function App:word_to_snake() self:word_naming("snake", "snake_case") end
function App:word_to_kebab() self:word_naming("kebab", "kebab-case") end
function App:word_to_camel() self:word_naming("camel", "camelCase") end
function App:word_to_pascal() self:word_naming("pascal", "PascalCase") end
function App:word_to_constant() self:word_naming("constant", "CONSTANT_CASE") end

function App:sort_paragraphs_by(mode, label)
  local changed = self:notebook():sort_paragraphs_by(mode)
  self.status = changed and ("sorted paragraphs " .. label) or
    "need two paragraphs"
end

function App:sort_paragraphs_length()
  self:sort_paragraphs_by("length", "by length")
end
function App:sort_paragraphs_length_desc()
  self:sort_paragraphs_by("length-desc", "by length descending")
end
function App:sort_paragraphs_words()
  self:sort_paragraphs_by("words", "by word count")
end
function App:sort_paragraphs_words_desc()
  self:sort_paragraphs_by("words-desc", "by word count descending")
end
function App:sort_paragraphs_nocase()
  self:sort_paragraphs_by("nocase", "case-insensitively")
end

function App:style_paragraph(style, label)
  local changed = self:notebook():style_current_paragraph(style)
  self.status = changed and ("styled paragraph as " .. label) or
    "paragraph unchanged"
end

function App:paragraph_bold() self:style_paragraph("bold", "bold") end
function App:paragraph_italic() self:style_paragraph("italic", "italic") end
function App:paragraph_code() self:style_paragraph("code", "inline code") end
function App:paragraph_strike() self:style_paragraph("strike", "strikethrough") end
function App:paragraph_highlight()
  self:style_paragraph("highlight", "highlight")
end

function App:join_paragraph_lines()
  local changed = self:notebook():join_current_paragraph_lines()
  self.status = changed and "joined paragraph lines" or "paragraph unchanged"
end

function App:normalize_paragraph_spaces()
  local changed = self:notebook():normalize_current_paragraph_spaces()
  self.status = changed and "normalized paragraph spaces" or
    "paragraph unchanged"
end

function App:split_paragraph_sentences()
  local changed = self:notebook():split_current_paragraph_sentences()
  self.status = changed and "split paragraph into sentences" or
    "paragraph unchanged"
end

function App:wrap_paragraph(width)
  local changed = self:notebook():wrap_current_paragraph(width)
  self.status = changed and ("wrapped paragraph at " .. width .. " columns") or
    "paragraph unchanged"
end

function App:wrap_paragraph_72() self:wrap_paragraph(72) end
function App:wrap_paragraph_80() self:wrap_paragraph(80) end

function App:transform_paragraph_case(mode, label)
  local changed = self:notebook():transform_current_paragraph_case(mode)
  self.status = changed and (label .. " applied to paragraph") or
    "paragraph unchanged"
end

function App:paragraph_upper()
  self:transform_paragraph_case("upper", "uppercase")
end
function App:paragraph_lower()
  self:transform_paragraph_case("lower", "lowercase")
end
function App:paragraph_title()
  self:transform_paragraph_case("title", "title case")
end
function App:paragraph_sentence()
  self:transform_paragraph_case("sentence", "sentence case")
end
function App:paragraph_toggle()
  self:transform_paragraph_case("toggle", "toggle case")
end

function App:set_paragraph_prefix(mode, label)
  local changed = self:notebook():set_current_paragraph_prefix(mode)
  self.status = changed and ("converted paragraph to " .. label) or
    "no paragraph to convert"
end

function App:paragraph_to_callout(kind, label)
  local changed = self:notebook():set_current_paragraph_callout(kind)
  self.status = changed and ("converted paragraph to " .. label .. " callout") or
    "no paragraph to convert"
end

function App:paragraph_to_note()
  self:paragraph_to_callout("note", "note")
end
function App:paragraph_to_tip()
  self:paragraph_to_callout("tip", "tip")
end
function App:paragraph_to_important()
  self:paragraph_to_callout("important", "important")
end
function App:paragraph_to_warning()
  self:paragraph_to_callout("warning", "warning")
end
function App:paragraph_to_caution()
  self:paragraph_to_callout("caution", "caution")
end

function App:paragraph_to_h1()
  self:set_paragraph_prefix("h1", "H1 heading")
end
function App:paragraph_to_h2()
  self:set_paragraph_prefix("h2", "H2 heading")
end
function App:paragraph_to_h3()
  self:set_paragraph_prefix("h3", "H3 heading")
end
function App:paragraph_to_h4()
  self:set_paragraph_prefix("h4", "H4 heading")
end
function App:paragraph_to_h5()
  self:set_paragraph_prefix("h5", "H5 heading")
end

function App:paragraph_to_quote()
  self:set_paragraph_prefix("quote", "blockquote")
end
function App:paragraph_to_bullets()
  self:set_paragraph_prefix("bullet", "bullet list")
end
function App:paragraph_to_ordered()
  self:set_paragraph_prefix("ordered", "ordered list")
end
function App:paragraph_to_tasks()
  self:set_paragraph_prefix("task", "task list")
end
function App:paragraph_to_plain()
  self:set_paragraph_prefix("plain", "plain text")
end

function App:move_paragraph(delta)
  local changed = self:notebook():move_paragraph(delta)
  local direction = delta < 0 and "up" or "down"
  self.status = changed and ("moved paragraph " .. direction) or
    ("cannot move paragraph " .. direction)
end

function App:merge_paragraph_with(delta)
  local changed = self:notebook():merge_paragraph_with(delta)
  local direction = delta < 0 and "previous" or "next"
  self.status = changed and ("merged paragraph with " .. direction) or
    ("no " .. direction .. " paragraph")
end

function App:merge_all_paragraphs()
  local changed = self:notebook():merge_all_paragraphs()
  self.status = changed and "merged all paragraphs" or
    "need at least two paragraphs"
end

function App:copy_current_paragraph(mode, label)
  local text = self:notebook():current_paragraph_text()
  if text == nil then
    self.status = "no paragraph at cursor"
    return false
  end
  text = require("notebook.format").paragraph_export(text, mode)
  if text == nil then
    self.status = "unsupported paragraph format"
    return false
  end
  local ok = copy_text(text)
  self.status = ok and ("copied paragraph as " .. label) or
    "clipboard is unavailable"
  return ok
end

function App:copy_paragraph_json()
  return self:copy_current_paragraph("json", "JSON string")
end

function App:copy_paragraph_code()
  return self:copy_current_paragraph("code", "inline code")
end

function App:copy_paragraph_numbered()
  return self:copy_current_paragraph("numbered", "numbered lines")
end

function App:copy_paragraph_html_pre()
  return self:copy_current_paragraph("html-pre", "HTML pre")
end

function App:copy_paragraph_fence()
  return self:copy_current_paragraph("fence", "fenced block")
end

function App:copy_paragraph_plain()
  return self:copy_current_paragraph("plain", "plain text")
end

function App:copy_paragraph_quote()
  return self:copy_current_paragraph("quote", "blockquote")
end

function App:copy_paragraph_comment()
  return self:copy_current_paragraph("comment", "Lua comment")
end

function App:copy_paragraph_bullets()
  return self:copy_current_paragraph("bullets", "bullet list")
end

function App:cut_current_paragraph()
  local text = self:notebook():current_paragraph_text()
  if text == nil then
    self.status = "no paragraph at cursor"
    return false
  end
  if not copy_text(text) then
    self.status = "clipboard is unavailable"
    return false
  end
  if not self:notebook():delete_current_paragraph() then
    self.status = "single paragraph cannot be cut"
    return false
  end
  self.status = "cut current paragraph"
  return true
end

function App:paragraph_stats()
  local cell = self:notebook():selected()
  return require("notebook.format").paragraph_stats(cell.source or "")
end

function App:insert_paragraph_count()
  local count = self:paragraph_stats()
  self:insert_snippet(tostring(count) .. " paragraphs", "paragraph count")
end

function App:insert_paragraph_word_count()
  local _, words = self:paragraph_stats()
  self:insert_snippet(tostring(words) .. " paragraph words",
    "paragraph word count")
end

function App:insert_paragraph_average()
  local _, _, average = self:paragraph_stats()
  self:insert_snippet(string.format("average %g words", average),
    "paragraph average")
end

function App:insert_longest_paragraph_words()
  local _, _, _, longest = self:paragraph_stats()
  self:insert_snippet(tostring(longest) .. " longest paragraph words",
    "longest paragraph word count")
end

function App:insert_longest_paragraph_text()
  local _, _, _, _, _, text = self:paragraph_stats()
  if text == nil then
    self.status = "cell has no paragraphs"
    return
  end
  self:insert_snippet(text, "longest paragraph text")
end

function App:duplicate_current_paragraph()
  local changed = self:notebook():duplicate_current_paragraph()
  self.status = changed and "duplicated paragraph" or "no paragraph"
end

function App:delete_current_paragraph()
  local changed = self:notebook():delete_current_paragraph()
  self.status = changed and "deleted paragraph" or
    "cannot delete only paragraph"
end

function App:reverse_paragraphs()
  local changed = self:notebook():reverse_paragraphs()
  self.status = changed and "reversed paragraphs" or "need two paragraphs"
end

function App:sort_paragraphs()
  local changed = self:notebook():sort_paragraphs()
  self.status = changed and "sorted paragraphs" or "need two paragraphs"
end

function App:dedupe_paragraphs()
  local changed = self:notebook():dedupe_paragraphs()
  self.status = changed and "deduped paragraphs" or "no duplicate paragraphs"
end

function App:duplicate_current_word()
  local changed = self:notebook():duplicate_current_word()
  self.status = changed and "duplicated current word" or "no word at cursor"
end

function App:delete_current_word()
  local changed = self:notebook():delete_current_word()
  self.status = changed and "deleted current word" or "no word at cursor"
end

function App:reverse_current_word()
  local changed = self:notebook():reverse_current_word()
  self.status = changed and "reversed current word" or "no word at cursor"
end

function App:move_current_word(delta)
  local changed = self:notebook():move_current_word(delta)
  local direction = delta < 0 and "left" or "right"
  self.status = changed and ("moved current word " .. direction) or
    ("cannot move word " .. direction)
end

function App:style_current_word(style, label)
  local changed = self:notebook():style_current_word(style)
  self.status = changed and ("styled word as " .. label) or
    "no word at cursor"
end

function App:word_to_bold() self:style_current_word("bold", "bold") end
function App:word_to_italic() self:style_current_word("italic", "italic") end
function App:word_to_code() self:style_current_word("code", "inline code") end
function App:word_to_strike() self:style_current_word("strike", "strikethrough") end
function App:word_to_highlight()
  self:style_current_word("highlight", "highlight")
end

function App:transform_cell_case(mode, label)
  local changed = self:notebook():transform_cell_case(mode)
  self.status = changed and (label .. " applied to cell") or
    "cell unchanged"
end

function App:transform_current_word(mode, label)
  local changed = self:notebook():transform_word(mode)
  self.status = changed and (label .. " applied") or "no word or unchanged"
end

function App:sort_table_rows_numeric(descending)
  local changed = self:notebook():sort_table_rows_numeric(descending)
  self.status = changed and (descending and
    "sorted table rows numerically descending" or
    "sorted table rows numerically ascending") or "no table to sort"
end

function App:reverse_table_rows()
  local changed = self:notebook():reverse_table_rows()
  self.status = changed and "reversed table rows" or "no table rows to reverse"
end

function App:dedupe_table_rows(by_column)
  local changed = self:notebook():dedupe_table_rows(by_column)
  self.status = changed and (by_column and
    "deduped table rows by current column" or "deduped table rows") or
    "no duplicate table rows"
end

function App:insert_table_nonempty_count()
  local count = self:notebook():table_column_stats()
  if count == nil then
    self.status = "cursor is not inside a Markdown table"
    return
  end
  self:insert_snippet(tostring(count) .. " non-empty values",
    "table non-empty count")
end

function App:insert_table_unique_count()
  local _, unique = self:notebook():table_column_stats()
  if unique == nil then
    self.status = "cursor is not inside a Markdown table"
    return
  end
  self:insert_snippet(tostring(unique) .. " unique values",
    "table unique count")
end

function App:insert_table_numeric_count()
  local _, _, numbers = self:notebook():table_column_stats()
  if numbers == nil then
    self.status = "cursor is not inside a Markdown table"
    return
  end
  self:insert_snippet(tostring(numbers) .. " numeric values",
    "table numeric count")
end

function App:insert_table_median()
  local _, _, _, median = self:notebook():table_column_stats()
  if median == nil then
    self.status = "current column has no numeric median"
    return
  end
  self:insert_snippet(string.format("median %g", median), "table median")
end

function App:insert_table_mode()
  local _, _, _, _, mode = self:notebook():table_column_stats()
  if mode == nil then
    self.status = "current column has no mode"
    return
  end
  self:insert_snippet("mode " .. mode, "table mode")
end

function App:insert_table_row_count()
  local rows = self:notebook():table_shape()
  if rows == nil then
    self.status = "cursor is not inside a Markdown table"
    return
  end
  self:insert_snippet(tostring(rows) .. " table rows", "table row count")
end

function App:insert_table_column_count()
  local _, columns = self:notebook():table_shape()
  if columns == nil then
    self.status = "cursor is not inside a Markdown table"
    return
  end
  self:insert_snippet(tostring(columns) .. " table columns",
    "table column count")
end

function App:insert_table_sum()
  local count, sum = self:notebook():table_numeric_stats()
  if count == nil then
    self.status = "cursor is not inside a Markdown table"
    return
  end
  self:insert_snippet(string.format("sum %g", sum), "table column sum")
end

function App:insert_table_average()
  local count, _, average = self:notebook():table_numeric_stats()
  if count == nil or average == nil then
    self.status = "current column has no numbers"
    return
  end
  self:insert_snippet(string.format("average %g", average),
    "table column average")
end

function App:insert_table_minmax()
  local count, _, _, minimum, maximum = self:notebook():table_numeric_stats()
  if count == nil or minimum == nil then
    self.status = "current column has no numbers"
    return
  end
  self:insert_snippet(string.format("min %g / max %g", minimum, maximum),
    "table column min/max")
end

function App:trim_table_cells()
  local changed = self:notebook():trim_table_cells()
  self.status = changed and "trimmed table cells" or "no table to trim"
end

function App:fill_table_headers()
  local changed = self:notebook():fill_table_headers()
  self.status = changed and "filled empty table headers" or
    "no empty headers"
end

function App:title_table_headers()
  local changed = self:notebook():title_table_headers()
  self.status = changed and "title-cased table headers" or "no table headers"
end

function App:remove_empty_table_rows()
  local changed = self:notebook():remove_empty_table_rows()
  self.status = changed and "removed empty table rows" or
    "no empty table rows"
end

function App:remove_empty_table_columns()
  local changed = self:notebook():remove_empty_table_columns()
  self.status = changed and "removed empty table columns" or
    "no empty table columns"
end

function App:align_table_all(mode)
  local changed = self:notebook():align_table_all(mode)
  self.status = changed and ("aligned table columns " .. mode) or
    "no table to align"
end

function App:move_table_column(delta)
  local changed = self:notebook():move_table_column(delta)
  self.status = changed and ("moved table column " ..
    (delta < 0 and "left" or "right")) or "cannot move table column"
end

function App:duplicate_table_column()
  local changed = self:notebook():duplicate_table_column()
  self.status = changed and "duplicated table column" or
    "cannot duplicate table column"
end

function App:delete_table()
  local changed = self:notebook():delete_table()
  self.status = changed and "deleted table" or "no table to delete"
end

function App:clear_table_body()
  local changed = self:notebook():clear_table_body()
  self.status = changed and "cleared table body" or "table has no body rows"
end

function App:move_table_row(delta)
  local changed = self:notebook():move_table_row(delta)
  self.status = changed and ("moved table row " ..
    (delta < 0 and "up" or "down")) or "cannot move table row"
end

function App:duplicate_table_row()
  local changed = self:notebook():duplicate_table_row()
  self.status = changed and "duplicated table row" or
    "cannot duplicate table row"
end

function App:sort_table_rows(descending)
  local changed = self:notebook():sort_table_rows(descending)
  self.status = changed and (descending and "sorted table rows descending" or
    "sorted table rows ascending") or "no table to sort"
end

function App:insert_table_row()
  local changed = self:notebook():insert_table_row()
  self.status = changed and "inserted table row" or "no table row to edit"
end

function App:insert_table_column()
  local changed = self:notebook():insert_table_column()
  self.status = changed and "inserted table column" or "no table to edit"
end

function App:delete_table_row()
  local changed = self:notebook():delete_table_row()
  self.status = changed and "deleted table row" or "cannot delete this row"
end

function App:delete_table_column()
  local changed = self:notebook():delete_table_column()
  self.status = changed and "deleted table column" or
    "cannot delete this column"
end

function App:align_table_column()
  local changed = self:notebook():align_table_column()
  self.status = changed and "cycled table alignment" or "no table to align"
end

function App:sort_cell_lines_by(mode, label)
  local changed = self:notebook():sort_cell_lines_by(mode)
  self.status = changed and label or "cannot sort cell lines"
end

function App:sort_cell_lines(descending)
  local changed = self:notebook():sort_cell_lines(descending)
  self.status = changed and (descending and "sorted lines descending" or
    "sorted lines ascending") or "cannot sort cell"
end

function App:reverse_cell_lines()
  local changed = self:notebook():reverse_cell_lines()
  self.status = changed and "reversed cell lines" or "cannot reverse cell"
end

function App:dedupe_cell_lines()
  local changed = self:notebook():dedupe_cell_lines()
  self.status = changed and "removed duplicate lines" or "cannot dedupe cell"
end

function App:remove_blank_lines()
  local changed = self:notebook():remove_blank_lines()
  self.status = changed and "removed blank lines" or "cannot clean cell"
end

function App:indent_list_item(delta)
  local changed = self:notebook():indent_list_item(delta)
  self.status = changed and (delta > 0 and "indented list item" or
    "outdented list item") or "not a list item"
end

function App:set_list_style(style)
  local changed = self:notebook():set_list_style(style)
  self.status = changed and ("changed list to " .. style) or
    "not a list item"
end

function App:renumber_ordered_list()
  local changed = self:notebook():renumber_ordered_list()
  self.status = changed and "renumbered ordered list" or
    "no ordered list to renumber"
end

function App:indent_cell(delta)
  local changed = self:notebook():indent_cell(delta)
  self.status = changed and (delta > 0 and "indented cell" or
    "outdented cell") or "cell is already flat"
end

function App:dedent_cell()
  local changed = self:notebook():dedent_cell()
  self.status = changed and "removed common indentation" or
    "no common indentation"
end

function App:trim_leading_blank_lines()
  local changed = self:notebook():trim_leading_blank_lines()
  self.status = changed and "removed leading blank lines" or
    "no leading blank lines"
end

function App:trim_trailing_blank_lines()
  local changed = self:notebook():trim_trailing_blank_lines()
  self.status = changed and "removed trailing blank lines" or
    "no trailing blank lines"
end

function App:normalize_typography(mode, label)
  local changed = self:notebook():normalize_typography(mode)
  self.status = changed and ("normalized " .. label) or
    ("no " .. label .. " found")
end

function App:normalize_line_endings()
  local changed = self:notebook():normalize_line_endings()
  self.status = changed and "normalized line endings" or
    "line endings already normalized"
end

function App:strip_utf8_bom()
  local changed = self:notebook():strip_utf8_bom()
  self.status = changed and "removed UTF-8 BOM" or "no UTF-8 BOM"
end

function App:ensure_final_newline()
  local changed = self:notebook():ensure_final_newline()
  self.status = changed and "ensured final newline" or "final newline present"
end

function App:remove_final_newline()
  local changed = self:notebook():remove_final_newline()
  self.status = changed and "removed final newline" or "no final newline"
end

function App:collapse_blank_lines()
  local changed = self:notebook():collapse_blank_lines()
  self.status = changed and "collapsed blank lines" or "no blank-line runs"
end

function App:trim_trailing_whitespace()
  local changed = self:notebook():trim_trailing_whitespace()
  self.status = changed and "trimmed trailing whitespace" or
    "no trailing whitespace"
end

function App:tabs_to_spaces()
  local changed = self:notebook():tabs_to_spaces()
  self.status = changed and "converted tabs to spaces" or "no tabs in cell"
end

function App:toggle_line_comment()
  local changed = self:notebook():toggle_comment()
  self.status = changed and "toggled line comment" or
    "cannot comment this line"
end

function App:shift_current_line(delta)
  local changed = self:notebook():shift_line(delta)
  self.status = changed and (delta < 0 and "moved line up" or "moved line down")
    or "cannot move this line"
end

function App:duplicate_line_above()
  local changed = self:notebook():duplicate_line_above()
  self.status = changed and "duplicated line above" or "cannot duplicate line"
end

function App:delete_current_line()
  local changed = self:notebook():delete_current_line()
  self.status = changed and "deleted current line" or "cannot delete line"
end

function App:join_line_with_previous()
  local changed = self:notebook():join_line_with_previous()
  self.status = changed and "joined line with previous" or
    "no previous line to join"
end

function App:insert_blank_line_above()
  local changed = self:notebook():insert_blank_line_above()
  self.status = changed and "inserted blank line above" or
    "cannot insert blank line"
end

function App:insert_blank_line_below()
  local changed = self:notebook():insert_blank_line_below()
  self.status = changed and "inserted blank line below" or
    "cannot insert blank line"
end

function App:duplicate_current_line()
  local changed = self:notebook():duplicate_line()
  self.status = changed and "duplicated line" or "cannot duplicate this line"
end

function App:indent_current_line(delta)
  local changed = self:notebook():indent_line(delta)
  self.status = changed and (delta > 0 and "indented line" or "outdented line")
    or "cannot indent this line"
end

function App:move_cell_edge(edge)
  local changed = self:notebook():move_cell_edge(edge)
  self.status = changed and ("moved cell to " .. edge) or "cell is already there"
end

function App:split_cell()
  local changed = self:notebook():split_cell()
  self.status = changed and "split cell at cursor" or "cannot split cell"
end

function App:split_markdown_blockquotes()
  local changed = self:notebook():split_markdown_blockquotes()
  self.status = changed and "split cell at blockquotes" or
    "no blockquote sections"
end

function App:split_markdown_lists()
  local changed = self:notebook():split_markdown_lists()
  self.status = changed and "split cell at lists" or "no list sections"
end

function App:split_markdown_tables()
  local changed = self:notebook():split_markdown_tables()
  self.status = changed and "split cell at tables" or "no table sections"
end

function App:split_markdown_fences()
  local changed = self:notebook():split_markdown_fences()
  self.status = changed and "split cell at code fences" or
    "no fenced sections"
end

function App:split_markdown_callouts()
  local changed = self:notebook():split_markdown_callouts()
  self.status = changed and "split cell at callouts" or "no callout sections"
end

function App:join_cell_with_previous()
  local changed = self:notebook():join_cell_with_previous()
  self.status = changed and "joined cell with previous" or
    "cannot join with previous cell"
end

function App:join_adjacent_cells()
  local changed = self:notebook():join_adjacent_cells()
  self.status = changed and "joined adjacent cells" or
    "no adjacent cells to join"
end

function App:split_markdown_blank_lines()
  local changed = self:notebook():split_markdown_blank_lines()
  self.status = changed and "split cell at blank lines" or
    "no blank-line sections"
end

function App:split_markdown_headings()
  local changed = self:notebook():split_markdown_headings()
  self.status = changed and "split cell at headings" or "no heading sections"
end

function App:split_markdown_rules()
  local changed = self:notebook():split_markdown_rules()
  self.status = changed and "split cell at horizontal rules" or
    "no horizontal-rule sections"
end

function App:join_cell_with_next()
  local changed = self:notebook():join_cell_with_next()
  self.status = changed and "joined cell with next" or
    "cannot join cells of different kinds"
end

function App:goto_cell_edge(edge)
  local changed = self:notebook():goto_cell_edge(edge)
  self.status = changed and ("selected " .. edge .. " cell") or
    ("already at the " .. edge .. " cell")
end

function App:goto_kind_edge(kind, edge)
  local changed = self:notebook():goto_kind_edge(kind, edge)
  self.status = changed and ("selected " .. edge .. " " .. kind .. " cell") or
    ("no " .. kind .. " cell in that direction")
end

function App:convert_line_to_task(done, label)
  local changed = self:notebook():set_current_line_task(done)
  self.status = changed and ("converted line to " .. label) or
    "line unchanged"
end

function App:convert_line_to_open_task()
  self:convert_line_to_task(false, "open task")
end

function App:convert_line_to_done_task()
  self:convert_line_to_task(true, "completed task")
end

function App:remove_line_task()
  local changed = self:notebook():clear_current_line_task()
  self.status = changed and "removed task checkbox" or "line is not a task"
end

function App:insert_open_task_below()
  local changed = self:notebook():insert_task_line_below(false)
  self.status = changed and "inserted open task line" or
    "cannot insert task here"
end

function App:insert_done_task_below()
  local changed = self:notebook():insert_task_line_below(true)
  self.status = changed and "inserted completed task line" or
    "cannot insert task here"
end

function App:goto_task_item(done, delta, label)
  local changed = self:notebook():goto_task_item(done, delta)
  local direction = delta > 0 and "next" or "previous"
  self.status = changed and ("selected " .. direction .. " " .. label) or
    ("no " .. label .. " in that direction")
end

function App:next_open_task() self:goto_task_item(false, 1, "open task") end
function App:previous_open_task()
  self:goto_task_item(false, -1, "open task")
end
function App:next_done_task() self:goto_task_item(true, 1, "completed task") end
function App:previous_done_task()
  self:goto_task_item(true, -1, "completed task")
end
function App:next_task_item() self:goto_task_item(nil, 1, "task item") end
function App:previous_task_item()
  self:goto_task_item(nil, -1, "task item")
end

function App:goto_content_cell(kind, delta)
  local changed = self:notebook():goto_content_cell(kind, delta)
  self.status = changed and ("selected " ..
    (delta > 0 and "next" or "previous") .. " " .. kind .. " cell") or
    ("no " .. kind .. " cell in that direction")
end

function App:goto_error_cell(delta)
  local changed = self:notebook():goto_error_cell(delta)
  self.status = changed and ("selected " ..
    (delta > 0 and "next" or "previous") .. " error cell") or
    "no error cell in that direction"
end

function App:goto_code_cell(delta)
  local changed = self:notebook():goto_code_cell(delta)
  self.status = changed and ("selected " .. (delta > 0 and "next" or "previous") ..
    " code cell") or "no code cell in that direction"
end

function App:move_cell(delta)
  local notebook = self:notebook()
  local index = notebook.active
  local target = index + delta
  if target < 1 or target > #notebook.cells then return end
  notebook.cells[index], notebook.cells[target] =
    notebook.cells[target], notebook.cells[index]
  notebook:select(target)
  notebook.dirty = true
  self.scroll_to_selected = true
  self.status = "moved cell " .. (delta < 0 and "up" or "down")
end

function App:_run_next_all()
  if self._run_all_position == nil then return end
  local notebook = self:notebook()
  local finish = self._run_all_finished or "all code cells finished"
  local last = self._run_all_stop or #notebook.cells
  for index = self._run_all_position + 1, last do
    if notebook.cells[index].kind == "code" then
      self._run_all_position = index
      notebook:select(index)
      self.scroll_to_selected = true
      self:run()
      return
    end
  end
  self._run_all_position = nil
  local total, timed = Format.total_elapsed(notebook.cells)
  if total ~= nil and timed > 0 then
    self.status = string.format("%s in %s (%d timed)", finish,
      Format.duration(total), timed)
  else
    self.status = finish
  end
end

function App:run_all()
  self._run_all_position = 0
  self._run_all_stop = #self:notebook().cells
  self._run_all_finished = "all code cells finished"
  self.status = "running all code cells"
  self:_run_next_all()
end

-- Run the selected code cell and every code cell after it.  A selected Markdown
-- cell starts at the next code cell, matching the usual "run below" behavior.
function App:run_all_below()
  local notebook = self:notebook()
  local cell = notebook:selected()
  if cell ~= nil and cell.running then
    self.status = "cell is already running"
    return
  end
  self._run_all_position = notebook.active - 1
  self._run_all_stop = #notebook.cells
  self._run_all_finished = "all code cells below finished"
  self.status = "running selected cell and below"
  self:_run_next_all()
end

function App:run_all_above()
  local notebook = self:notebook()
  local cell = notebook:selected()
  if cell ~= nil and cell.running then
    self.status = "cell is already running"
    return
  end
  self._run_all_position = 0
  self._run_all_stop = notebook.active
  self._run_all_finished = "all code cells above finished"
  self.status = "running selected cell and above"
  self:_run_next_all()
end

function App:copy_all_outputs()
  local text = require("notebook.format").outputs_text(self:notebook())
  if text == "" then
    self.status = "no notebook outputs to copy"
    return false
  end
  local ok = copy_text(text)
  self.status = ok and "copied all notebook outputs" or
    "clipboard is unavailable"
  return ok
end

function App:export_cell_output()
  local notebook = self:notebook()
  local text = require("notebook.format").outputs_text(notebook,
    notebook.active)
  if text == "" then
    self.status = "cell has no text output"
    return false
  end
  local safe = notebook.name:gsub("[^%w_.-]", "_"):gsub("%.luanb$", "")
  local path = string.format("exports/%s-cell-%d.txt", safe, notebook.active)
  pcall(lovr.filesystem.createDirectory, "exports")
  local ok, err = pcall(lovr.filesystem.write, path,
    (text:gsub("^%-%-%- cell %d+ %-%-%-\n", "")))
  self.status = ok and ("exported " .. path) or ("export failed: " ..
    tostring(err))
  return ok
end

function App:export_all_outputs()
  local notebook = self:notebook()
  local text = require("notebook.format").outputs_text(notebook)
  if text == "" then
    self.status = "no notebook outputs to export"
    return false
  end
  local safe = notebook.name:gsub("[^%w_.-]", "_"):gsub("%.luanb$", "")
  local path = "exports/" .. safe .. "-outputs.txt"
  pcall(lovr.filesystem.createDirectory, "exports")
  local ok, err = pcall(lovr.filesystem.write, path, text)
  self.status = ok and ("exported " .. path) or ("export failed: " ..
    tostring(err))
  return ok
end

function App:copy_scene_json()
  local cell = self:notebook():selected()
  if cell == nil or cell.scene == nil then
    self.status = "cell has no scene"
    return false
  end
  local text, truncated = require("notebook.format").scene_json(cell.scene)
  if text == nil then
    self.status = "scene is not serializable"
    return false
  end
  local ok = copy_text(text)
  self.status = ok and (truncated and "copied truncated scene JSON" or
    "copied scene JSON") or "clipboard is unavailable"
  return ok
end

function App:export_scene_json()
  local cell = self:notebook():selected()
  if cell == nil or cell.scene == nil then
    self.status = "cell has no scene"
    return false
  end
  local text = require("notebook.format").scene_json(cell.scene, 10000000)
  if text == nil then
    self.status = "scene is not serializable"
    return false
  end
  local notebook = self:notebook()
  local safe = notebook.name:gsub("[^%w_.-]", "_"):gsub("%.luanb$", "")
  local path = string.format("exports/%s-cell-%d.json", safe, notebook.active)
  pcall(lovr.filesystem.createDirectory, "exports")
  local ok, err = pcall(lovr.filesystem.write, path, text)
  self.status = ok and ("exported " .. path) or ("export failed: " ..
    tostring(err))
  return ok
end

function App:export_html()
  local notebook = self:notebook()
  local safe = notebook.name:gsub("[^%w_.-]", "_"):gsub("%.luanb$", "")
  local path = "exports/" .. safe .. ".html"
  pcall(lovr.filesystem.createDirectory, "exports")
  local ok, err = pcall(lovr.filesystem.write, path,
    require("notebook.format").to_html(notebook,
      require("notebook.format").backlinks(self.notebooks, notebook:title())))
  self.status = ok and ("exported " .. path) or ("export failed: " ..
    tostring(err))
end

function App:export_markdown()
  local notebook = self:notebook()
  local safe = notebook.name:gsub("[^%w_.-]", "_")
  local path = "exports/" .. safe:gsub("%.luanb$", "") .. ".md"
  pcall(lovr.filesystem.createDirectory, "exports")
  local ok, err = pcall(lovr.filesystem.write, path,
    require("notebook.format").to_markdown(notebook))
  self.status = ok and ("exported " .. path) or ("export failed: " ..
    tostring(err))
end

local function copy_text(text)
  local ok = pcall(function() lovr.system.setClipboardText(text) end)
  return ok
end

function App:notebook_path_text()
  local notebook = self:notebook()
  return notebook and notebook._path or nil
end

function App:save_directory_path()
  return lovr.filesystem.getSaveDirectory()
end

function App:exports_directory_path()
  return lovr.filesystem.getSaveDirectory() .. "/exports"
end

function App:copy_notebook_path()
  local path = self:notebook_path_text()
  if path == nil then
    self.status = "notebook has no saved path"
    return false
  end
  local ok = copy_text(path)
  self.status = ok and ("copied path " .. path) or "clipboard is unavailable"
  return ok
end

function App:copy_save_directory()
  local path = self:save_directory_path()
  local ok = copy_text(path)
  self.status = ok and ("copied " .. path) or "clipboard is unavailable"
  return ok
end

function App:copy_exports_directory()
  local path = self:exports_directory_path()
  local ok = copy_text(path)
  self.status = ok and ("copied " .. path) or "clipboard is unavailable"
  return ok
end

function App:open_notebook_by_path(path)
  path = tostring(path or ""):gsub("^%s+", ""):gsub("%s+$", "")
  if path == "" then
    self.status = "open path is empty"
    return false
  end
  self:open_path(path)
  return true
end

function App:save_notebook_as(path)
  path = tostring(path or ""):gsub("^%s+", ""):gsub("%s+$", "")
  if path == "" then
    self.status = "save path is empty"
    return false
  end
  local notebook = self:notebook()
  local saved, err = Format.save_path(notebook, path)
  if saved == nil then
    self.status = "save failed: " .. tostring(err)
    return false
  end
  notebook.name = saved:match("([^/]+)$") or notebook.name
  notebook._path = saved
  self:save_session()
  self:remember_recent(saved)
  self.status = "saved to " .. saved
  return true
end

function App:copy_current_line(mode, label)
  local line, _, text = self:notebook():cursor_position()
  if line == nil then
    self.status = "no active cell"
    return false
  end
  text = require("notebook.format").line_export(text, line, mode)
  if text == nil then
    self.status = "unsupported line format"
    return false
  end
  local ok = copy_text(text)
  self.status = ok and ("copied line as " .. label) or
    "clipboard is unavailable"
  return ok
end

function App:copy_line_plain()
  return self:copy_current_line("plain", "plain text")
end

function App:copy_line_numbered()
  return self:copy_current_line("numbered", "numbered text")
end

function App:copy_line_quote()
  return self:copy_current_line("quote", "blockquote")
end

function App:copy_line_comment()
  return self:copy_current_line("comment", "Lua comment")
end

function App:cut_current_line()
  local line, _, text = self:notebook():cursor_position()
  if line == nil then
    self.status = "no active cell"
    return false
  end
  if not copy_text(text or "") then
    self.status = "clipboard is unavailable"
    return false
  end
  self:notebook():delete_current_line()
  self.status = "cut current line"
  return true
end

function App:copy_cell_export(mode, label)
  local text = require("notebook.format").cell_export(self:notebook(),
    mode, self:notebook().active)
  if text == nil then
    self.status = "no cell to copy"
    return false
  end
  local ok = copy_text(text)
  self.status = ok and ("copied cell as " .. label) or
    "clipboard is unavailable"
  return ok
end

function App:copy_cell_fence() return self:copy_cell_export("fence", "fence") end
function App:copy_cell_numbered()
  return self:copy_cell_export("numbered", "numbered lines")
end
function App:copy_cell_json()
  return self:copy_cell_export("json", "JSON string")
end
function App:copy_cell_html_pre()
  return self:copy_cell_export("html-pre", "HTML pre")
end
function App:copy_cell_inline()
  return self:copy_cell_export("inline", "inline code")
end
function App:copy_cell_trimmed()
  return self:copy_cell_export("trimmed", "trimmed text")
end
function App:copy_cell_quote() return self:copy_cell_export("quote", "quote") end
function App:copy_cell_comment() return self:copy_cell_export("comment", "comment") end
function App:copy_cell_bullets() return self:copy_cell_export("bullets", "bullet list") end
function App:copy_cell_with_output()
  return self:copy_cell_export("with-output", "source and output")
end

function App:copy_table(separator, label)
  local text = self:notebook():table_delimited(separator)
  if text == nil then
    self.status = "cursor is not inside a Markdown table"
    return false
  end
  local ok = copy_text(text)
  self.status = ok and ("copied table as " .. label) or
    "clipboard is unavailable"
  return ok
end

function App:copy_table_json(objects)
  local text = self:notebook():table_json(objects)
  if text == nil then
    self.status = "cursor is not inside a Markdown table"
    return false
  end
  local ok = copy_text(text)
  self.status = ok and (objects and "copied table JSON objects" or
    "copied table JSON rows") or "clipboard is unavailable"
  return ok
end

function App:copy_table_html()
  local text = self:notebook():table_html()
  if text == nil then
    self.status = "cursor is not inside a Markdown table"
    return false
  end
  local ok = copy_text(text)
  self.status = ok and "copied table HTML" or "clipboard is unavailable"
  return ok
end

function App:copy_table_lua()
  local text = self:notebook():table_lua()
  if text == nil then
    self.status = "cursor is not inside a Markdown table"
    return false
  end
  local ok = copy_text(text)
  self.status = ok and "copied table Lua" or "clipboard is unavailable"
  return ok
end

function App:copy_table_list()
  local text = self:notebook():table_markdown_list()
  if text == nil then
    self.status = "cursor is not inside a Markdown table"
    return false
  end
  local ok = copy_text(text)
  self.status = ok and "copied table Markdown list" or
    "clipboard is unavailable"
  return ok
end

function App:copy_table_csv() return self:copy_table(",", "CSV") end
function App:copy_table_tsv() return self:copy_table("\t", "TSV") end

function App:sort_table_columns(descending)
  local changed = self:notebook():sort_table_columns(descending)
  self.status = changed and (descending and
    "sorted table columns descending" or "sorted table columns ascending") or
    "no table to sort"
end

function App:normalize_table()
  local changed = self:notebook():normalize_table()
  self.status = changed and "normalized table columns" or "no table to normalize"
end

function App:copy_notebook_markdown()
  local ok = copy_text(require("notebook.format").to_markdown(
    self:notebook()))
  self.status = ok and "copied notebook Markdown" or
    "clipboard is unavailable"
end

function App:copy_notebook_html()
  local notebook = self:notebook()
  local Format = require("notebook.format")
  local ok = copy_text(Format.to_html(notebook,
    Format.backlinks(self.notebooks, notebook:title())))
  self.status = ok and "copied notebook HTML" or "clipboard is unavailable"
end

function App:copy_notebook_code()
  local text = require("notebook.format").code_text(self:notebook())
  if text == "" then
    self.status = "no code cells to copy"
    return false
  end
  local ok = copy_text(text)
  self.status = ok and "copied notebook code" or "clipboard is unavailable"
  return ok
end

function App:export_text()
  local notebook = self:notebook()
  local safe = notebook.name:gsub("[^%w_.-]", "_"):gsub("%.luanb$", "")
  local path = "exports/" .. safe .. ".txt"
  pcall(lovr.filesystem.createDirectory, "exports")
  local ok, err = pcall(lovr.filesystem.write, path,
    require("notebook.format").to_text(notebook))
  self.status = ok and ("exported " .. path) or ("export failed: " ..
    tostring(err))
end

function App:export_code()
  local notebook = self:notebook()
  local safe = notebook.name:gsub("[^%w_.-]", "_"):gsub("%.luanb$", "")
  local path = "exports/" .. safe .. ".lua"
  local text = require("notebook.format").code_text(notebook)
  if text == "" then
    self.status = "no code cells to export"
    return false
  end
  pcall(lovr.filesystem.createDirectory, "exports")
  local ok, err = pcall(lovr.filesystem.write, path, text)
  self.status = ok and ("exported " .. path) or ("export failed: " ..
    tostring(err))
  return ok
end

function App:clear_outputs()
  self._run_all_position = nil
  for _, cell in ipairs(self:notebook().cells) do
    cell.output = ""
    cell.scene = nil
    cell.widgets = {}
    cell.error = nil
    cell.running = false
  end
  self.status = "cleared outputs"
end

function App:set_outputs_expanded(expanded)
  local changed = self:notebook():set_outputs_expanded(expanded)
  self.status = changed and
    (expanded and "expanded all long outputs" or "collapsed all long outputs") or
    (expanded and "no long outputs to expand" or "no long outputs to collapse")
end

function App:clear_cell_output()
  local notebook = self:notebook()
  local cell = notebook and notebook:selected()
  if cell == nil then
    self.status = "no cell to clear"
    return false
  end
  if cell.running then
    self.status = "cell is still running"
    return false
  end
  cell.output = ""
  cell.scene = nil
  cell.widgets = {}
  cell.error = nil
  cell.output_expanded = false
  self.status = "cleared output of cell " .. tostring(notebook.active)
  return true
end

function App:restart_notebook(notebook, index)
  if not self.supervisor.restart then return false end
  self.supervisor:restart(self:kernel_id(notebook))
  for request, target in pairs(self.pending) do
    if target.notebook == index then self.pending[request] = nil end
  end
  for _, cell in ipairs(notebook.cells) do cell.running = false end
  return true
end

function App:restart_kernel()
  self._run_all_position = nil
  if self:restart_notebook(self:notebook(), self.active) then
    self.status = "kernel restarted"
    return true
  end
  self.status = "kernel restart is unavailable for this backend"
  return false
end

function App:restart_all_kernels()
  self._run_all_position = nil
  local count = 0
  for index, notebook in ipairs(self.notebooks) do
    if self:restart_notebook(notebook, index) then count = count + 1 end
  end
  if count == 0 then
    self.status = "kernel restart is unavailable for this backend"
    return false
  end
  self.pending = {}
  self.status = string.format("restarted %d kernel(s)", count)
  return true
end

-- Restart first, then run every code cell in the restarted state.  The restart
-- is synchronous for every backend, so the first job always sees the new kernel.
function App:restart_and_run_all()
  if self:restart_kernel() then self:run_all() end
end

function App:copy_cell_source()
  local notebook = self:notebook()
  local cell = notebook and notebook:selected()
  if cell == nil then
    self.status = "no cell to copy"
    return false
  end
  local ok = pcall(function()
    lovr.system.setClipboardText(cell.source or "")
  end)
  if ok then
    self.status = "copied source of cell " .. tostring(notebook.active)
  else
    self.status = "clipboard is unavailable"
  end
  return ok
end

-- Copy captured text output, or the error text when the cell failed.  Scene
-- descriptions and widget state are live values, not clipboard text.
function App:copy_cell_output()
  local notebook = self:notebook()
  local cell = notebook and notebook:selected()
  if cell == nil then
    self.status = "no cell to copy"
    return false
  end
  local text = cell.output
  local kind = "output"
  if text == nil or text == "" then
    text = cell.error
    kind = "error"
  end
  if text == nil or text == "" then
    self.status = "cell " .. tostring(notebook.active) .. " has no text output"
    return false
  end
  local ok = pcall(function()
    lovr.system.setClipboardText(text)
  end)
  if ok then
    self.status = "copied " .. kind .. " of cell " .. tostring(notebook.active)
  else
    self.status = "clipboard is unavailable"
  end
  return ok
end

function App:goto_heading(delta)
  local notebook = self:notebook()
  local target = notebook:heading_relative(delta)
  if target == nil then
    self.status = delta > 0 and "no later heading" or "no earlier heading"
    return false
  end
  notebook:select(target)
  self.scroll_to_selected = true
  local heading = notebook.cells[target].source:gsub("^#+%s*", ""):gsub("\n.*$", "")
  self.status = "heading: " .. heading
  return true
end

function App:set_headings_collapsed(collapsed)
  local changed = self:notebook():set_headings_collapsed(collapsed)
  if changed then
    self.scroll_to_selected = true
    self.status = collapsed and "collapsed all headings" or "expanded all headings"
  else
    self.status = collapsed and "all headings are already collapsed" or
      "all headings are already expanded"
  end
  return changed
end

function App:open_title(title)
  for index, notebook in ipairs(self.notebooks) do
    if notebook:title() == title or notebook.name == title or
       notebook.name == title .. ".luanb" then
      self:set_tab(index)
      self.status = "opened " .. title
      return true
    end
  end
  self.status = "no notebook named " .. tostring(title)
  return false
end

function App:leave_inline_nvim()
  if not self.nvim_inline then return end
  self._nvim_hidden_cell = self:notebook():selected()
  self._nvim_pending_hide = self.nvim_session ~= nil
  self.show_nvim = false
  self.nvim_inline = false
  self.nvim_inline_original = nil
  self._nvim_undo_started = false
  self._nvim_sync_at = 0
  if self.ui then
    self.ui.vim_scope = "notebook"
    self.ui.vim_normal = true
    self.ui.vim_pending = nil
    self.ui.vim_text_object = nil
    self.ui.vim_pending_mark = nil
    self.ui.vim_pending_register = false
    self.ui.vim_command = nil
    self.ui.vim_search = nil
  end
  self.status = "left cell; edits applied live"
end

function App:sync_hidden_nvim()
  if not self._nvim_pending_hide then return end
  self._nvim_pending_hide = false
  local cell = self._nvim_hidden_cell
  self._nvim_hidden_cell = nil
  if cell == nil or self.nvim_session == nil or self.nvim_session.exited then
    return
  end
  local lines = self.nvim_session:get_lines(0.2)
  if lines == nil then return end
  local source = table.concat(lines, "\n")
  if source ~= cell.source then
    cell.source = source
    self:notebook().dirty = true
  end
end

function App:sync_inline_nvim()
  if not self.show_nvim or not self.nvim_inline or
     self.nvim_session == nil or self.nvim_session.exited then return end
  local now = lovr.timer.getTime()
  if now - (self._nvim_sync_at or 0) < 0.03 then return end
  self._nvim_sync_at = now
  local lines = self.nvim_session:get_lines()
  if lines == nil then return end
  local source = table.concat(lines, "\n")
  local cell = self:notebook():selected()
  if cell == nil then return end
  if source ~= cell.source then
    if not self._nvim_undo_started then
      self:notebook():push_undo("Neovim edit")
      self._nvim_undo_started = true
    end
    cell.source = source
    self:notebook().dirty = true
  end
  local cursor = self.nvim_session:request("nvim_win_get_cursor", { 0 })
  if type(cursor) == "table" and cursor[1] then
    local row = math.max(1, cursor[1])
    local col = math.max(0, cursor[2] or 0)
    local start = 1
    for _ = 1, row - 1 do
      local newline = source:find("\n", start, true)
      if newline == nil then break end
      start = newline + 1
    end
    cell.cursor = math.max(1, math.min(start + col, #source + 1))
  end
  if self.ui then
    self.ui.vim_scope = "cell"
    self.ui.vim_normal = self.nvim_session.grid.mode ~= "insert"
  end
end

function App:open_nvim()
  local cell = self:notebook():selected()
  if cell.kind ~= "code" and cell.kind ~= "markdown" then
    self.status = "Neovim editor is for code and markdown cells"
    return
  end
  self.nvim_inline_original = cell.source
  self._nvim_undo_started = false
  self._nvim_sync_at = 0
  self._nvim_pending_hide = false
  self._nvim_hidden_cell = nil
  self.nvim_delete_prompt = nil
  if self.ui then
    self.ui.vim_scope = "cell"
    self.ui.vim_normal = true
  end
  if self.nvim_session then
    self.nvim_session:input("<Esc>")
    self.nvim_session:update()
    local lines = {}
    for source_line in ((cell.source or "") .. "\n"):gmatch("(.-)\n") do
      lines[#lines + 1] = source_line
    end
    local loaded, load_error = self:load_nvim_buffer(lines,
      cell.kind == "markdown" and "markdown" or "lua", false)
    if not loaded then
      self:close_nvim(false)
      self.status = "Neovim reload failed: " .. tostring(load_error)
      return self:open_nvim()
    end
    self.show_nvim, self.nvim_notebook, self.nvim_inline = true, false, true
    self.status = "Neovim normal mode: i inserts, F10 applies"
    return
  end
  local path = os.tmpname() .. (cell.kind == "markdown" and ".md" or ".lua")
  local handle = io.open(path, "wb")
  if handle == nil then self.status = "cannot create nvim buffer"; return end
  handle:write(cell.source or "")
  handle:close()
  os.execute("chmod 600 '" .. path .. "'")
  local ok, session = pcall(require("notebook.nvim.session").new, {
    cols = 100, rows = 30, file = path,
    background = require("ui.theme").mode,
    clean = os.getenv("LUANB_NVIM_CLEAN") ~= "0",
  })
  if not ok then
    os.remove(path)
    self.status = "nvim failed: " .. tostring(session)
    return
  end
  local ready = pcall(function()
    for _ = 1, 150 do
      session:update()
      if session.grid:line(0):find("%S") then break end
      os.execute("sleep 0.02")
    end
    session:input("<Esc>")
    for _ = 1, 5 do session:update(); os.execute("sleep 0.01") end
  end)
  if not ready then
    pcall(function() session:close() end)
    os.remove(path)
    self.status = "nvim failed to become ready"
    return
  end
  local view_ok, view = pcall(require("ui.nvim").new, session,
    self.nvim_font or self.font)
  if not view_ok then
    pcall(function() session:close() end)
    os.remove(path)
    self.status = "nvim view failed: " .. tostring(view)
    return
  end
  self.nvim_session = session
  self.nvim_view = view
  self.nvim_path = path
  self.show_nvim = true
  self.nvim_inline = true
  self.status = "Neovim normal mode: i inserts, F10 applies"
end

function App:load_nvim_buffer(lines, filetype, insert, cursor_row)
  local session = self.nvim_session
  if session == nil then return false end
  pcall(function()
    session:input("<Esc>")
    session:update()
  end)
  session:command("enew!")
  local ok, err = session:set_lines(lines, cursor_row or 1)
  if not ok then return nil, err end
  session:command("set filetype=" .. filetype)
  -- A reused buffer should not carry the previous cell's undo history.
  session:command("set undolevels=-1")
  session:command("set undolevels=1000")
  if insert ~= false then session:input("i") end
  return true
end

function App:close_nvim(save, keep, options)
  if self.nvim_session == nil then return end
  options = options or {}
  local was_inline = self.nvim_inline
  local original = self.nvim_inline_original
  local session = self.nvim_session
  local cursor_row, cursor_col = 0, 0
  if session.grid then
    cursor_row = math.max(0, session.grid.cursor.row or 0)
    cursor_col = math.max(0, session.grid.cursor.col or 0)
  end
  if not save and was_inline and original ~= nil then
    local cell = self:notebook():selected()
    if cell then
      cell.source = original
      cell.cursor = math.max(1, math.min(cell.cursor or 1, #original + 1))
      self:notebook().dirty = true
    end
  end
  local lines
  if save then
    -- Flush typeahead before reading the buffer.
    pcall(function()
      session:input("<Esc>")
      session:update()
    end)
    local ok, value, err = pcall(function() return session:get_lines() end)
    if not ok then
      self.status = "Neovim save failed: " .. tostring(value)
      return false
    end
    lines = value
    if lines == nil or #lines == 0 then
      self.status = "Neovim save failed: " .. tostring(err or "empty buffer")
      return false
    end
    local cursor_ok, cursor = pcall(function()
      return session:request("nvim_win_get_cursor", { 0 })
    end)
    if cursor_ok and type(cursor) == "table" then
      cursor_row = math.max(0, (cursor[1] or 1) - 1)
      cursor_col = math.max(0, cursor[2] or cursor_col)
    end
  end

  local applied = false
  if save and lines then
    if self.nvim_notebook then
      local notebook = self:notebook()
      local plan, plan_error = NvimBuffer.plan(notebook.cells, lines)
      if plan == nil then
        self.status = "Neovim save failed: " .. tostring(plan_error)
        return false
      end
      if #plan.missing > 0 and not options.delete_missing then
        self.nvim_delete_prompt = {
          missing = plan.missing,
          old_count = plan.old_count,
          previews = NvimBuffer.missing_previews(notebook.cells,
            plan.missing, 58),
        }
        self.status = string.format(
          "Neovim markers omit %d cell(s); Enter/y deletes, Esc/n cancels",
          #plan.missing)
        return false
      end
      local summary, apply_error = NvimBuffer.apply(notebook, plan, {
        delete_missing = options.delete_missing,
        label = "Neovim notebook edit",
      })
      if summary == nil then
        self.status = "Neovim save failed: " .. tostring(apply_error)
        return false
      end
      self.nvim_delete_prompt = nil
      applied = true
      if summary.deleted > 0 then
        self.status = string.format(
          "deleted %d Neovim cell(s); F6 writes the file", summary.deleted)
      elseif summary.added > 0 then
        self.status = "added " .. summary.added ..
          " Neovim cell(s); F6 writes the file"
      elseif summary.changed then
        self.status = "applied Neovim changes; F6 writes the file"
      else
        self.status = "no Neovim changes; F6 writes the file"
      end
    else
      local source = table.concat(lines, "\n")
      local cell = self:notebook():selected()
      if cell.source ~= source then
        self:notebook():push_undo("Neovim edit")
        cell.source = source
        self:notebook().dirty = true
      end
      local line_start = 1
      for _ = 1, cursor_row do
        local newline = source:find("\n", line_start, true)
        if newline == nil then break end
        line_start = newline + 1
      end
      cell.cursor = math.max(1, math.min(line_start + cursor_col,
        #source + 1))
      applied = true
      self.status = "applied Neovim changes; F6 writes the file"
    end
  end

  if not keep then
    pcall(function() session:close() end)
    if self.nvim_path then os.remove(self.nvim_path); self.nvim_path = nil end
    self.nvim_session, self.nvim_view = nil, nil
  end
  self.show_nvim = false
  if save and not applied then self.status = "Neovim discarded" end
  self.nvim_notebook = false
  self.nvim_inline = false
  self.nvim_inline_original = nil
  self.nvim_delete_prompt = nil
  self._nvim_undo_started = false
  self._nvim_sync_at = 0
  self._nvim_pending_hide = false
  self._nvim_hidden_cell = nil
  self.nvim_cells = {}
  self.nvim_cell_rows = {}
  if self.ui then
    self.ui.vim_scope = "notebook"
    self.ui.vim_normal = true
    self.ui.vim_pending = nil
    self.ui.vim_text_object = nil
    self.ui.vim_pending_mark = nil
    self.ui.vim_pending_register = false
    self.ui.vim_command = nil
    self.ui.vim_search = nil
  end
  return true
end

function App:hide_nvim(save, options)
  return self:close_nvim(save, true, options)
end

function App:confirm_nvim_deletion()
  if self.nvim_delete_prompt == nil then return false end
  self.nvim_delete_prompt = nil
  return self:hide_nvim(true, { delete_missing = true })
end

function App:cancel_nvim_deletion()
  if self.nvim_delete_prompt == nil then return false end
  self.nvim_delete_prompt = nil
  self.status = "Neovim save cancelled; buffer kept"
  return true
end

function App:notebook_cell_at_cursor()
  local index = self:notebook().active
  if self.nvim_session == nil then return index end
  local row = (self.nvim_session.grid.cursor.row or 0) + 1
  pcall(function()
    self.nvim_session:input("<Esc>")
    self.nvim_session:update()
    local cursor = self.nvim_session:request("nvim_win_get_cursor", { 0 })
    if type(cursor) == "table" and cursor[1] then
      row = cursor[1] + 1
    end
  end)
  for _, entry in ipairs(self.nvim_cell_rows or {}) do
    if entry.row <= row then index = entry.index end
  end
  return index
end

function App:run_nvim_cell()
  if self.nvim_session == nil then return end
  local index = self:notebook_cell_at_cursor()
  if self:hide_nvim(true) == false then return end
  self:notebook():select(index)
  self.scroll_to_selected = true
  if self:notebook():selected().kind == "code" then
    self:run()
  else
    self.status = "markdown cell selected; not executed"
  end
end

function App:open_nvim_notebook()
  local notebook = self:notebook()
  self.nvim_delete_prompt = nil
  local lines, rows = NvimBuffer.encode(notebook.cells)
  local cells = {}
  for _, entry in ipairs(rows) do cells[entry.index] = true end
  if #lines == 0 then self.status = "notebook has no code cells"; return end
  if self.nvim_session then
    self.nvim_session:input("<Esc>")
    self.nvim_session:update()
    local target_row = 1
    for _, entry in ipairs(rows) do
      if entry.index == notebook.active then target_row = entry.row + 1 end
    end
    local loaded, load_error = self:load_nvim_buffer(lines, "lua", false,
      target_row)
    if not loaded then
      self:close_nvim(false)
      self.status = "Neovim reload failed: " .. tostring(load_error)
      return self:open_nvim_notebook()
    end
    self.nvim_cells, self.nvim_cell_rows = cells, rows
    self.show_nvim, self.nvim_notebook, self.nvim_inline = true, true, false
    self.status = "Neovim notebook (warm): F10 save, F5 run"
    return
  end
  local path = os.tmpname() .. ".lua"
  local handle = io.open(path, "wb")
  if handle == nil then self.status = "cannot create notebook buffer"; return end
  handle:write(table.concat(lines, "\n"))
  handle:close()
  os.execute("chmod 600 '" .. path .. "'")
  local ok, session = pcall(require("notebook.nvim.session").new, {
    cols = 100, rows = 30, file = path,
    background = require("ui.theme").mode,
    clean = os.getenv("LUANB_NVIM_CLEAN") ~= "0",
  })
  if not ok then
    os.remove(path); self.status = "nvim failed: " .. tostring(session); return
  end
  local target_row = 1
  for _, entry in ipairs(rows) do
    if entry.index == notebook.active then target_row = entry.row + 1 end
  end
  local ready = pcall(function()
    for _ = 1, 150 do
      session:update()
      if session.grid:line(0):find("%S") then break end
      os.execute("sleep 0.02")
    end
    session:request("nvim_win_set_cursor", { 0, { target_row, 0 } })
  end)
  if not ready then
    pcall(function() session:close() end)
    os.remove(path)
    self.status = "nvim failed to become ready"
    return
  end
  local view_ok, view = pcall(require("ui.nvim").new, session,
    self.nvim_font or self.font)
  if not view_ok then
    pcall(function() session:close() end)
    os.remove(path)
    self.status = "nvim view failed: " .. tostring(view)
    return
  end
  self.nvim_session, self.nvim_cells = session, cells
  self.nvim_cell_rows = rows
  self.nvim_view = view
  self.nvim_path, self.nvim_notebook, self.show_nvim = path, true, true
  self.nvim_inline = false
  self.status = "Neovim notebook (normal mode): i to edit, F10 save, F5 run"
end

function App:save_notebook(notebook)
  local ok, path, absolute
  if notebook._path and not notebook._path:match("^notebooks/") then
    ok, path = pcall(Format.save_path, notebook, notebook._path)
    absolute = path
  else
    ok, path, absolute = pcall(Format.save, notebook)
  end
  if not ok or path == nil then
    return false, tostring(path or absolute or "write failed")
  end
  notebook.dirty = false
  Format.remove_autosave(notebook)
  return true, absolute or path
end

function App:save()
  local ok, path = self:save_notebook(self:notebook())
  self.status = ok and ("saved " .. tostring(path)) or
    ("save failed: " .. tostring(path))
end

function App:save_all()
  local saved, failed = 0, 0
  local last_path
  for _, notebook in ipairs(self.notebooks) do
    if notebook.dirty then
      local ok, path = self:save_notebook(notebook)
      if ok then
        saved = saved + 1
        last_path = path
      else
        failed = failed + 1
      end
    end
  end
  if saved == 0 and failed == 0 then
    self.status = "no unsaved notebooks"
  elseif failed > 0 then
    self.status = string.format("saved %d notebook(s); %d failed", saved,
      failed)
  else
    self.status = string.format("saved %d notebook(s) (%s)", saved,
      tostring(last_path))
  end
end

function App:save_as()
  local dialog = require("notebook.native_dialog")
  local target, err = dialog.save(self:notebook().name .. ".luanb")
  if target == nil then
    self.status = "save as: " .. tostring(err)
    return
  end
  local ok, saved = pcall(Format.save_path, self:notebook(), target)
  self.status = ok and ("saved " .. tostring(saved)) or
    ("save as failed: " .. tostring(saved))
end

function App:open_dialog()
  local dialog = require("notebook.native_dialog")
  local target, err = dialog.open()
  if target == nil then
    self.status = "open: " .. tostring(err)
    return
  end
  self:open_path(target)
end

function App:load()
  local ok, loaded, err = pcall(Format.load, self:notebook().name)
  if not ok then
    self.status = "load failed: " .. tostring(loaded)
    return
  end
  if loaded == nil then
    self.status = "load failed: " .. tostring(err)
    return
  end
  local old = self:notebook()
  if self.supervisor and self.supervisor.stop then
    self.supervisor:stop(self:kernel_id(old))
  end
  self.kernel_keys[old] = nil
  loaded._path = old._path
  self.notebooks[self.active] = loaded
  self.supervisor:open(self:kernel_id(loaded))
  self.scroll = 0
  self.status = "loaded " .. loaded.name
end

function App:update()
  if self.show_nvim then
    if self.nvim_view then self.nvim_view:update() end
    if self.nvim_inline then self:sync_inline_nvim() end
    if self.nvim_session and self.nvim_session.exited then
      self:close_nvim(false)
      self.status = "Neovim exited unexpectedly"
    end
  elseif self.ui then
    self.ui:update()
  end
  self.supervisor:poll()
  if not self.show_nvim then self:sync_hidden_nvim() end
  self:autosave_tick()
  if self.screenshot_readback and self.screenshot_readback:isComplete() then
    local image = self.screenshot_readback:getImage()
    self.screenshot_readback = nil
    if image and image:getFormat() == "rgba8" then
      local blob = image:encode()
      lovr.filesystem.createDirectory("screenshots")
      local path = "screenshots/notebook-" .. tostring(os.time()) .. ".png"
      lovr.filesystem.write(path, blob:getString())
      self.last_screenshot = path
      self.status = "screenshot " .. path
      print("SCREENSHOT=" .. path)
      if self.qa_screenshot then lovr.event.quit() end
    end
  end
  if self.qa_screenshot and not self.screenshot_requested and
     not self.screenshot_readback and
     lovr.timer.getTime() > (self.qa_screenshot_after or 3) then
    local cell = self:notebook().cells[self:notebook().active]
    if cell == nil or not cell.running then self.screenshot_requested = true end
  end
  if self.screenshot_readback and self.screenshot_readback:isComplete() then
    local image = self.screenshot_readback:getImage()
    self.screenshot_readback = nil
    if image and image:getFormat() == "rgba8" then
      local blob = image:encode()
      lovr.filesystem.createDirectory("screenshots")
      local path = "screenshots/notebook-" .. tostring(os.time()) .. ".png"
      lovr.filesystem.write(path, blob:getString())
      self.status = "screenshot " .. path
      print("SCREENSHOT=" .. path)
      if self.qa_screenshot then lovr.event.quit() end
    end
  end
  local active_cell = self:notebook().cells[self:notebook().active]
  if self.qa_screenshot and not self.screenshot_requested and
     not self.screenshot_readback and
     lovr.timer.getTime() > (self.qa_screenshot_after or 3) and
     (active_cell == nil or not active_cell.running) then
    self.screenshot_requested = true
  end
  if os.getenv("LUANB_LSP_SMOKE") and self.lsp_ready and
     not self.lsp_smoke_done then
    self.lsp_smoke_done = true
    print("SMOKE_LSP=ready")
    lovr.event.quit()
  end
  if self.lsp and self.lsp_out then
    while true do
      local bytes = self.lsp_out:pop(false)
      if bytes == nil then break end
      local messages = require("notebook.lsp.framing").new_decoder():feed(bytes)
      for _, message in ipairs(messages) do self.lsp:handle(message) end
    end
    self.lsp:sync(self:notebook(), "notebooks/" .. self:notebook().name)
  end
  if self.qa_complete and self.ui.width and not self.qa_completion_opened then
    self.qa_completion_opened = true
    self.ui:open_completion()
  end
  if self.smoke_watch then
    local elapsed = lovr.timer.getTime() - self.smoke_watch_started
    if elapsed > 1 and not self.smoke_watch_touched then
      self.smoke_watch_touched = true
      os.execute("cp extensions/cube.lua /tmp/luanb-cube-watch.bak && " ..
        "printf '\n-- watch probe\n' >> extensions/cube.lua")
    elseif self.smoke_watch_touched and self.last_reload == "cube" then
      print("SMOKE_WATCH=ok")
      self.smoke_watch = false
      lovr.event.quit()
    elseif elapsed > 6 then
      print("SMOKE_WATCH=timeout")
      self.smoke_watch = false
      lovr.event.quit()
    end
  end
  local now = lovr.timer.getTime()
  for request, target in pairs(self.pending) do
    if now - (target.started or now) > 8 then
      self.pending[request] = nil
      local notebook = self.notebooks[target.notebook]
      local cell = notebook and notebook.cells[target.cell]
      if cell then
        cell.running = false
        cell.error = "kernel did not answer (timeout)"
      end
      if self.supervisor.restart then
        self.supervisor:restart(self:kernel_id(notebook))
        self.status = "kernel restarted after timeout in " .. cell_label(target.cell)
      else
        self.status = "kernel timeout in " .. cell_label(target.cell)
      end
    end
  end
end

function lovr.load()
  local app = App:new(Notebook.demo())
  local target_paths = {}
  if arg then
    for _, value in ipairs(arg) do
      if type(value) == "string" and not value:match("^%-") and
          value:match("%.luanb$") then
        target_paths[#target_paths + 1] = value
      end
    end
  end
  app.font = lovr.graphics.newFont(18)
  local nvim_font_ok, nvim_font = pcall(lovr.graphics.newFont,
    "assets/DejaVuSansMono.ttf", 18)
  app.nvim_font = nvim_font_ok and nvim_font or app.font
  app.font:setPixelDensity(1)
  app.title_font = lovr.graphics.newFont(22)
  app.math_font = lovr.graphics.newFont("assets/DejaVuSans.ttf", 18)
  app.math_font:setPixelDensity(1)
  app.math_bold = lovr.graphics.newFont("assets/DejaVuSans-Bold.ttf", 18)
  app.math_bold:setPixelDensity(1)
  app.math_italic = lovr.graphics.newFont("assets/DejaVuSans-Oblique.ttf", 18)
  app.math_italic:setPixelDensity(1)
  app.title_font:setPixelDensity(1)
  app.ui = UI.new(app)
  Theme.load()
  local nvim_ok, nvim_default = pcall(lovr.filesystem.read, "nvim_default.txt")
  if nvim_ok and nvim_default then
    app.nvim_default = nvim_default:find("1") ~= nil
  else
    local ok, NvimSession = pcall(require, "notebook.nvim.session")
    app.nvim_default = ok and NvimSession.available("nvim")
  end
  if os.getenv("LUANB_QA_THEME") then Theme.set(os.getenv("LUANB_QA_THEME")) end
  if os.getenv("LUANB_QA_HELP") then app.ui.show_help = true end
  if os.getenv("LUANB_QA_CELL_SCOPE") then
    app.ui.vim_scope = os.getenv("LUANB_QA_LASTJ") == "notebook" and "notebook" or "cell"
    app.ui.vim_normal = true
  end
  if os.getenv("LUANB_QA_UI_SCALE") then
    app:set_ui_scale(tonumber(os.getenv("LUANB_QA_UI_SCALE")), false)
  end
  if os.getenv("LUANB_QA_PALETTE") then app.ui.show_palette = true end
  if os.getenv("LUANB_QA_OUTLINE") then app.ui.show_outline = true end
  if os.getenv("LUANB_QA_TAGS") then app.ui.show_tags = true end
  if os.getenv("LUANB_QA_TIMING") then app.ui.show_timing = true end
  if os.getenv("LUANB_QA_STATS") then app.ui:open_stats() end
  if os.getenv("LUANB_QA_OUTPUT") then
    local target = tonumber(os.getenv("LUANB_QA_CELL") or "") or
      app:notebook().active
    local cell = app:notebook().cells[target] or app:notebook():selected()
    local lines = {}
    for index = 1, 12 do
      lines[index] = string.format("QA output line %02d", index)
    end
    cell.output = table.concat(lines, "\n")
    cell.output_expanded = os.getenv("LUANB_QA_OUTPUT") == "expanded"
  end
  if os.getenv("LUANB_QA_HISTORY") then
    local notebook = app:notebook()
    notebook.cells[notebook.active].source = ""
    notebook.cells[notebook.active].cursor = 1
    notebook:reset_history()
    notebook:insert("a")
    notebook:undo()
    notebook:insert("b")
    notebook:flush_history()
    app.ui:open_history()
  end
  app:open_all_kernels()
  local loaded, errors = Extensions.discover()
  local user_loaded, user_errors = Extensions.discover_user()
  Extensions.load_preferences()
  app.status = string.format("%d kernels, %d extensions, %d user",
    #app.notebooks, 1 + #loaded, #user_loaded)
  if #errors + #user_errors > 0 then
    app.status = app.status .. "; " ..
      (#errors + #user_errors) .. " extension error(s)"
  end
  for _, target_path in ipairs(target_paths) do
    app:open_path(target_path)
  end
  if #target_paths == 0 then app:restore_session() end
  if Runtime.has_native_filesystem() then lovr.filesystem.watch() end
  _G.app = app
  if os.getenv("LUANB_SMOKE_ZOOM") then
    app:set_ui_scale(1.2, false)
    local increased = app.ui_scale
    app:set_ui_scale(0.8, false)
    local decreased = app.ui_scale
    app:set_ui_scale(1, false)
    print("SMOKE_ZOOM=" .. increased .. ":" .. decreased .. ":" ..
      app.ui_scale)
    lovr.event.quit()
  elseif os.getenv("LUANB_SMOKE_SCOPE") then
    local notebook = app:notebook()
    app.ui.vim_scope = "notebook"
    app.ui.vim_normal = true
    app.ui:keypressed("j")
    local cell_after_j = notebook.active
    app.ui:keypressed("i")
    local after_i = app.ui.vim_scope
    app.ui:keypressed("i")
    local after_ii = app.ui.vim_scope .. ":" .. tostring(app.ui.vim_normal)
    app.ui:keypressed("escape")
    local after_escape = app.ui.vim_scope
    app.ui:keypressed("escape")
    local after_escape2 = app.ui.vim_scope
    print("SMOKE_SCOPE=" .. cell_after_j .. ":" .. after_i .. ":" ..
      after_ii .. ":" .. after_escape .. ":" .. after_escape2)
    lovr.event.quit()
  elseif os.getenv("LUANB_SMOKE_PRUN") then
    app:notebook():select(2)
    app.ui.vim_normal = true
    app.ui.focused_output_cell = 2
    app.ui:keypressed("p")
    print("SMOKE_PRUN=" .. tostring(app:notebook().cells[2].running) .. ":" ..
      tostring(app:notebook().active) .. ":" ..
      tostring(app.ui.vim_normal) .. ":" ..
      tostring(app.ui.focused_output_cell == 2))
    lovr.event.quit()
  elseif os.getenv("LUANB_SMOKE_PRUNNEXT") then
    app:notebook():select(2)
    app:run_next()
    print("SMOKE_PRUNNEXT=" .. tostring(app:notebook().active))
    lovr.event.quit()
  elseif os.getenv("LUANB_SMOKE_CELLKEYS") then
    app.ui.vim_scope = "notebook"
    app.ui.vim_normal = true
    app:notebook():select(2)
    app.ui:keypressed("b")
    local below = app:notebook().active
    app.ui:keypressed("a")
    local above = app:notebook().active
    app.ui:keypressed("M")
    local markdown = app:notebook():selected().kind
    print("SMOKE_CELLKEYS=" .. below .. ":" .. above .. ":" .. markdown)
    lovr.event.quit()
  elseif os.getenv("LUANB_SMOKE_HELP") then
    app.ui.vim_normal = true
    app.ui:keypressed("?")
    print("SMOKE_HELP=" .. tostring(app.ui.show_help))
    lovr.event.quit()
  elseif os.getenv("LUANB_SMOKE_STATS") then
    app.ui:open_stats()
    local values = app.ui.stats.values
    app.ui:keypressed("escape")
    print("SMOKE_STATS=" .. values.cells .. ":" .. values.lines .. ":" ..
      tostring(app.ui.show_stats))
    lovr.event.quit()
  elseif os.getenv("LUANB_SMOKE_GLOBAL_FIND") then
    app.ui:open_global_find()
    app.ui:textinput("Second kernel")
    local target
    for _, result in ipairs(app.ui.global_find_results) do
      if result.notebook == 2 then target = result; break end
    end
    local total = app.ui.global_find_total
    if target then app.ui:open_global_result(target) end
    print(string.format("SMOKE_GLOBAL_FIND=%s:%d:%d:%s:%s",
      tostring(target ~= nil), total, app.active,
      tostring(not app.ui.show_global_find),
      tostring(app:notebook().cells[app:notebook().active] ~= nil)))
    lovr.event.quit()
  elseif os.getenv("LUANB_SMOKE_CLOSE") then
    local before = #app.notebooks
    local first = app:notebook()
    local old_id = app:kernel_id(first)
    first.dirty = true
    app.ui:request_close()
    local prompted = app.ui.close_prompt ~= nil
    app.ui.close_prompt = nil
    local guarded = app:close_notebook(app.active)
    local closed = app:close_notebook(app.active, true)
    local remaining = app:notebook()
    local kernel_ok = app.supervisor.kernels[app:kernel_id(remaining)] ~= nil
    local old_gone = app.supervisor.kernels[old_id] == nil
    app.ui:keypressed("t", { ctrl = true, alt = true })
    local reopened = #app.notebooks == before and
      app:notebook().name == first.name
    local reopen_kernel =
      app.supervisor.kernels[app:kernel_id(app:notebook())] ~= nil
    local after_reopen = #app.notebooks
    local other_before = after_reopen
    local closed_others, kept_others = app:close_other_notebooks()
    local others_ok = closed_others == other_before - 1 and kept_others == 0
    print(string.format("SMOKE_CLOSE=%d:%d:%s:%s:%s:%s:%s:%s:%s:%s:%s:%d", before,
      after_reopen, tostring(prompted), tostring(guarded),
      tostring(closed), tostring(kernel_ok), tostring(old_gone),
      tostring(reopened), tostring(reopen_kernel), tostring(others_ok),
      tostring(kept_others), closed_others))
    lovr.event.quit()
  elseif os.getenv("LUANB_SMOKE_OUTPUT") then
    local cell = app:notebook():selected()
    local lines = {}
    for index = 1, 12 do lines[index] = "line " .. index end
    cell.output = table.concat(lines, "\n")
    local shown, total = Notebook.output_lines_shown(cell)
    local expanded = app:notebook():toggle_output(app:notebook().active)
    local expanded_shown = Notebook.output_lines_shown(cell)
    print("SMOKE_OUTPUT=" .. shown .. ":" .. total .. ":" ..
      tostring(expanded) .. ":" .. expanded_shown)
    lovr.event.quit()
  elseif os.getenv("LUANB_SMOKE_FKEYS") then
    app.ui:keypressed("f1")
    local palette = app.ui.show_palette
    app.ui:keypressed("f1")
    app.ui:keypressed("f2")
    local tree = app.ui.show_tree
    app.ui:keypressed("f2")
    app.ui:keypressed("f3")
    local vim = app.vim_mode
    app.ui:keypressed("f3")
    app.ui:keypressed("f4")
    local zen = app.ui.zen_mode
    app.ui:keypressed("f4")
    app.ui:keypressed("f10")
    local extensions = app.ui.show_extensions
    app.ui:keypressed("f10")
    app.ui:keypressed("f11")
    local outline = app.ui.show_outline
    app.ui:keypressed("f11")
    app.ui:keypressed("f12")
    local help = app.ui.show_help
    print("SMOKE_FKEYS=" .. tostring(palette) .. ":" .. tostring(tree) ..
      ":" .. tostring(not vim) .. ":" .. tostring(zen) .. ":" ..
      tostring(extensions) .. ":" .. tostring(outline) .. ":" ..
      tostring(help))
    lovr.event.quit()
  elseif os.getenv("LUANB_SMOKE_GUNDO") then
    local notebook = app:notebook()
    notebook.cells[1].source = ""
    notebook.cells[1].cursor = 1
    notebook:reset_history()
    notebook:insert("a")
    app.ui.vim_normal = true
    app.ui:keypressed("g")
    app.ui:keypressed("-")
    local undone = notebook.cells[1].source
    app.ui:keypressed("g")
    app.ui:keypressed("+")
    print("SMOKE_GUNDO=" .. tostring(undone == "") .. ":" ..
      notebook.cells[1].source)
    lovr.event.quit()
  elseif os.getenv("LUANB_SMOKE_TYPECOMP") then
    local cell = app:notebook():selected()
    cell.source = 'local config = { name = "x", count = 1 }\nconfig.'
    cell.cursor = #cell.source + 1
    app.ui:open_completion()
    local items = app.ui.completion and app.ui.completion.items or {}
    table.sort(items)
    print("SMOKE_TYPECOMP=" .. table.concat(items, ","))
    lovr.event.quit()
  elseif os.getenv("LUANB_SMOKE_UNDOTREE") then
    app:notebook().cells[1].source = ""
    app:notebook().cells[1].cursor = 1
    app:notebook():reset_history()
    app:notebook():insert("a")
    app:notebook():undo()
    app:notebook():insert("b")
    app:notebook():flush_history()
    local nodes = app:notebook():history_nodes_flat()
    app:notebook():undo()
    app:notebook():redo()
    print("SMOKE_UNDOTREE=" .. #nodes .. ":" ..
      app:notebook():selected().source)
    lovr.event.quit()
  elseif os.getenv("LUANB_SMOKE_VIMOBJ") then
    app.ui.vim_normal = true
    local cell = app:notebook():selected()
    cell.source = 'print("hello")'
    cell.cursor = 8
    app.ui:keypressed("d")
    app.ui:keypressed("i")
    app.ui:keypressed('"')
    print("SMOKE_VIMOBJ=" .. cell.source)
    lovr.event.quit()
  elseif os.getenv("LUANB_SMOKE_CELLOPS") then
    app:notebook():select(2)
    app:add_cell("markdown")
    local markdown = app:notebook():selected().kind
    app:set_cell_kind("code")
    local code = app:notebook():selected().kind
    app:add_cell_above("markdown")
    local above = app:notebook().cells[2].kind
    app:delete_cell()
    print("SMOKE_CELLOPS=" .. markdown .. ":" .. code .. ":" .. above ..
      ":" .. #app:notebook().cells)
    lovr.event.quit()
  elseif os.getenv("LUANB_SMOKE_ADDN") then
    app:notebook():select(2)
    app:add_cell()
    print("SMOKE_ADDN=" .. #app:notebook().cells .. ":" ..
      app:notebook().active)
    lovr.event.quit()
  elseif os.getenv("LUANB_SMOKE_VIMEDGE") then
    app.ui.vim_normal = true
    app.ui:keypressed("m")
    app.ui:keypressed("a")
    app.ui:keypressed("j")
    app.ui:keypressed("'")
    app.ui:keypressed("a")
    local cell = app:notebook():selected()
    cell.source = "abc"
    cell.cursor = 4
    app.ui:keypressed("x")
    app.ui:keypressed(".")
    print("SMOKE_VIMEDGE=" .. tostring(app:notebook().active) .. ":" ..
      cell.source)
    lovr.event.quit()
  elseif os.getenv("LUANB_SMOKE_NBSUB") then
    local notebook = app:notebook()
    notebook.cells[1].source = "local old = 1"
    notebook.cells[2].source = "print(old)"
    app.ui:run_vim_command("%s/old/new/g")
    print("SMOKE_NBSUB=" .. notebook.cells[1].source .. "|" ..
      notebook.cells[2].source)
    lovr.event.quit()
  elseif os.getenv("LUANB_SMOKE_VIMREC") then
    app.ui.vim_normal = true
    app.ui:keypressed("q")
    app.ui:keypressed("j")
    app.ui:keypressed("q")
    app.ui:keypressed("@")
    print("SMOKE_VIMREC=" .. tostring(app:notebook().active))
    lovr.event.quit()
  elseif os.getenv("LUANB_SMOKE_SUBST") then
    local cell = app:notebook():selected()
    cell.source = "hello hello"
    cell.cursor = #cell.source + 1
    app.ui.vim_normal = true
    app.ui:run_vim_command("s/hello/hi/g")
    print("SMOKE_SUBST=" .. cell.source)
    lovr.event.quit()
  elseif os.getenv("LUANB_SMOKE_VIMSEARCH") then
    app.ui.vim_normal = true
    app.ui:keypressed("/")
    app.ui:textinput("grid")
    app.ui:keypressed("return")
    print("SMOKE_VIMSEARCH=" .. tostring(app.status))
    lovr.event.quit()
  elseif os.getenv("LUANB_SMOKE_VIMCMD") then
    app.ui.vim_normal = true
    app.ui:keypressed(":")
    app.ui:textinput("w")
    app.ui:keypressed("return")
    print("SMOKE_VIMCMD=" .. tostring(app.status))
    lovr.event.quit()
  elseif os.getenv("LUANB_SMOKE_TYPE") then
    app.ui.vim_normal = false
    app.ui:textinput("X")
    local typed = app:notebook():selected().source:match("X$") ~= nil
    app.ui:keypressed("backspace")
    local removed = app:notebook():selected().source:match("X$") == nil
    print("SMOKE_TYPE=" .. tostring(typed and removed))
    lovr.event.quit()
  elseif os.getenv("LUANB_SMOKE_FOLDER") then
    local path, err = Format.create_folder("folder-smoke")
    print("SMOKE_FOLDER=" .. tostring(path) .. " err=" .. tostring(err))
    os.remove(lovr.filesystem.getSaveDirectory() .. "/" .. tostring(path))
    lovr.event.quit()
  elseif os.getenv("LUANB_SMOKE_RENAME") then
    app:new_notebook()
    local old = app:notebook()._path
    app:rename_notebook(old, "renamed-smoke")
    local new = app:notebook().name
    print("SMOKE_RENAME=" .. old .. "->" .. new)
    app:delete_notebook(app:notebook()._path)
    lovr.event.quit()
  elseif os.getenv("LUANB_SMOKE_TABS") then
    local base = app:notebook()
    app:new_notebook()
    local second_path = app:notebook()._path
    local numbered = app:activate_tab_number(2) and app.active == 2
    local moved_tab = app:notebook()
    local moved = app:move_tab(1) and app.active == 3 and
      app.notebooks[3] == moved_tab
    app:activate_tab_number(2)
    local closed_right, kept_right = app:close_tabs_side("right")
    local right_ok = closed_right == 1 and kept_right == 0
    local closed_left, kept_left = app:close_tabs_side("left")
    local left_ok = closed_left == 1 and kept_left == 0
    if second_path then app:delete_notebook(second_path) end
    print(string.format("SMOKE_TABS=%s:%s:%s:%s", tostring(numbered),
      tostring(moved), tostring(right_ok), tostring(left_ok)))
    lovr.event.quit()
  elseif os.getenv("LUANB_SMOKE_EXPORT_TEXT") then
    local notebook = app:notebook()
    local safe = notebook.name:gsub("[^%w_.-]", "_"):gsub("%.luanb$", "")
    app:export_text()
    local text = lovr.filesystem.read("exports/" .. safe .. ".txt")
    app:export_code()
    local code = lovr.filesystem.read("exports/" .. safe .. ".lua")
    print("SMOKE_EXPORT_TEXT=" .. tostring(text ~= nil) .. ":" ..
      tostring(code ~= nil))
    lovr.event.quit()
  elseif os.getenv("LUANB_SMOKE_EXPORT_OUTPUT") then
    local notebook = app:notebook()
    local cell = notebook:selected()
    local safe = notebook.name:gsub("[^%w_.-]", "_"):gsub("%.luanb$", "")
    cell.output = "smoke output"
    app:export_cell_output()
    local one = lovr.filesystem.read(string.format("exports/%s-cell-%d.txt",
      safe, notebook.active))
    app:export_all_outputs()
    local all = lovr.filesystem.read("exports/" .. safe .. "-outputs.txt")
    cell.scene = { type = "smoke", series = {} }
    app:export_scene_json()
    local scene = lovr.filesystem.read(string.format("exports/%s-cell-%d.json",
      safe, notebook.active))
    print("SMOKE_EXPORT_OUTPUT=" .. tostring(one == "smoke output") .. ":" ..
      tostring(all ~= nil) .. ":" .. tostring(scene ~= nil))
    lovr.event.quit()
  elseif os.getenv("LUANB_SMOKE_PATHS") then
    local save_path = "/tmp/luanb-path-save.luanb"
    local open_path = "/tmp/luanb-path-open.luanb"
    local saved = app:save_notebook_as(save_path)
    local extra = Notebook.new({ name = "path-open.luanb", cells = {
      { kind = "code", source = "print(1)" },
    } })
    Format.save_path(extra, open_path)
    local before = #app.notebooks
    app:open_notebook_by_path(open_path)
    local opened = #app.notebooks == before + 1 and
      app:notebook()._path == open_path
    app:close_notebook(app.active, true)
    os.remove(save_path)
    os.remove(open_path)
    print("SMOKE_PATHS=" .. tostring(saved) .. ":" .. tostring(opened))
    lovr.event.quit()
  elseif os.getenv("LUANB_SMOKE_TREE") then
    local before = #Format.list()
    app:new_notebook()
    local path = app:notebook()._path
    local after = #Format.list()
    app:delete_notebook(path)
    local final = #Format.list()
    app:create_folder("smoke-folder")
    app:new_notebook("notebooks/smoke-folder")
    local nested = app:notebook()._path
    local nested_ok = nested ~= nil and
      nested:match("^notebooks/smoke%-folder/") ~= nil
    app:rename_folder("notebooks/smoke-folder", "smoke-renamed")
    local renamed_ok = app:notebook()._path ==
      "notebooks/smoke-renamed/" .. app:notebook().name
    local title_ok = app:rename_title("Smoke identity") and
      app:notebook():title() == "Smoke identity"
    local moved_path = "notebooks/smoke-renamed/" .. app:notebook().name
    local move_ok = app:move_notebook(moved_path, "notebooks") and
      app:notebook()._path == "notebooks/" .. app:notebook().name
    local moved_name = app:notebook().name
    local duplicate_ok = app:duplicate_notebook() and
      app:notebook()._path ~= "notebooks/" .. moved_name
    app:delete_notebook(app:notebook()._path)
    app:delete_notebook("notebooks/" .. moved_name)
    app:delete_notebook("notebooks/smoke-renamed")
    local folder_gone = not lovr.filesystem.isDirectory(
      "notebooks/smoke-renamed")
    print(string.format("SMOKE_TREE=%d->%d->%d:%s:%s:%s:%s:%s:%s", before,
      after, final, tostring(nested_ok), tostring(renamed_ok),
      tostring(folder_gone), tostring(title_ok), tostring(move_ok),
      tostring(duplicate_ok)))
    lovr.event.quit()
  elseif os.getenv("LUANB_SMOKE_EXT_PREFS") then
    Extensions.set_enabled("grid", false)
    Extensions.save_preferences()
    Extensions.disabled = {}
    Extensions.load_preferences()
    print("SMOKE_EXT_PREFS=" .. tostring(not Extensions.is_enabled("grid")))
    Extensions.set_enabled("grid", true)
    Extensions.save_preferences()
    lovr.event.quit()
  elseif os.getenv("LUANB_SMOKE_USER_EXT") then
    local loaded = Extensions.user_loaded or {}
    local errors = Extensions.user_errors or {}
    print("SMOKE_USER_EXT=" .. #loaded .. " errors=" .. #errors .. " " .. table.concat(errors, " | "))
    lovr.event.quit()
  elseif os.getenv("LUANB_SMOKE_WATCH") and
      Runtime.has_native_filesystem() then
    app.smoke_watch = true
    app.smoke_watch_started = lovr.timer.getTime()
    app.smoke_watch_touched = false
  end
  if os.getenv("LUANB_SMOKE_SUBST") or os.getenv("LUANB_SMOKE_VIMSEARCH") or
     os.getenv("LUANB_SMOKE_VIMCMD") or os.getenv("LUANB_SMOKE_TYPE") or
     os.getenv("LUANB_SMOKE_FOLDER") or os.getenv("LUANB_SMOKE_RENAME") or
     os.getenv("LUANB_SMOKE_TREE") or os.getenv("LUANB_SMOKE_EXT_PREFS") or
     os.getenv("LUANB_SMOKE_USER_EXT") or os.getenv("LUANB_SMOKE_WATCH") or
     os.getenv("LUANB_SMOKE_VIMEDGE") or os.getenv("LUANB_SMOKE_NBSUB") or
     os.getenv("LUANB_SMOKE_VIMREC") then
    return
  end

  -- Visual QA/demo: select and run one cell, then leave the window open.
  if os.getenv("LUANB_QA_SCREENSHOT") or os.getenv("LUANB_SMOKE_SCREENSHOT") then
    app.qa_screenshot = true
    app.qa_screenshot_after = tonumber(
      os.getenv("LUANB_QA_SCREENSHOT_AFTER") or "") or 3
  end
  if os.getenv("LUANB_QA_ZEN") then
    app.ui.zen_mode = true
  end
  if os.getenv("LUANB_QA_COMPLETE") then
    app.qa_complete = true
  end
  if os.getenv("LUANB_QA_EXT") then
    app.ui.show_extensions = true
  end
  if os.getenv("LUANB_QA_TREE") then
    app.ui:open_tree()
  end
  if os.getenv("LUANB_QA_VIM") then
    app.ui.vim_normal = true
    app.ui.vim_char_visual = true
    app.ui.vim_char_anchor = 1
    local cell = app:notebook():selected()
    cell.cursor = math.min(18, #cell.source + 1)
  end
  local qa_cell = tonumber(os.getenv("LUANB_QA_CELL") or "")
  if qa_cell then
    app:notebook():select(qa_cell)
    app:run()
  end
  if os.getenv("LUANB_QA_NVIM") then
    app:open_nvim()
    print("FONT " .. tostring(app.font:getWidth("M")) .. ":" ..
      tostring(app.font:getHeight()) .. " cw=" ..
      tostring(app.nvim_view and app.nvim_view.cell_width) .. " ts=" ..
      tostring(app.nvim_view and app.nvim_view.text_scale))
    print("GRIDLINE [" .. tostring(app.nvim_session and
      app.nvim_session.grid:line(0)) .. "] fg=" ..
      tostring(app.nvim_session and
        app.nvim_session.grid.default_foreground) .. " bg=" ..
      tostring(app.nvim_session and
        app.nvim_session.grid.default_background))
    io.stdout:flush()
  elseif os.getenv("LUANB_QA_NVIM_NOTEBOOK") then
    app:open_nvim_notebook()
    if os.getenv("LUANB_QA_NVIM_SAVE") and app.nvim_session then
      app.nvim_session:input("<Esc>ggjccHELLO")
      for _ = 1, 5 do app.nvim_session:update(); os.execute("sleep 0.02") end
      app.ui:keypressed("f10")
      print("NVIM_SAVE [" .. tostring(app:notebook().cells[1].source) .. "]")
      io.stdout:flush()
      lovr.event.quit()
    end
    if os.getenv("LUANB_QA_NVIM_RUN") and app.nvim_session then
      app.nvim_session:request("nvim_win_set_cursor", { 0, { 5, 0 } })
      for _ = 1, 5 do app.nvim_session:update(); os.execute("sleep 0.01") end
      app.ui:keypressed("f5")
      print("NVIM_RUN active=" .. tostring(app:notebook().active))
      io.stdout:flush()
      lovr.event.quit()
    end
  end
  if os.getenv("LUANB_QA_NVIM_DELETE") then
    app:open_nvim_notebook()
    if app.nvim_session then
      local notebook = app:notebook()
      local encoded = NvimBuffer.encode(notebook.cells)
      local missing_rows = {}
      for index, line in ipairs(encoded) do
        if line ~= "-- %% cell 2 code" then
          missing_rows[#missing_rows + 1] = line
        end
      end
      app.nvim_session:set_lines(missing_rows, 1)
      for _ = 1, 5 do
        app.nvim_session:update(); os.execute("sleep 0.02")
      end
      local before = #notebook.cells
      app.ui:keypressed("f10")
      local prompted = app.nvim_delete_prompt ~= nil
      local unchanged = #notebook.cells == before
      app.ui:keypressed("escape")
      local cancelled = app.nvim_delete_prompt == nil and
        #notebook.cells == before
      app.ui:keypressed("f10")
      local reprompted = app.nvim_delete_prompt ~= nil
      local hold = os.getenv("LUANB_QA_NVIM_DELETE_HOLD") ~= nil
      if not hold then app.ui:keypressed("return") end
      print(string.format(
        "NVIM_DELETE prompted=%s unchanged=%s cancelled=%s reprompted=%s " ..
        "hold=%s before=%d after=%d", tostring(prompted),
        tostring(unchanged), tostring(cancelled), tostring(reprompted),
        tostring(hold), before, #notebook.cells))
      io.stdout:flush()
      if not hold then lovr.event.quit() end
    end
  end
  if os.getenv("LUANB_QA_NVIM_POPUP") then
    app:open_nvim()
    app.nvim_session:input("<Esc>")
    app.nvim_session:command("set completeopt=menu,menuone,noselect")
    app.nvim_session:set_lines({ "print(1)", "pairs({})", "pcall()" }, 1)
    app.nvim_session:input("Gopr")
    for _ = 1, 30 do app:update(); os.execute("sleep 0.02") end
    app.nvim_session:input("<C-n>")
    for _ = 1, 30 do app:update(); os.execute("sleep 0.02") end
  elseif os.getenv("LUANB_QA_NVIM_WARM") then
    app:open_nvim()
    app.ui:textinput("A")
    for _ = 1, 20 do app:update(); os.execute("sleep 0.03") end
    app:hide_nvim(true)
    app:open_nvim()
    app.ui:textinput("B")
    for _ = 1, 20 do app:update(); os.execute("sleep 0.03") end
    app:hide_nvim(true)
    print("NVIM_WARM [" .. tostring(app:notebook().cells[1].source) .. "]")
    io.stdout:flush()
    lovr.event.quit()
  elseif os.getenv("LUANB_QA_NVIM_EDIT") then
    app:open_nvim()
    if app.nvim_view then
      app.ui:textinput("i")
      app.ui:textinput("XYZ")
      for _ = 1, 20 do app:update(); os.execute("sleep 0.02") end
      app.ui:keypressed("f10")
      print("NVIM_EDIT [" .. app:notebook():selected().source .. "]")
      io.stdout:flush()
    end
  end
  if os.getenv("LUANB_QA_FIND") then
    app.ui:open_find()
    app.ui.find_query = os.getenv("LUANB_QA_FIND")
    app.ui:update_find()
  end
  local qa_scroll = tonumber(os.getenv("LUANB_QA_SCROLL") or "")
  if qa_scroll then
    app.ui.scroll = qa_scroll
    app.ui.scroll_to_selected = false
    app.ui.last_active = app:notebook().active
  end

  if os.getenv("LUANB_SMOKE_SAVE") then
    app:save()
    print("SMOKE_SAVED=" .. tostring(app.status))
    local loaded, err = Format.load(app:notebook().name)
    print("SMOKE_LOADED=" .. (loaded and loaded.name or tostring(err)))
    lovr.event.quit()
  end

  -- Non-interactive smoke path: run the first welcome cell, print its result,
  -- and quit.  This exercises thread startup, channels, the kernel worker, and
  -- result routing without requiring a human at the window.
  if os.getenv("LUANB_SMOKE_WORKFLOW") then
    local notebook = app:notebook()
    notebook:select(1)
    local first_source = notebook.cells[1].source
    local second_source = notebook.cells[2].source
    app.ui:keypressed("down", { alt = true })
    local moved_down = notebook.active == 2 and
      notebook.cells[2].source == first_source and
      notebook.cells[1].source == second_source
    app.ui:keypressed("up", { alt = true })
    local moved_up = notebook.active == 1 and
      notebook.cells[1].source == first_source

    local headings = notebook:headings()
    local heading_ok = #headings >= 2
    if heading_ok then
      notebook:select(headings[2].index)
      app.ui:keypressed("up", { ctrl = true, shift = true })
      local previous_ok = notebook.active == headings[1].index
      app.ui:keypressed("down", { ctrl = true, shift = true })
      heading_ok = previous_ok and notebook.active == headings[2].index
    end

    app.ui:run_palette_command("collapse-headings")
    local collapsed_ok = true
    for _, cell in ipairs(notebook.cells) do
      if Notebook.heading_level(cell) and not cell.collapsed then
        collapsed_ok = false
      end
    end
    app.ui:run_palette_command("expand-headings")
    local expanded_ok = true
    for _, cell in ipairs(notebook.cells) do
      if Notebook.heading_level(cell) and cell.collapsed then
        expanded_ok = false
      end
    end

    notebook:select(1)
    local copied_source = notebook.cells[1].source
    app.ui:keypressed("c", { ctrl = true, shift = true })
    local clipboard_ok = lovr.system.getClipboardText() == copied_source

    local old_output = notebook.cells[1].output
    notebook.cells[1].output = "smoke clipboard output"
    app.ui:keypressed("c", { ctrl = true, alt = true })
    local output_clipboard_ok =
      lovr.system.getClipboardText() == "smoke clipboard output"
    notebook.cells[1].output = old_output

    notebook:select(2)
    notebook.cells[2].cursor = #notebook.cells[2].source + 1
    lovr.system.setClipboardText("PASTE")
    app.ui:keypressed("v", { ctrl = true })
    local paste_ok = notebook.cells[2].source:find("PASTE", 1, true) ~= nil
    notebook:undo()

    local task_cell, task_line
    for cell_index, cell in ipairs(notebook.cells) do
      if cell.kind == "markdown" then
        local line_number = 0
        for line in ((cell.source or "") .. "\n"):gmatch("(.-)\n") do
          line_number = line_number + 1
          if line:find("- [ ]", 1, true) then
            task_cell, task_line = cell_index, line_number
            break
          end
        end
      end
      if task_cell then break end
    end
    local task_ok = false
    if task_cell then
      local before = notebook.cells[task_cell].source
      app.ui.task_rects = {
        { x = 0, y = 0, w = 20, h = 20, cell = task_cell, line = task_line },
      }
      app.ui:mousepressed(5, 5, 1)
      task_ok = notebook.cells[task_cell].source ~= before
      notebook:undo()
    end

    app.ui:keypressed("f11")
    app.ui:textinput("Tables")
    local outline_ok = #app.ui.outline_matches == 1
    local outline_target = app.ui.outline_matches[1]
    app.ui:keypressed("return")
    outline_ok = outline_ok and outline_target ~= nil and
      notebook.active == outline_target.index and not app.ui.show_outline

    notebook:select(2)
    local duplicate_source = notebook.cells[2].source
    local cells_before_duplicate = #notebook.cells
    app.ui:keypressed("d", { alt = true })
    local duplicate_ok = #notebook.cells == cells_before_duplicate + 1 and
      notebook.cells[3].source == duplicate_source
    notebook:undo()

    app.ui:keypressed("g", { ctrl = true, alt = true })
    app.ui:textinput("3")
    app.ui:keypressed("return")
    local goto_ok = notebook.active == 3

    notebook:select(1)
    local clear_cell = notebook.cells[1]
    local old_output2 = clear_cell.output
    local old_error2 = clear_cell.error
    local old_scene2 = clear_cell.scene
    local old_widgets2 = clear_cell.widgets
    clear_cell.output = "clear me"
    clear_cell.error = "boom"
    clear_cell.scene = "cube"
    clear_cell.widgets = { { id = "w" } }
    app.ui:keypressed("x", { ctrl = true, alt = true })
    local clear_ok = clear_cell.output == "" and clear_cell.error == nil and
      clear_cell.scene == nil and #clear_cell.widgets == 0
    clear_cell.output = old_output2
    clear_cell.error = old_error2
    clear_cell.scene = old_scene2
    clear_cell.widgets = old_widgets2

    app.ui:keypressed("t", { ctrl = true })
    app.ui:textinput("lua")
    local tag_ok = #app.ui.tag_entries == 1 and
      app.ui.tag_entries[1].tag == "lua"
    app.ui:keypressed("return")
    tag_ok = tag_ok and not app.ui.show_tags and
      app.ui.find_query == "#lua"
    app.ui:keypressed("escape")

    app:set_tab(1)
    app.ui.link_rects = {
      { x = 0, y = 0, w = 20, h = 20, target = "Second kernel" },
    }
    app.ui:mousepressed(5, 5, 1)
    local wiki_ok = app.active == 2 and
      app:notebook():title() == "Second kernel"
    app:set_tab(1)

    notebook.dirty = true
    app:save_all()
    local save_all_ok = notebook.dirty == false and
      app.status:find("saved", 1, true) ~= nil
    local restart_all_ok = app:restart_all_kernels() and
      app.status:find("restarted", 1, true) ~= nil

    local output_cell = notebook.cells[1]
    local old_output3 = output_cell.output
    local output_lines = {}
    for line = 1, 8 do output_lines[line] = "line " .. line end
    output_cell.output = table.concat(output_lines, "\n")
    app:set_outputs_expanded(true)
    local expand_ok = output_cell.output_expanded == true
    app:set_outputs_expanded(false)
    local collapse_ok = output_cell.output_expanded == false
    output_cell.output = old_output3

    notebook:select(2)
    local original_line_cell = notebook.cells[2].source
    notebook.cells[2].source = "a\nb"
    notebook.cells[2].cursor = 3
    app.ui:keypressed("/", { ctrl = true })
    app.ui:keypressed("]", { ctrl = true })
    app.ui:keypressed("[", { ctrl = true })
    app.ui:keypressed("d", { ctrl = true, shift = true })
    notebook.cells[2].cursor = 3
    app.ui:keypressed("up", { alt = true, shift = true })
    local line_ops_ok = notebook.cells[2].source == "-- b\na\n-- b"

    notebook.cells[2].source = "a\nb\nc"
    notebook.cells[2].cursor = 1
    app.ui:keypressed("l", { ctrl = true, alt = true })
    app.ui:textinput("3")
    app.ui:keypressed("return")
    local go_line_ok = notebook.cells[2].cursor == 5 and
      not app.ui.show_cell_prompt
    notebook.cells[2].source = "alpha beta"
    notebook.cells[2].cursor = 1
    app.ui:keypressed("delete", { ctrl = true })
    local word_ok = notebook.cells[2].source == "beta"
    notebook.cells[2].source = "alpha\n  beta"
    notebook.cells[2].cursor = 3
    app.ui:keypressed("j", { ctrl = true })
    local join_ok = notebook.cells[2].source == "alpha beta"
    notebook.cells[2].source = "a\nb"
    notebook.cells[2].cursor = 2
    app.ui:keypressed("home", { ctrl = true })
    app.ui:keypressed("end", { ctrl = true })
    local home_end_ok = notebook.cells[2].cursor == 4
    notebook.cells[2].source = original_line_cell
    notebook.cells[2].cursor = 1

    local exec_count = #notebook.cells
    local inserted = app:run_and_insert()
    local insert_ok = inserted and #notebook.cells == exec_count + 1
    notebook.cells[2].running = false
    notebook:delete_cell(notebook.active)
    notebook:select(2)
    app._run_all_position = 1
    app._run_all_stop = #notebook.cells
    local stop_ok = app:stop_run_all() and app._run_all_position == nil
    local rerun_ok = app:clear_and_rerun()
    notebook.cells[2].running = false
    local restart_clear_ok = app:restart_and_clear()
    print("SMOKE_EXEC=" .. tostring(insert_ok) .. ":" ..
      tostring(stop_ok) .. ":" .. tostring(rerun_ok) .. ":" ..
      tostring(restart_clear_ok))

    app.smoke_workflow_ok = moved_down and moved_up and heading_ok and
      collapsed_ok and expanded_ok and clipboard_ok and output_clipboard_ok and
      task_ok and outline_ok and clear_ok and tag_ok and wiki_ok and
      duplicate_ok and goto_ok and paste_ok and save_all_ok and
      restart_all_ok and expand_ok and collapse_ok and line_ops_ok and
      go_line_ok and word_ok and join_ok and home_end_ok and insert_ok and
      stop_ok and rerun_ok and restart_clear_ok
    print(string.format(
      "SMOKE_WORKFLOW_SHORTCUTS=%s:%s:%s:%s:%s:%s:%s:%s:%s:%s:%s:%s:%s:%s:%s:%s:%s:%s:%s:%s:%s:%s:%s:%s",
      tostring(moved_down), tostring(moved_up), tostring(heading_ok),
      tostring(collapsed_ok), tostring(expanded_ok),
      tostring(clipboard_ok), tostring(output_clipboard_ok),
      tostring(task_ok), tostring(outline_ok), tostring(clear_ok),
      tostring(tag_ok), tostring(wiki_ok), tostring(duplicate_ok),
      tostring(goto_ok), tostring(paste_ok), tostring(save_all_ok),
      tostring(restart_all_ok), tostring(expand_ok), tostring(collapse_ok),
      tostring(line_ops_ok), tostring(go_line_ok), tostring(word_ok),
      tostring(join_ok), tostring(home_end_ok)))

    local workflow = Notebook.new({
      name = "workflow-smoke.luanb",
      cells = {
        { kind = "code", output = "", source = "workflow_marker = (workflow_marker or 0) + 1\nprint(\"workflow marker\", workflow_marker)" },
        { kind = "code", output = "", source = "print(\"workflow repeat\", workflow_marker)" },
        { kind = "code", output = "", source = "print(\"workflow third\", workflow_marker)" },
      },
    })
    app.notebooks[#app.notebooks + 1] = workflow
    app.active = #app.notebooks
    app.supervisor:open(app:kernel_id(workflow))
    app.smoke = true
    app.smoke_start = lovr.timer.getTime()
    app.smoke_workflow_phase = "prepare"
    workflow:select(1)
    app:run()
  elseif os.getenv("LUANB_SMOKE_VIMEDGE") then
    app.ui.vim_normal = true
    app.ui:keypressed("m")
    app.ui:keypressed("a")
    app.ui:keypressed("j")
    app.ui:keypressed("'")
    app.ui:keypressed("a")
    local cell = app:notebook():selected()
    cell.source = "abc"
    cell.cursor = 4
    app.ui:keypressed("x")
    app.ui:keypressed(".")
    print("SMOKE_VIMEDGE=" .. tostring(app:notebook().active) .. ":" ..
      cell.source)
    lovr.event.quit()
  elseif os.getenv("LUANB_SMOKE_NBSUB") then
    local notebook = app:notebook()
    notebook.cells[1].source = "local old = 1"
    notebook.cells[2].source = "print(old)"
    app.ui:run_vim_command("%s/old/new/g")
    print("SMOKE_NBSUB=" .. notebook.cells[1].source .. "|" ..
      notebook.cells[2].source)
    lovr.event.quit()
  elseif os.getenv("LUANB_SMOKE_VIMREC") then
    app.ui.vim_normal = true
    app.ui:keypressed("q")
    app.ui:keypressed("j")
    app.ui:keypressed("q")
    app.ui:keypressed("@")
    print("SMOKE_VIMREC=" .. tostring(app:notebook().active))
    lovr.event.quit()
  elseif os.getenv("LUANB_SMOKE_SUBST") then
    local cell = app:notebook():selected()
    cell.source = "hello hello"
    cell.cursor = #cell.source + 1
    app.ui.vim_normal = true
    app.ui:run_vim_command("s/hello/hi/g")
    print("SMOKE_SUBST=" .. cell.source)
    lovr.event.quit()
  elseif os.getenv("LUANB_SMOKE_VIMSEARCH") then
    app.ui.vim_normal = true
    app.ui:keypressed("/")
    app.ui:textinput("grid")
    app.ui:keypressed("return")
    print("SMOKE_VIMSEARCH=" .. tostring(app.status))
    lovr.event.quit()
  elseif os.getenv("LUANB_SMOKE_VIMCMD") then
    app.ui.vim_normal = true
    app.ui:keypressed(":")
    app.ui:textinput("w")
    app.ui:keypressed("return")
    print("SMOKE_VIMCMD=" .. tostring(app.status))
    lovr.event.quit()
  elseif os.getenv("LUANB_SMOKE_TYPE") then
    app.ui.vim_normal = false
    app.ui:textinput("X")
    local typed = app:notebook():selected().source:match("X$") ~= nil
    app.ui:keypressed("backspace")
    local removed = app:notebook():selected().source:match("X$") == nil
    print("SMOKE_TYPE=" .. tostring(typed and removed))
    lovr.event.quit()
  elseif os.getenv("LUANB_SMOKE_FOLDER") then
    local path, err = Format.create_folder("folder-smoke")
    print("SMOKE_FOLDER=" .. tostring(path) .. " err=" .. tostring(err))
    os.remove(lovr.filesystem.getSaveDirectory() .. "/" .. tostring(path))
    lovr.event.quit()
  elseif os.getenv("LUANB_SMOKE_RENAME") then
    app:new_notebook()
    local old = app:notebook()._path
    app:rename_notebook(old, "renamed-smoke")
    local new = app:notebook().name
    print("SMOKE_RENAME=" .. old .. "->" .. new)
    app:delete_notebook(app:notebook()._path)
    lovr.event.quit()
  elseif os.getenv("LUANB_SMOKE_TREE") then
    local before = #Format.list()
    app:new_notebook()
    local path = app:notebook()._path
    local after = #Format.list()
    app:delete_notebook(path)
    local final = #Format.list()
    app:create_folder("smoke-folder")
    app:new_notebook("notebooks/smoke-folder")
    local nested = app:notebook()._path
    local nested_ok = nested ~= nil and
      nested:match("^notebooks/smoke%-folder/") ~= nil
    app:rename_folder("notebooks/smoke-folder", "smoke-renamed")
    local renamed_ok = app:notebook()._path ==
      "notebooks/smoke-renamed/" .. app:notebook().name
    local title_ok = app:rename_title("Smoke identity") and
      app:notebook():title() == "Smoke identity"
    local moved_path = "notebooks/smoke-renamed/" .. app:notebook().name
    local move_ok = app:move_notebook(moved_path, "notebooks") and
      app:notebook()._path == "notebooks/" .. app:notebook().name
    local moved_name = app:notebook().name
    local duplicate_ok = app:duplicate_notebook() and
      app:notebook()._path ~= "notebooks/" .. moved_name
    app:delete_notebook(app:notebook()._path)
    app:delete_notebook("notebooks/" .. moved_name)
    app:delete_notebook("notebooks/smoke-renamed")
    local folder_gone = not lovr.filesystem.isDirectory(
      "notebooks/smoke-renamed")
    print(string.format("SMOKE_TREE=%d->%d->%d:%s:%s:%s:%s:%s:%s", before,
      after, final, tostring(nested_ok), tostring(renamed_ok),
      tostring(folder_gone), tostring(title_ok), tostring(move_ok),
      tostring(duplicate_ok)))
    lovr.event.quit()
  elseif os.getenv("LUANB_SMOKE_EXT_PREFS") then
    Extensions.set_enabled("grid", false)
    Extensions.save_preferences()
    Extensions.disabled = {}
    Extensions.load_preferences()
    print("SMOKE_EXT_PREFS=" .. tostring(not Extensions.is_enabled("grid")))
    Extensions.set_enabled("grid", true)
    Extensions.save_preferences()
    lovr.event.quit()
  elseif os.getenv("LUANB_SMOKE_USER_EXT") then
    local loaded = Extensions.user_loaded or {}
    local errors = Extensions.user_errors or {}
    print("SMOKE_USER_EXT=" .. #loaded .. " errors=" .. #errors .. " " .. table.concat(errors, " | "))
    lovr.event.quit()
  elseif os.getenv("LUANB_SMOKE_WATCH") then
    -- handled in update, after the watcher is installed
  elseif os.getenv("LUANB_SMOKE_RELOAD") then
    local renderer, err = Extensions.reload("cube")
    print("SMOKE_RELOAD=" .. (renderer and "ok" or tostring(err)))
    lovr.event.quit()
  elseif os.getenv("LUANB_SMOKE_PROCESS_CRASH") then
    app.smoke = true
    app.smoke_start = lovr.timer.getTime()
    local notebook = app:notebook()
    notebook:add_cell("code")
    notebook:selected().source = "os.exit(1)"
    app:run()
  elseif os.getenv("LUANB_SMOKE") or os.getenv("LUANB_SMOKE_SCENE") or
     os.getenv("LUANB_SMOKE_MOLECULE") or
     os.getenv("LUANB_SMOKE_PLOT") or os.getenv("LUANB_SMOKE_POLAR") or
     os.getenv("LUANB_SMOKE_GRID") or
     os.getenv("LUANB_SMOKE_WIDGET") or
     os.getenv("LUANB_SMOKE_WIDGET_EVENT") or
     os.getenv("LUANB_SMOKE_INPUT") then
    app.smoke = true
    app.smoke_start = lovr.timer.getTime()
    local function find_cell(marker)
      for index, cell in ipairs(app:notebook().cells) do
        if (cell.source or ""):find(marker, 1, true) then return index end
      end
    end
    local target
    if os.getenv("LUANB_SMOKE_SCENE") or os.getenv("LUANB_SMOKE_INPUT") then
      target = find_cell('return { scene = "cube" }')
    elseif os.getenv("LUANB_SMOKE_PLOT") then
      target = find_cell('title = "sin(x)"')
    elseif os.getenv("LUANB_SMOKE_POLAR") then
      target = find_cell('title = "polar rose"')
    elseif os.getenv("LUANB_SMOKE_MOLECULE") then
      target = find_cell('type = "molecule"')
      if target == nil then
        -- A saved welcome notebook may predate the molecule demo cell.
        app:notebook().cells[1].source = [==[
return { scene = {
  type = "molecule", version = 1, frame = 1, n_frames = 1,
  atoms = {
    { index = 1, x = 0, y = 0, z = 0, element = "C", radius = 1.7,
      color = { 0.56, 0.56, 0.56 } },
    { index = 2, x = 1.4, y = 0, z = 0, element = "O", radius = 1.52,
      color = { 1.0, 0.05, 0.05 } },
  },
  bonds = { { i = 1, j = 2, order = 1 } },
  representations = {
    { kind = "ball-and-stick", radius = 0.3, bond_radius = 0.12,
      atoms = { 1, 2 } },
    { kind = "cartoon", radius = 0, bond_radius = 0, atoms = {},
      segments = {
        { structure = "E", color = { 0.93, 0.76, 0.24 }, quads = 2,
          points = {
            { 0, 0, 0 }, { 1, 0, 0 },
            { 0, 0, 1 }, { 1, 0, 1 },
            { 0, 0, 2 }, { 1, 0, 2 },
          } },
      } },
    { kind = "surface", radius = 0, bond_radius = 0, atoms = {},
      color = { 0.72, 0.75, 0.80 },
      triangles = {
        { -1, -1, 0, -0.2, -1, 0, -0.6, -0.2, 0 },
        { -1, -1, 0, -0.6, -0.2, 0, -1, -0.2, 0 },
      } },
  },
  center = { 0.7, 0, 0 }, radius = 1.5,
} }]==]
        app:notebook().cells[1].output = ""
        app:notebook().cells[1].scene = nil
        app:notebook().cells[1].error = nil
        target = 1
      end
    elseif os.getenv("LUANB_SMOKE_GRID") then
      target = find_cell('return { scene = "grid" }')
    elseif os.getenv("LUANB_SMOKE_WIDGET") or
           os.getenv("LUANB_SMOKE_WIDGET_EVENT") then
      target = find_cell("widgets.slider(")
    end
    if target then app:notebook():select(target) end
    app:run()
  end
end

function lovr.update(dt)
  if app == nil then return end
  local profile_start = os.getenv("LUANB_PROFILE") and lovr.timer.getTime()
  local ok, err = pcall(App.update, app)
  if not ok then
    app.status = "update error: " .. tostring(err)
    print("UPDATE_ERROR " .. tostring(err))
    return
  end
  if profile_start then
    local elapsed = lovr.timer.getTime() - profile_start
    if elapsed > 0.02 then
      print(string.format("PROFILE update %.3fs", elapsed))
      io.stdout:flush()
    end
  end
  if app.smoke then
    local notebook = app:notebook()
    local cell = notebook.cells[notebook.active]
    if os.getenv("LUANB_SMOKE_WORKFLOW") then
      local first, second, third =
        notebook.cells[1], notebook.cells[2], notebook.cells[3]
      if app.smoke_workflow_phase == "prepare" then
        if not first.running and
           first.output:find("workflow marker\t1", 1, true) then
          app.ui:keypressed("f5", { ctrl = true, shift = true })
          app.smoke_workflow_phase = "run-all"
          app.smoke_start = lovr.timer.getTime()
        elseif lovr.timer.getTime() - app.smoke_start > 8 then
          print("SMOKE_WORKFLOW=timeout:prepare:" ..
            tostring(first.output))
          app.smoke = false
          lovr.event.quit()
        end
      elseif app.smoke_workflow_phase == "run-all" then
        if app._run_all_position == nil and not first.running and
           not second.running and not third.running and
           app.status:find("all code cells finished", 1, true) then
          local first_ok =
            first.output:find("workflow marker\t1", 1, true) ~= nil
          local second_ok =
            second.output:find("workflow repeat\t1", 1, true) ~= nil
          local third_ok =
            third.output:find("workflow third\t1", 1, true) ~= nil
          if app.smoke_workflow_ok and first_ok and second_ok and third_ok then
            app.smoke_workflow_first_output = first.output
            notebook:select(2)
            app.ui:keypressed("return", { ctrl = true, alt = true })
            app.smoke_workflow_phase = "run-below"
            app.smoke_start = lovr.timer.getTime()
          else
            print("SMOKE_WORKFLOW=false:" .. tostring(first_ok) .. ":" ..
              tostring(second_ok) .. ":" .. tostring(third_ok) .. ":" ..
              tostring(first.output) .. "|" .. tostring(second.output) ..
              "|" .. tostring(third.output))
            app.smoke = false
            lovr.event.quit()
          end
        elseif lovr.timer.getTime() - app.smoke_start > 15 then
          print("SMOKE_WORKFLOW=timeout:run-all:" .. tostring(app.status) ..
            ":" .. tostring(first.output) .. "|" .. tostring(second.output) ..
            "|" .. tostring(third.output))
          app.smoke = false
          lovr.event.quit()
        end
      elseif app.smoke_workflow_phase == "run-below" then
        if app._run_all_position == nil and not first.running and
           not second.running and not third.running and
           app.status:find("all code cells below finished", 1, true) then
          local first_unchanged = first.output ==
            app.smoke_workflow_first_output
          local second_ok =
            second.output:find("workflow repeat\t1", 1, true) ~= nil
          local third_ok =
            third.output:find("workflow third\t1", 1, true) ~= nil
          if first_unchanged and second_ok and third_ok then
            app.smoke_workflow_third_output = third.output
            notebook:select(2)
            app.ui:keypressed("up", { ctrl = true, alt = true })
            app.smoke_workflow_phase = "run-above"
            app.smoke_start = lovr.timer.getTime()
          else
            print("SMOKE_WORKFLOW=false:below:" ..
              tostring(first_unchanged) .. ":" .. tostring(second_ok) ..
              ":" .. tostring(third_ok))
            app.smoke = false
            lovr.event.quit()
          end
        elseif lovr.timer.getTime() - app.smoke_start > 12 then
          print("SMOKE_WORKFLOW=timeout:run-below:" .. tostring(app.status) ..
            ":" .. tostring(first.output) .. "|" .. tostring(second.output) ..
            "|" .. tostring(third.output))
          app.smoke = false
          lovr.event.quit()
        end
      elseif app.smoke_workflow_phase == "run-above" then
        if app._run_all_position == nil and not first.running and
           not second.running and not third.running and
           app.status:find("all code cells above finished", 1, true) then
          local first_ok =
            first.output:find("workflow marker\t2", 1, true) ~= nil
          local second_ok =
            second.output:find("workflow repeat\t2", 1, true) ~= nil
          local third_unchanged = third.output ==
            app.smoke_workflow_third_output
          local ok = first_ok and second_ok and third_unchanged
          print("SMOKE_WORKFLOW=" .. tostring(ok) .. ":" ..
            tostring(first_ok) .. ":" .. tostring(second_ok) .. ":" ..
            tostring(third_unchanged) .. ":" .. tostring(first.output) .. "|" ..
            tostring(second.output) .. "|" .. tostring(third.output))
          app.smoke = false
          lovr.event.quit()
        elseif lovr.timer.getTime() - app.smoke_start > 12 then
          print("SMOKE_WORKFLOW=timeout:run-above:" .. tostring(app.status) ..
            ":" .. tostring(first.output) .. "|" .. tostring(second.output) ..
            "|" .. tostring(third.output))
          app.smoke = false
          lovr.event.quit()
        end
      end
    elseif os.getenv("LUANB_SMOKE_SUBST") then
    local cell = app:notebook():selected()
    cell.source = "hello hello"
    cell.cursor = #cell.source + 1
    app.ui.vim_normal = true
    app.ui:run_vim_command("s/hello/hi/g")
    print("SMOKE_SUBST=" .. cell.source)
    lovr.event.quit()
  elseif os.getenv("LUANB_SMOKE_VIMSEARCH") then
    app.ui.vim_normal = true
    app.ui:keypressed("/")
    app.ui:textinput("grid")
    app.ui:keypressed("return")
    print("SMOKE_VIMSEARCH=" .. tostring(app.status))
    lovr.event.quit()
  elseif os.getenv("LUANB_SMOKE_VIMCMD") then
    app.ui.vim_normal = true
    app.ui:keypressed(":")
    app.ui:textinput("w")
    app.ui:keypressed("return")
    print("SMOKE_VIMCMD=" .. tostring(app.status))
    lovr.event.quit()
  elseif os.getenv("LUANB_SMOKE_TYPE") then
    app.ui.vim_normal = false
    app.ui:textinput("X")
    local typed = app:notebook():selected().source:match("X$") ~= nil
    app.ui:keypressed("backspace")
    local removed = app:notebook():selected().source:match("X$") == nil
    print("SMOKE_TYPE=" .. tostring(typed and removed))
    lovr.event.quit()
  elseif os.getenv("LUANB_SMOKE_FOLDER") then
    local path, err = Format.create_folder("folder-smoke")
    print("SMOKE_FOLDER=" .. tostring(path) .. " err=" .. tostring(err))
    os.remove(lovr.filesystem.getSaveDirectory() .. "/" .. tostring(path))
    lovr.event.quit()
  elseif os.getenv("LUANB_SMOKE_RENAME") then
    app:new_notebook()
    local old = app:notebook()._path
    app:rename_notebook(old, "renamed-smoke")
    local new = app:notebook().name
    print("SMOKE_RENAME=" .. old .. "->" .. new)
    app:delete_notebook(app:notebook()._path)
    lovr.event.quit()
  elseif os.getenv("LUANB_SMOKE_TREE") then
    local before = #Format.list()
    app:new_notebook()
    local path = app:notebook()._path
    local after = #Format.list()
    app:delete_notebook(path)
    local final = #Format.list()
    app:create_folder("smoke-folder")
    app:new_notebook("notebooks/smoke-folder")
    local nested = app:notebook()._path
    local nested_ok = nested ~= nil and
      nested:match("^notebooks/smoke%-folder/") ~= nil
    app:rename_folder("notebooks/smoke-folder", "smoke-renamed")
    local renamed_ok = app:notebook()._path ==
      "notebooks/smoke-renamed/" .. app:notebook().name
    local title_ok = app:rename_title("Smoke identity") and
      app:notebook():title() == "Smoke identity"
    local moved_path = "notebooks/smoke-renamed/" .. app:notebook().name
    local move_ok = app:move_notebook(moved_path, "notebooks") and
      app:notebook()._path == "notebooks/" .. app:notebook().name
    local moved_name = app:notebook().name
    local duplicate_ok = app:duplicate_notebook() and
      app:notebook()._path ~= "notebooks/" .. moved_name
    app:delete_notebook(app:notebook()._path)
    app:delete_notebook("notebooks/" .. moved_name)
    app:delete_notebook("notebooks/smoke-renamed")
    local folder_gone = not lovr.filesystem.isDirectory(
      "notebooks/smoke-renamed")
    print(string.format("SMOKE_TREE=%d->%d->%d:%s:%s:%s:%s:%s:%s", before,
      after, final, tostring(nested_ok), tostring(renamed_ok),
      tostring(folder_gone), tostring(title_ok), tostring(move_ok),
      tostring(duplicate_ok)))
    lovr.event.quit()
  elseif os.getenv("LUANB_SMOKE_EXT_PREFS") then
    Extensions.set_enabled("grid", false)
    Extensions.save_preferences()
    Extensions.disabled = {}
    Extensions.load_preferences()
    print("SMOKE_EXT_PREFS=" .. tostring(not Extensions.is_enabled("grid")))
    Extensions.set_enabled("grid", true)
    Extensions.save_preferences()
    lovr.event.quit()
  elseif os.getenv("LUANB_SMOKE_USER_EXT") then
    local loaded = Extensions.user_loaded or {}
    local errors = Extensions.user_errors or {}
    print("SMOKE_USER_EXT=" .. #loaded .. " errors=" .. #errors .. " " .. table.concat(errors, " | "))
    lovr.event.quit()
  elseif os.getenv("LUANB_SMOKE_WATCH") then
    -- handled in update, after the watcher is installed
  elseif os.getenv("LUANB_SMOKE_RELOAD") then
    local renderer, err = Extensions.reload("cube")
    print("SMOKE_RELOAD=" .. (renderer and "ok" or tostring(err)))
    lovr.event.quit()
  elseif os.getenv("LUANB_SMOKE_PROCESS_CRASH") then
      if not cell.running and lovr.timer.getTime() - app.smoke_start > 6 then
        print("SMOKE_CRASH_RECOVERED=" .. tostring(cell.error))
        app.smoke = false
        lovr.event.quit()
      end
    elseif os.getenv("LUANB_SMOKE_INPUT") then
      if not app.smoke_input_sent and cell.scene == "cube" and
         next(app.ui.scene_rects) then
        local _, rect = next(app.ui.scene_rects)
        local before = rect.surface.state.yaw or 0.6
        app.ui:mousepressed(rect.x + 20, rect.y + 20, 1)
        app.ui:mousemoved(rect.x + 50, rect.y + 35, 30, 15)
        app.ui:mousereleased(rect.x + 50, rect.y + 35, 1)
        local after = rect.surface.state.yaw or 0.6
        print("SMOKE_INPUT_YAW_CHANGED=" .. tostring(before ~= after))
        app.smoke_input_sent = true
      elseif app.smoke_input_sent and
             lovr.timer.getTime() - app.smoke_start > 1 then
        app.smoke = false
        lovr.event.quit()
      end
    elseif os.getenv("LUANB_SMOKE_WIDGET_EVENT") then
      if not app.smoke_widget_sent and #cell.widgets > 0 then
        app.smoke_widget_sent = true
        app:widget_event(6, cell.widgets[1],
          { type = "change", value = 7 })
      elseif app.smoke_widget_sent and not cell.running and
             lovr.timer.getTime() - app.smoke_start > 2 then
        print("SMOKE_OUTPUT=" .. cell.output)
        print("SMOKE_WIDGETS=" .. tostring(#cell.widgets))
        print("SMOKE_STATUS=" .. app.status)
        app.smoke = false
        lovr.event.quit()
      end
    elseif os.getenv("LUANB_SMOKE_MOLECULE") then
      if not cell.running and type(cell.scene) == "table" and
         cell.scene.type == "molecule" and
         lovr.timer.getTime() - app.smoke_start > 2 then
        local surfaces = 0
        for _, rect in pairs(app.ui.scene_rects) do
          if rect.renderer and rect.renderer.id == "molecule" then
            surfaces = surfaces + 1
          end
        end
        print("SMOKE_MOLECULE=" .. tostring(cell.error == nil) .. ":" ..
          tostring(#cell.scene.atoms) .. ":" .. tostring(surfaces))
        app.smoke = false
        lovr.event.quit()
      end
    else
      local done = not cell.running and
        (cell.output ~= "" or cell.scene ~= nil or #cell.widgets > 0)
      if done and lovr.timer.getTime() - app.smoke_start > 2 then
        print("SMOKE_OUTPUT=" .. cell.output)
        print("SMOKE_SCENE=" .. tostring(cell.scene))
        print("SMOKE_WIDGETS=" .. tostring(#cell.widgets))
        print("SMOKE_STATUS=" .. app.status)
        app.smoke = false
        lovr.event.quit()
      end
    end
  end
end

function lovr.draw(window)
  if app == nil then return end
  local draw_start = os.getenv("LUANB_PROFILE") and lovr.timer.getTime()
  local width, height = window:getDimensions()
  local scale = app.ui_scale or 1
  local logical_width = math.max(320, math.floor(width / scale))
  local logical_height = math.max(240, math.floor(height / scale))
  local canvas, canvas_pass = app:ensure_canvas(width, height)
  canvas_pass:reset()
  if app.screenshot_requested then
    app.screenshot_requested = false
    app.screenshot_readback = canvas:newReadback()
  end
  -- Always lay down an opaque base before the UI so a render failure cannot
  -- leave the window black.
  canvas_pass:setColor(1, 1, 1, 1)
  canvas_pass:plane(width / 2, height / 2, 0, width, height)
  local ok, passes = pcall(UI.draw, app.ui, canvas_pass, logical_width,
    logical_height)
  if not ok then
    local message = tostring(passes)
    app.status = "draw error: " .. message
    print("DRAW_ERROR " .. message)
    passes = {}
    if app.font then
      canvas_pass:setFont(app.font)
      canvas_pass:setColor(0.55, 0.08, 0.10, 1)
      canvas_pass:text("render error: " .. message, 24, 24, 0, 0.8)
    end
  end
  window:fill(canvas)
  passes[#passes + 1] = canvas_pass
  passes[#passes + 1] = window
  local result = lovr.graphics.submit(passes)
  if draw_start then
    local elapsed = lovr.timer.getTime() - draw_start
    if elapsed > 0.02 then
      print(string.format("PROFILE draw %.3fs", elapsed))
      io.stdout:flush()
    end
  end
  return result
end

function lovr.keyreleased(key)
  if app then app.ui:keyreleased(key) end
end

function lovr.textinput(text, code)
  if app then app.ui:textinput(text) end
end

function lovr.keypressed(key)
  if app == nil then return end
  local ok, err = pcall(UI.keypressed, app.ui, key)
  if not ok then
    app.status = "key error: " .. tostring(err)
    print("KEY_ERROR " .. tostring(err))
  end
end

function lovr.mousepressed(x, y, button)
  if app then
    local scale = app.ui_scale or 1
    app.ui:mousepressed(x / scale, y / scale, button)
  end
end

function lovr.mousemoved(x, y, dx, dy)
  if app then
    local scale = app.ui_scale or 1
    app.ui:mousemoved(x / scale, y / scale, dx / scale, dy / scale)
  end
end

function lovr.mousereleased(x, y, button)
  if app then app.ui:mousereleased(x, y, button) end
end

function lovr.wheelmoved(dx, dy)
  if app then app.ui:wheelmoved(dy) end
end

function lovr.threaderror(thread, message)
  if app then app.supervisor:threaderror(thread, message) end
end

function lovr.quit()
  if app and app.save_session then app:save_session() end
  if app and app.supervisor.close then app.supervisor:close() end
  if app and app.lsp_in then app.lsp_in:push("__quit") end
  if app and app.close_nvim then app:close_nvim(false) end
end

function lovr.filechanged(path, action)
  local id = path:match("extensions/([a-z][a-z0-9_-]*)%.lua$")
  if app and id and id ~= "init" and id ~= "loader" and id ~= "manifest" then
    app:reload_extension(id)
  end
end
