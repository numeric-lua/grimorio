# Grimório

**Um caderno mágico para Lua, LÖVR e shaders.** A LÖVR-hosted notebook
environment for interactive science, visualization, and game development.

This is the **Grimório 2.3.0** release. It is still not a
JupyterLab replacement; the goal is a native notebook that treats a real-time
scene as a first-class output.

## Status

Working in this milestone:

- native LÖVR window with notebook tabs and cells
- a tiny editable cell UI (keyboard input, backspace, newline, tab)
- **one persistent Lua kernel per notebook**, each in a separate LÖVR thread on
  desktop and inline on the web
- cell execution with captured `print`/`io.write`, errors, and return values
- **3D cube and molecule outputs** rendered by the host, never by the kernel
- a **built-in molecule renderer** for `chem.scene` tables: ball-and-stick,
  licorice, spacefill, and line radii, double-sided cartoon ribbon meshes, and
  translucent surface meshes, with orbit, zoom, and camera-reset controls
- a **luaplotlib scene renderer**: Cartesian line/scatter/bar/hist and polar
  line/scatter/bar, heatmap, contour, quiver, and streamplot scenes, axes,
  rings/spokes, grid, title, labels, polar colourbars, category ticks, bounded
  block sampling for large polar fields, shared quiver scale/pivot/decimation
  geometry, and frame-clipped streamplot polyline/arrow geometry with
  solid/dashed/dotted/arrow-only styles across the live viewport, SVG export,
  and browser
- a **render-target extension platform**: manifest validation, filesystem
  discovery, local pointer/key routing, F8 reload, a filesystem watcher, and
  three built-in extensions (`cube`, `grid`, `molecule`)
- F5 run, cell selection, add-cell, mouse tabs, scroll
- offline LÖVR 0.19 API docs, examples, and LuaLS annotations under `docs/lovr/`
- noninteractive smoke tests that exercise the kernel and renderer

Implemented after the original milestone:

- Markdown pipe tables, nested lists, italic emphasis, grouped blockquotes, and
  literal or Lua-pattern notebook find/replace;
- closable notebook tabs with an unsaved-changes guard and kernels that stay
  attached to their notebook across tab changes;
- native file dialogs on Linux, Windows, and macOS;
- extension permissions, sandbox gating, and per-extension toggles;
- a standalone stdio JSON-RPC LSP server;
- Windows process-kernel CI;
- gateway token authentication;
- offscreen visual regression in CI;
- LuaRocks publishing and LÖVR archive artifacts;
- an embedded Neovim cell/notebook editor over msgpack-RPC;
- configurable translucent light theme.

Remaining limits:

- OS sandboxing for user extensions is Linux/bubblewrap-specific;
- semantic LSP analysis is local and partial;
- TeX/MathJax-quality math is not implemented;
- Neovim editing requires `nvim` on PATH; Linux/macOS use a private Unix-socket
  transport, Windows falls back to TCP;
- visual baselines use a tolerance for software-renderer variance.

## Requirements

- LÖVR **0.19.x** (`lovr` on PATH; this machine uses `lovr-bin` 0.19.0)
- LuaJIT on desktop (bundled with LÖVR; `luajit` is used for the pure-Lua
  tests)
- PUC Lua 5.1 on the web (LÖVR’s WASM runtime; no JIT)
- a GPU with a working Vulkan/OpenGL driver for LÖVR

## Web (experimental)

LÖVR’s web exporter builds against **PUC Lua 5.1** and disables threads and
processes. grimorio detects this with `notebook/runtime.lua` and switches
to an inline kernel supervisor, so the same notebook/engine code runs without
LuaJIT.

What the client-side web path implements:

- notebook UI, cells, markdown, scenes, built-in extensions, and the inline
  Lua 5.1 kernel;
- captured output, errors, return values, widget state, and 3D scene outputs.

The inline path is Lua 5.1-tested, but full browser rendering is currently
blocked on the upstream LÖVR/WebGPU issue noted below; the remote bridge has
been validated independently.

Limitations:

- no process kernels, `ffi`, or LÖVR threads;
- the external LSP worker is disabled;
- bubblewrap-sandboxed user extensions are unavailable;
- heavy numerical cells are slower because there is no JIT.

The pure-Lua test suite is expected to pass on Lua 5.1:

```sh
make test-lua51 LUA=lua5.1
```

### Browser front-end

A browser-only front-end that does not use LÖVR or WebGPU lives in
[`webapp/`](webapp/):

```sh
luajit webapp/serve.lua --port 8010
```

It connects to the same gateway over a native WebSocket and renders the
notebook shell, widgets, and `luaplotlib`/scene outputs locally: Cartesian
line/scatter/bar/hist with categorical ticks and explicit bar widths, polar
line/scatter/bar, heatmap, contour, quiver, and streamplot scenes with an
optional colourbar on the shared circular frame, and the built-in
`cube`/`grid` strings. Quiver arrows and streamplot paths/heads are clipped to
the circle; quivers use the same scale, pivot, normalization, and decimation
rules as the desktop and export renderers, and streamplots draw the integrated
polylines and mid-line heads from the same luaplotlib IR. Streamplot paths are
cut at the frame in the shared Lua and JavaScript geometry, support
solid/dashed/dotted/`none` strokes, and report both source and visible
point/run/arrow counts. Markdown previews include cell-scoped unique heading anchors and
permalink links, centered display-math blocks, clickable task checkboxes, and
fenced code blocks with language badges and **Copy** controls.
Heatmap fields larger than 4096 matrix cells are sampled into covering blocks
before painting, so the live frame, the SVG export, and the Canvas renderer stay
bounded without leaving gaps in the annulus.
`webapp/js/polar.js` mirrors `notebook/polar.lua`, and shared fixtures are
checked by both `tests/polar.lua` and the Node suite so the browser, desktop,
and export keep the same rmax, tick, label, projection, sampling, bar-wedge,
heatmap-cell, contour, colourbar, quiver, streamplot, and large-field behavior.
See [webapp/README.md](webapp/README.md). This path is
independent of the broken LÖVR 0.19 web runtime.

See [docs/web.md](docs/web.md) for the LÖVR build steps and constraints.

A remote-kernel path is also available: a local WebSocket gateway, a
transport-agnostic `RemoteSupervisor`, a desktop remote mode, and an
Emscripten browser bridge in `web/`. It exposes the full LuaJIT/FFI stack to a
front-end. See [docs/remote.md](docs/remote.md) and [web/README.md](web/README.md).

The remote WebSocket bridge has been validated end to end in headless Firefox
and Chromium. Full notebook rendering is currently blocked on an upstream
LÖVR/WebGPU issue, documented in [web/README.md](web/README.md): Emscripten
5.0.2 crashes on a minimal graphics project, while Emscripten 4.0.23 fails
LÖVR's text render pipeline in Chromium.

## Run

```sh
cd ~/Códigos/numeric-lua/grimorio
lovr .
```

Open a notebook at startup by passing its `.luanb` path:

```sh
lovr . /path/to/notebook.luanb
# or from the installed command:
grimorio /path/to/notebook.luanb
```

Pass more than one path to open several notebooks as tabs:

```sh
grimorio santa-2026.luanb enveda-casmi26.luanb
```

External notebooks are read with `io.open`; F6 saves them back to the same
path.

Controls:

| input | action |
| --- | --- |
| click cell | select |
| type | append to selected code cell |
| `p` | run selected cell in Vim normal mode |
| `Alt+P` | run selected cell, then select the next cell |
| `F5` or run icon | execute selected cell |
| `b` / `a` | insert a code cell below / above |
| `M` | insert a markdown cell below |
| `+` icon | insert a code cell below the focused cell |
| `F6` | save active notebook to the LÖVR save directory |
| `F7` | load it back |
| `Tab` | insert two spaces |
| `Left` / `Right` | move the caret |
| `Home` / `End` | start / end of line |
| `Backspace` / `Delete` | delete before / after the caret |
| `Enter` | newline |
| `Up` / `Down` | previous / next cell |
| mouse wheel | scroll (or zoom a 3D surface under the pointer) |
| drag in 3D surface | orbit the extension camera |
| `F8` | hot-reload the focused extension renderer |
| `F9` | reload extensions from the save directory |
| `F10` | open/close the extension browser; click a row to enable/disable |
| `F11` | open/close the filterable heading outline |
| `Ctrl+Space` | open Lua completion for the selected code cell |
| `Ctrl+Shift+F` | search all open notebooks |
| `Ctrl+H` | replace in the current notebook (`Alt+R` toggles Lua patterns) |
| `Ctrl+G` | open the notebook link graph |
| `Ctrl+Shift+R` | rename the trailing identifier across code cells |
| `Ctrl+T` | open/close the filterable tag index overlay |
| `Ctrl+W` | close the current notebook tab (prompts when unsaved) |
| `Ctrl+Alt+T` | reopen the last closed notebook tab |
| `Ctrl+Alt+W` | close other clean tabs; unsaved tabs stay open |
| `Ctrl+Shift+E` | show/hide per-cell execution timing |
| `Ctrl+Shift+I` | open/close notebook statistics |
| `Ctrl+Shift+O` | expand/collapse the selected cell's long output |
| `Ctrl+Shift+C` | copy the selected cell source |
| `Ctrl+V` | paste the clipboard at the caret |
| `Ctrl+Alt+C` | copy the selected cell's text output or error |
| `Ctrl+Alt+X` | clear the selected cell's output |
| `Ctrl+Shift+F5` | restart the current kernel and run every code cell |
| `Ctrl+Alt+Enter` | run the selected cell and every code cell below it |
| `Shift+Enter` | run the selected cell and select the next cell |
| `Alt+Enter` | run the selected cell and insert a new code cell below |
| `Ctrl+Alt+R` | clear the selected output and rerun the cell |
| `Ctrl+Alt+Up` | run the selected cell and every code cell above it |
| `Ctrl+Alt+G` | jump to a cell by number |
| `Ctrl+Alt+L` | jump to a line in the selected cell |
| `Ctrl+Alt+S` | save every dirty notebook |
| `Ctrl+Alt+K` | restart every notebook kernel |
| `Alt+D` | duplicate the selected cell |
| `Ctrl+/` | toggle a `--` comment on the current line |
| `Ctrl+B` / `Ctrl+I` | bold / italic Markdown text |
| `Ctrl+Shift+M` | inline code Markdown text |
| `Ctrl+Shift+H` / `Ctrl+Shift+X` | highlight / strikethrough Markdown text |
| `Ctrl+Alt+Q / U / O` | toggle blockquote / bullet / ordered line |
| `Ctrl+Alt+H` | cycle heading level |
| `Ctrl+K` | insert Markdown link |
| `Alt+Shift+Up` / `Alt+Shift+Down` | move the current line up / down |
| `Ctrl+Shift+D` | duplicate the current line |
| `Ctrl+Left` / `Ctrl+Right` | move by word |
| `Ctrl+Backspace` / `Ctrl+Delete` | delete the previous / next word |
| `Ctrl+Home` / `Ctrl+End` | jump to cell start / end |
| `Ctrl+J` | join the current line with the next |
| `Ctrl+]` / `Ctrl+[` | indent / outdent the current line |
| `Alt+Up` / `Alt+Down` | move the selected cell up / down |
| `Alt+Shift+Home` / `Alt+Shift+End` | move the selected cell to top / bottom |
| `Alt+Shift+J` / `Alt+Shift+K` | select the next / previous code cell |
| `Ctrl+Alt+Home` / `Ctrl+Alt+End` | select the first / last cell |
| `Ctrl+Alt+E` / `Ctrl+Alt+Shift+E` | select the next / previous error cell |
| `Ctrl+Shift+Up` / `Ctrl+Shift+Down` | jump to the previous / next Markdown heading |
| `F1` | open/close the command palette |
| `F2` | open the sortable, keyboard-navigable notebook filetree |
| `F3` | toggle Vim mode (on by default) |
| `F4` | toggle Zen mode: hide top bar and footer, show only cells |
| `Ctrl+Shift+S` | save a PNG screenshot of the offscreen notebook canvas |
| `Ctrl+Shift+T` | toggle light/dark theme; persisted |
| `+` / `-` or `Ctrl++` / `Ctrl+-` | zoom the whole UI; `0` resets |
| `?` or `F12` | open/close the keybindings cheatsheet |
| click a markdown heading arrow | collapse/expand following cells |
| drag / wheel in 3D | orbit / zoom the focused extension |
| tabs / **+ Cell** | switch notebook / add cell |

The welcome notebook has runnable cells for hello, a loop, a 3D cube scene,
a molecular scene (ball-and-stick atoms and bonds plus cartoon and surface
representations), Cartesian and polar luaplotlib scenes (including polar quiver,
streamplot, and clipped dashed streamplot fields), a grid extension, and
widgets. The second notebook has an independent
kernel and global state.

## File tree and Vim mode

**F2** opens a hierarchical list of saved notebooks under `notebooks/`.
Clicking a folder expands it, clicking a notebook opens it, `+ New notebook`
opens a name prompt and creates the notebook in the selected folder (or the
root), and `+ Folder` creates a subfolder there. The command palette adds
**Move current notebook to folder…**, **Duplicate current notebook**, **Reveal
current notebook in filetree**, and **Rename notebook title…**; reveal expands
the active notebook's ancestor folders. Folders and notebooks both expose `✎`
rename and `×` delete actions; folder deletion is limited to empty folders and
asks for confirmation.
The command palette adds **Expand all filetree folders** and **Collapse all
filetree folders**. PageUp/PageDown move through longer trees, while Home/End
jump to the first/last row. The **Sort** button cycles **A→Z**, **Z→A**,
and **Recent** (newest notebook files first); the choice persists in
`tree_sort.txt`. The `filter:` field narrows the tree as you type: matching is a
case-insensitive substring over notebook filenames, folders with a matching
descendant stay visible even when collapsed, and Up/Down move the highlighted
row, Left/Right collapse or expand a folder, Home/End jump to the first/last
row, Enter opens a file or toggles a folder, and Escape or F2 closes the tree.

Vim mode is **on by default** and is shown in the footer:

- `Escape` enters normal mode;
- `i`/`a` enter insert mode;
- `j`/`k` move between cells;
- `o` adds a code cell and enters insert mode;
- `x` deletes the final character of the selected code cell;
- **F3** toggles Vim mode.

This is a small subset of Vim, not a full Vim implementation.

## LSP core

A transport-independent JSON-RPC LSP core now exists under `notebook/lsp/`.
It handles initialization, cell open/change/close, diagnostics, completion,
and hover, with a transport-independent client and persisted cell IDs. It is
not yet wired to a LÖVR worker thread or a full semantic scope analyzer; see
[`docs/lsp.md`](docs/lsp.md).

## Themes

**Ctrl+Shift+T** toggles a persisted light/dark UI theme. The light theme
remaps the notebook's HSL lightness while preserving syntax hues; charts and 3D
surfaces keep their own renderer colors.

## Zen mode

**F4** toggles Zen mode. It hides the title/tab/toolbar row and the footer,
leaving only notebook cells. Escape also leaves Zen. Overlays and the command
palette still work when explicitly opened.

## Shader widgets

Kernels can request a live shader preview:

```lua
widgets.shader({ label = "Star Nest", shader = "star_nest", height = 180 })
```

The host compiles the fragment shader once, sends a `time` uniform, and clips it
to the widget rectangle. The included `star_nest` preset is the MIT-licensed
Star Nest shader by Pablo Román Andrioli, adapted from the shooter project.
Custom fragment source can also be supplied through `shader`.

## Undo tree

Edits are stored as a branching history instead of a single linear stack. Undo
after a change and start a new edit to create a branch; `:history` shows the
tree, and `g-`/`g+` walk older/newer states.

## Markdown editing

Markdown cells are fully editable: typing, backspace/delete, newline, cursor
movement, and Vim operations share the code-cell editing path.

## Markdown preview

Markdown cells show formatted text when unfocused: heading markers, emphasis,
strikethrough, inline code, links, and list markers are removed for display.
Selecting the cell returns to editable source. Display math renders in both
states. Nested bullets, ordered items, and checklists keep their indentation.
Pipe tables preview as aligned rows with cell dividers; the static HTML and
browser front-end emit a real `<table>` with left/center/right alignment from
the delimiter row. Italic (`*text*`, `_text_`), bold, strikethrough, and grouped
blockquotes render consistently in the preview, export, and browser, including
nested `>` depths. Checklist items (`- [x] done`, `- [ ] todo`) preview as
clickable `[x]`/`[ ]` markers, thematic breaks (`---`, `***`, `___`) preview as
a rule, and both build as disabled checkboxes/rules in the static HTML and
browser front-end.

Highlight `==text==` renders as plain text in the live preview and as `<mark>` in
the static export and browser. Bare `http://` and `https://` URLs become links in
the export and browser (not inside inline code or another link), and trailing
sentence punctuation stays outside the anchor. Backslash escapes keep Markdown
punctuation literal (`\*`, `\_`, an escaped backtick, `\[`, `\]`, `\(`, `\)`,
`\#`, `\+`, `\-`, `\.`, `\!`, `\|`, `\~`, `\=`, and `\\`) in all three
renderers.

Footnotes use `[^label]` for a reference and a single-line `[^label]: text`
definition in the same Markdown cell. The preview shows numbered references and
a `↳` definition line; the static export and browser emit superscript links,
an endnotes section numbered in first-reference order, and per-note backlinks.
Definitions inside fenced code or inline code stay literal, and a reference
without a definition remains literal too.

## Notebook title

The first `#` heading in a markdown cell is the notebook title. Tabs show this
title, not the `.luanb` filename; the title updates as the heading is edited.
`##` and lower headings do not become the title. The title bar is 40px high.

## Cell labels

Cells no longer have a `CODE In [x]` header row. A compact number is drawn at
the end of the first source line, colored by cell kind and running state. This
removes one full line per cell while keeping the number visible.

## Cell focus

Code and output are one cell. Clicking a plot, surface, widget, or text output
selects the parent cell and draws a unified focus border around the whole cell.
Clicking the source returns focus to editing and clears output focus.

The filetree and outline are **overlays, not a persistent sidebar**. They are
closed at startup and only open from F2/F11 or the command palette. Escape
closes any open overlay. The icon rail visible in desktop screenshots is the
Wayland compositor dock, outside the notebook window.

## Math and collapsible headings

Markdown supports a small inline LaTeX-to-Unicode subset (`$E = mc^2$`,
`$\alpha + \beta$`, simple fractions/roots). Headings with a `▾`/`▸` marker
collapse following cells when clicked. See [`docs/math.md`](docs/math.md) and
[`docs/collapsible-headings.md`](docs/collapsible-headings.md).

## User extension sandbox

`.json` extensions are declarative display lists. `.lua` extensions run once
inside `bwrap --unshare-all` with read-only `/usr`, no `/home`, no network, and
a 3s/256MB limit; only their static display-list result reaches the host.
`tests/extension_sandbox.sh` probes `/etc/passwd`, `/home`, and the result.

## User extensions

Drop a `.lua` extension module into:

```text
~/.local/share/LOVR/grimorio/user-extensions/
```

Press **F9** to reload them. User files override built-in extensions with the
same id. This is a local install path, not a marketplace. User extensions are loaded
with a restricted environment: no `os`, `io`, `package`, `debug`, `require`,
`loadstring`, or filesystem access. They receive read-only graphics/timer
proxies, math/string/table, and the vector/matrix constructors. This is a
best-effort Lua environment, not an OS sandbox.

## Package

```sh
make package
lovr dist/grimorio.zip
```

The archive contains `conf.lua`, `main.lua`, `notebook/`, `kernel/`, `ui/`, and
`extensions/`. It runs in thread mode. Process mode needs a real project
directory because the child is launched from `lovr.filesystem.getSource()`.

## Physical input testing

On Wayland/Hyprland, `ydotool` can drive real key events when `/dev/uinput` is
accessible:

```sh
ydotoold --socket-path /tmp/ydotool.sock &
YDOTOOL_SOCKET=/tmp/ydotool.sock ydotool key 108:1 108:0  # Down
```

This was used to move selection to the final cell; two captures one second
apart showed the scroll position stable and the last cell fully visible.

The repeatable check is:

```sh
./scripts/input-smoke.sh
```

It launches a seat session, sends six Down keys, captures two frames one second
apart, and fails if the stable-frame difference exceeds 5000 pixels.

## Status

See [`docs/roadmap.md`](docs/roadmap.md) for the implemented surface and the
remaining gaps.

## Tests

`make test` runs the pure model, widget, engine, remote-supervisor,
process-kernel, sandbox, editor, filetree filtering/sorting/keyboard navigation,
workflow shortcut dispatch, run-next/run-insert/clear-rerun, run-above, paste,
notebook naming/move/duplicate/title/reveal, text/HTML/Markdown/code and
output/scene export, cell split/join by cursor/heading/rule/block, cell-format copy including numbered/JSON/HTML/inline/trimmed, path copy/open/save-as,
save/restart-all, bulk output
folding, line/word editing, join, comment/duplicate/indent, word case/styles/edit/naming/wrapping/occurrences/copy/metrics/paragraphs/statistics/copy/formats/arrangement/sorting/headings/callouts/prefixes/case/reflow/styles/whitespace/line
cleanup, cell/line case/line transforms/prefixes/H4-H6/rule/plain/styles, typography normalization, special line sorts,
line structure/copy/indentation cleanup,
Markdown inline/block/link
formatting, task-list/line-task/rule/code/table/footnote/callout/context/statistics/
cursor/line-metrics/heading-summaries/level-stats/current-heading/links/copies/sections/relations/case/styles/prefixes/callouts/copy-formats/stats/metrics/markup-stats/body-case/body-styles/body-callouts/body-prefixes/body-strips/body-metrics/body-markup/body-markup-exports/body-analysis/body-vocabulary/body-word-ranking/body-lines/body-sentences/body-paragraphs/body-line-arrange/body-line-orderings/body-reflow/body-wrap-widths/body-formats/body-sentence-exports/body-paragraph-exports/body-word-copies/body-sentence-copies/body-paragraph-copies/body-line-copies/body-word-occurrences/body-word-lines/body-word-columns/body-paragraph-lines/body-sentence-lines/body-sentence-columns/body-paragraph-columns/body-line-numbers/body-indentation/body-indent-edits/body-blanks/body-line-percentages/body-special-lines/body-text-cleanup/body-summaries/body-summary-inserts/body-summary-json/body-summary-json-inserts/body-summary-tables/body-summary-table-inserts/body-summary-csv/body-summary-csv-inserts/body-summary-tsv/body-summary-tsv-inserts/body-summary-html/body-summary-html-inserts/body-summary-yaml/body-summary-yaml-inserts/body-numbered-copies/body-numbered-inserts/body-numbering-edits/body-number-strips/body-line-slices/body-line-slice-inserts/body-paragraph-slices/body-paragraph-slice-inserts/body-sentence-slices/body-sentence-slice-inserts/body-sentence-word-band-copies/body-sentence-length-band-copies/body-sentence-length-band-counts/body-sentence-length-band-percentages/body-sentence-length-band-keeps/body-sentence-length-band-removals/body-sentence-length-band-inserts/body-sentence-word-band-inserts/body-sentence-word-band-keeps/body-sentence-word-band-removals/body-sentence-word-band-counts/body-sentence-word-band-percentages/body-word-slices/body-word-slice-inserts/body-case-copies/body-case-inserts/body-word-percentages/body-word-frequency-band-counts/body-word-frequency-band-percentages/body-word-frequency-band-copies/body-word-frequency-band-inserts/body-word-frequency-band-keeps/body-word-frequency-band-removals/body-markup-percentages/body-markup-line-copies/body-markup-line-inserts/body-markup-line-removals/body-markup-line-keeps/body-line-length-percentages/body-line-length-counts/body-line-length-copies/body-line-word-band-copies/body-line-word-band-counts/body-line-word-band-percentages/body-line-word-band-keeps/body-line-word-band-removals/body-line-word-band-inserts/body-punctuation-line-copies/body-marker-line-copies/body-inline-markup-line-copies/body-inline-markup-line-counts/body-inline-markup-line-percentages/body-inline-markup-line-keeps/body-inline-markup-line-removals/body-word-case-copies/body-word-case-counts/body-word-case-percentages/body-word-case-keeps/body-symbol-word-copies/body-whitespace-line-copies/body-whitespace-line-counts/body-whitespace-line-percentages/body-whitespace-line-keeps/body-url-line-copies/body-url-line-counts/body-url-line-percentages/body-url-line-keeps/body-sentence-ending-copies/body-sentence-ending-counts/body-sentence-ending-percentages/body-sentence-ending-keeps/body-list-line-copies/body-list-line-counts/body-list-line-percentages/body-list-line-keeps/body-heading-level-line-copies/body-list-line-removals/body-list-line-inserts/body-sentence-ending-removals/body-sentence-ending-inserts/body-url-line-removals/body-url-line-inserts/body-whitespace-line-removals/body-whitespace-line-inserts/body-symbol-word-counts/body-symbol-word-percentages/body-symbol-word-keeps/body-symbol-word-removals/body-symbol-word-inserts/body-word-case-removals/body-word-case-inserts/body-inline-markup-line-inserts/body-marker-line-counts/body-marker-line-percentages/body-marker-line-keeps/body-marker-line-removals/body-marker-line-inserts/body-punctuation-line-counts/body-punctuation-line-percentages/body-punctuation-line-keeps/body-punctuation-line-removals/body-punctuation-line-inserts/body-line-length-inserts/body-line-length-removals/body-line-length-keeps/body-word-length-copies/body-word-length-inserts/body-word-length-counts/body-word-length-band-keeps/body-word-length-band-removals/body-word-length-percentages/body-ranged-word-copies/body-ranged-word-inserts/body-paragraph-line-counts/body-paragraph-line-percentages/body-paragraph-line-copies/body-paragraph-line-inserts/body-paragraph-line-removals/body-paragraph-line-keeps/body-paragraph-word-band-copies/body-paragraph-word-band-inserts/body-paragraph-word-band-keeps/body-paragraph-word-band-removals/body-paragraph-word-band-counts/body-paragraph-word-band-percentages/body-paragraph-sentence-band-copies/body-paragraph-length-band-copies/body-paragraph-length-band-counts/body-paragraph-length-band-percentages/body-paragraph-length-band-keeps/body-paragraph-length-band-removals/body-paragraph-length-band-inserts/body-paragraph-sentence-band-counts/body-paragraph-sentence-band-percentages/body-paragraph-sentence-band-keeps/body-paragraph-sentence-band-removals/body-paragraph-sentence-band-inserts/arrange/section-orderings/markup-strips/markup-exports/line-stats/paragraph-stats/sentence-stats/vocabulary/word-ranking/exports/wiki-link/tag/task-summaries
insertion and bulk
task-state conversion, table row/column/alignment
editing, row/column move/duplicate/sort, table delete/clear/CSV/TSV/sort/
normalize/JSON/HTML/Lua/list/global alignment/cleanup/numeric-sort/reverse/dedupe/statistics,
filetree folder
create/rename/delete, tag/heading filtering, Markdown
nested quotes/callouts/definition lists/tables/nesting/
emphasis/highlight/autolink/escape/footnote/regex, polar/heatmap/contour/
quiver/streamplot/colourbar/clipping export parity, and Neovim-buffer plan/apply
suite on LuaJIT. `make test-lua51
LUA=lua5.1` runs the Lua 5.1-compatible subset, including `tests/polar.lua`.
`make test-remote` starts the WebSocket gateway and executes a cell with a real
client. `make test-webapp` runs the Node unit tests for the browser scene
renderer and its notebook model; it needs only Node, no npm packages. CI runs
these suites; graphics, input, and display-dependent visual smokes are manual
unless the workflow provides Xvfb and LÖVR.

## Visual smoke

```sh
./scripts/visual-smoke.sh       # coarse live-window check
./scripts/visual-baseline.sh    # pixel baselines from the offscreen canvas
./scripts/visual-baseline.sh --update
./scripts/polar-qa.sh           # live polar capture and blank check
./scripts/scene-qa.sh           # headless Chromium scene-pixel check
```

`visual-baseline.sh` renders the notebook through an offscreen rgba8 canvas,
reads it back from the GPU, and compares 50%-scale PNGs for cells 4, 6, and 7.
It is display-dependent and not part of `make test`.

`polar-qa.sh` builds a one-cell notebook with polar series, a 96x96 sampled
heatmap, contour isolines, a colourbar, a decimated quiver field, and two
integrated streamlines, checks the live/export block, arrow, and streamline
counts, runs it in the app, and writes `polar-live.png` under a scratch
directory (default `/tmp/luanb-polar-qa.*`).
It checks that the offscreen capture is non-blank and is useful for reviewing
the live circular frame, ticks, bar wedges, field cells, quiver glyphs,
streamline paths and heads, and colourbar without committing generated media.

`scene-qa.sh` (also `make qa-webapp`) serves `webapp/` with the bundled Lua
server, renders the browser fixture matrix in headless Chromium, and reads back
Canvas pixels for every scene type. It fails on a blank frame or a missing
series colour and keeps its DOM and logs under a scratch directory.

The offscreen canvas is also what makes screenshots independent of the
compositor and window stacking.

## LuaRocks

```sh
luarocks make grimorio-2.3.0-1.rockspec
grimorio
```

The rockspec installs the app source under the LuaRocks share tree and a
`grimorio` launcher under its bin directory.

```sh
make rock
luarocks install grimorio-2.3.0-1.src.rock
```

Publishing to a remote rock server is intentionally not automated.

## Local install

```sh
make install
lovr ~/.local/share/grimorio
```

`PREFIX=/path make install` installs elsewhere. To also create a local desktop
entry:

```sh
make install-desktop
```

This still does not install system-wide.

## Process kernels

Threads are the default. An experimental process backend is available:

```sh
LUANB_KERNEL_MODE=process lovr .
```

Each notebook then gets a plain-LuaJIT child with a file-backed job/result
channel. POSIX and Windows spawn/stop commands are selected by platform; only
the POSIX path is runtime-verified here. See [`docs/process-kernels.md`](docs/process-kernels.md) for the
protocol, timeout behavior, and limitations.

## Status

See [`docs/roadmap.md`](docs/roadmap.md) for the implemented surface and the
remaining gaps.

## Tests

```sh
make test                 # pure-Lua JSON/model tests
LUANB_SMOKE=1 lovr .      # run first cell through a real kernel, then quit
LUANB_SMOKE_SCENE=1 lovr . # run the 3D cell, draw the viewport, then quit
LUANB_SMOKE_PLOT=1 lovr .  # run the luaplotlib scene cell, draw it, then quit
LUANB_SMOKE_POLAR=1 lovr . # run the polar scene cell, draw it, then quit
LUANB_SMOKE_GRID=1 lovr .   # run the grid extension cell, then quit
LUANB_SMOKE_WIDGET=1 lovr . # run the widget cell, then quit
LUANB_SMOKE_WIDGET_EVENT=1 lovr . # run the widget cell and change a slider
LUANB_SMOKE_SAVE=1 lovr .   # save/load the active notebook, then quit
LUANB_SMOKE_STATS=1 lovr .  # open/close notebook statistics, then quit
LUANB_SMOKE_GLOBAL_FIND=1 lovr . # search/jump across tabs, then quit
LUANB_SMOKE_CLOSE=1 lovr . # guard, close, and re-key notebook kernels, then quit
LUANB_SMOKE_OUTPUT=1 lovr . # expand a 12-line output, then quit
LUANB_SMOKE_WORKFLOW=1 lovr . # shortcuts, task click, tags/outline, restart + run below
LUANB_QA_CELL=6 lovr .      # run one cell and keep the window open for visual QA
LUANB_QA_TAGS=1 LUANB_QA_SCREENSHOT=1 lovr . # tag-index overlay screenshot
LUANB_QA_STATS=1 LUANB_QA_SCREENSHOT=1 lovr . # statistics overlay screenshot
LUANB_QA_OUTPUT=expanded LUANB_QA_SCREENSHOT=1 lovr . # expanded-output screenshot
LUANB_QA_TIMING=1 LUANB_QA_CELL=6 LUANB_QA_SCREENSHOT=1 lovr . # timing label
LUANB_QA_NVIM_DELETE=1 lovr . # confirm an omitted Neovim marker deletes safely
LUANB_QA_NVIM_DELETE=1 LUANB_QA_NVIM_DELETE_HOLD=1 LUANB_QA_SCREENSHOT=1 lovr . # deletion-prompt screenshot
LUANB_SMOKE_RELOAD=1 lovr . # reload the cube renderer module, then quit
LUANB_SMOKE_WATCH=1 lovr .  # touch cube.lua and verify filesystem hot reload
LUANB_SMOKE_INPUT=1 lovr .  # programmatic pointer drag on the cube surface
LUANB_KERNEL_MODE=process LUANB_SMOKE=1 lovr . # process kernel
LUANB_KERNEL_MODE=process LUANB_SMOKE_PROCESS_CRASH=1 lovr . # crash recovery
```

`docs/lovr/` is a vendored, offline LÖVR 0.19 reference: API metadata, generated
LuaLS annotations, guides, examples (media pruned), and notes on `lovr-ent`,
`lite-lovr`, and hot reload. `.luarc.json` points LuaLS at it.

## Architecture

```text
LÖVR host
  ├── notebook UI / 2D editor / 3D viewport
  ├── supervisor
  │     ├── desktop: thread + channels → notebook kernel (Lua state)
  │     ├── web: inline queue          → notebook kernel (5.1 env)
  │     └── remote: WebSocket          → LuaJIT kernel gateway
  └── scene renderer (host-only graphics)

kernel
  └── executes cells, captures output, returns text/scene descriptions
```

Kernel threads have no `lovr.graphics` access. They return data; the host alone
draws. That boundary is what makes it possible to isolate kernels later and to
turn extension outputs into render-target surfaces.

See [`docs/architecture.md`](docs/architecture.md) for the extension and
luaplotlib backend design.

## License

BSD-3-Clause for this project. Vendored LÖVR documentation is covered by its
upstream licensing; example code is CC0 per the LÖVR docs README. See
`docs/lovr/README.md`.

## Visual CI

CI runs an offscreen LÖVR render smoke for QA cells and fails on blank captures. Pixel-level baseline comparison remains a manual/local check because GPU and font rendering differ across runners.

## Visual CI

CI renders QA cells offscreen with LÖVR 0.19.0 and compares them to committed pixel baselines. A 25,000-pixel tolerance absorbs software-renderer/font variance; structural regressions still fail.

## Stability

The notebook format, extension contract, gateway flags, and LSP capabilities are covered by [docs/stability.md](docs/stability.md).

## Transparency

Use the command palette action **Toggle notebook transparency** to switch the light notebook between opaque white and a translucent WezTerm-like surface. LÖVR is configured with `t.window.transparent = true`; the opacity setting is stored in `opacity.txt` in the save directory.

## Neovim editor

The app embeds a headless Neovim instance and renders its `ext_linegrid` UI in
LÖVR. Press **Alt+E** or use the command palette action **Neovim cell editor**.

- `F10` writes the buffer back to the current cell;
- `F9` discards and closes;
- the editor starts in insert mode;
- `Escape` enters Vim normal mode for full Vim keybindings;
- in the notebook-wide buffer, a save that omits a `-- %% cell N` marker
  pauses and asks before deleting that cell. The confirmation lists each
  omitted cell with a preview of its first non-empty line. `Enter`/`y` deletes
  the omitted cell(s) as one undoable change; `Esc`/`n` cancels and keeps the
  buffer.

Requirements: `nvim` on `PATH`. The bridge uses msgpack-RPC over a local TCP
socket, not `luv` or `lua-mp`.

## Search and replace

Press **Ctrl+F** to search every cell. Results are case-insensitive and literal
by default; **Alt+C** toggles case-sensitive matching and **Alt+W** requires a
whole word (`foo` matches `foo` but not `food` or `foo_bar`). **Alt+K** cycles
the cell-kind filter through all, code, and Markdown cells. The overlay shows
the total occurrence count plus the visible row range; Up/Down select,
PageUp/PageDown page, and Home/End jump to the ends. Enter or a click selects
the matching cell and cursor position. Press **Alt+L** to limit the search to
the selected cell; the header shows `current cell` and result rows keep their
real notebook cell numbers.

**Ctrl+Shift+F** searches every open notebook at once. The overlay groups each
result by notebook title and cell number, shows the total occurrence count
across tabs, and supports the same **Alt+C**/**Alt+W**/**Alt+K** options.
Up/Down select, PageUp/PageDown page, and Home/End jump to the ends; Enter or a
click switches to the owning tab, selects the cell, restores the match cursor,
and scrolls it into view. The command palette exposes the same action as
**Search all open notebooks**.

**Ctrl+H** opens notebook-wide replace. It uses the same **Alt+C**/**Alt+W**
options, previews the number of replacements before applying, and replaces
every matching source occurrence as one undoable change. Press **Alt+L** to
replace only in the selected cell; the count and status use the same scope.
Output text is searchable but is never rewritten.

Press **Alt+R** in find, cross-notebook search, or replace to switch from
literal matching to **Lua patterns**. Use `%d+` for a digit run, `%a+` for
letters, and `%1`–`%9` in the replacement to expand captures (`%0` is the whole
match and `%%` is a literal percent). A malformed pattern is reported in the
overlay instead of breaking search. Zero-length pattern matches are skipped.
Ignore-case matching lowercases both the pattern and the searched text, so
capture text from an ignore-case replacement is lowercase.

## Kernel commands

The command palette exposes **Restart current kernel**, **Restart kernel and
run all cells**, **Clear all cell outputs**, **Run all code cells**, **Copy
selected cell source**, **Move selected cell up/down**, **Previous/next
heading**, **Collapse/expand all headings**, **Duplicate selected cell**,
**Close current notebook tab**, **Export notebook as Markdown**, **Export
notebook as HTML**, **Copy notebook as Markdown/HTML**, **Copy all code
cells**, **Export notebook as plain text**, and **Export all code cells as
Lua**. `Ctrl+Shift+K` restarts the current kernel;
`Ctrl+Shift+F5` restarts and immediately runs every code cell, so the first
cell already sees a fresh global state. `Ctrl+W` closes the current tab; when
the notebook has unsaved changes, the prompt offers **Enter/Y** to discard,
**S** to save and close, or **Escape/N** to cancel. Kernels are keyed by
notebook, not tab number, so closing one tab keeps every remaining kernel and
its globals alive.

## Notebook workflow shortcuts

`Ctrl+Shift+C` copies the selected cell's source exactly, including Markdown
cells, without writing to the notebook or dirtying it. `Ctrl+Alt+C` copies the
cell's captured text output, or its error text; scene and widget state are not
clipboard text. `Ctrl+Alt+Enter` runs the selected cell and every code cell
below it, leaving earlier outputs untouched; `Ctrl+Alt+Up` runs from the first
code cell through the selected cell in source order. `Ctrl+V` pastes the
clipboard at the caret as one undoable edit. `Ctrl+Alt+X` clears the selected
cell's output, scene, widgets, and error (refusing while it is running), and
`Ctrl+Alt+T` reopens the most recently closed tab with a fresh kernel.
**Alt+1** through **Alt+9** switch directly to a tab, and
**Ctrl+Shift+PageUp**/**PageDown** reorder the current tab. The palette adds
**Close clean tabs to the left** and **Close clean tabs to the right**, which
skip dirty tabs and report how many were kept.
`Ctrl+Alt+W` closes every other tab that has no unsaved changes and reports how
many dirty tabs it kept. `Ctrl+Alt+S` saves every dirty tab and `Ctrl+Alt+K`
restarts every kernel. `Ctrl+Alt+G` opens a numeric **Go to cell** prompt;
Enter jumps and Esc cancels. `Alt+D` duplicates the selected cell.
**Shift+Enter** runs and selects the next cell, **Alt+Enter** runs and inserts a
new code cell below, and **Ctrl+Alt+R** clears the current output and reruns the
cell. The command palette adds **Restart kernel and clear outputs** and **Stop
run-all queue**; stopping cancels the queued cells while an already-running cell
may still finish.
**Alt+Up** and **Alt+Down** reorder
the selected cell in one step; the cell keeps its source, output, and widget
state. **Alt+Shift+Home** and **Alt+Shift+End** move it to the top or bottom,
and **Alt+Shift+J**/**Alt+Shift+K** jump between code cells.
**Ctrl+Alt+Home**/**Ctrl+Alt+End** jump to the first/last cell, while
**Ctrl+Alt+E**/**Ctrl+Alt+Shift+E** jump between cells with errors. The palette
also selects the first or last code cell, and can jump to the next/previous
cell containing output, a scene, widgets, Markdown prose, a long output, or a
running kernel. Running-cell navigation is useful while a long run is active.
Cursor-motion actions move to cell start/end, line start/end, adjacent line
starts, first non-blank, next/previous word, word start/end, next/previous
paragraph, next/previous sentence, and next/previous inline, wiki, or any
Markdown link. Task navigation selects the next/previous open task, completed task, or any task
item across cells and places the cursor on the task line. The command palette
adds **Split cell at cursor**, **Split Markdown cell at blank lines**, **Split
Markdown cell at headings**, **Split Markdown cell at horizontal rules**,
**Split Markdown cell at blockquotes**, **Split Markdown cell at lists**,
**Split Markdown cell at tables**, **Split Markdown cell at code fences**,
**Split Markdown cell at callouts**, **Join
cell with next**, **Join cell with previous**, and **Join adjacent cells of same
kind**; joining requires the same cell kind and clears the combined output. **Ctrl+Shift+Up** and **Ctrl+Shift+Down** jump to the nearest Markdown
heading before or after the selected cell without wrapping. Level-specific
actions select the next/previous H1, H2, H3, H4, or H5 heading across cells,
skipping fenced code. The command palette
adds **Collapse all headings** and **Expand all headings**, which change every
heading as one undoable edit while leaving code cells alone.

## Line editing

`Ctrl+/` toggles a `--` comment on the current code line (Markdown cells are
left alone), `Alt+Shift+Up` and `Alt+Shift+Down` swap the line with its
neighbor, `Ctrl+Shift+D` duplicates it, and `Ctrl+]` / `Ctrl+[` indent or
outdent by two spaces (or one tab). `Ctrl+Left`/`Ctrl+Right` move by word,
`Ctrl+Backspace`/`Ctrl+Delete` delete a word, `Ctrl+Home`/`Ctrl+End` jump to the
cell bounds, and `Ctrl+J` joins the current line with the next. `Ctrl+Alt+L`
opens a numeric prompt and moves the caret to a line in the selected cell. Line
edits are normal undoable changes.

**F11** opens the heading outline with a type-to-filter field. Matching is a
case-insensitive substring over heading text, the header shows the visible page
and filtered count, and Up/Down move the highlight; PageUp/PageDown page and
Home/End jump to the ends. Enter or a click jumps to that heading and closes
the outline.

## Text cleanup

The command palette adds **Uppercase current word**, **Lowercase current word**,
**Title-case current word**, **Trim trailing whitespace in cell**, and **Convert
tabs to spaces in cell**. Word actions use the same whitespace-delimited token
as the inline formatting commands and are undoable; cleanup actions replace
tabs with two spaces and strip trailing spaces/tabs from every line in the
selected cell. Word-style actions toggle bold, italic, inline code,
strikethrough, and highlight around the current word. Word editing adds
duplicate, delete, reverse, and move-left/right actions, plus snake/kebab/
camel/Pascal/CONSTANT naming conversions, and toggles for double quotes, single
quotes, parentheses, brackets, and braces. Occurrence actions select the
next/previous match of the current word and insert its count, the cell's unique
word count, or its most frequent word. Word copy actions produce plain text,
JSON, inline code, or quoted text; cut copies then deletes the word. Word
metrics insert length, letter count, digit count, and upper/lowercase counts.
Paragraph actions duplicate/delete the current paragraph, or reverse/sort/dedupe
all paragraphs in the cell. Paragraph statistics insert the paragraph count,
total/average words, longest paragraph word count, and longest paragraph text.
Paragraph copy actions produce plain text, blockquote, Lua comments, bullets,
JSON, inline code, numbered lines, HTML `<pre>`, or a fenced block;
cut copies then deletes the paragraph. Paragraph arrangement moves the current
paragraph up/down, merges it with the next/previous paragraph, or merges all
paragraphs into one. Paragraph sorting supports length, word count, and
case-insensitive modes in both directions. Paragraph prefix actions convert it
to H1-H5, note/tip/important/warning/caution callouts, blockquote, bullet,
ordered, or task list, or strip Markdown prefixes. Paragraph case actions apply
upper/lower/title/sentence/toggle case to the current paragraph. Paragraph
reflow joins lines, normalizes spaces, splits sentences onto separate lines, and
wraps at 72 or 80 columns. Paragraph style actions toggle bold, italic, inline
code, strikethrough, and highlight around the whole paragraph.

Cell-wide case actions add **Uppercase entire cell**, **Lowercase entire
cell**, **Title-case entire cell**, **Sentence-case entire cell**, and **Toggle
case of entire cell**. They preserve line breaks and are undoable. Line-level
actions trim whitespace and apply upper/lower/title/sentence case to the
current line only. Additional line transforms toggle case, reverse characters,
sort words alphabetically or by length, and remove duplicate words. Markdown
prefix actions convert the current line to H1-H6, a blockquote, a bullet, or a
horizontal rule, or strip Markdown markers to plain text. Existing
heading/quote/list markers are replaced. Line style actions toggle
ordered-list, inline-code, bold, italic, and strikethrough formatting.

Case-insensitive and length/numeric line sorts add **Sort cell lines
case-insensitively**, **Sort cell lines by length**, **Sort cell lines by length
descending**, **Sort cell lines numerically**, and **Sort cell lines numerically
descending**.

Line structure actions add **Duplicate current line above**, **Delete current
line**, **Join current line with previous**, insert **blank lines above or
below**, and copy/cut the current line as plain text, numbered text, a
blockquote, or a Lua comment.

Line cleanup actions add **Sort cell lines ascending**, **Sort cell lines
descending**, **Reverse cell lines**, **Remove duplicate cell lines**, and
**Remove blank cell lines**. They operate on the whole selected cell and are
undoable; sorting is lexicographic and preserves a final newline.

Normalization actions add **Normalize line endings**, **Strip UTF-8 BOM**,
**Ensure final newline**, **Remove final newline**, and **Collapse runs of blank
lines** (three or more newlines become two). Typography actions normalize smart
quotes to ASCII, en/em dashes to `-`, ellipsis to `...`, non-breaking spaces to
regular spaces, and remove zero-width characters.

Indentation actions add **Indent entire cell**, **Outdent entire cell**,
**Remove common cell indentation**, **Remove leading blank lines**, and
**Remove trailing blank lines**. They operate on every non-blank line and leave
the final newline state intact.

## Markdown formatting

In Markdown cells, **Ctrl+B** wraps the word at the caret in `**bold**`,
**Ctrl+I** in `*italic*`, **Ctrl+Shift+M** in backticks, **Ctrl+Shift+H** in
`==highlight==`, and **Ctrl+Shift+X** in `~~strikethrough~~`. Running the same
command again removes the markers. With no word at the caret, the markers are
inserted and the caret is placed between them. The same actions are available
in the command palette; code cells are left unchanged.

**Ctrl+Alt+Q** toggles a blockquote on the current line, **Ctrl+Alt+U** toggles a
bullet list, and **Ctrl+Alt+O** toggles an ordered-list marker. **Ctrl+Alt+H**
cycles the current line through `#`, `##`, `###`, and plain text. **Ctrl+K**
opens a URL prompt and wraps the word at the caret as `[word](url)`, or inserts
`[link](url)` when there is no word. These actions are also in the command
palette.

The palette also adds **Toggle task-list item**, **Insert horizontal rule**,
**Insert fenced code block…** (with a language prompt), **Insert Markdown
table**, and **Insert footnote**. Task-list toggles cycle unchecked, checked,
and no-marker states. With the caret inside a Markdown table, the palette adds
**Insert table row below**, **Insert table column right**, **Delete current
table row**, **Delete current table column**, and **Cycle table column
alignment** (left, center, right, default). Table row actions add **Move table
row up/down**, **Duplicate table row**, and **Sort table rows ascending/descending**
by the current column; header and delimiter rows stay fixed. Column actions add
**Move table column left/right**, **Duplicate table column**, **Delete entire
table**, and **Clear table body rows**. Table utilities add **Copy table as
CSV/TSV**, **Sort table columns ascending/descending** by header text, and
**Normalize table column widths**, padding short rows to the widest row. Table
copies also emit **JSON rows**, **JSON objects keyed by header**, **HTML**, a
**Lua literal**, and a **Markdown bullet list**. Global alignment actions set every
column to left, center, right, default, or advance each column through the
cycle independently. Cleanup actions trim cell whitespace, fill empty headers
with `Column N`, title-case headers, remove empty body rows or columns, sort
rows numerically, reverse body rows, and dedupe rows by all cells or by the
current column. Statistics insertions add the table row count, column count,
numeric sum, numeric average, numeric min/max, non-empty count, unique count,
numeric count, median, and mode for the current column.
Footnotes use the next available number and append the
matching `[^n]: ` definition to the end of the current Markdown cell.

Callout insertion actions add **Insert note/tip/important/warning/caution
callout**, each creating a `> [!TYPE]` block with an editable body line.
Context insertions add **Insert current date**, **Insert current time**,
**Insert ISO timestamp**, **Insert notebook title heading**, and **Insert
notebook title link** (`[[Title]]`). Additional context actions insert the
**UTC date/time/timestamp**, the **notebook filename**, the **current cell
number**, the **current notebook path**, the **save/exports directory paths**,
the **plain notebook title**, the **current cell kind**, and notebook
statistics: total cells, code cells, Markdown cells, source lines, source
characters, output cells, error cells, scene cells, widgets, and tags.
Cursor insertions add the current line number, column, current line text, and
the selected cell's word/line counts. Current-line metrics add the first/last
word, word count, character count, and non-space character count. Heading
insertions add a Markdown table
of contents, a level-prefixed outline, total and per-level heading counts, H1/H2 major-section count, deepest/
shallowest/most-common level, and the first/last heading text. Section actions select its parent, next/previous sibling, first/last child,
start/end, copy, duplicate, delete, or apply
upper/lower/title/sentence/toggle case to the current heading section, or
toggle bold/italic/inline-code/strikethrough/highlight around it, or convert
it to note/tip/important/warning/caution callouts, blockquote, bullet, ordered,
or task list, strip Markdown prefixes, or
copy it as JSON, inline code, numbered lines, HTML `<pre>`, or a fenced block.
Section body actions apply upper/lower/title/sentence/toggle case or toggle
bold/italic/inline-code/strikethrough/highlight, or convert it to note/tip/
important/warning/caution callouts, blockquote, bullet, ordered, or task list,
without changing the heading. Body vocabulary exports copy frequency, top 10, alphabetical, hapax, or JSON
forms. Body paragraph line keeps retain only 1-line, 2-line, 3-5 line, 6-10 line, or
11+ line paragraphs. Body paragraph line removals delete 1-line, 2-line, 3-5 line, 6-10 line, or
11+ line paragraphs. Body paragraph line insertions add 1-line, 2-line, 3-5 line, 6-10 line, or
11+ line paragraphs at the cursor. Body paragraph word band percentage metrics insert percentages for 1-10,
11-25, 26-50, 51-100, and 101+ word paragraphs. Body paragraph word band
count metrics insert counts for 1-10, 11-25,
26-50, 51-100, and 101+ word paragraphs. Body paragraph word band keeps retain only 1-10, 11-25, 26-50, 51-100, or
101+ word paragraphs. Body paragraph word band removals delete 1-10, 11-25, 26-50, 51-100, or
101+ word paragraphs. Body paragraph word band insertions add 1-10, 11-25, 26-50, 51-100, or
101+ word paragraphs at the cursor. Body paragraph sentence band keeps retain only 1-sentence, 2-sentence,
3-5 sentence, 6-10 sentence, or 11+ sentence paragraphs. Body paragraph sentence band removals delete 1-sentence, 2-sentence,
3-5 sentence, 6-10 sentence, or 11+ sentence paragraphs. Body paragraph sentence band percentage metrics insert percentages for
1-sentence, 2-sentence, 3-5 sentence, 6-10 sentence, and 11+ sentence
paragraphs. Body paragraph sentence band count metrics insert counts for 1-sentence,
2-sentence, 3-5 sentence, 6-10 sentence, and 11+ sentence paragraphs. Body paragraph sentence band insertions add 1-sentence, 2-sentence,
3-5 sentence, 6-10 sentence, or 11+ sentence paragraphs at the cursor. Body paragraph length band keeps retain only paragraphs up to 80 characters
and with 81-200, 201-500, 501-1000, or over 1000 characters. Body paragraph length band removals delete paragraphs up to 80 characters and
with 81-200, 201-500, 501-1000, or over 1000 characters. Body paragraph length band percentage metrics insert percentages for paragraphs
up to 80 characters and with 81-200, 201-500, 501-1000, or over 1000
characters. Body paragraph length band count metrics insert counts for paragraphs up to 80
characters and with 81-200, 201-500, 501-1000, or over 1000 characters. Body paragraph length band insertions add paragraphs up to 80 characters or
with 81-200, 201-500, 501-1000, or over 1000 characters at the cursor. Body paragraph length band copies export paragraphs up to 80 characters or
with 81-200, 201-500, 501-1000, or over 1000 characters. Body paragraph sentence band copies export 1-sentence, 2-sentence,
3-5 sentence, 6-10 sentence, or 11+ sentence paragraphs. Body paragraph word band copies export 1-10, 11-25, 26-50, 51-100, or 101+
word paragraphs. Body paragraph line copies export 1-line, 2-line, 3-5 line, 6-10 line, or 11+
line paragraphs. Body paragraph line percentage metrics insert percentages for 1-line, 2-line,
3-5 line, 6-10 line, and 11+ line paragraphs. Body paragraph line count
metrics insert counts for 1-line, 2-line, 3-5 line,
6-10 line, and 11+ line paragraphs. Body ranged word insertions add words from the 1-2, 3-4, 5-6, 7-10, or 11+
character bands at the cursor. Body ranged word copies export words in the 1-2, 3-4, 5-6, 7-10, or 11+
character bands. Body word length band keeps retain only words with 1-2, 3-4, 5-6, 7-10, or
11+ characters in place. Body word length band removals delete words with 1-2, 3-4, 5-6, 7-10, or
11+ characters in place. Body word length count metrics insert word counts in the 1-2, 3-4, 5-6,
7-10, or 11+ character buckets. Body word length percentage metrics insert 1-2, 3-4, 5-6, 7-10, or 11+
character word percentages. Body word length insertions add words from the up to 3, 4-6, 7-10, 11-15, or
over 15 character buckets at the cursor. Body word length copies export words in the up to 3, 4-6, 7-10, 11-15, or
over 15 character buckets. Body line length keeps retain only nonblank lines from the up to 20, 21-40,
41-80, 81-120, or over 120 character bucket. Body line length removals delete nonblank lines from the up to 20, 21-40,
41-80, 81-120, or over 120 character buckets. Body line length insertions add nonblank lines from the up to 20, 21-40,
41-80, 81-120, or over 120 character buckets at the cursor. Body line word band keeps retain only 1-3, 4-6, 7-10, 11-15, or 16+
word lines. Body line word band removals delete 1-3, 4-6, 7-10, 11-15, or 16+ word
lines. Body line word band percentage metrics insert percentages for 1-3, 4-6,
7-10, 11-15, and 16+ word lines. Body line word band count metrics insert counts for 1-3, 4-6, 7-10,
11-15, and 16+ word lines. Body punctuation line keeps retain only lines ending with a period, question
mark, exclamation mark, colon, or semicolon. Body punctuation line removals delete lines ending with a period, question
mark, exclamation mark, colon, or semicolon. Body punctuation line percentage metrics insert percentages of nonblank lines
ending with a period, question mark, exclamation mark, colon, or semicolon. Body punctuation line count metrics insert counts for lines ending with a
period, question mark, exclamation mark, colon, or semicolon. Body punctuation line insertions add lines ending with a period, question
mark, exclamation mark, colon, or semicolon at the cursor. Body marker line keeps retain only lines containing TODO, FIXME, NOTE,
WARNING, or HACK markers as whole words, case-insensitively. Body marker line removals delete lines containing TODO, FIXME, NOTE,
WARNING, or HACK markers as whole words, case-insensitively. Body marker line percentage metrics insert percentages of nonblank lines
containing TODO, FIXME, NOTE, WARNING, or HACK markers as whole words,
case-insensitively. Body marker line count metrics insert line counts containing TODO, FIXME, NOTE,
WARNING, or HACK markers as whole words, case-insensitively. Body inline markup line keeps retain only lines containing Markdown links, wiki
links, tags, inline code, or emphasis. Body word case count metrics insert counts for uppercase, lowercase,
capitalized, mixed-case, and numeric words. Body heading level line copies export H1, H2, H3, H4, or H5+ heading lines
from the section body. Body list line keeps retain only lines using dash, asterisk, plus,
ordered-dot, or ordered-paren list markers. Body list line removals delete lines using dash, asterisk, plus,
ordered-dot, or ordered-paren list markers. Body list line percentage metrics insert percentages of nonblank lines using
dash, asterisk, plus, ordered-dot, or ordered-paren list markers. Body list line count metrics insert counts for lines using dash, asterisk,
plus, ordered-dot, or ordered-paren list markers. Body list line insertions add lines using dash, asterisk, plus, ordered-dot,
or ordered-paren list markers at the cursor. Body list line copies export lines using dash, asterisk, plus, ordered-dot, or
ordered-paren list markers. Body sentence ending keeps retain only sentences ending with a period, ellipsis,
question mark, exclamation mark, or mixed `?!`/`!?` punctuation. Body sentence ending removals delete sentences ending with a period, ellipsis,
question mark, exclamation mark, or mixed `?!`/`!?` punctuation. Body sentence ending percentage metrics insert percentages of sentences ending
with a period, ellipsis, question mark, exclamation mark, or mixed punctuation. Body sentence ending count metrics insert counts for sentences ending with a
period, ellipsis, question mark, exclamation mark, or mixed `?!`/`!?` punctuation. Body sentence ending insertions add sentences ending with a period, ellipsis,
question mark, exclamation mark, or mixed `?!`/`!?` punctuation at the cursor. Body sentence ending copies export sentences ending with a period, ellipsis,
question mark, exclamation mark, or mixed `?!`/`!?` punctuation. Body URL line keeps retain only lines containing HTTP, HTTPS, FTP, mailto, or
file URL schemes. Body URL line removals delete lines containing HTTP, HTTPS, FTP, mailto, or
file URL schemes. Body URL line percentage metrics insert percentages of nonblank lines containing
HTTP, HTTPS, FTP, mailto, or file URL schemes. Body URL line count metrics insert counts for lines containing HTTP, HTTPS,
FTP, mailto, or file URL schemes, case-insensitively. Body URL line insertions add lines containing HTTP, HTTPS, FTP, mailto, or
file URL schemes at the cursor, case-insensitively. Body URL line copies export lines containing HTTP, HTTPS, FTP, mailto, or
file URL schemes, case-insensitively. Body whitespace line keeps retain only indented, trailing-whitespace, tab,
double-space, or whitespace-only lines. Body whitespace line removals delete indented, trailing-whitespace, tab,
double-space, or whitespace-only lines from the section body. Body whitespace line percentage metrics insert percentages of all lines that are
indented, trailing-whitespace, tab, double-space, or whitespace-only. Body whitespace line count metrics insert counts for indented,
trailing-whitespace, tab, double-space, or whitespace-only lines. Body whitespace line insertions add indented, trailing-whitespace, tab,
double-space, or whitespace-only lines at the cursor. Body whitespace line copies export indented, trailing-whitespace, tab,
double-space, or whitespace-only lines from the section body. Body symbol word keeps retain only hyphenated, underscored, apostrophe, dotted,
or slashed words from the section body. Body symbol word removals delete hyphenated, underscored, apostrophe, dotted,
or slashed words from the section body. Body symbol word percentage metrics insert percentages of words that are
hyphenated, underscored, apostrophe, dotted, or slashed. Body symbol word count metrics insert counts for hyphenated, underscored,
apostrophe, dotted, and slashed words. Body symbol word insertions add hyphenated, underscored, apostrophe, dotted, or
slashed words at the cursor. Body symbol word copies export hyphenated, underscored, apostrophe, dotted, or
slashed words from the section body. Body word case keeps retain only uppercase, lowercase, capitalized, mixed-case,
or numeric words from the section body. Body word case removals delete uppercase, lowercase, capitalized, mixed-case,
or numeric words from the section body. Body word case percentage metrics insert percentages for uppercase, lowercase,
mixed-case, alphabetic, and digit-only words. Body word case insertions add uppercase, lowercase, capitalized, mixed-case, or
numeric words at the cursor. Body word case copies export uppercase, lowercase, capitalized, mixed-case, or
numeric words from the section body. Body inline markup line removals delete lines containing Markdown links, wiki
links, tags, inline code, or emphasis. Body inline markup line percentage metrics insert percentages of nonblank lines
containing Markdown links, wiki links, tags, inline code, or emphasis. Body inline markup line count metrics insert counts for lines containing
Markdown links, wiki links, tags, inline code, or emphasis. Body inline markup line insertions add lines containing Markdown links, wiki
links, tags, inline code, or emphasis at the cursor. Body inline markup line copies export lines containing Markdown links, wiki
links, tags, inline code, or emphasis. Body marker line insertions add lines containing TODO, FIXME, NOTE, WARNING,
or HACK markers as whole words at the cursor, case-insensitively. Body marker line copies export lines containing TODO, FIXME, NOTE, WARNING,
or HACK markers as whole words, case-insensitively. Body punctuation line copies export lines ending with a period, question mark,
exclamation mark, colon, or semicolon. Body line word band insertions add 1-3, 4-6, 7-10, 11-15, or 16+ word
lines at the cursor. Body line word band copies export 1-3, 4-6, 7-10, 11-15, or 16+ word lines.
Body line length
copies export nonblank lines in the up to 20, 21-40, 41-80,
81-120, or over 120 character buckets. Body line length count metrics insert nonblank line counts in the up to 20,
21-40, 41-80, 81-120, or over 120 character buckets. Body line length
percentage metrics insert buckets up to 20, 21-40, 41-80,
81-120, and over 120 characters. Body markup line keeps retain only heading, list, quote, code fence, or table
lines in place. Body markup line removals delete heading, list, quote, code fence, or table
lines in place. Body markup line insertions add heading, list, quote, code fence, or table
lines at the cursor. Body markup line copies export heading, list, quote, code fence, or table
lines. Body markup line percentage metrics insert heading, list, quote, code fence,
or table line percentages. Body word percentage metrics insert hapax, long, short, capitalized, or numeric
word percentages. Body case insertions add the body in uppercase, lowercase, title, sentence, or
toggle case at the cursor. Body case copies export the body in uppercase, lowercase, title, sentence, or
toggle case. Body word slice insertions add the first 10, 25, or 50 words or the last 10 or
25 words at the cursor. Body word slice copies export the first 10, 25, or 50 words or the last 10 or
25 words. Body sentence slice insertions add the first 3, 5, or 10 sentences or the last
5 or 10 sentences at the cursor. Body sentence word band keeps retain only 1-5, 6-10, 11-20, 21-40, or 41+
word sentences. Body sentence word band removals delete 1-5, 6-10, 11-20, 21-40, or 41+ word
sentences. Body sentence word band count metrics insert counts for 1-5, 6-10, 11-20,
21-40, and 41+ word sentences. Body sentence word band percentage metrics insert percentages for 1-5, 6-10,
11-20, 21-40, and 41+ word sentences. Body sentence word band insertions add 1-5, 6-10, 11-20, 21-40, or 41+ word
sentences at the cursor. Body sentence length band keeps retain only sentences up to 40 characters and
with 41-80, 81-120, 121-200, or over 200 characters. Body sentence length band removals delete sentences up to 40 characters and
with 41-80, 81-120, 121-200, or over 200 characters. Body sentence length band percentage metrics insert percentages for sentences
up to 40 characters and with 41-80, 81-120, 121-200, or over 200 characters. Body sentence length band count metrics insert counts for sentences up to 40
characters and with 41-80, 81-120, 121-200, or over 200 characters. Body sentence length band insertions add sentences up to 40 characters or with
41-80, 81-120, 121-200, or over 200 characters at the cursor. Body sentence length band copies export sentences up to 40 characters or
with 41-80, 81-120, 121-200, or over 200 characters. Body sentence word band copies export 1-5, 6-10, 11-20, 21-40, or 41+ word
sentences. Body sentence slice copies export the first 3, 5, or 10 sentences or the last
5 or 10 sentences. Body paragraph slice insertions add the first paragraph or the first/last 3 or
5 paragraph blocks at the cursor. Body paragraph slice copies export the first paragraph or the first/last 3 or 5
paragraph blocks. Body line slice insertions add the first or last 3, 5, or 10 lines at the
cursor. Body line slice copies export the first or last 3, 5, or 10 lines. Body
numbering strips remove colon, dot, parenthesized, pipe, or any recognized
line-number prefixes. Body numbering edits prefix the current section body lines with line numbers.
Body numbered-line insertions add numbered copies at the cursor. Body
numbered-line copies add line numbers, zero-padded or right-aligned
numbers, nonblank line numbers, or renumbered nonblank lines. Body summary YAML
insertions add overview, line, vocabulary, sentence, or
paragraph summaries as YAML at the cursor. Body summary YAML copies export overview, line, vocabulary, sentence, or
paragraph summaries as YAML scalars. Body summary HTML insertions add overview, line, vocabulary, sentence, or
paragraph summaries as HTML definition lists at the cursor. Body summary HTML
copies export overview, line, vocabulary, sentence, or
paragraph summaries as HTML definition lists. Body summary TSV insertions add overview, line, vocabulary, sentence, or
paragraph summaries as TSV at the cursor. Body summary TSV copies export overview, line, vocabulary, sentence, or
paragraph summaries as TSV. Body summary CSV insertions add overview, line, vocabulary, sentence, or
paragraph summaries as CSV at the cursor. Body summary CSV copies export overview, line, vocabulary, sentence, or
paragraph summaries as CSV. Body summary table insertions add overview, line, vocabulary, sentence, or
paragraph summaries as Markdown tables at the cursor. Body summary table copies
export overview, line, vocabulary, sentence, or
paragraph summaries as Markdown tables. Body summary JSON insertions add overview, line, vocabulary, sentence, or
paragraph summaries as JSON at the cursor. Body summary JSON copies export overview, line, vocabulary, sentence, or
paragraph summaries as JSON. Body summary insertions add overview, line, vocabulary, sentence, or paragraph
summaries at the cursor. Body summary copies produce overview, line, vocabulary, sentence, or paragraph
summaries. Body text cleanup actions capitalize sentences, add a final period, fix spaces around
punctuation, or trim line endings. Body special-line metrics insert first/last blank line and first indented,
trailing-whitespace, or tab line numbers. Body line percentage metrics insert blank, nonblank, indented, trailing-space, or
tab-line percentages. Body blank-line actions trim leading blanks, collapse consecutive blanks, remove
blanks, or add/remove the separator after the heading. Body indentation actions indent/outdent by two spaces, trim leading/trailing
whitespace, or expand tabs. Body indentation metrics insert first, last, shortest, longest, or average
indentation for nonblank lines. Body line number metrics insert line numbers for the first, last, shortest,
longest, or middle nonblank line. Body paragraph column metrics insert starting columns for the first, last,
shortest, longest, or middle paragraph. Body sentence column metrics insert starting columns for the first, last,
shortest, longest, or middle sentence. Body sentence line metrics insert starting lines for the first, last, shortest,
longest, or middle sentence. Body paragraph line metrics insert starting lines for the first, last, shortest,
longest, or middle paragraph. Body word column metrics insert the first column containing the first, last,
longest, shortest, or most common word. Body word line metrics insert the first line containing the first, last, longest,
shortest, or most common word. Body word frequency band keeps retain only unique words occurring 2, 3-5,
6-10, 11-20, or 21+ times in place. Body word frequency band removals delete unique words occurring 2, 3-5,
6-10, 11-20, or 21+ times in place. Body word frequency band insertions add alphabetically sorted unique words
occurring 2, 3-5, 6-10, 11-20, or 21+ times at the cursor. Body word frequency band copies export alphabetically sorted unique words
occurring 2, 3-5, 6-10, 11-20, or 21+ times. Body word frequency band percentage metrics insert unique-word percentages for
words occurring 2, 3-5, 6-10, 11-20, or 21+ times. Body word frequency band count metrics insert unique-word counts for words
occurring 2, 3-5, 6-10, 11-20, or 21+ times. Body word occurrence metrics insert counts for the first, last, longest,
shortest, or most common word. Body line copies extract the first, last, shortest, longest, or middle nonblank
line. Body paragraph copies extract the first, last, shortest, longest, or middle
paragraph. Body sentence copies extract the first, last, shortest, longest, or middle
sentence. Body word copies extract the first, last, longest, shortest, or most common
word. Body paragraph exports copy all, numbered, unique, long, or word-counted
paragraphs. Body sentence exports copy all, numbered, unique, long, or word-counted
sentences. Body copy formats produce JSON, inline code, numbered lines, HTML `<pre>`, or a
fenced block. Body reflow joins lines, normalizes spaces, splits sentences, or wraps at 60,
70, 72, 80, 90, 100, or 120 columns. Body line actions sort alphabetically or reverse alphabetically, reverse, sort
by length or length descending, sort by word count or descending word count,
sort by indentation, dedupe, or number the nonblank lines. Body markup exports copy Markdown links, wiki links, tags, code blocks, or
table rows. Body metrics insert Markdown-link, wiki-link, tag, code-fence, table-row,
character, word, line, paragraph, heading, unique-word, longest-line,
average-word-length, sentence, reading-time, second/least-common-word, hapax,
longest/shortest/average-line, blank/nonblank-line, longest-line-text,
longest/shortest/average-paragraph, longest-paragraph-text,
paragraphs-per-heading, longest/shortest-sentence, longest-sentence-text,
sentences-per-paragraph,
long-sentence, or longest/shortest word-length values for the body alone. Body strip actions remove Markdown links,
wiki-link brackets, tags, emphasis markers, or inline-code backticks. Section arrange actions sort body paragraphs alphabetically or reverse
alphabetically, by length or length descending, by word count or descending
word count, or by line count or descending line count; reverse them; or remove
duplicates. Section strip actions remove Markdown links, wiki-link brackets, tags,
emphasis markers, or inline-code backticks. Section markup exports copy Markdown links, wiki links, tags, code blocks, or
table rows. Section vocabulary exports copy frequency, top 10, alphabetical, hapax, or JSON
forms. Section metrics insert Markdown-link, wiki-link, tag, code-fence, table-row,
character, word, line, paragraph, heading, unique-word,
longest/shortest/average-line, blank/nonblank-line, longest-line-text,
average-word-length, longest/shortest/average-paragraph, longest-paragraph-text,
paragraphs-per-heading, longest/shortest-sentence, longest-sentence-text,
sentences-per-paragraph, long-sentence, sentence, estimated reading-time, longest/
shortest word, average sentence length, type-token ratio, most/second/least
common word, hapax count, or longest/shortest word-length values. Current-heading actions insert the heading trail, text, level, parent text, anchor id, Markdown
link, wiki link, or reference definition, and copy the anchor, Markdown link, wiki link, reference definition, heading
trail, heading text, or parent heading text. Wiki-link insertions add unique links as a bullet list, inline,
the link count, and the first/last link. Tag insertions add tags as a bullet
list, inline, a frequency list with counts, and the first/last tag. Task
summaries insert total, completed, open, completion percentage, and a
`done/total (percent)` line.
List editing adds **Indent/outdent list item**, **Convert list item to
ordered/bullet**, and **Renumber ordered list in cell**; renumbering restarts at
1 for each indentation level and preserves `.` versus `)` markers.

## Interactive task lists

In the live Markdown preview, clicking the `[x]` or `[ ]` marker of a task-list
item toggles that item in the cell source as one undoable edit. The rest of the
line, indentation, and list marker are preserved. The browser front-end also
renders those task checkboxes as live controls and saves the toggled source;
the static HTML export remains read-only with disabled checkboxes.

Line-level actions convert the current line to an **open/completed task**,
remove its checkbox, or insert an **open/completed task line below**.

The palette also exposes cell-level actions **Check all task items**, **Uncheck
all task items**, **Toggle all task items**, **Convert task items to bullets**,
and **Convert bullets to task items**. They affect every matching list line in
the selected Markdown cell as one undoable edit.

## Nested blockquotes

Consecutive Markdown quote lines retain their nesting depth. The live preview
indents deeper quotes with `│`, while the static export and browser front-end
emit nested `<blockquote>` elements; depth-one quotes keep the existing
one-paragraph-per-line layout.

## Callouts

A blockquote starting with `[!NOTE]`, `[!TIP]`, `[!IMPORTANT]`, `[!WARNING]`,
or `[!CAUTION]` becomes a callout. The title is normalized (`[!WARNING]` renders
as **Warning**), the remaining quoted lines keep their normal inline formatting,
and unknown types stay ordinary blockquotes. The live preview marks the title
with `▌`; the static export and browser emit
`<div class="callout callout-warning">` with matching title/body styles.

## Definition lists

A term line followed by a `: definition` line becomes a definition list. The
static export and browser emit `<dl>` with `<dt>`/`<dd>` pairs; the live preview
shows the definition indented after an em dash. Consecutive term/definition
pairs share one list, and a blank line starts normal content again.

## Links

Wiki links such as `[[Notebook Title]]` are previewed without brackets. Click a
rendered wiki link in the preview to switch to that notebook tab. The command palette lists other tabs as **Switch to** entries and marks tabs that link to the current notebook as **Backlink**. Press **F1** to open it; recently used commands float to the top, and PgUp/PgDn plus Home/End page through long lists.

The Neovim process is kept warm after F10/F9/F5, so reopening a cell or switching with Alt+J/K does not pay startup cost again. The process is destroyed when the app quits.

## Tags

Markdown `#tags` are indexed across open notebooks in the command palette; selecting one opens notebook-wide search for that tag. Press **Ctrl+T** for a tag-index overlay that shows every tag with its total use count and a clickable chip for each notebook that contains it, including that notebook's per-tag count (up to three chips, then `+N more`). The overlay has a type-to-filter field; matching is a case-insensitive substring over tag names, Up/Down move the highlight, PageUp/PageDown page through longer lists, Home/End jump to the ends, and Enter opens the selected tag. Click a chip to jump straight to that notebook and search for `#tag`, or click the tag row to use the current notebook when it has the tag and the first matching notebook otherwise; `Esc` closes the overlay.

Tag scanning only reads Markdown prose. Tags inside fenced code blocks, inline code spans, URL fragments, and hex colors such as `#fff`, `#cafe`, or `#1a2b3c` are ignored; tags in headings, lists, and parentheses are counted.

## Execution timing

Every code-cell run records its kernel execution time. The timing stays hidden by default, so the cell layout and committed visual baselines do not change; press **Ctrl+Shift+E** or choose **Toggle execution timing** in the command palette to show a compact duration next to the cell index. Timings are live session data and are not persisted in `.luanb` files. The status bar always reports the duration of the run that just finished, and **Expand all long outputs** / **Collapse all long outputs** in the palette change every output longer than six lines as one undoable edit. **Run all code cells** ends with the summed timed duration (for example, `all code cells finished in 1.24 s (6 timed)`).

Neovim completion uses external popupmenu events rendered over the grid. Held Backspace, Delete, arrow, Home/End, and PageUp/PageDown keys repeat. F10 applies changes to the notebook model; F6 writes the `.luanb` file.

## Long output

Text output is capped at six visible lines by default. A cell with more than
six lines gets a compact header showing the total line count and a **show all**
control; click the header or press **Ctrl+Shift+O** (or use **Toggle long cell
output** in the command palette) to expand it in place. The `output_expanded`
flag is stored per cell in the `.luanb` file, so a deliberately expanded log
survives save/load; short output never grows a header.

## Notebook statistics

Press **Ctrl+Shift+I** or choose **Notebook statistics** in the command palette
for a read-only overview of the active notebook: cell counts, source lines split
by kind, prose words, headings, wiki links, tags, text outputs, figures,
widgets, errors, timed execution total, and kernel name. The overlay is a
snapshot taken when it opens; `Esc`, **Ctrl+Shift+I**, or a click closes it. It
does not change the notebook or any cell layout.

## Autosave and recovery

While a notebook is dirty, the app writes a crash-recovery copy every 20 seconds under the app save directory (`autosaves/`). The command palette action **Recover autosaved notebook** opens that copy as a new tab. A successful F6 save removes the recovery copy.

## Session restore

Notebook paths opened during a session are recorded in `session.json`. On the next launch, they are reopened automatically unless command-line paths were supplied. Use the command palette action **Clear restored session** to forget them.

## Recent notebooks

Successfully opened paths are kept in `recent.json` (latest ten). They appear as **Recent:** entries in the command palette; **Clear recent notebooks** removes them.

## Text and code export

The palette can copy the whole notebook as Markdown or standalone HTML, copy
all code cells as a Lua source, export a plain-text rendering with cell
boundaries and outputs, or write all code cells to `exports/<name>.lua`. Text
exports go to `exports/<name>.txt`; HTML and Markdown exports keep their
existing paths. Clipboard actions report when the clipboard is unavailable.

Cell copy formats add **Copy cell as fenced block**, **Copy cell as
blockquote**, **Copy cell as Lua comment**, **Copy cell as bullet list**, and
**Copy cell source with output**. Fenced code cells use `lua`; Markdown cells
use `markdown`. Additional copies produce **numbered lines**, a **JSON
string**, an **HTML `<pre>` block**, **inline code**, or text with
leading/trailing blank lines **trimmed**.

The output actions add **Copy all notebook outputs**, **Export selected output
as text**, **Export all outputs as text**, **Copy selected scene JSON**, and
**Export selected scene JSON**. Output text files go to
`exports/<name>-outputs.txt` or `exports/<name>-cell-N.txt`; scene files go to
`exports/<name>-cell-N.json`. Copied scene JSON is truncated at the same limit
used by the preview, while exported scene JSON keeps the full serialization.

## Paths and Save As

The palette adds **Copy current notebook path**, **Copy save directory path**,
**Copy exports directory path**, **Open notebook by path…**, and **Save notebook
as…**. The open prompt accepts external `.luanb` paths and reuses an already
open tab when the path matches. Save As writes through the normal notebook
format, updates the tab title/path, refreshes the recent list, and saves the
session.

## HTML export

Exports are self-contained HTML with no external assets. The document has viewport and description metadata, a dark-mode-aware stylesheet, a print stylesheet, a sticky table of contents with unique heading anchors, per-heading and per-cell permalinks, a figures section, styled outputs and errors, and a closing backlinks list computed from `[[wiki links]]` across the open notebooks. Code cells and fenced Markdown blocks render with a language badge, CSS line numbers, and a **Copy** button that copies the source without the numbers; without JavaScript the button is hidden and every block stays readable. Markdown thematic breaks render as rules, `~~text~~` renders as strikethrough, `==text==` renders as `<mark>`, bare `http(s)://` URLs become links, backslash-escaped punctuation stays literal, and ordered lists keep their first number in the generated `<ol start="…">`. Pipe tables become `<table class="markdown-table">` with `align-left`/`align-center`/`align-right` cells, nested lists keep their hierarchy, italic emphasis renders as `<em>`, and consecutive blockquote lines share one `<blockquote>`.

A small inline script adds reader-facing full-text search and a cell-kind filter. Search is case-insensitive, whitespace-separated terms are combined with AND, `/` focuses the box, Escape clears it, and the table of contents hides links to filtered-out cells. `?q=term` and `?kind=figures` prefill the controls for shareable filtered links. Without JavaScript the controls are hidden and the full document remains readable.

Code-cell scene outputs become `<figure>` placeholders with a deterministic inline SVG preview (Cartesian line, scatter, bar, and histogram; polar line, scatter, bar, heatmap, contour, quiver, and streamplot; plus `cube` and `grid`), a caption with series/point counts, and a collapsible JSON scene dump. Polar previews honour zero/direction/`rmax`, the supplied theta/r ticks, quiver scale/pivot/normalization and arrow decimation, and streamplot step/periodicity/cap metadata. The live viewport renders the same polar IR; both backends use `notebook/polar.lua` for rmax resolution, projection, tick fallbacks, sampling caps, label limits, bar wedges, heatmap/contour geometry, quiver arrows, and streamplot polylines and heads. Interactive widgets are listed but not exported. The static preview is a sketch of the scene, not a raster of the live renderer. See [docs/export.md](docs/export.md) for the document shape, search semantics, Markdown subset, safety rules, and determinism guarantees.

From a source checkout, `luajit tools/export.lua INPUT.luanb OUTPUT.html` exports without opening the app (use `-` for stdout and extra `.luanb` arguments for backlinks). `./scripts/export-qa.sh` builds a fixture, verifies `?q=`/`?kind=` filtering plus task lists, definition lists, rules, strikethrough, ordered-list starts, heading permalinks, and copy controls in headless Chromium, and captures light/dark/narrow screenshots under `/tmp`. `./scripts/polar-qa.sh` does the corresponding live app check for a polar scene.

## Link graph

Press **Ctrl+G** for an overlay of the current notebook’s outgoing `[[wiki links]]` and incoming backlinks. Click a title to open it, or Esc to close.
