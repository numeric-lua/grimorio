local script = arg and arg[0] or "tests/run.lua"
local root = script:match("^(.*)[/\\]tests[/\\][^/\\]+$") or "."
if root == "" then root = "." end
package.path = root .. "/?.lua;" .. root .. "/?/init.lua;" .. package.path

local json = require("notebook.json")
local Notebook = require("notebook.model")
local Format = require("notebook.format")

local passed, failed = 0, 0
local failures = {}
local current = "?"

local function test(name, fn)
  local ok, err = pcall(fn)
  if ok then
    passed = passed + 1
    io.write(".")
  else
    failed = failed + 1
    failures[#failures + 1] = string.format("[%s] %s\n  %s", current, name,
      tostring(err))
    io.write("F")
  end
  io.flush()
end

local function eq(actual, expected, label)
  if actual ~= expected then
    error(string.format("%s: expected %s, got %s", label or "value",
      tostring(expected), tostring(actual)), 2)
  end
end

current = "json"
test("round-trips notebook data", function()
  local source = { name = "x", cells = { { kind = "code", source = "print(1)" } } }
  local decoded = json.decode(json.encode(source))
  eq(decoded.name, "x")
  eq(decoded.cells[1].source, "print(1)")
end)
test("preserves null sentinel", function()
  local decoded = json.decode('{"x":null}')
  eq(decoded.x, json.null)
end)

current = "format"
test("round-trips a notebook", function()
  local notebook = Notebook.new({ name = "roundtrip.luanb",
    cells = { { kind = "code", source = "print(1)" },
              { kind = "markdown", source = "# hi" } } })
  notebook.cells[1].scene = { type = "luaplotlib", xlim = { 0, 1 } }
  local decoded = Format.decode(Format.encode(notebook))
  eq(decoded.name, "roundtrip.luanb")
  eq(#decoded.cells, 2)
  eq(decoded.cells[1].scene.type, "luaplotlib")
  eq(decoded.cells[2].source, "# hi")
end)
test("rejects an unsupported version", function()
  local ok = pcall(Format.decode, '{"version":2,"name":"x","cells":[{"kind":"code"}]}')
  eq(ok, false)
end)
test("loads and saves an explicit path", function()
  local path = os.tmpname()
  local notebook = Notebook.new({ name = "explicit.luanb",
    cells = { { kind = "code", source = "print('path')" } } })
  local saved = Format.save_path(notebook, path)
  eq(saved, path)
  local loaded = Format.load_path(path)
  eq(loaded.name, "explicit.luanb")
  eq(loaded._path, path)
  local invalid = os.tmpname()
  local handle = io.open(invalid, "wb"); handle:write(""); handle:close()
  local bad, err = Format.load_path(invalid)
  assert(bad == nil and err ~= nil)
  os.remove(invalid)
  os.remove(path)
end)

current = "model"
test("demo has two notebooks and a live polar cell", function()
  local notebooks = Notebook.demo()
  eq(#notebooks, 2)
  eq(#notebooks[1].cells, 25)
  local polar, field, large, quiver, stream
  for _, cell in ipairs(notebooks[1].cells) do
    if cell.source:find('orientation = "polar"', 1, true) then
      polar = polar or cell
    end
    if cell.source:find("heatmaps =", 1, true) then
      field = cell
    end
    if cell.source:find("large polar heatmap", 1, true) then
      large = cell
    end
    if cell.source:find('kind = "quiver"', 1, true) then
      quiver = cell
    end
    if cell.source:find('kind = "streamplot"', 1, true) then
      stream = cell
    end
  end
  assert(polar ~= nil, "demo is missing a polar scene cell")
  assert(field ~= nil, "demo is missing a polar field scene cell")
  assert(large ~= nil, "demo is missing a large polar heatmap cell")
  assert(quiver ~= nil, "demo is missing a polar quiver cell")
  assert(stream ~= nil, "demo is missing a polar streamplot cell")
end)
test("inserts and deletes text at a cursor", function()
  local notebook = Notebook.new({ cells = { { kind = "code", source = "" } } })
  notebook:insert("print")
  notebook:backspace()
  eq(notebook:selected().source, "prin")
  notebook:newline()
  eq(notebook:selected().source, "prin\n")
  notebook:move_cursor(-2)
  notebook:insert("X")
  eq(notebook:selected().source, "priXn\n")
  notebook:delete()
  eq(notebook:selected().source, "priX\n")
end)
test("adds and selects cells", function()
  local notebook = Notebook.new({ cells = { { kind = "code", source = "" } } })
  notebook:add_cell("code")
  eq(#notebook.cells, 2)
  eq(notebook.active, 2)
  notebook:move(-1)
  eq(notebook.active, 1)
end)
test("stores execution results", function()
  local notebook = Notebook.new({ cells = { { kind = "code", source = "" } } })
  notebook:set_result(1, { ok = true, output = "hi", value = "42" })
  eq(notebook.cells[1].output, "hi")
  eq(notebook.cells[1].running, false)
end)
test("stores execution elapsed seconds", function()
  local notebook = Notebook.new({ cells = { { kind = "code", source = "" } } })
  notebook:set_result(1, { ok = true, output = "", elapsed = 0.0125 })
  eq(notebook.cells[1].elapsed, 0.0125)
  notebook:set_result(1, { ok = false, output = "", value = "boom" })
  eq(notebook.cells[1].elapsed, nil)
end)
test("records errors", function()
  local notebook = Notebook.new({ cells = { { kind = "code", source = "" } } })
  notebook:set_result(1, { ok = false, output = "", value = "boom" })
  eq(notebook.cells[1].error, "boom")
end)

current = "extensions"
test("validates extension manifests", function()
  local Manifest = require("extensions.manifest")
  local valid = Manifest.validate({ id = "foo", render = function() end })
  eq(valid ~= nil, true, "valid manifest")
  eq(Manifest.validate({ id = "Bad ID", render = function() end }) == nil,
    true, "invalid id")
  eq(Manifest.validate({ id = "foo" }) == nil, true, "missing render")
  eq(Manifest.validate({ id = "foo", render = function() end,
    pointer = 3 }) == nil, true, "bad callback")
end)
test("loads and validates extension modules", function()
  local Loader = require("extensions.loader")
  local modules = {
    ["extensions.alpha"] = { id = "alpha", render = function() end },
    ["extensions.bad"] = { id = "bad" },
  }
  local loaded, errors = Loader.discover({
    list = function() return { "alpha.lua", "bad.lua", "init.lua" } end,
    require = function(name)
      local value = modules[name]
      if value == nil then error("missing " .. name) end
      return value
    end,
    register = function(descriptor) return descriptor end,
  })
  eq(#loaded, 1)
  eq(#errors, 1)
  eq(loaded[1].id, "alpha")
end)

current = "extensions"
test("registers and resolves extension renderers", function()
  local Extensions = require("extensions")
  eq(Extensions.get("cube") ~= nil, true, "cube extension")
  Extensions.register("dummy", { render = function() end })
  eq(Extensions.get("dummy") ~= nil, true, "dummy extension")
end)

current = "scroll"
test("max scroll depends only on content, not current offset", function()
  local Scroll = require("ui.scroll")
  eq(Scroll.max_scroll(1000, 800), 306)
  eq(Scroll.max_scroll(1000, 800), 306)
end)
test("target scroll is stable for a tall final cell", function()
  local Scroll = require("ui.scroll")
  local first = Scroll.target_scroll(0, 700, 500, 800, 1200)
  local second = Scroll.target_scroll(first, 700 - first, 500, 800, 1200)
  eq(first, second)
  eq(first <= Scroll.max_scroll(1200, 800), true)
end)

current = "extension browser"
test("can disable and re-enable a renderer", function()
  local Extensions = require("extensions")
  eq(Extensions.is_enabled("cube"), true)
  Extensions.set_enabled("cube", false)
  eq(Extensions.get("cube"), nil)
  eq(Extensions.is_enabled("cube"), false)
  Extensions.set_enabled("cube", true)
  eq(Extensions.get("cube") ~= nil, true)
end)

current = "math"
test("renders common inline math", function()
  local Math = require("notebook.math")
  eq(Math.render("E = mc^2"), "E = mc²")
  eq(Math.render("\\alpha + \\beta = \\pi"), "α + β = π")
  eq(Math.render("\\frac{1}{2}"), "(1)/(2)")
  eq(Math.inline("energy $E = mc^2$"), "energy E = mc²")
end)
test("splits markdown into body and math segments", function()
  local Math = require("notebook.math")
  local segments = Math.segments("E $x^2$ end")
  eq(#segments, 3)
  eq(segments[1].text, "E ")
  eq(segments[2].math, true)
  eq(segments[2].text, "x²")
  eq(segments[3].text, " end")
end)
test("lays out a display fraction", function()
  local Math = require("notebook.math")
  local fraction = Math.display_fraction("$$\\frac{a}{b}$$")
  eq(fraction.kind, "frac")
  eq(fraction.numerator.text, "a")
  eq(fraction.denominator.text, "b")
  eq(Math.display_fraction("$$x$$"), nil)
  local nested = Math.display_fraction("$$\\frac{1}{\\frac{a}{b}}$$")
  eq(nested.denominator.kind, "frac")
  eq(nested.denominator.numerator.text, "a")
end)
test("recognizes display matrices", function()
  local Math = require("notebook.math")
  local matrix = Math.display_matrix(
    "$$\\begin{matrix}a & b \\\\ c & d\\end{matrix}$$")
  eq(#matrix, 2)
  eq(matrix[1][2], "b")
  eq(matrix[2][2], "d")
  eq(Math.display_matrix("$$x$$"), nil)
end)
test("recognizes display roots", function()
  local Math = require("notebook.math")
  eq(Math.display_root("$$\\sqrt{x}$$"), "x")
  eq(Math.display_root("$$x$$"), nil)
end)
test("recognizes display math", function()
  local Math = require("notebook.math")
  eq(Math.display("$$E = mc^2$$"), "E = mc²")
  eq(Math.display("not math"), nil)
end)
test("collapses markdown headings", function()
  local Notebook = require("notebook.model")
  local cell = { kind = "markdown", source = "## Details" }
  eq(Notebook.heading_level(cell), 2)
  local notebook = Notebook.new({ cells = { cell, { kind = "code", source = "x" } } })
  eq(notebook:toggle_collapsed(1), true)
  eq(notebook.cells[1].collapsed, true)
end)

current = "outline"
test("lists heading cells and levels", function()
  local Notebook = require("notebook.model")
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = "# First\nbody" },
    { kind = "code", source = "x" },
    { kind = "markdown", source = "## Second" },
  } })
  local headings = notebook:headings()
  eq(#headings, 2)
  eq(headings[1].level, 1)
  eq(headings[1].text, "First")
  eq(headings[2].index, 3)
end)

test("filters outline headings by case-insensitive text", function()
  local Format = require("notebook.format")
  local headings = {
    { index = 1, level = 1, text = "Introduction" },
    { index = 3, level = 2, text = "Plot setup" },
    { index = 5, level = 2, text = "plot results" },
  }
  eq(#Format.filter_headings(headings, ""), 3)
  local matched = Format.filter_headings(headings, "PLOT")
  eq(#matched, 2)
  eq(matched[1].index, 3)
  eq(matched[2].index, 5)
  eq(#Format.filter_headings(headings, "missing"), 0)
end)

test("filters tag-index entries by case-insensitive tag name", function()
  local Format = require("notebook.format")
  local entries = {
    { tag = "lua", count = 3 }, { tag = "plots", count = 2 },
    { tag = "notebook", count = 1 },
  }
  eq(#Format.filter_tag_entries(entries, ""), 3)
  local matched = Format.filter_tag_entries(entries, "L")
  eq(#matched, 2)
  eq(matched[1].tag, "lua")
  eq(matched[2].tag, "plots")
  eq(#Format.filter_tag_entries(entries, "zzz"), 0)
end)

test("navigates between headings without wrapping", function()
  local Notebook = require("notebook.model")
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = "# First" },
    { kind = "code", source = "x" },
    { kind = "markdown", source = "## Second" },
    { kind = "markdown", source = "### Third" },
  } })
  notebook:select(1)
  eq(notebook:heading_relative(1), 3)
  notebook:select(3)
  eq(notebook:heading_relative(1), 4)
  notebook:select(4)
  eq(notebook:heading_relative(1), nil)
  eq(notebook:heading_relative(-1), 3)
  notebook:select(1)
  eq(notebook:heading_relative(-1), nil)
end)
test("collapses and expands every heading as one edit", function()
  local Notebook = require("notebook.model")
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = "# First" },
    { kind = "markdown", source = "## Second" },
    { kind = "code", source = "x" },
  } })
  notebook.cells[2].collapsed = true
  eq(notebook:set_headings_collapsed(true), true)
  eq(notebook:set_headings_collapsed(true), false)
  eq(notebook.cells[1].collapsed, true)
  eq(notebook.cells[2].collapsed, true)
  eq(notebook.cells[3].collapsed == true, false)
  eq(notebook.dirty, true)
  eq(notebook:set_headings_collapsed(false), true)
  eq(notebook.cells[1].collapsed, false)
  eq(notebook.cells[2].collapsed, false)
end)
test("undoes and redoes a bulk heading fold", function()
  local Notebook = require("notebook.model")
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = "# First" },
    { kind = "markdown", source = "## Second" },
  } })
  notebook.cells[1].collapsed = true
  notebook:reset_history()
  eq(notebook:set_headings_collapsed(true), true)
  notebook:undo()
  eq(notebook.cells[1].collapsed, true)
  eq(notebook.cells[2].collapsed == true, false)
  notebook:redo()
  eq(notebook.cells[1].collapsed, true)
  eq(notebook.cells[2].collapsed, true)
end)

current = "vim model"
test("deletes and inserts cells", function()
  local Notebook = require("notebook.model")
  local notebook = Notebook.new({ cells = {
    { kind = "code", source = "one" },
    { kind = "code", source = "two" },
  } })
  local copy = notebook:copy_cell(2)
  assert(copy)
  notebook:delete_cell(2)
  eq(#notebook.cells, 1)
  notebook:insert_cell(2, copy)
  eq(notebook.cells[2].source, "two")
end)

current = "undo"
test("undoes and redoes text and cell edits", function()
  local Notebook = require("notebook.model")
  local notebook = Notebook.new({ cells = { { kind = "code", source = "" } } })
  notebook:insert("abc")
  eq(notebook.cells[1].source, "abc")
  notebook:undo()
  eq(notebook.cells[1].source, "")
  notebook:redo()
  eq(notebook.cells[1].source, "abc")
  notebook:add_cell("code")
  eq(#notebook.cells, 2)
  notebook:undo()
  eq(#notebook.cells, 1)
end)

current = "vim line operations"
test("matches brackets", function()
  local Notebook = require("notebook.model")
  local notebook = Notebook.new({ cells = {
    { kind = "code", source = "local a = (1 + 2)" },
  } })
  eq(notebook:matching_bracket(11), 17)
  eq(notebook:matching_bracket(17), 11)
end)

current = "notebook title"
test("derives the title from the first level-one markdown heading", function()
  local Notebook = require("notebook.model")
  local notebook = Notebook.new({ name = "welcome.luanb", cells = {
    { kind = "code", source = "print(1)" },
    { kind = "markdown", source = "# A 3D notebook\nbody" },
    { kind = "markdown", source = "# Second title" },
  } })
  eq(notebook:title(), "A 3D notebook")
  notebook.cells[2].source = "## Not a title"
  eq(notebook:title(), "Second title")
end)

test("counts total, done, open, and percent of task items", function()
  local cells = {
    { kind = "markdown", source = "- [ ] a\n- [x] b\n- [X] c" },
    { kind = "markdown", source = "```\n- [ ] fenced\n```" },
    { kind = "code", source = "-- [ ] code" },
  }
  local total, done, open, percent = Format.task_stats(cells)
  eq(total, 3)
  eq(done, 2)
  eq(open, 1)
  eq(percent, 67)
  total, done, open, percent = Format.task_stats({})
  eq(total, 0)
  eq(done, 0)
  eq(open, 0)
  eq(percent, 0)
end)

test("summarizes unique tags as list, inline, frequency, first, last", function()
  local cells = {
    { kind = "markdown", source = "#alpha and #beta" },
    { kind = "markdown", source = "#alpha #123456" },
  }
  eq(Format.tag_summary(cells, "list"), "- #alpha\n- #beta")
  eq(Format.tag_summary(cells, "inline"), "#alpha, #beta")
  eq(Format.tag_summary(cells, "frequency"), "- #alpha (2)\n- #beta (1)")
  eq(Format.tag_summary(cells, "first"), "#alpha")
  eq(Format.tag_summary(cells, "last"), "#beta")
  eq(Format.tag_summary({}, "first"), nil)
  eq(Format.tag_summary({}, "frequency"), "")
  eq(Format.tag_summary(cells, "bogus"), nil)
end)

test("summarizes unique wiki links as list, inline, count, first, last", function()
  local cells = {
    { kind = "markdown", source = "[[Alpha]] and [[Beta]]" },
    { kind = "markdown", source = "[[Beta]] then [[Gamma]]" },
  }
  eq(Format.wiki_link_summary(cells, "list"),
    "- [[Alpha]]\n- [[Beta]]\n- [[Gamma]]")
  eq(Format.wiki_link_summary(cells, "inline"),
    "[[Alpha]], [[Beta]], [[Gamma]]")
  eq(Format.wiki_link_summary(cells, "count"), 3)
  eq(Format.wiki_link_summary(cells, "first"), "[[Alpha]]")
  eq(Format.wiki_link_summary(cells, "last"), "[[Gamma]]")
  eq(Format.wiki_link_summary({}, "count"), 0)
  eq(Format.wiki_link_summary({}, "first"), nil)
  eq(Format.wiki_link_summary(cells, "bogus"), nil)
end)

test("computes heading level stats: deepest, shallowest, common", function()
  local cells = {
    { kind = "markdown", source = "# A\n# B\n### C\n## D" },
  }
  local counts, deepest, shallowest, common = Format.heading_level_stats(cells)
  eq(counts[1], 2)
  eq(counts[2], 1)
  eq(counts[3], 1)
  eq(deepest, 3)
  eq(shallowest, 1)
  eq(common, 1)
  counts, deepest, shallowest, common = Format.heading_level_stats({})
  eq(deepest, nil)
  eq(shallowest, nil)
  eq(common, nil)
end)

test("returns the current section body without its heading", function()
  local Notebook = require("notebook.model")
  local source = "# A\ntext\n## B\none\ntwo\n# C\nend"
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = source },
  } })
  local cell = notebook.cells[1]
  cell.cursor = source:find("## B", 1, true)
  eq(notebook:current_section_body(), "one\ntwo")
  cell.cursor = 1
  eq(notebook:current_section_body(), "text\n## B\none\ntwo")
end)

test("numbers section body lines in place", function()
  local Notebook = require("notebook.model")
  local source = "# A\ntext\n## B\na\n\nb\n# C\nend"
  local function fresh()
    local notebook = Notebook.new({ cells = {
      { kind = "markdown", source = source },
    } })
    local cell = notebook.cells[1]
    cell.cursor = source:find("## B", 1, true)
    return notebook, cell
  end
  local notebook, cell = fresh()
  eq(notebook:number_current_section_body("left"), true)
  eq(cell.source, "# A\ntext\n## B\n1: a\n2: \n3: b\n# C\nend")
  notebook, cell = fresh()
  eq(notebook:number_current_section_body("nonblank"), true)
  eq(cell.source, "# A\ntext\n## B\n1: a\n3: b\n# C\nend")
  notebook, cell = fresh()
  eq(notebook:number_current_section_body("renumber"), true)
  eq(cell.source, "# A\ntext\n## B\n1: a\n2: b\n# C\nend")
  eq(notebook:number_current_section_body("bogus"), false)
end)

test("keeps list lines by marker in place", function()
  local Notebook = require("notebook.model")
  local source = "# A\n## B\n- item\nplain\n# C\nend"
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = source },
  } })
  local cell = notebook.cells[1]
  cell.cursor = source:find("## B", 1, true)
  eq(notebook:keep_current_section_body_list_band("dash"), true)
  eq(cell.source, "# A\n## B\n- item\n# C\nend")
  eq(notebook:keep_current_section_body_list_band("plus"), false)
end)

test("removes list lines by marker in place", function()
  local Notebook = require("notebook.model")
  local source = "# A\n## B\n- item\nplain\n# C\nend"
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = source },
  } })
  local cell = notebook.cells[1]
  cell.cursor = source:find("## B", 1, true)
  eq(notebook:remove_current_section_body_list_band("dash"), true)
  eq(cell.source, "# A\n## B\nplain\n# C\nend")
  eq(notebook:remove_current_section_body_list_band("dash"), false)
end)

test("keeps sentences by ending punctuation in place", function()
  local Notebook = require("notebook.model")
  local source = "# A\n## B\nStop. Wait?\n# C\nend"
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = source },
  } })
  local cell = notebook.cells[1]
  cell.cursor = source:find("## B", 1, true)
  eq(notebook:keep_current_section_body_sentence_ending_band("question"), true)
  eq(cell.source, "# A\n## B\nWait?\n# C\nend")
  eq(notebook:keep_current_section_body_sentence_ending_band("period"), false)
end)

test("removes sentences by ending punctuation in place", function()
  local Notebook = require("notebook.model")
  local source = "# A\n## B\nStop. Wait?\n# C\nend"
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = source },
  } })
  local cell = notebook.cells[1]
  cell.cursor = source:find("## B", 1, true)
  eq(notebook:remove_current_section_body_sentence_ending_band("period"), true)
  eq(cell.source, "# A\n## B\nWait?\n# C\nend")
  eq(notebook:remove_current_section_body_sentence_ending_band("period"), false)
end)

test("keeps lines by URL scheme in place", function()
  local Notebook = require("notebook.model")
  local link = "See https://example.com"
  local source = "# A\n## B\n" .. link .. "\nplain\n# C\nend"
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = source },
  } })
  local cell = notebook.cells[1]
  cell.cursor = source:find("## B", 1, true)
  eq(notebook:keep_current_section_body_url_band("https"), true)
  eq(cell.source, "# A\n## B\n" .. link .. "\n# C\nend")
  eq(notebook:keep_current_section_body_url_band("ftp"), false)
end)

test("removes lines by URL scheme in place", function()
  local Notebook = require("notebook.model")
  local source = "# A\n## B\nSee https://example.com\nplain\n# C\nend"
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = source },
  } })
  local cell = notebook.cells[1]
  cell.cursor = source:find("## B", 1, true)
  eq(notebook:remove_current_section_body_url_band("https"), true)
  eq(cell.source, "# A\n## B\nplain\n# C\nend")
  eq(notebook:remove_current_section_body_url_band("https"), false)
end)

test("keeps lines by whitespace in place", function()
  local Notebook = require("notebook.model")
  local source = "# A\n## B\n  indented\nplain\n# C\nend"
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = source },
  } })
  local cell = notebook.cells[1]
  cell.cursor = source:find("## B", 1, true)
  eq(notebook:keep_current_section_body_whitespace_band("indent"), true)
  eq(cell.source, "# A\n## B\n  indented\n# C\nend")
  eq(notebook:keep_current_section_body_whitespace_band("tab"), false)
end)

test("removes lines by whitespace in place", function()
  local Notebook = require("notebook.model")
  local source = "# A\n## B\n  indented\nplain\n# C\nend"
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = source },
  } })
  local cell = notebook.cells[1]
  cell.cursor = source:find("## B", 1, true)
  eq(notebook:remove_current_section_body_whitespace_band("indent"), true)
  eq(cell.source, "# A\n## B\nplain\n# C\nend")
  eq(notebook:remove_current_section_body_whitespace_band("indent"), false)
end)

test("keeps words by symbol in place", function()
  local Notebook = require("notebook.model")
  local source = "# A\n## B\nwell-known plain\n# C\nend"
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = source },
  } })
  local cell = notebook.cells[1]
  cell.cursor = source:find("## B", 1, true)
  eq(notebook:keep_current_section_body_symbol_word_band("hyphen"), true)
  eq(cell.source, "# A\n## B\nwell-known\n# C\nend")
  eq(notebook:keep_current_section_body_symbol_word_band("dot"), false)
end)

test("removes words by symbol in place", function()
  local Notebook = require("notebook.model")
  local source = "# A\n## B\nwell-known plain\n# C\nend"
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = source },
  } })
  local cell = notebook.cells[1]
  cell.cursor = source:find("## B", 1, true)
  eq(notebook:remove_current_section_body_symbol_word_band("hyphen"), true)
  eq(cell.source, "# A\n## B\nplain\n# C\nend")
  eq(notebook:remove_current_section_body_symbol_word_band("hyphen"), false)
end)

test("keeps words by case shape in place", function()
  local Notebook = require("notebook.model")
  local source = "# A\n## B\nTODO API\nplain\n# C\nend"
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = source },
  } })
  local cell = notebook.cells[1]
  cell.cursor = source:find("## B", 1, true)
  eq(notebook:keep_current_section_body_word_case_band("uppercase"), true)
  eq(cell.source, "# A\n## B\nTODO\nAPI\n# C\nend")
  eq(notebook:keep_current_section_body_word_case_band("lowercase"), false)
end)

test("removes words by case shape in place", function()
  local Notebook = require("notebook.model")
  local source = "# A\n## B\nTODO API\nplain\n# C\nend"
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = source },
  } })
  local cell = notebook.cells[1]
  cell.cursor = source:find("## B", 1, true)
  eq(notebook:remove_current_section_body_word_case_band("uppercase"), true)
  eq(cell.source, "# A\n## B\n\nplain\n# C\nend")
  eq(notebook:remove_current_section_body_word_case_band("uppercase"), false)
end)

test("keeps lines by diagnostic marker in place", function()
  local Notebook = require("notebook.model")
  local source = "# A\n## B\nTODO fix\nplain\n# C\nend"
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = source },
  } })
  local cell = notebook.cells[1]
  cell.cursor = source:find("## B", 1, true)
  eq(notebook:keep_current_section_body_marker_band("TODO"), true)
  eq(cell.source, "# A\n## B\nTODO fix\n# C\nend")
  eq(notebook:keep_current_section_body_marker_band("FIXME"), false)
end)

test("removes lines by diagnostic marker in place", function()
  local Notebook = require("notebook.model")
  local source = "# A\n## B\nTODO fix\nplain\n# C\nend"
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = source },
  } })
  local cell = notebook.cells[1]
  cell.cursor = source:find("## B", 1, true)
  eq(notebook:remove_current_section_body_marker_band("TODO"), true)
  eq(cell.source, "# A\n## B\nplain\n# C\nend")
  eq(notebook:remove_current_section_body_marker_band("TODO"), false)
end)

test("keeps lines by inline markup in place", function()
  local Notebook = require("notebook.model")
  local link = "See [Docs](https://example.com)"
  local source = "# A\n## B\n" .. link .. "\nplain\n# C\nend"
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = source },
  } })
  local cell = notebook.cells[1]
  cell.cursor = source:find("## B", 1, true)
  eq(notebook:keep_current_section_body_inline_markup_band("link"), true)
  eq(cell.source, "# A\n## B\n" .. link .. "\n# C\nend")
  eq(notebook:keep_current_section_body_inline_markup_band("tag"), false)
end)

test("removes lines by inline markup in place", function()
  local Notebook = require("notebook.model")
  local source = "# A\n## B\nSee [Docs](https://example.com)\nplain\n# C\nend"
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = source },
  } })
  local cell = notebook.cells[1]
  cell.cursor = source:find("## B", 1, true)
  eq(notebook:remove_current_section_body_inline_markup_band("link"), true)
  eq(cell.source, "# A\n## B\nplain\n# C\nend")
  eq(notebook:remove_current_section_body_inline_markup_band("link"), false)
end)

test("keeps lines by ending punctuation in place", function()
  local Notebook = require("notebook.model")
  local source = "# A\n## B\nKeep.\nQuestion?\n# C\nend"
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = source },
  } })
  local cell = notebook.cells[1]
  cell.cursor = source:find("## B", 1, true)
  eq(notebook:keep_current_section_body_line_ending_band("."), true)
  eq(cell.source, "# A\n## B\nKeep.\n# C\nend")
  eq(notebook:keep_current_section_body_line_ending_band("?"), false)
end)

test("removes lines by ending punctuation in place", function()
  local Notebook = require("notebook.model")
  local source = "# A\n## B\nKeep.\nQuestion?\n# C\nend"
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = source },
  } })
  local cell = notebook.cells[1]
  cell.cursor = source:find("## B", 1, true)
  eq(notebook:remove_current_section_body_line_ending_band("."), true)
  eq(cell.source, "# A\n## B\nQuestion?\n# C\nend")
  eq(notebook:remove_current_section_body_line_ending_band("."), false)
end)

test("keeps words by frequency band in place", function()
  local Notebook = require("notebook.model")
  local source = "# A\n## B\ntwice twice keep\n# C\nend"
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = source },
  } })
  local cell = notebook.cells[1]
  cell.cursor = source:find("## B", 1, true)
  eq(notebook:keep_current_section_body_word_frequency_band("two"), true)
  eq(cell.source, "# A\n## B\ntwice twice\n# C\nend")
  eq(notebook:keep_current_section_body_word_frequency_band("three_five"), false)
end)

test("removes words by frequency band in place", function()
  local Notebook = require("notebook.model")
  local source = "# A\n## B\ntwice twice keep\n# C\nend"
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = source },
  } })
  local cell = notebook.cells[1]
  cell.cursor = source:find("## B", 1, true)
  eq(notebook:remove_current_section_body_word_frequency_band("two"), true)
  eq(cell.source, "# A\n## B\nkeep\n# C\nend")
  eq(notebook:remove_current_section_body_word_frequency_band("two"), false)
end)

test("keeps paragraphs by length band in place", function()
  local Notebook = require("notebook.model")
  local short = string.rep("a", 20)
  local long = string.rep("b", 300)
  local source = "# A\n## B\n" .. short .. "\n\n" .. long .. "\n# C\nend"
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = source },
  } })
  local cell = notebook.cells[1]
  cell.cursor = source:find("## B", 1, true)
  eq(notebook:keep_current_section_body_paragraph_length_band("short"), true)
  eq(cell.source, "# A\n## B\n" .. short .. "\n# C\nend")
  eq(notebook:keep_current_section_body_paragraph_length_band("long"), false)
end)

test("removes paragraphs by length band in place", function()
  local Notebook = require("notebook.model")
  local short = string.rep("a", 20)
  local long = string.rep("b", 300)
  local source = "# A\n## B\n" .. short .. "\n\n" .. long .. "\n# C\nend"
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = source },
  } })
  local cell = notebook.cells[1]
  cell.cursor = source:find("## B", 1, true)
  eq(notebook:remove_current_section_body_paragraph_length_band("short"), true)
  eq(cell.source, "# A\n## B\n" .. long .. "\n# C\nend")
  eq(notebook:remove_current_section_body_paragraph_length_band("short"), false)
end)

test("keeps words by length band in place", function()
  local Notebook = require("notebook.model")
  local source = "# A\n## B\naa bbbb cccccc\n# C\nend"
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = source },
  } })
  local cell = notebook.cells[1]
  cell.cursor = source:find("## B", 1, true)
  eq(notebook:keep_current_section_body_word_length_band("tiny"), true)
  eq(cell.source, "# A\n## B\naa\n# C\nend")
  eq(notebook:keep_current_section_body_word_length_band("small"), false)
end)

test("removes words by length band in place", function()
  local Notebook = require("notebook.model")
  local source = "# A\n## B\naa bbbb cccccc\n# C\nend"
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = source },
  } })
  local cell = notebook.cells[1]
  cell.cursor = source:find("## B", 1, true)
  eq(notebook:remove_current_section_body_word_length_band("tiny"), true)
  eq(cell.source, "# A\n## B\nbbbb cccccc\n# C\nend")
  eq(notebook:remove_current_section_body_word_length_band("tiny"), false)
end)

test("keeps sentences by length band in place", function()
  local Notebook = require("notebook.model")
  local short = "short sentence."
  local long = string.rep("a", 220) .. "."
  local source = "# A\n## B\n" .. short .. " " .. long .. "\n# C\nend"
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = source },
  } })
  local cell = notebook.cells[1]
  cell.cursor = source:find("## B", 1, true)
  eq(notebook:keep_current_section_body_sentence_length_band("short"), true)
  eq(cell.source, "# A\n## B\n" .. short .. "\n# C\nend")
  eq(notebook:keep_current_section_body_sentence_length_band("huge"), false)
end)

test("removes sentences by length band in place", function()
  local Notebook = require("notebook.model")
  local short = "short sentence."
  local long = string.rep("a", 220) .. "."
  local source = "# A\n## B\n" .. short .. " " .. long .. "\n# C\nend"
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = source },
  } })
  local cell = notebook.cells[1]
  cell.cursor = source:find("## B", 1, true)
  eq(notebook:remove_current_section_body_sentence_length_band("short"), true)
  eq(cell.source, "# A\n## B\n" .. long .. "\n# C\nend")
  eq(notebook:remove_current_section_body_sentence_length_band("short"), false)
end)

test("keeps paragraphs by sentence count band in place", function()
  local Notebook = require("notebook.model")
  local one = "one sentence."
  local two = "one sentence. two sentence."
  local source = "# A\n## B\n" .. one .. "\n\n" .. two .. "\n# C\nend"
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = source },
  } })
  local cell = notebook.cells[1]
  cell.cursor = source:find("## B", 1, true)
  eq(notebook:keep_current_section_body_paragraph_sentence_band("one"), true)
  eq(cell.source, "# A\n## B\n" .. one .. "\n# C\nend")
  eq(notebook:keep_current_section_body_paragraph_sentence_band("two"), false)
end)

test("removes paragraphs by sentence count band in place", function()
  local Notebook = require("notebook.model")
  local one = "one sentence."
  local two = "one sentence. two sentence."
  local source = "# A\n## B\n" .. one .. "\n\n" .. two .. "\n# C\nend"
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = source },
  } })
  local cell = notebook.cells[1]
  cell.cursor = source:find("## B", 1, true)
  eq(notebook:remove_current_section_body_paragraph_sentence_band("one"), true)
  eq(cell.source, "# A\n## B\n" .. two .. "\n# C\nend")
  eq(notebook:remove_current_section_body_paragraph_sentence_band("one"), false)
end)

test("keeps lines by word count band in place", function()
  local Notebook = require("notebook.model")
  local tiny = "one two"
  local short = "one two three four five"
  local source = "# A\n## B\n" .. tiny .. "\n" .. short .. "\n# C\nend"
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = source },
  } })
  local cell = notebook.cells[1]
  cell.cursor = source:find("## B", 1, true)
  eq(notebook:keep_current_section_body_line_word_band("tiny"), true)
  eq(cell.source, "# A\n## B\n" .. tiny .. "\n# C\nend")
  eq(notebook:keep_current_section_body_line_word_band("short"), false)
end)

test("removes lines by word count band in place", function()
  local Notebook = require("notebook.model")
  local tiny = "one two"
  local short = "one two three four five"
  local source = "# A\n## B\n" .. tiny .. "\n" .. short .. "\n# C\nend"
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = source },
  } })
  local cell = notebook.cells[1]
  cell.cursor = source:find("## B", 1, true)
  eq(notebook:remove_current_section_body_line_word_band("tiny"), true)
  eq(cell.source, "# A\n## B\n" .. short .. "\n# C\nend")
  eq(notebook:remove_current_section_body_line_word_band("tiny"), false)
end)

test("keeps paragraphs by word count band in place", function()
  local Notebook = require("notebook.model")
  local tiny = "one two three."
  local short = "one two three four five six seven eight nine ten eleven."
  local source = "# A\n## B\n" .. tiny .. "\n\n" .. short .. "\n# C\nend"
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = source },
  } })
  local cell = notebook.cells[1]
  cell.cursor = source:find("## B", 1, true)
  eq(notebook:keep_current_section_body_paragraph_word_band("tiny"), true)
  eq(cell.source, "# A\n## B\n" .. tiny .. "\n# C\nend")
  eq(notebook:keep_current_section_body_paragraph_word_band("short"), false)
end)

test("removes paragraphs by word count band in place", function()
  local Notebook = require("notebook.model")
  local tiny = "one two three."
  local short = "one two three four five six seven eight nine ten eleven."
  local source = "# A\n## B\n" .. tiny .. "\n\n" .. short .. "\n# C\nend"
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = source },
  } })
  local cell = notebook.cells[1]
  cell.cursor = source:find("## B", 1, true)
  eq(notebook:remove_current_section_body_paragraph_word_band("tiny"), true)
  eq(cell.source, "# A\n## B\n" .. short .. "\n# C\nend")
  eq(notebook:remove_current_section_body_paragraph_word_band("tiny"), false)
end)

test("keeps sentences by word count band in place", function()
  local Notebook = require("notebook.model")
  local tiny = "one two three."
  local short = "s s s s s s s s."
  local source = "# A\n## B\n" .. tiny .. " " .. short .. "\n# C\nend"
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = source },
  } })
  local cell = notebook.cells[1]
  cell.cursor = source:find("## B", 1, true)
  eq(notebook:keep_current_section_body_sentence_word_band("tiny"), true)
  eq(cell.source, "# A\n## B\n" .. tiny .. "\n# C\nend")
  eq(notebook:keep_current_section_body_sentence_word_band("short"), false)
end)

test("removes sentences by word count band in place", function()
  local Notebook = require("notebook.model")
  local short = "s s s s s s s s."
  local source = "# A\n## B\none two three. " .. short .. "\n# C\nend"
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = source },
  } })
  local cell = notebook.cells[1]
  cell.cursor = source:find("## B", 1, true)
  eq(notebook:remove_current_section_body_sentence_word_band("tiny"), true)
  eq(cell.source, "# A\n## B\n" .. short .. "\n# C\nend")
  eq(notebook:remove_current_section_body_sentence_word_band("tiny"), false)
end)

test("keeps paragraphs by line count band in place", function()
  local Notebook = require("notebook.model")
  local source = "# A\n## B\none\n\ntwo\nline\n\nthree\nline\nline\n# C\nend"
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = source },
  } })
  local cell = notebook.cells[1]
  cell.cursor = source:find("## B", 1, true)
  eq(notebook:keep_current_section_body_paragraph_line_band("two"), true)
  eq(cell.source, "# A\n## B\ntwo\nline\n# C\nend")
  eq(notebook:keep_current_section_body_paragraph_line_band("one"), false)
end)

test("removes paragraphs by line count band in place", function()
  local Notebook = require("notebook.model")
  local source = "# A\n## B\none\n\ntwo\nline\n\nthree\nline\nline\n# C\nend"
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = source },
  } })
  local cell = notebook.cells[1]
  cell.cursor = source:find("## B", 1, true)
  eq(notebook:remove_current_section_body_paragraph_line_band("one"), true)
  eq(cell.source, "# A\n## B\ntwo\nline\n\nthree\nline\nline\n# C\nend")
  eq(notebook:remove_current_section_body_paragraph_line_band("one"), false)
end)

test("keeps lines by length bucket in section body in place", function()
  local Notebook = require("notebook.model")
  local medium = string.rep("m", 30)
  local long = string.rep("l", 50)
  local source = "# A\n## B\nshort\n" .. medium .. "\n" .. long .. "\n# C\nend"
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = source },
  } })
  local cell = notebook.cells[1]
  cell.cursor = source:find("## B", 1, true)
  eq(notebook:keep_current_section_body_length_bucket("medium"), true)
  eq(cell.source, "# A\n## B\n" .. medium .. "\n# C\nend")
  eq(notebook:keep_current_section_body_length_bucket("short"), false)
end)

test("arranges section paragraphs by extra orderings", function()
  local Notebook = require("notebook.model")
  local source = "# A\n## B\npara one\n\nmulti\nline\n\npara two words\n\nzz\n# C\nend"
  local function run(mode)
    local notebook = Notebook.new({ cells = {
      { kind = "markdown", source = source },
    } })
    local cell = notebook.cells[1]
    cell.cursor = source:find("## B", 1, true)
    eq(notebook:arrange_section_paragraphs(mode), true)
    return cell.source
  end
  eq(run("alpha_desc"), "# A\n## B\nzz\n\npara two words\n\npara one\n\nmulti\nline\n# C\nend")
  eq(run("length_desc"), "# A\n## B\npara two words\n\nmulti\nline\n\npara one\n\nzz\n# C\nend")
  eq(run("words_desc"), "# A\n## B\npara two words\n\nmulti\nline\n\npara one\n\nzz\n# C\nend")
  eq(run("lines"), "# A\n## B\npara one\n\npara two words\n\nzz\n\nmulti\nline\n# C\nend")
  eq(run("lines_desc"), "# A\n## B\nmulti\nline\n\npara one\n\npara two words\n\nzz\n# C\nend")
end)

test("arranges section body lines by extra orderings", function()
  local Notebook = require("notebook.model")
  local source = "# A\n## B\nzz\na\n  b b\nccc\n# C\nend"
  local function run(mode)
    local notebook = Notebook.new({ cells = {
      { kind = "markdown", source = source },
    } })
    local cell = notebook.cells[1]
    cell.cursor = source:find("## B", 1, true)
    eq(notebook:arrange_current_section_body_lines(mode), true)
    return cell.source
  end
  eq(run("alpha_desc"), "# A\n## B\nzz\nccc\na\n  b b\n# C\nend")
  eq(run("length_desc"), "# A\n## B\n  b b\nccc\nzz\na\n# C\nend")
  eq(run("words_asc"), "# A\n## B\na\nccc\nzz\n  b b\n# C\nend")
  eq(run("words_desc"), "# A\n## B\n  b b\na\nccc\nzz\n# C\nend")
  eq(run("indent"), "# A\n## B\na\nccc\nzz\n  b b\n# C\nend")
end)

test("removes lines by length bucket from section body in place", function()
  local Notebook = require("notebook.model")
  local medium = string.rep("m", 30)
  local source = "# A\n## B\nshort\n" .. medium .. "\n# C\nend"
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = source },
  } })
  local cell = notebook.cells[1]
  cell.cursor = source:find("## B", 1, true)
  eq(notebook:remove_current_section_body_length_bucket("medium"), true)
  eq(cell.source, "# A\n## B\nshort\n# C\nend")
  eq(notebook:remove_current_section_body_length_bucket("medium"), false)
end)

test("keeps only markup lines in section body in place", function()
  local Notebook = require("notebook.model")
  local source = "# A\n## B\n### inner\nplain\n- item\n# C\nend"
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = source },
  } })
  local cell = notebook.cells[1]
  cell.cursor = source:find("## B", 1, true)
  eq(notebook:keep_current_section_body_markup_lines("heading"), true)
  eq(cell.source, "# A\n## B\n### inner\n# C\nend")
  eq(notebook:keep_current_section_body_markup_lines("list"), false)
  local plain_source = "# A\n## B\nplain\n# C\nend"
  local plain = Notebook.new({ cells = {
    { kind = "markdown", source = plain_source },
  } })
  plain.cells[1].cursor = plain_source:find("## B", 1, true)
  eq(plain:keep_current_section_body_markup_lines("heading"), false)
end)

test("removes markup lines from section body in place", function()
  local Notebook = require("notebook.model")
  local source = "# A\n## B\n### inner\nplain\n# C\nend"
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = source },
  } })
  local cell = notebook.cells[1]
  cell.cursor = source:find("## B", 1, true)
  eq(notebook:remove_current_section_body_markup_lines("heading"), true)
  eq(cell.source, "# A\n## B\nplain\n# C\nend")
  eq(notebook:remove_current_section_body_markup_lines("heading"), false)
end)

test("strips number prefixes from section body in place", function()
  local Notebook = require("notebook.model")
  local source = "# A\n## B\n1: a\n2. b\n3) c\n# C\nend"
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = source },
  } })
  local cell = notebook.cells[1]
  cell.cursor = source:find("## B", 1, true)
  eq(notebook:strip_current_section_body_numbering("any"), true)
  eq(cell.source, "# A\n## B\na\nb\nc\n# C\nend")
  eq(notebook:strip_current_section_body_numbering("colon"), false)
end)

test("cleans punctuation, spacing, and caps in section body", function()
  local Notebook = require("notebook.model")
  local function run(body, mode)
    local source = "# A\ntext\n## B\n" .. body .. "\n# C\nend"
    local notebook = Notebook.new({ cells = {
      { kind = "markdown", source = source },
    } })
    local cell = notebook.cells[1]
    cell.cursor = source:find("## B", 1, true)
    local ok = notebook:cleanup_current_section_body_text(mode)
    return ok, cell.source
  end
  local ok, source = run("hello. world!", "capitalize")
  eq(ok, true)
  eq(source, "# A\ntext\n## B\nHello. World!\n# C\nend")
  ok, source = run("hello", "periods")
  eq(source, "# A\ntext\n## B\nhello.\n# C\nend")
  ok, source = run("hello , world !", "space-before-punctuation")
  eq(source, "# A\ntext\n## B\nhello, world!\n# C\nend")
  ok, source = run("Hello.World!Again", "space-after-sentence")
  eq(source, "# A\ntext\n## B\nHello. World! Again\n# C\nend")
  ok, source = run("a  \nb", "trim-line-ends")
  eq(source, "# A\ntext\n## B\na\nb\n# C\nend")
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = "# A\n## B\na\n# C\nend" },
  } })
  eq(notebook:cleanup_current_section_body_text("bogus"), false)
end)

test("trims, collapses, and toggles blank lines in section body", function()
  local Notebook = require("notebook.model")
  local source = "# A\ntext\n## B\n\n\na\n\n\nb\n# C\nend"
  local function fresh(text)
    local notebook = Notebook.new({ cells = {
      { kind = "markdown", source = text },
    } })
    local cell = notebook.cells[1]
    cell.cursor = text:find("## B", 1, true)
    return notebook, cell
  end
  local cases = {
    { "ltrim-blank", "# A\ntext\n## B\na\n\n\nb\n# C\nend" },
    { "collapse-blank", "# A\ntext\n## B\n\n\na\n\nb\n# C\nend" },
    { "no-blank", "# A\ntext\n## B\nab\n# C\nend" },
  }
  for _, case in ipairs(cases) do
    local notebook, cell = fresh(source)
    eq(notebook:cleanup_current_section_body(case[1]), true)
    eq(cell.source, case[2])
  end
  local notebook, cell = fresh("# A\n## B\na\n# C\nend")
  eq(notebook:cleanup_current_section_body("blank-after-heading"), true)
  eq(cell.source, "# A\n## B\n\na\n# C\nend")
  notebook, cell = fresh("# A\n## B\n\na\n# C\nend")
  eq(notebook:cleanup_current_section_body("unblank-after-heading"), true)
  eq(cell.source, "# A\n## B\na\n# C\nend")
  eq(notebook:cleanup_current_section_body("bogus"), false)
end)

test("indents, outdents, and trims section body lines", function()
  local Notebook = require("notebook.model")
  local source = "# A\ntext\n## B\na\n  b\n\tc  \n# C\nend"
  local function fresh()
    local notebook = Notebook.new({ cells = {
      { kind = "markdown", source = source },
    } })
    local cell = notebook.cells[1]
    cell.cursor = source:find("## B", 1, true)
    return notebook, cell
  end
  local cases = {
    { "indent", "  a\n    b\n  \tc  " },
    { "outdent", "a\nb\n\tc  " },
    { "ltrim", "a\nb\nc  " },
    { "tabs", "a\n  b\n  c  " },
  }
  for _, case in ipairs(cases) do
    local notebook, cell = fresh()
    eq(notebook:adjust_current_section_body_indent(case[1]), true)
    eq(cell.source, "# A\ntext\n## B\n" .. case[2] .. "\n# C\nend")
  end
  local rtrim_source = "# A\ntext\n## B\na  \n  b\n\tc\n# C\nend"
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = rtrim_source },
  } })
  local cell = notebook.cells[1]
  cell.cursor = rtrim_source:find("## B", 1, true)
  eq(notebook:adjust_current_section_body_indent("rtrim"), true)
  eq(cell.source, "# A\ntext\n## B\na\n  b\n\tc\n# C\nend")
  eq(notebook:adjust_current_section_body_indent("bogus"), false)
end)

test("reflows section body while preserving its heading", function()
  local Notebook = require("notebook.model")
  local source = "# A\ntext\n## B\none two\nthree four.\nFive six! seven\n# C\nend"
  local function fresh(text)
    local notebook = Notebook.new({ cells = {
      { kind = "markdown", source = text },
    } })
    local cell = notebook.cells[1]
    cell.cursor = text:find("## B", 1, true)
    return notebook, cell
  end
  local notebook, cell = fresh(source)
  eq(notebook:reflow_current_section_body("join"), true)
  eq(cell.source, "# A\ntext\n## B\none two three four. Five six! seven\n# C\nend")
  notebook, cell = fresh("# A\ntext\n## B\none   two\tthree\n# C\nend")
  eq(notebook:reflow_current_section_body("normalize"), true)
  eq(cell.source, "# A\ntext\n## B\none two three\n# C\nend")
  notebook, cell = fresh(source)
  eq(notebook:reflow_current_section_body("sentences"), true)
  eq(cell.source, "# A\ntext\n## B\none two\nthree four.\nFive six!\nseven\n# C\nend")
  notebook, cell = fresh("# A\ntext\n## B\none two three four five\n# C\nend")
  eq(notebook:reflow_current_section_body("wrap", 10), true)
  eq(cell.source, "# A\ntext\n## B\none two\nthree four\nfive\n# C\nend")
  eq(notebook:reflow_current_section_body("bogus"), false)
end)

test("sorts, reverses, dedupes, and numbers section body lines", function()
  local Notebook = require("notebook.model")
  local source = "# A\ntext\n## B\nb\na\nc\n# C\nend"
  local function fresh(text)
    local notebook = Notebook.new({ cells = {
      { kind = "markdown", source = text or source },
    } })
    local cell = notebook.cells[1]
    cell.cursor = (text or source):find("## B", 1, true)
    return notebook, cell
  end
  local cases = {
    { "alpha", "a\nb\nc" }, { "reverse", "c\na\nb" },
    { "length", "a\nb\nc" },
  }
  for _, case in ipairs(cases) do
    local notebook, cell = fresh()
    eq(notebook:arrange_current_section_body_lines(case[1]), true)
    eq(cell.source, "# A\ntext\n## B\n" .. case[2] .. "\n# C\nend")
  end
  local notebook, cell = fresh("# A\ntext\n## B\nb\na\nb\n# C\nend")
  eq(notebook:arrange_current_section_body_lines("dedupe"), true)
  eq(cell.source, "# A\ntext\n## B\nb\na\n# C\nend")
  notebook, cell = fresh()
  eq(notebook:arrange_current_section_body_lines("number"), true)
  eq(cell.source, "# A\ntext\n## B\n1. b\n2. a\n3. c\n# C\nend")
  eq(notebook:arrange_current_section_body_lines("bogus"), false)
end)

test("strips section body markup while preserving its heading", function()
  local Notebook = require("notebook.model")
  local source = "# A\ntext\n## B\n[link](url) [[Wiki]] #tag **bold** `code`\n# C\nend"
  local function fresh()
    local notebook = Notebook.new({ cells = {
      { kind = "markdown", source = source },
    } })
    local cell = notebook.cells[1]
    cell.cursor = source:find("## B", 1, true)
    return notebook, cell
  end
  local cases = {
    { "links", "link [[Wiki]] #tag **bold** `code`" },
    { "wiki", "[link](url) Wiki #tag **bold** `code`" },
    { "tags", "[link](url) [[Wiki]] **bold** `code`" },
    { "emphasis", "[link](url) [[Wiki]] #tag bold `code`" },
    { "code", "[link](url) [[Wiki]] #tag **bold** code" },
  }
  for _, case in ipairs(cases) do
    local notebook, cell = fresh()
    eq(notebook:strip_current_section_body(case[1]), true)
    eq(cell.source, "# A\ntext\n## B\n" .. case[2] .. "\n# C\nend")
  end
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = source },
  } })
  eq(notebook:strip_current_section_body("bogus"), false)
end)

test("converts section body to five callouts preserving heading", function()
  local Notebook = require("notebook.model")
  local source = "# A\ntext\n## B\none\ntwo\n# C\nend"
  local labels = {
    { "note", "NOTE" }, { "tip", "TIP" }, { "important", "IMPORTANT" },
    { "warning", "WARNING" }, { "caution", "CAUTION" },
  }
  for _, entry in ipairs(labels) do
    local notebook = Notebook.new({ cells = {
      { kind = "markdown", source = source },
    } })
    local cell = notebook.cells[1]
    cell.cursor = source:find("## B", 1, true)
    eq(notebook:set_current_section_body_callout(entry[1]), true)
    eq(cell.source, "# A\ntext\n## B\n> [!" .. entry[2] ..
      "]\n> one\n> two\n# C\nend")
  end
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = source },
  } })
  eq(notebook:set_current_section_body_callout("bogus"), false)
end)

test("prefixes section body while preserving its heading", function()
  local Notebook = require("notebook.model")
  local source = "# A\ntext\n## B\none\ntwo\n# C\nend"
  local function fresh(text)
    local notebook = Notebook.new({ cells = {
      { kind = "markdown", source = text },
    } })
    local cell = notebook.cells[1]
    cell.cursor = text:find("## B", 1, true)
    return notebook, cell
  end
  local cases = {
    { "quote", "> one\n> two" }, { "bullet", "- one\n- two" },
    { "ordered", "1. one\n2. two" }, { "task", "- [ ] one\n- [ ] two" },
  }
  for _, case in ipairs(cases) do
    local notebook, cell = fresh(source)
    eq(notebook:set_current_section_body_prefix(case[1]), true)
    eq(cell.source, "# A\ntext\n## B\n" .. case[2] .. "\n# C\nend")
  end
  local quoted = "# A\ntext\n## B\n> one\n> two\n# C\nend"
  local notebook, cell = fresh(quoted)
  eq(notebook:set_current_section_body_prefix("plain"), true)
  eq(cell.source, "# A\ntext\n## B\none\ntwo\n# C\nend")
  eq(notebook:set_current_section_body_prefix("bogus"), false)
end)

test("wraps section body in five styles while preserving heading", function()
  local Notebook = require("notebook.model")
  local source = "# A\ntext\n## B\nbody\n# C\nend"
  local function fresh()
    local notebook = Notebook.new({ cells = {
      { kind = "markdown", source = source },
    } })
    local cell = notebook.cells[1]
    cell.cursor = source:find("## B", 1, true)
    return notebook, cell
  end
  local cases = {
    { "bold", "**body**" }, { "italic", "*body*" },
    { "code", "`body`" }, { "strike", "~~body~~" },
    { "highlight", "==body==" },
  }
  for _, case in ipairs(cases) do
    local notebook, cell = fresh()
    eq(notebook:style_current_section_body(case[1]), true)
    eq(cell.source, "# A\ntext\n## B\n" .. case[2] .. "\n# C\nend")
  end
  local notebook, cell = fresh()
  eq(notebook:style_current_section_body("bold"), true)
  eq(notebook:style_current_section_body("bold"), true)
  eq(cell.source, source)
  eq(notebook:style_current_section_body("bogus"), false)
end)

test("transforms section body case while preserving its heading", function()
  local Notebook = require("notebook.model")
  local source = "# A\ntext\n## B\nhello WORLD.\n# C\nend"
  local function fresh()
    local notebook = Notebook.new({ cells = {
      { kind = "markdown", source = source },
    } })
    local cell = notebook.cells[1]
    cell.cursor = source:find("## B", 1, true)
    return notebook, cell
  end
  local cases = {
    { "upper", "HELLO WORLD." }, { "lower", "hello world." },
    { "title", "Hello World." }, { "sentence", "Hello world." },
    { "toggle", "HELLO world." },
  }
  for _, case in ipairs(cases) do
    local notebook, cell = fresh()
    eq(notebook:transform_current_section_body_case(case[1]), true)
    eq(cell.source, "# A\ntext\n## B\n" .. case[2] .. "\n# C\nend")
  end
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = source },
  } })
  eq(notebook:transform_current_section_body_case("bogus"), false)
end)

test("sorts, reverses, and dedupes section body paragraphs", function()
  local Notebook = require("notebook.model")
  local function arrange(source, mode)
    local notebook = Notebook.new({ cells = {
      { kind = "markdown", source = source },
    } })
    local ok = notebook:arrange_section_paragraphs(mode)
    return ok, notebook.cells[1].source
  end
  local ok, source = arrange("# A\nb\n\na\n\nc", "alpha")
  eq(ok, true)
  eq(source, "# A\na\n\nb\n\nc")
  ok, source = arrange("# A\nb\n\na\n\nc", "reverse")
  eq(source, "# A\nc\n\na\n\nb")
  ok, source = arrange("# A\nbbb\n\na\n\ncc", "length")
  eq(source, "# A\na\n\ncc\n\nbbb")
  ok, source = arrange("# A\na b c\n\none\n\ntwo three", "words")
  eq(source, "# A\none\n\ntwo three\n\na b c")
  ok, source = arrange("# A\nb\n\na\n\nb", "dedupe")
  eq(source, "# A\nb\n\na")
  eq(arrange("# A", "alpha"), false)
end)

test("strips section markup and replaces the current section", function()
  local text = "[label](url) [[Wiki]] #tag **bold** *italic* ~~strike~~ ==hl== `code`"
  eq(Format.section_strip(text, "links"),
    "label [[Wiki]] #tag **bold** *italic* ~~strike~~ ==hl== `code`")
  eq(Format.section_strip(text, "wiki"),
    "[label](url) Wiki #tag **bold** *italic* ~~strike~~ ==hl== `code`")
  eq(Format.section_strip(text, "tags"),
    "[label](url) [[Wiki]] **bold** *italic* ~~strike~~ ==hl== `code`")
  eq(Format.section_strip(text, "emphasis"),
    "[label](url) [[Wiki]] #tag bold italic strike hl `code`")
  eq(Format.section_strip(text, "code"),
    "[label](url) [[Wiki]] #tag **bold** *italic* ~~strike~~ ==hl== code")
  eq(Format.section_strip(text, "bogus"), nil)
  local Notebook = require("notebook.model")
  local source = "# A\ntext\n## B\n**bold**\n# C\nend"
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = source },
  } })
  local cell = notebook.cells[1]
  cell.cursor = source:find("## B", 1, true)
  eq(notebook:replace_current_section("## B\nplain"), true)
  eq(cell.source, "# A\ntext\n## B\nplain\n# C\nend")
end)

test("exports section markup lists for links, tags, fences, tables", function()
  local text = "# A\n[[Wiki]] [link](url) #tag #tag2\n```\ncode\n```\n| a | b |"
  eq(Format.section_markup_export(text, "markdown-links"), "- [link](url)")
  eq(Format.section_markup_export(text, "wiki-links"), "- [[Wiki]]")
  eq(Format.section_markup_export(text, "tags"), "#tag\n#tag2")
  eq(Format.section_markup_export(text, "fences"), "code")
  eq(Format.section_markup_export(text, "tables"), "| a | b |")
  eq(Format.section_markup_export(text, "bogus"), nil)
end)

test("counts section markup: links, wiki, tags, fences, table rows", function()
  local text = "# A\n[[Wiki]] [link](url) #tag\n```\ncode\n```\n| a | b |"
  local stats = Format.section_markup_stats(text)
  eq(stats.markdown_links, 1)
  eq(stats.wiki_links, 1)
  eq(stats.tags, 1)
  eq(stats.code_fences, 1)
  eq(stats.table_rows, 1)
  stats = Format.section_markup_stats("")
  eq(stats.markdown_links, 0)
  eq(stats.wiki_links, 0)
  eq(stats.tags, 0)
  eq(stats.code_fences, 0)
  eq(stats.table_rows, 0)
end)

test("finds first column containing first, last, longest, shortest, common words", function()
  local text = "x gamma beta\nbeta alpha"
  eq(Format.section_word_column(text, "first"), 1)
  eq(Format.section_word_column(text, "last"), 6)
  eq(Format.section_word_column(text, "longest"), 6)
  eq(Format.section_word_column(text, "shortest"), 1)
  eq(Format.section_word_column(text, "common"), 9)
  eq(Format.section_word_column("", "first"), nil)
end)

test("finds first line containing first, last, longest, shortest, common words", function()
  local text = "alpha\nbeta gamma\nbeta"
  eq(Format.section_word_line(text, "first"), 1)
  eq(Format.section_word_line(text, "last"), 2)
  eq(Format.section_word_line(text, "longest"), 1)
  eq(Format.section_word_line(text, "shortest"), 2)
  eq(Format.section_word_line(text, "common"), 2)
  eq(Format.section_word_line("", "first"), nil)
end)

test("counts occurrences of first, last, longest, shortest, common words", function()
  local text = "alpha beta gamma beta"
  eq(Format.section_word_occurrence_count(text, "first"), 1)
  eq(Format.section_word_occurrence_count(text, "last"), 2)
  eq(Format.section_word_occurrence_count(text, "longest"), 1)
  eq(Format.section_word_occurrence_count(text, "shortest"), 2)
  eq(Format.section_word_occurrence_count(text, "common"), 2)
  eq(Format.section_word_occurrence_count("", "first"), nil)
end)

test("keeps words by length band", function()
  local text = "aa bbbb cccccc ddddddddd eeeeeeeeeeeee\n\nkeep aa"
  eq(Format.section_keep_words_in_word_length_band(text, "tiny"),
    "aa\n\naa")
  eq(Format.section_keep_words_in_word_length_band(text, "huge"),
    "eeeeeeeeeeeee\n\n")
  eq(Format.section_keep_words_in_word_length_band(text, "bogus"), nil)
end)

test("removes words by length band", function()
  local text = "aa bbbb cccccc ddddddddd eeeeeeeeeeeee\n\nkeep aa"
  eq(Format.section_remove_words_in_word_length_band(text, "tiny"),
    "bbbb cccccc ddddddddd eeeeeeeeeeeee\n\nkeep")
  eq(Format.section_remove_words_in_word_length_band(text, "huge"),
    "aa bbbb cccccc ddddddddd\n\nkeep aa")
  eq(Format.section_remove_words_in_word_length_band(text, "bogus"), nil)
end)

test("filters words by ranged length bands", function()
  local words = {
    string.rep("a", 2), string.rep("b", 4), string.rep("c", 6),
    string.rep("d", 9), string.rep("e", 13),
  }
  local text = table.concat(words, " ")
  eq(Format.section_words_in_word_length_band(text, "tiny"), words[1])
  eq(Format.section_words_in_word_length_band(text, "small"), words[2])
  eq(Format.section_words_in_word_length_band(text, "medium"), words[3])
  eq(Format.section_words_in_word_length_band(text, "long"), words[4])
  eq(Format.section_words_in_word_length_band(text, "huge"), words[5])
  eq(Format.section_words_in_word_length_band("", "tiny"), "")
  eq(Format.section_words_in_word_length_band(text, "bogus"), nil)
end)

test("keeps words by frequency band", function()
  local tokens = {}
  local function add(word, count)
    for index = 1, count do tokens[#tokens + 1] = word end
  end
  add("twice", 2)
  add("four", 4)
  add("eight", 8)
  add("fifteen", 15)
  add("twentyfive", 25)
  local text = table.concat(tokens, " ")
  eq(Format.section_keep_words_in_frequency_band(text, "two"), "twice twice")
  local kept = Format.section_keep_words_in_frequency_band(text, "twenty_one_plus")
  eq(kept, string.rep("twentyfive ", 24) .. "twentyfive")
  eq(Format.section_keep_words_in_frequency_band(text, "bogus"), nil)
end)

test("removes lines by diagnostic marker", function()
  local lines = {
    "TODO: first item", "FIXME later", "Note: important",
    "notebook only", "WARNING: danger", "HACK around",
  }
  local text = table.concat(lines, "\n")
  eq(Format.section_remove_lines_with_marker(text, "TODO"),
    table.concat({ lines[2], lines[3], lines[4], lines[5], lines[6] }, "\n"))
  eq(Format.section_remove_lines_with_marker(text, "HACK"),
    table.concat({ lines[1], lines[2], lines[3], lines[4], lines[5] }, "\n"))
  eq(Format.section_remove_lines_with_marker(text, "OTHER"), nil)
end)

test("computes diagnostic marker line percentages", function()
  local text = table.concat({
    "TODO: first item", "FIXME later", "Note: important",
    "notebook only", "WARNING: danger", "HACK around", "plain",
  }, "\n")
  local stats = Format.section_marker_line_percentages(text)
  eq(math.abs(stats.todo - 100 / 7) < 0.001, true)
  eq(math.abs(stats.fixme - 100 / 7) < 0.001, true)
  eq(math.abs(stats.note - 100 / 7) < 0.001, true)
  eq(math.abs(stats.warning - 100 / 7) < 0.001, true)
  eq(math.abs(stats.hack - 100 / 7) < 0.001, true)
  stats = Format.section_marker_line_percentages("")
  eq(stats.todo, 0)
  eq(stats.hack, 0)
end)

test("counts lines by diagnostic marker", function()
  local text = table.concat({
    "TODO: first item", "FIXME later", "Note: important",
    "notebook only", "WARNING: danger", "HACK around",
  }, "\n") .. "\nTODO: second item"
  local counts = Format.section_marker_line_counts(text)
  eq(counts.todo, 2)
  eq(counts.fixme, 1)
  eq(counts.note, 1)
  eq(counts.warning, 1)
  eq(counts.hack, 1)
  counts = Format.section_marker_line_counts("")
  eq(counts.todo, 0)
  eq(counts.hack, 0)
end)

test("computes inline markup line percentages", function()
  local text = table.concat({
    "See [Docs](https://example.com)", "See [[Page]]", "Has #tag here",
    "Run `code` here", "This is **bold** text", "plain line",
  }, "\n")
  local stats = Format.section_inline_markup_line_percentages(text)
  eq(math.abs(stats.link - 100 / 6) < 0.001, true)
  eq(math.abs(stats.wiki - 100 / 6) < 0.001, true)
  eq(math.abs(stats.tag - 100 / 6) < 0.001, true)
  eq(math.abs(stats.code - 100 / 6) < 0.001, true)
  eq(math.abs(stats.emphasis - 100 / 6) < 0.001, true)
  stats = Format.section_inline_markup_line_percentages("")
  eq(stats.link, 0)
  eq(stats.emphasis, 0)
end)

test("counts lines by inline markup", function()
  local text = table.concat({
    "See [Docs](https://example.com)", "See [[Page]]", "Has #tag here",
    "Run `code` here", "This is **bold** text", "plain line",
  }, "\n")
  local counts = Format.section_inline_markup_line_counts(text)
  eq(counts.link, 1)
  eq(counts.wiki, 1)
  eq(counts.tag, 1)
  eq(counts.code, 1)
  eq(counts.emphasis, 1)
  counts = Format.section_inline_markup_line_counts("")
  eq(counts.link, 0)
  eq(counts.emphasis, 0)
end)

test("removes lines by inline markup", function()
  local lines = {
    "See [Docs](https://example.com)", "See [[Page]]", "Has #tag here",
    "Run `code` here", "This is **bold** text",
  }
  local text = table.concat(lines, "\n") .. "\nplain line"
  eq(Format.section_remove_inline_markup_lines(text, "link"),
    table.concat({ lines[2], lines[3], lines[4], lines[5], "plain line" }, "\n"))
  eq(Format.section_remove_inline_markup_lines(text, "emphasis"),
    table.concat({ lines[1], lines[2], lines[3], lines[4], "plain line" }, "\n"))
  eq(Format.section_remove_inline_markup_lines(text, "bogus"), nil)
end)

test("filters heading lines by level", function()
  local lines = {
    "# One", "## Two", "### Three", "#### Four", "##### Five",
    "###### Six", "plain line",
  }
  local text = table.concat(lines, "\n")
  eq(Format.section_heading_level_lines(text, "h1"), lines[1])
  eq(Format.section_heading_level_lines(text, "h2"), lines[2])
  eq(Format.section_heading_level_lines(text, "h3"), lines[3])
  eq(Format.section_heading_level_lines(text, "h4"), lines[4])
  eq(Format.section_heading_level_lines(text, "h5_plus"),
    lines[5] .. "\n" .. lines[6])
  eq(Format.section_heading_level_lines("", "h1"), "")
  eq(Format.section_heading_level_lines(text, "bogus"), nil)
end)

test("removes list lines by marker", function()
  local lines = {
    "- dash item", "* star item", "+ plus item", "1. dot item",
    "2) paren item", "plain line",
  }
  local text = table.concat(lines, "\n")
  eq(Format.section_remove_list_lines(text, "dash"),
    table.concat({ lines[2], lines[3], lines[4], lines[5], lines[6] }, "\n"))
  eq(Format.section_remove_list_lines(text, "ordered_paren"),
    table.concat({ lines[1], lines[2], lines[3], lines[4], lines[6] }, "\n"))
  eq(Format.section_remove_list_lines(text, "bogus"), nil)
end)

test("computes list line percentages", function()
  local text = table.concat({
    "- dash item", "* star item", "+ plus item", "1. dot item",
    "2) paren item", "plain line",
  }, "\n")
  local stats = Format.section_list_line_percentages(text)
  eq(math.abs(stats.dash - 100 / 6) < 0.001, true)
  eq(math.abs(stats.asterisk - 100 / 6) < 0.001, true)
  eq(math.abs(stats.plus - 100 / 6) < 0.001, true)
  eq(math.abs(stats.ordered_dot - 100 / 6) < 0.001, true)
  eq(math.abs(stats.ordered_paren - 100 / 6) < 0.001, true)
  stats = Format.section_list_line_percentages("")
  eq(stats.dash, 0)
  eq(stats.ordered_paren, 0)
end)

test("counts list lines by marker", function()
  local text = table.concat({
    "- dash item", "* star item", "+ plus item", "1. dot item",
    "2) paren item", "plain line",
  }, "\n")
  local counts = Format.section_list_line_counts(text)
  eq(counts.dash, 1)
  eq(counts.asterisk, 1)
  eq(counts.plus, 1)
  eq(counts.ordered_dot, 1)
  eq(counts.ordered_paren, 1)
  counts = Format.section_list_line_counts("")
  eq(counts.dash, 0)
  eq(counts.ordered_paren, 0)
end)

test("filters list lines by marker", function()
  local lines = {
    "- dash item", "* star item", "+ plus item", "1. dot item",
    "2) paren item", "plain line",
  }
  local text = table.concat(lines, "\n")
  eq(Format.section_list_lines(text, "dash"), lines[1])
  eq(Format.section_list_lines(text, "asterisk"), lines[2])
  eq(Format.section_list_lines(text, "plus"), lines[3])
  eq(Format.section_list_lines(text, "ordered_dot"), lines[4])
  eq(Format.section_list_lines(text, "ordered_paren"), lines[5])
  eq(Format.section_list_lines("", "dash"), "")
  eq(Format.section_list_lines(text, "bogus"), nil)
end)

test("removes sentences by ending punctuation", function()
  local text = "Stop. Wait... Really? Wow! What?! Plain"
  eq(Format.section_remove_sentences_with_ending(text, "period"),
    "Wait... Really? Wow! What?! Plain")
  eq(Format.section_remove_sentences_with_ending(text, "mixed"),
    "Stop. Wait... Really? Wow! Plain")
  eq(Format.section_remove_sentences_with_ending(text, "bogus"), nil)
end)

test("computes sentence ending percentages", function()
  local text = "Stop. Wait... Really? Wow! What?! Plain"
  local stats = Format.section_sentence_ending_percentages(text)
  eq(math.abs(stats.period - 100 / 6) < 0.001, true)
  eq(math.abs(stats.ellipsis - 100 / 6) < 0.001, true)
  eq(math.abs(stats.question - 100 / 6) < 0.001, true)
  eq(math.abs(stats.exclamation - 100 / 6) < 0.001, true)
  eq(math.abs(stats.mixed - 100 / 6) < 0.001, true)
  stats = Format.section_sentence_ending_percentages("")
  eq(stats.period, 0)
  eq(stats.mixed, 0)
end)

test("counts sentences by ending punctuation", function()
  local text = "Stop. Wait... Really? Wow! What?! Plain"
  local counts = Format.section_sentence_ending_counts(text)
  eq(counts.period, 1)
  eq(counts.ellipsis, 1)
  eq(counts.question, 1)
  eq(counts.exclamation, 1)
  eq(counts.mixed, 1)
  counts = Format.section_sentence_ending_counts("")
  eq(counts.period, 0)
  eq(counts.mixed, 0)
end)

test("filters sentences by ending punctuation", function()
  local text = "Stop. Wait... Really? Wow! What?! Plain"
  eq(Format.section_sentences_with_ending(text, "period"), "Stop.")
  eq(Format.section_sentences_with_ending(text, "ellipsis"), "Wait...")
  eq(Format.section_sentences_with_ending(text, "question"), "Really?")
  eq(Format.section_sentences_with_ending(text, "exclamation"), "Wow!")
  eq(Format.section_sentences_with_ending(text, "mixed"), "What?!")
  eq(Format.section_sentences_with_ending("", "period"), "")
  eq(Format.section_sentences_with_ending(text, "bogus"), nil)
end)

test("removes lines by URL scheme", function()
  local lines = {
    "See http://example.com", "Use https://example.com", "Get ftp://host/file",
    "Write mailto:user@example.com", "Open file:///tmp/data", "plain line",
  }
  local text = table.concat(lines, "\n")
  eq(Format.section_remove_url_lines(text, "http"),
    table.concat({ lines[2], lines[3], lines[4], lines[5], lines[6] }, "\n"))
  eq(Format.section_remove_url_lines(text, "file"),
    table.concat({ lines[1], lines[2], lines[3], lines[4], lines[6] }, "\n"))
  eq(Format.section_remove_url_lines(text, "bogus"), nil)
end)

test("computes URL line percentages", function()
  local text = table.concat({
    "See http://example.com", "Use https://example.com", "Get ftp://host/file",
    "Write mailto:user@example.com", "Open file:///tmp/data", "plain line",
  }, "\n")
  local stats = Format.section_url_line_percentages(text)
  eq(math.abs(stats.http - 100 / 6) < 0.001, true)
  eq(math.abs(stats.https - 100 / 6) < 0.001, true)
  eq(math.abs(stats.ftp - 100 / 6) < 0.001, true)
  eq(math.abs(stats.mailto - 100 / 6) < 0.001, true)
  eq(math.abs(stats.file - 100 / 6) < 0.001, true)
  stats = Format.section_url_line_percentages("")
  eq(stats.http, 0)
  eq(stats.file, 0)
end)

test("counts lines by URL scheme", function()
  local text = table.concat({
    "See http://example.com", "Use https://example.com", "Get ftp://host/file",
    "Write mailto:user@example.com", "Open file:///tmp/data", "plain line",
  }, "\n")
  local counts = Format.section_url_line_counts(text)
  eq(counts.http, 1)
  eq(counts.https, 1)
  eq(counts.ftp, 1)
  eq(counts.mailto, 1)
  eq(counts.file, 1)
  counts = Format.section_url_line_counts("")
  eq(counts.http, 0)
  eq(counts.file, 0)
end)

test("filters lines by URL scheme", function()
  local lines = {
    "See http://example.com", "Use https://example.com", "Get ftp://host/file",
    "Write mailto:user@example.com", "Open file:///tmp/data", "plain line",
  }
  local text = table.concat(lines, "\n")
  eq(Format.section_url_lines(text, "http"), lines[1])
  eq(Format.section_url_lines(text, "https"), lines[2])
  eq(Format.section_url_lines(text, "ftp"), lines[3])
  eq(Format.section_url_lines(text, "mailto"), lines[4])
  eq(Format.section_url_lines(text, "file"), lines[5])
  eq(Format.section_url_lines("", "https"), "")
  eq(Format.section_url_lines(text, "bogus"), nil)
end)

test("removes lines by whitespace", function()
  local lines = {
    "  indented", "plain", "trailing   ", "with\ttab", "double  space", "   ",
  }
  local text = table.concat(lines, "\n")
  eq(Format.section_remove_whitespace_lines(text, "indent"),
    table.concat({ lines[2], lines[3], lines[4], lines[5], lines[6] }, "\n"))
  eq(Format.section_remove_whitespace_lines(text, "whitespace_only"),
    table.concat({ lines[1], lines[2], lines[3], lines[4], lines[5] }, "\n"))
  eq(Format.section_remove_whitespace_lines(text, "bogus"), nil)
end)

test("computes line whitespace percentages", function()
  local lines = {
    "  indented", "plain", "trailing   ", "with\ttab", "double  space", "   ",
  }
  local text = table.concat(lines, "\n")
  local stats = Format.section_whitespace_line_percentages(text)
  eq(math.abs(stats.indent - 100 / 6) < 0.001, true)
  eq(math.abs(stats.trailing - 100 / 6) < 0.001, true)
  eq(math.abs(stats.tab - 100 / 6) < 0.001, true)
  eq(math.abs(stats.double_space - 200 / 6) < 0.001, true)
  eq(math.abs(stats.whitespace_only - 100 / 6) < 0.001, true)
  stats = Format.section_whitespace_line_percentages("")
  eq(stats.indent, 0)
  eq(stats.whitespace_only, 0)
end)

test("counts lines by whitespace", function()
  local lines = {
    "  indented", "plain", "trailing   ", "with\ttab", "double  space", "   ",
  }
  local text = table.concat(lines, "\n")
  local counts = Format.section_whitespace_line_counts(text)
  eq(counts.indent, 1)
  eq(counts.trailing, 1)
  eq(counts.tab, 1)
  eq(counts.double_space, 2)
  eq(counts.whitespace_only, 1)
  counts = Format.section_whitespace_line_counts("")
  eq(counts.indent, 0)
  eq(counts.whitespace_only, 0)
end)

test("filters lines by whitespace", function()
  local lines = {
    "  indented", "plain", "trailing   ", "with\ttab", "double  space", "   ",
  }
  local text = table.concat(lines, "\n")
  eq(Format.section_whitespace_lines(text, "indent"), lines[1])
  eq(Format.section_whitespace_lines(text, "trailing"), lines[3])
  eq(Format.section_whitespace_lines(text, "tab"), lines[4])
  eq(Format.section_whitespace_lines(text, "double_space"),
    lines[3] .. "\n" .. lines[5])
  eq(Format.section_whitespace_lines(text, "whitespace_only"), lines[6])
  eq(Format.section_whitespace_lines("", "indent"), "")
  eq(Format.section_whitespace_lines(text, "bogus"), nil)
end)

test("removes words by symbol", function()
  local text = "well-known snake_case don't file.txt a/b plain"
  eq(Format.section_remove_words_with_symbol(text, "hyphen"),
    "snake_case don't file.txt a/b plain")
  eq(Format.section_remove_words_with_symbol(text, "underscore"),
    "well-known don't file.txt a/b plain")
  eq(Format.section_remove_words_with_symbol(text, "apostrophe"),
    "well-known snake_case file.txt a/b plain")
  eq(Format.section_remove_words_with_symbol(text, "dot"),
    "well-known snake_case don't a/b plain")
  eq(Format.section_remove_words_with_symbol(text, "slash"),
    "well-known snake_case don't file.txt plain")
  eq(Format.section_remove_words_with_symbol(text, "bogus"), nil)
end)

test("computes word symbol percentages", function()
  local text = "well-known snake_case don't file.txt a/b plain"
  local stats = Format.section_symbol_word_percentages(text)
  eq(math.abs(stats.hyphen - 100 / 6) < 0.001, true)
  eq(math.abs(stats.underscore - 100 / 6) < 0.001, true)
  eq(math.abs(stats.apostrophe - 100 / 6) < 0.001, true)
  eq(math.abs(stats.dot - 100 / 6) < 0.001, true)
  eq(math.abs(stats.slash - 100 / 6) < 0.001, true)
  stats = Format.section_symbol_word_percentages("")
  eq(stats.hyphen, 0)
  eq(stats.slash, 0)
end)

test("counts words by symbol", function()
  local text = "well-known snake_case don't file.txt a/b plain"
  local counts = Format.section_symbol_word_counts(text)
  eq(counts.hyphen, 1)
  eq(counts.underscore, 1)
  eq(counts.apostrophe, 1)
  eq(counts.dot, 1)
  eq(counts.slash, 1)
  counts = Format.section_symbol_word_counts("")
  eq(counts.hyphen, 0)
  eq(counts.slash, 0)
end)

test("filters words by symbol", function()
  local text = "well-known snake_case don't file.txt a/b plain"
  eq(Format.section_words_with_symbol(text, "hyphen"), "well-known")
  eq(Format.section_words_with_symbol(text, "underscore"), "snake_case")
  eq(Format.section_words_with_symbol(text, "apostrophe"), "don't")
  eq(Format.section_words_with_symbol(text, "dot"), "file.txt")
  eq(Format.section_words_with_symbol(text, "slash"), "a/b")
  eq(Format.section_words_with_symbol("", "hyphen"), "")
  eq(Format.section_words_with_symbol(text, "bogus"), nil)
end)

test("removes words by case shape", function()
  local text = "TODO API\nhello world\nHello World\nGitHub iPhone\nv2 123\n"
  eq(Format.section_remove_words_in_case_band(text, "uppercase"),
    "\nhello world\nHello World\nGitHub iPhone\nv2 123")
  eq(Format.section_remove_words_in_case_band(text, "lowercase"),
    "TODO API\n\nHello World\nGitHub iPhone\n123")
  eq(Format.section_remove_words_in_case_band(text, "mixed"),
    "TODO API\nhello world\nHello World\n\nv2 123")
  eq(Format.section_remove_words_in_case_band(text, "numeric"),
    "TODO API\nhello world\nHello World\nGitHub iPhone\n")
  eq(Format.section_remove_words_in_case_band(text, "bogus"), nil)
end)

test("computes word case percentages", function()
  local text = "TODO API\nhello world\nHello World\nGitHub iPhone\nv2 123\n"
  local stats = Format.section_word_case_percentages(text)
  eq(stats.uppercase, 20)
  eq(stats.lowercase, 30)
  eq(stats.mixed, 20)
  eq(stats.alpha, 80)
  eq(stats.digit_only, 10)
  stats = Format.section_word_case_percentages("")
  eq(stats.uppercase, 0)
  eq(stats.alpha, 0)
  eq(stats.digit_only, 0)
end)

test("counts words by case shape", function()
  local text = "TODO API\nhello world\nHello World\nGitHub iPhone\nv2 123\n"
  local counts = Format.section_word_case_counts(text)
  eq(counts.uppercase, 2)
  eq(counts.lowercase, 3)
  eq(counts.capitalized, 2)
  eq(counts.mixed, 2)
  eq(counts.numeric, 2)
  counts = Format.section_word_case_counts("")
  eq(counts.uppercase, 0)
  eq(counts.numeric, 0)
end)

test("filters words by case shape", function()
  local text = "TODO API\nhello world\nHello World\nGitHub iPhone\nv2 123\n"
  eq(Format.section_words_in_case_band(text, "uppercase"), "TODO\nAPI")
  eq(Format.section_words_in_case_band(text, "lowercase"),
    "hello\nworld\nv2")
  eq(Format.section_words_in_case_band(text, "capitalized"),
    "Hello\nWorld")
  eq(Format.section_words_in_case_band(text, "mixed"),
    "GitHub\niPhone")
  eq(Format.section_words_in_case_band(text, "numeric"), "v2\n123")
  eq(Format.section_words_in_case_band("", "uppercase"), "")
  eq(Format.section_words_in_case_band(text, "bogus"), nil)
end)

test("filters lines by inline markup", function()
  local lines = {
    "See [Docs](https://example.com)", "See [[Page]]", "Has #tag here",
    "Run `code` here", "This is **bold** text",
  }
  local text = table.concat(lines, "\n") .. "\nplain line"
  eq(Format.section_inline_markup_lines(text, "link"), lines[1])
  eq(Format.section_inline_markup_lines(text, "wiki"), lines[2])
  eq(Format.section_inline_markup_lines(text, "tag"), lines[3])
  eq(Format.section_inline_markup_lines(text, "code"), lines[4])
  eq(Format.section_inline_markup_lines(text, "emphasis"), lines[5])
  eq(Format.section_inline_markup_lines("", "link"), "")
  eq(Format.section_inline_markup_lines(text, "bogus"), nil)
end)

test("filters lines by diagnostic marker", function()
  local text = table.concat({
    "TODO: first item", "FIXME later", "Note: important",
    "notebook only", "WARNING: danger", "HACK around",
  }, "\n")
  eq(Format.section_lines_with_marker(text, "TODO"), "TODO: first item")
  eq(Format.section_lines_with_marker(text, "FIXME"), "FIXME later")
  eq(Format.section_lines_with_marker(text, "NOTE"), "Note: important")
  eq(Format.section_lines_with_marker(text, "WARNING"), "WARNING: danger")
  eq(Format.section_lines_with_marker(text, "HACK"), "HACK around")
  eq(Format.section_lines_with_marker("", "TODO"), "")
  eq(Format.section_lines_with_marker(text, "OTHER"), nil)
end)

test("removes lines by ending punctuation", function()
  local lines = {
    "Statement.", "Question?", "Exclamation!", "Label:", "Semi;",
  }
  local text = table.concat(lines, "\n") .. "\nplain"
  eq(Format.section_remove_lines_ending_with(text, "."),
    table.concat({ lines[2], lines[3], lines[4], lines[5], "plain" }, "\n"))
  eq(Format.section_remove_lines_ending_with(text, ";"),
    table.concat({ lines[1], lines[2], lines[3], lines[4], "plain" }, "\n"))
  eq(Format.section_remove_lines_ending_with(text, "@"), nil)
end)

test("computes line ending punctuation percentages", function()
  local text = table.concat({
    "Statement.", "Question?", "Exclamation!", "Label:", "Semi;",
  }, "\n") .. "\nplain\n\n"
  local stats = Format.section_line_ending_percentages(text)
  eq(math.abs(stats.period - 100 / 6) < 0.001, true)
  eq(math.abs(stats.question - 100 / 6) < 0.001, true)
  eq(math.abs(stats.exclamation - 100 / 6) < 0.001, true)
  eq(math.abs(stats.colon - 100 / 6) < 0.001, true)
  eq(math.abs(stats.semicolon - 100 / 6) < 0.001, true)
  stats = Format.section_line_ending_percentages("")
  eq(stats.period, 0)
  eq(stats.semicolon, 0)
end)

test("counts lines by ending punctuation", function()
  local text = table.concat({
    "Statement.", "Question?", "Exclamation!", "Label:", "Semi;",
  }, "\n") .. "\nplain\n"
  local counts = Format.section_line_ending_counts(text)
  eq(counts.period, 1)
  eq(counts.question, 1)
  eq(counts.exclamation, 1)
  eq(counts.colon, 1)
  eq(counts.semicolon, 1)
  counts = Format.section_line_ending_counts("")
  eq(counts.period, 0)
  eq(counts.semicolon, 0)
end)

test("filters lines by ending punctuation", function()
  local lines = {
    "Statement.", "Question?", "Exclamation!", "Label:", "Semi;",
  }
  local text = table.concat(lines, "\n") .. "\nplain"
  eq(Format.section_lines_ending_with(text, "."), lines[1])
  eq(Format.section_lines_ending_with(text, "?"), lines[2])
  eq(Format.section_lines_ending_with(text, "!"), lines[3])
  eq(Format.section_lines_ending_with(text, ":"), lines[4])
  eq(Format.section_lines_ending_with(text, ";"), lines[5])
  eq(Format.section_lines_ending_with("", "."), "")
  eq(Format.section_lines_ending_with(text, "@"), nil)
end)

test("removes words by frequency band", function()
  local tokens = {}
  local function add(word, count)
    for index = 1, count do tokens[#tokens + 1] = word end
  end
  add("twice", 2)
  add("four", 4)
  add("eight", 8)
  add("fifteen", 15)
  add("twentyfive", 25)
  local text = table.concat(tokens, " ")
  local function remaining(skip)
    local result = {}
    for _, token in ipairs(tokens) do
      if token ~= skip then result[#result + 1] = token end
    end
    return table.concat(result, " ")
  end
  eq(Format.section_remove_words_in_frequency_band(text, "two"),
    remaining("twice"))
  eq(Format.section_remove_words_in_frequency_band(text, "twenty_one_plus"),
    remaining("twentyfive"))
  eq(Format.section_remove_words_in_frequency_band(text, "bogus"), nil)
end)

test("filters words by frequency band", function()
  local tokens = {}
  local function add(word, count)
    for index = 1, count do tokens[#tokens + 1] = word end
  end
  add("twice", 2)
  add("four", 4)
  add("eight", 8)
  add("fifteen", 15)
  add("twentyfive", 25)
  local text = table.concat(tokens, " ")
  eq(Format.section_words_in_frequency_band(text, "two"), "twice")
  eq(Format.section_words_in_frequency_band(text, "three_five"), "four")
  eq(Format.section_words_in_frequency_band(text, "six_ten"), "eight")
  eq(Format.section_words_in_frequency_band(text, "eleven_twenty"), "fifteen")
  eq(Format.section_words_in_frequency_band(text, "twenty_one_plus"), "twentyfive")
  eq(Format.section_words_in_frequency_band("", "two"), "")
  eq(Format.section_words_in_frequency_band(text, "bogus"), nil)
end)

test("computes word frequency band percentages", function()
  local tokens = {}
  local function add(word, count)
    for index = 1, count do tokens[#tokens + 1] = word end
  end
  add("twice", 2)
  add("four", 4)
  add("eight", 8)
  add("fifteen", 15)
  add("twentyfive", 25)
  local stats = Format.section_word_frequency_band_percentages(
    table.concat(tokens, " "))
  eq(stats.two, 20)
  eq(stats.three_five, 20)
  eq(stats.six_ten, 20)
  eq(stats.eleven_twenty, 20)
  eq(stats.twenty_one_plus, 20)
  stats = Format.section_word_frequency_band_percentages("")
  eq(stats.two, 0)
  eq(stats.twenty_one_plus, 0)
end)

test("counts words by frequency band", function()
  local tokens = {}
  local function add(word, count)
    for index = 1, count do tokens[#tokens + 1] = word end
  end
  add("twice", 2)
  add("four", 4)
  add("eight", 8)
  add("fifteen", 15)
  add("twentyfive", 25)
  local counts = Format.section_word_frequency_band_counts(
    table.concat(tokens, " "))
  eq(counts.two, 1)
  eq(counts.three_five, 1)
  eq(counts.six_ten, 1)
  eq(counts.eleven_twenty, 1)
  eq(counts.twenty_one_plus, 1)
  counts = Format.section_word_frequency_band_counts("")
  eq(counts.two, 0)
  eq(counts.twenty_one_plus, 0)
end)

test("counts words in length buckets", function()
  local words = {
    string.rep("a", 2), string.rep("b", 4), string.rep("c", 6),
    string.rep("d", 9), string.rep("e", 13),
  }
  local counts = Format.section_word_length_counts(table.concat(words, " "))
  eq(counts.tiny, 1)
  eq(counts.small, 1)
  eq(counts.medium, 1)
  eq(counts.long, 1)
  eq(counts.huge, 1)
  counts = Format.section_word_length_counts("")
  eq(counts.tiny, 0)
  eq(counts.huge, 0)
end)

test("computes word length bucket percentages", function()
  local words = {
    string.rep("a", 2), string.rep("b", 4), string.rep("c", 6),
    string.rep("d", 9), string.rep("e", 13),
  }
  local stats = Format.section_word_length_percentages(table.concat(words, " "))
  eq(stats.tiny, 20)
  eq(stats.small, 20)
  eq(stats.medium, 20)
  eq(stats.long, 20)
  eq(stats.huge, 20)
  stats = Format.section_word_length_percentages("")
  eq(stats.tiny, 0)
  eq(stats.huge, 0)
end)

test("filters words by length bucket", function()
  local words = {
    string.rep("a", 3), string.rep("b", 5), string.rep("c", 8),
    string.rep("d", 12), string.rep("e", 18),
  }
  local text = table.concat(words, " ")
  eq(Format.section_words_in_length_bucket(text, "short"), words[1])
  eq(Format.section_words_in_length_bucket(text, "medium"), words[2])
  eq(Format.section_words_in_length_bucket(text, "long"), words[3])
  eq(Format.section_words_in_length_bucket(text, "very_long"), words[4])
  eq(Format.section_words_in_length_bucket(text, "huge"), words[5])
  eq(Format.section_words_in_length_bucket("", "short"), "")
  eq(Format.section_words_in_length_bucket(text, "bogus"), nil)
end)

test("extracts head and tail section body words", function()
  local words = {}
  for index = 1, 12 do words[index] = "w" .. index end
  local text = table.concat(words, " ")
  eq(Format.section_head_words(text, 5), "w1 w2 w3 w4 w5")
  eq(Format.section_head_words(text, 10), "w1 w2 w3 w4 w5 w6 w7 w8 w9 w10")
  eq(Format.section_tail_words(text, 5), "w8 w9 w10 w11 w12")
  eq(Format.section_tail_words(text, 10), "w3 w4 w5 w6 w7 w8 w9 w10 w11 w12")
  eq(Format.section_head_words("", 5), "")
  eq(Format.section_tail_words("", 5), "")
  eq(Format.section_head_words("a b", 5), "a b")
end)

test("keeps sentences by length band", function()
  local function sentence(marker, length)
    return string.rep(marker, length - 1) .. "."
  end
  local sentences = {
    sentence("a", 30), sentence("b", 60), sentence("c", 100),
    sentence("d", 150), sentence("e", 250),
  }
  local text = table.concat(sentences, " ")
  eq(Format.section_keep_sentences_in_length_band(text, "short"), sentences[1])
  eq(Format.section_keep_sentences_in_length_band(text, "huge"), sentences[5])
  eq(Format.section_keep_sentences_in_length_band("", "short"), "")
  eq(Format.section_keep_sentences_in_length_band(text, "bogus"), nil)
end)

test("removes sentences by length band", function()
  local function sentence(marker, length)
    return string.rep(marker, length - 1) .. "."
  end
  local sentences = {
    sentence("a", 30), sentence("b", 60), sentence("c", 100),
    sentence("d", 150), sentence("e", 250),
  }
  local text = table.concat(sentences, " ")
  eq(Format.section_remove_sentences_in_length_band(text, "short"),
    table.concat({ sentences[2], sentences[3], sentences[4], sentences[5] }, " "))
  eq(Format.section_remove_sentences_in_length_band(text, "huge"),
    table.concat({ sentences[1], sentences[2], sentences[3], sentences[4] }, " "))
  eq(Format.section_remove_sentences_in_length_band(text, "bogus"), nil)
end)

test("computes sentence length band percentages", function()
  local function sentence(marker, length)
    return string.rep(marker, length - 1) .. "."
  end
  local sentences = {
    sentence("a", 30), sentence("b", 60), sentence("c", 100),
    sentence("d", 150), sentence("e", 250),
  }
  local stats = Format.section_sentence_length_percentages(
    table.concat(sentences, " "))
  eq(stats.short, 20)
  eq(stats.medium, 20)
  eq(stats.long, 20)
  eq(stats.very_long, 20)
  eq(stats.huge, 20)
  stats = Format.section_sentence_length_percentages("")
  eq(stats.short, 0)
  eq(stats.huge, 0)
end)

test("counts sentences by length band", function()
  local function sentence(marker, length)
    return string.rep(marker, length - 1) .. "."
  end
  local sentences = {
    sentence("a", 30), sentence("b", 60), sentence("c", 100),
    sentence("d", 150), sentence("e", 250),
  }
  local text = table.concat(sentences, " ")
  local counts = Format.section_sentence_length_counts(text)
  eq(counts.short, 1)
  eq(counts.medium, 1)
  eq(counts.long, 1)
  eq(counts.very_long, 1)
  eq(counts.huge, 1)
  counts = Format.section_sentence_length_counts("")
  eq(counts.short, 0)
  eq(counts.huge, 0)
end)

test("filters sentences by length band", function()
  local function sentence(marker, length)
    return string.rep(marker, length - 1) .. "."
  end
  local sentences = {
    sentence("a", 30), sentence("b", 60), sentence("c", 100),
    sentence("d", 150), sentence("e", 250),
  }
  local text = table.concat(sentences, " ")
  eq(Format.section_sentences_in_length_band(text, "short"), sentences[1])
  eq(Format.section_sentences_in_length_band(text, "medium"), sentences[2])
  eq(Format.section_sentences_in_length_band(text, "long"), sentences[3])
  eq(Format.section_sentences_in_length_band(text, "very_long"), sentences[4])
  eq(Format.section_sentences_in_length_band(text, "huge"), sentences[5])
  eq(Format.section_sentences_in_length_band("", "short"), "")
  eq(Format.section_sentences_in_length_band(text, "bogus"), nil)
end)

test("keeps sentences by word count band", function()
  local function sentence(marker, count)
    local words = {}
    for index = 1, count do words[index] = marker end
    return table.concat(words, " ") .. "."
  end
  local sentences = {
    sentence("t", 3), sentence("s", 8), sentence("m", 15),
    sentence("l", 30), sentence("h", 45),
  }
  local text = table.concat(sentences, " ")
  eq(Format.section_keep_sentences_in_word_count_band(text, "tiny"), sentences[1])
  eq(Format.section_keep_sentences_in_word_count_band(text, "huge"), sentences[5])
  eq(Format.section_keep_sentences_in_word_count_band("", "tiny"), "")
  eq(Format.section_keep_sentences_in_word_count_band(text, "bogus"), nil)
end)

test("removes sentences by word count band", function()
  local function sentence(marker, count)
    local words = {}
    for index = 1, count do words[index] = marker end
    return table.concat(words, " ") .. "."
  end
  local sentences = {
    sentence("t", 3), sentence("s", 8), sentence("m", 15),
    sentence("l", 30), sentence("h", 45),
  }
  local text = table.concat(sentences, " ")
  eq(Format.section_remove_sentences_in_word_count_band(text, "tiny"),
    table.concat({ sentences[2], sentences[3], sentences[4], sentences[5] }, " "))
  eq(Format.section_remove_sentences_in_word_count_band(text, "huge"),
    table.concat({ sentences[1], sentences[2], sentences[3], sentences[4] }, " "))
  eq(Format.section_remove_sentences_in_word_count_band(text, "bogus"), nil)
end)

test("counts sentences by word count band", function()
  local function sentence(marker, count)
    local words = {}
    for index = 1, count do words[index] = marker end
    return table.concat(words, " ") .. "."
  end
  local sentences = {
    sentence("t", 3), sentence("s", 8), sentence("m", 15),
    sentence("l", 30), sentence("h", 45),
  }
  local counts = Format.section_sentence_word_count_counts(
    table.concat(sentences, " "))
  eq(counts.tiny, 1)
  eq(counts.short, 1)
  eq(counts.medium, 1)
  eq(counts.long, 1)
  eq(counts.huge, 1)
  counts = Format.section_sentence_word_count_counts("")
  eq(counts.tiny, 0)
  eq(counts.huge, 0)
end)

test("computes sentence word count band percentages", function()
  local function sentence(marker, count)
    local words = {}
    for index = 1, count do words[index] = marker end
    return table.concat(words, " ") .. "."
  end
  local sentences = {
    sentence("t", 3), sentence("s", 8), sentence("m", 15),
    sentence("l", 30), sentence("h", 45),
  }
  local stats = Format.section_sentence_word_count_percentages(
    table.concat(sentences, " "))
  eq(stats.tiny, 20)
  eq(stats.short, 20)
  eq(stats.medium, 20)
  eq(stats.long, 20)
  eq(stats.huge, 20)
  stats = Format.section_sentence_word_count_percentages("")
  eq(stats.tiny, 0)
  eq(stats.huge, 0)
end)

test("filters sentences by word count band", function()
  local function sentence(marker, count)
    local words = {}
    for index = 1, count do words[index] = marker end
    return table.concat(words, " ") .. "."
  end
  local sentences = {
    sentence("t", 3), sentence("s", 8), sentence("m", 15),
    sentence("l", 30), sentence("h", 45),
  }
  local text = table.concat(sentences, " ")
  eq(Format.section_sentences_in_word_count_band(text, "tiny"), sentences[1])
  eq(Format.section_sentences_in_word_count_band(text, "short"), sentences[2])
  eq(Format.section_sentences_in_word_count_band(text, "medium"), sentences[3])
  eq(Format.section_sentences_in_word_count_band(text, "long"), sentences[4])
  eq(Format.section_sentences_in_word_count_band(text, "huge"), sentences[5])
  eq(Format.section_sentences_in_word_count_band("", "tiny"), "")
  eq(Format.section_sentences_in_word_count_band(text, "bogus"), nil)
end)

test("extracts head and tail section body sentences", function()
  local text = "One. Two! Three? Four."
  eq(Format.section_head_sentences(text, 3), "One. Two! Three?")
  eq(Format.section_head_sentences(text, 5), "One. Two! Three? Four.")
  eq(Format.section_tail_sentences(text, 2), "Three? Four.")
  eq(Format.section_tail_sentences(text, 5), "One. Two! Three? Four.")
  eq(Format.section_head_sentences("", 3), "")
  eq(Format.section_tail_sentences("", 3), "")
end)

test("computes paragraph line count band percentages", function()
  local function paragraph(lines)
    local parts = {}
    for index = 1, lines do parts[index] = "line" end
    return table.concat(parts, "\n")
  end
  local text = table.concat({
    paragraph(1), paragraph(2), paragraph(4), paragraph(8), paragraph(12),
  }, "\n\n")
  local stats = Format.section_paragraph_line_percentages(text)
  eq(stats.one, 20)
  eq(stats.two, 20)
  eq(stats.three_five, 20)
  eq(stats.six_ten, 20)
  eq(stats.eleven_plus, 20)
  stats = Format.section_paragraph_line_percentages("")
  eq(stats.one, 0)
  eq(stats.eleven_plus, 0)
end)

test("computes paragraph word count band percentages", function()
  local function paragraph(name, words)
    local parts = { name }
    for index = 2, words do parts[index] = "w" end
    return table.concat(parts, " ")
  end
  local text = table.concat({
    paragraph("tiny", 5), paragraph("short", 15),
    paragraph("medium", 35), paragraph("long", 70),
    paragraph("huge", 120),
  }, "\n\n")
  local stats = Format.section_paragraph_word_count_percentages(text)
  eq(stats.tiny, 20)
  eq(stats.short, 20)
  eq(stats.medium, 20)
  eq(stats.long, 20)
  eq(stats.huge, 20)
  stats = Format.section_paragraph_word_count_percentages("")
  eq(stats.tiny, 0)
  eq(stats.huge, 0)
end)

test("counts paragraphs by word count band", function()
  local function paragraph(name, words)
    local parts = { name }
    for index = 2, words do parts[index] = "w" end
    return table.concat(parts, " ")
  end
  local text = table.concat({
    paragraph("tiny", 5), paragraph("short", 15),
    paragraph("medium", 35), paragraph("long", 70),
    paragraph("huge", 120),
  }, "\n\n")
  local counts = Format.section_paragraph_word_count_counts(text)
  eq(counts.tiny, 1)
  eq(counts.short, 1)
  eq(counts.medium, 1)
  eq(counts.long, 1)
  eq(counts.huge, 1)
  counts = Format.section_paragraph_word_count_counts("")
  eq(counts.tiny, 0)
  eq(counts.huge, 0)
end)

test("removes paragraphs by word count band", function()
  local function paragraph(name, words)
    local parts = { name }
    for index = 2, words do parts[index] = "w" end
    return table.concat(parts, " ")
  end
  local paragraphs = {
    paragraph("tiny", 5), paragraph("short", 15), paragraph("medium", 35),
    paragraph("long", 70), paragraph("huge", 120),
  }
  local text = table.concat(paragraphs, "\n\n")
  eq(Format.section_remove_paragraphs_in_word_count_band(text, "tiny"),
    table.concat({ paragraphs[2], paragraphs[3], paragraphs[4], paragraphs[5] }, "\n\n"))
  eq(Format.section_remove_paragraphs_in_word_count_band(text, "huge"),
    table.concat({ paragraphs[1], paragraphs[2], paragraphs[3], paragraphs[4] }, "\n\n"))
  eq(Format.section_remove_paragraphs_in_word_count_band(text, "bogus"), nil)
end)

test("computes paragraph sentence count band percentages", function()
  local function paragraph(name, count)
    local sentences = {}
    for index = 1, count do
      sentences[index] = name .. " sentence " .. index .. "."
    end
    return table.concat(sentences, " ")
  end
  local text = table.concat({
    paragraph("one", 1), paragraph("two", 2), paragraph("four", 4),
    paragraph("eight", 8), paragraph("twelve", 12),
  }, "\n\n")
  local stats = Format.section_paragraph_sentence_count_percentages(text)
  eq(stats.one, 20)
  eq(stats.two, 20)
  eq(stats.three_five, 20)
  eq(stats.six_ten, 20)
  eq(stats.eleven_plus, 20)
  stats = Format.section_paragraph_sentence_count_percentages("")
  eq(stats.one, 0)
  eq(stats.eleven_plus, 0)
end)

test("removes paragraphs by sentence count band", function()
  local function paragraph(name, count)
    local sentences = {}
    for index = 1, count do
      sentences[index] = name .. " sentence " .. index .. "."
    end
    return table.concat(sentences, " ")
  end
  local paragraphs = {
    paragraph("one", 1), paragraph("two", 2), paragraph("four", 4),
    paragraph("eight", 8), paragraph("twelve", 12),
  }
  local text = table.concat(paragraphs, "\n\n")
  eq(Format.section_remove_paragraphs_in_sentence_count_band(text, "one"),
    table.concat({ paragraphs[2], paragraphs[3], paragraphs[4], paragraphs[5] }, "\n\n"))
  eq(Format.section_remove_paragraphs_in_sentence_count_band(text, "eleven_plus"),
    table.concat({ paragraphs[1], paragraphs[2], paragraphs[3], paragraphs[4] }, "\n\n"))
  eq(Format.section_remove_paragraphs_in_sentence_count_band(text, "bogus"), nil)
end)

test("counts paragraphs by sentence count band", function()
  local function paragraph(name, count)
    local sentences = {}
    for index = 1, count do
      sentences[index] = name .. " sentence " .. index .. "."
    end
    return table.concat(sentences, " ")
  end
  local text = table.concat({
    paragraph("one", 1), paragraph("two", 2), paragraph("four", 4),
    paragraph("eight", 8), paragraph("twelve", 12),
  }, "\n\n")
  local counts = Format.section_paragraph_sentence_count_counts(text)
  eq(counts.one, 1)
  eq(counts.two, 1)
  eq(counts.three_five, 1)
  eq(counts.six_ten, 1)
  eq(counts.eleven_plus, 1)
  counts = Format.section_paragraph_sentence_count_counts("")
  eq(counts.one, 0)
  eq(counts.eleven_plus, 0)
end)

test("removes paragraphs by length band", function()
  local paragraphs = {
    string.rep("a", 50), string.rep("b", 150), string.rep("c", 300),
    string.rep("d", 700), string.rep("e", 1200),
  }
  local text = table.concat(paragraphs, "\n\n")
  eq(Format.section_remove_paragraphs_in_length_band(text, "short"),
    table.concat({ paragraphs[2], paragraphs[3], paragraphs[4], paragraphs[5] }, "\n\n"))
  eq(Format.section_remove_paragraphs_in_length_band(text, "huge"),
    table.concat({ paragraphs[1], paragraphs[2], paragraphs[3], paragraphs[4] }, "\n\n"))
  eq(Format.section_remove_paragraphs_in_length_band(text, "bogus"), nil)
end)

test("computes paragraph length band percentages", function()
  local text = table.concat({
    string.rep("a", 50), string.rep("b", 150), string.rep("c", 300),
    string.rep("d", 700), string.rep("e", 1200),
  }, "\n\n")
  local stats = Format.section_paragraph_length_percentages(text)
  eq(stats.short, 20)
  eq(stats.medium, 20)
  eq(stats.long, 20)
  eq(stats.very_long, 20)
  eq(stats.huge, 20)
  stats = Format.section_paragraph_length_percentages("")
  eq(stats.short, 0)
  eq(stats.huge, 0)
end)

test("counts paragraphs by length band", function()
  local text = table.concat({
    string.rep("a", 50), string.rep("b", 150), string.rep("c", 300),
    string.rep("d", 700), string.rep("e", 1200),
  }, "\n\n")
  local counts = Format.section_paragraph_length_counts(text)
  eq(counts.short, 1)
  eq(counts.medium, 1)
  eq(counts.long, 1)
  eq(counts.very_long, 1)
  eq(counts.huge, 1)
  counts = Format.section_paragraph_length_counts("")
  eq(counts.short, 0)
  eq(counts.huge, 0)
end)

test("filters paragraphs by length band", function()
  local paragraphs = {
    string.rep("a", 50), string.rep("b", 150), string.rep("c", 300),
    string.rep("d", 700), string.rep("e", 1200),
  }
  local text = table.concat(paragraphs, "\n\n")
  eq(Format.section_paragraphs_in_length_band(text, "short"), paragraphs[1])
  eq(Format.section_paragraphs_in_length_band(text, "medium"), paragraphs[2])
  eq(Format.section_paragraphs_in_length_band(text, "long"), paragraphs[3])
  eq(Format.section_paragraphs_in_length_band(text, "very_long"), paragraphs[4])
  eq(Format.section_paragraphs_in_length_band(text, "huge"), paragraphs[5])
  eq(Format.section_paragraphs_in_length_band("", "short"), "")
  eq(Format.section_paragraphs_in_length_band(text, "bogus"), nil)
end)

test("filters paragraphs by sentence count band", function()
  local function paragraph(name, count)
    local sentences = {}
    for index = 1, count do
      sentences[index] = name .. " sentence " .. index .. "."
    end
    return table.concat(sentences, " ")
  end
  local paragraphs = {
    paragraph("one", 1), paragraph("two", 2), paragraph("four", 4),
    paragraph("eight", 8), paragraph("twelve", 12),
  }
  local text = table.concat(paragraphs, "\n\n")
  eq(Format.section_paragraphs_in_sentence_count_band(text, "one"), paragraphs[1])
  eq(Format.section_paragraphs_in_sentence_count_band(text, "two"), paragraphs[2])
  eq(Format.section_paragraphs_in_sentence_count_band(text, "three_five"), paragraphs[3])
  eq(Format.section_paragraphs_in_sentence_count_band(text, "six_ten"), paragraphs[4])
  eq(Format.section_paragraphs_in_sentence_count_band(text, "eleven_plus"), paragraphs[5])
  eq(Format.section_paragraphs_in_sentence_count_band("", "one"), "")
  eq(Format.section_paragraphs_in_sentence_count_band(text, "bogus"), nil)
end)

test("filters paragraphs by word count band", function()
  local function paragraph(name, words)
    local parts = { name }
    for index = 2, words do parts[index] = "w" end
    return table.concat(parts, " ")
  end
  local paragraphs = {
    paragraph("tiny", 5), paragraph("short", 15), paragraph("medium", 35),
    paragraph("long", 70), paragraph("huge", 120),
  }
  local text = table.concat(paragraphs, "\n\n")
  eq(Format.section_paragraphs_in_word_count_band(text, "tiny"), paragraphs[1])
  eq(Format.section_paragraphs_in_word_count_band(text, "short"), paragraphs[2])
  eq(Format.section_paragraphs_in_word_count_band(text, "medium"), paragraphs[3])
  eq(Format.section_paragraphs_in_word_count_band(text, "long"), paragraphs[4])
  eq(Format.section_paragraphs_in_word_count_band(text, "huge"), paragraphs[5])
  eq(Format.section_paragraphs_in_word_count_band("", "tiny"), "")
  eq(Format.section_paragraphs_in_word_count_band(text, "bogus"), nil)
end)

test("removes paragraphs by line count bands", function()
  local function paragraph(name, lines)
    local parts = { name }
    for index = 2, lines do parts[index] = "line" end
    return table.concat(parts, "\n")
  end
  local paragraphs = {
    paragraph("one", 1), paragraph("two", 2), paragraph("four", 4),
    paragraph("eight", 8), paragraph("twelve", 12),
  }
  local text = table.concat(paragraphs, "\n\n")
  eq(Format.section_remove_paragraphs_in_line_band(text, "one"),
    table.concat({ paragraphs[2], paragraphs[3], paragraphs[4], paragraphs[5] }, "\n\n"))
  eq(Format.section_remove_paragraphs_in_line_band(text, "eleven_plus"),
    table.concat({ paragraphs[1], paragraphs[2], paragraphs[3], paragraphs[4] }, "\n\n"))
  eq(Format.section_remove_paragraphs_in_line_band(text, "bogus"), nil)
end)

test("filters paragraphs by line count bands", function()
  local function paragraph(name, lines)
    local parts = { name }
    for index = 2, lines do parts[index] = "line" end
    return table.concat(parts, "\n")
  end
  local paragraphs = {
    paragraph("one", 1), paragraph("two", 2), paragraph("four", 4),
    paragraph("eight", 8), paragraph("twelve", 12),
  }
  local text = table.concat(paragraphs, "\n\n")
  eq(Format.section_paragraphs_in_line_band(text, "one"), paragraphs[1])
  eq(Format.section_paragraphs_in_line_band(text, "two"), paragraphs[2])
  eq(Format.section_paragraphs_in_line_band(text, "three_five"), paragraphs[3])
  eq(Format.section_paragraphs_in_line_band(text, "six_ten"), paragraphs[4])
  eq(Format.section_paragraphs_in_line_band(text, "eleven_plus"), paragraphs[5])
  eq(Format.section_paragraphs_in_line_band("", "one"), "")
  eq(Format.section_paragraphs_in_line_band(text, "bogus"), nil)
end)

test("counts paragraphs by line count bands", function()
  local function paragraph(lines)
    local parts = {}
    for index = 1, lines do parts[index] = "line" end
    return table.concat(parts, "\n")
  end
  local text = table.concat({
    paragraph(1), paragraph(2), paragraph(4), paragraph(8), paragraph(12),
  }, "\n\n")
  local counts = Format.section_paragraph_line_counts(text)
  eq(counts.one, 1)
  eq(counts.two, 1)
  eq(counts.three_five, 1)
  eq(counts.six_ten, 1)
  eq(counts.eleven_plus, 1)
  counts = Format.section_paragraph_line_counts("")
  eq(counts.one, 0)
  eq(counts.eleven_plus, 0)
end)

test("extracts head and tail section body paragraphs", function()
  local paragraphs = {}
  for index = 1, 12 do paragraphs[index] = "p" .. index end
  local text = table.concat(paragraphs, "\n\n")
  eq(Format.section_head_paragraphs(text, 1), "p1")
  eq(Format.section_head_paragraphs(text, 3), "p1\n\np2\n\np3")
  eq(Format.section_head_paragraphs(text, 5), "p1\n\np2\n\np3\n\np4\n\np5")
  eq(Format.section_tail_paragraphs(text, 3), "p10\n\np11\n\np12")
  eq(Format.section_tail_paragraphs(text, 5), "p8\n\np9\n\np10\n\np11\n\np12")
  eq(Format.section_head_paragraphs("", 3), "")
  eq(Format.section_tail_paragraphs("", 3), "")
  eq(Format.section_head_paragraphs("a\n\nb", 5), "a\n\nb")
end)

test("extracts head and tail section body lines", function()
  local lines = {}
  for index = 1, 12 do lines[index] = "l" .. index end
  local text = table.concat(lines, "\n")
  eq(Format.section_head_lines(text, 3), "l1\nl2\nl3")
  eq(Format.section_head_lines(text, 5), "l1\nl2\nl3\nl4\nl5")
  eq(Format.section_head_lines(text, 10), "l1\nl2\nl3\nl4\nl5\nl6\nl7\nl8\nl9\nl10")
  eq(Format.section_tail_lines(text, 5), "l8\nl9\nl10\nl11\nl12")
  eq(Format.section_tail_lines(text, 10), "l3\nl4\nl5\nl6\nl7\nl8\nl9\nl10\nl11\nl12")
  eq(Format.section_head_lines("", 5), "")
  eq(Format.section_tail_lines("", 5), "")
  eq(Format.section_head_lines("a\nb", 10), "a\nb")
end)

test("strips line number prefixes from section body text", function()
  eq(Format.section_strip_numbering("1: a\n2: b", "colon"), "a\nb")
  eq(Format.section_strip_numbering("1. a\n2. b", "dot"), "a\nb")
  eq(Format.section_strip_numbering("1) a\n2) b", "paren"), "a\nb")
  eq(Format.section_strip_numbering("1 | a\n2 | b", "pipe"), "a\nb")
  eq(Format.section_strip_numbering("1: a\n2. b\n3) c\n4 | d", "any"),
    "a\nb\nc\nd")
  eq(Format.section_strip_numbering("1: a\nplain", "colon"), "a\nplain")
  eq(Format.section_strip_numbering("a", "bogus"), nil)
end)

test("numbers section body lines in several formats", function()
  eq(Format.section_numbered_body("a\n\nb", "left"), "1: a\n2: \n3: b")
  local ten = "a\nb\nc\nd\ne\nf\ng\nh\ni\nj"
  assert(Format.section_numbered_body(ten, "zero"):find("^01: a") ~= nil)
  assert(Format.section_numbered_body(ten, "right"):find("^ 1: a") ~= nil)
  eq(Format.section_numbered_body("a\n\nb", "nonblank"), "1: a\n3: b")
  eq(Format.section_numbered_body("a\n\nb", "renumber"), "1: a\n2: b")
  eq(Format.section_numbered_body("", "left"), "")
  eq(Format.section_numbered_body("a", "bogus"), nil)
end)

test("removes markup lines by heading, list, quote, fence, table", function()
  local text = "# Title\nplain\n- item\n\n> quote\n```lua\n| a | b |"
  eq(Format.section_remove_markup_lines(text, "heading"),
    "plain\n- item\n\n> quote\n```lua\n| a | b |")
  eq(Format.section_remove_markup_lines(text, "list"),
    "# Title\nplain\n\n> quote\n```lua\n| a | b |")
  eq(Format.section_remove_markup_lines(text, "quote"),
    "# Title\nplain\n- item\n\n```lua\n| a | b |")
  eq(Format.section_remove_markup_lines(text, "fence"),
    "# Title\nplain\n- item\n\n> quote\n| a | b |")
  eq(Format.section_remove_markup_lines(text, "table"),
    "# Title\nplain\n- item\n\n> quote\n```lua")
  eq(Format.section_remove_markup_lines(text, "bogus"), nil)
end)

test("filters markup lines by heading, list, quote, fence, table", function()
  local text = "# Title\nplain\n- item\n> quote\n```lua\n| a | b |"
  eq(Format.section_markup_lines(text, "heading"), "# Title")
  eq(Format.section_markup_lines(text, "list"), "- item")
  eq(Format.section_markup_lines(text, "quote"), "> quote")
  eq(Format.section_markup_lines(text, "fence"), "```lua")
  eq(Format.section_markup_lines(text, "table"), "| a | b |")
  eq(Format.section_markup_lines("", "heading"), "")
  eq(Format.section_markup_lines(text, "bogus"), nil)
end)

test("removes lines by word count band", function()
  local function line(marker, words)
    local parts = {}
    for index = 1, words do parts[index] = marker end
    return table.concat(parts, " ")
  end
  local lines = {
    line("tiny", 2), line("short", 5), line("medium", 8),
    line("long", 12), line("huge", 20),
  }
  local text = table.concat(lines, "\n")
  eq(Format.section_remove_lines_in_word_count_band(text, "tiny"),
    table.concat({ lines[2], lines[3], lines[4], lines[5] }, "\n"))
  eq(Format.section_remove_lines_in_word_count_band(text, "huge"),
    table.concat({ lines[1], lines[2], lines[3], lines[4] }, "\n"))
  eq(Format.section_remove_lines_in_word_count_band(text, "bogus"), nil)
end)

test("computes line word count band percentages", function()
  local function line(marker, words)
    local parts = {}
    for index = 1, words do parts[index] = marker end
    return table.concat(parts, " ")
  end
  local text = table.concat({
    line("tiny", 2), line("short", 5), line("medium", 8),
    line("long", 12), line("huge", 20),
  }, "\n")
  local stats = Format.section_line_word_count_percentages(text)
  eq(stats.tiny, 20)
  eq(stats.short, 20)
  eq(stats.medium, 20)
  eq(stats.long, 20)
  eq(stats.huge, 20)
  stats = Format.section_line_word_count_percentages("")
  eq(stats.tiny, 0)
  eq(stats.huge, 0)
end)

test("counts lines by word count band", function()
  local function line(marker, words)
    local parts = {}
    for index = 1, words do parts[index] = marker end
    return table.concat(parts, " ")
  end
  local text = table.concat({
    line("tiny", 2), line("short", 5), line("medium", 8),
    line("long", 12), line("huge", 20),
  }, "\n")
  local counts = Format.section_line_word_count_counts(text)
  eq(counts.tiny, 1)
  eq(counts.short, 1)
  eq(counts.medium, 1)
  eq(counts.long, 1)
  eq(counts.huge, 1)
  counts = Format.section_line_word_count_counts("")
  eq(counts.tiny, 0)
  eq(counts.huge, 0)
end)

test("filters lines by word count band", function()
  local function line(marker, words)
    local parts = {}
    for index = 1, words do parts[index] = marker end
    return table.concat(parts, " ")
  end
  local lines = {
    line("tiny", 2), line("short", 5), line("medium", 8),
    line("long", 12), line("huge", 20),
  }
  local text = table.concat(lines, "\n")
  eq(Format.section_lines_in_word_count_band(text, "tiny"), lines[1])
  eq(Format.section_lines_in_word_count_band(text, "short"), lines[2])
  eq(Format.section_lines_in_word_count_band(text, "medium"), lines[3])
  eq(Format.section_lines_in_word_count_band(text, "long"), lines[4])
  eq(Format.section_lines_in_word_count_band(text, "huge"), lines[5])
  eq(Format.section_lines_in_word_count_band("", "tiny"), "")
  eq(Format.section_lines_in_word_count_band(text, "bogus"), nil)
end)

test("filters nonblank lines by length bucket", function()
  local lines = {
    string.rep("a", 20), string.rep("b", 30), string.rep("c", 50),
    string.rep("d", 100), string.rep("e", 130),
  }
  local text = table.concat(lines, "\n\n")
  eq(Format.section_lines_in_length_bucket(text, "short"), lines[1])
  eq(Format.section_lines_in_length_bucket(text, "medium"), lines[2])
  eq(Format.section_lines_in_length_bucket(text, "long"), lines[3])
  eq(Format.section_lines_in_length_bucket(text, "very_long"), lines[4])
  eq(Format.section_lines_in_length_bucket(text, "huge"), lines[5])
  eq(Format.section_lines_in_length_bucket("", "short"), "")
  eq(Format.section_lines_in_length_bucket(text, "bogus"), nil)
end)

test("removes nonblank lines by length bucket", function()
  local lines = {
    string.rep("a", 20), string.rep("b", 30), string.rep("c", 50),
    string.rep("d", 100), string.rep("e", 130),
  }
  local text = table.concat(lines, "\n")
  eq(Format.section_remove_lines_in_length_bucket(text, "short"),
    table.concat({ lines[2], lines[3], lines[4], lines[5] }, "\n"))
  eq(Format.section_remove_lines_in_length_bucket(text, "medium"),
    table.concat({ lines[1], lines[3], lines[4], lines[5] }, "\n"))
  eq(Format.section_remove_lines_in_length_bucket(text, "long"),
    table.concat({ lines[1], lines[2], lines[4], lines[5] }, "\n"))
  eq(Format.section_remove_lines_in_length_bucket(text, "very_long"),
    table.concat({ lines[1], lines[2], lines[3], lines[5] }, "\n"))
  eq(Format.section_remove_lines_in_length_bucket(text, "huge"),
    table.concat({ lines[1], lines[2], lines[3], lines[4] }, "\n"))
  eq(Format.section_remove_lines_in_length_bucket(text, "bogus"), nil)
end)

test("counts lines in length buckets", function()
  local text = table.concat({
    string.rep("a", 20), string.rep("b", 30), string.rep("c", 50),
    string.rep("d", 100), string.rep("e", 130),
  }, "\n")
  local counts = Format.section_line_length_counts(text)
  eq(counts.short, 1)
  eq(counts.medium, 1)
  eq(counts.long, 1)
  eq(counts.very_long, 1)
  eq(counts.huge, 1)
  counts = Format.section_line_length_counts("")
  eq(counts.short, 0)
  eq(counts.huge, 0)
end)

test("computes line length bucket percentages", function()
  local text = table.concat({
    string.rep("a", 20), string.rep("b", 30), string.rep("c", 50),
    string.rep("d", 100), string.rep("e", 130),
  }, "\n")
  local stats = Format.section_line_length_percentages(text)
  eq(stats.short, 20)
  eq(stats.medium, 20)
  eq(stats.long, 20)
  eq(stats.very_long, 20)
  eq(stats.huge, 20)
  stats = Format.section_line_length_percentages("")
  eq(stats.short, 0)
  eq(stats.huge, 0)
end)

test("computes markup line percentages for heading, list, quote, fence, table", function()
  local text = "# Title\n- item\n> quote\n```lua\n| a | b |"
  local stats = Format.section_markup_line_percentages(text)
  eq(stats.heading, 20)
  eq(stats.list, 20)
  eq(stats.quote, 20)
  eq(stats.fence, 20)
  eq(stats.table, 20)
  stats = Format.section_markup_line_percentages("")
  eq(stats.heading, 0)
  eq(stats.table, 0)
end)

test("computes word percentages for hapax, length, case, and digits", function()
  local text = "Alpha beta gamma delta epsilon zeta eta theta iota kappa 123"
  local stats = Format.section_word_percentages(text)
  eq(stats.hapax, 100)
  eq(stats.long, 1 / 11 * 100)
  eq(stats.short, 2 / 11 * 100)
  eq(stats.capitalized, 1 / 11 * 100)
  eq(stats.numeric, 1 / 11 * 100)
  stats = Format.section_word_percentages("")
  eq(stats.hapax, 0)
  eq(stats.numeric, 0)
end)

test("transforms section text case in several modes", function()
  eq(Format.section_text_case("Hello", "upper"), "HELLO")
  eq(Format.section_text_case("Hello", "lower"), "hello")
  eq(Format.section_text_case("hello world", "title"), "Hello World")
  eq(Format.section_text_case("hello. next", "sentence"), "Hello. Next")
  eq(Format.section_text_case("Hello", "toggle"), "hELLO")
  eq(Format.section_text_case("Hello", "bogus"), nil)
end)

test("builds section summary YAML scalars", function()
  local text = "## B\nsub text\n\nnext para here"
  eq(Format.section_summary_yaml(text, "overview"),
    "characters: 29\nwords: 7\nlines: 4\nparagraphs: 2\nheadings: 1")
  local line = Format.section_summary_yaml(text, "line")
  assert(line:find('longest_line_text: "next para here"', 1, true) ~= nil)
  assert(Format.section_summary_yaml(text, "vocabulary"):find(
    'most_common: "##"', 1, true) ~= nil)
  eq(Format.section_summary_yaml(text, "bogus"), nil)
end)

test("builds section summary HTML definition lists", function()
  local text = "## B\nsub text\n\nnext para here"
  eq(Format.section_summary_html(text, "overview"),
    "<dl>\n  <dt>characters</dt>\n  <dd>29</dd>\n  <dt>words</dt>\n  <dd>7</dd>\n  <dt>lines</dt>\n  <dd>4</dd>\n  <dt>paragraphs</dt>\n  <dd>2</dd>\n  <dt>headings</dt>\n  <dd>1</dd>\n</dl>")
  local line = Format.section_summary_html("a<b>&c", "line")
  assert(line:find("  <dd>a&lt;b&gt;&amp;c</dd>", 1, true) ~= nil)
  eq(Format.section_summary_html(text, "bogus"), nil)
end)

test("builds section summary TSV", function()
  local text = "## B\nsub text\n\nnext para here"
  eq(Format.section_summary_tsv(text, "overview"),
    "metric\tvalue\ncharacters\t29\nwords\t7\nlines\t4\nparagraphs\t2\nheadings\t1")
  assert(Format.section_summary_tsv(text, "line"):find(
    "longest_line_text\tnext para here", 1, true) ~= nil)
  eq(Format.section_summary_tsv(text, "bogus"), nil)
end)

test("builds section summary CSV with quoting", function()
  local text = "## B\nsub text\n\nnext para here"
  eq(Format.section_summary_csv(text, "overview"),
    "metric,value\ncharacters,29\nwords,7\nlines,4\nparagraphs,2\nheadings,1")
  local quoted = Format.section_summary_csv("a,b\nc", "line")
  assert(quoted:find('longest_line_text,"a,b"', 1, true) ~= nil)
  assert(Format.section_summary_csv("a\"b\nc", "line"):find(
    'longest_line_text,"a""b"', 1, true) ~= nil)
  eq(Format.section_summary_csv(text, "bogus"), nil)
end)

test("builds section summary Markdown tables", function()
  local text = "## B\nsub text\n\nnext para here"
  eq(Format.section_summary_table(text, "overview"),
    "| metric | value |\n| --- | --- |\n| characters | 29 |\n| words | 7 |\n| lines | 4 |\n| paragraphs | 2 |\n| headings | 1 |")
  local line = Format.section_summary_table(text, "line")
  assert(line:find("| shortest_line_length | 4 |", 1, true) ~= nil)
  assert(Format.section_summary_table(text, "vocabulary"):find(
    "| most_common | ## |", 1, true) ~= nil)
  assert(Format.section_summary_table(text, "sentence"):find(
    "| count | 1 |", 1, true) ~= nil)
  assert(Format.section_summary_table(text, "paragraph"):find(
    "| count | 2 |", 1, true) ~= nil)
  eq(Format.section_summary_table(text, "bogus"), nil)
end)

test("builds section summary JSON for overview, line, vocab, sentence, paragraph", function()
  local text = "## B\nsub text\n\nnext para here"
  local value = json.decode(Format.section_summary_json(text, "overview"))
  eq(value.characters, 29)
  eq(value.words, 7)
  eq(value.paragraphs, 2)
  value = json.decode(Format.section_summary_json(text, "line"))
  eq(value.shortest_line_length, 4)
  eq(value.blank_lines, 1)
  value = json.decode(Format.section_summary_json(text, "vocabulary"))
  eq(value.unique_words, 7)
  eq(value.most_common, "##")
  value = json.decode(Format.section_summary_json(text, "sentence"))
  eq(value.count, 1)
  value = json.decode(Format.section_summary_json(text, "paragraph"))
  eq(value.count, 2)
  eq(Format.section_summary_json(text, "bogus"), nil)
end)

test("builds section body overview, line, vocabulary, sentence, paragraph summaries", function()
  local text = "## B\nsub text\n\nnext para here"
  eq(Format.section_overview_summary(text),
    "characters: 29\nwords: 7\nlines: 4\nparagraphs: 2\nheadings: 1")
  eq(Format.section_line_summary(text),
    "shortest line: 4\naverage line: 8.7\nblank lines: 1\nnonblank lines: 3\nlongest line: next para here")
  eq(Format.section_vocabulary_summary(text),
    "words: 7\nunique words: 7\nhapax: 7\ntype-token ratio: 1.00\nmost common: ##")
  eq(Format.section_sentence_summary(text),
    "sentences: 1\nshortest sentence: 7\nlongest sentence: 7\naverage sentence: 7.0 words\nlong sentences: 0")
  eq(Format.section_paragraph_summary(text),
    "paragraphs: 2\nshortest paragraph: 3\nlongest paragraph: 4\naverage paragraph: 3.5 words\nparagraphs per heading: 2.0")
end)

test("finds first/last blank and first special line numbers", function()
  local lines = Format.section_special_lines("a \n\n  b\t\n\nc")
  eq(lines.first_blank, 2)
  eq(lines.last_blank, 4)
  eq(lines.first_indented, 3)
  eq(lines.first_trailing, 1)
  eq(lines.first_tab, 3)
  lines = Format.section_special_lines("")
  eq(lines.first_blank, nil)
  eq(lines.last_blank, nil)
end)

test("computes line percentages for blank, nonblank, indent, spaces, tabs", function()
  local stats = Format.section_line_percentages("a\n\n  b \n\tc\n")
  eq(stats.blank, 25)
  eq(stats.nonblank, 75)
  eq(stats.indented, 2 / 3 * 100)
  eq(stats.trailing, 1 / 3 * 100)
  eq(stats.tabs, 1 / 3 * 100)
  stats = Format.section_line_percentages("")
  eq(stats.blank, 0)
  eq(stats.nonblank, 0)
end)

test("computes section indentation stats for nonblank lines", function()
  local stats = Format.section_indent_stats("  a\nb\n    c\n")
  eq(stats.first, 2)
  eq(stats.last, 4)
  eq(stats.shortest, 0)
  eq(stats.longest, 4)
  eq(stats.average, 2)
  stats = Format.section_indent_stats("")
  eq(stats.first, 0)
  eq(stats.last, 0)
  eq(stats.average, 0)
end)

test("returns line numbers of first, last, shortest, longest lines", function()
  local numbers = Format.section_line_numbers("\nfirst\n\nlonger line\nlast")
  eq(numbers.first, 2)
  eq(numbers.last, 5)
  eq(numbers.shortest, 5)
  eq(numbers.longest, 4)
  eq(numbers.middle, 4)
  numbers = Format.section_line_numbers("")
  eq(numbers.first, nil)
  eq(numbers.last, nil)
end)

test("returns section line extremes: first, last, shortest, longest", function()
  local lines = Format.section_line_extremes("a\n\nlonger line\nlast")
  eq(lines.first, "a")
  eq(lines.last, "last")
  eq(lines.shortest, "a")
  eq(lines.longest, "longer line")
  eq(lines.middle, "longer line")
  lines = Format.section_line_extremes("")
  eq(lines.first, nil)
  eq(lines.last, nil)
end)

test("finds starting columns of first, last, shortest, longest sentences", function()
  local columns = Format.section_sentence_columns(
    "Short. Longer sentence here.\nLast.")
  eq(columns.first, 1)
  eq(columns.last, 1)
  eq(columns.shortest, 1)
  eq(columns.longest, 8)
  eq(columns.middle, 8)
  columns = Format.section_sentence_columns("")
  eq(columns.first, nil)
  eq(columns.last, nil)
end)

test("finds starting lines of first, last, shortest, longest sentences", function()
  local lines = Format.section_sentence_lines(
    "Short. A longer sentence here.\nLast sentence.")
  eq(lines.first, 1)
  eq(lines.last, 2)
  eq(lines.shortest, 1)
  eq(lines.longest, 1)
  eq(lines.middle, 1)
  lines = Format.section_sentence_lines("")
  eq(lines.first, nil)
  eq(lines.last, nil)
end)

test("finds starting columns of first, last, shortest, longest paragraphs", function()
  local columns = Format.section_paragraph_columns(
    "Short\n\n  Longer paragraph here\n\nLast")
  eq(columns.first, 1)
  eq(columns.last, 1)
  eq(columns.shortest, 1)
  eq(columns.longest, 3)
  eq(columns.middle, 3)
  columns = Format.section_paragraph_columns("")
  eq(columns.first, nil)
  eq(columns.last, nil)
end)

test("finds starting lines of first, last, shortest, longest paragraphs", function()
  local lines = Format.section_paragraph_lines(
    "Short\n\nA longer paragraph here\n\nLast")
  eq(lines.first, 1)
  eq(lines.last, 5)
  eq(lines.shortest, 1)
  eq(lines.longest, 3)
  eq(lines.middle, 3)
  lines = Format.section_paragraph_lines("")
  eq(lines.first, nil)
  eq(lines.last, nil)
end)

test("returns section paragraph extremes: first, last, shortest, longest", function()
  local paragraphs = Format.section_paragraph_extremes("Short\n\nA longer paragraph here\n\nLast")
  eq(paragraphs.first, "Short")
  eq(paragraphs.last, "Last")
  eq(paragraphs.shortest, "Short")
  eq(paragraphs.longest, "A longer paragraph here")
  eq(paragraphs.middle, "A longer paragraph here")
  paragraphs = Format.section_paragraph_extremes("")
  eq(paragraphs.first, nil)
  eq(paragraphs.last, nil)
end)

test("returns section sentence extremes: first, last, shortest, longest", function()
  local sentences = Format.section_sentence_extremes("Short. A longer one here! Last.")
  eq(sentences.first, "Short")
  eq(sentences.last, "Last")
  eq(sentences.shortest, "Short")
  eq(sentences.longest, "A longer one here")
  eq(sentences.middle, "A longer one here")
  sentences = Format.section_sentence_extremes("")
  eq(sentences.first, nil)
  eq(sentences.last, nil)
end)

test("returns section word extremes: first, last, longest, shortest, common", function()
  local words = Format.section_word_extremes("alpha beta gamma beta")
  eq(words.first, "alpha")
  eq(words.last, "beta")
  eq(words.longest, "alpha")
  eq(words.shortest, "beta")
  eq(words.common, "beta")
  words = Format.section_word_extremes("")
  eq(words.first, nil)
  eq(words.last, nil)
  eq(words.common, nil)
end)

test("exports section paragraphs as list, numbered, unique, counts", function()
  local text = "One paragraph. Two\n\nShort\n\nOne paragraph. Two"
  eq(Format.section_paragraph_export(text, "list"), text)
  eq(Format.section_paragraph_export(text, "numbered"),
    "1. One paragraph. Two\n\n2. Short\n\n3. One paragraph. Two")
  eq(Format.section_paragraph_export(text, "unique"),
    "One paragraph. Two\n\nShort")
  eq(Format.section_paragraph_export(text, "counts"),
    "3 words: One paragraph. Two\n\n1 words: Short\n\n3 words: One paragraph. Two")
  eq(Format.section_paragraph_export(text, "long"), "")
  eq(Format.section_paragraph_export(text, "bogus"), nil)
end)

test("computes section paragraph stats: short, long, average, density", function()
  local text = "## B\nsub text\n\nnext para here"
  local stats = Format.section_paragraph_stats(text)
  eq(stats.count, 2)
  eq(stats.shortest_paragraph_words, 3)
  eq(stats.longest_paragraph_words, 4)
  eq(stats.average_paragraph_words, 3.5)
  eq(stats.longest_paragraph_text, "## B\nsub text")
  eq(stats.paragraphs_per_heading, 2)
  stats = Format.section_paragraph_stats("")
  eq(stats.count, 0)
  eq(stats.shortest_paragraph_words, 0)
  eq(stats.longest_paragraph_words, 0)
  eq(stats.average_paragraph_words, 0)
  eq(stats.longest_paragraph_text, "")
  eq(stats.paragraphs_per_heading, 0)
end)

test("exports section sentences as list, numbered, unique, counts", function()
  local text = "Short one. Long one here! Short one."
  eq(Format.section_sentence_export(text, "list"),
    "Short one\nLong one here\nShort one")
  eq(Format.section_sentence_export(text, "numbered"),
    "1. Short one\n2. Long one here\n3. Short one")
  eq(Format.section_sentence_export(text, "unique"),
    "Short one\nLong one here")
  eq(Format.section_sentence_export(text, "counts"),
    "2 words: Short one\n3 words: Long one here\n2 words: Short one")
  eq(Format.section_sentence_export(text, "long"), "")
  eq(Format.section_sentence_export(text, "bogus"), nil)
end)

test("computes section sentence stats: short, long, text, density", function()
  local text = "## B\nShort one. This is a much longer sentence with many words in it!"
  local stats = Format.section_sentence_stats(text)
  eq(stats.count, 2)
  eq(stats.shortest_sentence_words, 4)
  eq(stats.longest_sentence_words, 11)
  eq(stats.longest_sentence_text,
    "This is a much longer sentence with many words in it")
  eq(stats.sentences_per_paragraph, 2)
  eq(stats.long_sentence_count, 0)
  stats = Format.section_sentence_stats("")
  eq(stats.count, 0)
  eq(stats.shortest_sentence_words, 0)
  eq(stats.longest_sentence_words, 0)
  eq(stats.longest_sentence_text, "")
  eq(stats.sentences_per_paragraph, 0)
  eq(stats.long_sentence_count, 0)
end)

test("computes section line stats: blank, nonblank, short, average, longest", function()
  local stats = Format.section_line_stats("## B\nsub text\n\nnext")
  eq(stats.blank_lines, 1)
  eq(stats.nonblank_lines, 3)
  eq(stats.shortest_line_length, 4)
  eq(stats.average_line_length, 16 / 3)
  eq(stats.longest_line_text, "sub text")
  stats = Format.section_line_stats("")
  eq(stats.blank_lines, 0)
  eq(stats.nonblank_lines, 0)
  eq(stats.shortest_line_length, 0)
  eq(stats.average_line_length, 0)
  eq(stats.longest_line_text, "")
end)

test("exports section vocabulary by frequency, alphabet, hapax, JSON", function()
  local text = "b a b c a b"
  eq(Format.section_vocabulary_export(text, "frequency"),
    "b: 3\na: 2\nc: 1")
  eq(Format.section_vocabulary_export(text, "top"), "b: 3\na: 2\nc: 1")
  eq(Format.section_vocabulary_export(text, "alphabetical"), "a\nb\nc")
  eq(Format.section_vocabulary_export(text, "hapax"), "c")
  local object = json.decode(Format.section_vocabulary_export(text, "json"))
  eq(object.b, 3)
  eq(object.a, 2)
  eq(object.c, 1)
  eq(Format.section_vocabulary_export(text, "bogus"), nil)
end)

test("computes section character, word, line, paragraph, heading stats", function()
  local stats = Format.section_stats("## B\nsub text\n\nnext")
  eq(stats.characters, 19)
  eq(stats.words, 5)
  eq(stats.lines, 4)
  eq(stats.paragraphs, 2)
  eq(stats.headings, 1)
  eq(stats.unique_words, 5)
  eq(stats.longest_line, 8)
  eq(stats.average_word_length, 2.8)
  eq(stats.sentences, 0)
  eq(stats.reading_minutes, 0.025)
  eq(stats.longest_word, "next")
  eq(stats.shortest_word, "B")
  eq(stats.average_sentence_length, 5)
  eq(stats.type_token_ratio, 1)
  eq(stats.most_common_word, "##")
  eq(stats.second_common_word, "b")
  eq(stats.least_common_word, "text")
  eq(stats.hapax_count, 5)
  eq(stats.longest_word_length, 4)
  eq(stats.shortest_word_length, 1)
  stats = Format.section_stats("")
  eq(stats.characters, 0)
  eq(stats.words, 0)
  eq(stats.lines, 0)
  eq(stats.paragraphs, 0)
  eq(stats.headings, 0)
  eq(stats.unique_words, 0)
  eq(stats.longest_line, 0)
  eq(stats.average_word_length, 0)
  eq(stats.sentences, 0)
  eq(stats.reading_minutes, 0)
  eq(stats.longest_word, nil)
  eq(stats.shortest_word, nil)
  eq(stats.average_sentence_length, 0)
  eq(stats.type_token_ratio, 0)
  eq(stats.most_common_word, nil)
  eq(stats.second_common_word, nil)
  eq(stats.least_common_word, nil)
  eq(stats.hapax_count, 0)
  eq(stats.longest_word_length, 0)
  eq(stats.shortest_word_length, 0)
end)

test("formats heading links, references, anchors, and text", function()
  local heading = { text = "A B", id = "a-b" }
  eq(Format.heading_link(heading, "markdown"), "[A B](#a-b)")
  eq(Format.heading_link(heading, "wiki"), "[[A B]]")
  eq(Format.heading_link(heading, "reference"), "[a-b]: #a-b")
  eq(Format.heading_link(heading, "anchor"), "#a-b")
  eq(Format.heading_link(heading, "text"), "A B")
  eq(Format.heading_link(heading, "bogus"), nil)
  eq(Format.heading_link(nil, "markdown"), nil)
end)

test("resolves the heading at a cursor with trail, parent, and id", function()
  local cells = {
    { kind = "markdown", source = "# A\ntext\n### C\n" },
    { kind = "markdown", source = "## B\ntext" },
  }
  local heading = Format.heading_at(cells, 1, cells[1].source:find("### C", 1, true))
  eq(heading.level, 3)
  eq(heading.text, "C")
  eq(heading.id, "c")
  eq(heading.parent, "A")
  eq(heading.trail, "A > C")
  heading = Format.heading_at(cells, 1, 1)
  eq(heading.text, "A")
  eq(heading.parent, nil)
  eq(heading.trail, "A")
  heading = Format.heading_at(cells, 2, 1)
  eq(heading.text, "B")
  eq(heading.parent, "A")
  eq(heading.trail, "A > B")
  eq(Format.heading_at({}, 1, 1), nil)
end)

test("counts headings by level", function()
  local cells = {
    { kind = "markdown", source = "# A\n# B\n### C\n## D" },
  }
  eq(Format.heading_level_count(cells, 1), 2)
  eq(Format.heading_level_count(cells, 2), 1)
  eq(Format.heading_level_count(cells, 3), 1)
  eq(Format.heading_level_count(cells, 4), 0)
  eq(Format.heading_level_count({}, 1), 0)
end)

test("summarizes headings as TOC, outline, count, first, and last", function()
  local cells = {
    { kind = "markdown", source = "# A\ntext\n### B\n## C" },
    { kind = "code", source = "print(1)" },
  }
  eq(Format.heading_summary(cells, "toc"), "- A\n    - B\n  - C")
  eq(Format.heading_summary(cells, "outline"),
    "L1: A\n    L3: B\n  L2: C")
  eq(Format.heading_summary(cells, "count"), 3)
  eq(Format.heading_summary(cells, "first"), "A")
  eq(Format.heading_summary(cells, "last"), "C")
  eq(Format.heading_summary({}, "count"), 0)
  eq(Format.heading_summary({}, "first"), nil)
  eq(Format.heading_summary(cells, "bogus"), nil)
end)

test("applies ordered, code, bold, italic, and strike line styles", function()
  local Notebook = require("notebook.model")
  local source = "text\n- item\n**bold**\n`code`\n*italic*\n~~strike~~\n"
  local function fresh(line_text)
    local notebook = Notebook.new({ cells = {
      { kind = "markdown", source = source },
    } })
    local cell = notebook.cells[1]
    cell.cursor = source:find(line_text, 1, true)
    return notebook, cell
  end
  local notebook, cell = fresh("- item")
  eq(notebook:set_current_line_style("ordered"), true)
  assert(cell.source:find("1. item", 1, true))
  notebook, cell = fresh("text")
  eq(notebook:set_current_line_style("code"), true)
  assert(cell.source:find("`text`", 1, true))
  eq(notebook:set_current_line_style("code"), true)
  eq(cell.source:find("`text`", 1, true), nil)
  notebook, cell = fresh("**bold**")
  eq(notebook:set_current_line_style("bold"), true)
  assert(cell.source:find("bold", 1, true))
  eq(cell.source:find("**bold**", 1, true), nil)
  notebook, cell = fresh("text")
  eq(notebook:set_current_line_style("italic"), true)
  assert(cell.source:find("*text*", 1, true))
  notebook, cell = fresh("~~strike~~")
  eq(notebook:set_current_line_style("strike"), true)
  assert(cell.source:find("strike", 1, true))
  cell.source = "  "
  cell.cursor = 1
  eq(notebook:set_current_line_style("bold"), false)
  eq(notebook:set_current_line_style("bogus"), false)
end)

test("converts current lines to headings, quotes, and bullets", function()
  local Notebook = require("notebook.model")
  local source = "# Old\n- item\n  - bullet\n> quote\n1. one\ntext\n"
  local function fresh(line_text)
    local notebook = Notebook.new({ cells = {
      { kind = "markdown", source = source },
    } })
    local cell = notebook.cells[1]
    cell.cursor = source:find(line_text, 1, true)
    return notebook, cell
  end
  local notebook, cell = fresh("- item")
  eq(notebook:set_current_line_prefix("h1"), true)
  assert(cell.source:find("# item", 1, true))
  notebook, cell = fresh("# Old")
  eq(notebook:set_current_line_prefix("h2"), true)
  assert(cell.source:find("## Old", 1, true))
  notebook, cell = fresh("> quote")
  eq(notebook:set_current_line_prefix("h3"), true)
  assert(cell.source:find("### quote", 1, true))
  notebook, cell = fresh("  - bullet")
  eq(notebook:set_current_line_prefix("quote"), true)
  assert(cell.source:find("  > bullet", 1, true))
  notebook, cell = fresh("1. one")
  eq(notebook:set_current_line_prefix("bullet"), true)
  assert(cell.source:find("- one", 1, true))
  notebook, cell = fresh("text")
  eq(notebook:set_current_line_prefix("h4"), true)
  assert(cell.source:find("#### text", 1, true))
  notebook, cell = fresh("text")
  eq(notebook:set_current_line_prefix("h5"), true)
  assert(cell.source:find("##### text", 1, true))
  notebook, cell = fresh("text")
  eq(notebook:set_current_line_prefix("h6"), true)
  assert(cell.source:find("###### text", 1, true))
  notebook, cell = fresh("- item")
  eq(notebook:set_current_line_prefix("rule"), true)
  assert(cell.source:find("---", 1, true))
  notebook, cell = fresh("# Old")
  eq(notebook:set_current_line_prefix("plain"), true)
  assert(cell.source:find("Old", 1, true))
  eq(cell.source:find("# Old", 1, true), nil)
  eq(notebook:set_current_line_prefix("bogus"), false)
  cell.source = "   "
  cell.cursor = 1
  eq(notebook:set_current_line_prefix("h1"), false)
end)

test("toggles, reverses, sorts, and dedupes the current line", function()
  local Notebook = require("notebook.model")
  local source = "  banana Apple apple  \nnext"
  local function fresh()
    local notebook = Notebook.new({ cells = {
      { kind = "markdown", source = source },
    } })
    local cell = notebook.cells[1]
    cell.cursor = 3
    return notebook, cell
  end
  local notebook, cell = fresh()
  eq(notebook:toggle_current_line_case(), true)
  eq(cell.source, "  BANANA aPPLE APPLE  \nnext")
  notebook, cell = fresh()
  eq(notebook:reverse_current_line(), true)
  eq(cell.source, "  elppa elppA ananab  \nnext")
  notebook, cell = fresh()
  eq(notebook:sort_current_line_words("alpha"), true)
  eq(cell.source, "Apple apple banana\nnext")
  notebook, cell = fresh()
  eq(notebook:sort_current_line_words("length"), true)
  eq(cell.source, "Apple apple banana\nnext")
  notebook, cell = fresh()
  cell.source = "banana apple apple\nnext"
  cell.cursor = 3
  eq(notebook:dedupe_current_line_words(), true)
  eq(cell.source, "banana apple\nnext")
  cell.source = "single"
  cell.cursor = 1
  eq(notebook:sort_current_line_words("alpha"), false)
  eq(notebook:dedupe_current_line_words(), false)
end)

test("trims and transforms the case of the current line", function()
  local Notebook = require("notebook.model")
  local source = "  hello WORLD  \nnext"
  local function fresh()
    local notebook = Notebook.new({ cells = {
      { kind = "markdown", source = source },
    } })
    local cell = notebook.cells[1]
    cell.cursor = 3
    return notebook, cell
  end
  local notebook, cell = fresh()
  eq(notebook:trim_current_line(), true)
  eq(cell.source, "hello WORLD\nnext")
  notebook, cell = fresh()
  eq(notebook:transform_current_line_case("upper"), true)
  eq(cell.source, "  HELLO WORLD  \nnext")
  notebook, cell = fresh()
  eq(notebook:transform_current_line_case("lower"), true)
  eq(cell.source, "  hello world  \nnext")
  notebook, cell = fresh()
  eq(notebook:transform_current_line_case("title"), true)
  eq(cell.source, "  Hello World  \nnext")
  notebook, cell = fresh()
  eq(notebook:transform_current_line_case("sentence"), true)
  eq(cell.source, "  Hello world  \nnext")
  eq(notebook:transform_current_line_case("bogus"), false)
  cell.source = "  "
  eq(notebook:trim_current_line(), false)
end)

test("duplicates, deletes, joins, and blanks lines around the cursor", function()
  local Notebook = require("notebook.model")
  local source = "one\ntwo\nthree"
  local function fresh(text)
    local notebook = Notebook.new({ cells = {
      { kind = "code", source = text or source },
    } })
    local cell = notebook.cells[1]
    cell.cursor = source:find("two", 1, true)
    return notebook, cell
  end
  local notebook, cell = fresh()
  eq(notebook:duplicate_line_above(), true)
  eq(cell.source, "one\ntwo\ntwo\nthree")
  notebook, cell = fresh()
  eq(notebook:delete_current_line(), true)
  eq(cell.source, "one\nthree")
  notebook, cell = fresh()
  eq(notebook:join_line_with_previous(), true)
  eq(cell.source, "one two\nthree")
  notebook, cell = fresh()
  eq(notebook:insert_blank_line_above(), true)
  eq(cell.source, "one\n\ntwo\nthree")
  notebook, cell = fresh()
  eq(notebook:insert_blank_line_below(), true)
  eq(cell.source, "one\ntwo\n\nthree")
  cell.cursor = 1
  eq(notebook:join_line_with_previous(), false)
end)

test("converts current lines to tasks and inserts task lines", function()
  local Notebook = require("notebook.model")
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = "text\n  - item\n- [x] done\n" },
  } })
  local cell = notebook.cells[1]
  cell.cursor = 2
  eq(notebook:set_current_line_task(false), true)
  eq(cell.source:find("- [ ] text", 1, true), 1)
  eq(notebook:set_current_line_task(true), true)
  eq(cell.source:find("- [x] text", 1, true), 1)
  eq(notebook:set_current_line_task(true), false)
  eq(notebook:clear_current_line_task(), true)
  eq(cell.source:find("- text", 1, true), 1)
  cell.cursor = 1
  eq(notebook:insert_task_line_below(false), true)
  assert(cell.source:find("\n- [ ] ", 1, true))
  cell.cursor = cell.source:find("  - item", 1, true)
  eq(notebook:set_current_line_task(true), true)
  assert(cell.source:find("  - [x] item", 1, true))
  cell.kind = "code"
  eq(notebook:set_current_line_task(false), false)
end)

test("navigates between open, completed, and any task items", function()
  local Notebook = require("notebook.model")
  local source = "# T\n- [ ] open1\n- [x] done1\n- [ ] open2\n- [x] done2"
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = source },
    { kind = "markdown", source = "- [ ] open3" },
  } })
  local cell = notebook.cells[1]
  cell.cursor = 1
  eq(notebook:goto_task_item(false, 1), true)
  eq(cell.cursor, source:find("- [ ] open1", 1, true))
  eq(notebook:goto_task_item(false, 1), true)
  eq(cell.cursor, source:find("- [ ] open2", 1, true))
  eq(notebook:goto_task_item(false, 1), true)
  eq(notebook.active, 2)
  eq(notebook.cells[2].cursor, 1)
  eq(notebook:goto_task_item(false, 1), false)
  notebook:select(1)
  cell.cursor = source:find("- [ ] open2", 1, true)
  eq(notebook:goto_task_item(true, -1), true)
  eq(cell.cursor, source:find("- [x] done1", 1, true))
  eq(notebook:goto_task_item(nil, 1), true)
  eq(cell.cursor, source:find("- [ ] open2", 1, true))
  eq(notebook:goto_task_item(nil, -1), true)
  eq(cell.cursor, source:find("- [x] done1", 1, true))
end)

test("wraps the current paragraph in bold, italic, code, strike, highlight", function()
  local Notebook = require("notebook.model")
  local source = "one\ntwo\n\nafter"
  local function fresh()
    local notebook = Notebook.new({ cells = {
      { kind = "markdown", source = source },
    } })
    local cell = notebook.cells[1]
    cell.cursor = 1
    return notebook, cell
  end
  local cases = {
    { "bold", "**one\ntwo**" }, { "italic", "*one\ntwo*" },
    { "code", "`one\ntwo`" }, { "strike", "~~one\ntwo~~" },
    { "highlight", "==one\ntwo==" },
  }
  for _, case in ipairs(cases) do
    local notebook, cell = fresh()
    eq(notebook:style_current_paragraph(case[1]), true)
    eq(cell.source, case[2] .. "\n\nafter")
  end
  local notebook, cell = fresh()
  eq(notebook:style_current_paragraph("bold"), true)
  eq(notebook:style_current_paragraph("bold"), true)
  eq(cell.source, source)
  eq(notebook:style_current_paragraph("bogus"), false)
end)

test("joins, normalizes, splits, and wraps the current paragraph", function()
  local Notebook = require("notebook.model")
  local function fresh(source)
    local notebook = Notebook.new({ cells = {
      { kind = "markdown", source = source },
    } })
    local cell = notebook.cells[1]
    cell.cursor = 1
    return notebook, cell
  end
  local notebook, cell = fresh("one two\nthree four.\nFive six! seven\n\nafter")
  eq(notebook:join_current_paragraph_lines(), true)
  eq(cell.source, "one two three four. Five six! seven\n\nafter")
  notebook, cell = fresh("a   b\tc\n\nafter")
  eq(notebook:normalize_current_paragraph_spaces(), true)
  eq(cell.source, "a b c\n\nafter")
  notebook, cell = fresh("One. Two! Three?\n\nafter")
  eq(notebook:split_current_paragraph_sentences(), true)
  eq(cell.source, "One.\nTwo!\nThree?\n\nafter")
  notebook, cell = fresh("one two three four five")
  eq(notebook:wrap_current_paragraph(10), true)
  eq(cell.source, "one two\nthree four\nfive")
end)

test("transforms the case of the current paragraph", function()
  local Notebook = require("notebook.model")
  local source = "hello WORLD.\nsecond line!\n\nnext"
  local function fresh()
    local notebook = Notebook.new({ cells = {
      { kind = "markdown", source = source },
    } })
    local cell = notebook.cells[1]
    cell.cursor = 2
    return notebook, cell
  end
  local notebook, cell = fresh()
  eq(notebook:transform_current_paragraph_case("upper"), true)
  eq(cell.source, "HELLO WORLD.\nSECOND LINE!\n\nnext")
  notebook, cell = fresh()
  eq(notebook:transform_current_paragraph_case("lower"), true)
  eq(cell.source, "hello world.\nsecond line!\n\nnext")
  notebook, cell = fresh()
  eq(notebook:transform_current_paragraph_case("title"), true)
  eq(cell.source, "Hello World.\nSecond Line!\n\nnext")
  notebook, cell = fresh()
  eq(notebook:transform_current_paragraph_case("sentence"), true)
  eq(cell.source, "Hello world.\nSecond line!\n\nnext")
  notebook, cell = fresh()
  eq(notebook:transform_current_paragraph_case("toggle"), true)
  eq(cell.source, "HELLO world.\nSECOND LINE!\n\nnext")
  eq(notebook:transform_current_paragraph_case("bogus"), false)
end)

test("converts a paragraph to quote, bullet, ordered, task, and plain", function()
  local Notebook = require("notebook.model")
  local function fresh(source)
    local notebook = Notebook.new({ cells = {
      { kind = "markdown", source = source },
    } })
    local cell = notebook.cells[1]
    cell.cursor = 1
    return notebook, cell
  end
  local cases = {
    { "h1", "# one\n# two\n\nnext" },
    { "h2", "## one\n## two\n\nnext" },
    { "h3", "### one\n### two\n\nnext" },
    { "h4", "#### one\n#### two\n\nnext" },
    { "h5", "##### one\n##### two\n\nnext" },
    { "quote", "> one\n> two\n\nnext" },
    { "bullet", "- one\n- two\n\nnext" },
    { "ordered", "1. one\n2. two\n\nnext" },
    { "task", "- [ ] one\n- [ ] two\n\nnext" },
  }
  for _, case in ipairs(cases) do
    local notebook, cell = fresh("one\ntwo\n\nnext")
    eq(notebook:set_current_paragraph_prefix(case[1]), true)
    eq(cell.source, case[2])
  end
  local notebook, cell = fresh("> one\n> two\n\nnext")
  eq(notebook:set_current_paragraph_prefix("plain"), true)
  eq(cell.source, "one\ntwo\n\nnext")
  eq(notebook:set_current_paragraph_prefix("bogus"), false)
end)

test("converts the current paragraph to note/tip/important/warning/caution", function()
  local Notebook = require("notebook.model")
  local source = "one\ntwo\n\nafter"
  local labels = {
    { "note", "NOTE" }, { "tip", "TIP" }, { "important", "IMPORTANT" },
    { "warning", "WARNING" }, { "caution", "CAUTION" },
  }
  for _, entry in ipairs(labels) do
    local notebook = Notebook.new({ cells = {
      { kind = "markdown", source = source },
    } })
    local cell = notebook.cells[1]
    cell.cursor = 1
    eq(notebook:set_current_paragraph_callout(entry[1]), true)
    eq(cell.source, "> [!" .. entry[2] .. "]\n> one\n> two\n\nafter")
  end
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = source },
  } })
  eq(notebook:set_current_paragraph_callout("bogus"), false)
end)

test("sorts paragraphs by length, word count, and case-insensitively", function()
  local Notebook = require("notebook.model")
  local function sort(source, mode)
    local notebook = Notebook.new({ cells = {
      { kind = "markdown", source = source },
    } })
    local ok = notebook:sort_paragraphs_by(mode)
    return ok, notebook.cells[1].source
  end
  local ok, source = sort("bbb\n\nA\n\ncc\n\ndddd", "length")
  eq(ok, true)
  eq(source, "A\n\ncc\n\nbbb\n\ndddd")
  ok, source = sort("bbb\n\nA\n\ncc\n\ndddd", "length-desc")
  eq(source, "dddd\n\nbbb\n\ncc\n\nA")
  ok, source = sort("bbb\n\nA\n\ncc\n\ndddd", "nocase")
  eq(source, "A\n\nbbb\n\ncc\n\ndddd")
  ok, source = sort("a b c\n\none\n\ntwo three", "words")
  eq(source, "one\n\ntwo three\n\na b c")
  ok, source = sort("a b c\n\none\n\ntwo three", "words-desc")
  eq(source, "a b c\n\ntwo three\n\none")
end)

test("moves, merges adjacent, and merges all paragraphs", function()
  local Notebook = require("notebook.model")
  local source = "A\n\nB\n\nC\n"
  local function fresh()
    local notebook = Notebook.new({ cells = {
      { kind = "markdown", source = source },
    } })
    local cell = notebook.cells[1]
    cell.cursor = source:find("B", 1, true)
    return notebook, cell
  end
  local notebook, cell = fresh()
  eq(notebook:move_paragraph(-1), true)
  eq(cell.source, "B\n\nA\n\nC\n")
  notebook, cell = fresh()
  eq(notebook:move_paragraph(1), true)
  eq(cell.source, "A\n\nC\n\nB\n")
  notebook, cell = fresh()
  eq(notebook:merge_paragraph_with(1), true)
  eq(cell.source, "A\n\nB C\n")
  notebook, cell = fresh()
  eq(notebook:merge_paragraph_with(-1), true)
  eq(cell.source, "A B\n\nC\n")
  notebook, cell = fresh()
  eq(notebook:merge_all_paragraphs(), true)
  eq(cell.source, "A B C\n")
  cell.cursor = 1
  eq(notebook:move_paragraph(-1), false)
end)

test("duplicates, deletes, reverses, sorts, and dedupes paragraphs", function()
  local Notebook = require("notebook.model")
  local source = "Para one.\n\nPara two.\n\nPara three.\n"
  local function fresh(text)
    local notebook = Notebook.new({ cells = {
      { kind = "markdown", source = text or source },
    } })
    local cell = notebook.cells[1]
    cell.cursor = (text or source):find("Para two", 1, true)
    return notebook, cell
  end
  local notebook, cell = fresh()
  eq(notebook:current_paragraph_text(), "Para two.")
  eq(notebook:duplicate_current_paragraph(), true)
  eq(cell.source,
    "Para one.\n\nPara two.\n\nPara two.\n\nPara three.\n")
  notebook, cell = fresh()
  eq(notebook:delete_current_paragraph(), true)
  eq(cell.source, "Para one.\n\nPara three.\n")
  notebook, cell = fresh()
  eq(notebook:reverse_paragraphs(), true)
  eq(cell.source, "Para three.\n\nPara two.\n\nPara one.\n")
  notebook, cell = fresh()
  eq(notebook:sort_paragraphs(), true)
  eq(cell.source, "Para one.\n\nPara three.\n\nPara two.\n")
  notebook, cell = fresh("A\n\nB\n\nA\n")
  eq(notebook:dedupe_paragraphs(), true)
  eq(cell.source, "A\n\nB\n")
  notebook, cell = fresh("single")
  eq(notebook:reverse_paragraphs(), false)
end)

test("finds, counts, and navigates occurrences of the current word", function()
  local Notebook = require("notebook.model")
  local source = "alpha beta alpha alphabet alpha"
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = source },
  } })
  local cell = notebook.cells[1]
  cell.cursor = 1
  eq(notebook:current_word(), "alpha")
  eq(notebook:count_word_occurrences("alpha"), 3)
  eq(notebook:goto_word_occurrence(1), true)
  eq(cell.cursor, source:find("alpha", 2, true))
  eq(notebook:goto_word_occurrence(1), true)
  eq(cell.cursor, source:find("alpha", 20, true))
  eq(notebook:goto_word_occurrence(1), false)
  eq(notebook:goto_word_occurrence(-1), true)
  eq(cell.cursor, source:find("alpha", 2, true))
  cell.cursor = 1
  eq(notebook:goto_word_occurrence(-1), false)
end)

test("wraps the current word in quotes, parentheses, brackets, braces", function()
  local Notebook = require("notebook.model")
  local function fresh(text)
    local notebook = Notebook.new({ cells = {
      { kind = "markdown", source = text or "beta" },
    } })
    local cell = notebook.cells[1]
    cell.cursor = 2
    return notebook, cell
  end
  local cases = {
    { '"', '"', '"beta"' }, { "'", "'", "'beta'" },
    { "(", ")", "(beta)" }, { "[", "]", "[beta]" },
    { "{", "}", "{beta}" },
  }
  for _, case in ipairs(cases) do
    local notebook, cell = fresh()
    eq(notebook:wrap_current_word(case[1], case[2]), true)
    eq(cell.source, case[3])
    eq(notebook:wrap_current_word(case[1], case[2]), true)
    eq(cell.source, "beta")
  end
  local notebook, cell = fresh("")
  cell.cursor = 1
  eq(notebook:wrap_current_word("(", ")"), false)
end)

test("converts the current word to snake, kebab, camel, pascal, constant", function()
  local Notebook = require("notebook.model")
  local source = "helloWorld"
  local function fresh(text)
    local notebook = Notebook.new({ cells = {
      { kind = "code", source = text or source },
    } })
    local cell = notebook.cells[1]
    cell.cursor = 2
    return notebook, cell
  end
  local cases = {
    { "snake", "hello_world" }, { "kebab", "hello-world" },
    { "camel", "helloWorld", "hello_world" }, { "pascal", "HelloWorld" },
    { "constant", "HELLO_WORLD" },
  }
  for _, case in ipairs(cases) do
    local notebook, cell = fresh(case[3])
    eq(notebook:transform_current_word_naming(case[1]), true)
    eq(cell.source, case[2])
  end
  local notebook, cell = fresh()
  eq(notebook:transform_current_word_naming("bogus"), false)
  cell.source = "hello_world"
  eq(notebook:transform_current_word_naming("snake"), false)
end)

test("duplicates, deletes, reverses, and moves the current word", function()
  local Notebook = require("notebook.model")
  local source = "alpha beta gamma"
  local function fresh(word)
    local notebook = Notebook.new({ cells = {
      { kind = "markdown", source = source },
    } })
    local cell = notebook.cells[1]
    cell.cursor = source:find(word or "beta", 1, true)
    return notebook, cell
  end
  local notebook, cell = fresh()
  eq(notebook:duplicate_current_word(), true)
  eq(cell.source, "alpha beta beta gamma")
  notebook, cell = fresh()
  eq(notebook:delete_current_word(), true)
  eq(cell.source, "alpha gamma")
  notebook, cell = fresh()
  eq(notebook:reverse_current_word(), true)
  eq(cell.source, "alpha ateb gamma")
  notebook, cell = fresh()
  eq(notebook:move_current_word(-1), true)
  eq(cell.source, "beta alpha gamma")
  notebook, cell = fresh()
  eq(notebook:move_current_word(1), true)
  eq(cell.source, "alpha gamma beta")
  notebook, cell = fresh("alpha")
  eq(notebook:move_current_word(-1), false)
  notebook, cell = fresh("gamma")
  eq(notebook:move_current_word(1), false)
end)

test("wraps the current word in bold, italic, code, strike, highlight", function()
  local Notebook = require("notebook.model")
  local source = "alpha beta gamma"
  local function fresh()
    local notebook = Notebook.new({ cells = {
      { kind = "markdown", source = source },
    } })
    local cell = notebook.cells[1]
    cell.cursor = source:find("beta", 1, true) + 1
    return notebook, cell
  end
  local cases = {
    { "bold", "**beta**" }, { "italic", "*beta*" },
    { "code", "`beta`" }, { "strike", "~~beta~~" },
    { "highlight", "==beta==" },
  }
  for _, case in ipairs(cases) do
    local notebook, cell = fresh()
    eq(notebook:style_current_word(case[1]), true)
    eq(cell.source, "alpha " .. case[2] .. " gamma")
  end
  local notebook, cell = fresh()
  eq(notebook:style_current_word("bold"), true)
  eq(notebook:style_current_word("bold"), true)
  eq(cell.source, source)
  local _, code_cell = fresh()
  code_cell.kind = "code"
  eq(notebook:style_current_word("bogus"), false)
end)

test("converts the current section to five callout kinds", function()
  local Notebook = require("notebook.model")
  local source = "# A\ntext\n## B\nsub\n# C\nend"
  local labels = {
    { "note", "NOTE" }, { "tip", "TIP" }, { "important", "IMPORTANT" },
    { "warning", "WARNING" }, { "caution", "CAUTION" },
  }
  for _, entry in ipairs(labels) do
    local notebook = Notebook.new({ cells = {
      { kind = "markdown", source = source },
    } })
    local cell = notebook.cells[1]
    cell.cursor = source:find("## B", 1, true)
    eq(notebook:set_current_section_callout(entry[1]), true)
    eq(cell.source, "# A\ntext\n> [!" .. entry[2] ..
      "]\n> ## B\n> sub\n# C\nend")
  end
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = source },
  } })
  eq(notebook:set_current_section_callout("bogus"), false)
end)

test("converts the current section to quote, bullet, ordered, task, plain", function()
  local Notebook = require("notebook.model")
  local source = "# A\ntext\n## B\nsub\n# C\nend"
  local function fresh(text)
    local notebook = Notebook.new({ cells = {
      { kind = "markdown", source = text or source },
    } })
    local cell = notebook.cells[1]
    cell.cursor = (text or source):find("## B", 1, true) or 1
    return notebook, cell
  end
  local cases = {
    { "quote", "# A\ntext\n> B\n> sub\n# C\nend" },
    { "bullet", "# A\ntext\n- B\n- sub\n# C\nend" },
    { "ordered", "# A\ntext\n1. B\n2. sub\n# C\nend" },
    { "task", "# A\ntext\n- [ ] B\n- [ ] sub\n# C\nend" },
  }
  for _, case in ipairs(cases) do
    local notebook, cell = fresh()
    eq(notebook:set_current_section_prefix(case[1]), true)
    eq(cell.source, case[2])
  end
  local notebook, cell = fresh()
  eq(notebook:set_current_section_prefix("plain"), true)
  eq(cell.source, "# A\ntext\nB\nsub\n# C\nend")
  eq(notebook:set_current_section_prefix("bogus"), false)
end)

test("wraps the current heading section in five Markdown styles", function()
  local Notebook = require("notebook.model")
  local source = "# A\ntext\n## B\nsub\n# C\nend"
  local function fresh()
    local notebook = Notebook.new({ cells = {
      { kind = "markdown", source = source },
    } })
    local cell = notebook.cells[1]
    cell.cursor = source:find("## B", 1, true)
    return notebook, cell
  end
  local cases = {
    { "bold", "**## B\nsub**" }, { "italic", "*## B\nsub*" },
    { "code", "`## B\nsub`" }, { "strike", "~~## B\nsub~~" },
    { "highlight", "==## B\nsub==" },
  }
  for _, case in ipairs(cases) do
    local notebook, cell = fresh()
    eq(notebook:style_current_section(case[1]), true)
    eq(cell.source, "# A\ntext\n" .. case[2] .. "\n# C\nend")
  end
  local notebook, cell = fresh()
  eq(notebook:style_current_section("bold"), true)
  eq(notebook:style_current_section("bold"), true)
  eq(cell.source, source)
  eq(notebook:style_current_section("bogus"), false)
end)

test("transforms the case of the current heading section", function()
  local Notebook = require("notebook.model")
  local source = "# A\nhello WORLD.\n\n## B\ntext\n# C\nend"
  local function fresh()
    local notebook = Notebook.new({ cells = {
      { kind = "markdown", source = source },
    } })
    local cell = notebook.cells[1]
    cell.cursor = source:find("## B", 1, true)
    return notebook, cell
  end
  local notebook, cell = fresh()
  eq(notebook:transform_current_section_case("upper"), true)
  eq(cell.source, "# A\nhello WORLD.\n\n## B\nTEXT\n# C\nend")
  notebook, cell = fresh()
  eq(notebook:transform_current_section_case("lower"), true)
  eq(cell.source, "# A\nhello WORLD.\n\n## b\ntext\n# C\nend")
  notebook, cell = fresh()
  eq(notebook:transform_current_section_case("title"), true)
  eq(cell.source, "# A\nhello WORLD.\n\n## B\nText\n# C\nend")
  notebook, cell = fresh()
  eq(notebook:transform_current_section_case("sentence"), true)
  eq(cell.source, "# A\nhello WORLD.\n\n## b\nText\n# C\nend")
  notebook, cell = fresh()
  eq(notebook:transform_current_section_case("toggle"), true)
  eq(cell.source, "# A\nhello WORLD.\n\n## b\nTEXT\n# C\nend")
  eq(notebook:transform_current_section_case("bogus"), false)
end)

test("navigates to parent, sibling, and child sections", function()
  local Notebook = require("notebook.model")
  local source = "# A\n## B\n### C\n## D\n# E"
  local function fresh(heading)
    local notebook = Notebook.new({ cells = {
      { kind = "markdown", source = source },
    } })
    local cell = notebook.cells[1]
    cell.cursor = source:find(heading, 1, true)
    return notebook, cell
  end
  local notebook, cell = fresh("## B")
  eq(notebook:goto_related_section("parent"), true)
  eq(cell.cursor, 1)
  notebook, cell = fresh("## B")
  eq(notebook:goto_related_section("next-sibling"), true)
  eq(cell.cursor, source:find("## D", 1, true))
  notebook, cell = fresh("## D")
  eq(notebook:goto_related_section("previous-sibling"), true)
  eq(cell.cursor, source:find("## B", 1, true))
  notebook, cell = fresh("## B")
  eq(notebook:goto_related_section("first-child"), true)
  eq(cell.cursor, source:find("### C", 1, true))
  notebook, cell = fresh("## B")
  eq(notebook:goto_related_section("last-child"), true)
  eq(cell.cursor, source:find("### C", 1, true))
  notebook, cell = fresh("# A")
  eq(notebook:goto_related_section("parent"), false)
  eq(notebook:goto_related_section("previous-sibling"), false)
  eq(notebook:goto_related_section("last-child"), true)
  eq(cell.cursor, source:find("## D", 1, true))
end)

test("selects, duplicates, and deletes the current heading section", function()
  local Notebook = require("notebook.model")
  local source = "# A\ntext A\n## B\ntext B\n# C\ntext C"
  local function fresh()
    local notebook = Notebook.new({ cells = {
      { kind = "markdown", source = source },
    } })
    local cell = notebook.cells[1]
    cell.cursor = source:find("## B", 1, true)
    return notebook, cell
  end
  local notebook, cell = fresh()
  eq(notebook:current_section_text(), "## B\ntext B")
  eq(notebook:select_section_start(), true)
  eq(cell.cursor, source:find("## B", 1, true))
  eq(notebook:select_section_end(), true)
  eq(cell.cursor, source:find("text B", 1, true) + #"text B")
  notebook, cell = fresh()
  eq(notebook:duplicate_section(), true)
  eq(cell.source,
    "# A\ntext A\n## B\ntext B\n\n## B\ntext B\n# C\ntext C")
  notebook, cell = fresh()
  eq(notebook:delete_section(), true)
  eq(cell.source, "# A\ntext A\n\n# C\ntext C")
  cell.source = "plain"
  cell.cursor = 1
  eq(notebook:current_section_text(), nil)
end)

test("navigates to next/previous headings by level, skipping fences", function()
  local Notebook = require("notebook.model")
  local source = "# A\n## B\n### C\n# D\n```\n# fenced\n```\n# E"
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = source },
    { kind = "markdown", source = "# F" },
  } })
  local cell = notebook.cells[1]
  cell.cursor = 1
  eq(notebook:goto_heading_level(1, 1), true)
  eq(cell.cursor, source:find("# D", 1, true))
  eq(notebook:goto_heading_level(1, 1), true)
  eq(cell.cursor, source:find("# E", 1, true))
  eq(notebook:goto_heading_level(1, 1), true)
  eq(notebook.active, 2)
  eq(notebook.cells[2].cursor, 1)
  notebook:select(1)
  cell.cursor = source:find("# E", 1, true)
  eq(notebook:goto_heading_level(1, -1), true)
  eq(cell.cursor, source:find("# D", 1, true))
  eq(notebook:goto_heading_level(1, -1), true)
  eq(cell.cursor, 1)
  cell.cursor = 1
  eq(notebook:goto_heading_level(2, 1), true)
  eq(cell.cursor, source:find("## B", 1, true))
  cell.cursor = source:find("### C", 1, true)
  eq(notebook:goto_heading_level(2, -1), true)
  eq(cell.cursor, source:find("## B", 1, true))
  cell.cursor = 1
  eq(notebook:goto_heading_level(4, 1), false)
end)

test("moves the cursor between inline, wiki, and any Markdown links", function()
  local Notebook = require("notebook.model")
  local source = "text [A](u) [[B]] [C](v)"
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = source },
  } })
  local cell = notebook.cells[1]
  cell.cursor = 1
  eq(notebook:goto_markdown_link("inline", 1), true)
  eq(cell.cursor, source:find("[A]", 1, true))
  eq(notebook:goto_markdown_link("inline", 1), true)
  eq(cell.cursor, source:find("[C]", 1, true))
  eq(notebook:goto_markdown_link("inline", 1), false)
  cell.cursor = #source + 1
  eq(notebook:goto_markdown_link("inline", -1), true)
  eq(cell.cursor, source:find("[C]", 1, true))
  cell.cursor = 1
  eq(notebook:goto_markdown_link("wiki", 1), true)
  eq(cell.cursor, source:find("[[B]]", 1, true))
  cell.cursor = 1
  eq(notebook:goto_markdown_link("any", 1), true)
  eq(cell.cursor, source:find("[A]", 1, true))
  eq(notebook:goto_markdown_link("any", 1), true)
  eq(cell.cursor, source:find("[[B]]", 1, true))
  eq(notebook:goto_markdown_link("any", 1), true)
  eq(cell.cursor, source:find("[C]", 1, true))
end)

test("moves the cursor by paragraph, word start/end, and sentence", function()
  local Notebook = require("notebook.model")
  local source = "One. Two! Three?\nfour five.\n\nSix."
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = source },
  } })
  local cell = notebook.cells[1]
  local four = source:find("four", 1, true)
  cell.cursor = four + 2
  eq(notebook:move_cursor_word_start(), true)
  eq(cell.cursor, four)
  eq(notebook:move_cursor_word_end(), true)
  eq(cell.cursor, source:find(" five", four, true))
  cell.cursor = 1
  eq(notebook:move_cursor_next_sentence(), true)
  eq(cell.cursor, source:find("Two", 1, true))
  cell.cursor = source:find("Three", 1, true)
  eq(notebook:move_cursor_previous_sentence(), true)
  eq(cell.cursor, source:find("Two", 1, true))
  cell.cursor = source:find("Six", 1, true)
  eq(notebook:move_cursor_previous_paragraph(), true)
  eq(cell.cursor, source:find("Six", 1, true))
  cell.cursor = 1
  eq(notebook:move_cursor_previous_paragraph(), false)
end)

test("moves the cursor to cell edges, adjacent lines, and next paragraph", function()
  local Notebook = require("notebook.model")
  local source = "one\ntwo\n\nthree\nfour"
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = source },
  } })
  local cell = notebook.cells[1]
  cell.cursor = 6
  eq(notebook:move_cursor_cell_start(), true)
  eq(cell.cursor, 1)
  eq(notebook:move_cursor_cell_end(), true)
  eq(cell.cursor, #source + 1)
  cell.cursor = 1
  eq(notebook:move_cursor_next_line_start(), true)
  eq(cell.cursor, 5)
  cell.cursor = 6
  eq(notebook:move_cursor_previous_line_start(), true)
  eq(cell.cursor, 1)
  cell.cursor = 1
  eq(notebook:move_cursor_next_paragraph(), true)
  eq(cell.cursor, 10)
  cell.cursor = #source + 1
  eq(notebook:move_cursor_next_paragraph(), false)
end)

test("moves the cursor to line edges, first nonblank, and words", function()
  local Notebook = require("notebook.model")
  local source = "  alpha beta\n  gamma"
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = source },
  } })
  local cell = notebook.cells[1]
  cell.cursor = 5
  eq(notebook:move_cursor_line_start(), true)
  eq(cell.cursor, 1)
  cell.cursor = 5
  eq(notebook:move_cursor_line_end(), true)
  eq(cell.cursor, 13)
  cell.cursor = 1
  eq(notebook:move_cursor_first_nonblank(), true)
  eq(cell.cursor, 3)
  cell.cursor = 1
  eq(notebook:move_cursor_next_word(), true)
  eq(cell.cursor, 3)
  eq(notebook:move_cursor_next_word(), true)
  eq(cell.cursor, 9)
  cell.cursor = 10
  eq(notebook:move_cursor_previous_word(), true)
  eq(cell.cursor, 9)
  cell.cursor = 1
  eq(notebook:move_cursor_previous_word(), false)
end)

test("reports cursor line/column and cell word/line counts", function()
  local Notebook = require("notebook.model")
  local notebook = Notebook.new({ cells = {
    { kind = "code", source = "alpha beta\nsecond line\n" },
    { kind = "markdown", source = "" },
  } })
  local cell = notebook.cells[1]
  cell.cursor = 12
  local line, column, text = notebook:cursor_position()
  eq(line, 2)
  eq(column, 1)
  eq(text, "second line")
  eq(notebook:cell_word_count(), 4)
  eq(notebook:cell_line_count(), 3)
  notebook:select(2)
  line, column, text = notebook:cursor_position()
  eq(line, 1)
  eq(column, 1)
  eq(text, "")
  eq(notebook:cell_word_count(), 0)
  eq(notebook:cell_line_count(), 0)
end)

test("joins previous/adjacent cells and splits Markdown sections", function()
  local Notebook = require("notebook.model")
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = "a" },
    { kind = "markdown", source = "b" },
    { kind = "code", source = "c" },
  } })
  notebook:select(2)
  eq(notebook:join_cell_with_previous(), true)
  eq(notebook.cells[1].source, "a\nb")
  eq(notebook.active, 1)
  notebook:select(2)
  eq(notebook:join_cell_with_previous(), false)
  local adjacent = Notebook.new({ cells = {
    { kind = "markdown", source = "a" },
    { kind = "markdown", source = "b" },
    { kind = "markdown", source = "c" },
    { kind = "code", source = "d" },
  } })
  adjacent:select(2)
  eq(adjacent:join_adjacent_cells(), true)
  eq(#adjacent.cells, 2)
  eq(adjacent.cells[1].source, "a\nb\nc")
  local blank = Notebook.new({ cells = {
    { kind = "markdown", source = "a\nb\n\nc" },
  } })
  eq(blank:split_markdown_blank_lines(), true)
  eq(#blank.cells, 2)
  eq(blank.cells[1].source, "a\nb")
  eq(blank.cells[2].source, "c")
  local headings = Notebook.new({ cells = {
    { kind = "markdown", source = "# A\na\n## B\nb" },
  } })
  eq(headings:split_markdown_headings(), true)
  eq(#headings.cells, 2)
  eq(headings.cells[2].source, "## B\nb")
  local rules = Notebook.new({ cells = {
    { kind = "markdown", source = "a\n\n---\n\nb" },
  } })
  eq(rules:split_markdown_rules(), true)
  eq(#rules.cells, 2)
  eq(rules.cells[1].source, "a")
  eq(rules.cells[2].source, "b")
end)

test("splits Markdown cells at quotes, lists, tables, fences, and callouts", function()
  local Notebook = require("notebook.model")
  local function split(source, method)
    local notebook = Notebook.new({ cells = {
      { kind = "markdown", source = source },
    } })
    return notebook, notebook[method](notebook)
  end
  local notebook, ok = split("intro\n\n> q\n\noutro", "split_markdown_blockquotes")
  eq(ok, true)
  eq(#notebook.cells, 3)
  eq(notebook.cells[2].source, "> q")
  notebook, ok = split("intro\n\n- a\n- b\n\noutro", "split_markdown_lists")
  eq(ok, true)
  eq(#notebook.cells, 3)
  eq(notebook.cells[2].source, "- a\n- b")
  notebook, ok = split("intro\n\n| A |\n| --- |\n| 1 |\n\noutro",
    "split_markdown_tables")
  eq(ok, true)
  eq(#notebook.cells, 3)
  eq(notebook.cells[2].source, "| A |\n| --- |\n| 1 |")
  notebook, ok = split("intro\n\n```lua\nx\n```\n\noutro",
    "split_markdown_fences")
  eq(ok, true)
  eq(#notebook.cells, 3)
  eq(notebook.cells[2].source, "```lua\nx\n```")
  notebook, ok = split("intro\n\n> [!NOTE]\n> body\n\noutro",
    "split_markdown_callouts")
  eq(ok, true)
  eq(#notebook.cells, 3)
  eq(notebook.cells[2].source, "> [!NOTE]\n> body")
end)

test("moves cells to edges, splits, joins, and seeks code cells", function()
  local Notebook = require("notebook.model")
  local notebook = Notebook.new({ cells = {
    { kind = "code", source = "one" },
    { kind = "markdown", source = "note" },
    { kind = "code", source = "two" },
  } })
  notebook:select(2)
  eq(notebook:move_cell_edge("top"), true)
  eq(notebook.cells[1].source, "note")
  eq(notebook.active, 1)
  eq(notebook:move_cell_edge("bottom"), true)
  eq(notebook.cells[3].source, "note")
  eq(notebook.active, 3)

  local code = notebook.cells[2]
  code.source = "ab\ncd"
  code.cursor = 4
  notebook:select(2)
  eq(notebook:split_cell(), true)
  eq(code.source, "ab\n")
  eq(notebook.cells[3].source, "cd")
  eq(notebook.active, 3)
  eq(notebook.cells[3].output, "")
  eq(notebook:join_cell_with_next(), false)

  local joined = notebook.cells[1]
  joined.source = "left"
  notebook.cells[2].source = "right"
  notebook:select(1)
  notebook.cells[2].kind = "code"
  eq(notebook:join_cell_with_next(), true)
  eq(joined.source, "left\nright")
  eq(joined.cursor, 6)
  eq(#notebook.cells, 3)

  notebook:select(1)
  eq(notebook:goto_code_cell(1), true)
  eq(notebook.active, 2)
  eq(notebook:goto_code_cell(-1), true)
  eq(notebook.active, 1)
end)

test("jumps between cells with outputs, scenes, and widgets", function()
  local Notebook = require("notebook.model")
  local notebook = Notebook.new({ cells = {
    { kind = "code", source = "a", output = "" },
    { kind = "code", source = "b", output = "text" },
    { kind = "code", source = "c", output = "" },
    { kind = "code", source = "d", scene = { type = "cube" } },
    { kind = "code", source = "e", output = "" },
    { kind = "code", source = "f", widgets = { { kind = "slider" } } },
  } })
  notebook:select(1)
  eq(notebook:goto_content_cell("output", 1), true)
  eq(notebook.active, 2)
  eq(notebook:goto_content_cell("output", 1), false)
  eq(notebook:goto_content_cell("scene", 1), true)
  eq(notebook.active, 4)
  eq(notebook:goto_content_cell("scene", -1), false)
  notebook:select(1)
  eq(notebook:goto_content_cell("widgets", 1), true)
  eq(notebook.active, 6)
  eq(notebook:goto_content_cell("widgets", -1), false)
  notebook:select(4)
  eq(notebook:goto_content_cell("output", -1), true)
  eq(notebook.active, 2)
  eq(notebook:goto_content_cell("bogus", 1), false)
end)

test("jumps to markdown, long-output, and running cells", function()
  local Notebook = require("notebook.model")
  local long = table.concat({ "a", "b", "c", "d", "e", "f", "g" }, "\n")
  local notebook = Notebook.new({ cells = {
    { kind = "code", source = "a" },
    { kind = "markdown", source = "# title" },
    { kind = "code", source = "b", output = long },
    { kind = "code", source = "c", running = true },
  } })
  notebook:select(1)
  eq(notebook:goto_content_cell("markdown", 1), true)
  eq(notebook.active, 2)
  eq(notebook:goto_content_cell("markdown", 1), false)
  eq(notebook:goto_content_cell("long-output", 1), true)
  eq(notebook.active, 3)
  eq(notebook:goto_content_cell("long-output", -1), false)
  eq(notebook:goto_content_cell("running", 1), true)
  eq(notebook.active, 4)
  eq(notebook:goto_content_cell("running", -1), false)
end)

test("jumps to cell edges, kind edges, and error cells", function()
  local Notebook = require("notebook.model")
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = "intro" },
    { kind = "code", source = "a" },
    { kind = "code", source = "b", error = "boom" },
    { kind = "markdown", source = "middle" },
    { kind = "code", source = "c" },
  } })
  notebook:select(3)
  eq(notebook:goto_cell_edge("first"), true)
  eq(notebook.active, 1)
  eq(notebook:goto_cell_edge("last"), true)
  eq(notebook.active, 5)
  eq(notebook:goto_kind_edge("markdown", "first"), true)
  eq(notebook.active, 1)
  eq(notebook:goto_kind_edge("markdown", "last"), true)
  eq(notebook.active, 4)
  eq(notebook:goto_kind_edge("code", "first"), true)
  eq(notebook.active, 2)
  eq(notebook:goto_kind_edge("code", "last"), true)
  eq(notebook.active, 5)
  notebook:select(1)
  eq(notebook:goto_error_cell(1), true)
  eq(notebook.active, 3)
  eq(notebook:goto_error_cell(1), false)
  notebook.cells[1].error = "older"
  eq(notebook:goto_error_cell(-1), true)
  eq(notebook.active, 1)
  eq(notebook:goto_kind_edge("image", "first"), false)
end)

test("renames the existing title or inserts a heading", function()
  local Notebook = require("notebook.model")
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = "# Old\nbody" },
  } })
  eq(notebook:set_title("New"), true)
  eq(notebook.cells[1].source, "# New\nbody")
  eq(notebook:title(), "New")
  eq(notebook:set_title("New"), false)
  eq(notebook:set_title(""), false)
  notebook.cells[1].source = "prose only"
  eq(notebook:set_title("Inserted"), true)
  eq(notebook.cells[1].kind, "markdown")
  eq(notebook.cells[1].source, "# Inserted")
  eq(notebook.active, 1)
end)

current = "undo tree"
test("preserves branches after undo and edit", function()
  local Notebook = require("notebook.model")
  local notebook = Notebook.new({ cells = { { kind = "code", source = "" } } })
  notebook:insert("a")
  notebook:undo()
  notebook:insert("b")
  notebook:flush_history()
  local nodes = notebook:history_nodes_flat()
  assert(#nodes >= 3, #nodes)
  notebook:undo()
  eq(notebook.cells[1].source, "")
  notebook:redo()
  eq(notebook.cells[1].source, "b")
  local target
  for _, item in ipairs(nodes) do
    if item.node.label == "insert text" then target = item.node.id; break end
  end
  assert(notebook:restore_history(target))
  eq(notebook.cells[1].source, "a")
end)

current = "insertion"
test("adds a cell after the focused cell", function()
  local Notebook = require("notebook.model")
  local notebook = Notebook.new({ cells = {
    { kind = "code", source = "a" },
    { kind = "code", source = "b" },
    { kind = "code", source = "c" },
  } })
  notebook:select(2)
  notebook:add_cell("code")
  eq(#notebook.cells, 4)
  eq(notebook.cells[3].source, "")
  eq(notebook.cells[4].source, "c")
  eq(notebook.active, 3)
end)

current = "vim word objects"
test("finds inner and around word ranges", function()
  local Notebook = require("notebook.model")
  local notebook = Notebook.new({ cells = {
    { kind = "code", source = "alpha beta gamma" },
  } })
  notebook:selected().cursor = 8
  local first, last = notebook:word_range(true)
  eq(first, 7)
  eq(last, 11)
  notebook:delete_range(first, last + 1)
  eq(notebook:selected().source, "alpha gamma")
end)

current = "markdown editing"
test("edits markdown cells", function()
  local Notebook = require("notebook.model")
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = "hello" },
  } })
  notebook:selected().cursor = 6
  notebook:insert("!")
  eq(notebook:selected().source, "hello!")
  eq(notebook:selected().cursor, 7)
  notebook:backspace()
  eq(notebook:selected().source, "hello")
  notebook:cursor_home()
  eq(notebook:selected().cursor, 1)
end)
test("toggles one Markdown task marker without changing the rest", function()
  local Notebook = require("notebook.model")
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = "- [ ] first\n  * [x] second\nplain" },
  } })
  eq(notebook:toggle_task(1, 1), true)
  eq(notebook.cells[1].source,
    "- [x] first\n  * [x] second\nplain")
  eq(notebook.dirty, true)
  eq(notebook:toggle_task(1, 2), false)
  eq(notebook.cells[1].source,
    "- [x] first\n  * [ ] second\nplain")
  eq(notebook:toggle_task(1, 3), nil)
  eq(notebook:toggle_task(2, 1), nil)
  notebook:undo()
  eq(notebook.cells[1].source,
    "- [x] first\n  * [x] second\nplain")
end)

current = "line editing"
test("moves, duplicates, comments, indents, and seeks source lines", function()
  local Notebook = require("notebook.model")
  local notebook = Notebook.new({ cells = {
    { kind = "code", source = "one\ntwo\nthree" },
  } })
  local cell = notebook.cells[1]
  cell.cursor = 6
  eq(notebook:shift_line(-1), true)
  eq(cell.source, "two\none\nthree")
  eq(cell.cursor, 2)
  eq(notebook:shift_line(-1), false)

  cell.source = "one\ntwo"
  cell.cursor = 6
  eq(notebook:duplicate_line(), true)
  eq(cell.source, "one\ntwo\ntwo")
  eq(cell.cursor, 10)

  cell.source = "  value = 1"
  cell.cursor = 5
  eq(notebook:toggle_comment(), true)
  eq(cell.source, "  -- value = 1")
  eq(notebook:toggle_comment(), true)
  eq(cell.source, "  value = 1")

  cell.source = "line"
  cell.cursor = 3
  eq(notebook:indent_line(1), true)
  eq(cell.source, "  line")
  eq(notebook:indent_line(-1), true)
  eq(cell.source, "line")

  cell.source = "first\nsecond\nthird"
  eq(notebook:go_to_line(3), true)
  eq(cell.cursor, 14)
  eq(notebook:go_to_line(4), false)
  cell.kind = "markdown"
  eq(notebook:toggle_comment(), false)
end)

test("moves and deletes by word and joins lines", function()
  local Notebook = require("notebook.model")
  local notebook = Notebook.new({ cells = {
    { kind = "code", source = "alpha beta gamma" },
  } })
  local cell = notebook.cells[1]
  cell.cursor = 1
  eq(notebook:move_word(1), true)
  eq(cell.cursor, 7)
  eq(notebook:move_word(1), true)
  eq(cell.cursor, 12)
  eq(notebook:move_word(-1), true)
  eq(cell.cursor, 7)

  cell.cursor = #cell.source + 1
  eq(notebook:delete_word(-1), true)
  eq(cell.source, "alpha beta ")
  cell.cursor = 1
  eq(notebook:delete_word(1), true)
  eq(cell.source, "beta ")

  cell.source = "alpha\n  beta"
  cell.cursor = 3
  eq(notebook:join_line(), true)
  eq(cell.source, "alpha beta")
  eq(cell.cursor, 7)
  cell.source = "a\nb\nc"
  eq(notebook:cursor_cell_start(), true)
  eq(cell.cursor, 1)
  eq(notebook:cursor_cell_end(), true)
  eq(cell.cursor, #cell.source + 1)
end)

test("toggles inline Markdown formatting around the current word", function()
  local Notebook = require("notebook.model")
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = "alpha beta" },
  } })
  local cell = notebook.cells[1]
  cell.cursor = 3
  eq(notebook:toggle_inline("**", "**", "bold"), true)
  eq(cell.source, "**alpha** beta")
  eq(cell.cursor, 5)
  eq(notebook:toggle_inline("**", "**", "bold"), true)
  eq(cell.source, "alpha beta")
  eq(cell.cursor, 3)
  cell.cursor = 8
  eq(notebook:toggle_inline("*", "*", "italic"), true)
  eq(cell.source, "alpha *beta*")
  cell.cursor = 1
  eq(notebook:toggle_inline("`", "`", "code"), true)
  assert(cell.source:find("`alpha`", 1, true) == 1)
  cell.cursor = 1
  eq(notebook:toggle_inline("==", "==", "highlight"), true)
  assert(cell.source:find("==`alpha`==", 1, true) == 1)
  cell.cursor = 1
  eq(notebook:toggle_inline("~~", "~~", "strike"), true)
  assert(cell.source:find("~~==`alpha`==~~", 1, true) == 1)
  cell.kind = "code"
  eq(notebook:toggle_inline("**", "**", "bold"), false)
end)

test("toggles Markdown block prefixes and heading levels", function()
  local Notebook = require("notebook.model")
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = "text" },
  } })
  local cell = notebook.cells[1]
  cell.cursor = 2
  eq(notebook:toggle_block("quote"), true)
  eq(cell.source, "> text")
  eq(notebook:toggle_block("quote"), true)
  eq(cell.source, "text")
  eq(notebook:toggle_block("bullet"), true)
  eq(cell.source, "- text")
  eq(notebook:toggle_block("bullet"), true)
  eq(cell.source, "text")
  eq(notebook:toggle_block("ordered"), true)
  eq(cell.source, "1. text")
  eq(notebook:toggle_block("ordered"), true)
  eq(cell.source, "text")
  eq(notebook:cycle_heading(), true)
  eq(cell.source, "# text")
  eq(notebook:cycle_heading(), true)
  eq(cell.source, "## text")
  eq(notebook:cycle_heading(), true)
  eq(cell.source, "### text")
  eq(notebook:cycle_heading(), true)
  eq(cell.source, "text")
  cell.cursor = 2
  eq(notebook:insert_link("https://example.test"), true)
  eq(cell.source, "[text](https://example.test)")
  eq(notebook:insert_link(""), false)
  cell.kind = "code"
  eq(notebook:toggle_block("quote"), false)
end)

test("sets task states and converts task/bullet lists", function()
  local Notebook = require("notebook.model")
  local source = "- [ ] one\n- [x] two\n- bullet\nplain"
  local function fresh()
    local notebook = Notebook.new({ cells = {
      { kind = "markdown", source = source },
    } })
    return notebook, notebook.cells[1]
  end
  local notebook, cell = fresh()
  eq(notebook:check_all_tasks(), true)
  assert(cell.source:find("- [x] one", 1, true))
  assert(cell.source:find("- [x] two", 1, true))
  eq(notebook:uncheck_all_tasks(), true)
  assert(cell.source:find("- [ ] two", 1, true))
  eq(notebook:toggle_all_tasks(), true)
  assert(cell.source:find("- [x] one", 1, true))
  assert(cell.source:find("- [x] two", 1, true))
  notebook, cell = fresh()
  eq(notebook:tasks_to_bullets(), true)
  assert(cell.source:find("- one", 1, true))
  assert(cell.source:find("%[", 1, true) == nil)
  notebook, cell = fresh()
  eq(notebook:bullets_to_tasks(), true)
  assert(cell.source:find("- [ ] bullet", 1, true))
  cell.kind = "code"
  eq(notebook:check_all_tasks(), false)
end)

test("inserts arbitrary snippets at the caret", function()
  local Notebook = require("notebook.model")
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = "alpha" },
    { kind = "code", source = "code" },
  } })
  local cell = notebook.cells[1]
  cell.cursor = 3
  eq(notebook:insert_snippet("XYZ"), true)
  eq(cell.source, "alXYZpha")
  eq(cell.cursor, 6)
  eq(notebook:insert_snippet(""), false)
  notebook:select(2)
  notebook.cells[2].cursor = 5
  eq(notebook:insert_snippet("-- note"), true)
  eq(notebook.cells[2].source, "code-- note")
end)

test("inserts Markdown callout templates", function()
  local Notebook = require("notebook.model")
  for _, kind in ipairs({ "note", "tip", "important", "warning",
    "caution" }) do
    local notebook = Notebook.new({ cells = {
      { kind = "markdown", source = "" },
    } })
    local cell = notebook.cells[1]
    eq(notebook:insert_callout(kind), true)
    local label = kind:upper()
    eq(cell.source, "> [!" .. label .. "]\n> \n")
    eq(cell.cursor, #cell.source + 1)
  end
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = "text" },
  } })
  notebook.cells[1].cursor = 5
  eq(notebook:insert_callout("note"), true)
  assert(notebook.cells[1].source:find("text\n> [!NOTE]", 1, true))
  eq(notebook:insert_callout("unknown"), false)
  notebook.cells[1].kind = "code"
  eq(notebook:insert_callout("note"), false)
end)

test("toggles task items and inserts Markdown blocks", function()
  local Notebook = require("notebook.model")
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = "task" },
  } })
  local cell = notebook.cells[1]
  cell.cursor = 2
  eq(notebook:toggle_task_item(), true)
  eq(cell.source, "- [ ] task")
  eq(notebook:toggle_task_item(), true)
  eq(cell.source, "- [x] task")
  eq(notebook:toggle_task_item(), true)
  eq(cell.source, "- [ ] task")

  cell.source = ""
  cell.cursor = 1
  eq(notebook:insert_markdown_block("rule"), true)
  eq(cell.source, "---\n")
  eq(notebook:insert_markdown_block("code", "lua"), true)
  eq(cell.source, "---\n```lua\n\n```\n")
  eq(notebook:insert_markdown_block("table"), true)
  assert(cell.source:find("| Column | Column |", 1, true) ~= nil)
  eq(notebook:insert_markdown_block("unknown"), false)

  cell.source = "note"
  cell.cursor = 5
  eq(notebook:insert_footnote(), true)
  eq(cell.source, "note[^1]\n\n[^1]: ")
  eq(notebook:insert_footnote(), true)
  assert(cell.source:find("[^2]", 1, true) ~= nil)
  cell.kind = "code"
  eq(notebook:toggle_task_item(), false)
end)

test("computes table shape and numeric column statistics", function()
  local Notebook = require("notebook.model")
  local source = table.concat({
    "| N | V |",
    "| --- | --- |",
    "| 10 | a |",
    "| 2 | b |",
    "| 1 | c |",
  }, "\n")
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = source },
  } })
  local cell = notebook.cells[1]
  cell.cursor = source:find("N", 1, true)
  local rows, columns = notebook:table_shape()
  eq(rows, 3)
  eq(columns, 2)
  local count, sum, average, minimum, maximum = notebook:table_numeric_stats()
  eq(count, 3)
  eq(sum, 13)
  assert(math.abs(average - 13 / 3) < 0.0001)
  eq(minimum, 1)
  eq(maximum, 10)
  cell.cursor = source:find("V", 1, true)
  eq(notebook:table_numeric_stats(), 0)
end)

test("computes column counts, median, and mode", function()
  local Notebook = require("notebook.model")
  local source = table.concat({
    "| N | V |", "| --- | --- |", "| 10 | a |", "| 2 | b |",
    "| 2 | c |", "| 4 | d |", "| text | e |",
  }, "\n")
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = source },
  } })
  local cell = notebook.cells[1]
  cell.cursor = source:find("N", 1, true)
  local count, unique, numbers, median, mode = notebook:table_column_stats()
  eq(count, 5)
  eq(unique, 4)
  eq(numbers, 4)
  eq(median, 3)
  eq(mode, "2")
  cell.cursor = source:find("V", 1, true)
  local empty_count, empty_unique, empty_numbers, empty_median, empty_mode =
    notebook:table_column_stats()
  eq(empty_count, 5)
  eq(empty_numbers, 0)
  eq(empty_median, nil)
  eq(empty_mode, "a")
end)

test("sorts numeric, reverses, and dedupes table rows", function()
  local Notebook = require("notebook.model")
  local source = table.concat({
    "| N | V |",
    "| --- | --- |",
    "| 10 | a |",
    "| 2 | b |",
    "| 1 | c |",
  }, "\n")
  local function fresh(text)
    local notebook = Notebook.new({ cells = {
      { kind = "markdown", source = text or source },
    } })
    return notebook, notebook.cells[1]
  end
  local notebook, cell = fresh()
  cell.cursor = source:find("N", 1, true)
  eq(notebook:sort_table_rows_numeric(false), true)
  assert(cell.source:find("| 1 | c |\n| 2 | b |\n| 10 | a |", 1, true))
  notebook, cell = fresh()
  cell.cursor = source:find("N", 1, true)
  eq(notebook:sort_table_rows_numeric(true), true)
  assert(cell.source:find("| 10 | a |\n| 2 | b |\n| 1 | c |", 1, true))
  notebook, cell = fresh()
  cell.cursor = source:find("N", 1, true)
  eq(notebook:reverse_table_rows(), true)
  assert(cell.source:find("| 1 | c |\n| 2 | b |\n| 10 | a |", 1, true))
  local dup = table.concat({
    "| N | V |", "| --- | --- |", "| 1 | a |", "| 1 | a |",
    "| 1 | b |",
  }, "\n")
  notebook, cell = fresh(dup)
  cell.cursor = dup:find("N", 1, true)
  eq(notebook:dedupe_table_rows(false), true)
  assert(cell.source:find("| 1 | a |\n| 1 | b |", 1, true))
  notebook, cell = fresh(dup)
  cell.cursor = dup:find("N", 1, true)
  eq(notebook:dedupe_table_rows(true), true)
  assert(cell.source:find("| 1 | a |", 1, true))
  assert(cell.source:find("| 1 | b |", 1, true) == nil)
end)

test("trims, fills, titles, and removes empty table parts", function()
  local Notebook = require("notebook.model")
  local source = table.concat({
    "| a header |  | C |",
    "| --- | --- | --- |",
    "|  1  |  |  |",
    "|  |  |  |",
  }, "\n")
  local function fresh(text)
    local notebook = Notebook.new({ cells = {
      { kind = "markdown", source = text or source },
    } })
    return notebook, notebook.cells[1]
  end
  local notebook, cell = fresh()
  cell.cursor = 3
  eq(notebook:trim_table_cells(), true)
  assert(cell.source:find("|a header||C|", 1, true))
  assert(cell.source:find("|1|||", 1, true))
  notebook, cell = fresh()
  cell.cursor = 3
  eq(notebook:fill_table_headers(), true)
  assert(cell.source:find("| a header | Column 2 | C |", 1, true))
  notebook, cell = fresh()
  cell.cursor = 3
  eq(notebook:title_table_headers(), true)
  assert(cell.source:find("| A Header |  | C |", 1, true))
  notebook, cell = fresh()
  cell.cursor = 3
  eq(notebook:remove_empty_table_rows(), true)
  assert(cell.source:find("|  |  |  |", 1, true) == nil)
  notebook, cell = fresh(table.concat({
    "| A |  | C |",
    "| --- | --- | --- |",
    "| 1 |  | 3 |",
  }, "\n"))
  cell.cursor = 3
  eq(notebook:remove_empty_table_columns(), true)
  assert(cell.source:find("| A | C |", 1, true))
  assert(cell.source:find("| 1 | 3 |", 1, true))
  cell.source = "plain"
  eq(notebook:trim_table_cells(), false)
end)

test("exports tables as JSON, HTML, Lua, and Markdown lists", function()
  local Notebook = require("notebook.model")
  local json = require("notebook.json")
  local source = table.concat({
    "| A | B |",
    "| --- | --- |",
    "| 1 | 2 |",
    "| 3 | 4 |",
  }, "\n")
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = source },
  } })
  local cell = notebook.cells[1]
  cell.cursor = source:find("A", 1, true)
  local header, body = notebook:table_data()
  eq(header[1], "A")
  eq(body[2][2], "4")
  local rows = json.decode(notebook:table_json(false))
  eq(rows[1][1], "1")
  local objects = json.decode(notebook:table_json(true))
  eq(objects[2].B, "4")
  local html = notebook:table_html()
  assert(html:find("<th>A</th>", 1, true))
  assert(html:find("<td>3</td>", 1, true))
  local lua = notebook:table_lua()
  assert(lua:find('{ "1", "2" }', 1, true))
  eq(notebook:table_markdown_list(), "- A: 1 · B: 2\n- A: 3 · B: 4")
  cell.source = "plain"
  eq(notebook:table_json(false), nil)
  eq(notebook:table_html(), nil)
end)

test("exports table data, sorts columns, and normalizes widths", function()
  local Notebook = require("notebook.model")
  local source = table.concat({
    "| A | B |",
    "| --- | --- |",
    "| 1 | 2 |",
    "| 3 | 4 |",
  }, "\n")
  local function fresh(text)
    local notebook = Notebook.new({ cells = {
      { kind = "markdown", source = text or source },
    } })
    return notebook, notebook.cells[1]
  end
  local notebook, cell = fresh()
  cell.cursor = source:find("A", 1, true)
  eq(notebook:table_delimited(","), "A,B\n1,2\n3,4")
  eq(notebook:table_delimited("\t"), "A\tB\n1\t2\n3\t4")
  notebook, cell = fresh()
  cell.cursor = source:find("A", 1, true)
  eq(notebook:sort_table_columns(false), true)
  assert(cell.source:find("| A | B |", 1, true) == 1)
  assert(cell.source:find("| 1 | 2 |", 1, true))
  notebook, cell = fresh()
  cell.cursor = source:find("A", 1, true)
  eq(notebook:sort_table_columns(true), true)
  assert(cell.source:find("| B | A |", 1, true) == 1)
  assert(cell.source:find("| 2 | 1 |", 1, true))
  notebook, cell = fresh(table.concat({
    "| A | B |",
    "| --- |",
    "| 1 |",
  }, "\n"))
  cell.cursor = 3
  eq(notebook:normalize_table(), true)
  eq(select(2, cell.source:gsub("|", "")), 9)
  cell.source = "plain"
  eq(notebook:table_delimited(","), nil)
  eq(notebook:sort_table_columns(false), false)
end)

test("moves and duplicates table columns and clears/deletes tables", function()
  local Notebook = require("notebook.model")
  local source = table.concat({
    "| A | B |",
    "| --- | --- |",
    "| 1 | 2 |",
    "| 3 | 4 |",
  }, "\n")
  local function fresh()
    local notebook = Notebook.new({ cells = {
      { kind = "markdown", source = source },
    } })
    return notebook, notebook.cells[1]
  end
  local notebook, cell = fresh()
  cell.cursor = source:find("B", 1, true)
  eq(notebook:move_table_column(-1), true)
  assert(cell.source:find("| B | A |\n| --- | --- |", 1, true) ~= nil)
  assert(cell.source:find("| 2 | 1 |", 1, true) ~= nil)
  notebook, cell = fresh()
  cell.cursor = source:find("A", 1, true)
  eq(notebook:duplicate_table_column(), true)
  eq(select(2, cell.source:gsub("|", "")), 16)
  notebook, cell = fresh()
  cell.cursor = source:find("A", 1, true)
  eq(notebook:clear_table_body(), true)
  eq(cell.source, "| A | B |\n| --- | --- |")
  notebook, cell = fresh()
  cell.cursor = source:find("A", 1, true)
  eq(notebook:delete_table(), true)
  eq(cell.source, "")
  cell.source = "plain"
  eq(notebook:delete_table(), false)
end)

test("aligns all Markdown table columns", function()
  local Notebook = require("notebook.model")
  local source = table.concat({
    "| A | B | C |",
    "| --- | :--- | ---: |",
    "| 1 | 2 | 3 |",
  }, "\n")
  local function fresh()
    local notebook = Notebook.new({ cells = {
      { kind = "markdown", source = source },
    } })
    return notebook, notebook.cells[1]
  end
  local notebook, cell = fresh()
  cell.cursor = source:find("A", 1, true)
  for mode, expected in pairs({
    left = "| :--- | :--- | :--- |",
    center = "| :---: | :---: | :---: |",
    right = "| ---: | ---: | ---: |",
    default = "| --- | --- | --- |",
  }) do
    notebook, cell = fresh()
    cell.cursor = source:find("A", 1, true)
    eq(notebook:align_table_all(mode), true)
    assert(cell.source:find(expected, 1, true))
  end
  notebook, cell = fresh()
  cell.cursor = source:find("A", 1, true)
  eq(notebook:align_table_all("cycle"), true)
  assert(cell.source:find("| :--- | :---: | --- |", 1, true))
  cell.source = "plain"
  eq(notebook:align_table_all("left"), false)
end)

test("moves, duplicates, and sorts Markdown table rows", function()
  local Notebook = require("notebook.model")
  local source = table.concat({
    "| A | B |",
    "| --- | --- |",
    "| 1 | x |",
    "| 3 | y |",
    "| 2 | z |",
  }, "\n")
  local function fresh()
    local notebook = Notebook.new({ cells = {
      { kind = "markdown", source = source },
    } })
    return notebook, notebook.cells[1]
  end
  local notebook, cell = fresh()
  cell.cursor = source:find("1", 1, true)
  eq(notebook:move_table_row(1), true)
  assert(cell.source:find("| 3 | y |\n| 1 | x |", 1, true) ~= nil)
  notebook, cell = fresh()
  cell.cursor = source:find("1", 1, true)
  eq(notebook:duplicate_table_row(), true)
  assert(cell.source:find("| 1 | x |\n| 1 | x |", 1, true) ~= nil)
  notebook, cell = fresh()
  cell.cursor = source:find("A", 1, true)
  eq(notebook:sort_table_rows(false), true)
  assert(cell.source:find("| 1 | x |\n| 2 | z |\n| 3 | y |",
    1, true) ~= nil)
  notebook, cell = fresh()
  cell.cursor = source:find("A", 1, true)
  eq(notebook:sort_table_rows(true), true)
  assert(cell.source:find("| 3 | y |\n| 2 | z |\n| 1 | x |",
    1, true) ~= nil)
  notebook, cell = fresh()
  cell.cursor = source:find("A", 1, true)
  eq(notebook:move_table_row(-1), false)
  cell.cursor = source:find("---", 1, true)
  eq(notebook:duplicate_table_row(), false)
end)

test("edits Markdown table rows, columns, and alignment", function()
  local Notebook = require("notebook.model")
  local source = table.concat({
    "| A | B |",
    "| --- | --- |",
    "| 1 | 2 |",
    "| 3 | 4 |",
  }, "\n")
  local function fresh()
    local notebook = Notebook.new({ cells = {
      { kind = "markdown", source = source },
    } })
    return notebook, notebook.cells[1]
  end
  local notebook, cell = fresh()
  cell.cursor = source:find("B", 1, true)
  eq(notebook:align_table_column(), true)
  assert(cell.source:find("| --- | :--- |", 1, true) ~= nil)
  notebook, cell = fresh()
  cell.cursor = source:find("1", 1, true)
  eq(notebook:insert_table_row(), true)
  assert(cell.source:find("| 1 | 2 |\n|   |   |", 1, true) ~= nil)
  notebook, cell = fresh()
  cell.cursor = source:find("1", 1, true)
  eq(notebook:delete_table_row(), true)
  assert(cell.source:find("| 1 | 2 |", 1, true) == nil)
  notebook, cell = fresh()
  cell.cursor = source:find("A", 1, true)
  eq(notebook:insert_table_column(), true)
  eq(select(2, cell.source:gsub("|", "")), 16)
  notebook, cell = fresh()
  cell.cursor = source:find("A", 1, true)
  eq(notebook:delete_table_column(), true)
  eq(select(2, cell.source:gsub("|", "")), 8)
  cell.source = "plain text"
  eq(notebook:insert_table_row(), false)
  cell.kind = "code"
  eq(notebook:delete_table_column(), false)
end)

test("indents, converts, and renumbers Markdown list items", function()
  local Notebook = require("notebook.model")
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = "- one\n  1) nested\n3. two\n" },
  } })
  local cell = notebook.cells[1]
  cell.cursor = 2
  eq(notebook:indent_list_item(1), true)
  assert(cell.source:find("  - one", 1, true) == 1)
  eq(notebook:indent_list_item(-1), true)
  assert(cell.source:find("- one", 1, true) == 1)
  eq(notebook:set_list_style("ordered"), true)
  assert(cell.source:find("1. one", 1, true) == 1)
  eq(notebook:set_list_style("bullet"), true)
  assert(cell.source:find("- one", 1, true) == 1)
  eq(notebook:renumber_ordered_list(), true)
  eq(cell.source, "- one\n  1) nested\n1. two\n")
  cell.cursor = 2
  cell.source = "plain"
  eq(notebook:indent_list_item(1), false)
  eq(notebook:renumber_ordered_list(), false)
end)

test("indents, dedents, and trims blank cell boundaries", function()
  local Notebook = require("notebook.model")
  local notebook = Notebook.new({ cells = {
    { kind = "code", source = "a\n\n  b\n" },
  } })
  local cell = notebook.cells[1]
  eq(notebook:indent_cell(1), true)
  eq(cell.source, "  a\n\n    b\n")
  eq(notebook:indent_cell(-1), true)
  eq(cell.source, "a\n\n  b\n")
  cell.source = "  a\n    b\n"
  eq(notebook:dedent_cell(), true)
  eq(cell.source, "a\n  b\n")
  cell.source = "\n \na\n"
  eq(notebook:trim_leading_blank_lines(), true)
  eq(cell.source, "a\n")
  cell.source = "a\n\n \n"
  eq(notebook:trim_trailing_blank_lines(), true)
  eq(cell.source, "a\n")
  eq(notebook:trim_trailing_blank_lines(), false)
  cell.source = "a"
  eq(notebook:dedent_cell(), false)
end)

test("sorts, reverses, dedupes, and strips blank lines in a cell", function()
  local Notebook = require("notebook.model")
  local notebook = Notebook.new({ cells = {
    { kind = "markdown", source = "b\na\nc\n" },
  } })
  local cell = notebook.cells[1]
  eq(notebook:sort_cell_lines(false), true)
  eq(cell.source, "a\nb\nc\n")
  eq(notebook:sort_cell_lines(true), true)
  eq(cell.source, "c\nb\na\n")
  eq(notebook:reverse_cell_lines(), true)
  eq(cell.source, "a\nb\nc\n")
  cell.source = "a\nb\na\n"
  eq(notebook:dedupe_cell_lines(), true)
  eq(cell.source, "a\nb\n")
  cell.source = "a\n\n b \n\n c"
  eq(notebook:remove_blank_lines(), true)
  eq(cell.source, "a\n b \n c")
  cell.kind = "code"
  eq(notebook:remove_blank_lines(), true)
  eq(notebook:sort_cell_lines(false), true)
end)

test("sorts cell lines case-insensitively, by length, and numerically", function()
  local Notebook = require("notebook.model")
  local source = "10\n2\nb\nA\na\nccc\n"
  local function fresh()
    local notebook = Notebook.new({ cells = {
      { kind = "markdown", source = source },
    } })
    return notebook, notebook.cells[1]
  end
  local notebook, cell = fresh()
  eq(notebook:sort_cell_lines_by("nocase"), true)
  eq(cell.source, "10\n2\nA\na\nb\nccc\n")
  notebook, cell = fresh()
  eq(notebook:sort_cell_lines_by("length-asc"), true)
  eq(cell.source, "2\nA\na\nb\n10\nccc\n")
  notebook, cell = fresh()
  eq(notebook:sort_cell_lines_by("length-desc"), true)
  eq(cell.source, "ccc\n10\n2\nA\na\nb\n")
  notebook, cell = fresh()
  eq(notebook:sort_cell_lines_by("numeric-asc"), true)
  eq(cell.source, "2\n10\nA\na\nb\nccc\n")
  notebook, cell = fresh()
  eq(notebook:sort_cell_lines_by("numeric-desc"), true)
  eq(cell.source, "10\n2\nA\na\nb\nccc\n")
  eq(notebook:sort_cell_lines_by("bogus"), true)
end)

test("normalizes smart quotes, dashes, ellipsis, NBSP, and zero-width chars", function()
  local Notebook = require("notebook.model")
  local function fresh(source)
    local notebook = Notebook.new({ cells = {
      { kind = "markdown", source = source },
    } })
    return notebook, notebook.cells[1]
  end
  local notebook, cell = fresh(
    "\226\128\156Hello\226\128\157 \226\128\152x\226\128\153")
  eq(notebook:normalize_typography("quotes"), true)
  eq(cell.source, "\"Hello\" 'x'")
  notebook, cell = fresh("a\226\128\147b\226\128\148c")
  eq(notebook:normalize_typography("dashes"), true)
  eq(cell.source, "a-b-c")
  notebook, cell = fresh("wait\226\128\166")
  eq(notebook:normalize_typography("ellipsis"), true)
  eq(cell.source, "wait...")
  notebook, cell = fresh("a\194\160b")
  eq(notebook:normalize_typography("nbsp"), true)
  eq(cell.source, "a b")
  notebook, cell = fresh(
    "a\226\128\139b\226\128\140c\226\128\141d\239\187\191e")
  eq(notebook:normalize_typography("zero-width"), true)
  eq(cell.source, "abcde")
  eq(notebook:normalize_typography("zero-width"), false)
  eq(notebook:normalize_typography("bogus"), false)
end)

test("normalizes line endings, BOM, final newline, and blank runs", function()
  local Notebook = require("notebook.model")
  local notebook = Notebook.new({ cells = {
    { kind = "code", source = "a\r\nb\rc" },
  } })
  local cell = notebook.cells[1]
  eq(notebook:normalize_line_endings(), true)
  eq(cell.source, "a\nb\nc")
  eq(notebook:normalize_line_endings(), false)
  cell.source = "\239\187\191hello"
  cell.cursor = 8
  eq(notebook:strip_utf8_bom(), true)
  eq(cell.source, "hello")
  eq(cell.cursor, 5)
  cell.source = "a"
  eq(notebook:ensure_final_newline(), true)
  eq(cell.source, "a\n")
  eq(notebook:ensure_final_newline(), false)
  eq(notebook:remove_final_newline(), true)
  eq(cell.source, "a")
  cell.source = "a\n\n\n\nb"
  eq(notebook:collapse_blank_lines(), true)
  eq(cell.source, "a\n\nb")
end)

test("transforms the case of an entire cell", function()
  local Notebook = require("notebook.model")
  local source = "hello WORLD.\nsecond line!"
  local function fresh()
    local notebook = Notebook.new({ cells = {
      { kind = "markdown", source = source },
    } })
    return notebook, notebook.cells[1]
  end
  local notebook, cell = fresh()
  eq(notebook:transform_cell_case("upper"), true)
  eq(cell.source, "HELLO WORLD.\nSECOND LINE!")
  notebook, cell = fresh()
  eq(notebook:transform_cell_case("lower"), true)
  eq(cell.source, "hello world.\nsecond line!")
  notebook, cell = fresh()
  eq(notebook:transform_cell_case("title"), true)
  eq(cell.source, "Hello World.\nSecond Line!")
  notebook, cell = fresh()
  eq(notebook:transform_cell_case("sentence"), true)
  eq(cell.source, "Hello world.\nSecond line!")
  notebook, cell = fresh()
  eq(notebook:transform_cell_case("toggle"), true)
  eq(cell.source, "HELLO world.\nSECOND LINE!")
  eq(notebook:transform_cell_case("bogus"), false)
  eq(notebook:transform_cell_case("lower"), true)
  eq(notebook:transform_cell_case("lower"), false)
end)

test("transforms words and cleans whitespace in cells", function()
  local Notebook = require("notebook.model")
  local notebook = Notebook.new({ cells = {
    { kind = "code", source = "hello world" },
  } })
  local cell = notebook.cells[1]
  cell.cursor = 2
  eq(notebook:transform_word("upper"), true)
  eq(cell.source, "HELLO world")
  cell.cursor = 2
  eq(notebook:transform_word("title"), true)
  eq(cell.source, "Hello world")
  cell.cursor = 2
  eq(notebook:transform_word("lower"), true)
  eq(cell.source, "hello world")
  cell.cursor = 1
  eq(notebook:transform_word("bogus"), false)
  cell.source = "a  \nb\t\n"
  eq(notebook:trim_trailing_whitespace(), true)
  eq(cell.source, "a\nb\n")
  eq(notebook:trim_trailing_whitespace(), false)
  cell.source = "a\tb"
  cell.cursor = 4
  eq(notebook:tabs_to_spaces(), true)
  eq(cell.source, "a  b")
  cell.source = "plain"
  eq(notebook:tabs_to_spaces(), false)
end)

current = "vim delimiter objects"
test("finds quoted and bracketed ranges", function()
  local Notebook = require("notebook.model")
  local notebook = Notebook.new({ cells = {
    { kind = "code", source = 'print("hello world")' },
  } })
  notebook:selected().cursor = 10
  local first, last = notebook:delimiter_range('"', '"', false)
  eq(first, 8)
  eq(last, 18)
  notebook:selected().cursor = 14
  local bfirst, blast = notebook:delimiter_range("(", ")", true)
  eq(bfirst, 6)
  eq(blast, 20)
end)

current = "cell ops"
test("inserts above and converts cell kinds", function()
  local Notebook = require("notebook.model")
  local notebook = Notebook.new({ cells = {
    { kind = "code", source = "a" },
    { kind = "code", source = "b" },
  } })
  notebook:select(2)
  notebook:add_cell_above("markdown")
  eq(notebook.active, 2)
  eq(notebook.cells[2].kind, "markdown")
  eq(notebook.cells[3].source, "b")
  eq(notebook:set_cell_kind(2, "code"), true)
  eq(notebook.cells[2].kind, "code")
end)

current = "extension permissions"
test("extension permissions are validated and gate the sandbox", function()
  local Manifest = require("extensions.manifest")
  local ok, err = Manifest.validate({
    id = "x", render = function() end, permissions = { "graphics" },
  })
  assert(ok ~= nil)
  ok, err = Manifest.validate({
    id = "x", render = function() end, permissions = { "network", "root" },
  })
  assert(ok == nil and tostring(err):find("invalid permission"))
  local Sandbox = require("ui.extension_sandbox")
  local env = Sandbox.create({ graphics = {}, timer = {}, input = {} },
    { "graphics" })
  assert(env.lovr.graphics ~= nil)
  assert(env.lovr.timer == nil)
end)

current = "extension permission overrides"
test("stores per-extension permission overrides", function()
  local Extensions = require("extensions")
  Extensions.registry = { demo = { id = "demo", title = "Demo",
    permissions = { "graphics", "timer" } } }
  Extensions.order = { "demo" }
  Extensions.disabled = {}
  Extensions.permission_overrides = {}
  assert(Extensions.set_permission("demo", "timer", false))
  local permissions = Extensions.permissions("demo")
  assert(#permissions == 1 and permissions[1] == "graphics")
  local listed = Extensions.list()[1]
  assert(#listed.permissions == 1)
end)

current = "vim character deletion"
test("deletes the character at or before the cursor", function()
  local notebook = Notebook.new({ cells = {
    { kind = "code", source = "abcdef" },
  } })
  notebook:selected().cursor = 3
  assert(notebook:delete_character(true))
  eq(notebook:selected().source, "abdef")
  assert(notebook:delete_character(false))
  eq(notebook:selected().source, "adef")
  eq(notebook:selected().cursor, 2)
end)

current = "markdown export"
test("exports markdown and code blocks", function()
  local notebook = Notebook.new({ name = "export-test", cells = {
    { kind = "markdown", source = "# Heading" },
    { kind = "code", source = "print(1)", output = "1" },
  } })
  local text = Format.to_markdown(notebook)
  assert(text:find("# Heading", 1, true))
  assert(text:find("```lua", 1, true))
  assert(text:find("> 1", 1, true))
end)

test("exports plain text and code-only files", function()
  local notebook = Notebook.new({ name = "text-test", cells = {
    { kind = "markdown", source = "# Text title\nbody" },
    { kind = "code", source = "print(1)", output = "1" },
  } })
  local code = Format.code_text(notebook)
  eq(code, "print(1)\n")
  local text = Format.to_text(notebook)
  assert(text:find("Text title", 1, true) == 1)
  assert(text:find("--- cell 2 (code) ---", 1, true))
  assert(text:find("Output:\n1", 1, true))
  notebook.cells[2].kind = "markdown"
  eq(Format.code_text(notebook), "")
end)

test("exports a paragraph as plain, quote, comment, and bullets", function()
  eq(Format.paragraph_export("one\ntwo", "plain"), "one\ntwo")
  eq(Format.paragraph_export("one\ntwo", "quote"), "> one\n> two")
  eq(Format.paragraph_export("one\ntwo", "comment"), "-- one\n-- two")
  eq(Format.paragraph_export("one\ntwo", "bullets"), "- one\n- two")
  eq(json.decode(Format.paragraph_export("one\ntwo", "json")), "one\ntwo")
  eq(Format.paragraph_export("one\ntwo", "code"), "`one two`")
  eq(Format.paragraph_export("one\ntwo", "numbered"), "1: one\n2: two")
  eq(Format.paragraph_export("one\ntwo", "html-pre"), "<pre>one\ntwo</pre>")
  eq(Format.paragraph_export("one\ntwo", "fence"), "```\none\ntwo\n```")
  eq(Format.paragraph_export("one", "bogus"), nil)
end)

test("computes paragraph count, words, average, longest, and lines", function()
  local count, words, average, longest, lines, longest_text =
    Format.paragraph_stats("a b\n\nc d e\n\nf\n")
  eq(count, 3)
  eq(words, 6)
  eq(average, 2)
  eq(longest, 3)
  eq(lines, 6)
  eq(longest_text, "c d e")
  count, words, average, longest, lines = Format.paragraph_stats("")
  eq(count, 0)
  eq(words, 0)
  eq(average, 0)
  eq(longest, 0)
  eq(lines, 0)
end)

test("computes word length, letters, digits, upper, and lower counts", function()
  local length, letters, digits, upper, lower = Format.word_metrics("Abc12-_")
  eq(length, 7)
  eq(letters, 3)
  eq(digits, 2)
  eq(upper, 1)
  eq(lower, 2)
  length, letters, digits, upper, lower = Format.word_metrics("")
  eq(length, 0)
  eq(letters, 0)
  eq(digits, 0)
  eq(upper, 0)
  eq(lower, 0)
end)

test("exports a word as plain, JSON, inline code, and quoted text", function()
  eq(Format.word_export("beta", "plain"), "beta")
  eq(json.decode(Format.word_export("be\"ta", "json")), "be\"ta")
  eq(Format.word_export("beta", "code"), "`beta`")
  eq(Format.word_export("beta", "quote"), '"beta"')
  eq(Format.word_export("beta", "bogus"), nil)
end)

test("computes unique, total, most frequent word and count", function()
  local unique, total, most, most_count =
    Format.word_stats("alpha beta alpha gamma beta beta")
  eq(unique, 3)
  eq(total, 6)
  eq(most, "beta")
  eq(most_count, 3)
  unique, total, most, most_count = Format.word_stats("")
  eq(unique, 0)
  eq(total, 0)
  eq(most, nil)
  eq(most_count, 0)
end)

test("computes first, last, count, length, and non-space line metrics", function()
  local first, last, count, chars, nonspace =
    Format.line_metrics("  alpha beta  ")
  eq(first, "alpha")
  eq(last, "beta")
  eq(count, 2)
  eq(chars, 14)
  eq(nonspace, 9)
  first, last, count, chars, nonspace = Format.line_metrics("")
  eq(first, nil)
  eq(last, nil)
  eq(count, 0)
  eq(chars, 0)
  eq(nonspace, 0)
end)

test("exports one line as plain, numbered, quote, and comment", function()
  eq(Format.line_export("text", 4, "plain"), "text")
  eq(Format.line_export("text", 4, "numbered"), "4: text")
  eq(Format.line_export("text", 4, "quote"), "> text")
  eq(Format.line_export("text", 4, "comment"), "-- text")
  eq(Format.line_export("", 1, "plain"), "")
  eq(Format.line_export("text", 1, "bogus"), nil)
end)

test("exports cells as quotes, comments, bullets, fences, and with output", function()
  local notebook = Notebook.new({ name = "cell-export", cells = {
    { kind = "code", source = "a\nb", output = "out" },
    { kind = "markdown", source = "# title" },
  } })
  notebook:select(1)
  eq(Format.cell_export(notebook, "quote", 1), "> a\n> b")
  eq(Format.cell_export(notebook, "comment", 1), "-- a\n-- b")
  eq(Format.cell_export(notebook, "bullets", 1), "- a\n- b")
  eq(Format.cell_export(notebook, "fence", 1), "```lua\na\nb\n```")
  eq(Format.cell_export(notebook, "fence", 2), "```markdown\n# title\n```")
  eq(Format.cell_export(notebook, "with-output", 1), "a\nb\n\n-- output --\nout")
  eq(Format.cell_export(notebook, "numbered", 1), "1: a\n2: b")
  eq(json.decode(Format.cell_export(notebook, "json", 1)), "a\nb")
  eq(Format.cell_export(notebook, "html-pre", 1), "<pre>a\nb</pre>")
  eq(Format.cell_export(notebook, "inline", 1), "`a b`")
  eq(Format.cell_export(notebook, "trimmed", 1), "a\nb")
  eq(Format.cell_export(notebook, "bogus", 1), nil)
end)

test("collects cell outputs for copy and export", function()
  local notebook = Notebook.new({ name = "outputs-test", cells = {
    { kind = "code", source = "a", output = "one" },
    { kind = "markdown", source = "prose" },
    { kind = "code", source = "b", error = "boom" },
    { kind = "code", source = "c", output = "" },
  } })
  local text = Format.outputs_text(notebook)
  assert(text:find("--- cell 1 ---\none", 1, true))
  assert(text:find("--- cell 3 ---\nboom", 1, true))
  assert(not text:find("cell 2", 1, true))
  assert(not text:find("cell 4", 1, true))
  eq(Format.outputs_text(notebook, 1), "--- cell 1 ---\none")
  eq(Format.outputs_text(notebook, 2), "")
end)

current = "html export"
test("exports escaped standalone HTML", function()
  local notebook = Notebook.new({ name = "html-test", cells = {
    { kind = "markdown", source = "# Heading" },
    { kind = "code", source = "print('<tag>')" },
  } })
  local text = Format.to_html(notebook)
  assert(text:find("<!doctype html>", 1, true))
  assert(text:find("&lt;tag&gt;", 1, true))
  assert(text:find(
    '<h1 id="heading">Heading<a class="heading-permalink" href="#heading"',
    1, true))
end)

test("exports footnote references and endnotes", function()
  local notebook = Notebook.new({ name = "footnotes.luanb", cells = {
    { kind = "markdown", source = table.concat({
      "Alpha[^a] and beta[^b].",
      "",
      "[^a]: first *note*",
      "[^b]: second note",
      "",
      "Undefined[^missing] and \\[^escaped].",
    }, "\n") },
  } })
  local html = Format.to_html(notebook)
  assert(html:find(
    '<sup class="footnote-ref" id="fnref-cell-1-1"><a href="#fn-cell-1-1">1</a></sup>',
    1, true))
  assert(html:find(
    '<sup class="footnote-ref" id="fnref-cell-1-2"><a href="#fn-cell-1-2">2</a></sup>',
    1, true))
  assert(html:find('<section class="footnotes" role="doc-endnotes">', 1, true))
  assert(html:find('<li id="fn-cell-1-1">first <em>note</em> ', 1, true))
  assert(html:find('<li id="fn-cell-1-2">second note ', 1, true))
  assert(html:find('class="footnote-back" href="#fnref-cell-1-1"', 1, true))
  assert(html:find("[^missing]", 1, true))
  assert(html:find("[^escaped]", 1, true))
  assert(not html:find("<p>[^a]: first", 1, true))
end)

current = "html navigation"
test("builds deterministic heading anchors and table of contents", function()
  local notebook = Notebook.new({ name = "nav.luanb", cells = {
    { kind = "markdown", source = table.concat({
      "# Intro",
      "",
      "```lua",
      "# not a heading",
      "```",
      "",
      "# Intro",
      "",
      "## **Bold** `plot` section",
    }, "\n") },
    { kind = "code", source = "return { scene = 'cube' }" },
  } })
  notebook.cells[2].scene = "cube"
  local headings = Format.headings(notebook.cells)
  eq(#headings, 3)
  eq(headings[1].id, "intro")
  eq(headings[1].level, 1)
  eq(headings[2].id, "intro-2")
  eq(headings[3].text, "Bold plot section")
  eq(headings[3].id, "bold-plot-section")
  eq(headings[3].cell, 1)
  local html = Format.to_html(notebook)
  assert(html:find('<nav class="toc"', 1, true))
  assert(html:find('href="#intro-2"', 1, true))
  assert(html:find('id="bold-plot-section"', 1, true))
  assert(html:find(
    'class="heading-permalink" href="#bold-plot-section"', 1, true))
  assert(html:find(
    'aria-label="Permalink to Bold plot section"', 1, true))
  assert(html:find('id="cell-1"', 1, true))
  assert(html:find('name="viewport"', 1, true))
  assert(html:find('name="generator"', 1, true))
  assert(html:find("Figure 1: Cell 2", 1, true))
  assert(html:find('id="not-a-heading"', 1, true) == nil)
  eq(Format.to_html(notebook), html)
end)

current = "html search"
test("renders search controls and a searchable cell index", function()
  local notebook = Notebook.new({ name = "search.luanb", cells = {
    { kind = "markdown", source =
      "# Intro\n\nQuick   brown fox. See [docs](https://example.com/secret)." },
    { kind = "code", source = "print('needle')", output = "haystack value" },
  } })
  local prose = Format.search_text(notebook.cells[1])
  assert(prose:find("Quick brown fox", 1, true))
  assert(prose:find("docs", 1, true))
  assert(prose:find("secret", 1, true) == nil)
  local code = Format.search_text(notebook.cells[2])
  assert(code:find("needle", 1, true))
  assert(code:find("haystack", 1, true))
  eq(Format.search_text(nil), "")
  local html = Format.to_html(notebook)
  assert(html:find('<html lang="en" class="no-js">', 1, true))
  assert(html:find('id="search-input"', 1, true))
  assert(html:find('<option value="figures">Figure cells</option>', 1, true))
  assert(html:find('data-search="', 1, true))
  assert(html:find('data-cell="1"', 1, true))
  assert(html:find("URLSearchParams", 1, true))
  eq(Format.to_html(notebook), html)
end)

test("escapes search attributes and flags figure cells", function()
  local notebook = Notebook.new({ name = "search-escape.luanb", cells = {
    { kind = "code", source = 'print("a & b <tag>")' },
  } })
  notebook.cells[1].scene = "cube"
  notebook.cells[1].widgets = {
    { kind = "slider", label = 'volume "up"' },
  }
  local html = Format.to_html(notebook)
  assert(html:find(
    'data-search="print(&quot;a &amp; b &lt;tag&gt;&quot;)', 1, true))
  assert(html:find('data-has-scene="true"', 1, true))
  assert(html:find("extension scene · cube", 1, true))
end)

current = "html task lists"
test("renders Markdown checklists as disabled task items", function()
  local notebook = Notebook.new({ name = "tasks.luanb", cells = {
    { kind = "markdown", source = table.concat({
      "## Checklist",
      "",
      "- [x] shipped **export**",
      "- [ ] write `docs`",
      "- plain item",
    }, "\n") },
  } })
  local html = Format.to_html(notebook)
  assert(html:find('<ul class="task-list">', 1, true))
  assert(html:find('<li class="task-list-item done"><input type="checkbox" disabled checked> shipped <strong>export</strong></li>', 1, true))
  assert(html:find('<li class="task-list-item"><input type="checkbox" disabled> write <code>docs</code></li>', 1, true))
  assert(html:find('<li>plain item</li>', 1, true))
  eq(select(2, html:gsub('class="task%-list%-item', "")), 2)
end)

current = "html markdown rules"
test("renders horizontal rules and strikethrough", function()
  local notebook = Notebook.new({ name = "rules.luanb", cells = {
    { kind = "markdown", source = table.concat({
      "Before",
      "",
      "---",
      "",
      "Retired ~~old~~ text.",
    }, "\n") },
  } })
  local html = Format.to_html(notebook)
  assert(html:find("<p>Before</p>", 1, true))
  assert(html:find("<hr>", 1, true))
  assert(html:find("<p>Retired <del>old</del> text.</p>", 1, true))
  assert(html:find("<p>----------</p>", 1, true) == nil)
end)

test("renders nested Markdown blockquotes", function()
  local notebook = Notebook.new({ name = "quotes.luanb", cells = {
    { kind = "markdown", source = table.concat({
      "> outer",
      "> > inner",
      "> outer again",
      "> > > deepest",
    }, "\n") },
  } })
  local html = Format.to_html(notebook)
  assert(html:find(
    "<blockquote><p>outer</p><blockquote><p>inner</p></blockquote>" ..
    "<p>outer again</p><blockquote><blockquote>" ..
    "<p>deepest</p></blockquote></blockquote></blockquote>", 1, true))
end)

test("renders GitHub-style callout blockquotes", function()
  local notebook = Notebook.new({ name = "callouts.luanb", cells = {
    { kind = "markdown", source = table.concat({
      "> [!WARNING]",
      "> Careful with **this**.",
      ">",
      "> Second paragraph.",
      "",
      "> [!UNKNOWN]",
      "> Not a callout.",
    }, "\n") },
  } })
  local html = Format.to_html(notebook)
  assert(html:find(
    '<div class="callout callout-warning"><p class="callout-title">' ..
    'Warning</p><p>Careful with <strong>this</strong>.</p>' ..
    '<p>Second paragraph.</p></div>', 1, true))
  assert(html:find('<div class="callout callout-unknown">', 1, true) == nil)
  assert(html:find("<p>[!UNKNOWN]</p>", 1, true))
end)

test("renders Markdown definition lists", function()
  local notebook = Notebook.new({ name = "definitions.luanb", cells = {
    { kind = "markdown", source = table.concat({
      "Alpha",
      ": first **term**",
      "Beta",
      ": second term",
      "",
      "Normal paragraph.",
    }, "\n") },
  } })
  local html = Format.to_html(notebook)
  assert(html:find(
    "<dl><dt>Alpha</dt><dd>first <strong>term</strong></dd>" ..
    "<dt>Beta</dt><dd>second term</dd></dl>", 1, true))
  assert(html:find("<p>Normal paragraph.</p>", 1, true))
end)

current = "html ordered lists"
test("preserves an ordered list's start number and parenthesis markers", function()
  local notebook = Notebook.new({ name = "ordered.luanb", cells = {
    { kind = "markdown", source = table.concat({
      "Steps:",
      "",
      "3) third",
      "4) fourth",
      "",
      "1. one",
      "2. two",
    }, "\n") },
  } })
  local html = Format.to_html(notebook)
  assert(html:find('<ol start="3"><li>third</li><li>fourth</li></ol>', 1,
    true))
  assert(html:find("<ol><li>one</li><li>two</li></ol>", 1, true))
end)

current = "html markdown tables"
test("renders pipe tables with alignment and inline formatting", function()
  local notebook = Notebook.new({ name = "tables.luanb", cells = {
    { kind = "markdown", source = table.concat({
      "| Item | Value |",
      "| :--- | ---: |",
      "| alpha | **1** |",
      "| beta | `2` |",
      "",
      "After",
    }, "\n") },
  } })
  local html = Format.to_html(notebook)
  assert(html:find('<table class="markdown-table"><thead><tr><th>Item</th>' ..
    '<th class="align-right">Value</th></tr></thead><tbody>', 1, true))
  assert(html:find('<tr><td>alpha</td><td class="align-right">' ..
    '<strong>1</strong></td></tr>', 1, true))
  assert(html:find('<tr><td>beta</td><td class="align-right">' ..
    '<code>2</code></td></tr>', 1, true))
  assert(html:find("</tbody></table>\n<p>After</p>", 1, true))
  local fenced = Notebook.new({ name = "fenced.luanb", cells = {
    { kind = "markdown", source = table.concat({
      "```lua",
      "| a | b |",
      "| --- | --- |",
      "```",
    }, "\n") },
  } })
  assert(Format.to_html(fenced):find('<table class="markdown-table">', 1,
    true) == nil)
end)

current = "html nested lists"
test("renders nested unordered, ordered, and task lists", function()
  local notebook = Notebook.new({ name = "nested.luanb", cells = {
    { kind = "markdown", source = table.concat({
      "- one",
      "  - two",
      "    3. three",
      "- four",
      "",
      "- [x] parent",
      "  - [ ] child",
    }, "\n") },
  } })
  local html = Format.to_html(notebook)
  assert(html:find('<ul><li>one<ul><li>two<ol start="3">' ..
    '<li>three</li></ol></li></ul></li><li>four</li></ul>', 1, true))
  assert(html:find('<ul class="task-list"><li class="task-list-item done">' ..
    '<input type="checkbox" disabled checked> parent<ul class="task-list">' ..
    '<li class="task-list-item"><input type="checkbox" disabled> child' ..
    '</li></ul></li></ul>', 1, true))
end)

current = "html emphasis and quotes"
test("renders inline emphasis and groups quote lines", function()
  local notebook = Notebook.new({ name = "emphasis.luanb", cells = {
    { kind = "markdown", source = table.concat({
      "*italic* _under_ __bold__ **strong** and `*literal*`",
      "",
      "> q1",
      "> q2",
    }, "\n") },
  } })
  local html = Format.to_html(notebook)
  assert(html:find('<p><em>italic</em> <em>under</em> ' ..
    '<strong>bold</strong> <strong>strong</strong> and ' ..
    '<code>*literal*</code></p>', 1, true))
  assert(html:find('<blockquote><p>q1</p><p>q2</p></blockquote>', 1, true))
  local identifiers = Notebook.new({ name = "ids.luanb", cells = {
    { kind = "markdown", source = "snake_case_name stays literal" },
  } })
  assert(Format.to_html(identifiers):find("snake_case_name stays literal",
    1, true))
end)

current = "html inline extensions"
test("renders highlights, autolinks, and backslash escapes", function()
  local notebook = Notebook.new({ name = "inline.luanb", cells = {
    { kind = "markdown", source = table.concat({
      "==marked== and https://example.com/docs.",
      "",
      "\\*literal\\* and \\[brackets\\] and \\\\",
      "",
      "`https://example.com` and [https://example.com](https://example.com)",
    }, "\n") },
  } })
  local html = Format.to_html(notebook)
  assert(html:find('<mark>marked</mark>', 1, true))
  assert(html:find('<a href="https://example.com/docs" ' ..
    'rel="noopener noreferrer">https://example.com/docs</a>.', 1, true))
  assert(html:find('<p>*literal* and [brackets] and \\</p>', 1, true))
  assert(html:find('<code>https://example.com</code>', 1, true))
  local body = html:match('<main id="content">(.-)</main>')
  local _, anchors = body:gsub('<a href="https://', "")
  eq(anchors, 2)
  assert(html:find('<a href="https://example.com" ' ..
    'rel="noopener noreferrer">https://example.com</a>', 1, true))
end)

current = "html code blocks"
test("renders labeled, numbered code blocks with copy controls", function()
  local notebook = Notebook.new({ name = "code.luanb", cells = {
    { kind = "markdown", source = table.concat({
      "```lua",
      "print('<tag>')",
      "return 1",
      "```",
    }, "\n") },
    { kind = "code", source = "local a = 1\nreturn a" },
  } })
  local html = Format.to_html(notebook)
  assert(html:find('<div class="code-block">', 1, true))
  assert(html:find('<span class="code-lang">lua</span>', 1, true))
  assert(html:find('class="copy-code"', 1, true))
  assert(html:find(
    '<span class="code-line" data-line="1">print(&#39;&lt;tag&gt;&#39;)</span>',
    1, true))
  assert(html:find("&lt;tag&gt;", 1, true))
  assert(html:find("&amp;lt;tag&amp;gt;", 1, true) == nil)
  assert(html:find(
    '<span class="code-line" data-line="1">local a = 1</span>' ..
    '<span class="code-line" data-line="2">return a</span>', 1, true))
  assert(html:find("textFor", 1, true))
  eq(select(2, html:gsub('class="code%-block"', "")), 2)
end)

current = "html figures"
test("renders scene and widget placeholders", function()
  local notebook = Notebook.new({ name = "fig.luanb", cells = {
    { kind = "code", source = "return { scene = plot }" },
    { kind = "code", source = "widgets.slider({ label = 'gain' })" },
  } })
  notebook.cells[1].scene = {
    type = "luaplotlib", title = "sin <x>", xlim = { 0, 2 },
    ylim = { -1, 1 }, grid = true,
    series = {
      { kind = "line", x = { 0, 1, 2 }, y = { 0, 1, 0 },
        style = { color = "#1f77b4" } },
      { kind = "scatter", x = { 1, 2 }, y = { 0.5, 0.5 } },
    },
  }
  notebook.cells[2].widgets = {
    { kind = "slider", label = "gain" },
    { kind = "button", label = "Ping" },
  }
  local summary = Format.scene_summary(notebook.cells[1].scene)
  eq(summary.kind, "luaplotlib")
  eq(summary.count, 2)
  eq(summary.points, 5)
  local svg = Format.scene_svg(notebook.cells[1].scene)
  assert(svg:find("<polyline", 1, true))
  assert(svg:find("<circle", 1, true))
  local html = Format.to_html(notebook)
  assert(html:find('class="scene"', 1, true))
  assert(html:find("<figcaption>", 1, true))
  assert(html:find("sin &lt;x&gt;", 1, true))
  assert(html:find("Scene data", 1, true))
  assert(html:find("Interactive widgets", 1, true))
  assert(html:find("slider — gain", 1, true))
  assert(html:find('id="figure-1"', 1, true))
  eq(Format.scene_summary({ type = "luaplotlib", series = {
    { kind = "bar", x = { 1, 2 }, y = { 3, 4 } },
  } }).points, 2)
  eq(Format.scene_summary("cube").kind, "extension")
  assert(Format.scene_svg("cube"):find("<polygon", 1, true))
  eq(Format.scene_svg(nil), nil)
end)

current = "html polar"
test("summarizes and previews polar scenes", function()
  local notebook = Notebook.new({ name = "polar.luanb", cells = {
    { kind = "code", source = "return { scene = polar_plot }" },
  } })
  notebook.cells[1].scene = {
    type = "luaplotlib", orientation = "polar", title = "rose <r>",
    theta_zero = math.pi / 2, theta_direction = "clockwise",
    polar = {
      theta_zero = math.pi / 2,
      theta_direction = "clockwise",
      rmax = 2,
      theta_ticks = {
        { value = 0, degrees = 0, label = "E" },
        { value = math.pi / 2, degrees = 90, label = "<N>" },
      },
      r_ticks = { { value = 1, label = "1" }, { value = 2, label = "2" } },
      series = {
        { kind = "line", theta = { 0, math.pi / 2, math.pi },
          r = { 1, 2, 1 },
          style = { color = "#1f77b4", label = "spiral" } },
        { kind = "scatter", theta = { 0 }, r = { 1 },
          style = { color = "#ff7f0e", radius = 4 } },
        { kind = "bar", theta = { math.pi }, r = { 1.5 },
          widths = { 0.4 }, colors = { "#2ca02c" } },
      },
    },
  }
  local summary = Format.scene_summary(notebook.cells[1].scene)
  eq(summary.kind, "luaplotlib")
  eq(summary.orientation, "polar")
  eq(summary.count, 3)
  eq(summary.points, 5)
  local svg = Format.scene_svg(notebook.cells[1].scene)
  assert(svg:find('class="scene-polar"', 1, true))
  assert(svg:find('data-theta-direction="clockwise"', 1, true))
  assert(svg:find("scene-polar-spoke", 1, true))
  assert(svg:find("scene-polar-ring", 1, true))
  assert(svg:find("<polyline", 1, true))
  assert(svg:find("scene-polar-point", 1, true))
  assert(svg:find("scene-polar-bar", 1, true))
  assert(svg:find("&lt;N&gt;", 1, true))
  local html = Format.to_html(notebook)
  assert(html:find('data-orientation="polar"', 1, true))
  assert(html:find("polar · line, scatter, bar · 3 series · 5 points",
    1, true))
  assert(html:find("rose &lt;r&gt;", 1, true))
  local indexed = Format.search_text(notebook.cells[1])
  assert(indexed:find("polar", 1, true))
  assert(indexed:find("spiral", 1, true))
  eq(Format.to_html(notebook), html)
end)

test("polar preview handles empty and non-finite data", function()
  local empty = { type = "luaplotlib", orientation = "polar", polar = {} }
  local summary = Format.scene_summary(empty)
  eq(summary.orientation, "polar")
  eq(summary.count, 0)
  eq(summary.points, 0)
  local svg = Format.scene_svg(empty)
  assert(svg:find("scene-polar-frame", 1, true))
  assert(svg:find("scene-polar-spoke", 1, true))
  local bad = {
    type = "luaplotlib", orientation = "polar",
    polar = {
      rmax = 0,
      series = {
        { kind = "line", theta = { 0, 1 / 0, 2 }, r = { 1, 2, 0 / 0 } },
      },
    },
  }
  local bad_svg = Format.scene_svg(bad)
  assert(bad_svg:find('data-rmax="', 1, true))
  assert(bad_svg:find("nan", 1, true) == nil)
  assert(bad_svg:find("inf", 1, true) == nil)
end)

current = "html escaping"
test("escapes scene metadata and limits scene JSON", function()
  local notebook = Notebook.new({ name = "escape.luanb", cells = {
    { kind = "code", source = "return scene" },
    { kind = "markdown", source =
      "[ok](https://example.com/a?b=1&c=2) " ..
      "[bad](javascript:alert(1)) [mail](mailto:a@example.com)" },
  } })
  notebook.cells[1].scene = {
    type = "luaplotlib", title = '<script>alert("x")</script>', series = {},
  }
  local html = Format.to_html(notebook)
  assert(html:find("<script>alert", 1, true) == nil)
  assert(html:find("&lt;script&gt;alert", 1, true))
  assert(html:find('href="https://example.com/a?b=1&amp;c=2"', 1, true))
  assert(html:find("javascript:", 1, true) == nil)
  assert(html:find("mailto:a@example.com", 1, true))
  local text, truncated = Format.scene_json({ text = string.rep("a", 5000) },
    40)
  eq(truncated, true)
  assert(#text >= 40)
  local small, cut = Format.scene_json({ ok = true })
  eq(cut, false)
  assert(small:find('"ok":true', 1, true))
  eq(Format.scene_json({ bad = function() end }), nil)
end)

current = "duplicate cell"
test("duplicates a cell with a fresh id", function()
  local notebook = Notebook.new({ cells = {
    { kind = "code", source = "print(1)" },
  } })
  local original = notebook:selected().id
  local copy = notebook:duplicate(1)
  assert(copy.id and copy.id ~= original)
  eq(#notebook.cells, 2)
  eq(notebook.active, 2)
  notebook:undo()
  eq(#notebook.cells, 1)
  eq(notebook.active, 1)
end)

current = "tag index"
test("collects markdown tags in order", function()
  local counts, order = Format.tags({
    { kind = "markdown", source = "# Heading\nTags: #lua #notebook #lua" },
    { kind = "code", source = "# not a tag" },
  })
  assert(counts.lua == 2 and counts.notebook == 1)
  assert(order[1] == "lua" and order[2] == "notebook")
end)

test("ignores tags in code, URLs, colors, and strikethrough", function()
  local counts = Format.tags({
    { kind = "markdown", source = table.concat({
      "# Heading #lua",
      "`#inline` and ``#double``",
      "```sh",
      "# fenced #hidden",
      "```",
      "See https://example.com/page#fragment",
      "Color #fff and #1a2b3c; #cafe is a color.",
      "(#paren) [#bracket] #ok.",
      "~~#strike~~",
    }, "\n") },
  })
  eq(counts.lua, 1)
  eq(counts.paren, 1)
  eq(counts.bracket, 1)
  eq(counts.ok, 1)
  eq(counts.inline, nil)
  eq(counts.double, nil)
  eq(counts.hidden, nil)
  eq(counts.fragment, nil)
  eq(counts.fff, nil)
  eq(counts.cafe, nil)
  eq(counts.strike, nil)
end)

test("aggregates tag index across open notebooks", function()
  local a = Notebook.new({ name = "a.luanb", cells = {
    { kind = "markdown", source = "#lua #tags #lua" },
    { kind = "code", source = "#lua" },
  } })
  local b = Notebook.new({ name = "b.luanb", cells = {
    { kind = "markdown", source = "#tags #plots" },
  } })
  local entries = Format.tag_index({ a, b })
  eq(#entries, 3)
  eq(entries[1].tag, "lua")
  eq(entries[1].count, 2)
  eq(#entries[1].notebooks, 1)
  eq(entries[2].tag, "tags")
  eq(entries[2].count, 2)
  eq(#entries[2].notebooks, 2)
  eq(entries[2].notebooks[2].title, "b")
  eq(entries[3].tag, "plots")
end)

current = "notebook statistics"
test("counts cells, source lines, prose, structure, and output", function()
  local notebook = Notebook.new({ name = "stats.luanb", cells = {
    { kind = "markdown", source = "# Intro\n\nTwo words.\n\n[[Other]] #tag" },
    { kind = "code", source = "print(1)\nprint(2)", output = "1\n2" },
    { kind = "code", source = "error('boom')", error = "boom" },
  } })
  local stats = Format.html_stats(notebook)
  eq(stats.cells, 3)
  eq(stats.code, 2)
  eq(stats.markdown, 1)
  eq(stats.lines, 8)
  eq(stats.code_lines, 3)
  eq(stats.markdown_lines, 5)
  eq(stats.headings, 1)
  eq(stats.links, 1)
  eq(stats.tags, 1)
  eq(stats.outputs, 1)
  eq(stats.errors, 1)
  eq(stats.words, 6)
  local html = Format.to_html(notebook)
  assert(html:find("— 3 cells, 2 code, 1 markdown", 1, true))
end)

current = "output expansion"
test("previews six long-output lines and persists expansion", function()
  local lines = {}
  for index = 1, 12 do lines[index] = "line " .. index end
  local notebook = Notebook.new({ cells = {
    { kind = "code", source = "print()", output = table.concat(lines, "\n") },
  } })
  local shown, total = Notebook.output_lines_shown(notebook.cells[1])
  eq(shown, 6)
  eq(total, 12)
  eq(notebook:toggle_output(1), true)
  shown, total = Notebook.output_lines_shown(notebook.cells[1])
  eq(shown, 12)
  eq(total, 12)
  local decoded = Format.decode(Format.encode(notebook))
  eq(decoded.cells[1].output_expanded, true)
  eq(Notebook.output_lines_shown(decoded.cells[1]), 12)
  eq(notebook:toggle_output(1), false)
  eq(select(1, Notebook.output_lines_shown(notebook.cells[1])), 6)
end)
test("expands and collapses every long output as one edit", function()
  local long = table.concat({ "1", "2", "3", "4", "5", "6", "7" }, "\n")
  local notebook = Notebook.new({ cells = {
    { kind = "code", source = "print()", output = long },
    { kind = "code", source = "print()", output = "short" },
    { kind = "code", source = "print()", output = long },
  } })
  eq(notebook:set_outputs_expanded(true), true)
  eq(notebook.cells[1].output_expanded, true)
  eq(notebook.cells[2].output_expanded == true, false)
  eq(notebook.cells[3].output_expanded, true)
  eq(notebook:set_outputs_expanded(true), false)
  eq(notebook:set_outputs_expanded(false), true)
  eq(notebook.cells[1].output_expanded, false)
  eq(notebook.cells[3].output_expanded, false)
end)
test("leaves short output unchanged and ignores missing cells", function()
  local notebook = Notebook.new({ cells = {
    { kind = "code", source = "print()", output = "one\ntwo" },
  } })
  eq(select(1, Notebook.output_lines_shown(notebook.cells[1])), 2)
  eq(Notebook.output_lines_shown(nil), 0)
  eq(notebook:toggle_output(99), false)
end)

current = "execution timing"
test("formats timing without changing the cell baseline", function()
  eq(Format.duration(0.0004), "<1 ms")
  eq(Format.duration(0.0123), "12 ms")
  eq(Format.duration(0.999), "999 ms")
  eq(Format.duration(2.5), "2.50 s")
  eq(Format.duration(90), "1.5 min")
  eq(Format.duration(nil), nil)
end)

test("sums recorded timings for the run-all status", function()
  local total, count = Format.total_elapsed({
    { elapsed = 0.1 }, { elapsed = 0.2 }, {}, { elapsed = -1 },
  })
  assert(math.abs(total - 0.3) < 1e-9, total)
  eq(count, 3)
  local none, zero = Format.total_elapsed({ {}, { elapsed = "1" } })
  eq(none, nil)
  eq(zero, 0)
end)

current = "autosave"
test("autosave paths are safe and deterministic", function()
  local notebook = Notebook.new({ name = "my notebook.luanb", cells = {} })
  eq(Format.autosave_path(notebook), "autosaves/my_notebook.luanb")
end)

current = "session"
test("session files round-trip paths and active tab", function()
  local text = Format.encode_session({ "a.luanb", "b.luanb" }, "b.luanb")
  local paths, active = Format.decode_session(text)
  eq(#paths, 2); eq(paths[1], "a.luanb"); eq(active, "b.luanb")
  local bad = Format.decode_session("not json")
  eq(bad, nil)
end)

current = "filetree"
test("filters notebook files and keeps ancestor directories", function()
  local entries = {
    { path = "notebooks/work", name = "work", kind = "directory", depth = 0 },
    { path = "notebooks/work/alpha.luanb", name = "alpha.luanb",
      kind = "file", depth = 1 },
    { path = "notebooks/work/beta.luanb", name = "beta.luanb",
      kind = "file", depth = 1 },
    { path = "notebooks/play", name = "play", kind = "directory", depth = 0 },
    { path = "notebooks/play/gamma.luanb", name = "gamma.luanb",
      kind = "file", depth = 1 },
  }
  local filtered = Format.filter_entries(entries, "ALPHA")
  eq(#filtered, 2)
  eq(filtered[1].path, "notebooks/work")
  eq(filtered[2].path, "notebooks/work/alpha.luanb")
  eq(#Format.filter_entries(entries, "missing"), 0)
  eq(#Format.filter_entries(entries, "  "), #entries)
end)
test("recursively searches collapsed folders for the filter", function()
  local saved_lovr = rawget(_G, "lovr")
  local tree = {
    notebooks = { "play", "work" },
    ["notebooks/work"] = { "alpha.luanb", "beta.luanb" },
    ["notebooks/play"] = { "gamma.luanb" },
  }
  _G.lovr = { filesystem = {
    getDirectoryItems = function(path) return tree[path] or {} end,
    isDirectory = function(path) return tree[path] ~= nil end,
  } }
  local entries = Format.list_tree({}, "notebooks", 0, true)
  _G.lovr = saved_lovr
  eq(#entries, 5)
  local filtered = Format.filter_entries(entries, "alpha")
  eq(#filtered, 2)
  eq(filtered[1].name, "work")
  eq(filtered[2].name, "alpha.luanb")
end)
test("sorts filetree entries by name and modification time", function()
  local saved_lovr = rawget(_G, "lovr")
  local tree = { notebooks = { "beta.luanb", "work", "alpha.luanb" } }
  local times = {
    ["notebooks/alpha.luanb"] = 200,
    ["notebooks/beta.luanb"] = 100,
    ["notebooks/work"] = 50,
  }
  _G.lovr = { filesystem = {
    getDirectoryItems = function(path) return tree[path] or {} end,
    isDirectory = function(path) return path == "notebooks/work" end,
    getLastModified = function(path) return times[path] end,
  } }
  local function file_names(mode)
    local names = {}
    for _, item in ipairs(Format.list_tree({}, "notebooks", 0, false, mode)) do
      if item.kind == "file" then names[#names + 1] = item.name end
    end
    return table.concat(names, ",")
  end
  eq(file_names("name"), "alpha.luanb,beta.luanb")
  eq(file_names("name-desc"), "beta.luanb,alpha.luanb")
  eq(file_names("recent"), "alpha.luanb,beta.luanb")
  _G.lovr = saved_lovr
end)

test("creates and renames folders under a parent", function()
  local saved_lovr = rawget(_G, "lovr")
  local created
  _G.lovr = { filesystem = {
    createDirectory = function(path) created = path; return true end,
    getSaveDirectory = function() return "/save" end,
    isDirectory = function() return false end,
  } }
  local path = Format.create_folder(" sub ", "notebooks/work")
  eq(path, "notebooks/work/sub")
  eq(created, path)
  eq(Format.create_folder("../bad", "notebooks/work"), nil)
  local saved_rename = os.rename
  local from, to
  os.rename = function(source, target) from, to = source, target; return true end
  local renamed = Format.rename_folder("notebooks/work/sub", "renamed")
  os.rename = saved_rename
  eq(renamed, "notebooks/work/renamed")
  eq(from, "/save/notebooks/work/sub")
  eq(to, "/save/notebooks/work/renamed")
  _G.lovr = saved_lovr
end)

test("moves, duplicates, and names notebooks in folders", function()
  local saved_lovr = rawget(_G, "lovr")
  local files = { ["notebooks/work/note.luanb"] = "{}" }
  _G.lovr = { filesystem = {
    read = function(path) return files[path] end,
    write = function(path, text) files[path] = text; return true end,
    createDirectory = function() return true end,
    getSaveDirectory = function() return "/save" end,
  } }
  local path, name = Format.unique_notebook_path("notebooks/work", "note")
  eq(path, "notebooks/work/note-2.luanb")
  eq(name, "note-2.luanb")
  local saved_rename = os.rename
  local from, to
  os.rename = function(source, target) from, to = source, target; return true end
  local moved = Format.move_path("notebooks/work/note.luanb", "notebooks/other")
  os.rename = saved_rename
  eq(moved, "notebooks/other/note.luanb")
  eq(from, "/save/notebooks/work/note.luanb")
  eq(to, "/save/notebooks/other/note.luanb")
  local copy = Format.duplicate_path("notebooks/work/note.luanb")
  eq(copy, "notebooks/work/note-copy.luanb")
  eq(files[copy], "{}")
  _G.lovr = saved_lovr
end)

test("saves a notebook inside a folder", function()
  local saved_lovr = rawget(_G, "lovr")
  local written
  _G.lovr = { filesystem = {
    createDirectory = function() return true end,
    write = function(path, content) written = path; return true end,
    getSaveDirectory = function() return "/save" end,
  } }
  local notebook = Notebook.new({ name = "nested.luanb" })
  local path = Format.save_in(notebook, "notebooks/work")
  eq(path, "notebooks/work/nested.luanb")
  eq(written, path)
  eq(notebook._path, path)
  _G.lovr = saved_lovr
end)

current = "replace"
test("replace_all replaces literal text across cells", function()
  local notebook = Notebook.new({ cells = {
    { kind = "code", source = "foo = 1\nprint(foo)" },
    { kind = "markdown", source = "foo bar" },
  } })
  local count, changed = notebook:replace_all("foo", "baz")
  eq(count, 3); eq(changed, true)
  assert(notebook.cells[1].source:find("baz", 1, true))
  assert(notebook.cells[2].source:find("baz", 1, true))
  eq(select(1, notebook:replace_all("missing", "x")), 0)
  eq(select(1, notebook:replace_all("", "x")), 0)
end)

current = "search"
test("finds literal text case-insensitively and on word boundaries", function()
  local Search = require("notebook.search")
  local text = "Foo foo food foo_bar"
  eq(#Search.matches(text, "foo"), 4)
  eq(#Search.matches(text, "foo", { case_sensitive = true }), 3)
  eq(#Search.matches(text, "foo", { whole_word = true }), 2)
  eq(#Search.matches(text, "foo", { case_sensitive = true,
    whole_word = true }), 1)
  eq(#Search.matches(text, ""), 0)
  eq(Search.count_text(text, "FOO"), 4)
end)
test("collects source and output rows while counting every occurrence", function()
  local Search = require("notebook.search")
  local cells = {
    { source = "foo = 1\nprint(foo)", output = "foo output\nno match" },
    { source = "FOO", output = "" },
  }
  local rows, total = Search.collect(cells, "foo", { limit = 2 })
  eq(total, 4)
  eq(#rows, 2)
  eq(rows[1].cell, 1)
  eq(rows[1].count, 1)
  eq(rows[1].cursor, 1)
  local output_rows = Search.collect(cells, "output", { limit = 10 })
  assert(output_rows[1].line:find("out: ", 1, true) == 1)
end)
test("filters search rows by cell kind", function()
  local Search = require("notebook.search")
  local cells = {
    { kind = "code", source = "needle code", output = "" },
    { kind = "markdown", source = "needle prose", output = "" },
    { kind = "code", source = "other", output = "needle output" },
  }
  local code, code_total = Search.collect(cells, "needle", { kind = "code" })
  eq(code_total, 2)
  eq(#code, 2)
  eq(code[1].cell, 1)
  eq(code[2].cell, 3)
  local prose = Search.collect(cells, "needle", { kind = "markdown" })
  eq(#prose, 1)
  eq(prose[1].cell, 2)
  eq(#Search.collect(cells, "needle", { kind = "none" }), 0)
end)
test("scopes collection and replacement to one cell", function()
  local Search = require("notebook.search")
  local cells = {
    { source = "needle one", output = "needle out" },
    { source = "needle two", output = "" },
  }
  local rows, total = Search.collect(cells, "needle", { cell = 2 })
  eq(total, 1)
  eq(#rows, 1)
  eq(rows[1].cell, 2)
  eq(rows[1].line, "needle two")
  local count, changed = Search.replace_cells(cells, "needle", "thread",
    { cell = 2 })
  eq(count, 1)
  eq(changed, true)
  eq(cells[1].source, "needle one")
  eq(cells[2].source, "thread two")
  local none = Search.collect(cells, "needle", { cell = 99 })
  eq(#none, 0)
end)
test("collects matches across every open notebook", function()
  local Search = require("notebook.search")
  local notebooks = {
    Notebook.new({ name = "one.luanb", cells = {
      { kind = "markdown", source = "# One\nneedle here" },
      { kind = "code", source = "print('needle')", output = "needle out" },
    } }),
    Notebook.new({ name = "two.luanb", cells = {
      { kind = "code", source = "local Needle = 2\nreturn Needle" },
    } }),
  }
  local rows, total = Search.collect_notebooks(notebooks, "needle")
  eq(total, 5)
  eq(#rows, 5)
  eq(rows[1].notebook, 1)
  eq(rows[1].title, "One")
  eq(rows[1].cell, 1)
  eq(rows[1].cursor, 7)
  eq(rows[4].notebook, 2)
  eq(rows[4].cell, 1)
  local _, exact = Search.collect_notebooks(notebooks, "Needle",
    { case_sensitive = true })
  eq(exact, 2)
  local _, bounded = Search.collect_notebooks(notebooks, "needle",
    { whole_word = true })
  eq(bounded, 5)
  local limited, all = Search.collect_notebooks(notebooks, "needle",
    { limit = 2 })
  eq(all, 5)
  eq(#limited, 2)
  local none = Search.collect_notebooks(notebooks, "")
  eq(#none, 0)
end)
test("replaces with case and whole-word options and clamps cursors", function()
  local Search = require("notebook.search")
  local replaced, count = Search.replace_text("Foo foo food foo_bar", "foo",
    "x", { whole_word = true })
  eq(count, 2)
  eq(replaced, "x x food foo_bar")
  local exact, exact_count = Search.replace_text("Foo foo", "foo", "x",
    { case_sensitive = true })
  eq(exact_count, 1)
  eq(exact, "Foo x")
  local cells = { { source = "foo foo", cursor = 7 } }
  local total, changed = Search.replace_cells(cells, "foo", "baz")
  eq(total, 2); eq(changed, true)
  eq(cells[1].source, "baz baz")
  eq(cells[1].cursor, 7)
end)
test("replace_all honours case-sensitive and whole-word options", function()
  local notebook = Notebook.new({ cells = {
    { kind = "code", source = "foo Foo food foo_bar" },
  } })
  local count = notebook:replace_all("foo", "x",
    { case_sensitive = true, whole_word = true })
  eq(count, 1)
  eq(notebook.cells[1].source, "x Foo food foo_bar")
  local all = notebook:replace_all("foo", "x", { whole_word = true })
  eq(all, 1)
  eq(notebook.cells[1].source, "x x food foo_bar")
end)

current = "search regex"
test("matches Lua patterns and reports malformed patterns", function()
  local Search = require("notebook.search")
  local text = "alpha beta 42\nalpha gamma 7"
  local matches = Search.matches(text, "(%a+)%s+(%a+)%s+(%d+)",
    { regex = true })
  eq(#matches, 2)
  eq(matches[1][1], 1)
  local ok, err = Search.validate("(", { regex = true })
  eq(ok, false)
  assert(err ~= nil)
  local rows, total, pattern_error = Search.collect({ { source = "x" } }, "(",
    { regex = true })
  eq(#rows, 0)
  eq(total, 0)
  assert(pattern_error ~= nil)
  eq(#Search.matches("Alpha alpha", "alpha", { regex = true }), 2)
  eq(#Search.matches("foo food", "foo", { regex = true,
    whole_word = true }), 1)
  eq(#Search.matches("abc", "%a*", { regex = true }), 1)
end)
test("expands numbered captures in regex replacements", function()
  local Search = require("notebook.search")
  local text = "alpha beta 42\nalpha gamma 7"
  local replaced, count = Search.replace_text(text,
    "(%a+)%s+(%a+)%s+(%d+)", "%3:%1", { regex = true })
  eq(count, 2)
  eq(replaced, "42:alpha\n7:alpha")
  local wrapped = Search.replace_text("a1", "%d", "[%0]", { regex = true })
  eq(wrapped, "a[1]")
  local literal_percent = Search.replace_text("a1", "%d", "[%%]",
    { regex = true })
  eq(literal_percent, "a[%]")
  local whole, whole_count = Search.replace_text("foo food", "foo", "x",
    { regex = true, whole_word = true })
  eq(whole_count, 1)
  eq(whole, "x food")
  local cells = { { source = "a1 b2", cursor = 6 } }
  local total, changed = Search.replace_cells(cells, "(%a)(%d)", "%2%1",
    { regex = true })
  eq(total, 2)
  eq(changed, true)
  eq(cells[1].source, "1a 2b")
  eq(cells[1].cursor, 6)
end)

current = "recent"
test("recent files round-trip and cap", function()
  local text = Format.encode_recent({ "/a.luanb", "/b.luanb" })
  local paths = Format.decode_recent(text)
  eq(#paths, 2); eq(paths[2], "/b.luanb")
  eq(#Format.decode_recent("bad"), 0)
end)

current = "html"
test("html export has structure, output classes, and backlinks", function()
  local a = Notebook.new({ name = "a.luanb", cells = {
    { kind = "markdown", source = "# Hello\n\n[[b]]" },
    { kind = "code", source = "print(1)" },
  } })
  a.cells[2].output = "1"
  local b = Notebook.new({ name = "b.luanb", cells = {
    { kind = "markdown", source = "[[" .. a:title() .. "]]" },
  } })
  local html = Format.to_html(a, Format.backlinks({ a, b }, a:title()))
  assert(html:find('class="cell"', 1, true))
  assert(html:find('class="output"', 1, true))
  assert(html:find("Backlinks:", 1, true))
  eq(#Format.wiki_links(a.cells), 1)
end)

io.write(string.format("\n\n%d tests, %d passed, %d failed\n", passed + failed,
  passed, failed))
if failed > 0 then
  for _, failure in ipairs(failures) do io.write("\n" .. failure .. "\n") end
  os.exit(1)
end
