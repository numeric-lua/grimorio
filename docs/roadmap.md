# grimorio status

## Working

- LÖVR notebook shell with tabs, scrolling, 3D viewports, save/load.
- LuaJIT thread kernels and an experimental POSIX process-kernel backend.
- Process CPU/memory limits and timeout recovery.
- luaplotlib scene rendering, including live Cartesian and polar
  line/scatter/bar/hist scenes, polar heatmaps with colourbars and bounded
  block sampling for large fields, polar contour isolines, polar quiver
  arrows with shared scale/pivot/decimation geometry, and polar streamplot
  paths with mid-line arrow heads, circular-frame clipping, dashed/dotted/`none`
  strokes, and source/visible export attributes.
- Built-in molecule renderer for `chem.scene` tables: sphere/cylinder atoms and
  bonds with ball-and-stick, licorice, spacefill, and line radii, double-sided
  cartoon ribbon meshes with a cylinder fallback, translucent surface meshes,
  and orbit/zoom/camera-reset controls.
- Browser front-end with local Canvas rendering for Cartesian
  line/scatter/bar/hist and polar
  line/scatter/bar/heatmap/contour/quiver/streamplot scenes, shared polar
  parity fixtures, and a headless Chromium pixel check.
- Extension manifests, discovery, hot reload, browser, local user extensions,
  and a restricted Lua environment.
- Kernel widgets, editable multiline text, callbacks, persistence, live
  shader widgets (Star Nest preset), and expandable long text output.
- Syntax highlighting, static diagnostics, completion, hover, go-to-definition,
  workspace rename, literal or Lua-pattern find/replace with case and
  whole-word options, a current-cell scope, and a cross-notebook search
  overlay with per-tab result jumps, paged result rows, and cell-kind filters.
  Command palette, tag index, heading outline, and filetree rows also page
  cleanly, and recently used palette commands float to the top. Execution
  includes Shift+Enter run-next, Alt+Enter run-and-insert, clear-and-rerun,
  restart-and-clear, and a stoppable run-all queue. Notebook identity covers
  named creation, folder moves, duplication, title renaming, and revealing the
  active file through expanded ancestors. Markdown editing includes bold,
  italic, inline code, highlight, strikethrough, blockquote, list, heading,
  link, task-list (including bulk state conversion), rule, code-fence, table,
  footnote, callout, date/time/title/UTC/filename/cell-number/path/kind/
  statistics/content-statistics insertion, list indent/style/renumbering,
  cell-format copying (numbered/JSON/HTML/inline/trimmed), table
  cleanup/numeric-sort/reverse/dedupe/statistics/median/mode, and
  table
  row/column/alignment actions, including
  row/column move/duplicate/sort, table delete/body clearing, CSV/TSV/JSON/
  HTML/Lua/list copies, column sorting, width normalization, and global
  left/center/right/default/cycle alignment. Cell editing
  adds split/join, edge moves, code-cell jumps, cell-edge selection, and error
  navigation, plus jumps to cells with output, scenes, widgets, Markdown,
  long outputs, or active runs. Text cleanup covers word
  cell/word case, trailing whitespace, tab conversion, line-ending/BOM/final-
  newline/blank-run/typography normalization, line sorting (case/length/
  numeric)/reversal, dedupe, cell split/join by cursor/heading/rule/block,
  cursor-position/cell/line metrics, heading-level
  statistics/navigation/current-heading/links/copies/sections/relations/case/
  styles/
  prefixes/callouts/copy-formats/stats/metrics/markup-stats/body-case/
  body-styles/body-callouts/body-prefixes/body-strips/body-metrics/body-markup/
  body-markup-exports/body-analysis/body-vocabulary/body-word-ranking/body-lines/
  body-sentences/body-paragraphs/body-line-arrange/body-line-orderings/
  body-reflow/body-formats/
  body-wrap-widths/
  body-sentence-exports/body-paragraph-exports/body-word-copies/
  body-sentence-copies/body-paragraph-copies/body-line-copies/
  body-word-occurrences/body-word-frequency-band-counts/body-word-frequency-band-percentages/body-word-frequency-band-copies/body-word-frequency-band-inserts/body-word-frequency-band-keeps/body-word-frequency-band-removals/body-word-lines/body-word-columns/body-paragraph-lines/
  body-sentence-lines/body-sentence-columns/body-paragraph-columns/
  body-line-numbers/body-indentation/body-indent-edits/body-blanks/
  body-line-percentages/body-special-lines/body-text-cleanup/body-summaries/
  body-summary-inserts/body-summary-json/body-summary-json-inserts/
  body-summary-tables/body-summary-table-inserts/body-summary-csv/
  body-summary-csv-inserts/body-summary-tsv/body-summary-tsv-inserts/
  body-summary-html/body-summary-html-inserts/body-summary-yaml/
  body-summary-yaml-inserts/body-numbered-copies/body-numbered-inserts/
  body-numbering-edits/body-number-strips/body-line-slices/
  body-line-slice-inserts/body-paragraph-slices/body-paragraph-slice-inserts/
  body-sentence-slices/body-sentence-slice-inserts/body-sentence-word-band-copies/body-sentence-length-band-copies/body-sentence-length-band-counts/body-sentence-length-band-percentages/body-sentence-length-band-keeps/body-sentence-length-band-removals/body-sentence-length-band-inserts/
  body-sentence-word-band-inserts/body-sentence-word-band-keeps/body-sentence-word-band-removals/body-sentence-word-band-counts/body-sentence-word-band-percentages/body-word-slices/
  body-word-slice-inserts/body-case-copies/body-case-inserts/
  body-word-percentages/body-markup-percentages/body-markup-line-copies/
  body-markup-line-inserts/body-markup-line-removals/body-markup-line-keeps/
  body-line-length-percentages/body-line-length-counts/body-line-length-copies/body-line-word-band-copies/body-line-word-band-counts/body-line-word-band-percentages/body-line-word-band-keeps/body-line-word-band-removals/body-line-word-band-inserts/body-punctuation-line-copies/body-marker-line-copies/body-inline-markup-line-copies/body-inline-markup-line-counts/body-inline-markup-line-percentages/body-inline-markup-line-keeps/body-inline-markup-line-removals/body-word-case-copies/body-word-case-counts/body-word-case-percentages/body-word-case-keeps/body-symbol-word-copies/body-whitespace-line-copies/body-whitespace-line-counts/body-whitespace-line-percentages/body-whitespace-line-keeps/body-url-line-copies/body-url-line-counts/body-url-line-percentages/body-url-line-keeps/body-sentence-ending-copies/body-sentence-ending-counts/body-sentence-ending-percentages/body-sentence-ending-keeps/body-list-line-copies/body-list-line-counts/body-list-line-percentages/body-list-line-keeps/body-heading-level-line-copies/body-list-line-removals/body-list-line-inserts/body-sentence-ending-removals/body-sentence-ending-inserts/body-url-line-removals/body-url-line-inserts/body-whitespace-line-removals/body-whitespace-line-inserts/body-symbol-word-counts/body-symbol-word-percentages/body-symbol-word-keeps/body-symbol-word-removals/body-symbol-word-inserts/body-word-case-removals/body-word-case-inserts/body-inline-markup-line-inserts/body-marker-line-counts/body-marker-line-percentages/body-marker-line-keeps/body-marker-line-removals/body-marker-line-inserts/body-punctuation-line-counts/body-punctuation-line-percentages/body-punctuation-line-keeps/body-punctuation-line-removals/body-punctuation-line-inserts/body-line-length-inserts/
  body-line-length-removals/body-line-length-keeps/body-word-length-copies/
  body-word-length-inserts/body-word-length-counts/body-word-length-percentages/
  body-word-length-band-keeps/body-word-length-band-removals/
  body-ranged-word-copies/body-ranged-word-inserts/body-paragraph-line-counts/
  body-paragraph-line-percentages/body-paragraph-line-copies/body-paragraph-line-inserts/
  body-paragraph-line-removals/body-paragraph-line-keeps/body-paragraph-word-band-copies/
  body-paragraph-word-band-inserts/body-paragraph-word-band-keeps/body-paragraph-word-band-removals/
  body-paragraph-word-band-counts/body-paragraph-word-band-percentages/
  body-paragraph-length-band-copies/body-paragraph-length-band-counts/body-paragraph-length-band-percentages/body-paragraph-length-band-keeps/body-paragraph-length-band-removals/body-paragraph-length-band-inserts/body-paragraph-sentence-band-copies/body-paragraph-sentence-band-counts/body-paragraph-sentence-band-percentages/body-paragraph-sentence-band-keeps/body-paragraph-sentence-band-removals/body-paragraph-sentence-band-inserts/
  arrange/section-orderings/
  markup-strips/
  markup-exports/
  line-stats/
  paragraph-stats/
  sentence-stats/
  vocabulary/
  word-ranking/exports,
  cursor motion across
  cells/lines/paragraphs/words/sentences/links, word
  styles/editing/naming/wrapping/occurrences/copy/metrics/paragraph
  editing/statistics/copy/formats/arrangement/sorting/headings/callouts/
  prefixes/
  case/reflow/
  styles,
  heading TOC/outline,
  wiki-link/tag/task
  summaries, task-item navigation, line-level task editing, structural line
  editing, line copy/cut formats, and line-case/word/prefix/style/plain-text
  cleanup,
  blank-line removal, and cell indentation/blank-boundary cleanup. Clipboard/export covers
  Markdown, HTML, plain text, code-only Lua, outputs, and scene JSON. Path
  actions cover copy/open/save-as.
- GitHub-style Markdown pipe tables, nested lists, italic emphasis, grouped
  blockquotes, highlight, bare-URL autolinks, backslash escapes, and numbered
  footnotes with endnote backlinks across the preview, static export, and
  browser front-end.
- Notebook workflow commands: restart-and-run-all, run selected-and-below,
  copy cell source/output, paste the clipboard, clear the selected output,
  reopen the last closed tab, close other clean tabs, go to a cell number,
  duplicate a cell, run selected-and-above, save all notebooks, restart all
  kernels, expand/collapse all long outputs, move the selected cell with
  Alt+Up/Down, heading navigation, collapse/expand all headings, and a
  type-to-filter outline. Line editing covers comment toggle, line move,
  duplicate, indent/outdent, word movement/deletion, line joining, cell
  bounds, and go-to-line.
- Clickable Markdown task-list markers in the live preview and nested
  blockquotes and GitHub-style callouts across the preview, static export,
  and browser front-end; clickable browser task checkboxes, definition lists
  across all three Markdown surfaces, browser code-block badges/copy controls,
  clickable preview wiki links, browser heading anchor permalinks and display
  math blocks, and a filterable tag index.
- Close-notebook tabs with an unsaved-changes guard; kernels are keyed by
  notebook object so other tabs keep their globals.
- Filterable, sortable, keyboard-navigable hierarchical notebook filetree with
  folder-aware notebook/subfolder creation, folder rename, empty-folder delete,
  expand/collapse-all commands, Left/Right fold toggles, and Home/End row
  jumps.
- Vim mode (default on): insert/normal, cell/character visual, registers,
  yank/paste, undo, search, command line, literal/pattern substitution.
- Inline and display math: symbols, fractions, radicals, simple matrices.
- Collapsible markdown headings and heading outline.
- Command palette, tag-index overlay with per-notebook chips, optional
  per-cell execution timing, a notebook-statistics overlay, shortcut help, zip
  package, local install, desktop entry, and LuaRocks package/launcher.
- Confirmed, undoable cell deletion when notebook-wide Neovim markers omit a
  cell; the prompt previews every omitted cell.
- Navigable static HTML export with metadata, heading anchors/permalinks and
  table of contents, a figures index, inline SVG scene previews (including
  polar scenes), Markdown rules/strikethrough/ordered-list starts, full-text
  search and a cell-kind filter, scene JSON, and printable light/dark styling.
- Pure test suite and GitHub Actions CI.
- Manual physical-input and visual smoke scripts.

## Not done

- True TeX/MathJax-quality math layout and fonts.
- Semantic type/scope analysis beyond the current local LSP helpers.
- OS sandboxing is available on Linux through bubblewrap; macOS/Windows use
  the restricted Lua-environment fallback.
- Full Vim semantics: undo tree, regex parity, text objects, macros.
- Broader live visual coverage beyond QA cells 4/6/7, the polar QA fixture, and
  the browser scene matrix.
- Static export cannot run widgets or reproduce animated/custom extension
  surfaces; it emits placeholders and scene sketches.

## Verify

```sh
make test
make test-webapp           # Node scene/model tests, no packages
LUANB_SMOKE_WORKFLOW=1 lovr . # shortcut and restart/run-all smoke
./scripts/input-smoke.sh   # needs a seat and /dev/uinput
./scripts/visual-smoke.sh  # needs a display
./scripts/scene-qa.sh      # needs chromium
luarocks make grimorio-2.3.0-1.rockspec --tree=/tmp/luanb-rocks
```
