-- Workflow shortcut wiring.  LÖVR is stubbed so the keyboard dispatch and
-- command-palette routing can be checked without opening a window.
local root = (arg and arg[0] or "tests/workflow.lua"):match("^(.*)/tests/") or "."
package.path = root .. "/?.lua;" .. root .. "/?/init.lua;" .. package.path

lovr = {
  system = {
    isKeyDown = function() return false end,
    getClipboardText = function() return "pasted" end,
  },
}

local Notebook = require("notebook.model")
local UI = require("ui.notebook")

local notebook = Notebook.new({ cells = {
  { kind = "markdown", source = "# One\n\nSee [[Two]]" },
  { kind = "code", source = "print(1)" },
  { kind = "markdown", source = "## Two" },
  { kind = "markdown", source = "- [ ] task\n\nTags: #alpha #beta" },
} })
local calls = {
  move = 0, heading = 0, copy = 0, restart = 0, collapse = 0,
  copy_output = 0, run_below = 0, clear_output = 0, reopen = 0,
  open_title = 0, duplicate = 0, close_others = 0, run_above = 0,
  open_path = 0, cycle_sort = 0, save_all = 0, restart_all = 0,
  new_notebook = 0, create_folder = 0, rename_folder = 0,
  delete_path = 0, expand_folders = 0, move_notebook = 0,
  duplicate_notebook = 0, rename_title = 0, run_next = 0, run_insert = 0,
  clear_rerun = 0, restart_clear = 0, stop_run_all = 0,
  bold = 0, italic = 0, inline_code = 0, highlight = 0, strike = 0,
  quote = 0, bullet = 0, ordered = 0, cycle_heading = 0, link = 0,
  task_item = 0, rule = 0, code_block = 0, table = 0, footnote = 0,
  upper = 0, lower = 0, title_case = 0, trim = 0, tabs = 0,
  word_bold = 0, word_italic = 0, word_code = 0, word_strike = 0,
  word_highlight = 0, word_duplicate = 0, word_delete = 0,
  word_reverse = 0, word_move_left = 0, word_move_right = 0,
  word_snake = 0, word_kebab = 0, word_camel = 0, word_pascal = 0,
  word_constant = 0, word_dquote = 0, word_squote = 0, word_parens = 0,
  word_brackets = 0, word_braces = 0, occ_next = 0, occ_prev = 0,
  occ_count = 0, unique_words = 0, frequent_word = 0,
  copy_word = 0, cut_word = 0, copy_word_json = 0, copy_word_code = 0,
  copy_word_quote = 0, word_length = 0, word_letters = 0, word_digits = 0,
  word_uppers = 0, word_lowers = 0, para_duplicate = 0, para_delete = 0,
  para_reverse = 0, para_sort = 0, para_dedupe = 0, para_count = 0,
  para_words = 0, para_average = 0, para_longest_words = 0,
  para_longest_text = 0, para_up = 0, para_down = 0, para_merge_next = 0,
  para_merge_prev = 0, para_merge_all = 0, para_quote = 0,
  section_parent = 0, section_next_sibling = 0,
  section_prev_sibling = 0, section_first_child = 0,
  section_last_child = 0, section_start = 0, section_end = 0, section_copy = 0,
  section_chars = 0, section_md_links = 0, section_wiki_links = 0,
  section_body_capitalize = 0, section_body_add_period = 0,
  section_body_space_before_punct = 0, section_body_space_after_sentence = 0,
  section_body_trim_line_ends = 0,
  section_body_first_blank_line = 0, section_body_last_blank_line = 0,
  section_body_first_indented_line = 0,
  section_body_first_trailing_line = 0, section_body_first_tab_line = 0,
  section_body_blank_pct = 0, section_body_nonblank_pct = 0,
  section_body_indented_pct = 0, section_body_trailing_pct = 0,
  section_body_tabs_pct = 0,
  section_body_trim_leading_blanks = 0, section_body_collapse_blanks = 0,
  section_body_remove_blanks = 0, section_body_blank_after_heading = 0,
  section_body_unblank_after_heading = 0,
  section_body_indent = 0, section_body_outdent = 0,
  section_body_trim_trailing = 0, section_body_trim_leading = 0,
  section_body_expand_tabs = 0,
  section_body_first_line_indent = 0, section_body_last_line_indent = 0,
  section_body_short_line_indent = 0, section_body_long_line_indent = 0,
  section_body_avg_line_indent = 0,
  section_body_ins_overview_csv = 0, section_body_ins_line_csv = 0,
  section_body_ins_vocab_csv = 0, section_body_ins_sentence_csv = 0,
  section_body_ins_paragraph_csv = 0,
  section_body_tiny_sentence_count = 0,
  section_body_short_sentence_count = 0,
  section_body_medium_sentence_count = 0,
  section_body_long_sentence_band_count = 0,
  section_body_huge_sentence_count = 0,
  section_body_tiny_sentence_pct = 0,
  section_body_short_sentence_pct = 0,
  section_body_medium_sentence_pct = 0,
  section_body_long_sentence_band_pct = 0,
  section_body_huge_sentence_pct = 0,
  section_body_keep_tiny_sentences = 0,
  section_body_keep_short_sentences = 0,
  section_body_keep_medium_sentences = 0,
  section_body_keep_long_sentences_band = 0,
  section_body_keep_huge_sentences = 0,
  section_body_remove_tiny_sentences = 0,
  section_body_remove_short_sentences = 0,
  section_body_remove_medium_sentences = 0,
  section_body_remove_long_sentences_band = 0,
  section_body_remove_huge_sentences = 0,
  section_body_insert_tiny_sentences = 0,
  section_body_insert_short_sentences = 0,
  section_body_insert_medium_sentences = 0,
  section_body_insert_long_sentences_band = 0,
  section_body_insert_huge_sentences = 0,
  section_body_keep_up_to_40_char_sentences = 0,
  section_body_keep_41_80_char_sentences = 0,
  section_body_keep_81_120_char_sentences = 0,
  section_body_keep_121_200_char_sentences = 0,
  section_body_keep_over_200_char_sentences = 0,
  section_body_remove_up_to_40_char_sentences = 0,
  section_body_remove_41_80_char_sentences = 0,
  section_body_remove_81_120_char_sentences = 0,
  section_body_remove_121_200_char_sentences = 0,
  section_body_remove_over_200_char_sentences = 0,
  section_body_up_to_40_char_sentence_pct = 0,
  section_body_41_80_char_sentence_pct = 0,
  section_body_81_120_char_sentence_pct = 0,
  section_body_121_200_char_sentence_pct = 0,
  section_body_over_200_char_sentence_pct = 0,
  section_body_up_to_40_char_sentence_count = 0,
  section_body_41_80_char_sentence_count = 0,
  section_body_81_120_char_sentence_count = 0,
  section_body_121_200_char_sentence_count = 0,
  section_body_over_200_char_sentence_count = 0,
  section_body_insert_up_to_40_char_sentences = 0,
  section_body_insert_41_80_char_sentences = 0,
  section_body_insert_81_120_char_sentences = 0,
  section_body_insert_121_200_char_sentences = 0,
  section_body_insert_over_200_char_sentences = 0,
  section_body_copy_up_to_40_char_sentences = 0,
  section_body_copy_41_80_char_sentences = 0,
  section_body_copy_81_120_char_sentences = 0,
  section_body_copy_121_200_char_sentences = 0,
  section_body_copy_over_200_char_sentences = 0,
  section_body_copy_tiny_sentences = 0,
  section_body_copy_short_sentences = 0,
  section_body_copy_medium_sentences = 0,
  section_body_copy_long_sentences_band = 0,
  section_body_copy_huge_sentences = 0,
  section_body_keep_one_line_paragraphs = 0,
  section_body_keep_two_line_paragraphs = 0,
  section_body_keep_three_five_line_paragraphs = 0,
  section_body_keep_six_ten_line_paragraphs = 0,
  section_body_keep_eleven_plus_line_paragraphs = 0,
  section_body_remove_one_line_paragraphs = 0,
  section_body_remove_two_line_paragraphs = 0,
  section_body_remove_three_five_line_paragraphs = 0,
  section_body_remove_six_ten_line_paragraphs = 0,
  section_body_remove_eleven_plus_line_paragraphs = 0,
  section_body_insert_one_line_paragraphs = 0,
  section_body_insert_two_line_paragraphs = 0,
  section_body_insert_three_five_line_paragraphs = 0,
  section_body_insert_six_ten_line_paragraphs = 0,
  section_body_insert_eleven_plus_line_paragraphs = 0,
  section_body_paragraph_pct_1_10_words = 0,
  section_body_paragraph_pct_11_25_words = 0,
  section_body_paragraph_pct_26_50_words = 0,
  section_body_paragraph_pct_51_100_words = 0,
  section_body_paragraph_pct_101_plus_words = 0,
  section_body_paragraph_count_1_10_words = 0,
  section_body_paragraph_count_11_25_words = 0,
  section_body_paragraph_count_26_50_words = 0,
  section_body_paragraph_count_51_100_words = 0,
  section_body_paragraph_count_101_plus_words = 0,
  section_body_keep_paragraphs_1_10_words = 0,
  section_body_keep_paragraphs_11_25_words = 0,
  section_body_keep_paragraphs_26_50_words = 0,
  section_body_keep_paragraphs_51_100_words = 0,
  section_body_keep_paragraphs_101_plus_words = 0,
  section_body_remove_paragraphs_1_10_words = 0,
  section_body_remove_paragraphs_11_25_words = 0,
  section_body_remove_paragraphs_26_50_words = 0,
  section_body_remove_paragraphs_51_100_words = 0,
  section_body_remove_paragraphs_101_plus_words = 0,
  section_body_insert_paragraphs_1_10_words = 0,
  section_body_insert_paragraphs_11_25_words = 0,
  section_body_insert_paragraphs_26_50_words = 0,
  section_body_insert_paragraphs_51_100_words = 0,
  section_body_insert_paragraphs_101_plus_words = 0,
  section_body_keep_one_sentence_paragraphs = 0,
  section_body_keep_two_sentence_paragraphs = 0,
  section_body_keep_three_five_sentence_paragraphs = 0,
  section_body_keep_six_ten_sentence_paragraphs = 0,
  section_body_keep_eleven_plus_sentence_paragraphs = 0,
  section_body_remove_one_sentence_paragraphs = 0,
  section_body_remove_two_sentence_paragraphs = 0,
  section_body_remove_three_five_sentence_paragraphs = 0,
  section_body_remove_six_ten_sentence_paragraphs = 0,
  section_body_remove_eleven_plus_sentence_paragraphs = 0,
  section_body_one_sentence_paragraph_pct = 0,
  section_body_two_sentence_paragraph_pct = 0,
  section_body_three_five_sentence_paragraph_pct = 0,
  section_body_six_ten_sentence_paragraph_pct = 0,
  section_body_eleven_plus_sentence_paragraph_pct = 0,
  section_body_one_sentence_paragraph_count = 0,
  section_body_two_sentence_paragraph_count = 0,
  section_body_three_five_sentence_paragraph_count = 0,
  section_body_six_ten_sentence_paragraph_count = 0,
  section_body_eleven_plus_sentence_paragraph_count = 0,
  section_body_insert_one_sentence_paragraphs = 0,
  section_body_insert_two_sentence_paragraphs = 0,
  section_body_insert_three_five_sentence_paragraphs = 0,
  section_body_insert_six_ten_sentence_paragraphs = 0,
  section_body_insert_eleven_plus_sentence_paragraphs = 0,
  section_body_keep_up_to_80_char_paragraphs = 0,
  section_body_keep_81_200_char_paragraphs = 0,
  section_body_keep_201_500_char_paragraphs = 0,
  section_body_keep_501_1000_char_paragraphs = 0,
  section_body_keep_over_1000_char_paragraphs = 0,
  section_body_remove_up_to_80_char_paragraphs = 0,
  section_body_remove_81_200_char_paragraphs = 0,
  section_body_remove_201_500_char_paragraphs = 0,
  section_body_remove_501_1000_char_paragraphs = 0,
  section_body_remove_over_1000_char_paragraphs = 0,
  section_body_up_to_80_char_paragraph_pct = 0,
  section_body_81_200_char_paragraph_pct = 0,
  section_body_201_500_char_paragraph_pct = 0,
  section_body_501_1000_char_paragraph_pct = 0,
  section_body_over_1000_char_paragraph_pct = 0,
  section_body_up_to_80_char_paragraph_count = 0,
  section_body_81_200_char_paragraph_count = 0,
  section_body_201_500_char_paragraph_count = 0,
  section_body_501_1000_char_paragraph_count = 0,
  section_body_over_1000_char_paragraph_count = 0,
  section_body_insert_up_to_80_char_paragraphs = 0,
  section_body_insert_81_200_char_paragraphs = 0,
  section_body_insert_201_500_char_paragraphs = 0,
  section_body_insert_501_1000_char_paragraphs = 0,
  section_body_insert_over_1000_char_paragraphs = 0,
  section_body_copy_up_to_80_char_paragraphs = 0,
  section_body_copy_81_200_char_paragraphs = 0,
  section_body_copy_201_500_char_paragraphs = 0,
  section_body_copy_501_1000_char_paragraphs = 0,
  section_body_copy_over_1000_char_paragraphs = 0,
  section_body_copy_one_sentence_paragraphs = 0,
  section_body_copy_two_sentence_paragraphs = 0,
  section_body_copy_three_five_sentence_paragraphs = 0,
  section_body_copy_six_ten_sentence_paragraphs = 0,
  section_body_copy_eleven_plus_sentence_paragraphs = 0,
  section_body_copy_paragraphs_1_10_words = 0,
  section_body_copy_paragraphs_11_25_words = 0,
  section_body_copy_paragraphs_26_50_words = 0,
  section_body_copy_paragraphs_51_100_words = 0,
  section_body_copy_paragraphs_101_plus_words = 0,
  section_body_copy_one_line_paragraphs = 0,
  section_body_copy_two_line_paragraphs = 0,
  section_body_copy_three_five_line_paragraphs = 0,
  section_body_copy_six_ten_line_paragraphs = 0,
  section_body_copy_eleven_plus_line_paragraphs = 0,
  section_body_one_line_paragraph_percentage = 0,
  section_body_two_line_paragraph_percentage = 0,
  section_body_three_five_line_paragraph_percentage = 0,
  section_body_six_ten_line_paragraph_percentage = 0,
  section_body_eleven_plus_line_paragraph_percentage = 0,
  section_body_one_line_paragraph_count = 0,
  section_body_two_line_paragraph_count = 0,
  section_body_three_five_line_paragraph_count = 0,
  section_body_six_ten_line_paragraph_count = 0,
  section_body_eleven_plus_line_paragraph_count = 0,
  section_body_insert_1_2_words = 0,
  section_body_insert_3_4_words = 0,
  section_body_insert_5_6_words = 0,
  section_body_insert_7_10_words = 0,
  section_body_insert_11_plus_words = 0,
  section_body_keep_1_2_char_words = 0,
  section_body_keep_3_4_char_words = 0,
  section_body_keep_5_6_char_words = 0,
  section_body_keep_7_10_char_words = 0,
  section_body_keep_11_plus_char_words = 0,
  section_body_remove_1_2_char_words = 0,
  section_body_remove_3_4_char_words = 0,
  section_body_remove_5_6_char_words = 0,
  section_body_remove_7_10_char_words = 0,
  section_body_remove_11_plus_char_words = 0,
  section_body_copy_1_2_words = 0,
  section_body_copy_3_4_words = 0,
  section_body_copy_5_6_words = 0,
  section_body_copy_7_10_words = 0,
  section_body_copy_11_plus_words = 0,
  section_body_word_length_tiny_count = 0,
  section_body_word_length_small_count = 0,
  section_body_word_length_medium_count = 0,
  section_body_word_length_long_count = 0,
  section_body_word_length_huge_count = 0,
  section_body_word_length_tiny_pct = 0,
  section_body_word_length_small_pct = 0,
  section_body_word_length_medium_pct = 0,
  section_body_word_length_long_pct = 0,
  section_body_word_length_huge_pct = 0,
  section_body_insert_short_words = 0,
  section_body_insert_medium_words = 0,
  section_body_insert_long_words = 0,
  section_body_insert_very_long_words = 0,
  section_body_insert_huge_words = 0,
  section_body_copy_short_words = 0,
  section_body_copy_medium_words = 0,
  section_body_copy_long_words = 0,
  section_body_copy_very_long_words = 0,
  section_body_copy_huge_words = 0,
  section_body_keep_short_lines = 0,
  section_body_keep_medium_lines = 0,
  section_body_keep_long_lines = 0,
  section_body_keep_very_long_lines = 0,
  section_body_keep_huge_lines = 0,
  section_body_remove_short_lines = 0,
  section_body_remove_medium_lines = 0,
  section_body_remove_long_lines = 0,
  section_body_remove_very_long_lines = 0,
  section_body_remove_huge_lines = 0,
  section_body_insert_short_lines = 0,
  section_body_insert_medium_lines = 0,
  section_body_insert_long_lines = 0,
  section_body_insert_very_long_lines = 0,
  section_body_insert_huge_lines = 0,
  section_body_keep_lines_1_3_words = 0,
  section_body_keep_lines_4_6_words = 0,
  section_body_keep_lines_7_10_words = 0,
  section_body_keep_lines_11_15_words = 0,
  section_body_keep_lines_16_plus_words = 0,
  section_body_remove_lines_1_3_words = 0,
  section_body_remove_lines_4_6_words = 0,
  section_body_remove_lines_7_10_words = 0,
  section_body_remove_lines_11_15_words = 0,
  section_body_remove_lines_16_plus_words = 0,
  section_body_line_pct_1_3_words = 0,
  section_body_line_pct_4_6_words = 0,
  section_body_line_pct_7_10_words = 0,
  section_body_line_pct_11_15_words = 0,
  section_body_line_pct_16_plus_words = 0,
  section_body_line_count_1_3_words = 0,
  section_body_line_count_4_6_words = 0,
  section_body_line_count_7_10_words = 0,
  section_body_line_count_11_15_words = 0,
  section_body_line_count_16_plus_words = 0,
  section_body_insert_lines_1_3_words = 0,
  section_body_insert_lines_4_6_words = 0,
  section_body_insert_lines_7_10_words = 0,
  section_body_insert_lines_11_15_words = 0,
  section_body_insert_lines_16_plus_words = 0,
  section_body_copy_lines_1_3_words = 0,
  section_body_copy_lines_4_6_words = 0,
  section_body_copy_lines_7_10_words = 0,
  section_body_copy_lines_11_15_words = 0,
  section_body_copy_lines_16_plus_words = 0,
  section_body_keep_freq_two = 0,
  section_body_keep_freq_three_five = 0,
  section_body_keep_freq_six_ten = 0,
  section_body_keep_freq_eleven_twenty = 0,
  section_body_keep_freq_twenty_one_plus = 0,
  section_body_remove_freq_two = 0,
  section_body_remove_freq_three_five = 0,
  section_body_remove_freq_six_ten = 0,
  section_body_remove_freq_eleven_twenty = 0,
  section_body_remove_freq_twenty_one_plus = 0,
  section_body_insert_freq_two = 0,
  section_body_insert_freq_three_five = 0,
  section_body_insert_freq_six_ten = 0,
  section_body_insert_freq_eleven_twenty = 0,
  section_body_insert_freq_twenty_one_plus = 0,
  section_body_copy_freq_two = 0,
  section_body_copy_freq_three_five = 0,
  section_body_copy_freq_six_ten = 0,
  section_body_copy_freq_eleven_twenty = 0,
  section_body_copy_freq_twenty_one_plus = 0,
  section_body_word_freq_pct_two = 0,
  section_body_word_freq_pct_three_five = 0,
  section_body_word_freq_pct_six_ten = 0,
  section_body_word_freq_pct_eleven_twenty = 0,
  section_body_word_freq_pct_twenty_one_plus = 0,
  section_body_word_freq_two = 0,
  section_body_word_freq_three_five = 0,
  section_body_word_freq_six_ten = 0,
  section_body_word_freq_eleven_twenty = 0,
  section_body_word_freq_twenty_one_plus = 0,
  section_body_keep_period_lines = 0,
  section_body_keep_question_lines = 0,
  section_body_keep_exclamation_lines = 0,
  section_body_keep_colon_lines = 0,
  section_body_keep_semicolon_lines = 0,
  section_body_remove_period_lines = 0,
  section_body_remove_question_lines = 0,
  section_body_remove_exclamation_lines = 0,
  section_body_remove_colon_lines = 0,
  section_body_remove_semicolon_lines = 0,
  section_body_period_line_pct = 0,
  section_body_question_line_pct = 0,
  section_body_exclamation_line_pct = 0,
  section_body_colon_line_pct = 0,
  section_body_semicolon_line_pct = 0,
  section_body_period_line_count = 0,
  section_body_question_line_count = 0,
  section_body_exclamation_line_count = 0,
  section_body_colon_line_count = 0,
  section_body_semicolon_line_count = 0,
  section_body_insert_period_lines = 0,
  section_body_insert_question_lines = 0,
  section_body_insert_exclamation_lines = 0,
  section_body_insert_colon_lines = 0,
  section_body_insert_semicolon_lines = 0,
  section_body_keep_todo_lines = 0,
  section_body_keep_fixme_lines = 0,
  section_body_keep_note_lines = 0,
  section_body_keep_warning_lines = 0,
  section_body_keep_hack_lines = 0,
  section_body_remove_todo_lines = 0,
  section_body_remove_fixme_lines = 0,
  section_body_remove_note_lines = 0,
  section_body_remove_warning_lines = 0,
  section_body_remove_hack_lines = 0,
  section_body_todo_line_pct = 0,
  section_body_fixme_line_pct = 0,
  section_body_note_line_pct = 0,
  section_body_warning_line_pct = 0,
  section_body_hack_line_pct = 0,
  section_body_todo_line_count = 0,
  section_body_fixme_line_count = 0,
  section_body_note_line_count = 0,
  section_body_warning_line_count = 0,
  section_body_hack_line_count = 0,
  section_body_insert_todo_lines = 0,
  section_body_insert_fixme_lines = 0,
  section_body_insert_note_lines = 0,
  section_body_insert_warning_lines = 0,
  section_body_insert_hack_lines = 0,
  section_body_keep_uppercase_words = 0,
  section_body_keep_lowercase_words = 0,
  section_body_keep_capitalized_words = 0,
  section_body_keep_mixed_case_words = 0,
  section_body_keep_numeric_words = 0,
  section_body_remove_uppercase_words = 0,
  section_body_remove_lowercase_words = 0,
  section_body_remove_capitalized_words = 0,
  section_body_remove_mixed_case_words = 0,
  section_body_remove_numeric_words = 0,
  section_body_uppercase_word_pct = 0,
  section_body_lowercase_word_pct = 0,
  section_body_mixed_case_word_pct = 0,
  section_body_alphabetic_word_pct = 0,
  section_body_digit_only_word_pct = 0,
  section_body_uppercase_word_count = 0,
  section_body_lowercase_word_count = 0,
  section_body_capitalized_word_count = 0,
  section_body_mixed_case_word_count = 0,
  section_body_numeric_word_count = 0,
  section_body_insert_uppercase_words = 0,
  section_body_insert_lowercase_words = 0,
  section_body_insert_capitalized_words = 0,
  section_body_insert_mixed_case_words = 0,
  section_body_insert_numeric_words = 0,
  section_body_keep_hyphenated_words = 0,
  section_body_keep_underscored_words = 0,
  section_body_keep_apostrophe_words = 0,
  section_body_keep_dotted_words = 0,
  section_body_keep_slashed_words = 0,
  section_body_remove_hyphenated_words = 0,
  section_body_remove_underscored_words = 0,
  section_body_remove_apostrophe_words = 0,
  section_body_remove_dotted_words = 0,
  section_body_remove_slashed_words = 0,
  section_body_hyphenated_word_pct = 0,
  section_body_underscored_word_pct = 0,
  section_body_apostrophe_word_pct = 0,
  section_body_dotted_word_pct = 0,
  section_body_slashed_word_pct = 0,
  section_body_hyphenated_word_count = 0,
  section_body_underscored_word_count = 0,
  section_body_apostrophe_word_count = 0,
  section_body_dotted_word_count = 0,
  section_body_slashed_word_count = 0,
  section_body_insert_hyphenated_words = 0,
  section_body_insert_underscored_words = 0,
  section_body_insert_apostrophe_words = 0,
  section_body_insert_dotted_words = 0,
  section_body_insert_slashed_words = 0,
  section_body_keep_indented_lines = 0,
  section_body_keep_trailing_whitespace_lines = 0,
  section_body_keep_tab_lines = 0,
  section_body_keep_double_space_lines = 0,
  section_body_keep_whitespace_only_lines = 0,
  section_body_remove_indented_lines = 0,
  section_body_remove_trailing_whitespace_lines = 0,
  section_body_remove_tab_lines = 0,
  section_body_remove_double_space_lines = 0,
  section_body_remove_whitespace_only_lines = 0,
  section_body_indented_line_pct = 0,
  section_body_trailing_whitespace_line_pct = 0,
  section_body_tab_line_pct = 0,
  section_body_double_space_line_pct = 0,
  section_body_whitespace_only_line_pct = 0,
  section_body_indented_line_count = 0,
  section_body_trailing_whitespace_line_count = 0,
  section_body_tab_line_count = 0,
  section_body_double_space_line_count = 0,
  section_body_whitespace_only_line_count = 0,
  section_body_insert_indented_lines = 0,
  section_body_insert_trailing_whitespace_lines = 0,
  section_body_insert_tab_lines = 0,
  section_body_insert_double_space_lines = 0,
  section_body_insert_whitespace_only_lines = 0,
  section_body_keep_http_url_lines = 0,
  section_body_keep_https_url_lines = 0,
  section_body_keep_ftp_url_lines = 0,
  section_body_keep_mailto_url_lines = 0,
  section_body_keep_file_url_lines = 0,
  section_body_remove_http_url_lines = 0,
  section_body_remove_https_url_lines = 0,
  section_body_remove_ftp_url_lines = 0,
  section_body_remove_mailto_url_lines = 0,
  section_body_remove_file_url_lines = 0,
  section_body_http_url_line_pct = 0,
  section_body_https_url_line_pct = 0,
  section_body_ftp_url_line_pct = 0,
  section_body_mailto_url_line_pct = 0,
  section_body_file_url_line_pct = 0,
  section_body_http_url_line_count = 0,
  section_body_https_url_line_count = 0,
  section_body_ftp_url_line_count = 0,
  section_body_mailto_url_line_count = 0,
  section_body_file_url_line_count = 0,
  section_body_insert_http_url_lines = 0,
  section_body_insert_https_url_lines = 0,
  section_body_insert_ftp_url_lines = 0,
  section_body_insert_mailto_url_lines = 0,
  section_body_insert_file_url_lines = 0,
  section_body_keep_period_sentences = 0,
  section_body_keep_ellipsis_sentences = 0,
  section_body_keep_question_sentences = 0,
  section_body_keep_exclamation_sentences = 0,
  section_body_keep_mixed_ending_sentences = 0,
  section_body_remove_period_sentences = 0,
  section_body_remove_ellipsis_sentences = 0,
  section_body_remove_question_sentences = 0,
  section_body_remove_exclamation_sentences = 0,
  section_body_remove_mixed_ending_sentences = 0,
  section_body_period_sentence_pct = 0,
  section_body_ellipsis_sentence_pct = 0,
  section_body_question_sentence_pct = 0,
  section_body_exclamation_sentence_pct = 0,
  section_body_mixed_ending_sentence_pct = 0,
  section_body_period_sentence_count = 0,
  section_body_ellipsis_sentence_count = 0,
  section_body_question_sentence_count = 0,
  section_body_exclamation_sentence_count = 0,
  section_body_mixed_ending_sentence_count = 0,
  section_body_insert_period_sentences = 0,
  section_body_insert_ellipsis_sentences = 0,
  section_body_insert_question_sentences = 0,
  section_body_insert_exclamation_sentences = 0,
  section_body_insert_mixed_ending_sentences = 0,
  section_body_keep_dash_list_lines = 0,
  section_body_keep_asterisk_list_lines = 0,
  section_body_keep_plus_list_lines = 0,
  section_body_keep_ordered_dot_list_lines = 0,
  section_body_keep_ordered_paren_list_lines = 0,
  section_body_remove_dash_list_lines = 0,
  section_body_remove_asterisk_list_lines = 0,
  section_body_remove_plus_list_lines = 0,
  section_body_remove_ordered_dot_list_lines = 0,
  section_body_remove_ordered_paren_list_lines = 0,
  section_body_dash_list_line_pct = 0,
  section_body_asterisk_list_line_pct = 0,
  section_body_plus_list_line_pct = 0,
  section_body_ordered_dot_list_line_pct = 0,
  section_body_ordered_paren_list_line_pct = 0,
  section_body_dash_list_line_count = 0,
  section_body_asterisk_list_line_count = 0,
  section_body_plus_list_line_count = 0,
  section_body_ordered_dot_list_line_count = 0,
  section_body_ordered_paren_list_line_count = 0,
  section_body_insert_dash_list_lines = 0,
  section_body_insert_asterisk_list_lines = 0,
  section_body_insert_plus_list_lines = 0,
  section_body_insert_ordered_dot_list_lines = 0,
  section_body_insert_ordered_paren_list_lines = 0,
  section_body_copy_h1_lines = 0,
  section_body_copy_h2_lines = 0,
  section_body_copy_h3_lines = 0,
  section_body_copy_h4_lines = 0,
  section_body_copy_h5_plus_lines = 0,
  section_body_copy_dash_list_lines = 0,
  section_body_copy_asterisk_list_lines = 0,
  section_body_copy_plus_list_lines = 0,
  section_body_copy_ordered_dot_list_lines = 0,
  section_body_copy_ordered_paren_list_lines = 0,
  section_body_copy_period_sentences = 0,
  section_body_copy_ellipsis_sentences = 0,
  section_body_copy_question_sentences = 0,
  section_body_copy_exclamation_sentences = 0,
  section_body_copy_mixed_ending_sentences = 0,
  section_body_copy_http_url_lines = 0,
  section_body_copy_https_url_lines = 0,
  section_body_copy_ftp_url_lines = 0,
  section_body_copy_mailto_url_lines = 0,
  section_body_copy_file_url_lines = 0,
  section_body_copy_indented_lines = 0,
  section_body_copy_trailing_whitespace_lines = 0,
  section_body_copy_tab_lines = 0,
  section_body_copy_double_space_lines = 0,
  section_body_copy_whitespace_only_lines = 0,
  section_body_copy_hyphenated_words = 0,
  section_body_copy_underscored_words = 0,
  section_body_copy_apostrophe_words = 0,
  section_body_copy_dotted_words = 0,
  section_body_copy_slashed_words = 0,
  section_body_copy_uppercase_words = 0,
  section_body_copy_lowercase_words = 0,
  section_body_copy_capitalized_words = 0,
  section_body_copy_mixed_case_words = 0,
  section_body_copy_numeric_words = 0,
  section_body_keep_markdown_link_lines = 0,
  section_body_keep_wiki_link_lines = 0,
  section_body_keep_tag_lines = 0,
  section_body_keep_inline_code_lines = 0,
  section_body_keep_emphasis_lines = 0,
  section_body_remove_markdown_link_lines = 0,
  section_body_remove_wiki_link_lines = 0,
  section_body_remove_tag_lines = 0,
  section_body_remove_inline_code_lines = 0,
  section_body_remove_emphasis_lines = 0,
  section_body_markdown_link_line_pct = 0,
  section_body_wiki_link_line_pct = 0,
  section_body_tag_line_pct = 0,
  section_body_inline_code_line_pct = 0,
  section_body_emphasis_line_pct = 0,
  section_body_markdown_link_line_count = 0,
  section_body_wiki_link_line_count = 0,
  section_body_tag_line_count = 0,
  section_body_inline_code_line_count = 0,
  section_body_emphasis_line_count = 0,
  section_body_insert_markdown_link_lines = 0,
  section_body_insert_wiki_link_lines = 0,
  section_body_insert_tag_lines = 0,
  section_body_insert_inline_code_lines = 0,
  section_body_insert_emphasis_lines = 0,
  section_body_copy_markdown_link_lines = 0,
  section_body_copy_wiki_link_lines = 0,
  section_body_copy_tag_lines = 0,
  section_body_copy_inline_code_lines = 0,
  section_body_copy_emphasis_lines = 0,
  section_body_copy_todo_lines = 0,
  section_body_copy_fixme_lines = 0,
  section_body_copy_note_lines = 0,
  section_body_copy_warning_lines = 0,
  section_body_copy_hack_lines = 0,
  section_body_copy_period_lines = 0,
  section_body_copy_question_lines = 0,
  section_body_copy_exclamation_lines = 0,
  section_body_copy_colon_lines = 0,
  section_body_copy_semicolon_lines = 0,
  section_body_copy_short_lines = 0,
  section_body_copy_medium_lines = 0,
  section_body_copy_long_lines = 0,
  section_body_copy_very_long_lines = 0,
  section_body_copy_huge_lines = 0,
  section_body_short_line_count = 0,
  section_body_medium_line_count = 0,
  section_body_long_line_count = 0,
  section_body_very_long_line_count = 0,
  section_body_huge_line_count = 0,
  section_body_short_line_pct = 0,
  section_body_medium_line_pct = 0,
  section_body_long_line_pct = 0,
  section_body_very_long_line_pct = 0,
  section_body_huge_line_pct = 0,
  section_body_keep_heading_lines = 0,
  section_body_keep_list_lines = 0,
  section_body_keep_quote_lines = 0,
  section_body_keep_fence_lines = 0,
  section_body_keep_table_lines = 0,
  section_body_remove_heading_lines = 0,
  section_body_remove_list_lines = 0,
  section_body_remove_quote_lines = 0,
  section_body_remove_fence_lines = 0,
  section_body_remove_table_lines = 0,
  section_body_insert_heading_lines = 0,
  section_body_insert_list_lines = 0,
  section_body_insert_quote_lines = 0,
  section_body_insert_fence_lines = 0,
  section_body_insert_table_lines = 0,
  section_body_copy_heading_lines = 0,
  section_body_copy_list_lines = 0,
  section_body_copy_quote_lines = 0,
  section_body_copy_fence_lines = 0,
  section_body_copy_table_lines = 0,
  section_body_heading_line_pct = 0,
  section_body_list_line_pct = 0,
  section_body_quote_line_pct = 0,
  section_body_fence_line_pct = 0,
  section_body_table_line_pct = 0,
  section_body_hapax_pct = 0,
  section_body_long_word_pct = 0,
  section_body_short_word_pct = 0,
  section_body_capitalized_pct = 0,
  section_body_numeric_word_pct = 0,
  section_body_insert_upper = 0,
  section_body_insert_lower = 0,
  section_body_insert_title = 0,
  section_body_insert_sentence_case = 0,
  section_body_insert_toggle = 0,
  section_body_copy_upper = 0,
  section_body_copy_lower = 0,
  section_body_copy_title = 0,
  section_body_copy_sentence_case = 0,
  section_body_copy_toggle = 0,
  section_body_insert_first_10_words = 0,
  section_body_insert_first_25_words = 0,
  section_body_insert_first_50_words = 0,
  section_body_insert_last_10_words = 0,
  section_body_insert_last_25_words = 0,
  section_body_copy_first_10_words = 0,
  section_body_copy_first_25_words = 0,
  section_body_copy_first_50_words = 0,
  section_body_copy_last_10_words = 0,
  section_body_copy_last_25_words = 0,
  section_body_insert_first_3_sentences = 0,
  section_body_insert_first_5_sentences = 0,
  section_body_insert_first_10_sentences = 0,
  section_body_insert_last_5_sentences = 0,
  section_body_insert_last_10_sentences = 0,
  section_body_copy_first_3_sentences = 0,
  section_body_copy_first_5_sentences = 0,
  section_body_copy_first_10_sentences = 0,
  section_body_copy_last_5_sentences = 0,
  section_body_copy_last_10_sentences = 0,
  section_body_insert_first_paragraph = 0,
  section_body_insert_first_3_paragraphs = 0,
  section_body_insert_first_5_paragraphs = 0,
  section_body_insert_last_3_paragraphs = 0,
  section_body_insert_last_5_paragraphs = 0,
  section_body_copy_first_paragraph = 0,
  section_body_copy_first_3_paragraphs = 0,
  section_body_copy_first_5_paragraphs = 0,
  section_body_copy_last_3_paragraphs = 0,
  section_body_copy_last_5_paragraphs = 0,
  section_body_insert_first_3_lines = 0,
  section_body_insert_first_5_lines = 0,
  section_body_insert_first_10_lines = 0,
  section_body_insert_last_5_lines = 0,
  section_body_insert_last_10_lines = 0,
  section_body_copy_first_3_lines = 0,
  section_body_copy_first_5_lines = 0,
  section_body_copy_first_10_lines = 0,
  section_body_copy_last_5_lines = 0,
  section_body_copy_last_10_lines = 0,
  section_body_strip_colon_numbers = 0,
  section_body_strip_dot_numbers = 0,
  section_body_strip_paren_numbers = 0,
  section_body_strip_pipe_numbers = 0,
  section_body_strip_any_numbers = 0,
  section_body_number_lines = 0,
  section_body_number_zero_lines = 0,
  section_body_number_right_lines = 0,
  section_body_number_nonblank = 0,
  section_body_renumber_nonblank = 0,
  section_body_insert_line_numbers = 0,
  section_body_insert_zero_padded_lines = 0,
  section_body_insert_right_aligned_lines = 0,
  section_body_insert_nonblank_line_numbers = 0,
  section_body_insert_renumbered_nonblank = 0,
  section_body_copy_line_numbers = 0,
  section_body_copy_zero_padded_lines = 0,
  section_body_copy_right_aligned_lines = 0,
  section_body_copy_nonblank_line_numbers = 0,
  section_body_copy_renumbered_nonblank = 0,
  section_body_ins_overview_yaml = 0, section_body_ins_line_yaml = 0,
  section_body_ins_vocab_yaml = 0, section_body_ins_sentence_yaml = 0,
  section_body_ins_paragraph_yaml = 0,
  section_body_overview_yaml = 0, section_body_line_yaml = 0,
  section_body_vocab_yaml = 0, section_body_sentence_yaml = 0,
  section_body_paragraph_yaml = 0,
  section_body_ins_overview_html = 0, section_body_ins_line_html = 0,
  section_body_ins_vocab_html = 0, section_body_ins_sentence_html = 0,
  section_body_ins_paragraph_html = 0,
  section_body_overview_html = 0, section_body_line_html = 0,
  section_body_vocab_html = 0, section_body_sentence_html = 0,
  section_body_paragraph_html = 0,
  section_body_ins_overview_tsv = 0, section_body_ins_line_tsv = 0,
  section_body_ins_vocab_tsv = 0, section_body_ins_sentence_tsv = 0,
  section_body_ins_paragraph_tsv = 0,
  section_body_overview_tsv = 0, section_body_line_tsv = 0,
  section_body_vocab_tsv = 0, section_body_sentence_tsv = 0,
  section_body_paragraph_tsv = 0,
  section_body_overview_csv = 0, section_body_line_csv = 0,
  section_body_vocab_csv = 0, section_body_sentence_csv = 0,
  section_body_paragraph_csv = 0,
  section_body_ins_overview_table = 0, section_body_ins_line_table = 0,
  section_body_ins_vocab_table = 0, section_body_ins_sentence_table = 0,
  section_body_ins_paragraph_table = 0,
  section_body_overview_table = 0, section_body_line_table = 0,
  section_body_vocab_table = 0, section_body_sentence_table = 0,
  section_body_paragraph_table = 0,
  section_body_ins_overview_json = 0, section_body_ins_line_json = 0,
  section_body_ins_vocab_json = 0, section_body_ins_sentence_json = 0,
  section_body_ins_paragraph_json = 0,
  section_body_overview_json = 0, section_body_line_json = 0,
  section_body_vocab_summary_json = 0, section_body_sentence_json = 0,
  section_body_paragraph_json = 0,
  section_body_ins_overview = 0, section_body_ins_line = 0,
  section_body_ins_vocab = 0, section_body_ins_sentence = 0,
  section_body_ins_paragraph = 0,
  section_body_overview_summary = 0, section_body_line_summary = 0,
  section_body_vocabulary_summary = 0, section_body_sentence_summary = 0,
  section_body_paragraph_summary = 0,
  section_body_first_line_number = 0, section_body_last_line_number = 0,
  section_body_short_line_number = 0, section_body_long_line_number = 0,
  section_body_mid_line_number = 0,
  section_body_first_para_col = 0, section_body_last_para_col = 0,
  section_body_short_para_col = 0, section_body_long_para_col = 0,
  section_body_mid_para_col = 0,
  section_body_first_sent_col = 0, section_body_last_sent_col = 0,
  section_body_short_sent_col = 0, section_body_long_sent_col = 0,
  section_body_mid_sent_col = 0,
  section_body_first_sent_line = 0, section_body_last_sent_line = 0,
  section_body_short_sent_line = 0, section_body_long_sent_line = 0,
  section_body_mid_sent_line = 0,
  section_body_first_para_line = 0, section_body_last_para_line = 0,
  section_body_short_para_line = 0, section_body_long_para_line = 0,
  section_body_mid_para_line = 0,
  section_body_first_word_col = 0, section_body_last_word_col = 0,
  section_body_long_word_col = 0, section_body_short_word_col = 0,
  section_body_common_word_col = 0,
  section_body_first_word_line = 0, section_body_last_word_line = 0,
  section_body_long_word_line = 0, section_body_short_word_line = 0,
  section_body_common_word_line = 0,
  section_body_first_word_occ = 0, section_body_last_word_occ = 0,
  section_body_long_word_occ = 0, section_body_short_word_occ = 0,
  section_body_common_word_occ = 0,
  section_body_copy_first_line = 0, section_body_copy_last_line = 0,
  section_body_copy_short_line = 0, section_body_copy_long_line = 0,
  section_body_copy_mid_line = 0,
  section_body_copy_first_para = 0, section_body_copy_last_para = 0,
  section_body_copy_short_para = 0, section_body_copy_long_para = 0,
  section_body_copy_mid_para = 0,
  section_body_copy_first_sent = 0, section_body_copy_last_sent = 0,
  section_body_copy_short_sent = 0, section_body_copy_long_sent = 0,
  section_body_copy_mid_sent = 0,
  section_body_first_word = 0, section_body_last_word = 0,
  section_body_longest_word = 0, section_body_shortest_word = 0,
  section_body_common_word = 0,
  section_body_para_list = 0, section_body_para_numbered = 0,
  section_body_para_unique = 0, section_body_para_long = 0,
  section_body_para_counts = 0,
  section_body_sent_list = 0, section_body_sent_numbered = 0,
  section_body_sent_unique = 0, section_body_sent_long = 0,
  section_body_sent_counts = 0,
  section_body_copy_json = 0, section_body_copy_inline = 0,
  section_body_copy_numbered = 0, section_body_copy_html = 0,
  section_body_copy_fence = 0,
  section_body_join = 0, section_body_normalize = 0,
  section_body_split_sentences = 0, section_body_wrap60 = 0,
  section_body_wrap70 = 0, section_body_wrap72 = 0,
  section_body_wrap80 = 0, section_body_wrap90 = 0,
  section_body_wrap100 = 0, section_body_wrap120 = 0,
  section_body_lines_alpha = 0, section_body_lines_reverse = 0,
  section_body_lines_length = 0, section_body_lines_dedupe = 0,
  section_body_lines_number = 0,
  section_body_lines_alpha_desc = 0,
  section_body_lines_length_desc = 0,
  section_body_lines_words_asc = 0,
  section_body_lines_words_desc = 0,
  section_body_lines_indent = 0,
  section_body_longest_para = 0, section_body_shortest_para = 0,
  section_body_avg_para = 0, section_body_longest_para_text = 0,
  section_body_paras_per_heading = 0,
  section_body_longest_sentence = 0, section_body_shortest_sentence = 0,
  section_body_longest_sentence_text = 0, section_body_sentences_per_para = 0,
  section_body_long_sentences = 0,
  section_body_shortest_line = 0, section_body_avg_line = 0,
  section_body_blank_lines = 0, section_body_nonblank_lines = 0,
  section_body_longest_line_text = 0,
  section_body_second_word = 0, section_body_least_word = 0,
  section_body_hapax = 0, section_body_longest_word_length = 0,
  section_body_shortest_word_length = 0,
  section_body_vocab_freq = 0, section_body_vocab_top = 0,
  section_body_vocab_alpha = 0, section_body_vocab_hapax = 0,
  section_body_vocab_json = 0,
  section_body_unique = 0, section_body_longest_line = 0,
  section_body_avg_word = 0, section_body_sentences = 0,
  section_body_reading = 0,
  section_body_copy_md_links = 0, section_body_copy_wiki_links = 0,
  section_body_copy_tags = 0, section_body_copy_code = 0,
  section_body_copy_tables = 0,
  section_body_md_links = 0, section_body_wiki_links = 0,
  section_body_tags = 0, section_body_fences = 0, section_body_tables = 0,
  section_body_chars = 0, section_body_words = 0, section_body_lines = 0,
  section_body_paragraphs = 0, section_body_headings = 0,
  section_body_strip_links = 0, section_body_strip_wiki = 0,
  section_body_strip_tags = 0, section_body_strip_emphasis = 0,
  section_body_strip_code = 0, section_body_note = 0,
  section_body_tip = 0, section_body_important = 0,
  section_body_warning = 0, section_body_caution = 0,
  section_body_quote = 0, section_body_bullets = 0, section_body_ordered = 0,
  section_body_tasks = 0, section_body_plain = 0,
  section_body_bold = 0, section_body_italic = 0, section_body_code = 0,
  section_body_strike = 0, section_body_highlight = 0,
  section_body_upper = 0, section_body_lower = 0, section_body_title = 0,
  section_body_sentence = 0, section_body_toggle = 0,
  section_sort_alpha = 0, section_sort_reverse = 0,
  section_sort_length = 0, section_sort_words = 0, section_dedupe = 0,
  section_sort_alpha_desc = 0, section_sort_length_desc = 0,
  section_sort_words_desc = 0, section_sort_lines = 0,
  section_sort_lines_desc = 0,
  section_strip_links = 0, section_strip_wiki = 0, section_strip_tags = 0,
  section_strip_emphasis = 0, section_strip_code = 0,
  section_copy_md_links = 0, section_copy_wiki_links = 0,
  section_copy_tags = 0, section_copy_fences = 0, section_copy_tables = 0,
  section_tags = 0, section_code_fences = 0, section_table_rows = 0,
  section_words = 0, section_lines = 0,
  section_paragraphs = 0, section_longest_para = 0,
  section_shortest_para = 0, section_avg_para = 0,
  section_longest_para_text = 0, section_paras_per_heading = 0,
  section_headings = 0, section_unique = 0,
  section_longest = 0, section_shortest_line = 0,
  section_longest_sentence = 0, section_shortest_sentence = 0,
  section_longest_sentence_text = 0, section_sentences_per_para = 0,
  section_long_sentences = 0, section_avg_line = 0,
  section_blank_lines = 0, section_nonblank_lines = 0,
  section_longest_line_text = 0, section_avg_word = 0, section_sentences = 0,
  section_reading = 0, section_longest_word = 0, section_shortest_word = 0,
  section_avg_sentence = 0, section_ttr = 0, section_common_word = 0,
  section_second_word = 0, section_least_word = 0, section_hapax = 0,
  section_longest_word_length = 0, section_shortest_word_length = 0,
  section_copy_json = 0, section_copy_code = 0, section_copy_numbered = 0,
  section_copy_html = 0, section_copy_fence = 0,
  section_vocab_frequency = 0, section_vocab_top = 0,
  section_vocab_alpha = 0, section_vocab_hapax = 0, section_vocab_json = 0,
  section_duplicate = 0, section_delete = 0, section_upper = 0,
  section_lower = 0, section_title = 0, section_sentence = 0,
  section_toggle = 0, section_bold = 0, section_italic = 0,
  section_code = 0, section_strike = 0, section_highlight = 0,
  section_note = 0, section_tip = 0, section_important = 0,
  section_warning = 0, section_caution = 0,
  section_quote = 0, section_bullets = 0, section_ordered = 0,
  section_tasks = 0, section_plain = 0, para_h1 = 0, para_h2 = 0, para_h3 = 0, para_h4 = 0, para_h5 = 0,
  para_note = 0, para_tip = 0, para_important = 0, para_warning = 0,
  para_caution = 0,
  para_bullets = 0, para_ordered = 0, para_tasks = 0, para_plain = 0,
  para_upper = 0, para_lower = 0, para_title = 0, para_sentence = 0,
  para_toggle = 0, para_join = 0, para_normalize = 0, para_split_sent = 0,
  para_wrap72 = 0, para_wrap80 = 0, para_bold = 0, para_italic = 0,
  para_code = 0, para_strike = 0, para_highlight = 0,
  para_sort_len = 0, para_sort_len_desc = 0, para_sort_words = 0,
  para_sort_words_desc = 0, para_sort_nocase = 0,
  copy_paragraph = 0, cut_paragraph = 0,
  copy_para_quote = 0, copy_para_comment = 0, copy_para_bullets = 0,
  copy_para_json = 0, copy_para_code = 0, copy_para_numbered = 0,
  copy_para_html = 0, copy_para_fence = 0,
  cell_upper = 0, cell_lower = 0, cell_title = 0,
  cell_sentence = 0,
  cell_toggle = 0, sort_nocase = 0, sort_len_asc = 0, sort_len_desc = 0,
  sort_num_asc = 0, sort_num_desc = 0,
  join_previous = 0, join_adjacent = 0, split_blank = 0,
  split_headings = 0, split_rules = 0, split_quotes = 0, split_lists = 0,
  split_tables = 0, split_fences = 0, split_callouts = 0,
  sort_asc = 0, sort_desc = 0, reverse_lines = 0, dedupe = 0, blank = 0,
  indent_cell = 0, dedent = 0, trim_lead = 0, trim_trail = 0,
  normalize_eol = 0, strip_bom = 0, ensure_eof = 0, remove_eof = 0,
  collapse_blanks = 0, typo_quotes = 0, typo_dashes = 0, typo_ellipsis = 0,
  typo_nbsp = 0, typo_zero = 0,
  table_insert_row = 0, table_insert_col = 0, table_delete_row = 0,
  table_delete_col = 0, table_align = 0, table_move = 0, table_dup = 0,
  table_sort_asc = 0, table_sort_desc = 0, table_move_col = 0,
  table_num_asc = 0, table_num_desc = 0, table_reverse_rows = 0,
  table_dedupe_rows = 0, table_dedupe_col = 0,
  table_dup_col = 0, table_delete = 0, table_clear = 0,
  table_csv = 0, table_tsv = 0, table_sort_cols_asc = 0,
  table_trim = 0, table_fill = 0, table_title = 0,
  table_remove_rows = 0, table_remove_cols = 0,
  table_row_count = 0, table_col_count = 0, table_sum = 0,
  table_average = 0, table_minmax = 0, table_nonempty = 0,
  table_unique = 0, table_numeric = 0, table_median = 0, table_mode = 0,
  cursor_line = 0, cursor_col = 0, line_text = 0, cell_words = 0,
  cell_lines = 0, first_line_word = 0, last_line_word = 0,
  line_words = 0, line_chars = 0, line_nonspace = 0, insert_toc = 0,
  h1_next = 0, h1_prev = 0, h2_next = 0, h2_prev = 0,
  h3_next = 0, h3_prev = 0, h4_next = 0, h4_prev = 0,
  h5_next = 0, h5_prev = 0, cursor_start = 0, cursor_end = 0, cursor_nonblank = 0, cursor_next = 0,
  cursor_prev = 0, cursor_cell_start = 0, cursor_cell_end = 0,
  cursor_next_line = 0, cursor_prev_line = 0, cursor_next_para = 0,
  cursor_prev_para = 0, cursor_word_start = 0, cursor_word_end = 0,
  cursor_next_sentence = 0, cursor_prev_sentence = 0,
  inline_next = 0, inline_prev = 0, wiki_next = 0, wiki_prev = 0,
  link_any_next = 0, link_any_prev = 0, insert_outline = 0, heading_count = 0,
  first_heading = 0, last_heading = 0, h1_count = 0, h2_count = 0,
  h3_count = 0, h4_count = 0, h5_count = 0, h6_count = 0,
  heading_trail = 0, current_heading = 0, current_heading_level = 0,
  parent_heading = 0, heading_anchor = 0, heading_md_link = 0,
  heading_wiki_link = 0, heading_reference = 0, copy_heading_anchor = 0,
  copy_heading_link = 0, copy_heading_wiki = 0, copy_heading_ref = 0,
  copy_heading_trail = 0, copy_heading_text = 0, copy_parent_heading = 0, major_count = 0, deepest_heading = 0, shallowest_heading = 0,
  common_heading = 0, wiki_list = 0, wiki_inline = 0,
  wiki_count = 0, first_wiki = 0, last_wiki = 0, tag_list = 0,
  tag_inline = 0, tag_frequency = 0, first_tag = 0, last_tag = 0,
  task_total = 0, task_done = 0, task_open = 0, task_percent = 0,
  task_summary = 0, open_next = 0, open_prev = 0, done_next = 0,
  done_prev = 0, any_next = 0, any_prev = 0, line_open = 0,
  line_done = 0, line_clear = 0, insert_open = 0, insert_done = 0,
  dup_above = 0, delete_line = 0, join_previous_line = 0,
  blank_above = 0, blank_below = 0, copy_line = 0, cut_line = 0,
  copy_line_numbered = 0, copy_line_quote = 0, copy_line_comment = 0,
  trim_line = 0, line_upper = 0, line_lower = 0, line_title = 0,
  line_sentence = 0, line_toggle = 0, line_reverse = 0, line_sort = 0,
  line_sort_length = 0, line_dedupe = 0, line_h1 = 0, line_h2 = 0,
  line_h3 = 0, line_quote = 0, line_bullet = 0, line_ordered = 0,
  line_h4 = 0, line_h5 = 0, line_h6 = 0, line_rule = 0, line_plain = 0,
  line_code = 0, line_bold = 0, line_italic = 0, line_strike = 0,
  check_all = 0, uncheck_all = 0, toggle_all = 0, to_bullets = 0,
  to_tasks = 0, align_all_left = 0, align_all_center = 0,
  align_all_right = 0, align_all_default = 0, align_all_cycle = 0,
  insert_date = 0, insert_time = 0, insert_timestamp = 0,
  insert_title_heading = 0, insert_title_link = 0,
  insert_date_utc = 0, insert_time_utc = 0, insert_timestamp_utc = 0,
  insert_filename = 0, insert_cell_number = 0,
  insert_nb_path = 0, insert_save_dir = 0, insert_exports_dir = 0,
  insert_title_text = 0, insert_cell_kind = 0,
  insert_cell_count = 0, insert_code_count = 0, insert_markdown_count = 0,
  insert_line_count = 0, insert_char_count = 0,
  insert_output_count = 0, insert_error_count = 0, insert_scene_count = 0,
  insert_widget_count = 0, insert_tag_count = 0,
  list_indent = 0, list_ordered = 0, list_bullet = 0, list_renumber = 0,
  table_sort_cols_desc = 0, table_normalize = 0,
  table_json_rows = 0, table_json_objs = 0, table_html = 0,
  table_lua = 0, table_list = 0, callouts = 0,
  move_edge = 0, split = 0, join = 0, code_nav = 0,
  move_tab = 0, activate_tab = 0, close_side = 0,
  cell_edge = 0, kind_edge = 0, error_cell = 0,
  content_output = 0, content_scene = 0, content_widgets = 0,
  content_markdown = 0, content_long = 0, content_running = 0,
  copy_md = 0, copy_html = 0, copy_code = 0, export_text = 0, export_code = 0,
  cell_fence = 0, cell_quote = 0, cell_comment = 0, cell_bullets = 0,
  cell_output = 0, cell_numbered = 0, cell_json = 0, cell_html = 0,
  cell_inline = 0, cell_trimmed = 0,
  copy_nb_path = 0, copy_save_dir = 0, copy_exports_dir = 0,
  open_path_custom = 0, save_as = 0,
  copy_all_outputs = 0, export_cell_output = 0, export_all_outputs = 0,
  copy_scene = 0, export_scene = 0,
  expand_outputs = 0, comment_line = 0, shift_line = 0, duplicate_line = 0,
  indent_line = 0,
}
local app = {
  notebooks = { notebook },
  active = 1,
  vim_mode = false,
  show_nvim = false,
  status = "",
  notebook = function(self) return self.notebooks[self.active] end,
  move_cell = function(self, delta) calls.move = calls.move + delta end,
  goto_heading = function(self, delta)
    calls.heading = calls.heading + delta
  end,
  copy_cell_source = function(self) calls.copy = calls.copy + 1 end,
  copy_cell_output = function(self) calls.copy_output = calls.copy_output + 1 end,
  run_all_below = function(self) calls.run_below = calls.run_below + 1 end,
  run_all_above = function(self) calls.run_above = calls.run_above + 1 end,
  run_next = function(self) calls.run_next = calls.run_next + 1 end,
  run_and_insert = function(self) calls.run_insert = calls.run_insert + 1 end,
  clear_and_rerun = function(self) calls.clear_rerun = calls.clear_rerun + 1 end,
  toggle_markdown_block = function(self, kind)
    if kind == "quote" then calls.quote = calls.quote + 1
    elseif kind == "bullet" then calls.bullet = calls.bullet + 1
    elseif kind == "ordered" then calls.ordered = calls.ordered + 1 end
  end,
  cycle_markdown_heading = function(self)
    calls.cycle_heading = calls.cycle_heading + 1
  end,
  insert_markdown_link = function(self, url)
    calls.link = calls.link + 1; calls.link_url = url
  end,
  toggle_task_item = function(self) calls.task_item = calls.task_item + 1 end,
  insert_markdown_block = function(self, kind, language)
    if kind == "rule" then calls.rule = calls.rule + 1
    elseif kind == "code" then
      calls.code_block = calls.code_block + 1; calls.code_language = language
    elseif kind == "table" then calls.table = calls.table + 1 end
  end,
  insert_footnote = function(self) calls.footnote = calls.footnote + 1 end,
  move_cell_edge = function(self, edge) calls.move_edge = calls.move_edge + 1 end,
  word_to_bold = function(self) calls.word_bold = calls.word_bold + 1 end,
  word_to_italic = function(self) calls.word_italic = calls.word_italic + 1 end,
  word_to_code = function(self) calls.word_code = calls.word_code + 1 end,
  word_to_strike = function(self) calls.word_strike = calls.word_strike + 1 end,
  word_to_highlight = function(self) calls.word_highlight = calls.word_highlight + 1 end,
  duplicate_current_word = function(self) calls.word_duplicate = calls.word_duplicate + 1 end,
  delete_current_word = function(self) calls.word_delete = calls.word_delete + 1 end,
  reverse_current_word = function(self) calls.word_reverse = calls.word_reverse + 1 end,
  word_to_snake = function(self) calls.word_snake = calls.word_snake + 1 end,
  word_to_kebab = function(self) calls.word_kebab = calls.word_kebab + 1 end,
  word_to_camel = function(self) calls.word_camel = calls.word_camel + 1 end,
  word_to_pascal = function(self) calls.word_pascal = calls.word_pascal + 1 end,
  word_to_constant = function(self) calls.word_constant = calls.word_constant + 1 end,
  word_double_quote = function(self) calls.word_dquote = calls.word_dquote + 1 end,
  word_single_quote = function(self) calls.word_squote = calls.word_squote + 1 end,
  word_parentheses = function(self) calls.word_parens = calls.word_parens + 1 end,
  word_brackets = function(self) calls.word_brackets = calls.word_brackets + 1 end,
  word_braces = function(self) calls.word_braces = calls.word_braces + 1 end,
  next_word_occurrence = function(self) calls.occ_next = calls.occ_next + 1 end,
  previous_word_occurrence = function(self) calls.occ_prev = calls.occ_prev + 1 end,
  insert_word_occurrence_count = function(self) calls.occ_count = calls.occ_count + 1 end,
  insert_unique_word_count = function(self) calls.unique_words = calls.unique_words + 1 end,
  insert_most_frequent_word = function(self) calls.frequent_word = calls.frequent_word + 1 end,
  copy_word_plain = function(self) calls.copy_word = calls.copy_word + 1 end,
  cut_current_word = function(self) calls.cut_word = calls.cut_word + 1 end,
  copy_word_json = function(self) calls.copy_word_json = calls.copy_word_json + 1 end,
  copy_word_code = function(self) calls.copy_word_code = calls.copy_word_code + 1 end,
  copy_word_quote = function(self) calls.copy_word_quote = calls.copy_word_quote + 1 end,
  insert_word_length = function(self) calls.word_length = calls.word_length + 1 end,
  insert_word_letter_count = function(self) calls.word_letters = calls.word_letters + 1 end,
  insert_word_digit_count = function(self) calls.word_digits = calls.word_digits + 1 end,
  insert_word_upper_count = function(self) calls.word_uppers = calls.word_uppers + 1 end,
  insert_word_lower_count = function(self) calls.word_lowers = calls.word_lowers + 1 end,
  duplicate_current_paragraph = function(self) calls.para_duplicate = calls.para_duplicate + 1 end,
  delete_current_paragraph = function(self) calls.para_delete = calls.para_delete + 1 end,
  reverse_paragraphs = function(self) calls.para_reverse = calls.para_reverse + 1 end,
  sort_paragraphs = function(self) calls.para_sort = calls.para_sort + 1 end,
  dedupe_paragraphs = function(self) calls.para_dedupe = calls.para_dedupe + 1 end,
  insert_paragraph_count = function(self) calls.para_count = calls.para_count + 1 end,
  insert_paragraph_word_count = function(self) calls.para_words = calls.para_words + 1 end,
  insert_paragraph_average = function(self) calls.para_average = calls.para_average + 1 end,
  insert_longest_paragraph_words = function(self) calls.para_longest_words = calls.para_longest_words + 1 end,
  insert_longest_paragraph_text = function(self) calls.para_longest_text = calls.para_longest_text + 1 end,
  move_paragraph = function(self, delta)
    if delta < 0 then calls.para_up = calls.para_up + 1
    else calls.para_down = calls.para_down + 1 end
  end,
  merge_paragraph_with = function(self, delta)
    if delta < 0 then calls.para_merge_prev = calls.para_merge_prev + 1
    else calls.para_merge_next = calls.para_merge_next + 1 end
  end,
  merge_all_paragraphs = function(self) calls.para_merge_all = calls.para_merge_all + 1 end,
  paragraph_to_quote = function(self) calls.para_quote = calls.para_quote + 1 end,
  section_parent = function(self) calls.section_parent = calls.section_parent + 1 end,
  section_next_sibling = function(self) calls.section_next_sibling = calls.section_next_sibling + 1 end,
  section_previous_sibling = function(self) calls.section_prev_sibling = calls.section_prev_sibling + 1 end,
  section_first_child = function(self) calls.section_first_child = calls.section_first_child + 1 end,
  section_last_child = function(self) calls.section_last_child = calls.section_last_child + 1 end,
  select_section_start = function(self) calls.section_start = calls.section_start + 1 end,
  select_section_end = function(self) calls.section_end = calls.section_end + 1 end,
  copy_section = function(self) calls.section_copy = calls.section_copy + 1 end,
  insert_section_characters = function(self) calls.section_chars = calls.section_chars + 1 end,
  insert_section_markdown_links = function(self) calls.section_md_links = calls.section_md_links + 1 end,
  capitalize_section_body_sentences = function(self) calls.section_body_capitalize = calls.section_body_capitalize + 1 end,
  add_section_body_period = function(self) calls.section_body_add_period = calls.section_body_add_period + 1 end,
  remove_section_body_space_before_punctuation = function(self) calls.section_body_space_before_punct = calls.section_body_space_before_punct + 1 end,
  fix_section_body_space_after_sentence = function(self) calls.section_body_space_after_sentence = calls.section_body_space_after_sentence + 1 end,
  trim_section_body_line_ends = function(self) calls.section_body_trim_line_ends = calls.section_body_trim_line_ends + 1 end,
  insert_section_body_first_blank_line = function(self) calls.section_body_first_blank_line = calls.section_body_first_blank_line + 1 end,
  insert_section_body_last_blank_line = function(self) calls.section_body_last_blank_line = calls.section_body_last_blank_line + 1 end,
  insert_section_body_first_indented_line = function(self) calls.section_body_first_indented_line = calls.section_body_first_indented_line + 1 end,
  insert_section_body_first_trailing_line = function(self) calls.section_body_first_trailing_line = calls.section_body_first_trailing_line + 1 end,
  insert_section_body_first_tab_line = function(self) calls.section_body_first_tab_line = calls.section_body_first_tab_line + 1 end,
  insert_section_body_blank_percentage = function(self) calls.section_body_blank_pct = calls.section_body_blank_pct + 1 end,
  insert_section_body_nonblank_percentage = function(self) calls.section_body_nonblank_pct = calls.section_body_nonblank_pct + 1 end,
  insert_section_body_indented_percentage = function(self) calls.section_body_indented_pct = calls.section_body_indented_pct + 1 end,
  insert_section_body_trailing_percentage = function(self) calls.section_body_trailing_pct = calls.section_body_trailing_pct + 1 end,
  insert_section_body_tabs_percentage = function(self) calls.section_body_tabs_pct = calls.section_body_tabs_pct + 1 end,
  trim_section_body_leading_blanks = function(self) calls.section_body_trim_leading_blanks = calls.section_body_trim_leading_blanks + 1 end,
  collapse_section_body_blanks = function(self) calls.section_body_collapse_blanks = calls.section_body_collapse_blanks + 1 end,
  remove_section_body_blanks = function(self) calls.section_body_remove_blanks = calls.section_body_remove_blanks + 1 end,
  blank_after_section_heading = function(self) calls.section_body_blank_after_heading = calls.section_body_blank_after_heading + 1 end,
  unblank_after_section_heading = function(self) calls.section_body_unblank_after_heading = calls.section_body_unblank_after_heading + 1 end,
  indent_section_body = function(self) calls.section_body_indent = calls.section_body_indent + 1 end,
  outdent_section_body = function(self) calls.section_body_outdent = calls.section_body_outdent + 1 end,
  trim_section_body_trailing = function(self) calls.section_body_trim_trailing = calls.section_body_trim_trailing + 1 end,
  trim_section_body_leading = function(self) calls.section_body_trim_leading = calls.section_body_trim_leading + 1 end,
  expand_section_body_tabs = function(self) calls.section_body_expand_tabs = calls.section_body_expand_tabs + 1 end,
  insert_section_body_first_line_indent = function(self) calls.section_body_first_line_indent = calls.section_body_first_line_indent + 1 end,
  insert_section_body_last_line_indent = function(self) calls.section_body_last_line_indent = calls.section_body_last_line_indent + 1 end,
  insert_section_body_shortest_line_indent = function(self) calls.section_body_short_line_indent = calls.section_body_short_line_indent + 1 end,
  insert_section_body_longest_line_indent = function(self) calls.section_body_long_line_indent = calls.section_body_long_line_indent + 1 end,
  insert_section_body_average_line_indent = function(self) calls.section_body_avg_line_indent = calls.section_body_avg_line_indent + 1 end,
  insert_section_body_overview_csv = function(self) calls.section_body_ins_overview_csv = calls.section_body_ins_overview_csv + 1 end,
  insert_section_body_line_csv = function(self) calls.section_body_ins_line_csv = calls.section_body_ins_line_csv + 1 end,
  insert_section_body_vocabulary_csv = function(self) calls.section_body_ins_vocab_csv = calls.section_body_ins_vocab_csv + 1 end,
  insert_section_body_sentence_csv = function(self) calls.section_body_ins_sentence_csv = calls.section_body_ins_sentence_csv + 1 end,
  insert_section_body_paragraph_csv = function(self) calls.section_body_ins_paragraph_csv = calls.section_body_ins_paragraph_csv + 1 end,
  insert_section_body_tiny_sentence_count = function(self) calls.section_body_tiny_sentence_count = calls.section_body_tiny_sentence_count + 1 end,
  insert_section_body_short_sentence_count = function(self) calls.section_body_short_sentence_count = calls.section_body_short_sentence_count + 1 end,
  insert_section_body_medium_sentence_count = function(self) calls.section_body_medium_sentence_count = calls.section_body_medium_sentence_count + 1 end,
  insert_section_body_long_sentence_band_count = function(self) calls.section_body_long_sentence_band_count = calls.section_body_long_sentence_band_count + 1 end,
  insert_section_body_huge_sentence_count = function(self) calls.section_body_huge_sentence_count = calls.section_body_huge_sentence_count + 1 end,
  insert_section_body_tiny_sentence_percentage = function(self) calls.section_body_tiny_sentence_pct = calls.section_body_tiny_sentence_pct + 1 end,
  insert_section_body_short_sentence_percentage = function(self) calls.section_body_short_sentence_pct = calls.section_body_short_sentence_pct + 1 end,
  insert_section_body_medium_sentence_percentage = function(self) calls.section_body_medium_sentence_pct = calls.section_body_medium_sentence_pct + 1 end,
  insert_section_body_long_sentence_band_percentage = function(self) calls.section_body_long_sentence_band_pct = calls.section_body_long_sentence_band_pct + 1 end,
  insert_section_body_huge_sentence_percentage = function(self) calls.section_body_huge_sentence_pct = calls.section_body_huge_sentence_pct + 1 end,
  keep_section_body_tiny_sentences = function(self) calls.section_body_keep_tiny_sentences = calls.section_body_keep_tiny_sentences + 1 end,
  keep_section_body_short_sentences = function(self) calls.section_body_keep_short_sentences = calls.section_body_keep_short_sentences + 1 end,
  keep_section_body_medium_sentences = function(self) calls.section_body_keep_medium_sentences = calls.section_body_keep_medium_sentences + 1 end,
  keep_section_body_long_sentences_band = function(self) calls.section_body_keep_long_sentences_band = calls.section_body_keep_long_sentences_band + 1 end,
  keep_section_body_huge_sentences = function(self) calls.section_body_keep_huge_sentences = calls.section_body_keep_huge_sentences + 1 end,
  remove_section_body_tiny_sentences = function(self) calls.section_body_remove_tiny_sentences = calls.section_body_remove_tiny_sentences + 1 end,
  remove_section_body_short_sentences = function(self) calls.section_body_remove_short_sentences = calls.section_body_remove_short_sentences + 1 end,
  remove_section_body_medium_sentences = function(self) calls.section_body_remove_medium_sentences = calls.section_body_remove_medium_sentences + 1 end,
  remove_section_body_long_sentences_band = function(self) calls.section_body_remove_long_sentences_band = calls.section_body_remove_long_sentences_band + 1 end,
  remove_section_body_huge_sentences = function(self) calls.section_body_remove_huge_sentences = calls.section_body_remove_huge_sentences + 1 end,
  insert_section_body_tiny_sentences = function(self) calls.section_body_insert_tiny_sentences = calls.section_body_insert_tiny_sentences + 1 end,
  insert_section_body_short_sentences = function(self) calls.section_body_insert_short_sentences = calls.section_body_insert_short_sentences + 1 end,
  insert_section_body_medium_sentences = function(self) calls.section_body_insert_medium_sentences = calls.section_body_insert_medium_sentences + 1 end,
  insert_section_body_long_sentences_band = function(self) calls.section_body_insert_long_sentences_band = calls.section_body_insert_long_sentences_band + 1 end,
  insert_section_body_huge_sentences = function(self) calls.section_body_insert_huge_sentences = calls.section_body_insert_huge_sentences + 1 end,
  keep_section_body_up_to_40_char_sentences = function(self) calls.section_body_keep_up_to_40_char_sentences = calls.section_body_keep_up_to_40_char_sentences + 1 end,
  keep_section_body_41_80_char_sentences = function(self) calls.section_body_keep_41_80_char_sentences = calls.section_body_keep_41_80_char_sentences + 1 end,
  keep_section_body_81_120_char_sentences = function(self) calls.section_body_keep_81_120_char_sentences = calls.section_body_keep_81_120_char_sentences + 1 end,
  keep_section_body_121_200_char_sentences = function(self) calls.section_body_keep_121_200_char_sentences = calls.section_body_keep_121_200_char_sentences + 1 end,
  keep_section_body_over_200_char_sentences = function(self) calls.section_body_keep_over_200_char_sentences = calls.section_body_keep_over_200_char_sentences + 1 end,
  remove_section_body_up_to_40_char_sentences = function(self) calls.section_body_remove_up_to_40_char_sentences = calls.section_body_remove_up_to_40_char_sentences + 1 end,
  remove_section_body_41_80_char_sentences = function(self) calls.section_body_remove_41_80_char_sentences = calls.section_body_remove_41_80_char_sentences + 1 end,
  remove_section_body_81_120_char_sentences = function(self) calls.section_body_remove_81_120_char_sentences = calls.section_body_remove_81_120_char_sentences + 1 end,
  remove_section_body_121_200_char_sentences = function(self) calls.section_body_remove_121_200_char_sentences = calls.section_body_remove_121_200_char_sentences + 1 end,
  remove_section_body_over_200_char_sentences = function(self) calls.section_body_remove_over_200_char_sentences = calls.section_body_remove_over_200_char_sentences + 1 end,
  insert_section_body_up_to_40_char_sentence_percentage = function(self) calls.section_body_up_to_40_char_sentence_pct = calls.section_body_up_to_40_char_sentence_pct + 1 end,
  insert_section_body_41_80_char_sentence_percentage = function(self) calls.section_body_41_80_char_sentence_pct = calls.section_body_41_80_char_sentence_pct + 1 end,
  insert_section_body_81_120_char_sentence_percentage = function(self) calls.section_body_81_120_char_sentence_pct = calls.section_body_81_120_char_sentence_pct + 1 end,
  insert_section_body_121_200_char_sentence_percentage = function(self) calls.section_body_121_200_char_sentence_pct = calls.section_body_121_200_char_sentence_pct + 1 end,
  insert_section_body_over_200_char_sentence_percentage = function(self) calls.section_body_over_200_char_sentence_pct = calls.section_body_over_200_char_sentence_pct + 1 end,
  insert_section_body_up_to_40_char_sentence_count = function(self) calls.section_body_up_to_40_char_sentence_count = calls.section_body_up_to_40_char_sentence_count + 1 end,
  insert_section_body_41_80_char_sentence_count = function(self) calls.section_body_41_80_char_sentence_count = calls.section_body_41_80_char_sentence_count + 1 end,
  insert_section_body_81_120_char_sentence_count = function(self) calls.section_body_81_120_char_sentence_count = calls.section_body_81_120_char_sentence_count + 1 end,
  insert_section_body_121_200_char_sentence_count = function(self) calls.section_body_121_200_char_sentence_count = calls.section_body_121_200_char_sentence_count + 1 end,
  insert_section_body_over_200_char_sentence_count = function(self) calls.section_body_over_200_char_sentence_count = calls.section_body_over_200_char_sentence_count + 1 end,
  insert_section_body_up_to_40_char_sentences = function(self) calls.section_body_insert_up_to_40_char_sentences = calls.section_body_insert_up_to_40_char_sentences + 1 end,
  insert_section_body_41_80_char_sentences = function(self) calls.section_body_insert_41_80_char_sentences = calls.section_body_insert_41_80_char_sentences + 1 end,
  insert_section_body_81_120_char_sentences = function(self) calls.section_body_insert_81_120_char_sentences = calls.section_body_insert_81_120_char_sentences + 1 end,
  insert_section_body_121_200_char_sentences = function(self) calls.section_body_insert_121_200_char_sentences = calls.section_body_insert_121_200_char_sentences + 1 end,
  insert_section_body_over_200_char_sentences = function(self) calls.section_body_insert_over_200_char_sentences = calls.section_body_insert_over_200_char_sentences + 1 end,
  copy_section_body_up_to_40_char_sentences = function(self) calls.section_body_copy_up_to_40_char_sentences = calls.section_body_copy_up_to_40_char_sentences + 1 end,
  copy_section_body_41_80_char_sentences = function(self) calls.section_body_copy_41_80_char_sentences = calls.section_body_copy_41_80_char_sentences + 1 end,
  copy_section_body_81_120_char_sentences = function(self) calls.section_body_copy_81_120_char_sentences = calls.section_body_copy_81_120_char_sentences + 1 end,
  copy_section_body_121_200_char_sentences = function(self) calls.section_body_copy_121_200_char_sentences = calls.section_body_copy_121_200_char_sentences + 1 end,
  copy_section_body_over_200_char_sentences = function(self) calls.section_body_copy_over_200_char_sentences = calls.section_body_copy_over_200_char_sentences + 1 end,
  copy_section_body_tiny_sentences = function(self) calls.section_body_copy_tiny_sentences = calls.section_body_copy_tiny_sentences + 1 end,
  copy_section_body_short_sentences = function(self) calls.section_body_copy_short_sentences = calls.section_body_copy_short_sentences + 1 end,
  copy_section_body_medium_sentences = function(self) calls.section_body_copy_medium_sentences = calls.section_body_copy_medium_sentences + 1 end,
  copy_section_body_long_sentences_band = function(self) calls.section_body_copy_long_sentences_band = calls.section_body_copy_long_sentences_band + 1 end,
  copy_section_body_huge_sentences = function(self) calls.section_body_copy_huge_sentences = calls.section_body_copy_huge_sentences + 1 end,
  keep_section_body_one_line_paragraphs = function(self) calls.section_body_keep_one_line_paragraphs = calls.section_body_keep_one_line_paragraphs + 1 end,
  keep_section_body_two_line_paragraphs = function(self) calls.section_body_keep_two_line_paragraphs = calls.section_body_keep_two_line_paragraphs + 1 end,
  keep_section_body_three_to_five_line_paragraphs = function(self) calls.section_body_keep_three_five_line_paragraphs = calls.section_body_keep_three_five_line_paragraphs + 1 end,
  keep_section_body_six_to_ten_line_paragraphs = function(self) calls.section_body_keep_six_ten_line_paragraphs = calls.section_body_keep_six_ten_line_paragraphs + 1 end,
  keep_section_body_eleven_plus_line_paragraphs = function(self) calls.section_body_keep_eleven_plus_line_paragraphs = calls.section_body_keep_eleven_plus_line_paragraphs + 1 end,
  remove_section_body_one_line_paragraphs = function(self) calls.section_body_remove_one_line_paragraphs = calls.section_body_remove_one_line_paragraphs + 1 end,
  remove_section_body_two_line_paragraphs = function(self) calls.section_body_remove_two_line_paragraphs = calls.section_body_remove_two_line_paragraphs + 1 end,
  remove_section_body_three_to_five_line_paragraphs = function(self) calls.section_body_remove_three_five_line_paragraphs = calls.section_body_remove_three_five_line_paragraphs + 1 end,
  remove_section_body_six_to_ten_line_paragraphs = function(self) calls.section_body_remove_six_ten_line_paragraphs = calls.section_body_remove_six_ten_line_paragraphs + 1 end,
  remove_section_body_eleven_plus_line_paragraphs = function(self) calls.section_body_remove_eleven_plus_line_paragraphs = calls.section_body_remove_eleven_plus_line_paragraphs + 1 end,
  insert_section_body_one_line_paragraphs = function(self) calls.section_body_insert_one_line_paragraphs = calls.section_body_insert_one_line_paragraphs + 1 end,
  insert_section_body_two_line_paragraphs = function(self) calls.section_body_insert_two_line_paragraphs = calls.section_body_insert_two_line_paragraphs + 1 end,
  insert_section_body_three_to_five_line_paragraphs = function(self) calls.section_body_insert_three_five_line_paragraphs = calls.section_body_insert_three_five_line_paragraphs + 1 end,
  insert_section_body_six_to_ten_line_paragraphs = function(self) calls.section_body_insert_six_ten_line_paragraphs = calls.section_body_insert_six_ten_line_paragraphs + 1 end,
  insert_section_body_eleven_plus_line_paragraphs = function(self) calls.section_body_insert_eleven_plus_line_paragraphs = calls.section_body_insert_eleven_plus_line_paragraphs + 1 end,
  insert_section_body_1_10_word_paragraph_percentage = function(self) calls.section_body_paragraph_pct_1_10_words = calls.section_body_paragraph_pct_1_10_words + 1 end,
  insert_section_body_11_25_word_paragraph_percentage = function(self) calls.section_body_paragraph_pct_11_25_words = calls.section_body_paragraph_pct_11_25_words + 1 end,
  insert_section_body_26_50_word_paragraph_percentage = function(self) calls.section_body_paragraph_pct_26_50_words = calls.section_body_paragraph_pct_26_50_words + 1 end,
  insert_section_body_51_100_word_paragraph_percentage = function(self) calls.section_body_paragraph_pct_51_100_words = calls.section_body_paragraph_pct_51_100_words + 1 end,
  insert_section_body_101_plus_word_paragraph_percentage = function(self) calls.section_body_paragraph_pct_101_plus_words = calls.section_body_paragraph_pct_101_plus_words + 1 end,
  insert_section_body_1_10_word_paragraph_count = function(self) calls.section_body_paragraph_count_1_10_words = calls.section_body_paragraph_count_1_10_words + 1 end,
  insert_section_body_11_25_word_paragraph_count = function(self) calls.section_body_paragraph_count_11_25_words = calls.section_body_paragraph_count_11_25_words + 1 end,
  insert_section_body_26_50_word_paragraph_count = function(self) calls.section_body_paragraph_count_26_50_words = calls.section_body_paragraph_count_26_50_words + 1 end,
  insert_section_body_51_100_word_paragraph_count = function(self) calls.section_body_paragraph_count_51_100_words = calls.section_body_paragraph_count_51_100_words + 1 end,
  insert_section_body_101_plus_word_paragraph_count = function(self) calls.section_body_paragraph_count_101_plus_words = calls.section_body_paragraph_count_101_plus_words + 1 end,
  keep_section_body_paragraphs_1_10_words = function(self) calls.section_body_keep_paragraphs_1_10_words = calls.section_body_keep_paragraphs_1_10_words + 1 end,
  keep_section_body_paragraphs_11_25_words = function(self) calls.section_body_keep_paragraphs_11_25_words = calls.section_body_keep_paragraphs_11_25_words + 1 end,
  keep_section_body_paragraphs_26_50_words = function(self) calls.section_body_keep_paragraphs_26_50_words = calls.section_body_keep_paragraphs_26_50_words + 1 end,
  keep_section_body_paragraphs_51_100_words = function(self) calls.section_body_keep_paragraphs_51_100_words = calls.section_body_keep_paragraphs_51_100_words + 1 end,
  keep_section_body_paragraphs_101_plus_words = function(self) calls.section_body_keep_paragraphs_101_plus_words = calls.section_body_keep_paragraphs_101_plus_words + 1 end,
  remove_section_body_paragraphs_1_10_words = function(self) calls.section_body_remove_paragraphs_1_10_words = calls.section_body_remove_paragraphs_1_10_words + 1 end,
  remove_section_body_paragraphs_11_25_words = function(self) calls.section_body_remove_paragraphs_11_25_words = calls.section_body_remove_paragraphs_11_25_words + 1 end,
  remove_section_body_paragraphs_26_50_words = function(self) calls.section_body_remove_paragraphs_26_50_words = calls.section_body_remove_paragraphs_26_50_words + 1 end,
  remove_section_body_paragraphs_51_100_words = function(self) calls.section_body_remove_paragraphs_51_100_words = calls.section_body_remove_paragraphs_51_100_words + 1 end,
  remove_section_body_paragraphs_101_plus_words = function(self) calls.section_body_remove_paragraphs_101_plus_words = calls.section_body_remove_paragraphs_101_plus_words + 1 end,
  insert_section_body_paragraphs_1_10_words = function(self) calls.section_body_insert_paragraphs_1_10_words = calls.section_body_insert_paragraphs_1_10_words + 1 end,
  insert_section_body_paragraphs_11_25_words = function(self) calls.section_body_insert_paragraphs_11_25_words = calls.section_body_insert_paragraphs_11_25_words + 1 end,
  insert_section_body_paragraphs_26_50_words = function(self) calls.section_body_insert_paragraphs_26_50_words = calls.section_body_insert_paragraphs_26_50_words + 1 end,
  insert_section_body_paragraphs_51_100_words = function(self) calls.section_body_insert_paragraphs_51_100_words = calls.section_body_insert_paragraphs_51_100_words + 1 end,
  insert_section_body_paragraphs_101_plus_words = function(self) calls.section_body_insert_paragraphs_101_plus_words = calls.section_body_insert_paragraphs_101_plus_words + 1 end,
  keep_section_body_one_sentence_paragraphs = function(self) calls.section_body_keep_one_sentence_paragraphs = calls.section_body_keep_one_sentence_paragraphs + 1 end,
  keep_section_body_two_sentence_paragraphs = function(self) calls.section_body_keep_two_sentence_paragraphs = calls.section_body_keep_two_sentence_paragraphs + 1 end,
  keep_section_body_three_to_five_sentence_paragraphs = function(self) calls.section_body_keep_three_five_sentence_paragraphs = calls.section_body_keep_three_five_sentence_paragraphs + 1 end,
  keep_section_body_six_to_ten_sentence_paragraphs = function(self) calls.section_body_keep_six_ten_sentence_paragraphs = calls.section_body_keep_six_ten_sentence_paragraphs + 1 end,
  keep_section_body_eleven_plus_sentence_paragraphs = function(self) calls.section_body_keep_eleven_plus_sentence_paragraphs = calls.section_body_keep_eleven_plus_sentence_paragraphs + 1 end,
  remove_section_body_one_sentence_paragraphs = function(self) calls.section_body_remove_one_sentence_paragraphs = calls.section_body_remove_one_sentence_paragraphs + 1 end,
  remove_section_body_two_sentence_paragraphs = function(self) calls.section_body_remove_two_sentence_paragraphs = calls.section_body_remove_two_sentence_paragraphs + 1 end,
  remove_section_body_three_to_five_sentence_paragraphs = function(self) calls.section_body_remove_three_five_sentence_paragraphs = calls.section_body_remove_three_five_sentence_paragraphs + 1 end,
  remove_section_body_six_to_ten_sentence_paragraphs = function(self) calls.section_body_remove_six_ten_sentence_paragraphs = calls.section_body_remove_six_ten_sentence_paragraphs + 1 end,
  remove_section_body_eleven_plus_sentence_paragraphs = function(self) calls.section_body_remove_eleven_plus_sentence_paragraphs = calls.section_body_remove_eleven_plus_sentence_paragraphs + 1 end,
  insert_section_body_one_sentence_paragraph_percentage = function(self) calls.section_body_one_sentence_paragraph_pct = calls.section_body_one_sentence_paragraph_pct + 1 end,
  insert_section_body_two_sentence_paragraph_percentage = function(self) calls.section_body_two_sentence_paragraph_pct = calls.section_body_two_sentence_paragraph_pct + 1 end,
  insert_section_body_three_to_five_sentence_paragraph_percentage = function(self) calls.section_body_three_five_sentence_paragraph_pct = calls.section_body_three_five_sentence_paragraph_pct + 1 end,
  insert_section_body_six_to_ten_sentence_paragraph_percentage = function(self) calls.section_body_six_ten_sentence_paragraph_pct = calls.section_body_six_ten_sentence_paragraph_pct + 1 end,
  insert_section_body_eleven_plus_sentence_paragraph_percentage = function(self) calls.section_body_eleven_plus_sentence_paragraph_pct = calls.section_body_eleven_plus_sentence_paragraph_pct + 1 end,
  insert_section_body_one_sentence_paragraph_count = function(self) calls.section_body_one_sentence_paragraph_count = calls.section_body_one_sentence_paragraph_count + 1 end,
  insert_section_body_two_sentence_paragraph_count = function(self) calls.section_body_two_sentence_paragraph_count = calls.section_body_two_sentence_paragraph_count + 1 end,
  insert_section_body_three_to_five_sentence_paragraph_count = function(self) calls.section_body_three_five_sentence_paragraph_count = calls.section_body_three_five_sentence_paragraph_count + 1 end,
  insert_section_body_six_to_ten_sentence_paragraph_count = function(self) calls.section_body_six_ten_sentence_paragraph_count = calls.section_body_six_ten_sentence_paragraph_count + 1 end,
  insert_section_body_eleven_plus_sentence_paragraph_count = function(self) calls.section_body_eleven_plus_sentence_paragraph_count = calls.section_body_eleven_plus_sentence_paragraph_count + 1 end,
  insert_section_body_one_sentence_paragraphs = function(self) calls.section_body_insert_one_sentence_paragraphs = calls.section_body_insert_one_sentence_paragraphs + 1 end,
  insert_section_body_two_sentence_paragraphs = function(self) calls.section_body_insert_two_sentence_paragraphs = calls.section_body_insert_two_sentence_paragraphs + 1 end,
  insert_section_body_three_to_five_sentence_paragraphs = function(self) calls.section_body_insert_three_five_sentence_paragraphs = calls.section_body_insert_three_five_sentence_paragraphs + 1 end,
  insert_section_body_six_to_ten_sentence_paragraphs = function(self) calls.section_body_insert_six_ten_sentence_paragraphs = calls.section_body_insert_six_ten_sentence_paragraphs + 1 end,
  insert_section_body_eleven_plus_sentence_paragraphs = function(self) calls.section_body_insert_eleven_plus_sentence_paragraphs = calls.section_body_insert_eleven_plus_sentence_paragraphs + 1 end,
  keep_section_body_up_to_80_char_paragraphs = function(self) calls.section_body_keep_up_to_80_char_paragraphs = calls.section_body_keep_up_to_80_char_paragraphs + 1 end,
  keep_section_body_81_200_char_paragraphs = function(self) calls.section_body_keep_81_200_char_paragraphs = calls.section_body_keep_81_200_char_paragraphs + 1 end,
  keep_section_body_201_500_char_paragraphs = function(self) calls.section_body_keep_201_500_char_paragraphs = calls.section_body_keep_201_500_char_paragraphs + 1 end,
  keep_section_body_501_1000_char_paragraphs = function(self) calls.section_body_keep_501_1000_char_paragraphs = calls.section_body_keep_501_1000_char_paragraphs + 1 end,
  keep_section_body_over_1000_char_paragraphs = function(self) calls.section_body_keep_over_1000_char_paragraphs = calls.section_body_keep_over_1000_char_paragraphs + 1 end,
  remove_section_body_up_to_80_char_paragraphs = function(self) calls.section_body_remove_up_to_80_char_paragraphs = calls.section_body_remove_up_to_80_char_paragraphs + 1 end,
  remove_section_body_81_200_char_paragraphs = function(self) calls.section_body_remove_81_200_char_paragraphs = calls.section_body_remove_81_200_char_paragraphs + 1 end,
  remove_section_body_201_500_char_paragraphs = function(self) calls.section_body_remove_201_500_char_paragraphs = calls.section_body_remove_201_500_char_paragraphs + 1 end,
  remove_section_body_501_1000_char_paragraphs = function(self) calls.section_body_remove_501_1000_char_paragraphs = calls.section_body_remove_501_1000_char_paragraphs + 1 end,
  remove_section_body_over_1000_char_paragraphs = function(self) calls.section_body_remove_over_1000_char_paragraphs = calls.section_body_remove_over_1000_char_paragraphs + 1 end,
  insert_section_body_up_to_80_char_paragraph_percentage = function(self) calls.section_body_up_to_80_char_paragraph_pct = calls.section_body_up_to_80_char_paragraph_pct + 1 end,
  insert_section_body_81_200_char_paragraph_percentage = function(self) calls.section_body_81_200_char_paragraph_pct = calls.section_body_81_200_char_paragraph_pct + 1 end,
  insert_section_body_201_500_char_paragraph_percentage = function(self) calls.section_body_201_500_char_paragraph_pct = calls.section_body_201_500_char_paragraph_pct + 1 end,
  insert_section_body_501_1000_char_paragraph_percentage = function(self) calls.section_body_501_1000_char_paragraph_pct = calls.section_body_501_1000_char_paragraph_pct + 1 end,
  insert_section_body_over_1000_char_paragraph_percentage = function(self) calls.section_body_over_1000_char_paragraph_pct = calls.section_body_over_1000_char_paragraph_pct + 1 end,
  insert_section_body_up_to_80_char_paragraph_count = function(self) calls.section_body_up_to_80_char_paragraph_count = calls.section_body_up_to_80_char_paragraph_count + 1 end,
  insert_section_body_81_200_char_paragraph_count = function(self) calls.section_body_81_200_char_paragraph_count = calls.section_body_81_200_char_paragraph_count + 1 end,
  insert_section_body_201_500_char_paragraph_count = function(self) calls.section_body_201_500_char_paragraph_count = calls.section_body_201_500_char_paragraph_count + 1 end,
  insert_section_body_501_1000_char_paragraph_count = function(self) calls.section_body_501_1000_char_paragraph_count = calls.section_body_501_1000_char_paragraph_count + 1 end,
  insert_section_body_over_1000_char_paragraph_count = function(self) calls.section_body_over_1000_char_paragraph_count = calls.section_body_over_1000_char_paragraph_count + 1 end,
  insert_section_body_up_to_80_char_paragraphs = function(self) calls.section_body_insert_up_to_80_char_paragraphs = calls.section_body_insert_up_to_80_char_paragraphs + 1 end,
  insert_section_body_81_200_char_paragraphs = function(self) calls.section_body_insert_81_200_char_paragraphs = calls.section_body_insert_81_200_char_paragraphs + 1 end,
  insert_section_body_201_500_char_paragraphs = function(self) calls.section_body_insert_201_500_char_paragraphs = calls.section_body_insert_201_500_char_paragraphs + 1 end,
  insert_section_body_501_1000_char_paragraphs = function(self) calls.section_body_insert_501_1000_char_paragraphs = calls.section_body_insert_501_1000_char_paragraphs + 1 end,
  insert_section_body_over_1000_char_paragraphs = function(self) calls.section_body_insert_over_1000_char_paragraphs = calls.section_body_insert_over_1000_char_paragraphs + 1 end,
  copy_section_body_up_to_80_char_paragraphs = function(self) calls.section_body_copy_up_to_80_char_paragraphs = calls.section_body_copy_up_to_80_char_paragraphs + 1 end,
  copy_section_body_81_200_char_paragraphs = function(self) calls.section_body_copy_81_200_char_paragraphs = calls.section_body_copy_81_200_char_paragraphs + 1 end,
  copy_section_body_201_500_char_paragraphs = function(self) calls.section_body_copy_201_500_char_paragraphs = calls.section_body_copy_201_500_char_paragraphs + 1 end,
  copy_section_body_501_1000_char_paragraphs = function(self) calls.section_body_copy_501_1000_char_paragraphs = calls.section_body_copy_501_1000_char_paragraphs + 1 end,
  copy_section_body_over_1000_char_paragraphs = function(self) calls.section_body_copy_over_1000_char_paragraphs = calls.section_body_copy_over_1000_char_paragraphs + 1 end,
  copy_section_body_one_sentence_paragraphs = function(self) calls.section_body_copy_one_sentence_paragraphs = calls.section_body_copy_one_sentence_paragraphs + 1 end,
  copy_section_body_two_sentence_paragraphs = function(self) calls.section_body_copy_two_sentence_paragraphs = calls.section_body_copy_two_sentence_paragraphs + 1 end,
  copy_section_body_three_to_five_sentence_paragraphs = function(self) calls.section_body_copy_three_five_sentence_paragraphs = calls.section_body_copy_three_five_sentence_paragraphs + 1 end,
  copy_section_body_six_to_ten_sentence_paragraphs = function(self) calls.section_body_copy_six_ten_sentence_paragraphs = calls.section_body_copy_six_ten_sentence_paragraphs + 1 end,
  copy_section_body_eleven_plus_sentence_paragraphs = function(self) calls.section_body_copy_eleven_plus_sentence_paragraphs = calls.section_body_copy_eleven_plus_sentence_paragraphs + 1 end,
  copy_section_body_paragraphs_1_10_words = function(self) calls.section_body_copy_paragraphs_1_10_words = calls.section_body_copy_paragraphs_1_10_words + 1 end,
  copy_section_body_paragraphs_11_25_words = function(self) calls.section_body_copy_paragraphs_11_25_words = calls.section_body_copy_paragraphs_11_25_words + 1 end,
  copy_section_body_paragraphs_26_50_words = function(self) calls.section_body_copy_paragraphs_26_50_words = calls.section_body_copy_paragraphs_26_50_words + 1 end,
  copy_section_body_paragraphs_51_100_words = function(self) calls.section_body_copy_paragraphs_51_100_words = calls.section_body_copy_paragraphs_51_100_words + 1 end,
  copy_section_body_paragraphs_101_plus_words = function(self) calls.section_body_copy_paragraphs_101_plus_words = calls.section_body_copy_paragraphs_101_plus_words + 1 end,
  copy_section_body_one_line_paragraphs = function(self) calls.section_body_copy_one_line_paragraphs = calls.section_body_copy_one_line_paragraphs + 1 end,
  copy_section_body_two_line_paragraphs = function(self) calls.section_body_copy_two_line_paragraphs = calls.section_body_copy_two_line_paragraphs + 1 end,
  copy_section_body_three_to_five_line_paragraphs = function(self) calls.section_body_copy_three_five_line_paragraphs = calls.section_body_copy_three_five_line_paragraphs + 1 end,
  copy_section_body_six_to_ten_line_paragraphs = function(self) calls.section_body_copy_six_ten_line_paragraphs = calls.section_body_copy_six_ten_line_paragraphs + 1 end,
  copy_section_body_eleven_plus_line_paragraphs = function(self) calls.section_body_copy_eleven_plus_line_paragraphs = calls.section_body_copy_eleven_plus_line_paragraphs + 1 end,
  insert_section_body_one_line_paragraph_percentage = function(self) calls.section_body_one_line_paragraph_percentage = calls.section_body_one_line_paragraph_percentage + 1 end,
  insert_section_body_two_line_paragraph_percentage = function(self) calls.section_body_two_line_paragraph_percentage = calls.section_body_two_line_paragraph_percentage + 1 end,
  insert_section_body_three_to_five_line_paragraph_percentage = function(self) calls.section_body_three_five_line_paragraph_percentage = calls.section_body_three_five_line_paragraph_percentage + 1 end,
  insert_section_body_six_to_ten_line_paragraph_percentage = function(self) calls.section_body_six_ten_line_paragraph_percentage = calls.section_body_six_ten_line_paragraph_percentage + 1 end,
  insert_section_body_eleven_plus_line_paragraph_percentage = function(self) calls.section_body_eleven_plus_line_paragraph_percentage = calls.section_body_eleven_plus_line_paragraph_percentage + 1 end,
  insert_section_body_one_line_paragraph_count = function(self) calls.section_body_one_line_paragraph_count = calls.section_body_one_line_paragraph_count + 1 end,
  insert_section_body_two_line_paragraph_count = function(self) calls.section_body_two_line_paragraph_count = calls.section_body_two_line_paragraph_count + 1 end,
  insert_section_body_three_to_five_line_paragraph_count = function(self) calls.section_body_three_five_line_paragraph_count = calls.section_body_three_five_line_paragraph_count + 1 end,
  insert_section_body_six_to_ten_line_paragraph_count = function(self) calls.section_body_six_ten_line_paragraph_count = calls.section_body_six_ten_line_paragraph_count + 1 end,
  insert_section_body_eleven_plus_line_paragraph_count = function(self) calls.section_body_eleven_plus_line_paragraph_count = calls.section_body_eleven_plus_line_paragraph_count + 1 end,
  insert_section_body_1_2_words = function(self) calls.section_body_insert_1_2_words = calls.section_body_insert_1_2_words + 1 end,
  insert_section_body_3_4_words = function(self) calls.section_body_insert_3_4_words = calls.section_body_insert_3_4_words + 1 end,
  insert_section_body_5_6_words = function(self) calls.section_body_insert_5_6_words = calls.section_body_insert_5_6_words + 1 end,
  insert_section_body_7_10_words = function(self) calls.section_body_insert_7_10_words = calls.section_body_insert_7_10_words + 1 end,
  insert_section_body_11_plus_words = function(self) calls.section_body_insert_11_plus_words = calls.section_body_insert_11_plus_words + 1 end,
  keep_section_body_1_2_char_words = function(self) calls.section_body_keep_1_2_char_words = calls.section_body_keep_1_2_char_words + 1 end,
  keep_section_body_3_4_char_words = function(self) calls.section_body_keep_3_4_char_words = calls.section_body_keep_3_4_char_words + 1 end,
  keep_section_body_5_6_char_words = function(self) calls.section_body_keep_5_6_char_words = calls.section_body_keep_5_6_char_words + 1 end,
  keep_section_body_7_10_char_words = function(self) calls.section_body_keep_7_10_char_words = calls.section_body_keep_7_10_char_words + 1 end,
  keep_section_body_11_plus_char_words = function(self) calls.section_body_keep_11_plus_char_words = calls.section_body_keep_11_plus_char_words + 1 end,
  remove_section_body_1_2_char_words = function(self) calls.section_body_remove_1_2_char_words = calls.section_body_remove_1_2_char_words + 1 end,
  remove_section_body_3_4_char_words = function(self) calls.section_body_remove_3_4_char_words = calls.section_body_remove_3_4_char_words + 1 end,
  remove_section_body_5_6_char_words = function(self) calls.section_body_remove_5_6_char_words = calls.section_body_remove_5_6_char_words + 1 end,
  remove_section_body_7_10_char_words = function(self) calls.section_body_remove_7_10_char_words = calls.section_body_remove_7_10_char_words + 1 end,
  remove_section_body_11_plus_char_words = function(self) calls.section_body_remove_11_plus_char_words = calls.section_body_remove_11_plus_char_words + 1 end,
  copy_section_body_1_2_words = function(self) calls.section_body_copy_1_2_words = calls.section_body_copy_1_2_words + 1 end,
  copy_section_body_3_4_words = function(self) calls.section_body_copy_3_4_words = calls.section_body_copy_3_4_words + 1 end,
  copy_section_body_5_6_words = function(self) calls.section_body_copy_5_6_words = calls.section_body_copy_5_6_words + 1 end,
  copy_section_body_7_10_words = function(self) calls.section_body_copy_7_10_words = calls.section_body_copy_7_10_words + 1 end,
  copy_section_body_11_plus_words = function(self) calls.section_body_copy_11_plus_words = calls.section_body_copy_11_plus_words + 1 end,
  insert_section_body_tiny_word_count = function(self) calls.section_body_word_length_tiny_count = calls.section_body_word_length_tiny_count + 1 end,
  insert_section_body_small_word_count = function(self) calls.section_body_word_length_small_count = calls.section_body_word_length_small_count + 1 end,
  insert_section_body_medium_word_count = function(self) calls.section_body_word_length_medium_count = calls.section_body_word_length_medium_count + 1 end,
  insert_section_body_long_word_length_count = function(self) calls.section_body_word_length_long_count = calls.section_body_word_length_long_count + 1 end,
  insert_section_body_huge_word_count = function(self) calls.section_body_word_length_huge_count = calls.section_body_word_length_huge_count + 1 end,
  insert_section_body_tiny_word_percentage = function(self) calls.section_body_word_length_tiny_pct = calls.section_body_word_length_tiny_pct + 1 end,
  insert_section_body_small_word_percentage = function(self) calls.section_body_word_length_small_pct = calls.section_body_word_length_small_pct + 1 end,
  insert_section_body_medium_word_percentage = function(self) calls.section_body_word_length_medium_pct = calls.section_body_word_length_medium_pct + 1 end,
  insert_section_body_long_word_length_percentage = function(self) calls.section_body_word_length_long_pct = calls.section_body_word_length_long_pct + 1 end,
  insert_section_body_huge_word_percentage = function(self) calls.section_body_word_length_huge_pct = calls.section_body_word_length_huge_pct + 1 end,
  insert_section_body_short_words = function(self) calls.section_body_insert_short_words = calls.section_body_insert_short_words + 1 end,
  insert_section_body_medium_words = function(self) calls.section_body_insert_medium_words = calls.section_body_insert_medium_words + 1 end,
  insert_section_body_long_words = function(self) calls.section_body_insert_long_words = calls.section_body_insert_long_words + 1 end,
  insert_section_body_very_long_words = function(self) calls.section_body_insert_very_long_words = calls.section_body_insert_very_long_words + 1 end,
  insert_section_body_huge_words = function(self) calls.section_body_insert_huge_words = calls.section_body_insert_huge_words + 1 end,
  copy_section_body_short_words = function(self) calls.section_body_copy_short_words = calls.section_body_copy_short_words + 1 end,
  copy_section_body_medium_words = function(self) calls.section_body_copy_medium_words = calls.section_body_copy_medium_words + 1 end,
  copy_section_body_long_words = function(self) calls.section_body_copy_long_words = calls.section_body_copy_long_words + 1 end,
  copy_section_body_very_long_words = function(self) calls.section_body_copy_very_long_words = calls.section_body_copy_very_long_words + 1 end,
  copy_section_body_huge_words = function(self) calls.section_body_copy_huge_words = calls.section_body_copy_huge_words + 1 end,
  keep_section_body_short_lines = function(self) calls.section_body_keep_short_lines = calls.section_body_keep_short_lines + 1 end,
  keep_section_body_medium_lines = function(self) calls.section_body_keep_medium_lines = calls.section_body_keep_medium_lines + 1 end,
  keep_section_body_long_lines = function(self) calls.section_body_keep_long_lines = calls.section_body_keep_long_lines + 1 end,
  keep_section_body_very_long_lines = function(self) calls.section_body_keep_very_long_lines = calls.section_body_keep_very_long_lines + 1 end,
  keep_section_body_huge_lines = function(self) calls.section_body_keep_huge_lines = calls.section_body_keep_huge_lines + 1 end,
  remove_section_body_short_lines = function(self) calls.section_body_remove_short_lines = calls.section_body_remove_short_lines + 1 end,
  remove_section_body_medium_lines = function(self) calls.section_body_remove_medium_lines = calls.section_body_remove_medium_lines + 1 end,
  remove_section_body_long_lines = function(self) calls.section_body_remove_long_lines = calls.section_body_remove_long_lines + 1 end,
  remove_section_body_very_long_lines = function(self) calls.section_body_remove_very_long_lines = calls.section_body_remove_very_long_lines + 1 end,
  remove_section_body_huge_lines = function(self) calls.section_body_remove_huge_lines = calls.section_body_remove_huge_lines + 1 end,
  insert_section_body_short_lines = function(self) calls.section_body_insert_short_lines = calls.section_body_insert_short_lines + 1 end,
  insert_section_body_medium_lines = function(self) calls.section_body_insert_medium_lines = calls.section_body_insert_medium_lines + 1 end,
  insert_section_body_long_lines = function(self) calls.section_body_insert_long_lines = calls.section_body_insert_long_lines + 1 end,
  insert_section_body_very_long_lines = function(self) calls.section_body_insert_very_long_lines = calls.section_body_insert_very_long_lines + 1 end,
  insert_section_body_huge_lines = function(self) calls.section_body_insert_huge_lines = calls.section_body_insert_huge_lines + 1 end,
  keep_section_body_lines_1_3_words = function(self) calls.section_body_keep_lines_1_3_words = calls.section_body_keep_lines_1_3_words + 1 end,
  keep_section_body_lines_4_6_words = function(self) calls.section_body_keep_lines_4_6_words = calls.section_body_keep_lines_4_6_words + 1 end,
  keep_section_body_lines_7_10_words = function(self) calls.section_body_keep_lines_7_10_words = calls.section_body_keep_lines_7_10_words + 1 end,
  keep_section_body_lines_11_15_words = function(self) calls.section_body_keep_lines_11_15_words = calls.section_body_keep_lines_11_15_words + 1 end,
  keep_section_body_lines_16_plus_words = function(self) calls.section_body_keep_lines_16_plus_words = calls.section_body_keep_lines_16_plus_words + 1 end,
  remove_section_body_lines_1_3_words = function(self) calls.section_body_remove_lines_1_3_words = calls.section_body_remove_lines_1_3_words + 1 end,
  remove_section_body_lines_4_6_words = function(self) calls.section_body_remove_lines_4_6_words = calls.section_body_remove_lines_4_6_words + 1 end,
  remove_section_body_lines_7_10_words = function(self) calls.section_body_remove_lines_7_10_words = calls.section_body_remove_lines_7_10_words + 1 end,
  remove_section_body_lines_11_15_words = function(self) calls.section_body_remove_lines_11_15_words = calls.section_body_remove_lines_11_15_words + 1 end,
  remove_section_body_lines_16_plus_words = function(self) calls.section_body_remove_lines_16_plus_words = calls.section_body_remove_lines_16_plus_words + 1 end,
  insert_section_body_1_3_word_line_percentage = function(self) calls.section_body_line_pct_1_3_words = calls.section_body_line_pct_1_3_words + 1 end,
  insert_section_body_4_6_word_line_percentage = function(self) calls.section_body_line_pct_4_6_words = calls.section_body_line_pct_4_6_words + 1 end,
  insert_section_body_7_10_word_line_percentage = function(self) calls.section_body_line_pct_7_10_words = calls.section_body_line_pct_7_10_words + 1 end,
  insert_section_body_11_15_word_line_percentage = function(self) calls.section_body_line_pct_11_15_words = calls.section_body_line_pct_11_15_words + 1 end,
  insert_section_body_16_plus_word_line_percentage = function(self) calls.section_body_line_pct_16_plus_words = calls.section_body_line_pct_16_plus_words + 1 end,
  insert_section_body_1_3_word_line_count = function(self) calls.section_body_line_count_1_3_words = calls.section_body_line_count_1_3_words + 1 end,
  insert_section_body_4_6_word_line_count = function(self) calls.section_body_line_count_4_6_words = calls.section_body_line_count_4_6_words + 1 end,
  insert_section_body_7_10_word_line_count = function(self) calls.section_body_line_count_7_10_words = calls.section_body_line_count_7_10_words + 1 end,
  insert_section_body_11_15_word_line_count = function(self) calls.section_body_line_count_11_15_words = calls.section_body_line_count_11_15_words + 1 end,
  insert_section_body_16_plus_word_line_count = function(self) calls.section_body_line_count_16_plus_words = calls.section_body_line_count_16_plus_words + 1 end,
  insert_section_body_lines_1_3_words = function(self) calls.section_body_insert_lines_1_3_words = calls.section_body_insert_lines_1_3_words + 1 end,
  insert_section_body_lines_4_6_words = function(self) calls.section_body_insert_lines_4_6_words = calls.section_body_insert_lines_4_6_words + 1 end,
  insert_section_body_lines_7_10_words = function(self) calls.section_body_insert_lines_7_10_words = calls.section_body_insert_lines_7_10_words + 1 end,
  insert_section_body_lines_11_15_words = function(self) calls.section_body_insert_lines_11_15_words = calls.section_body_insert_lines_11_15_words + 1 end,
  insert_section_body_lines_16_plus_words = function(self) calls.section_body_insert_lines_16_plus_words = calls.section_body_insert_lines_16_plus_words + 1 end,
  copy_section_body_lines_1_3_words = function(self) calls.section_body_copy_lines_1_3_words = calls.section_body_copy_lines_1_3_words + 1 end,
  copy_section_body_lines_4_6_words = function(self) calls.section_body_copy_lines_4_6_words = calls.section_body_copy_lines_4_6_words + 1 end,
  copy_section_body_lines_7_10_words = function(self) calls.section_body_copy_lines_7_10_words = calls.section_body_copy_lines_7_10_words + 1 end,
  copy_section_body_lines_11_15_words = function(self) calls.section_body_copy_lines_11_15_words = calls.section_body_copy_lines_11_15_words + 1 end,
  copy_section_body_lines_16_plus_words = function(self) calls.section_body_copy_lines_16_plus_words = calls.section_body_copy_lines_16_plus_words + 1 end,
  keep_section_body_two_occurrence_words = function(self) calls.section_body_keep_freq_two = calls.section_body_keep_freq_two + 1 end,
  keep_section_body_three_to_five_occurrence_words = function(self) calls.section_body_keep_freq_three_five = calls.section_body_keep_freq_three_five + 1 end,
  keep_section_body_six_to_ten_occurrence_words = function(self) calls.section_body_keep_freq_six_ten = calls.section_body_keep_freq_six_ten + 1 end,
  keep_section_body_eleven_to_twenty_occurrence_words = function(self) calls.section_body_keep_freq_eleven_twenty = calls.section_body_keep_freq_eleven_twenty + 1 end,
  keep_section_body_twenty_one_plus_occurrence_words = function(self) calls.section_body_keep_freq_twenty_one_plus = calls.section_body_keep_freq_twenty_one_plus + 1 end,
  remove_section_body_two_occurrence_words = function(self) calls.section_body_remove_freq_two = calls.section_body_remove_freq_two + 1 end,
  remove_section_body_three_to_five_occurrence_words = function(self) calls.section_body_remove_freq_three_five = calls.section_body_remove_freq_three_five + 1 end,
  remove_section_body_six_to_ten_occurrence_words = function(self) calls.section_body_remove_freq_six_ten = calls.section_body_remove_freq_six_ten + 1 end,
  remove_section_body_eleven_to_twenty_occurrence_words = function(self) calls.section_body_remove_freq_eleven_twenty = calls.section_body_remove_freq_eleven_twenty + 1 end,
  remove_section_body_twenty_one_plus_occurrence_words = function(self) calls.section_body_remove_freq_twenty_one_plus = calls.section_body_remove_freq_twenty_one_plus + 1 end,
  insert_section_body_two_occurrence_words = function(self) calls.section_body_insert_freq_two = calls.section_body_insert_freq_two + 1 end,
  insert_section_body_three_to_five_occurrence_words = function(self) calls.section_body_insert_freq_three_five = calls.section_body_insert_freq_three_five + 1 end,
  insert_section_body_six_to_ten_occurrence_words = function(self) calls.section_body_insert_freq_six_ten = calls.section_body_insert_freq_six_ten + 1 end,
  insert_section_body_eleven_to_twenty_occurrence_words = function(self) calls.section_body_insert_freq_eleven_twenty = calls.section_body_insert_freq_eleven_twenty + 1 end,
  insert_section_body_twenty_one_plus_occurrence_words = function(self) calls.section_body_insert_freq_twenty_one_plus = calls.section_body_insert_freq_twenty_one_plus + 1 end,
  copy_section_body_two_occurrence_words = function(self) calls.section_body_copy_freq_two = calls.section_body_copy_freq_two + 1 end,
  copy_section_body_three_to_five_occurrence_words = function(self) calls.section_body_copy_freq_three_five = calls.section_body_copy_freq_three_five + 1 end,
  copy_section_body_six_to_ten_occurrence_words = function(self) calls.section_body_copy_freq_six_ten = calls.section_body_copy_freq_six_ten + 1 end,
  copy_section_body_eleven_to_twenty_occurrence_words = function(self) calls.section_body_copy_freq_eleven_twenty = calls.section_body_copy_freq_eleven_twenty + 1 end,
  copy_section_body_twenty_one_plus_occurrence_words = function(self) calls.section_body_copy_freq_twenty_one_plus = calls.section_body_copy_freq_twenty_one_plus + 1 end,
  insert_section_body_two_occurrence_word_percentage = function(self) calls.section_body_word_freq_pct_two = calls.section_body_word_freq_pct_two + 1 end,
  insert_section_body_three_to_five_occurrence_word_percentage = function(self) calls.section_body_word_freq_pct_three_five = calls.section_body_word_freq_pct_three_five + 1 end,
  insert_section_body_six_to_ten_occurrence_word_percentage = function(self) calls.section_body_word_freq_pct_six_ten = calls.section_body_word_freq_pct_six_ten + 1 end,
  insert_section_body_eleven_to_twenty_occurrence_word_percentage = function(self) calls.section_body_word_freq_pct_eleven_twenty = calls.section_body_word_freq_pct_eleven_twenty + 1 end,
  insert_section_body_twenty_one_plus_occurrence_word_percentage = function(self) calls.section_body_word_freq_pct_twenty_one_plus = calls.section_body_word_freq_pct_twenty_one_plus + 1 end,
  insert_section_body_two_occurrence_word_count = function(self) calls.section_body_word_freq_two = calls.section_body_word_freq_two + 1 end,
  insert_section_body_three_to_five_occurrence_word_count = function(self) calls.section_body_word_freq_three_five = calls.section_body_word_freq_three_five + 1 end,
  insert_section_body_six_to_ten_occurrence_word_count = function(self) calls.section_body_word_freq_six_ten = calls.section_body_word_freq_six_ten + 1 end,
  insert_section_body_eleven_to_twenty_occurrence_word_count = function(self) calls.section_body_word_freq_eleven_twenty = calls.section_body_word_freq_eleven_twenty + 1 end,
  insert_section_body_twenty_one_plus_occurrence_word_count = function(self) calls.section_body_word_freq_twenty_one_plus = calls.section_body_word_freq_twenty_one_plus + 1 end,
  keep_section_body_period_lines = function(self) calls.section_body_keep_period_lines = calls.section_body_keep_period_lines + 1 end,
  keep_section_body_question_lines = function(self) calls.section_body_keep_question_lines = calls.section_body_keep_question_lines + 1 end,
  keep_section_body_exclamation_lines = function(self) calls.section_body_keep_exclamation_lines = calls.section_body_keep_exclamation_lines + 1 end,
  keep_section_body_colon_lines = function(self) calls.section_body_keep_colon_lines = calls.section_body_keep_colon_lines + 1 end,
  keep_section_body_semicolon_lines = function(self) calls.section_body_keep_semicolon_lines = calls.section_body_keep_semicolon_lines + 1 end,
  remove_section_body_period_lines = function(self) calls.section_body_remove_period_lines = calls.section_body_remove_period_lines + 1 end,
  remove_section_body_question_lines = function(self) calls.section_body_remove_question_lines = calls.section_body_remove_question_lines + 1 end,
  remove_section_body_exclamation_lines = function(self) calls.section_body_remove_exclamation_lines = calls.section_body_remove_exclamation_lines + 1 end,
  remove_section_body_colon_lines = function(self) calls.section_body_remove_colon_lines = calls.section_body_remove_colon_lines + 1 end,
  remove_section_body_semicolon_lines = function(self) calls.section_body_remove_semicolon_lines = calls.section_body_remove_semicolon_lines + 1 end,
  insert_section_body_period_line_percentage = function(self) calls.section_body_period_line_pct = calls.section_body_period_line_pct + 1 end,
  insert_section_body_question_line_percentage = function(self) calls.section_body_question_line_pct = calls.section_body_question_line_pct + 1 end,
  insert_section_body_exclamation_line_percentage = function(self) calls.section_body_exclamation_line_pct = calls.section_body_exclamation_line_pct + 1 end,
  insert_section_body_colon_line_percentage = function(self) calls.section_body_colon_line_pct = calls.section_body_colon_line_pct + 1 end,
  insert_section_body_semicolon_line_percentage = function(self) calls.section_body_semicolon_line_pct = calls.section_body_semicolon_line_pct + 1 end,
  insert_section_body_period_line_count = function(self) calls.section_body_period_line_count = calls.section_body_period_line_count + 1 end,
  insert_section_body_question_line_count = function(self) calls.section_body_question_line_count = calls.section_body_question_line_count + 1 end,
  insert_section_body_exclamation_line_count = function(self) calls.section_body_exclamation_line_count = calls.section_body_exclamation_line_count + 1 end,
  insert_section_body_colon_line_count = function(self) calls.section_body_colon_line_count = calls.section_body_colon_line_count + 1 end,
  insert_section_body_semicolon_line_count = function(self) calls.section_body_semicolon_line_count = calls.section_body_semicolon_line_count + 1 end,
  insert_section_body_period_lines = function(self) calls.section_body_insert_period_lines = calls.section_body_insert_period_lines + 1 end,
  insert_section_body_question_lines = function(self) calls.section_body_insert_question_lines = calls.section_body_insert_question_lines + 1 end,
  insert_section_body_exclamation_lines = function(self) calls.section_body_insert_exclamation_lines = calls.section_body_insert_exclamation_lines + 1 end,
  insert_section_body_colon_lines = function(self) calls.section_body_insert_colon_lines = calls.section_body_insert_colon_lines + 1 end,
  insert_section_body_semicolon_lines = function(self) calls.section_body_insert_semicolon_lines = calls.section_body_insert_semicolon_lines + 1 end,
  keep_section_body_todo_lines = function(self) calls.section_body_keep_todo_lines = calls.section_body_keep_todo_lines + 1 end,
  keep_section_body_fixme_lines = function(self) calls.section_body_keep_fixme_lines = calls.section_body_keep_fixme_lines + 1 end,
  keep_section_body_note_lines = function(self) calls.section_body_keep_note_lines = calls.section_body_keep_note_lines + 1 end,
  keep_section_body_warning_lines = function(self) calls.section_body_keep_warning_lines = calls.section_body_keep_warning_lines + 1 end,
  keep_section_body_hack_lines = function(self) calls.section_body_keep_hack_lines = calls.section_body_keep_hack_lines + 1 end,
  remove_section_body_todo_lines = function(self) calls.section_body_remove_todo_lines = calls.section_body_remove_todo_lines + 1 end,
  remove_section_body_fixme_lines = function(self) calls.section_body_remove_fixme_lines = calls.section_body_remove_fixme_lines + 1 end,
  remove_section_body_note_lines = function(self) calls.section_body_remove_note_lines = calls.section_body_remove_note_lines + 1 end,
  remove_section_body_warning_lines = function(self) calls.section_body_remove_warning_lines = calls.section_body_remove_warning_lines + 1 end,
  remove_section_body_hack_lines = function(self) calls.section_body_remove_hack_lines = calls.section_body_remove_hack_lines + 1 end,
  insert_section_body_todo_line_percentage = function(self) calls.section_body_todo_line_pct = calls.section_body_todo_line_pct + 1 end,
  insert_section_body_fixme_line_percentage = function(self) calls.section_body_fixme_line_pct = calls.section_body_fixme_line_pct + 1 end,
  insert_section_body_note_line_percentage = function(self) calls.section_body_note_line_pct = calls.section_body_note_line_pct + 1 end,
  insert_section_body_warning_line_percentage = function(self) calls.section_body_warning_line_pct = calls.section_body_warning_line_pct + 1 end,
  insert_section_body_hack_line_percentage = function(self) calls.section_body_hack_line_pct = calls.section_body_hack_line_pct + 1 end,
  insert_section_body_todo_line_count = function(self) calls.section_body_todo_line_count = calls.section_body_todo_line_count + 1 end,
  insert_section_body_fixme_line_count = function(self) calls.section_body_fixme_line_count = calls.section_body_fixme_line_count + 1 end,
  insert_section_body_note_line_count = function(self) calls.section_body_note_line_count = calls.section_body_note_line_count + 1 end,
  insert_section_body_warning_line_count = function(self) calls.section_body_warning_line_count = calls.section_body_warning_line_count + 1 end,
  insert_section_body_hack_line_count = function(self) calls.section_body_hack_line_count = calls.section_body_hack_line_count + 1 end,
  insert_section_body_todo_lines = function(self) calls.section_body_insert_todo_lines = calls.section_body_insert_todo_lines + 1 end,
  insert_section_body_fixme_lines = function(self) calls.section_body_insert_fixme_lines = calls.section_body_insert_fixme_lines + 1 end,
  insert_section_body_note_lines = function(self) calls.section_body_insert_note_lines = calls.section_body_insert_note_lines + 1 end,
  insert_section_body_warning_lines = function(self) calls.section_body_insert_warning_lines = calls.section_body_insert_warning_lines + 1 end,
  insert_section_body_hack_lines = function(self) calls.section_body_insert_hack_lines = calls.section_body_insert_hack_lines + 1 end,
  keep_section_body_uppercase_words = function(self) calls.section_body_keep_uppercase_words = calls.section_body_keep_uppercase_words + 1 end,
  keep_section_body_lowercase_words = function(self) calls.section_body_keep_lowercase_words = calls.section_body_keep_lowercase_words + 1 end,
  keep_section_body_capitalized_words = function(self) calls.section_body_keep_capitalized_words = calls.section_body_keep_capitalized_words + 1 end,
  keep_section_body_mixed_case_words = function(self) calls.section_body_keep_mixed_case_words = calls.section_body_keep_mixed_case_words + 1 end,
  keep_section_body_numeric_words = function(self) calls.section_body_keep_numeric_words = calls.section_body_keep_numeric_words + 1 end,
  remove_section_body_uppercase_words = function(self) calls.section_body_remove_uppercase_words = calls.section_body_remove_uppercase_words + 1 end,
  remove_section_body_lowercase_words = function(self) calls.section_body_remove_lowercase_words = calls.section_body_remove_lowercase_words + 1 end,
  remove_section_body_capitalized_words = function(self) calls.section_body_remove_capitalized_words = calls.section_body_remove_capitalized_words + 1 end,
  remove_section_body_mixed_case_words = function(self) calls.section_body_remove_mixed_case_words = calls.section_body_remove_mixed_case_words + 1 end,
  remove_section_body_numeric_words = function(self) calls.section_body_remove_numeric_words = calls.section_body_remove_numeric_words + 1 end,
  insert_section_body_uppercase_word_percentage = function(self) calls.section_body_uppercase_word_pct = calls.section_body_uppercase_word_pct + 1 end,
  insert_section_body_lowercase_word_percentage = function(self) calls.section_body_lowercase_word_pct = calls.section_body_lowercase_word_pct + 1 end,
  insert_section_body_mixed_case_word_percentage = function(self) calls.section_body_mixed_case_word_pct = calls.section_body_mixed_case_word_pct + 1 end,
  insert_section_body_alphabetic_word_percentage = function(self) calls.section_body_alphabetic_word_pct = calls.section_body_alphabetic_word_pct + 1 end,
  insert_section_body_digit_only_word_percentage = function(self) calls.section_body_digit_only_word_pct = calls.section_body_digit_only_word_pct + 1 end,
  insert_section_body_uppercase_word_count = function(self) calls.section_body_uppercase_word_count = calls.section_body_uppercase_word_count + 1 end,
  insert_section_body_lowercase_word_count = function(self) calls.section_body_lowercase_word_count = calls.section_body_lowercase_word_count + 1 end,
  insert_section_body_capitalized_word_count = function(self) calls.section_body_capitalized_word_count = calls.section_body_capitalized_word_count + 1 end,
  insert_section_body_mixed_case_word_count = function(self) calls.section_body_mixed_case_word_count = calls.section_body_mixed_case_word_count + 1 end,
  insert_section_body_numeric_word_count = function(self) calls.section_body_numeric_word_count = calls.section_body_numeric_word_count + 1 end,
  insert_section_body_uppercase_words = function(self) calls.section_body_insert_uppercase_words = calls.section_body_insert_uppercase_words + 1 end,
  insert_section_body_lowercase_words = function(self) calls.section_body_insert_lowercase_words = calls.section_body_insert_lowercase_words + 1 end,
  insert_section_body_capitalized_words = function(self) calls.section_body_insert_capitalized_words = calls.section_body_insert_capitalized_words + 1 end,
  insert_section_body_mixed_case_words = function(self) calls.section_body_insert_mixed_case_words = calls.section_body_insert_mixed_case_words + 1 end,
  insert_section_body_numeric_words = function(self) calls.section_body_insert_numeric_words = calls.section_body_insert_numeric_words + 1 end,
  keep_section_body_hyphenated_words = function(self) calls.section_body_keep_hyphenated_words = calls.section_body_keep_hyphenated_words + 1 end,
  keep_section_body_underscored_words = function(self) calls.section_body_keep_underscored_words = calls.section_body_keep_underscored_words + 1 end,
  keep_section_body_apostrophe_words = function(self) calls.section_body_keep_apostrophe_words = calls.section_body_keep_apostrophe_words + 1 end,
  keep_section_body_dotted_words = function(self) calls.section_body_keep_dotted_words = calls.section_body_keep_dotted_words + 1 end,
  keep_section_body_slashed_words = function(self) calls.section_body_keep_slashed_words = calls.section_body_keep_slashed_words + 1 end,
  remove_section_body_hyphenated_words = function(self) calls.section_body_remove_hyphenated_words = calls.section_body_remove_hyphenated_words + 1 end,
  remove_section_body_underscored_words = function(self) calls.section_body_remove_underscored_words = calls.section_body_remove_underscored_words + 1 end,
  remove_section_body_apostrophe_words = function(self) calls.section_body_remove_apostrophe_words = calls.section_body_remove_apostrophe_words + 1 end,
  remove_section_body_dotted_words = function(self) calls.section_body_remove_dotted_words = calls.section_body_remove_dotted_words + 1 end,
  remove_section_body_slashed_words = function(self) calls.section_body_remove_slashed_words = calls.section_body_remove_slashed_words + 1 end,
  insert_section_body_hyphenated_word_percentage = function(self) calls.section_body_hyphenated_word_pct = calls.section_body_hyphenated_word_pct + 1 end,
  insert_section_body_underscored_word_percentage = function(self) calls.section_body_underscored_word_pct = calls.section_body_underscored_word_pct + 1 end,
  insert_section_body_apostrophe_word_percentage = function(self) calls.section_body_apostrophe_word_pct = calls.section_body_apostrophe_word_pct + 1 end,
  insert_section_body_dotted_word_percentage = function(self) calls.section_body_dotted_word_pct = calls.section_body_dotted_word_pct + 1 end,
  insert_section_body_slashed_word_percentage = function(self) calls.section_body_slashed_word_pct = calls.section_body_slashed_word_pct + 1 end,
  insert_section_body_hyphenated_word_count = function(self) calls.section_body_hyphenated_word_count = calls.section_body_hyphenated_word_count + 1 end,
  insert_section_body_underscored_word_count = function(self) calls.section_body_underscored_word_count = calls.section_body_underscored_word_count + 1 end,
  insert_section_body_apostrophe_word_count = function(self) calls.section_body_apostrophe_word_count = calls.section_body_apostrophe_word_count + 1 end,
  insert_section_body_dotted_word_count = function(self) calls.section_body_dotted_word_count = calls.section_body_dotted_word_count + 1 end,
  insert_section_body_slashed_word_count = function(self) calls.section_body_slashed_word_count = calls.section_body_slashed_word_count + 1 end,
  insert_section_body_hyphenated_words = function(self) calls.section_body_insert_hyphenated_words = calls.section_body_insert_hyphenated_words + 1 end,
  insert_section_body_underscored_words = function(self) calls.section_body_insert_underscored_words = calls.section_body_insert_underscored_words + 1 end,
  insert_section_body_apostrophe_words = function(self) calls.section_body_insert_apostrophe_words = calls.section_body_insert_apostrophe_words + 1 end,
  insert_section_body_dotted_words = function(self) calls.section_body_insert_dotted_words = calls.section_body_insert_dotted_words + 1 end,
  insert_section_body_slashed_words = function(self) calls.section_body_insert_slashed_words = calls.section_body_insert_slashed_words + 1 end,
  keep_section_body_indented_lines = function(self) calls.section_body_keep_indented_lines = calls.section_body_keep_indented_lines + 1 end,
  keep_section_body_trailing_whitespace_lines = function(self) calls.section_body_keep_trailing_whitespace_lines = calls.section_body_keep_trailing_whitespace_lines + 1 end,
  keep_section_body_tab_lines = function(self) calls.section_body_keep_tab_lines = calls.section_body_keep_tab_lines + 1 end,
  keep_section_body_double_space_lines = function(self) calls.section_body_keep_double_space_lines = calls.section_body_keep_double_space_lines + 1 end,
  keep_section_body_whitespace_only_lines = function(self) calls.section_body_keep_whitespace_only_lines = calls.section_body_keep_whitespace_only_lines + 1 end,
  remove_section_body_indented_lines = function(self) calls.section_body_remove_indented_lines = calls.section_body_remove_indented_lines + 1 end,
  remove_section_body_trailing_whitespace_lines = function(self) calls.section_body_remove_trailing_whitespace_lines = calls.section_body_remove_trailing_whitespace_lines + 1 end,
  remove_section_body_tab_lines = function(self) calls.section_body_remove_tab_lines = calls.section_body_remove_tab_lines + 1 end,
  remove_section_body_double_space_lines = function(self) calls.section_body_remove_double_space_lines = calls.section_body_remove_double_space_lines + 1 end,
  remove_section_body_whitespace_only_lines = function(self) calls.section_body_remove_whitespace_only_lines = calls.section_body_remove_whitespace_only_lines + 1 end,
  insert_section_body_indented_line_percentage = function(self) calls.section_body_indented_line_pct = calls.section_body_indented_line_pct + 1 end,
  insert_section_body_trailing_whitespace_line_percentage = function(self) calls.section_body_trailing_whitespace_line_pct = calls.section_body_trailing_whitespace_line_pct + 1 end,
  insert_section_body_tab_line_percentage = function(self) calls.section_body_tab_line_pct = calls.section_body_tab_line_pct + 1 end,
  insert_section_body_double_space_line_percentage = function(self) calls.section_body_double_space_line_pct = calls.section_body_double_space_line_pct + 1 end,
  insert_section_body_whitespace_only_line_percentage = function(self) calls.section_body_whitespace_only_line_pct = calls.section_body_whitespace_only_line_pct + 1 end,
  insert_section_body_indented_line_count = function(self) calls.section_body_indented_line_count = calls.section_body_indented_line_count + 1 end,
  insert_section_body_trailing_whitespace_line_count = function(self) calls.section_body_trailing_whitespace_line_count = calls.section_body_trailing_whitespace_line_count + 1 end,
  insert_section_body_tab_line_count = function(self) calls.section_body_tab_line_count = calls.section_body_tab_line_count + 1 end,
  insert_section_body_double_space_line_count = function(self) calls.section_body_double_space_line_count = calls.section_body_double_space_line_count + 1 end,
  insert_section_body_whitespace_only_line_count = function(self) calls.section_body_whitespace_only_line_count = calls.section_body_whitespace_only_line_count + 1 end,
  insert_section_body_indented_lines = function(self) calls.section_body_insert_indented_lines = calls.section_body_insert_indented_lines + 1 end,
  insert_section_body_trailing_whitespace_lines = function(self) calls.section_body_insert_trailing_whitespace_lines = calls.section_body_insert_trailing_whitespace_lines + 1 end,
  insert_section_body_tab_lines = function(self) calls.section_body_insert_tab_lines = calls.section_body_insert_tab_lines + 1 end,
  insert_section_body_double_space_lines = function(self) calls.section_body_insert_double_space_lines = calls.section_body_insert_double_space_lines + 1 end,
  insert_section_body_whitespace_only_lines = function(self) calls.section_body_insert_whitespace_only_lines = calls.section_body_insert_whitespace_only_lines + 1 end,
  keep_section_body_http_url_lines = function(self) calls.section_body_keep_http_url_lines = calls.section_body_keep_http_url_lines + 1 end,
  keep_section_body_https_url_lines = function(self) calls.section_body_keep_https_url_lines = calls.section_body_keep_https_url_lines + 1 end,
  keep_section_body_ftp_url_lines = function(self) calls.section_body_keep_ftp_url_lines = calls.section_body_keep_ftp_url_lines + 1 end,
  keep_section_body_mailto_url_lines = function(self) calls.section_body_keep_mailto_url_lines = calls.section_body_keep_mailto_url_lines + 1 end,
  keep_section_body_file_url_lines = function(self) calls.section_body_keep_file_url_lines = calls.section_body_keep_file_url_lines + 1 end,
  remove_section_body_http_url_lines = function(self) calls.section_body_remove_http_url_lines = calls.section_body_remove_http_url_lines + 1 end,
  remove_section_body_https_url_lines = function(self) calls.section_body_remove_https_url_lines = calls.section_body_remove_https_url_lines + 1 end,
  remove_section_body_ftp_url_lines = function(self) calls.section_body_remove_ftp_url_lines = calls.section_body_remove_ftp_url_lines + 1 end,
  remove_section_body_mailto_url_lines = function(self) calls.section_body_remove_mailto_url_lines = calls.section_body_remove_mailto_url_lines + 1 end,
  remove_section_body_file_url_lines = function(self) calls.section_body_remove_file_url_lines = calls.section_body_remove_file_url_lines + 1 end,
  insert_section_body_http_url_line_percentage = function(self) calls.section_body_http_url_line_pct = calls.section_body_http_url_line_pct + 1 end,
  insert_section_body_https_url_line_percentage = function(self) calls.section_body_https_url_line_pct = calls.section_body_https_url_line_pct + 1 end,
  insert_section_body_ftp_url_line_percentage = function(self) calls.section_body_ftp_url_line_pct = calls.section_body_ftp_url_line_pct + 1 end,
  insert_section_body_mailto_url_line_percentage = function(self) calls.section_body_mailto_url_line_pct = calls.section_body_mailto_url_line_pct + 1 end,
  insert_section_body_file_url_line_percentage = function(self) calls.section_body_file_url_line_pct = calls.section_body_file_url_line_pct + 1 end,
  insert_section_body_http_url_line_count = function(self) calls.section_body_http_url_line_count = calls.section_body_http_url_line_count + 1 end,
  insert_section_body_https_url_line_count = function(self) calls.section_body_https_url_line_count = calls.section_body_https_url_line_count + 1 end,
  insert_section_body_ftp_url_line_count = function(self) calls.section_body_ftp_url_line_count = calls.section_body_ftp_url_line_count + 1 end,
  insert_section_body_mailto_url_line_count = function(self) calls.section_body_mailto_url_line_count = calls.section_body_mailto_url_line_count + 1 end,
  insert_section_body_file_url_line_count = function(self) calls.section_body_file_url_line_count = calls.section_body_file_url_line_count + 1 end,
  insert_section_body_http_url_lines = function(self) calls.section_body_insert_http_url_lines = calls.section_body_insert_http_url_lines + 1 end,
  insert_section_body_https_url_lines = function(self) calls.section_body_insert_https_url_lines = calls.section_body_insert_https_url_lines + 1 end,
  insert_section_body_ftp_url_lines = function(self) calls.section_body_insert_ftp_url_lines = calls.section_body_insert_ftp_url_lines + 1 end,
  insert_section_body_mailto_url_lines = function(self) calls.section_body_insert_mailto_url_lines = calls.section_body_insert_mailto_url_lines + 1 end,
  insert_section_body_file_url_lines = function(self) calls.section_body_insert_file_url_lines = calls.section_body_insert_file_url_lines + 1 end,
  keep_section_body_period_sentences = function(self) calls.section_body_keep_period_sentences = calls.section_body_keep_period_sentences + 1 end,
  keep_section_body_ellipsis_sentences = function(self) calls.section_body_keep_ellipsis_sentences = calls.section_body_keep_ellipsis_sentences + 1 end,
  keep_section_body_question_sentences = function(self) calls.section_body_keep_question_sentences = calls.section_body_keep_question_sentences + 1 end,
  keep_section_body_exclamation_sentences = function(self) calls.section_body_keep_exclamation_sentences = calls.section_body_keep_exclamation_sentences + 1 end,
  keep_section_body_mixed_ending_sentences = function(self) calls.section_body_keep_mixed_ending_sentences = calls.section_body_keep_mixed_ending_sentences + 1 end,
  remove_section_body_period_sentences = function(self) calls.section_body_remove_period_sentences = calls.section_body_remove_period_sentences + 1 end,
  remove_section_body_ellipsis_sentences = function(self) calls.section_body_remove_ellipsis_sentences = calls.section_body_remove_ellipsis_sentences + 1 end,
  remove_section_body_question_sentences = function(self) calls.section_body_remove_question_sentences = calls.section_body_remove_question_sentences + 1 end,
  remove_section_body_exclamation_sentences = function(self) calls.section_body_remove_exclamation_sentences = calls.section_body_remove_exclamation_sentences + 1 end,
  remove_section_body_mixed_ending_sentences = function(self) calls.section_body_remove_mixed_ending_sentences = calls.section_body_remove_mixed_ending_sentences + 1 end,
  insert_section_body_period_sentence_percentage = function(self) calls.section_body_period_sentence_pct = calls.section_body_period_sentence_pct + 1 end,
  insert_section_body_ellipsis_sentence_percentage = function(self) calls.section_body_ellipsis_sentence_pct = calls.section_body_ellipsis_sentence_pct + 1 end,
  insert_section_body_question_sentence_percentage = function(self) calls.section_body_question_sentence_pct = calls.section_body_question_sentence_pct + 1 end,
  insert_section_body_exclamation_sentence_percentage = function(self) calls.section_body_exclamation_sentence_pct = calls.section_body_exclamation_sentence_pct + 1 end,
  insert_section_body_mixed_ending_sentence_percentage = function(self) calls.section_body_mixed_ending_sentence_pct = calls.section_body_mixed_ending_sentence_pct + 1 end,
  insert_section_body_period_sentence_count = function(self) calls.section_body_period_sentence_count = calls.section_body_period_sentence_count + 1 end,
  insert_section_body_ellipsis_sentence_count = function(self) calls.section_body_ellipsis_sentence_count = calls.section_body_ellipsis_sentence_count + 1 end,
  insert_section_body_question_sentence_count = function(self) calls.section_body_question_sentence_count = calls.section_body_question_sentence_count + 1 end,
  insert_section_body_exclamation_sentence_count = function(self) calls.section_body_exclamation_sentence_count = calls.section_body_exclamation_sentence_count + 1 end,
  insert_section_body_mixed_ending_sentence_count = function(self) calls.section_body_mixed_ending_sentence_count = calls.section_body_mixed_ending_sentence_count + 1 end,
  insert_section_body_period_sentences = function(self) calls.section_body_insert_period_sentences = calls.section_body_insert_period_sentences + 1 end,
  insert_section_body_ellipsis_sentences = function(self) calls.section_body_insert_ellipsis_sentences = calls.section_body_insert_ellipsis_sentences + 1 end,
  insert_section_body_question_sentences = function(self) calls.section_body_insert_question_sentences = calls.section_body_insert_question_sentences + 1 end,
  insert_section_body_exclamation_sentences = function(self) calls.section_body_insert_exclamation_sentences = calls.section_body_insert_exclamation_sentences + 1 end,
  insert_section_body_mixed_ending_sentences = function(self) calls.section_body_insert_mixed_ending_sentences = calls.section_body_insert_mixed_ending_sentences + 1 end,
  keep_section_body_dash_list_lines = function(self) calls.section_body_keep_dash_list_lines = calls.section_body_keep_dash_list_lines + 1 end,
  keep_section_body_asterisk_list_lines = function(self) calls.section_body_keep_asterisk_list_lines = calls.section_body_keep_asterisk_list_lines + 1 end,
  keep_section_body_plus_list_lines = function(self) calls.section_body_keep_plus_list_lines = calls.section_body_keep_plus_list_lines + 1 end,
  keep_section_body_ordered_dot_list_lines = function(self) calls.section_body_keep_ordered_dot_list_lines = calls.section_body_keep_ordered_dot_list_lines + 1 end,
  keep_section_body_ordered_paren_list_lines = function(self) calls.section_body_keep_ordered_paren_list_lines = calls.section_body_keep_ordered_paren_list_lines + 1 end,
  remove_section_body_dash_list_lines = function(self) calls.section_body_remove_dash_list_lines = calls.section_body_remove_dash_list_lines + 1 end,
  remove_section_body_asterisk_list_lines = function(self) calls.section_body_remove_asterisk_list_lines = calls.section_body_remove_asterisk_list_lines + 1 end,
  remove_section_body_plus_list_lines = function(self) calls.section_body_remove_plus_list_lines = calls.section_body_remove_plus_list_lines + 1 end,
  remove_section_body_ordered_dot_list_lines = function(self) calls.section_body_remove_ordered_dot_list_lines = calls.section_body_remove_ordered_dot_list_lines + 1 end,
  remove_section_body_ordered_paren_list_lines = function(self) calls.section_body_remove_ordered_paren_list_lines = calls.section_body_remove_ordered_paren_list_lines + 1 end,
  insert_section_body_dash_list_line_percentage = function(self) calls.section_body_dash_list_line_pct = calls.section_body_dash_list_line_pct + 1 end,
  insert_section_body_asterisk_list_line_percentage = function(self) calls.section_body_asterisk_list_line_pct = calls.section_body_asterisk_list_line_pct + 1 end,
  insert_section_body_plus_list_line_percentage = function(self) calls.section_body_plus_list_line_pct = calls.section_body_plus_list_line_pct + 1 end,
  insert_section_body_ordered_dot_list_line_percentage = function(self) calls.section_body_ordered_dot_list_line_pct = calls.section_body_ordered_dot_list_line_pct + 1 end,
  insert_section_body_ordered_paren_list_line_percentage = function(self) calls.section_body_ordered_paren_list_line_pct = calls.section_body_ordered_paren_list_line_pct + 1 end,
  insert_section_body_dash_list_line_count = function(self) calls.section_body_dash_list_line_count = calls.section_body_dash_list_line_count + 1 end,
  insert_section_body_asterisk_list_line_count = function(self) calls.section_body_asterisk_list_line_count = calls.section_body_asterisk_list_line_count + 1 end,
  insert_section_body_plus_list_line_count = function(self) calls.section_body_plus_list_line_count = calls.section_body_plus_list_line_count + 1 end,
  insert_section_body_ordered_dot_list_line_count = function(self) calls.section_body_ordered_dot_list_line_count = calls.section_body_ordered_dot_list_line_count + 1 end,
  insert_section_body_ordered_paren_list_line_count = function(self) calls.section_body_ordered_paren_list_line_count = calls.section_body_ordered_paren_list_line_count + 1 end,
  insert_section_body_dash_list_lines = function(self) calls.section_body_insert_dash_list_lines = calls.section_body_insert_dash_list_lines + 1 end,
  insert_section_body_asterisk_list_lines = function(self) calls.section_body_insert_asterisk_list_lines = calls.section_body_insert_asterisk_list_lines + 1 end,
  insert_section_body_plus_list_lines = function(self) calls.section_body_insert_plus_list_lines = calls.section_body_insert_plus_list_lines + 1 end,
  insert_section_body_ordered_dot_list_lines = function(self) calls.section_body_insert_ordered_dot_list_lines = calls.section_body_insert_ordered_dot_list_lines + 1 end,
  insert_section_body_ordered_paren_list_lines = function(self) calls.section_body_insert_ordered_paren_list_lines = calls.section_body_insert_ordered_paren_list_lines + 1 end,
  copy_section_body_h1_lines = function(self) calls.section_body_copy_h1_lines = calls.section_body_copy_h1_lines + 1 end,
  copy_section_body_h2_lines = function(self) calls.section_body_copy_h2_lines = calls.section_body_copy_h2_lines + 1 end,
  copy_section_body_h3_lines = function(self) calls.section_body_copy_h3_lines = calls.section_body_copy_h3_lines + 1 end,
  copy_section_body_h4_lines = function(self) calls.section_body_copy_h4_lines = calls.section_body_copy_h4_lines + 1 end,
  copy_section_body_h5_plus_lines = function(self) calls.section_body_copy_h5_plus_lines = calls.section_body_copy_h5_plus_lines + 1 end,
  copy_section_body_dash_list_lines = function(self) calls.section_body_copy_dash_list_lines = calls.section_body_copy_dash_list_lines + 1 end,
  copy_section_body_asterisk_list_lines = function(self) calls.section_body_copy_asterisk_list_lines = calls.section_body_copy_asterisk_list_lines + 1 end,
  copy_section_body_plus_list_lines = function(self) calls.section_body_copy_plus_list_lines = calls.section_body_copy_plus_list_lines + 1 end,
  copy_section_body_ordered_dot_list_lines = function(self) calls.section_body_copy_ordered_dot_list_lines = calls.section_body_copy_ordered_dot_list_lines + 1 end,
  copy_section_body_ordered_paren_list_lines = function(self) calls.section_body_copy_ordered_paren_list_lines = calls.section_body_copy_ordered_paren_list_lines + 1 end,
  copy_section_body_period_sentences = function(self) calls.section_body_copy_period_sentences = calls.section_body_copy_period_sentences + 1 end,
  copy_section_body_ellipsis_sentences = function(self) calls.section_body_copy_ellipsis_sentences = calls.section_body_copy_ellipsis_sentences + 1 end,
  copy_section_body_question_sentences = function(self) calls.section_body_copy_question_sentences = calls.section_body_copy_question_sentences + 1 end,
  copy_section_body_exclamation_sentences = function(self) calls.section_body_copy_exclamation_sentences = calls.section_body_copy_exclamation_sentences + 1 end,
  copy_section_body_mixed_ending_sentences = function(self) calls.section_body_copy_mixed_ending_sentences = calls.section_body_copy_mixed_ending_sentences + 1 end,
  copy_section_body_http_url_lines = function(self) calls.section_body_copy_http_url_lines = calls.section_body_copy_http_url_lines + 1 end,
  copy_section_body_https_url_lines = function(self) calls.section_body_copy_https_url_lines = calls.section_body_copy_https_url_lines + 1 end,
  copy_section_body_ftp_url_lines = function(self) calls.section_body_copy_ftp_url_lines = calls.section_body_copy_ftp_url_lines + 1 end,
  copy_section_body_mailto_url_lines = function(self) calls.section_body_copy_mailto_url_lines = calls.section_body_copy_mailto_url_lines + 1 end,
  copy_section_body_file_url_lines = function(self) calls.section_body_copy_file_url_lines = calls.section_body_copy_file_url_lines + 1 end,
  copy_section_body_indented_lines = function(self) calls.section_body_copy_indented_lines = calls.section_body_copy_indented_lines + 1 end,
  copy_section_body_trailing_whitespace_lines = function(self) calls.section_body_copy_trailing_whitespace_lines = calls.section_body_copy_trailing_whitespace_lines + 1 end,
  copy_section_body_tab_lines = function(self) calls.section_body_copy_tab_lines = calls.section_body_copy_tab_lines + 1 end,
  copy_section_body_double_space_lines = function(self) calls.section_body_copy_double_space_lines = calls.section_body_copy_double_space_lines + 1 end,
  copy_section_body_whitespace_only_lines = function(self) calls.section_body_copy_whitespace_only_lines = calls.section_body_copy_whitespace_only_lines + 1 end,
  copy_section_body_hyphenated_words = function(self) calls.section_body_copy_hyphenated_words = calls.section_body_copy_hyphenated_words + 1 end,
  copy_section_body_underscored_words = function(self) calls.section_body_copy_underscored_words = calls.section_body_copy_underscored_words + 1 end,
  copy_section_body_apostrophe_words = function(self) calls.section_body_copy_apostrophe_words = calls.section_body_copy_apostrophe_words + 1 end,
  copy_section_body_dotted_words = function(self) calls.section_body_copy_dotted_words = calls.section_body_copy_dotted_words + 1 end,
  copy_section_body_slashed_words = function(self) calls.section_body_copy_slashed_words = calls.section_body_copy_slashed_words + 1 end,
  copy_section_body_uppercase_words = function(self) calls.section_body_copy_uppercase_words = calls.section_body_copy_uppercase_words + 1 end,
  copy_section_body_lowercase_words = function(self) calls.section_body_copy_lowercase_words = calls.section_body_copy_lowercase_words + 1 end,
  copy_section_body_capitalized_words = function(self) calls.section_body_copy_capitalized_words = calls.section_body_copy_capitalized_words + 1 end,
  copy_section_body_mixed_case_words = function(self) calls.section_body_copy_mixed_case_words = calls.section_body_copy_mixed_case_words + 1 end,
  copy_section_body_numeric_words = function(self) calls.section_body_copy_numeric_words = calls.section_body_copy_numeric_words + 1 end,
  keep_section_body_markdown_link_lines = function(self) calls.section_body_keep_markdown_link_lines = calls.section_body_keep_markdown_link_lines + 1 end,
  keep_section_body_wiki_link_lines = function(self) calls.section_body_keep_wiki_link_lines = calls.section_body_keep_wiki_link_lines + 1 end,
  keep_section_body_tag_lines = function(self) calls.section_body_keep_tag_lines = calls.section_body_keep_tag_lines + 1 end,
  keep_section_body_inline_code_lines = function(self) calls.section_body_keep_inline_code_lines = calls.section_body_keep_inline_code_lines + 1 end,
  keep_section_body_emphasis_lines = function(self) calls.section_body_keep_emphasis_lines = calls.section_body_keep_emphasis_lines + 1 end,
  remove_section_body_markdown_link_lines = function(self) calls.section_body_remove_markdown_link_lines = calls.section_body_remove_markdown_link_lines + 1 end,
  remove_section_body_wiki_link_lines = function(self) calls.section_body_remove_wiki_link_lines = calls.section_body_remove_wiki_link_lines + 1 end,
  remove_section_body_tag_lines = function(self) calls.section_body_remove_tag_lines = calls.section_body_remove_tag_lines + 1 end,
  remove_section_body_inline_code_lines = function(self) calls.section_body_remove_inline_code_lines = calls.section_body_remove_inline_code_lines + 1 end,
  remove_section_body_emphasis_lines = function(self) calls.section_body_remove_emphasis_lines = calls.section_body_remove_emphasis_lines + 1 end,
  insert_section_body_markdown_link_line_percentage = function(self) calls.section_body_markdown_link_line_pct = calls.section_body_markdown_link_line_pct + 1 end,
  insert_section_body_wiki_link_line_percentage = function(self) calls.section_body_wiki_link_line_pct = calls.section_body_wiki_link_line_pct + 1 end,
  insert_section_body_tag_line_percentage = function(self) calls.section_body_tag_line_pct = calls.section_body_tag_line_pct + 1 end,
  insert_section_body_inline_code_line_percentage = function(self) calls.section_body_inline_code_line_pct = calls.section_body_inline_code_line_pct + 1 end,
  insert_section_body_emphasis_line_percentage = function(self) calls.section_body_emphasis_line_pct = calls.section_body_emphasis_line_pct + 1 end,
  insert_section_body_markdown_link_line_count = function(self) calls.section_body_markdown_link_line_count = calls.section_body_markdown_link_line_count + 1 end,
  insert_section_body_wiki_link_line_count = function(self) calls.section_body_wiki_link_line_count = calls.section_body_wiki_link_line_count + 1 end,
  insert_section_body_tag_line_count = function(self) calls.section_body_tag_line_count = calls.section_body_tag_line_count + 1 end,
  insert_section_body_inline_code_line_count = function(self) calls.section_body_inline_code_line_count = calls.section_body_inline_code_line_count + 1 end,
  insert_section_body_emphasis_line_count = function(self) calls.section_body_emphasis_line_count = calls.section_body_emphasis_line_count + 1 end,
  insert_section_body_markdown_link_lines = function(self) calls.section_body_insert_markdown_link_lines = calls.section_body_insert_markdown_link_lines + 1 end,
  insert_section_body_wiki_link_lines = function(self) calls.section_body_insert_wiki_link_lines = calls.section_body_insert_wiki_link_lines + 1 end,
  insert_section_body_tag_lines = function(self) calls.section_body_insert_tag_lines = calls.section_body_insert_tag_lines + 1 end,
  insert_section_body_inline_code_lines = function(self) calls.section_body_insert_inline_code_lines = calls.section_body_insert_inline_code_lines + 1 end,
  insert_section_body_emphasis_lines = function(self) calls.section_body_insert_emphasis_lines = calls.section_body_insert_emphasis_lines + 1 end,
  copy_section_body_markdown_link_lines = function(self) calls.section_body_copy_markdown_link_lines = calls.section_body_copy_markdown_link_lines + 1 end,
  copy_section_body_wiki_link_lines = function(self) calls.section_body_copy_wiki_link_lines = calls.section_body_copy_wiki_link_lines + 1 end,
  copy_section_body_tag_lines = function(self) calls.section_body_copy_tag_lines = calls.section_body_copy_tag_lines + 1 end,
  copy_section_body_inline_code_lines = function(self) calls.section_body_copy_inline_code_lines = calls.section_body_copy_inline_code_lines + 1 end,
  copy_section_body_emphasis_lines = function(self) calls.section_body_copy_emphasis_lines = calls.section_body_copy_emphasis_lines + 1 end,
  copy_section_body_todo_lines = function(self) calls.section_body_copy_todo_lines = calls.section_body_copy_todo_lines + 1 end,
  copy_section_body_fixme_lines = function(self) calls.section_body_copy_fixme_lines = calls.section_body_copy_fixme_lines + 1 end,
  copy_section_body_note_lines = function(self) calls.section_body_copy_note_lines = calls.section_body_copy_note_lines + 1 end,
  copy_section_body_warning_lines = function(self) calls.section_body_copy_warning_lines = calls.section_body_copy_warning_lines + 1 end,
  copy_section_body_hack_lines = function(self) calls.section_body_copy_hack_lines = calls.section_body_copy_hack_lines + 1 end,
  copy_section_body_period_lines = function(self) calls.section_body_copy_period_lines = calls.section_body_copy_period_lines + 1 end,
  copy_section_body_question_lines = function(self) calls.section_body_copy_question_lines = calls.section_body_copy_question_lines + 1 end,
  copy_section_body_exclamation_lines = function(self) calls.section_body_copy_exclamation_lines = calls.section_body_copy_exclamation_lines + 1 end,
  copy_section_body_colon_lines = function(self) calls.section_body_copy_colon_lines = calls.section_body_copy_colon_lines + 1 end,
  copy_section_body_semicolon_lines = function(self) calls.section_body_copy_semicolon_lines = calls.section_body_copy_semicolon_lines + 1 end,
  copy_section_body_short_lines = function(self) calls.section_body_copy_short_lines = calls.section_body_copy_short_lines + 1 end,
  copy_section_body_medium_lines = function(self) calls.section_body_copy_medium_lines = calls.section_body_copy_medium_lines + 1 end,
  copy_section_body_long_lines = function(self) calls.section_body_copy_long_lines = calls.section_body_copy_long_lines + 1 end,
  copy_section_body_very_long_lines = function(self) calls.section_body_copy_very_long_lines = calls.section_body_copy_very_long_lines + 1 end,
  copy_section_body_huge_lines = function(self) calls.section_body_copy_huge_lines = calls.section_body_copy_huge_lines + 1 end,
  insert_section_body_short_line_count = function(self) calls.section_body_short_line_count = calls.section_body_short_line_count + 1 end,
  insert_section_body_medium_line_count = function(self) calls.section_body_medium_line_count = calls.section_body_medium_line_count + 1 end,
  insert_section_body_long_line_count = function(self) calls.section_body_long_line_count = calls.section_body_long_line_count + 1 end,
  insert_section_body_very_long_line_count = function(self) calls.section_body_very_long_line_count = calls.section_body_very_long_line_count + 1 end,
  insert_section_body_huge_line_count = function(self) calls.section_body_huge_line_count = calls.section_body_huge_line_count + 1 end,
  insert_section_body_short_line_length_percentage = function(self) calls.section_body_short_line_pct = calls.section_body_short_line_pct + 1 end,
  insert_section_body_medium_line_length_percentage = function(self) calls.section_body_medium_line_pct = calls.section_body_medium_line_pct + 1 end,
  insert_section_body_long_line_length_percentage = function(self) calls.section_body_long_line_pct = calls.section_body_long_line_pct + 1 end,
  insert_section_body_very_long_line_percentage = function(self) calls.section_body_very_long_line_pct = calls.section_body_very_long_line_pct + 1 end,
  insert_section_body_huge_line_percentage = function(self) calls.section_body_huge_line_pct = calls.section_body_huge_line_pct + 1 end,
  keep_section_body_heading_lines = function(self) calls.section_body_keep_heading_lines = calls.section_body_keep_heading_lines + 1 end,
  keep_section_body_list_lines = function(self) calls.section_body_keep_list_lines = calls.section_body_keep_list_lines + 1 end,
  keep_section_body_quote_lines = function(self) calls.section_body_keep_quote_lines = calls.section_body_keep_quote_lines + 1 end,
  keep_section_body_fence_lines = function(self) calls.section_body_keep_fence_lines = calls.section_body_keep_fence_lines + 1 end,
  keep_section_body_table_lines = function(self) calls.section_body_keep_table_lines = calls.section_body_keep_table_lines + 1 end,
  remove_section_body_heading_lines = function(self) calls.section_body_remove_heading_lines = calls.section_body_remove_heading_lines + 1 end,
  remove_section_body_list_lines = function(self) calls.section_body_remove_list_lines = calls.section_body_remove_list_lines + 1 end,
  remove_section_body_quote_lines = function(self) calls.section_body_remove_quote_lines = calls.section_body_remove_quote_lines + 1 end,
  remove_section_body_fence_lines = function(self) calls.section_body_remove_fence_lines = calls.section_body_remove_fence_lines + 1 end,
  remove_section_body_table_lines = function(self) calls.section_body_remove_table_lines = calls.section_body_remove_table_lines + 1 end,
  insert_section_body_heading_lines = function(self) calls.section_body_insert_heading_lines = calls.section_body_insert_heading_lines + 1 end,
  insert_section_body_list_lines = function(self) calls.section_body_insert_list_lines = calls.section_body_insert_list_lines + 1 end,
  insert_section_body_quote_lines = function(self) calls.section_body_insert_quote_lines = calls.section_body_insert_quote_lines + 1 end,
  insert_section_body_fence_lines = function(self) calls.section_body_insert_fence_lines = calls.section_body_insert_fence_lines + 1 end,
  insert_section_body_table_lines = function(self) calls.section_body_insert_table_lines = calls.section_body_insert_table_lines + 1 end,
  copy_section_body_heading_lines = function(self) calls.section_body_copy_heading_lines = calls.section_body_copy_heading_lines + 1 end,
  copy_section_body_list_lines = function(self) calls.section_body_copy_list_lines = calls.section_body_copy_list_lines + 1 end,
  copy_section_body_quote_lines = function(self) calls.section_body_copy_quote_lines = calls.section_body_copy_quote_lines + 1 end,
  copy_section_body_fence_lines = function(self) calls.section_body_copy_fence_lines = calls.section_body_copy_fence_lines + 1 end,
  copy_section_body_table_lines = function(self) calls.section_body_copy_table_lines = calls.section_body_copy_table_lines + 1 end,
  insert_section_body_heading_line_percentage = function(self) calls.section_body_heading_line_pct = calls.section_body_heading_line_pct + 1 end,
  insert_section_body_list_line_percentage = function(self) calls.section_body_list_line_pct = calls.section_body_list_line_pct + 1 end,
  insert_section_body_quote_line_percentage = function(self) calls.section_body_quote_line_pct = calls.section_body_quote_line_pct + 1 end,
  insert_section_body_fence_line_percentage = function(self) calls.section_body_fence_line_pct = calls.section_body_fence_line_pct + 1 end,
  insert_section_body_table_line_percentage = function(self) calls.section_body_table_line_pct = calls.section_body_table_line_pct + 1 end,
  insert_section_body_hapax_percentage = function(self) calls.section_body_hapax_pct = calls.section_body_hapax_pct + 1 end,
  insert_section_body_long_word_percentage = function(self) calls.section_body_long_word_pct = calls.section_body_long_word_pct + 1 end,
  insert_section_body_short_word_percentage = function(self) calls.section_body_short_word_pct = calls.section_body_short_word_pct + 1 end,
  insert_section_body_capitalized_percentage = function(self) calls.section_body_capitalized_pct = calls.section_body_capitalized_pct + 1 end,
  insert_section_body_numeric_word_percentage = function(self) calls.section_body_numeric_word_pct = calls.section_body_numeric_word_pct + 1 end,
  insert_section_body_uppercase = function(self) calls.section_body_insert_upper = calls.section_body_insert_upper + 1 end,
  insert_section_body_lowercase = function(self) calls.section_body_insert_lower = calls.section_body_insert_lower + 1 end,
  insert_section_body_titlecase = function(self) calls.section_body_insert_title = calls.section_body_insert_title + 1 end,
  insert_section_body_sentencecase = function(self) calls.section_body_insert_sentence_case = calls.section_body_insert_sentence_case + 1 end,
  insert_section_body_togglecase = function(self) calls.section_body_insert_toggle = calls.section_body_insert_toggle + 1 end,
  copy_section_body_uppercase = function(self) calls.section_body_copy_upper = calls.section_body_copy_upper + 1 end,
  copy_section_body_lowercase = function(self) calls.section_body_copy_lower = calls.section_body_copy_lower + 1 end,
  copy_section_body_titlecase = function(self) calls.section_body_copy_title = calls.section_body_copy_title + 1 end,
  copy_section_body_sentencecase = function(self) calls.section_body_copy_sentence_case = calls.section_body_copy_sentence_case + 1 end,
  copy_section_body_togglecase = function(self) calls.section_body_copy_toggle = calls.section_body_copy_toggle + 1 end,
  insert_section_body_first_10_words = function(self) calls.section_body_insert_first_10_words = calls.section_body_insert_first_10_words + 1 end,
  insert_section_body_first_25_words = function(self) calls.section_body_insert_first_25_words = calls.section_body_insert_first_25_words + 1 end,
  insert_section_body_first_50_words = function(self) calls.section_body_insert_first_50_words = calls.section_body_insert_first_50_words + 1 end,
  insert_section_body_last_10_words = function(self) calls.section_body_insert_last_10_words = calls.section_body_insert_last_10_words + 1 end,
  insert_section_body_last_25_words = function(self) calls.section_body_insert_last_25_words = calls.section_body_insert_last_25_words + 1 end,
  copy_section_body_first_10_words = function(self) calls.section_body_copy_first_10_words = calls.section_body_copy_first_10_words + 1 end,
  copy_section_body_first_25_words = function(self) calls.section_body_copy_first_25_words = calls.section_body_copy_first_25_words + 1 end,
  copy_section_body_first_50_words = function(self) calls.section_body_copy_first_50_words = calls.section_body_copy_first_50_words + 1 end,
  copy_section_body_last_10_words = function(self) calls.section_body_copy_last_10_words = calls.section_body_copy_last_10_words + 1 end,
  copy_section_body_last_25_words = function(self) calls.section_body_copy_last_25_words = calls.section_body_copy_last_25_words + 1 end,
  insert_section_body_first_3_sentences = function(self) calls.section_body_insert_first_3_sentences = calls.section_body_insert_first_3_sentences + 1 end,
  insert_section_body_first_5_sentences = function(self) calls.section_body_insert_first_5_sentences = calls.section_body_insert_first_5_sentences + 1 end,
  insert_section_body_first_10_sentences = function(self) calls.section_body_insert_first_10_sentences = calls.section_body_insert_first_10_sentences + 1 end,
  insert_section_body_last_5_sentences = function(self) calls.section_body_insert_last_5_sentences = calls.section_body_insert_last_5_sentences + 1 end,
  insert_section_body_last_10_sentences = function(self) calls.section_body_insert_last_10_sentences = calls.section_body_insert_last_10_sentences + 1 end,
  copy_section_body_first_3_sentences = function(self) calls.section_body_copy_first_3_sentences = calls.section_body_copy_first_3_sentences + 1 end,
  copy_section_body_first_5_sentences = function(self) calls.section_body_copy_first_5_sentences = calls.section_body_copy_first_5_sentences + 1 end,
  copy_section_body_first_10_sentences = function(self) calls.section_body_copy_first_10_sentences = calls.section_body_copy_first_10_sentences + 1 end,
  copy_section_body_last_5_sentences = function(self) calls.section_body_copy_last_5_sentences = calls.section_body_copy_last_5_sentences + 1 end,
  copy_section_body_last_10_sentences = function(self) calls.section_body_copy_last_10_sentences = calls.section_body_copy_last_10_sentences + 1 end,
  insert_section_body_first_paragraph_block = function(self) calls.section_body_insert_first_paragraph = calls.section_body_insert_first_paragraph + 1 end,
  insert_section_body_first_3_paragraphs = function(self) calls.section_body_insert_first_3_paragraphs = calls.section_body_insert_first_3_paragraphs + 1 end,
  insert_section_body_first_5_paragraphs = function(self) calls.section_body_insert_first_5_paragraphs = calls.section_body_insert_first_5_paragraphs + 1 end,
  insert_section_body_last_3_paragraphs = function(self) calls.section_body_insert_last_3_paragraphs = calls.section_body_insert_last_3_paragraphs + 1 end,
  insert_section_body_last_5_paragraphs = function(self) calls.section_body_insert_last_5_paragraphs = calls.section_body_insert_last_5_paragraphs + 1 end,
  copy_section_body_first_paragraph_block = function(self) calls.section_body_copy_first_paragraph = calls.section_body_copy_first_paragraph + 1 end,
  copy_section_body_first_3_paragraphs = function(self) calls.section_body_copy_first_3_paragraphs = calls.section_body_copy_first_3_paragraphs + 1 end,
  copy_section_body_first_5_paragraphs = function(self) calls.section_body_copy_first_5_paragraphs = calls.section_body_copy_first_5_paragraphs + 1 end,
  copy_section_body_last_3_paragraphs = function(self) calls.section_body_copy_last_3_paragraphs = calls.section_body_copy_last_3_paragraphs + 1 end,
  copy_section_body_last_5_paragraphs = function(self) calls.section_body_copy_last_5_paragraphs = calls.section_body_copy_last_5_paragraphs + 1 end,
  insert_section_body_first_3_lines = function(self) calls.section_body_insert_first_3_lines = calls.section_body_insert_first_3_lines + 1 end,
  insert_section_body_first_5_lines = function(self) calls.section_body_insert_first_5_lines = calls.section_body_insert_first_5_lines + 1 end,
  insert_section_body_first_10_lines = function(self) calls.section_body_insert_first_10_lines = calls.section_body_insert_first_10_lines + 1 end,
  insert_section_body_last_5_lines = function(self) calls.section_body_insert_last_5_lines = calls.section_body_insert_last_5_lines + 1 end,
  insert_section_body_last_10_lines = function(self) calls.section_body_insert_last_10_lines = calls.section_body_insert_last_10_lines + 1 end,
  copy_section_body_first_3_lines = function(self) calls.section_body_copy_first_3_lines = calls.section_body_copy_first_3_lines + 1 end,
  copy_section_body_first_5_lines = function(self) calls.section_body_copy_first_5_lines = calls.section_body_copy_first_5_lines + 1 end,
  copy_section_body_first_10_lines = function(self) calls.section_body_copy_first_10_lines = calls.section_body_copy_first_10_lines + 1 end,
  copy_section_body_last_5_lines = function(self) calls.section_body_copy_last_5_lines = calls.section_body_copy_last_5_lines + 1 end,
  copy_section_body_last_10_lines = function(self) calls.section_body_copy_last_10_lines = calls.section_body_copy_last_10_lines + 1 end,
  strip_section_body_colon_numbers = function(self) calls.section_body_strip_colon_numbers = calls.section_body_strip_colon_numbers + 1 end,
  strip_section_body_dot_numbers = function(self) calls.section_body_strip_dot_numbers = calls.section_body_strip_dot_numbers + 1 end,
  strip_section_body_paren_numbers = function(self) calls.section_body_strip_paren_numbers = calls.section_body_strip_paren_numbers + 1 end,
  strip_section_body_pipe_numbers = function(self) calls.section_body_strip_pipe_numbers = calls.section_body_strip_pipe_numbers + 1 end,
  strip_section_body_any_numbers = function(self) calls.section_body_strip_any_numbers = calls.section_body_strip_any_numbers + 1 end,
  number_section_body_lines = function(self) calls.section_body_number_lines = calls.section_body_number_lines + 1 end,
  number_section_body_zero_padded_lines = function(self) calls.section_body_number_zero_lines = calls.section_body_number_zero_lines + 1 end,
  number_section_body_right_aligned_lines = function(self) calls.section_body_number_right_lines = calls.section_body_number_right_lines + 1 end,
  number_section_body_nonblank = function(self) calls.section_body_number_nonblank = calls.section_body_number_nonblank + 1 end,
  renumber_section_body_nonblank = function(self) calls.section_body_renumber_nonblank = calls.section_body_renumber_nonblank + 1 end,
  insert_section_body_with_line_numbers = function(self) calls.section_body_insert_line_numbers = calls.section_body_insert_line_numbers + 1 end,
  insert_section_body_with_zero_padded_lines = function(self) calls.section_body_insert_zero_padded_lines = calls.section_body_insert_zero_padded_lines + 1 end,
  insert_section_body_with_right_aligned_lines = function(self) calls.section_body_insert_right_aligned_lines = calls.section_body_insert_right_aligned_lines + 1 end,
  insert_section_body_with_nonblank_line_numbers = function(self) calls.section_body_insert_nonblank_line_numbers = calls.section_body_insert_nonblank_line_numbers + 1 end,
  insert_section_body_renumbered_nonblank = function(self) calls.section_body_insert_renumbered_nonblank = calls.section_body_insert_renumbered_nonblank + 1 end,
  copy_section_body_with_line_numbers = function(self) calls.section_body_copy_line_numbers = calls.section_body_copy_line_numbers + 1 end,
  copy_section_body_with_zero_padded_lines = function(self) calls.section_body_copy_zero_padded_lines = calls.section_body_copy_zero_padded_lines + 1 end,
  copy_section_body_with_right_aligned_lines = function(self) calls.section_body_copy_right_aligned_lines = calls.section_body_copy_right_aligned_lines + 1 end,
  copy_section_body_with_nonblank_line_numbers = function(self) calls.section_body_copy_nonblank_line_numbers = calls.section_body_copy_nonblank_line_numbers + 1 end,
  copy_section_body_renumbered_nonblank = function(self) calls.section_body_copy_renumbered_nonblank = calls.section_body_copy_renumbered_nonblank + 1 end,
  insert_section_body_overview_yaml = function(self) calls.section_body_ins_overview_yaml = calls.section_body_ins_overview_yaml + 1 end,
  insert_section_body_line_yaml = function(self) calls.section_body_ins_line_yaml = calls.section_body_ins_line_yaml + 1 end,
  insert_section_body_vocabulary_yaml = function(self) calls.section_body_ins_vocab_yaml = calls.section_body_ins_vocab_yaml + 1 end,
  insert_section_body_sentence_yaml = function(self) calls.section_body_ins_sentence_yaml = calls.section_body_ins_sentence_yaml + 1 end,
  insert_section_body_paragraph_yaml = function(self) calls.section_body_ins_paragraph_yaml = calls.section_body_ins_paragraph_yaml + 1 end,
  copy_section_body_overview_yaml = function(self) calls.section_body_overview_yaml = calls.section_body_overview_yaml + 1 end,
  copy_section_body_line_yaml = function(self) calls.section_body_line_yaml = calls.section_body_line_yaml + 1 end,
  copy_section_body_vocabulary_yaml = function(self) calls.section_body_vocab_yaml = calls.section_body_vocab_yaml + 1 end,
  copy_section_body_sentence_yaml = function(self) calls.section_body_sentence_yaml = calls.section_body_sentence_yaml + 1 end,
  copy_section_body_paragraph_yaml = function(self) calls.section_body_paragraph_yaml = calls.section_body_paragraph_yaml + 1 end,
  insert_section_body_overview_html = function(self) calls.section_body_ins_overview_html = calls.section_body_ins_overview_html + 1 end,
  insert_section_body_line_html = function(self) calls.section_body_ins_line_html = calls.section_body_ins_line_html + 1 end,
  insert_section_body_vocabulary_html = function(self) calls.section_body_ins_vocab_html = calls.section_body_ins_vocab_html + 1 end,
  insert_section_body_sentence_html = function(self) calls.section_body_ins_sentence_html = calls.section_body_ins_sentence_html + 1 end,
  insert_section_body_paragraph_html = function(self) calls.section_body_ins_paragraph_html = calls.section_body_ins_paragraph_html + 1 end,
  copy_section_body_overview_html = function(self) calls.section_body_overview_html = calls.section_body_overview_html + 1 end,
  copy_section_body_line_html = function(self) calls.section_body_line_html = calls.section_body_line_html + 1 end,
  copy_section_body_vocabulary_html = function(self) calls.section_body_vocab_html = calls.section_body_vocab_html + 1 end,
  copy_section_body_sentence_html = function(self) calls.section_body_sentence_html = calls.section_body_sentence_html + 1 end,
  copy_section_body_paragraph_html = function(self) calls.section_body_paragraph_html = calls.section_body_paragraph_html + 1 end,
  insert_section_body_overview_tsv = function(self) calls.section_body_ins_overview_tsv = calls.section_body_ins_overview_tsv + 1 end,
  insert_section_body_line_tsv = function(self) calls.section_body_ins_line_tsv = calls.section_body_ins_line_tsv + 1 end,
  insert_section_body_vocabulary_tsv = function(self) calls.section_body_ins_vocab_tsv = calls.section_body_ins_vocab_tsv + 1 end,
  insert_section_body_sentence_tsv = function(self) calls.section_body_ins_sentence_tsv = calls.section_body_ins_sentence_tsv + 1 end,
  insert_section_body_paragraph_tsv = function(self) calls.section_body_ins_paragraph_tsv = calls.section_body_ins_paragraph_tsv + 1 end,
  copy_section_body_overview_tsv = function(self) calls.section_body_overview_tsv = calls.section_body_overview_tsv + 1 end,
  copy_section_body_line_tsv = function(self) calls.section_body_line_tsv = calls.section_body_line_tsv + 1 end,
  copy_section_body_vocabulary_tsv = function(self) calls.section_body_vocab_tsv = calls.section_body_vocab_tsv + 1 end,
  copy_section_body_sentence_tsv = function(self) calls.section_body_sentence_tsv = calls.section_body_sentence_tsv + 1 end,
  copy_section_body_paragraph_tsv = function(self) calls.section_body_paragraph_tsv = calls.section_body_paragraph_tsv + 1 end,
  copy_section_body_overview_csv = function(self) calls.section_body_overview_csv = calls.section_body_overview_csv + 1 end,
  copy_section_body_line_csv = function(self) calls.section_body_line_csv = calls.section_body_line_csv + 1 end,
  copy_section_body_vocabulary_csv = function(self) calls.section_body_vocab_csv = calls.section_body_vocab_csv + 1 end,
  copy_section_body_sentence_csv = function(self) calls.section_body_sentence_csv = calls.section_body_sentence_csv + 1 end,
  copy_section_body_paragraph_csv = function(self) calls.section_body_paragraph_csv = calls.section_body_paragraph_csv + 1 end,
  insert_section_body_overview_table = function(self) calls.section_body_ins_overview_table = calls.section_body_ins_overview_table + 1 end,
  insert_section_body_line_table = function(self) calls.section_body_ins_line_table = calls.section_body_ins_line_table + 1 end,
  insert_section_body_vocabulary_table = function(self) calls.section_body_ins_vocab_table = calls.section_body_ins_vocab_table + 1 end,
  insert_section_body_sentence_table = function(self) calls.section_body_ins_sentence_table = calls.section_body_ins_sentence_table + 1 end,
  insert_section_body_paragraph_table = function(self) calls.section_body_ins_paragraph_table = calls.section_body_ins_paragraph_table + 1 end,
  copy_section_body_overview_table = function(self) calls.section_body_overview_table = calls.section_body_overview_table + 1 end,
  copy_section_body_line_table = function(self) calls.section_body_line_table = calls.section_body_line_table + 1 end,
  copy_section_body_vocabulary_table = function(self) calls.section_body_vocab_table = calls.section_body_vocab_table + 1 end,
  copy_section_body_sentence_table = function(self) calls.section_body_sentence_table = calls.section_body_sentence_table + 1 end,
  copy_section_body_paragraph_table = function(self) calls.section_body_paragraph_table = calls.section_body_paragraph_table + 1 end,
  insert_section_body_overview_json = function(self) calls.section_body_ins_overview_json = calls.section_body_ins_overview_json + 1 end,
  insert_section_body_line_json = function(self) calls.section_body_ins_line_json = calls.section_body_ins_line_json + 1 end,
  insert_section_body_vocabulary_json = function(self) calls.section_body_ins_vocab_json = calls.section_body_ins_vocab_json + 1 end,
  insert_section_body_sentence_json = function(self) calls.section_body_ins_sentence_json = calls.section_body_ins_sentence_json + 1 end,
  insert_section_body_paragraph_json = function(self) calls.section_body_ins_paragraph_json = calls.section_body_ins_paragraph_json + 1 end,
  copy_section_body_overview_json = function(self) calls.section_body_overview_json = calls.section_body_overview_json + 1 end,
  copy_section_body_line_json = function(self) calls.section_body_line_json = calls.section_body_line_json + 1 end,
  copy_section_body_vocabulary_summary_json = function(self) calls.section_body_vocab_summary_json = calls.section_body_vocab_summary_json + 1 end,
  copy_section_body_sentence_json = function(self) calls.section_body_sentence_json = calls.section_body_sentence_json + 1 end,
  copy_section_body_paragraph_json = function(self) calls.section_body_paragraph_json = calls.section_body_paragraph_json + 1 end,
  insert_section_body_overview_summary = function(self) calls.section_body_ins_overview = calls.section_body_ins_overview + 1 end,
  insert_section_body_line_summary = function(self) calls.section_body_ins_line = calls.section_body_ins_line + 1 end,
  insert_section_body_vocabulary_summary = function(self) calls.section_body_ins_vocab = calls.section_body_ins_vocab + 1 end,
  insert_section_body_sentence_summary = function(self) calls.section_body_ins_sentence = calls.section_body_ins_sentence + 1 end,
  insert_section_body_paragraph_summary = function(self) calls.section_body_ins_paragraph = calls.section_body_ins_paragraph + 1 end,
  copy_section_body_overview_summary = function(self) calls.section_body_overview_summary = calls.section_body_overview_summary + 1 end,
  copy_section_body_line_summary = function(self) calls.section_body_line_summary = calls.section_body_line_summary + 1 end,
  copy_section_body_vocabulary_summary = function(self) calls.section_body_vocabulary_summary = calls.section_body_vocabulary_summary + 1 end,
  copy_section_body_sentence_summary = function(self) calls.section_body_sentence_summary = calls.section_body_sentence_summary + 1 end,
  copy_section_body_paragraph_summary = function(self) calls.section_body_paragraph_summary = calls.section_body_paragraph_summary + 1 end,
  insert_section_body_first_line_number = function(self) calls.section_body_first_line_number = calls.section_body_first_line_number + 1 end,
  insert_section_body_last_line_number = function(self) calls.section_body_last_line_number = calls.section_body_last_line_number + 1 end,
  insert_section_body_shortest_line_number = function(self) calls.section_body_short_line_number = calls.section_body_short_line_number + 1 end,
  insert_section_body_longest_line_number = function(self) calls.section_body_long_line_number = calls.section_body_long_line_number + 1 end,
  insert_section_body_middle_line_number = function(self) calls.section_body_mid_line_number = calls.section_body_mid_line_number + 1 end,
  insert_section_body_first_paragraph_column = function(self) calls.section_body_first_para_col = calls.section_body_first_para_col + 1 end,
  insert_section_body_last_paragraph_column = function(self) calls.section_body_last_para_col = calls.section_body_last_para_col + 1 end,
  insert_section_body_shortest_paragraph_column = function(self) calls.section_body_short_para_col = calls.section_body_short_para_col + 1 end,
  insert_section_body_longest_paragraph_column = function(self) calls.section_body_long_para_col = calls.section_body_long_para_col + 1 end,
  insert_section_body_middle_paragraph_column = function(self) calls.section_body_mid_para_col = calls.section_body_mid_para_col + 1 end,
  insert_section_body_first_sentence_column = function(self) calls.section_body_first_sent_col = calls.section_body_first_sent_col + 1 end,
  insert_section_body_last_sentence_column = function(self) calls.section_body_last_sent_col = calls.section_body_last_sent_col + 1 end,
  insert_section_body_shortest_sentence_column = function(self) calls.section_body_short_sent_col = calls.section_body_short_sent_col + 1 end,
  insert_section_body_longest_sentence_column = function(self) calls.section_body_long_sent_col = calls.section_body_long_sent_col + 1 end,
  insert_section_body_middle_sentence_column = function(self) calls.section_body_mid_sent_col = calls.section_body_mid_sent_col + 1 end,
  insert_section_body_first_sentence_line = function(self) calls.section_body_first_sent_line = calls.section_body_first_sent_line + 1 end,
  insert_section_body_last_sentence_line = function(self) calls.section_body_last_sent_line = calls.section_body_last_sent_line + 1 end,
  insert_section_body_shortest_sentence_line = function(self) calls.section_body_short_sent_line = calls.section_body_short_sent_line + 1 end,
  insert_section_body_longest_sentence_line = function(self) calls.section_body_long_sent_line = calls.section_body_long_sent_line + 1 end,
  insert_section_body_middle_sentence_line = function(self) calls.section_body_mid_sent_line = calls.section_body_mid_sent_line + 1 end,
  insert_section_body_first_paragraph_line = function(self) calls.section_body_first_para_line = calls.section_body_first_para_line + 1 end,
  insert_section_body_last_paragraph_line = function(self) calls.section_body_last_para_line = calls.section_body_last_para_line + 1 end,
  insert_section_body_shortest_paragraph_line = function(self) calls.section_body_short_para_line = calls.section_body_short_para_line + 1 end,
  insert_section_body_longest_paragraph_line = function(self) calls.section_body_long_para_line = calls.section_body_long_para_line + 1 end,
  insert_section_body_middle_paragraph_line = function(self) calls.section_body_mid_para_line = calls.section_body_mid_para_line + 1 end,
  insert_section_body_first_word_column = function(self) calls.section_body_first_word_col = calls.section_body_first_word_col + 1 end,
  insert_section_body_last_word_column = function(self) calls.section_body_last_word_col = calls.section_body_last_word_col + 1 end,
  insert_section_body_longest_word_column = function(self) calls.section_body_long_word_col = calls.section_body_long_word_col + 1 end,
  insert_section_body_shortest_word_column = function(self) calls.section_body_short_word_col = calls.section_body_short_word_col + 1 end,
  insert_section_body_common_word_column = function(self) calls.section_body_common_word_col = calls.section_body_common_word_col + 1 end,
  insert_section_body_first_word_line = function(self) calls.section_body_first_word_line = calls.section_body_first_word_line + 1 end,
  insert_section_body_last_word_line = function(self) calls.section_body_last_word_line = calls.section_body_last_word_line + 1 end,
  insert_section_body_longest_word_line = function(self) calls.section_body_long_word_line = calls.section_body_long_word_line + 1 end,
  insert_section_body_shortest_word_line = function(self) calls.section_body_short_word_line = calls.section_body_short_word_line + 1 end,
  insert_section_body_common_word_line = function(self) calls.section_body_common_word_line = calls.section_body_common_word_line + 1 end,
  insert_section_body_first_word_occurrences = function(self) calls.section_body_first_word_occ = calls.section_body_first_word_occ + 1 end,
  insert_section_body_last_word_occurrences = function(self) calls.section_body_last_word_occ = calls.section_body_last_word_occ + 1 end,
  insert_section_body_longest_word_occurrences = function(self) calls.section_body_long_word_occ = calls.section_body_long_word_occ + 1 end,
  insert_section_body_shortest_word_occurrences = function(self) calls.section_body_short_word_occ = calls.section_body_short_word_occ + 1 end,
  insert_section_body_common_word_occurrences = function(self) calls.section_body_common_word_occ = calls.section_body_common_word_occ + 1 end,
  copy_section_body_first_line = function(self) calls.section_body_copy_first_line = calls.section_body_copy_first_line + 1 end,
  copy_section_body_last_line = function(self) calls.section_body_copy_last_line = calls.section_body_copy_last_line + 1 end,
  copy_section_body_shortest_line = function(self) calls.section_body_copy_short_line = calls.section_body_copy_short_line + 1 end,
  copy_section_body_longest_line = function(self) calls.section_body_copy_long_line = calls.section_body_copy_long_line + 1 end,
  copy_section_body_middle_line = function(self) calls.section_body_copy_mid_line = calls.section_body_copy_mid_line + 1 end,
  copy_section_body_first_paragraph = function(self) calls.section_body_copy_first_para = calls.section_body_copy_first_para + 1 end,
  copy_section_body_last_paragraph = function(self) calls.section_body_copy_last_para = calls.section_body_copy_last_para + 1 end,
  copy_section_body_shortest_paragraph = function(self) calls.section_body_copy_short_para = calls.section_body_copy_short_para + 1 end,
  copy_section_body_longest_paragraph = function(self) calls.section_body_copy_long_para = calls.section_body_copy_long_para + 1 end,
  copy_section_body_middle_paragraph = function(self) calls.section_body_copy_mid_para = calls.section_body_copy_mid_para + 1 end,
  copy_section_body_first_sentence = function(self) calls.section_body_copy_first_sent = calls.section_body_copy_first_sent + 1 end,
  copy_section_body_last_sentence = function(self) calls.section_body_copy_last_sent = calls.section_body_copy_last_sent + 1 end,
  copy_section_body_shortest_sentence = function(self) calls.section_body_copy_short_sent = calls.section_body_copy_short_sent + 1 end,
  copy_section_body_longest_sentence = function(self) calls.section_body_copy_long_sent = calls.section_body_copy_long_sent + 1 end,
  copy_section_body_middle_sentence = function(self) calls.section_body_copy_mid_sent = calls.section_body_copy_mid_sent + 1 end,
  copy_section_body_first_word = function(self) calls.section_body_first_word = calls.section_body_first_word + 1 end,
  copy_section_body_last_word = function(self) calls.section_body_last_word = calls.section_body_last_word + 1 end,
  copy_section_body_longest_word = function(self) calls.section_body_longest_word = calls.section_body_longest_word + 1 end,
  copy_section_body_shortest_word = function(self) calls.section_body_shortest_word = calls.section_body_shortest_word + 1 end,
  copy_section_body_common_word = function(self) calls.section_body_common_word = calls.section_body_common_word + 1 end,
  copy_section_body_paragraphs_list = function(self) calls.section_body_para_list = calls.section_body_para_list + 1 end,
  copy_section_body_paragraphs_numbered = function(self) calls.section_body_para_numbered = calls.section_body_para_numbered + 1 end,
  copy_section_body_paragraphs_unique = function(self) calls.section_body_para_unique = calls.section_body_para_unique + 1 end,
  copy_section_body_paragraphs_long = function(self) calls.section_body_para_long = calls.section_body_para_long + 1 end,
  copy_section_body_paragraphs_counts = function(self) calls.section_body_para_counts = calls.section_body_para_counts + 1 end,
  copy_section_body_sentences_list = function(self) calls.section_body_sent_list = calls.section_body_sent_list + 1 end,
  copy_section_body_sentences_numbered = function(self) calls.section_body_sent_numbered = calls.section_body_sent_numbered + 1 end,
  copy_section_body_sentences_unique = function(self) calls.section_body_sent_unique = calls.section_body_sent_unique + 1 end,
  copy_section_body_sentences_long = function(self) calls.section_body_sent_long = calls.section_body_sent_long + 1 end,
  copy_section_body_sentences_counts = function(self) calls.section_body_sent_counts = calls.section_body_sent_counts + 1 end,
  copy_section_body_json = function(self) calls.section_body_copy_json = calls.section_body_copy_json + 1 end,
  copy_section_body_code = function(self) calls.section_body_copy_inline = calls.section_body_copy_inline + 1 end,
  copy_section_body_numbered = function(self) calls.section_body_copy_numbered = calls.section_body_copy_numbered + 1 end,
  copy_section_body_html_pre = function(self) calls.section_body_copy_html = calls.section_body_copy_html + 1 end,
  copy_section_body_fence = function(self) calls.section_body_copy_fence = calls.section_body_copy_fence + 1 end,
  section_body_join = function(self) calls.section_body_join = calls.section_body_join + 1 end,
  section_body_normalize = function(self) calls.section_body_normalize = calls.section_body_normalize + 1 end,
  section_body_sentences = function(self) calls.section_body_split_sentences = calls.section_body_split_sentences + 1 end,
  section_body_wrap_60 = function(self) calls.section_body_wrap60 = calls.section_body_wrap60 + 1 end,
  section_body_wrap_70 = function(self) calls.section_body_wrap70 = calls.section_body_wrap70 + 1 end,
  section_body_wrap_72 = function(self) calls.section_body_wrap72 = calls.section_body_wrap72 + 1 end,
  section_body_wrap_80 = function(self) calls.section_body_wrap80 = calls.section_body_wrap80 + 1 end,
  section_body_wrap_90 = function(self) calls.section_body_wrap90 = calls.section_body_wrap90 + 1 end,
  section_body_wrap_100 = function(self) calls.section_body_wrap100 = calls.section_body_wrap100 + 1 end,
  section_body_wrap_120 = function(self) calls.section_body_wrap120 = calls.section_body_wrap120 + 1 end,
  arrange_section_body_lines_alpha = function(self) calls.section_body_lines_alpha = calls.section_body_lines_alpha + 1 end,
  arrange_section_body_lines_reverse = function(self) calls.section_body_lines_reverse = calls.section_body_lines_reverse + 1 end,
  arrange_section_body_lines_length = function(self) calls.section_body_lines_length = calls.section_body_lines_length + 1 end,
  arrange_section_body_lines_dedupe = function(self) calls.section_body_lines_dedupe = calls.section_body_lines_dedupe + 1 end,
  arrange_section_body_lines_number = function(self) calls.section_body_lines_number = calls.section_body_lines_number + 1 end,
  arrange_section_body_lines_alpha_desc = function(self) calls.section_body_lines_alpha_desc = calls.section_body_lines_alpha_desc + 1 end,
  arrange_section_body_lines_length_desc = function(self) calls.section_body_lines_length_desc = calls.section_body_lines_length_desc + 1 end,
  arrange_section_body_lines_words_asc = function(self) calls.section_body_lines_words_asc = calls.section_body_lines_words_asc + 1 end,
  arrange_section_body_lines_words_desc = function(self) calls.section_body_lines_words_desc = calls.section_body_lines_words_desc + 1 end,
  arrange_section_body_lines_indent = function(self) calls.section_body_lines_indent = calls.section_body_lines_indent + 1 end,
  insert_section_body_longest_paragraph = function(self) calls.section_body_longest_para = calls.section_body_longest_para + 1 end,
  insert_section_body_shortest_paragraph = function(self) calls.section_body_shortest_para = calls.section_body_shortest_para + 1 end,
  insert_section_body_average_paragraph = function(self) calls.section_body_avg_para = calls.section_body_avg_para + 1 end,
  insert_section_body_longest_paragraph_text = function(self) calls.section_body_longest_para_text = calls.section_body_longest_para_text + 1 end,
  insert_section_body_paragraphs_per_heading = function(self) calls.section_body_paras_per_heading = calls.section_body_paras_per_heading + 1 end,
  insert_section_body_longest_sentence = function(self) calls.section_body_longest_sentence = calls.section_body_longest_sentence + 1 end,
  insert_section_body_shortest_sentence = function(self) calls.section_body_shortest_sentence = calls.section_body_shortest_sentence + 1 end,
  insert_section_body_longest_sentence_text = function(self) calls.section_body_longest_sentence_text = calls.section_body_longest_sentence_text + 1 end,
  insert_section_body_sentences_per_paragraph = function(self) calls.section_body_sentences_per_para = calls.section_body_sentences_per_para + 1 end,
  insert_section_body_long_sentences = function(self) calls.section_body_long_sentences = calls.section_body_long_sentences + 1 end,
  insert_section_body_shortest_line = function(self) calls.section_body_shortest_line = calls.section_body_shortest_line + 1 end,
  insert_section_body_average_line = function(self) calls.section_body_avg_line = calls.section_body_avg_line + 1 end,
  insert_section_body_blank_lines = function(self) calls.section_body_blank_lines = calls.section_body_blank_lines + 1 end,
  insert_section_body_nonblank_lines = function(self) calls.section_body_nonblank_lines = calls.section_body_nonblank_lines + 1 end,
  insert_section_body_longest_line_text = function(self) calls.section_body_longest_line_text = calls.section_body_longest_line_text + 1 end,
  insert_section_body_second_common_word = function(self) calls.section_body_second_word = calls.section_body_second_word + 1 end,
  insert_section_body_least_common_word = function(self) calls.section_body_least_word = calls.section_body_least_word + 1 end,
  insert_section_body_hapax_count = function(self) calls.section_body_hapax = calls.section_body_hapax + 1 end,
  insert_section_body_longest_word_length = function(self) calls.section_body_longest_word_length = calls.section_body_longest_word_length + 1 end,
  insert_section_body_shortest_word_length = function(self) calls.section_body_shortest_word_length = calls.section_body_shortest_word_length + 1 end,
  copy_section_body_vocabulary_frequency = function(self) calls.section_body_vocab_freq = calls.section_body_vocab_freq + 1 end,
  copy_section_body_vocabulary_top = function(self) calls.section_body_vocab_top = calls.section_body_vocab_top + 1 end,
  copy_section_body_vocabulary_alphabetical = function(self) calls.section_body_vocab_alpha = calls.section_body_vocab_alpha + 1 end,
  copy_section_body_vocabulary_hapax = function(self) calls.section_body_vocab_hapax = calls.section_body_vocab_hapax + 1 end,
  copy_section_body_vocabulary_json = function(self) calls.section_body_vocab_json = calls.section_body_vocab_json + 1 end,
  insert_section_body_unique_words = function(self) calls.section_body_unique = calls.section_body_unique + 1 end,
  insert_section_body_longest_line = function(self) calls.section_body_longest_line = calls.section_body_longest_line + 1 end,
  insert_section_body_average_word_length = function(self) calls.section_body_avg_word = calls.section_body_avg_word + 1 end,
  insert_section_body_sentences = function(self) calls.section_body_sentences = calls.section_body_sentences + 1 end,
  insert_section_body_reading_time = function(self) calls.section_body_reading = calls.section_body_reading + 1 end,
  copy_section_body_markdown_links = function(self) calls.section_body_copy_md_links = calls.section_body_copy_md_links + 1 end,
  copy_section_body_wiki_links = function(self) calls.section_body_copy_wiki_links = calls.section_body_copy_wiki_links + 1 end,
  copy_section_body_tags = function(self) calls.section_body_copy_tags = calls.section_body_copy_tags + 1 end,
  copy_section_body_code_fences = function(self) calls.section_body_copy_code = calls.section_body_copy_code + 1 end,
  copy_section_body_tables = function(self) calls.section_body_copy_tables = calls.section_body_copy_tables + 1 end,
  insert_section_body_markdown_links = function(self) calls.section_body_md_links = calls.section_body_md_links + 1 end,
  insert_section_body_wiki_links = function(self) calls.section_body_wiki_links = calls.section_body_wiki_links + 1 end,
  insert_section_body_tags = function(self) calls.section_body_tags = calls.section_body_tags + 1 end,
  insert_section_body_code_fences = function(self) calls.section_body_fences = calls.section_body_fences + 1 end,
  insert_section_body_table_rows = function(self) calls.section_body_tables = calls.section_body_tables + 1 end,
  insert_section_body_characters = function(self) calls.section_body_chars = calls.section_body_chars + 1 end,
  insert_section_body_words = function(self) calls.section_body_words = calls.section_body_words + 1 end,
  insert_section_body_lines = function(self) calls.section_body_lines = calls.section_body_lines + 1 end,
  insert_section_body_paragraphs = function(self) calls.section_body_paragraphs = calls.section_body_paragraphs + 1 end,
  insert_section_body_headings = function(self) calls.section_body_headings = calls.section_body_headings + 1 end,
  strip_section_body_links = function(self) calls.section_body_strip_links = calls.section_body_strip_links + 1 end,
  strip_section_body_wiki_links = function(self) calls.section_body_strip_wiki = calls.section_body_strip_wiki + 1 end,
  strip_section_body_tags = function(self) calls.section_body_strip_tags = calls.section_body_strip_tags + 1 end,
  strip_section_body_emphasis = function(self) calls.section_body_strip_emphasis = calls.section_body_strip_emphasis + 1 end,
  strip_section_body_code = function(self) calls.section_body_strip_code = calls.section_body_strip_code + 1 end,
  section_body_note = function(self) calls.section_body_note = calls.section_body_note + 1 end,
  section_body_tip = function(self) calls.section_body_tip = calls.section_body_tip + 1 end,
  section_body_important = function(self) calls.section_body_important = calls.section_body_important + 1 end,
  section_body_warning = function(self) calls.section_body_warning = calls.section_body_warning + 1 end,
  section_body_caution = function(self) calls.section_body_caution = calls.section_body_caution + 1 end,
  section_body_quote = function(self) calls.section_body_quote = calls.section_body_quote + 1 end,
  section_body_bullets = function(self) calls.section_body_bullets = calls.section_body_bullets + 1 end,
  section_body_ordered = function(self) calls.section_body_ordered = calls.section_body_ordered + 1 end,
  section_body_tasks = function(self) calls.section_body_tasks = calls.section_body_tasks + 1 end,
  section_body_plain = function(self) calls.section_body_plain = calls.section_body_plain + 1 end,
  section_body_bold = function(self) calls.section_body_bold = calls.section_body_bold + 1 end,
  section_body_italic = function(self) calls.section_body_italic = calls.section_body_italic + 1 end,
  section_body_code = function(self) calls.section_body_code = calls.section_body_code + 1 end,
  section_body_strike = function(self) calls.section_body_strike = calls.section_body_strike + 1 end,
  section_body_highlight = function(self) calls.section_body_highlight = calls.section_body_highlight + 1 end,
  section_body_upper = function(self) calls.section_body_upper = calls.section_body_upper + 1 end,
  section_body_lower = function(self) calls.section_body_lower = calls.section_body_lower + 1 end,
  section_body_title = function(self) calls.section_body_title = calls.section_body_title + 1 end,
  section_body_sentence = function(self) calls.section_body_sentence = calls.section_body_sentence + 1 end,
  section_body_toggle = function(self) calls.section_body_toggle = calls.section_body_toggle + 1 end,
  arrange_section_alpha = function(self) calls.section_sort_alpha = calls.section_sort_alpha + 1 end,
  arrange_section_reverse = function(self) calls.section_sort_reverse = calls.section_sort_reverse + 1 end,
  arrange_section_length = function(self) calls.section_sort_length = calls.section_sort_length + 1 end,
  arrange_section_words = function(self) calls.section_sort_words = calls.section_sort_words + 1 end,
  arrange_section_alpha_desc = function(self) calls.section_sort_alpha_desc = calls.section_sort_alpha_desc + 1 end,
  arrange_section_length_desc = function(self) calls.section_sort_length_desc = calls.section_sort_length_desc + 1 end,
  arrange_section_words_desc = function(self) calls.section_sort_words_desc = calls.section_sort_words_desc + 1 end,
  arrange_section_lines = function(self) calls.section_sort_lines = calls.section_sort_lines + 1 end,
  arrange_section_lines_desc = function(self) calls.section_sort_lines_desc = calls.section_sort_lines_desc + 1 end,
  arrange_section_dedupe = function(self) calls.section_dedupe = calls.section_dedupe + 1 end,
  strip_section_links = function(self) calls.section_strip_links = calls.section_strip_links + 1 end,
  strip_section_wiki_links = function(self) calls.section_strip_wiki = calls.section_strip_wiki + 1 end,
  strip_section_tags = function(self) calls.section_strip_tags = calls.section_strip_tags + 1 end,
  strip_section_emphasis = function(self) calls.section_strip_emphasis = calls.section_strip_emphasis + 1 end,
  strip_section_code = function(self) calls.section_strip_code = calls.section_strip_code + 1 end,
  copy_section_markdown_links = function(self) calls.section_copy_md_links = calls.section_copy_md_links + 1 end,
  copy_section_wiki_links = function(self) calls.section_copy_wiki_links = calls.section_copy_wiki_links + 1 end,
  copy_section_tags = function(self) calls.section_copy_tags = calls.section_copy_tags + 1 end,
  copy_section_code_fences = function(self) calls.section_copy_fences = calls.section_copy_fences + 1 end,
  copy_section_tables = function(self) calls.section_copy_tables = calls.section_copy_tables + 1 end,
  insert_section_wiki_links = function(self) calls.section_wiki_links = calls.section_wiki_links + 1 end,
  insert_section_tags = function(self) calls.section_tags = calls.section_tags + 1 end,
  insert_section_code_fences = function(self) calls.section_code_fences = calls.section_code_fences + 1 end,
  insert_section_table_rows = function(self) calls.section_table_rows = calls.section_table_rows + 1 end,
  insert_section_words = function(self) calls.section_words = calls.section_words + 1 end,
  insert_section_lines = function(self) calls.section_lines = calls.section_lines + 1 end,
  insert_section_paragraphs = function(self) calls.section_paragraphs = calls.section_paragraphs + 1 end,
  insert_section_longest_paragraph = function(self) calls.section_longest_para = calls.section_longest_para + 1 end,
  insert_section_shortest_paragraph = function(self) calls.section_shortest_para = calls.section_shortest_para + 1 end,
  insert_section_average_paragraph = function(self) calls.section_avg_para = calls.section_avg_para + 1 end,
  insert_section_longest_paragraph_text = function(self) calls.section_longest_para_text = calls.section_longest_para_text + 1 end,
  insert_section_paragraphs_per_heading = function(self) calls.section_paras_per_heading = calls.section_paras_per_heading + 1 end,
  insert_section_headings = function(self) calls.section_headings = calls.section_headings + 1 end,
  insert_section_unique_words = function(self) calls.section_unique = calls.section_unique + 1 end,
  insert_section_longest_line = function(self) calls.section_longest = calls.section_longest + 1 end,
  insert_section_shortest_line = function(self) calls.section_shortest_line = calls.section_shortest_line + 1 end,
  insert_section_longest_sentence = function(self) calls.section_longest_sentence = calls.section_longest_sentence + 1 end,
  insert_section_shortest_sentence = function(self) calls.section_shortest_sentence = calls.section_shortest_sentence + 1 end,
  insert_section_longest_sentence_text = function(self) calls.section_longest_sentence_text = calls.section_longest_sentence_text + 1 end,
  insert_section_sentences_per_paragraph = function(self) calls.section_sentences_per_para = calls.section_sentences_per_para + 1 end,
  insert_section_long_sentences = function(self) calls.section_long_sentences = calls.section_long_sentences + 1 end,
  insert_section_average_line = function(self) calls.section_avg_line = calls.section_avg_line + 1 end,
  insert_section_blank_lines = function(self) calls.section_blank_lines = calls.section_blank_lines + 1 end,
  insert_section_nonblank_lines = function(self) calls.section_nonblank_lines = calls.section_nonblank_lines + 1 end,
  insert_section_longest_line_text = function(self) calls.section_longest_line_text = calls.section_longest_line_text + 1 end,
  insert_section_average_word_length = function(self) calls.section_avg_word = calls.section_avg_word + 1 end,
  insert_section_sentences = function(self) calls.section_sentences = calls.section_sentences + 1 end,
  insert_section_reading_time = function(self) calls.section_reading = calls.section_reading + 1 end,
  insert_section_longest_word = function(self) calls.section_longest_word = calls.section_longest_word + 1 end,
  insert_section_shortest_word = function(self) calls.section_shortest_word = calls.section_shortest_word + 1 end,
  insert_section_average_sentence_length = function(self) calls.section_avg_sentence = calls.section_avg_sentence + 1 end,
  insert_section_type_token_ratio = function(self) calls.section_ttr = calls.section_ttr + 1 end,
  insert_section_common_word = function(self) calls.section_common_word = calls.section_common_word + 1 end,
  insert_section_second_common_word = function(self) calls.section_second_word = calls.section_second_word + 1 end,
  insert_section_least_common_word = function(self) calls.section_least_word = calls.section_least_word + 1 end,
  insert_section_hapax_count = function(self) calls.section_hapax = calls.section_hapax + 1 end,
  insert_section_longest_word_length = function(self) calls.section_longest_word_length = calls.section_longest_word_length + 1 end,
  insert_section_shortest_word_length = function(self) calls.section_shortest_word_length = calls.section_shortest_word_length + 1 end,
  copy_section_json = function(self) calls.section_copy_json = calls.section_copy_json + 1 end,
  copy_section_code = function(self) calls.section_copy_code = calls.section_copy_code + 1 end,
  copy_section_numbered = function(self) calls.section_copy_numbered = calls.section_copy_numbered + 1 end,
  copy_section_html_pre = function(self) calls.section_copy_html = calls.section_copy_html + 1 end,
  copy_section_fence = function(self) calls.section_copy_fence = calls.section_copy_fence + 1 end,
  copy_section_vocabulary_frequency = function(self) calls.section_vocab_frequency = calls.section_vocab_frequency + 1 end,
  copy_section_vocabulary_top = function(self) calls.section_vocab_top = calls.section_vocab_top + 1 end,
  copy_section_vocabulary_alphabetical = function(self) calls.section_vocab_alpha = calls.section_vocab_alpha + 1 end,
  copy_section_vocabulary_hapax = function(self) calls.section_vocab_hapax = calls.section_vocab_hapax + 1 end,
  copy_section_vocabulary_json = function(self) calls.section_vocab_json = calls.section_vocab_json + 1 end,
  duplicate_section = function(self) calls.section_duplicate = calls.section_duplicate + 1 end,
  delete_section = function(self) calls.section_delete = calls.section_delete + 1 end,
  section_upper = function(self) calls.section_upper = calls.section_upper + 1 end,
  section_lower = function(self) calls.section_lower = calls.section_lower + 1 end,
  section_title = function(self) calls.section_title = calls.section_title + 1 end,
  section_sentence = function(self) calls.section_sentence = calls.section_sentence + 1 end,
  section_toggle = function(self) calls.section_toggle = calls.section_toggle + 1 end,
  section_bold = function(self) calls.section_bold = calls.section_bold + 1 end,
  section_italic = function(self) calls.section_italic = calls.section_italic + 1 end,
  section_code = function(self) calls.section_code = calls.section_code + 1 end,
  section_strike = function(self) calls.section_strike = calls.section_strike + 1 end,
  section_highlight = function(self) calls.section_highlight = calls.section_highlight + 1 end,
  section_note = function(self) calls.section_note = calls.section_note + 1 end,
  section_tip = function(self) calls.section_tip = calls.section_tip + 1 end,
  section_important = function(self) calls.section_important = calls.section_important + 1 end,
  section_warning = function(self) calls.section_warning = calls.section_warning + 1 end,
  section_caution = function(self) calls.section_caution = calls.section_caution + 1 end,
  section_to_quote = function(self) calls.section_quote = calls.section_quote + 1 end,
  section_to_bullets = function(self) calls.section_bullets = calls.section_bullets + 1 end,
  section_to_ordered = function(self) calls.section_ordered = calls.section_ordered + 1 end,
  section_to_tasks = function(self) calls.section_tasks = calls.section_tasks + 1 end,
  section_to_plain = function(self) calls.section_plain = calls.section_plain + 1 end,
  paragraph_to_h1 = function(self) calls.para_h1 = calls.para_h1 + 1 end,
  paragraph_to_note = function(self) calls.para_note = calls.para_note + 1 end,
  paragraph_to_tip = function(self) calls.para_tip = calls.para_tip + 1 end,
  paragraph_to_important = function(self) calls.para_important = calls.para_important + 1 end,
  paragraph_to_warning = function(self) calls.para_warning = calls.para_warning + 1 end,
  paragraph_to_caution = function(self) calls.para_caution = calls.para_caution + 1 end,
  paragraph_to_h2 = function(self) calls.para_h2 = calls.para_h2 + 1 end,
  paragraph_to_h3 = function(self) calls.para_h3 = calls.para_h3 + 1 end,
  paragraph_to_h4 = function(self) calls.para_h4 = calls.para_h4 + 1 end,
  paragraph_to_h5 = function(self) calls.para_h5 = calls.para_h5 + 1 end,
  paragraph_to_bullets = function(self) calls.para_bullets = calls.para_bullets + 1 end,
  paragraph_to_ordered = function(self) calls.para_ordered = calls.para_ordered + 1 end,
  paragraph_to_tasks = function(self) calls.para_tasks = calls.para_tasks + 1 end,
  paragraph_to_plain = function(self) calls.para_plain = calls.para_plain + 1 end,
  paragraph_upper = function(self) calls.para_upper = calls.para_upper + 1 end,
  paragraph_lower = function(self) calls.para_lower = calls.para_lower + 1 end,
  paragraph_title = function(self) calls.para_title = calls.para_title + 1 end,
  paragraph_sentence = function(self) calls.para_sentence = calls.para_sentence + 1 end,
  paragraph_toggle = function(self) calls.para_toggle = calls.para_toggle + 1 end,
  join_paragraph_lines = function(self) calls.para_join = calls.para_join + 1 end,
  normalize_paragraph_spaces = function(self) calls.para_normalize = calls.para_normalize + 1 end,
  split_paragraph_sentences = function(self) calls.para_split_sent = calls.para_split_sent + 1 end,
  wrap_paragraph_72 = function(self) calls.para_wrap72 = calls.para_wrap72 + 1 end,
  wrap_paragraph_80 = function(self) calls.para_wrap80 = calls.para_wrap80 + 1 end,
  paragraph_bold = function(self) calls.para_bold = calls.para_bold + 1 end,
  paragraph_italic = function(self) calls.para_italic = calls.para_italic + 1 end,
  paragraph_code = function(self) calls.para_code = calls.para_code + 1 end,
  paragraph_strike = function(self) calls.para_strike = calls.para_strike + 1 end,
  paragraph_highlight = function(self) calls.para_highlight = calls.para_highlight + 1 end,
  sort_paragraphs_length = function(self) calls.para_sort_len = calls.para_sort_len + 1 end,
  sort_paragraphs_length_desc = function(self) calls.para_sort_len_desc = calls.para_sort_len_desc + 1 end,
  sort_paragraphs_words = function(self) calls.para_sort_words = calls.para_sort_words + 1 end,
  sort_paragraphs_words_desc = function(self) calls.para_sort_words_desc = calls.para_sort_words_desc + 1 end,
  sort_paragraphs_nocase = function(self) calls.para_sort_nocase = calls.para_sort_nocase + 1 end,
  copy_paragraph_plain = function(self) calls.copy_paragraph = calls.copy_paragraph + 1 end,
  cut_current_paragraph = function(self) calls.cut_paragraph = calls.cut_paragraph + 1 end,
  copy_paragraph_quote = function(self) calls.copy_para_quote = calls.copy_para_quote + 1 end,
  copy_paragraph_comment = function(self) calls.copy_para_comment = calls.copy_para_comment + 1 end,
  copy_paragraph_bullets = function(self) calls.copy_para_bullets = calls.copy_para_bullets + 1 end,
  copy_paragraph_json = function(self) calls.copy_para_json = calls.copy_para_json + 1 end,
  copy_paragraph_code = function(self) calls.copy_para_code = calls.copy_para_code + 1 end,
  copy_paragraph_numbered = function(self) calls.copy_para_numbered = calls.copy_para_numbered + 1 end,
  copy_paragraph_html_pre = function(self) calls.copy_para_html = calls.copy_para_html + 1 end,
  copy_paragraph_fence = function(self) calls.copy_para_fence = calls.copy_para_fence + 1 end,
  move_current_word = function(self, delta)
    if delta < 0 then calls.word_move_left = calls.word_move_left + 1
    else calls.word_move_right = calls.word_move_right + 1 end
  end,
  transform_cell_case = function(self, mode)
    if mode == "upper" then calls.cell_upper = calls.cell_upper + 1
    elseif mode == "lower" then calls.cell_lower = calls.cell_lower + 1
    elseif mode == "title" then calls.cell_title = calls.cell_title + 1
    elseif mode == "sentence" then calls.cell_sentence = calls.cell_sentence + 1
    elseif mode == "toggle" then calls.cell_toggle = calls.cell_toggle + 1 end
  end,
  transform_current_word = function(self, mode)
    if mode == "upper" then calls.upper = calls.upper + 1
    elseif mode == "lower" then calls.lower = calls.lower + 1
    elseif mode == "title" then calls.title_case = calls.title_case + 1 end
  end,
  trim_trailing_whitespace = function(self) calls.trim = calls.trim + 1 end,
  tabs_to_spaces = function(self) calls.tabs = calls.tabs + 1 end,
  sort_cell_lines_by = function(self, mode)
    if mode == "nocase" then calls.sort_nocase = calls.sort_nocase + 1
    elseif mode == "length-asc" then calls.sort_len_asc = calls.sort_len_asc + 1
    elseif mode == "length-desc" then calls.sort_len_desc = calls.sort_len_desc + 1
    elseif mode == "numeric-asc" then calls.sort_num_asc = calls.sort_num_asc + 1
    elseif mode == "numeric-desc" then calls.sort_num_desc = calls.sort_num_desc + 1 end
  end,
  sort_cell_lines = function(self, descending)
    if descending then calls.sort_desc = calls.sort_desc + 1
    else calls.sort_asc = calls.sort_asc + 1 end
  end,
  reverse_cell_lines = function(self) calls.reverse_lines = calls.reverse_lines + 1 end,
  dedupe_cell_lines = function(self) calls.dedupe = calls.dedupe + 1 end,
  remove_blank_lines = function(self) calls.blank = calls.blank + 1 end,
  indent_cell = function(self, delta) calls.indent_cell = calls.indent_cell + delta end,
  dedent_cell = function(self) calls.dedent = calls.dedent + 1 end,
  trim_leading_blank_lines = function(self) calls.trim_lead = calls.trim_lead + 1 end,
  trim_trailing_blank_lines = function(self) calls.trim_trail = calls.trim_trail + 1 end,
  normalize_line_endings = function(self) calls.normalize_eol = calls.normalize_eol + 1 end,
  normalize_typography = function(self, mode)
    if mode == "quotes" then calls.typo_quotes = calls.typo_quotes + 1
    elseif mode == "dashes" then calls.typo_dashes = calls.typo_dashes + 1
    elseif mode == "ellipsis" then calls.typo_ellipsis = calls.typo_ellipsis + 1
    elseif mode == "nbsp" then calls.typo_nbsp = calls.typo_nbsp + 1
    elseif mode == "zero-width" then calls.typo_zero = calls.typo_zero + 1 end
  end,
  strip_utf8_bom = function(self) calls.strip_bom = calls.strip_bom + 1 end,
  ensure_final_newline = function(self) calls.ensure_eof = calls.ensure_eof + 1 end,
  remove_final_newline = function(self) calls.remove_eof = calls.remove_eof + 1 end,
  collapse_blank_lines = function(self) calls.collapse_blanks = calls.collapse_blanks + 1 end,
  insert_table_row = function(self) calls.table_insert_row = calls.table_insert_row + 1 end,
  insert_table_column = function(self) calls.table_insert_col = calls.table_insert_col + 1 end,
  delete_table_row = function(self) calls.table_delete_row = calls.table_delete_row + 1 end,
  delete_table_column = function(self) calls.table_delete_col = calls.table_delete_col + 1 end,
  align_table_column = function(self) calls.table_align = calls.table_align + 1 end,
  move_table_row = function(self, delta) calls.table_move = calls.table_move + delta end,
  duplicate_table_row = function(self) calls.table_dup = calls.table_dup + 1 end,
  sort_table_rows = function(self, descending)
    if descending then calls.table_sort_desc = calls.table_sort_desc + 1
    else calls.table_sort_asc = calls.table_sort_asc + 1 end
  end,
  sort_table_rows_numeric = function(self, descending)
    if descending then calls.table_num_desc = calls.table_num_desc + 1
    else calls.table_num_asc = calls.table_num_asc + 1 end
  end,
  reverse_table_rows = function(self) calls.table_reverse_rows = calls.table_reverse_rows + 1 end,
  dedupe_table_rows = function(self, by_column)
    if by_column then calls.table_dedupe_col = calls.table_dedupe_col + 1
    else calls.table_dedupe_rows = calls.table_dedupe_rows + 1 end
  end,
  move_table_column = function(self, delta) calls.table_move_col = calls.table_move_col + delta end,
  duplicate_table_column = function(self) calls.table_dup_col = calls.table_dup_col + 1 end,
  delete_table = function(self) calls.table_delete = calls.table_delete + 1 end,
  clear_table_body = function(self) calls.table_clear = calls.table_clear + 1 end,
  copy_table_csv = function(self) calls.table_csv = calls.table_csv + 1 end,
  copy_table_tsv = function(self) calls.table_tsv = calls.table_tsv + 1 end,
  sort_table_columns = function(self, descending)
    if descending then calls.table_sort_cols_desc = calls.table_sort_cols_desc + 1
    else calls.table_sort_cols_asc = calls.table_sort_cols_asc + 1 end
  end,
  normalize_table = function(self) calls.table_normalize = calls.table_normalize + 1 end,
  copy_table_json = function(self, objects)
    if objects then calls.table_json_objs = calls.table_json_objs + 1
    else calls.table_json_rows = calls.table_json_rows + 1 end
  end,
  copy_table_html = function(self) calls.table_html = calls.table_html + 1 end,
  copy_table_lua = function(self) calls.table_lua = calls.table_lua + 1 end,
  copy_table_list = function(self) calls.table_list = calls.table_list + 1 end,
  trim_table_cells = function(self) calls.table_trim = calls.table_trim + 1 end,
  fill_table_headers = function(self) calls.table_fill = calls.table_fill + 1 end,
  title_table_headers = function(self) calls.table_title = calls.table_title + 1 end,
  remove_empty_table_rows = function(self) calls.table_remove_rows = calls.table_remove_rows + 1 end,
  remove_empty_table_columns = function(self)
    calls.table_remove_cols = calls.table_remove_cols + 1
  end,
  insert_table_row_count = function(self) calls.table_row_count = calls.table_row_count + 1 end,
  insert_table_column_count = function(self) calls.table_col_count = calls.table_col_count + 1 end,
  insert_table_sum = function(self) calls.table_sum = calls.table_sum + 1 end,
  insert_table_average = function(self) calls.table_average = calls.table_average + 1 end,
  insert_table_minmax = function(self) calls.table_minmax = calls.table_minmax + 1 end,
  insert_table_nonempty_count = function(self) calls.table_nonempty = calls.table_nonempty + 1 end,
  insert_table_unique_count = function(self) calls.table_unique = calls.table_unique + 1 end,
  insert_table_numeric_count = function(self) calls.table_numeric = calls.table_numeric + 1 end,
  insert_table_median = function(self) calls.table_median = calls.table_median + 1 end,
  insert_table_mode = function(self) calls.table_mode = calls.table_mode + 1 end,
  insert_cursor_line = function(self) calls.cursor_line = calls.cursor_line + 1 end,
  insert_cursor_column = function(self) calls.cursor_col = calls.cursor_col + 1 end,
  insert_current_line_text = function(self) calls.line_text = calls.line_text + 1 end,
  insert_cell_word_count = function(self) calls.cell_words = calls.cell_words + 1 end,
  insert_cell_line_count = function(self) calls.cell_lines = calls.cell_lines + 1 end,
  insert_first_line_word = function(self) calls.first_line_word = calls.first_line_word + 1 end,
  insert_last_line_word = function(self) calls.last_line_word = calls.last_line_word + 1 end,
  insert_line_word_count = function(self) calls.line_words = calls.line_words + 1 end,
  insert_line_char_count = function(self) calls.line_chars = calls.line_chars + 1 end,
  insert_line_nonspace_count = function(self) calls.line_nonspace = calls.line_nonspace + 1 end,
  cursor_line_start = function(self) calls.cursor_start = calls.cursor_start + 1 end,
  cursor_line_end = function(self) calls.cursor_end = calls.cursor_end + 1 end,
  cursor_first_nonblank = function(self) calls.cursor_nonblank = calls.cursor_nonblank + 1 end,
  cursor_next_word = function(self) calls.cursor_next = calls.cursor_next + 1 end,
  cursor_previous_word = function(self) calls.cursor_prev = calls.cursor_prev + 1 end,
  cursor_cell_start = function(self) calls.cursor_cell_start = calls.cursor_cell_start + 1 end,
  cursor_cell_end = function(self) calls.cursor_cell_end = calls.cursor_cell_end + 1 end,
  cursor_next_line = function(self) calls.cursor_next_line = calls.cursor_next_line + 1 end,
  cursor_previous_line = function(self) calls.cursor_prev_line = calls.cursor_prev_line + 1 end,
  cursor_next_paragraph = function(self) calls.cursor_next_para = calls.cursor_next_para + 1 end,
  cursor_previous_paragraph = function(self) calls.cursor_prev_para = calls.cursor_prev_para + 1 end,
  next_h1 = function(self) calls.h1_next = calls.h1_next + 1 end,
  previous_h1 = function(self) calls.h1_prev = calls.h1_prev + 1 end,
  next_h2 = function(self) calls.h2_next = calls.h2_next + 1 end,
  previous_h2 = function(self) calls.h2_prev = calls.h2_prev + 1 end,
  next_h3 = function(self) calls.h3_next = calls.h3_next + 1 end,
  previous_h3 = function(self) calls.h3_prev = calls.h3_prev + 1 end,
  next_h4 = function(self) calls.h4_next = calls.h4_next + 1 end,
  previous_h4 = function(self) calls.h4_prev = calls.h4_prev + 1 end,
  next_h5 = function(self) calls.h5_next = calls.h5_next + 1 end,
  previous_h5 = function(self) calls.h5_prev = calls.h5_prev + 1 end,
  cursor_word_start = function(self) calls.cursor_word_start = calls.cursor_word_start + 1 end,
  cursor_word_end = function(self) calls.cursor_word_end = calls.cursor_word_end + 1 end,
  cursor_next_sentence = function(self) calls.cursor_next_sentence = calls.cursor_next_sentence + 1 end,
  cursor_previous_sentence = function(self) calls.cursor_prev_sentence = calls.cursor_prev_sentence + 1 end,
  next_inline_link = function(self) calls.inline_next = calls.inline_next + 1 end,
  previous_inline_link = function(self) calls.inline_prev = calls.inline_prev + 1 end,
  next_wiki_link = function(self) calls.wiki_next = calls.wiki_next + 1 end,
  previous_wiki_link = function(self) calls.wiki_prev = calls.wiki_prev + 1 end,
  next_any_link = function(self) calls.link_any_next = calls.link_any_next + 1 end,
  previous_any_link = function(self) calls.link_any_prev = calls.link_any_prev + 1 end,
  insert_heading_toc = function(self) calls.insert_toc = calls.insert_toc + 1 end,
  insert_heading_outline = function(self) calls.insert_outline = calls.insert_outline + 1 end,
  insert_heading_count = function(self) calls.heading_count = calls.heading_count + 1 end,
  insert_h1_count = function(self) calls.h1_count = calls.h1_count + 1 end,
  insert_h2_count = function(self) calls.h2_count = calls.h2_count + 1 end,
  insert_h3_count = function(self) calls.h3_count = calls.h3_count + 1 end,
  insert_h4_count = function(self) calls.h4_count = calls.h4_count + 1 end,
  insert_h5_count = function(self) calls.h5_count = calls.h5_count + 1 end,
  insert_h6_count = function(self) calls.h6_count = calls.h6_count + 1 end,
  insert_heading_trail = function(self) calls.heading_trail = calls.heading_trail + 1 end,
  insert_current_heading_text = function(self) calls.current_heading = calls.current_heading + 1 end,
  insert_current_heading_level = function(self) calls.current_heading_level = calls.current_heading_level + 1 end,
  insert_parent_heading = function(self) calls.parent_heading = calls.parent_heading + 1 end,
  insert_heading_anchor = function(self) calls.heading_anchor = calls.heading_anchor + 1 end,
  insert_heading_markdown_link = function(self) calls.heading_md_link = calls.heading_md_link + 1 end,
  insert_heading_wiki_link = function(self) calls.heading_wiki_link = calls.heading_wiki_link + 1 end,
  insert_heading_reference = function(self) calls.heading_reference = calls.heading_reference + 1 end,
  copy_heading_anchor = function(self) calls.copy_heading_anchor = calls.copy_heading_anchor + 1 end,
  copy_heading_markdown_link = function(self) calls.copy_heading_link = calls.copy_heading_link + 1 end,
  copy_heading_wiki_link = function(self) calls.copy_heading_wiki = calls.copy_heading_wiki + 1 end,
  copy_heading_reference = function(self) calls.copy_heading_ref = calls.copy_heading_ref + 1 end,
  copy_heading_trail = function(self) calls.copy_heading_trail = calls.copy_heading_trail + 1 end,
  copy_heading_text = function(self) calls.copy_heading_text = calls.copy_heading_text + 1 end,
  copy_parent_heading = function(self) calls.copy_parent_heading = calls.copy_parent_heading + 1 end,
  insert_major_heading_count = function(self) calls.major_count = calls.major_count + 1 end,
  insert_deepest_heading_level = function(self) calls.deepest_heading = calls.deepest_heading + 1 end,
  insert_shallowest_heading_level = function(self) calls.shallowest_heading = calls.shallowest_heading + 1 end,
  insert_most_common_heading_level = function(self) calls.common_heading = calls.common_heading + 1 end,
  insert_first_heading = function(self) calls.first_heading = calls.first_heading + 1 end,
  insert_last_heading = function(self) calls.last_heading = calls.last_heading + 1 end,
  insert_wiki_link_list = function(self) calls.wiki_list = calls.wiki_list + 1 end,
  insert_wiki_link_inline = function(self) calls.wiki_inline = calls.wiki_inline + 1 end,
  insert_wiki_link_count = function(self) calls.wiki_count = calls.wiki_count + 1 end,
  insert_first_wiki_link = function(self) calls.first_wiki = calls.first_wiki + 1 end,
  insert_last_wiki_link = function(self) calls.last_wiki = calls.last_wiki + 1 end,
  insert_tag_list = function(self) calls.tag_list = calls.tag_list + 1 end,
  insert_tag_inline = function(self) calls.tag_inline = calls.tag_inline + 1 end,
  insert_tag_frequency = function(self) calls.tag_frequency = calls.tag_frequency + 1 end,
  insert_first_tag = function(self) calls.first_tag = calls.first_tag + 1 end,
  insert_last_tag = function(self) calls.last_tag = calls.last_tag + 1 end,
  insert_task_total = function(self) calls.task_total = calls.task_total + 1 end,
  insert_task_done = function(self) calls.task_done = calls.task_done + 1 end,
  insert_task_open = function(self) calls.task_open = calls.task_open + 1 end,
  insert_task_percent = function(self) calls.task_percent = calls.task_percent + 1 end,
  insert_task_summary = function(self) calls.task_summary = calls.task_summary + 1 end,
  next_open_task = function(self) calls.open_next = calls.open_next + 1 end,
  previous_open_task = function(self) calls.open_prev = calls.open_prev + 1 end,
  next_done_task = function(self) calls.done_next = calls.done_next + 1 end,
  previous_done_task = function(self) calls.done_prev = calls.done_prev + 1 end,
  next_task_item = function(self) calls.any_next = calls.any_next + 1 end,
  previous_task_item = function(self) calls.any_prev = calls.any_prev + 1 end,
  convert_line_to_open_task = function(self) calls.line_open = calls.line_open + 1 end,
  convert_line_to_done_task = function(self) calls.line_done = calls.line_done + 1 end,
  remove_line_task = function(self) calls.line_clear = calls.line_clear + 1 end,
  insert_open_task_below = function(self) calls.insert_open = calls.insert_open + 1 end,
  insert_done_task_below = function(self) calls.insert_done = calls.insert_done + 1 end,
  duplicate_line_above = function(self) calls.dup_above = calls.dup_above + 1 end,
  delete_current_line = function(self) calls.delete_line = calls.delete_line + 1 end,
  join_line_with_previous = function(self) calls.join_previous_line = calls.join_previous_line + 1 end,
  insert_blank_line_above = function(self) calls.blank_above = calls.blank_above + 1 end,
  insert_blank_line_below = function(self) calls.blank_below = calls.blank_below + 1 end,
  copy_line_plain = function(self) calls.copy_line = calls.copy_line + 1 end,
  cut_current_line = function(self) calls.cut_line = calls.cut_line + 1 end,
  copy_line_numbered = function(self) calls.copy_line_numbered = calls.copy_line_numbered + 1 end,
  copy_line_quote = function(self) calls.copy_line_quote = calls.copy_line_quote + 1 end,
  copy_line_comment = function(self) calls.copy_line_comment = calls.copy_line_comment + 1 end,
  trim_current_line = function(self) calls.trim_line = calls.trim_line + 1 end,
  transform_current_line_case = function(self, mode)
    if mode == "upper" then calls.line_upper = calls.line_upper + 1
    elseif mode == "lower" then calls.line_lower = calls.line_lower + 1
    elseif mode == "title" then calls.line_title = calls.line_title + 1
    elseif mode == "sentence" then calls.line_sentence = calls.line_sentence + 1 end
  end,
  toggle_current_line_case = function(self) calls.line_toggle = calls.line_toggle + 1 end,
  reverse_current_line = function(self) calls.line_reverse = calls.line_reverse + 1 end,
  sort_current_line_words = function(self, mode)
    if mode == "length" then calls.line_sort_length = calls.line_sort_length + 1
    else calls.line_sort = calls.line_sort + 1 end
  end,
  dedupe_current_line_words = function(self) calls.line_dedupe = calls.line_dedupe + 1 end,
  line_to_h1 = function(self) calls.line_h1 = calls.line_h1 + 1 end,
  line_to_h2 = function(self) calls.line_h2 = calls.line_h2 + 1 end,
  line_to_h3 = function(self) calls.line_h3 = calls.line_h3 + 1 end,
  line_to_quote = function(self) calls.line_quote = calls.line_quote + 1 end,
  line_to_bullet = function(self) calls.line_bullet = calls.line_bullet + 1 end,
  line_to_ordered = function(self) calls.line_ordered = calls.line_ordered + 1 end,
  line_to_h4 = function(self) calls.line_h4 = calls.line_h4 + 1 end,
  line_to_h5 = function(self) calls.line_h5 = calls.line_h5 + 1 end,
  line_to_h6 = function(self) calls.line_h6 = calls.line_h6 + 1 end,
  line_to_rule = function(self) calls.line_rule = calls.line_rule + 1 end,
  line_to_plain = function(self) calls.line_plain = calls.line_plain + 1 end,
  line_to_code = function(self) calls.line_code = calls.line_code + 1 end,
  line_to_bold = function(self) calls.line_bold = calls.line_bold + 1 end,
  line_to_italic = function(self) calls.line_italic = calls.line_italic + 1 end,
  line_to_strike = function(self) calls.line_strike = calls.line_strike + 1 end,
  insert_callout = function(self, kind) calls.callouts = calls.callouts + 1 end,
  check_all_tasks = function(self) calls.check_all = calls.check_all + 1 end,
  uncheck_all_tasks = function(self) calls.uncheck_all = calls.uncheck_all + 1 end,
  toggle_all_tasks = function(self) calls.toggle_all = calls.toggle_all + 1 end,
  tasks_to_bullets = function(self) calls.to_bullets = calls.to_bullets + 1 end,
  bullets_to_tasks = function(self) calls.to_tasks = calls.to_tasks + 1 end,
  insert_date = function(self) calls.insert_date = calls.insert_date + 1 end,
  insert_time = function(self) calls.insert_time = calls.insert_time + 1 end,
  insert_timestamp = function(self) calls.insert_timestamp = calls.insert_timestamp + 1 end,
  insert_title_heading = function(self) calls.insert_title_heading = calls.insert_title_heading + 1 end,
  insert_title_link = function(self) calls.insert_title_link = calls.insert_title_link + 1 end,
  insert_date_utc = function(self) calls.insert_date_utc = calls.insert_date_utc + 1 end,
  insert_time_utc = function(self) calls.insert_time_utc = calls.insert_time_utc + 1 end,
  insert_timestamp_utc = function(self) calls.insert_timestamp_utc = calls.insert_timestamp_utc + 1 end,
  insert_filename = function(self) calls.insert_filename = calls.insert_filename + 1 end,
  insert_cell_number = function(self) calls.insert_cell_number = calls.insert_cell_number + 1 end,
  insert_notebook_path = function(self) calls.insert_nb_path = calls.insert_nb_path + 1 end,
  insert_save_directory = function(self) calls.insert_save_dir = calls.insert_save_dir + 1 end,
  insert_exports_directory = function(self) calls.insert_exports_dir = calls.insert_exports_dir + 1 end,
  insert_title_text = function(self) calls.insert_title_text = calls.insert_title_text + 1 end,
  insert_cell_kind = function(self) calls.insert_cell_kind = calls.insert_cell_kind + 1 end,
  insert_cell_count = function(self) calls.insert_cell_count = calls.insert_cell_count + 1 end,
  insert_code_cell_count = function(self) calls.insert_code_count = calls.insert_code_count + 1 end,
  insert_markdown_cell_count = function(self)
    calls.insert_markdown_count = calls.insert_markdown_count + 1
  end,
  insert_source_line_count = function(self) calls.insert_line_count = calls.insert_line_count + 1 end,
  insert_source_char_count = function(self) calls.insert_char_count = calls.insert_char_count + 1 end,
  insert_output_cell_count = function(self) calls.insert_output_count = calls.insert_output_count + 1 end,
  insert_error_cell_count = function(self) calls.insert_error_count = calls.insert_error_count + 1 end,
  insert_scene_cell_count = function(self) calls.insert_scene_count = calls.insert_scene_count + 1 end,
  insert_widget_count = function(self) calls.insert_widget_count = calls.insert_widget_count + 1 end,
  insert_tag_count = function(self) calls.insert_tag_count = calls.insert_tag_count + 1 end,
  indent_list_item = function(self, delta) calls.list_indent = calls.list_indent + delta end,
  set_list_style = function(self, style)
    if style == "ordered" then calls.list_ordered = calls.list_ordered + 1
    elseif style == "bullet" then calls.list_bullet = calls.list_bullet + 1 end
  end,
  renumber_ordered_list = function(self) calls.list_renumber = calls.list_renumber + 1 end,
  align_table_all = function(self, mode)
    if mode == "left" then calls.align_all_left = calls.align_all_left + 1
    elseif mode == "center" then calls.align_all_center = calls.align_all_center + 1
    elseif mode == "right" then calls.align_all_right = calls.align_all_right + 1
    elseif mode == "default" then calls.align_all_default = calls.align_all_default + 1
    elseif mode == "cycle" then calls.align_all_cycle = calls.align_all_cycle + 1 end
  end,
  split_cell = function(self) calls.split = calls.split + 1 end,
  join_cell_with_next = function(self) calls.join = calls.join + 1 end,
  join_cell_with_previous = function(self)
    calls.join_previous = calls.join_previous + 1
  end,
  join_adjacent_cells = function(self)
    calls.join_adjacent = calls.join_adjacent + 1
  end,
  split_markdown_blank_lines = function(self)
    calls.split_blank = calls.split_blank + 1
  end,
  split_markdown_headings = function(self)
    calls.split_headings = calls.split_headings + 1
  end,
  split_markdown_rules = function(self)
    calls.split_rules = calls.split_rules + 1
  end,
  split_markdown_blockquotes = function(self)
    calls.split_quotes = calls.split_quotes + 1
  end,
  split_markdown_lists = function(self)
    calls.split_lists = calls.split_lists + 1
  end,
  split_markdown_tables = function(self)
    calls.split_tables = calls.split_tables + 1
  end,
  split_markdown_fences = function(self)
    calls.split_fences = calls.split_fences + 1
  end,
  split_markdown_callouts = function(self)
    calls.split_callouts = calls.split_callouts + 1
  end,
  goto_code_cell = function(self, delta) calls.code_nav = calls.code_nav + delta end,
  goto_cell_edge = function(self, edge) calls.cell_edge = calls.cell_edge + 1 end,
  goto_kind_edge = function(self, kind, edge) calls.kind_edge = calls.kind_edge + 1 end,
  goto_error_cell = function(self, delta) calls.error_cell = calls.error_cell + delta end,
  goto_content_cell = function(self, kind, delta)
    if kind == "output" then calls.content_output = calls.content_output + delta
    elseif kind == "scene" then calls.content_scene = calls.content_scene + delta
    elseif kind == "widgets" then calls.content_widgets = calls.content_widgets + delta
    elseif kind == "markdown" then calls.content_markdown = calls.content_markdown + delta
    elseif kind == "long-output" then calls.content_long = calls.content_long + delta
    elseif kind == "running" then calls.content_running = calls.content_running + delta end
  end,
  move_tab = function(self, delta) calls.move_tab = calls.move_tab + delta end,
  activate_tab_number = function(self, number)
    calls.activate_tab = calls.activate_tab + 1; calls.tab_number = number
  end,
  close_tabs_side = function(self, side)
    calls.close_side = calls.close_side + 1; calls.close_side_name = side
  end,
  copy_notebook_markdown = function(self) calls.copy_md = calls.copy_md + 1 end,
  copy_notebook_path = function(self) calls.copy_nb_path = calls.copy_nb_path + 1 end,
  copy_save_directory = function(self) calls.copy_save_dir = calls.copy_save_dir + 1 end,
  copy_exports_directory = function(self)
    calls.copy_exports_dir = calls.copy_exports_dir + 1
  end,
  open_notebook_by_path = function(self, path)
    calls.open_path_custom = calls.open_path_custom + 1; calls.path = path
  end,
  save_notebook_as = function(self, path)
    calls.save_as = calls.save_as + 1; calls.save_path = path
  end,
  copy_notebook_html = function(self) calls.copy_html = calls.copy_html + 1 end,
  copy_notebook_code = function(self) calls.copy_code = calls.copy_code + 1 end,
  copy_cell_fence = function(self) calls.cell_fence = calls.cell_fence + 1 end,
  copy_cell_quote = function(self) calls.cell_quote = calls.cell_quote + 1 end,
  copy_cell_comment = function(self) calls.cell_comment = calls.cell_comment + 1 end,
  copy_cell_bullets = function(self) calls.cell_bullets = calls.cell_bullets + 1 end,
  copy_cell_with_output = function(self) calls.cell_output = calls.cell_output + 1 end,
  copy_cell_numbered = function(self) calls.cell_numbered = calls.cell_numbered + 1 end,
  copy_cell_json = function(self) calls.cell_json = calls.cell_json + 1 end,
  copy_cell_html_pre = function(self) calls.cell_html = calls.cell_html + 1 end,
  copy_cell_inline = function(self) calls.cell_inline = calls.cell_inline + 1 end,
  copy_cell_trimmed = function(self) calls.cell_trimmed = calls.cell_trimmed + 1 end,
  export_text = function(self) calls.export_text = calls.export_text + 1 end,
  export_code = function(self) calls.export_code = calls.export_code + 1 end,
  copy_all_outputs = function(self) calls.copy_all_outputs = calls.copy_all_outputs + 1 end,
  export_cell_output = function(self) calls.export_cell_output = calls.export_cell_output + 1 end,
  export_all_outputs = function(self) calls.export_all_outputs = calls.export_all_outputs + 1 end,
  copy_scene_json = function(self) calls.copy_scene = calls.copy_scene + 1 end,
  export_scene_json = function(self) calls.export_scene = calls.export_scene + 1 end,
  toggle_markdown_format = function(self, prefix, suffix, label)
    if label == "bold" then calls.bold = calls.bold + 1
    elseif label == "italic" then calls.italic = calls.italic + 1
    elseif label == "inline code" then calls.inline_code = calls.inline_code + 1
    elseif label == "highlight" then calls.highlight = calls.highlight + 1
    elseif label == "strikethrough" then calls.strike = calls.strike + 1 end
  end,
  restart_and_clear = function(self) calls.restart_clear = calls.restart_clear + 1 end,
  stop_run_all = function(self) calls.stop_run_all = calls.stop_run_all + 1 end,
  clear_cell_output = function(self) calls.clear_output = calls.clear_output + 1 end,
  reopen_closed_notebook = function(self) calls.reopen = calls.reopen + 1 end,
  open_title = function(self, title) calls.open_title = calls.open_title + 1; return true end,
  duplicate_cell = function(self) calls.duplicate = calls.duplicate + 1 end,
  close_other_notebooks = function(self) calls.close_others = calls.close_others + 1; return 0, 0 end,
  tree_sort = "name",
  tree_expanded = {},
  library_items = function(self, query)
    return {
      { path = "notebooks/a.luanb", name = "a.luanb", kind = "file",
        depth = 0 },
      { path = "notebooks/work", name = "work", kind = "directory",
        depth = 0 },
    }
  end,
  open_path = function(self, path) calls.open_path = calls.open_path + 1; return true end,
  cycle_tree_sort = function(self) calls.cycle_sort = calls.cycle_sort + 1 end,
  new_notebook = function(self, folder, name)
    calls.new_notebook = calls.new_notebook + 1
    calls.new_folder = folder; calls.new_name = name
  end,
  move_notebook = function(self, path, folder)
    calls.move_notebook = calls.move_notebook + 1
    calls.move_to = folder
  end,
  duplicate_notebook = function(self) calls.duplicate_notebook = calls.duplicate_notebook + 1 end,
  rename_title = function(self, title) calls.rename_title = calls.rename_title + 1; calls.title = title end,
  create_folder = function(self, name, parent) calls.create_folder = calls.create_folder + 1; calls.folder_parent = parent end,
  rename_folder = function(self, path, name) calls.rename_folder = calls.rename_folder + 1; return true end,
  delete_notebook = function(self, path) calls.delete_path = calls.delete_path + 1 end,
  set_folders_expanded = function(self, expanded) calls.expand_folders = calls.expand_folders + (expanded and 1 or -1) end,
  save_all = function(self) calls.save_all = calls.save_all + 1 end,
  restart_all_kernels = function(self) calls.restart_all = calls.restart_all + 1 end,
  set_outputs_expanded = function(self, expanded)
    calls.expand_outputs = calls.expand_outputs + (expanded and 1 or -1)
  end,
  toggle_line_comment = function(self) calls.comment_line = calls.comment_line + 1 end,
  shift_current_line = function(self, delta) calls.shift_line = calls.shift_line + delta end,
  duplicate_current_line = function(self) calls.duplicate_line = calls.duplicate_line + 1 end,
  indent_current_line = function(self, delta) calls.indent_line = calls.indent_line + delta end,
  set_tab = function(self, index) self.active = index end,
  restart_and_run_all = function(self) calls.restart = calls.restart + 1 end,
  set_headings_collapsed = function(self, collapsed)
    calls.collapse = calls.collapse + (collapsed and 1 or -1)
  end,
}
local ui = UI.new(app)

ui:keypressed("down", { alt = true })
assert(calls.move == 1, "Alt+Down does not move a cell down")
ui:keypressed("up", { alt = true })
assert(calls.move == 0, "Alt+Up does not move a cell up")

ui:keypressed("down", { ctrl = true, shift = true })
assert(calls.heading == 1, "Ctrl+Shift+Down does not go to the next heading")
ui:keypressed("up", { ctrl = true, shift = true })
assert(calls.heading == 0, "Ctrl+Shift+Up does not go to the previous heading")

ui:keypressed("c", { ctrl = true, shift = true })
assert(calls.copy == 1, "Ctrl+Shift+C does not copy the cell source")
ui:keypressed("c", { ctrl = true, alt = true })
assert(calls.copy_output == 1, "Ctrl+Alt+C does not copy the cell output")
ui:keypressed("return", { ctrl = true, alt = true })
assert(calls.run_below == 1, "Ctrl+Alt+Enter does not run the cell and below")
ui:keypressed("up", { ctrl = true, alt = true })
assert(calls.run_above == 1, "Ctrl+Alt+Up does not run the cell and above")
notebook:select(2)
notebook.cells[2].cursor = #notebook.cells[2].source + 1
ui:keypressed("v", { ctrl = true })
assert(notebook.cells[2].source:sub(-6) == "pasted",
  "Ctrl+V does not paste into the selected cell")
notebook:undo()
ui:keypressed("x", { ctrl = true, alt = true })
assert(calls.clear_output == 1, "Ctrl+Alt+X does not clear the cell output")
ui:keypressed("t", { ctrl = true, alt = true })
assert(calls.reopen == 1, "Ctrl+Alt+T does not reopen the last tab")
ui:keypressed("/", { ctrl = true })
assert(calls.comment_line == 1, "Ctrl+/ does not toggle the line comment")
ui:keypressed("down", { alt = true, shift = true })
assert(calls.shift_line == 1, "Alt+Shift+Down does not move the line")
ui:keypressed("up", { alt = true, shift = true })
assert(calls.shift_line == 0, "Alt+Shift+Up does not move the line")
ui:keypressed("home", { alt = true, shift = true })
ui:keypressed("end", { alt = true, shift = true })
assert(calls.move_edge == 2, "Alt+Shift+Home/End do not move the cell")
ui:keypressed("j", { alt = true, shift = true })
ui:keypressed("k", { alt = true, shift = true })
assert(calls.code_nav == 0, "Alt+Shift+J/K do not navigate code cells")
ui:keypressed("home", { ctrl = true, alt = true })
ui:keypressed("end", { ctrl = true, alt = true })
assert(calls.cell_edge == 2, "Ctrl+Alt+Home/End do not jump to cell edges")
ui:keypressed("e", { ctrl = true, alt = true })
ui:keypressed("e", { ctrl = true, alt = true, shift = true })
assert(calls.error_cell == 0, "Ctrl+Alt+E does not navigate error cells")
ui:keypressed("d", { ctrl = true, shift = true })
assert(calls.duplicate_line == 1, "Ctrl+Shift+D does not duplicate the line")
ui:keypressed("]", { ctrl = true })
ui:keypressed("[", { ctrl = true })
assert(calls.indent_line == 0, "Ctrl+] / [ do not indent and outdent")
ui:keypressed("s", { ctrl = true, alt = true })
assert(calls.save_all == 1, "Ctrl+Alt+S does not save all notebooks")
ui:keypressed("k", { ctrl = true, alt = true })
assert(calls.restart_all == 1, "Ctrl+Alt+K does not restart all kernels")
ui:keypressed("d", { alt = true })
assert(calls.duplicate == 1, "Alt+D does not duplicate the selected cell")
ui:keypressed("w", { ctrl = true, alt = true })
assert(calls.close_others == 1, "Ctrl+Alt+W does not close other tabs")
ui:keypressed("g", { ctrl = true, alt = true })
assert(ui.show_cell_prompt, "Ctrl+Alt+G does not open the cell prompt")
ui:textinput("3")
ui:keypressed("return")
assert(notebook.active == 3, "go-to-cell did not select cell 3")
assert(not ui.show_cell_prompt, "go-to-cell prompt did not close")
ui:keypressed("f5", { ctrl = true, shift = true })
assert(calls.restart == 1, "Ctrl+Shift+F5 does not restart and run all")
ui:keypressed("return", { shift = true })
assert(calls.run_next == 1, "Shift+Enter does not run and select next")
ui:keypressed("return", { alt = true })
assert(calls.run_insert == 1, "Alt+Enter does not run and insert below")
ui:keypressed("r", { ctrl = true, alt = true })
assert(calls.clear_rerun == 1, "Ctrl+Alt+R does not clear and rerun")
ui:keypressed("b", { ctrl = true })
assert(calls.bold == 1, "Ctrl+B does not toggle bold")
ui:keypressed("i", { ctrl = true })
assert(calls.italic == 1, "Ctrl+I does not toggle italic")
ui:keypressed("m", { ctrl = true, shift = true })
assert(calls.inline_code == 1, "Ctrl+Shift+M does not toggle inline code")
ui:keypressed("h", { ctrl = true, shift = true })
assert(calls.highlight == 1, "Ctrl+Shift+H does not toggle highlight")
ui:keypressed("x", { ctrl = true, shift = true })
assert(calls.strike == 1, "Ctrl+Shift+X does not toggle strikethrough")
ui:keypressed("q", { ctrl = true, alt = true })
ui:keypressed("u", { ctrl = true, alt = true })
ui:keypressed("o", { ctrl = true, alt = true })
assert(calls.quote == 1 and calls.bullet == 1 and calls.ordered == 1,
  "Ctrl+Alt Q/U/O do not toggle block prefixes")
ui:keypressed("h", { ctrl = true, alt = true })
assert(calls.cycle_heading == 1, "Ctrl+Alt+H does not cycle headings")
ui:keypressed("k", { ctrl = true })
assert(ui.rename_prompt and ui.rename_prompt.kind == "link",
  "Ctrl+K does not open the link prompt")
ui.rename_prompt.value = "https://example.test"
ui:keypressed("return")
assert(calls.link == 1 and calls.link_url == "https://example.test",
  "link prompt did not insert the URL")
ui:keypressed("pageup", { ctrl = true, shift = true })
ui:keypressed("pagedown", { ctrl = true, shift = true })
assert(calls.move_tab == 0, "Ctrl+Shift+PgUp/PgDn do not move tabs")
ui:keypressed("3", { alt = true })
assert(calls.activate_tab == 1 and calls.tab_number == 3,
  "Alt+3 does not activate tab 3")

local commands = {}
for _, command in ipairs(ui:palette_commands()) do
  commands[command.id] = command.label
end
for _, id in ipairs({ "restart-run-all", "copy-cell", "copy-cell-fence",
    "copy-cell-quote", "copy-cell-comment", "copy-cell-bullets",
    "copy-cell-output", "copy-cell-numbered", "copy-cell-json",
    "copy-cell-html-pre", "copy-cell-inline", "copy-cell-trimmed",
    "copy-line", "cut-line", "copy-line-numbered", "copy-line-quote",
    "copy-line-comment",
    "paste-cell", "copy-output",
    "run-below", "run-above", "run-next", "run-insert", "clear-rerun",
    "restart-clear", "stop-run-all", "save-all", "restart-all-kernels",
    "expand-outputs", "collapse-outputs", "clear-cell-output", "reopen-closed", "go-to-cell",
    "close-others", "duplicate-cell", "tree-expand-all", "tree-collapse-all",
    "move-notebook", "duplicate-notebook", "reveal-notebook", "rename-title",
    "comment-line", "word-upper", "word-lower", "word-title", "word-bold",
    "word-italic", "word-code", "word-strike", "word-highlight",
    "word-duplicate", "word-delete", "word-reverse", "word-move-left",
    "word-move-right", "word-snake", "word-kebab", "word-camel",
    "word-pascal", "word-constant", "word-double-quote",
    "word-single-quote", "word-parentheses", "word-brackets", "word-braces",
    "next-word-occurrence", "prev-word-occurrence", "word-occurrence-count",
    "unique-word-count", "most-frequent-word", "copy-word", "cut-word",
    "copy-word-json", "copy-word-code", "copy-word-quote", "word-length",
    "word-letters", "word-digits", "word-uppers", "word-lowers",
    "trim-cell",
    "tabs-to-spaces", "cell-upper", "cell-lower", "cell-title",
    "cell-sentence", "cell-toggle", "trim-line", "line-upper", "line-lower",
    "line-title", "line-sentence", "line-toggle", "line-reverse",
    "line-sort-words", "line-sort-words-length", "line-dedupe-words",
    "line-h1", "line-h2", "line-h3", "line-h4", "line-h5", "line-h6",
    "line-quote", "line-bullet", "line-rule", "line-plain",
    "line-ordered", "line-code", "line-bold", "line-italic", "line-strike",
    "sort-lines-asc", "sort-lines-desc",
    "sort-lines-nocase", "sort-lines-length-asc", "sort-lines-length-desc",
    "sort-lines-numeric-asc", "sort-lines-numeric-desc",
    "reverse-lines",
    "dedupe-lines", "remove-blank-lines", "indent-cell", "outdent-cell",
    "dedent-cell", "trim-leading-blanks", "trim-trailing-blanks",
    "normalize-eol", "typography-quotes", "typography-dashes",
    "typography-ellipsis", "typography-nbsp", "typography-zero-width",
    "strip-bom", "ensure-eof-newline", "remove-eof-newline",
    "collapse-blanks", "bold",
    "italic", "inline-code",
    "highlight",
    "strikethrough", "blockquote", "bullet-list", "ordered-list",
    "cycle-heading", "insert-link", "task-item", "line-to-open-task",
    "line-to-done-task", "line-clear-task", "insert-open-task",
    "insert-done-task", "horizontal-rule",
    "move-top", "move-bottom", "split-cell", "split-blank-lines",
    "split-headings", "split-rules", "split-blockquotes", "split-lists",
    "split-tables", "split-fences", "split-callouts", "join-cell",
    "join-cell-previous",
    "join-adjacent-cells", "next-code",
    "prev-code", "first-cell", "last-cell", "first-code-cell",
    "last-code-cell", "next-error-cell", "prev-error-cell",
    "next-output-cell", "prev-output-cell", "next-scene-cell",
    "prev-scene-cell", "next-widget-cell", "prev-widget-cell",
    "next-markdown-cell", "prev-markdown-cell", "next-long-output",
    "prev-long-output", "next-running-cell", "prev-running-cell",
    "next-open-task", "prev-open-task", "next-done-task", "prev-done-task",
    "next-task-item", "prev-task-item", "move-tab-left", "move-tab-right", "close-tabs-left",
    "close-tabs-right",
    "code-block", "markdown-table", "table-row-after", "table-column-after",
    "table-row-delete", "table-column-delete", "table-align", "table-row-up",
    "table-row-down", "table-row-duplicate", "table-sort-asc",
    "table-sort-desc", "table-sort-num-asc", "table-sort-num-desc",
    "table-reverse-rows", "table-dedupe-rows", "table-dedupe-column",
    "table-trim-cells", "table-fill-headers",
    "table-title-headers", "table-remove-empty-rows",
    "table-remove-empty-columns", "table-row-count", "table-column-count",
    "table-sum", "table-average", "table-minmax", "table-nonempty-count",
    "table-unique-count", "table-numeric-count", "table-median",
    "table-mode", "table-align-all-left",
    "table-align-all-center",
    "table-align-all-right", "table-align-all-default", "table-align-all-cycle",
    "check-all-tasks", "uncheck-all-tasks",
    "toggle-all-tasks", "tasks-to-bullets", "bullets-to-tasks",
    "callout-note", "callout-tip", "callout-important",
    "callout-warning", "callout-caution", "insert-date", "insert-time",
    "insert-timestamp", "insert-title-heading", "insert-title-link",
    "insert-date-utc", "insert-time-utc", "insert-timestamp-utc",
    "insert-filename", "insert-cell-number", "insert-cursor-line",
    "insert-cursor-column", "insert-line-text", "insert-cell-words",
    "insert-cell-lines", "insert-first-line-word", "insert-last-line-word",
    "insert-line-words", "insert-line-chars", "insert-line-nonspace",
    "cursor-line-start", "cursor-line-end", "cursor-first-nonblank",
    "cursor-next-word", "cursor-prev-word", "cursor-cell-start",
    "cursor-cell-end", "cursor-next-line", "cursor-prev-line",
    "cursor-next-paragraph", "cursor-prev-paragraph", "paragraph-duplicate",
    "paragraph-delete", "paragraph-reverse", "paragraph-sort",
    "paragraph-sort-length", "paragraph-sort-length-desc",
    "paragraph-sort-words", "paragraph-sort-words-desc",
    "paragraph-sort-nocase",
    "paragraph-dedupe", "paragraph-up", "paragraph-down",
    "paragraph-merge-next", "paragraph-merge-prev", "paragraph-merge-all",
    "paragraph-note", "paragraph-tip", "paragraph-important",
    "paragraph-warning", "paragraph-caution", "section-parent",
    "section-next-sibling", "section-prev-sibling", "section-first-child",
    "section-last-child", "section-start", "section-end",
    "section-upper", "section-lower", "section-title", "section-sentence",
    "section-toggle", "section-bold", "section-italic", "section-code",
    "section-strike", "section-highlight", "section-note", "section-tip",
    "section-important", "section-warning", "section-caution", "section-quote",
    "section-bullets", "section-ordered", "section-tasks", "section-plain",
    "section-body-capitalize-sentences", "section-body-add-period",
    "section-body-remove-space-before-punctuation",
    "section-body-fix-space-after-sentence",
    "section-body-trim-line-ends", "section-body-first-blank-line",
    "section-body-last-blank-line",
    "section-body-first-indented-line", "section-body-first-trailing-line",
    "section-body-first-tab-line", "section-body-blank-percentage",
    "section-body-nonblank-percentage",
    "section-body-indented-percentage", "section-body-trailing-percentage",
    "section-body-tabs-percentage", "section-body-trim-leading-blanks",
    "section-body-collapse-blanks",
    "section-body-remove-blanks", "section-body-blank-after-heading",
    "section-body-unblank-after-heading", "section-body-indent",
    "section-body-outdent",
    "section-body-trim-trailing", "section-body-trim-leading",
    "section-body-expand-tabs", "section-body-first-line-indent",
    "section-body-last-line-indent",
    "section-body-shortest-line-indent", "section-body-longest-line-indent",
    "section-body-average-line-indent",
    "section-body-insert-overview-csv", "section-body-insert-line-csv",
    "section-body-insert-vocabulary-csv",
    "section-body-insert-sentence-csv",
    "section-body-insert-paragraph-csv",
    "section-body-insert-overview-tsv", "section-body-insert-line-tsv",
    "section-body-insert-vocabulary-tsv",
    "section-body-insert-sentence-tsv",
    "section-body-insert-paragraph-tsv",
    "section-body-keep-one-line-paragraphs",
    "section-body-keep-two-line-paragraphs",
    "section-body-keep-three-to-five-line-paragraphs",
    "section-body-keep-six-to-ten-line-paragraphs",
    "section-body-keep-eleven-plus-line-paragraphs",
    "section-body-remove-one-line-paragraphs",
    "section-body-remove-two-line-paragraphs",
    "section-body-remove-three-to-five-line-paragraphs",
    "section-body-remove-six-to-ten-line-paragraphs",
    "section-body-remove-eleven-plus-line-paragraphs",
    "section-body-insert-one-line-paragraphs",
    "section-body-insert-two-line-paragraphs",
    "section-body-insert-three-to-five-line-paragraphs",
    "section-body-insert-six-to-ten-line-paragraphs",
    "section-body-insert-eleven-plus-line-paragraphs",
    "section-body-1-10-word-paragraph-percentage",
    "section-body-11-25-word-paragraph-percentage",
    "section-body-26-50-word-paragraph-percentage",
    "section-body-51-100-word-paragraph-percentage",
    "section-body-101-plus-word-paragraph-percentage",
    "section-body-1-10-word-paragraph-count",
    "section-body-11-25-word-paragraph-count",
    "section-body-26-50-word-paragraph-count",
    "section-body-51-100-word-paragraph-count",
    "section-body-101-plus-word-paragraph-count",
    "section-body-keep-1-10-word-paragraphs",
    "section-body-keep-11-25-word-paragraphs",
    "section-body-keep-26-50-word-paragraphs",
    "section-body-keep-51-100-word-paragraphs",
    "section-body-keep-101-plus-word-paragraphs",
    "section-body-remove-1-10-word-paragraphs",
    "section-body-remove-11-25-word-paragraphs",
    "section-body-remove-26-50-word-paragraphs",
    "section-body-remove-51-100-word-paragraphs",
    "section-body-remove-101-plus-word-paragraphs",
    "section-body-insert-1-10-word-paragraphs",
    "section-body-insert-11-25-word-paragraphs",
    "section-body-insert-26-50-word-paragraphs",
    "section-body-insert-51-100-word-paragraphs",
    "section-body-insert-101-plus-word-paragraphs",
    "section-body-keep-one-sentence-paragraphs",
    "section-body-keep-two-sentence-paragraphs",
    "section-body-keep-three-to-five-sentence-paragraphs",
    "section-body-keep-six-to-ten-sentence-paragraphs",
    "section-body-keep-eleven-plus-sentence-paragraphs",
    "section-body-remove-one-sentence-paragraphs",
    "section-body-remove-two-sentence-paragraphs",
    "section-body-remove-three-to-five-sentence-paragraphs",
    "section-body-remove-six-to-ten-sentence-paragraphs",
    "section-body-remove-eleven-plus-sentence-paragraphs",
    "section-body-one-sentence-paragraph-percentage",
    "section-body-two-sentence-paragraph-percentage",
    "section-body-three-to-five-sentence-paragraph-percentage",
    "section-body-six-to-ten-sentence-paragraph-percentage",
    "section-body-eleven-plus-sentence-paragraph-percentage",
    "section-body-one-sentence-paragraph-count",
    "section-body-two-sentence-paragraph-count",
    "section-body-three-to-five-sentence-paragraph-count",
    "section-body-six-to-ten-sentence-paragraph-count",
    "section-body-eleven-plus-sentence-paragraph-count",
    "section-body-insert-one-sentence-paragraphs",
    "section-body-insert-two-sentence-paragraphs",
    "section-body-insert-three-to-five-sentence-paragraphs",
    "section-body-insert-six-to-ten-sentence-paragraphs",
    "section-body-insert-eleven-plus-sentence-paragraphs",
    "section-body-keep-up-to-80-char-paragraphs",
    "section-body-keep-81-200-char-paragraphs",
    "section-body-keep-201-500-char-paragraphs",
    "section-body-keep-501-1000-char-paragraphs",
    "section-body-keep-over-1000-char-paragraphs",
    "section-body-remove-up-to-80-char-paragraphs",
    "section-body-remove-81-200-char-paragraphs",
    "section-body-remove-201-500-char-paragraphs",
    "section-body-remove-501-1000-char-paragraphs",
    "section-body-remove-over-1000-char-paragraphs",
    "section-body-up-to-80-char-paragraph-percentage",
    "section-body-81-200-char-paragraph-percentage",
    "section-body-201-500-char-paragraph-percentage",
    "section-body-501-1000-char-paragraph-percentage",
    "section-body-over-1000-char-paragraph-percentage",
    "section-body-up-to-80-char-paragraph-count",
    "section-body-81-200-char-paragraph-count",
    "section-body-201-500-char-paragraph-count",
    "section-body-501-1000-char-paragraph-count",
    "section-body-over-1000-char-paragraph-count",
    "section-body-insert-up-to-80-char-paragraphs",
    "section-body-insert-81-200-char-paragraphs",
    "section-body-insert-201-500-char-paragraphs",
    "section-body-insert-501-1000-char-paragraphs",
    "section-body-insert-over-1000-char-paragraphs",
    "section-body-copy-up-to-80-char-paragraphs",
    "section-body-copy-81-200-char-paragraphs",
    "section-body-copy-201-500-char-paragraphs",
    "section-body-copy-501-1000-char-paragraphs",
    "section-body-copy-over-1000-char-paragraphs",
    "section-body-copy-one-sentence-paragraphs",
    "section-body-copy-two-sentence-paragraphs",
    "section-body-copy-three-to-five-sentence-paragraphs",
    "section-body-copy-six-to-ten-sentence-paragraphs",
    "section-body-copy-eleven-plus-sentence-paragraphs",
    "section-body-copy-1-10-word-paragraphs",
    "section-body-copy-11-25-word-paragraphs",
    "section-body-copy-26-50-word-paragraphs",
    "section-body-copy-51-100-word-paragraphs",
    "section-body-copy-101-plus-word-paragraphs",
    "section-body-copy-one-line-paragraphs",
    "section-body-copy-two-line-paragraphs",
    "section-body-copy-three-to-five-line-paragraphs",
    "section-body-copy-six-to-ten-line-paragraphs",
    "section-body-copy-eleven-plus-line-paragraphs",
    "section-body-one-line-paragraph-percentage",
    "section-body-two-line-paragraph-percentage",
    "section-body-three-to-five-line-paragraph-percentage",
    "section-body-six-to-ten-line-paragraph-percentage",
    "section-body-eleven-plus-line-paragraph-percentage",
    "section-body-one-line-paragraph-count",
    "section-body-two-line-paragraph-count",
    "section-body-three-to-five-line-paragraph-count",
    "section-body-six-to-ten-line-paragraph-count",
    "section-body-eleven-plus-line-paragraph-count",
    "section-body-insert-1-2-words", "section-body-insert-3-4-words",
    "section-body-insert-5-6-words", "section-body-insert-7-10-words",
    "section-body-insert-11-plus-words", "section-body-copy-1-2-words",
    "section-body-copy-3-4-words",
    "section-body-copy-5-6-words", "section-body-copy-7-10-words",
    "section-body-copy-11-plus-words", "section-body-word-length-tiny-count",
    "section-body-word-length-small-count",
    "section-body-word-length-medium-count",
    "section-body-word-length-long-count",
    "section-body-word-length-huge-count",
    "section-body-word-length-tiny-percentage",
    "section-body-word-length-small-percentage",
    "section-body-word-length-medium-percentage",
    "section-body-word-length-long-percentage",
    "section-body-word-length-huge-percentage",
    "section-body-insert-short-words", "section-body-insert-medium-words",
    "section-body-insert-long-words", "section-body-insert-very-long-words",
    "section-body-insert-huge-words", "section-body-copy-short-words",
    "section-body-copy-medium-words",
    "section-body-copy-long-words", "section-body-copy-very-long-words",
    "section-body-copy-huge-words", "section-body-keep-short-lines",
    "section-body-keep-medium-lines",
    "section-body-keep-long-lines", "section-body-keep-very-long-lines",
    "section-body-keep-huge-lines", "section-body-remove-short-lines",
    "section-body-remove-medium-lines",
    "section-body-remove-long-lines", "section-body-remove-very-long-lines",
    "section-body-remove-huge-lines", "section-body-insert-short-lines",
    "section-body-insert-medium-lines",
    "section-body-insert-long-lines", "section-body-insert-very-long-lines",
    "section-body-insert-huge-lines",
    "section-body-keep-1-3-word-lines",
    "section-body-keep-4-6-word-lines",
    "section-body-keep-7-10-word-lines",
    "section-body-keep-11-15-word-lines",
    "section-body-keep-16-plus-word-lines",
    "section-body-keep-1-2-char-words",
    "section-body-keep-3-4-char-words",
    "section-body-keep-5-6-char-words",
    "section-body-keep-7-10-char-words",
    "section-body-keep-11-plus-char-words",
    "section-body-remove-1-2-char-words",
    "section-body-remove-3-4-char-words",
    "section-body-remove-5-6-char-words",
    "section-body-remove-7-10-char-words",
    "section-body-remove-11-plus-char-words",
    "section-body-remove-1-3-word-lines",
    "section-body-remove-4-6-word-lines",
    "section-body-remove-7-10-word-lines",
    "section-body-remove-11-15-word-lines",
    "section-body-remove-16-plus-word-lines",
    "section-body-1-3-word-line-percentage",
    "section-body-4-6-word-line-percentage",
    "section-body-7-10-word-line-percentage",
    "section-body-11-15-word-line-percentage",
    "section-body-16-plus-word-line-percentage",
    "section-body-1-3-word-line-count",
    "section-body-4-6-word-line-count",
    "section-body-7-10-word-line-count",
    "section-body-11-15-word-line-count",
    "section-body-16-plus-word-line-count",
    "section-body-insert-1-3-word-lines",
    "section-body-insert-4-6-word-lines",
    "section-body-insert-7-10-word-lines",
    "section-body-insert-11-15-word-lines",
    "section-body-insert-16-plus-word-lines",
    "section-body-copy-1-3-word-lines",
    "section-body-copy-4-6-word-lines",
    "section-body-copy-7-10-word-lines",
    "section-body-copy-11-15-word-lines",
    "section-body-copy-16-plus-word-lines",
    "section-body-keep-period-lines",
    "section-body-keep-question-lines",
    "section-body-keep-exclamation-lines",
    "section-body-keep-colon-lines",
    "section-body-keep-semicolon-lines",
    "section-body-remove-period-lines",
    "section-body-remove-question-lines",
    "section-body-remove-exclamation-lines",
    "section-body-remove-colon-lines",
    "section-body-remove-semicolon-lines",
    "section-body-period-line-percentage",
    "section-body-question-line-percentage",
    "section-body-exclamation-line-percentage",
    "section-body-colon-line-percentage",
    "section-body-semicolon-line-percentage",
    "section-body-period-line-count",
    "section-body-question-line-count",
    "section-body-exclamation-line-count",
    "section-body-colon-line-count",
    "section-body-semicolon-line-count",
    "section-body-insert-period-lines",
    "section-body-insert-question-lines",
    "section-body-insert-exclamation-lines",
    "section-body-insert-colon-lines",
    "section-body-insert-semicolon-lines",
    "section-body-todo-line-percentage", "section-body-fixme-line-percentage",
    "section-body-note-line-percentage", "section-body-warning-line-percentage",
    "section-body-hack-line-percentage",
    "section-body-todo-line-count", "section-body-fixme-line-count",
    "section-body-note-line-count", "section-body-warning-line-count",
    "section-body-hack-line-count", "section-body-insert-todo-lines", "section-body-insert-fixme-lines",
    "section-body-insert-note-lines", "section-body-insert-warning-lines",
    "section-body-insert-hack-lines",
    "section-body-keep-todo-lines", "section-body-keep-fixme-lines",
    "section-body-keep-note-lines", "section-body-keep-warning-lines",
    "section-body-keep-hack-lines",
    "section-body-keep-uppercase-words", "section-body-keep-lowercase-words",
    "section-body-keep-capitalized-words", "section-body-keep-mixed-case-words",
    "section-body-keep-numeric-words",
    "section-body-remove-uppercase-words", "section-body-remove-lowercase-words",
    "section-body-remove-capitalized-words", "section-body-remove-mixed-case-words",
    "section-body-remove-numeric-words",
    "section-body-remove-todo-lines", "section-body-remove-fixme-lines",
    "section-body-remove-note-lines", "section-body-remove-warning-lines",
    "section-body-remove-hack-lines",
    "section-body-keep-markdown-link-lines",
    "section-body-keep-wiki-link-lines", "section-body-keep-tag-lines",
    "section-body-keep-inline-code-lines", "section-body-keep-emphasis-lines",
    "section-body-remove-markdown-link-lines",
    "section-body-remove-wiki-link-lines", "section-body-remove-tag-lines",
    "section-body-remove-inline-code-lines", "section-body-remove-emphasis-lines",
    "section-body-markdown-link-line-percentage",
    "section-body-wiki-link-line-percentage", "section-body-tag-line-percentage",
    "section-body-inline-code-line-percentage", "section-body-emphasis-line-percentage",
    "section-body-markdown-link-line-count",
    "section-body-wiki-link-line-count", "section-body-tag-line-count",
    "section-body-inline-code-line-count", "section-body-emphasis-line-count",
    "section-body-insert-markdown-link-lines",
    "section-body-insert-wiki-link-lines", "section-body-insert-tag-lines",
    "section-body-insert-inline-code-lines", "section-body-insert-emphasis-lines",
    "section-body-uppercase-word-percentage", "section-body-lowercase-word-percentage",
    "section-body-capitalized-word-percentage", "section-body-mixed-case-word-percentage",
    "section-body-numeric-word-percentage",
    "section-body-uppercase-word-count", "section-body-lowercase-word-count",
    "section-body-capitalized-word-count", "section-body-mixed-case-word-count",
    "section-body-numeric-word-count",
    "section-body-insert-uppercase-words", "section-body-insert-lowercase-words",
    "section-body-insert-capitalized-words", "section-body-insert-mixed-case-words",
    "section-body-insert-numeric-words",
    "section-body-keep-hyphenated-words", "section-body-keep-underscored-words",
    "section-body-keep-apostrophe-words", "section-body-keep-dotted-words",
    "section-body-keep-slashed-words",
    "section-body-remove-hyphenated-words", "section-body-remove-underscored-words",
    "section-body-remove-apostrophe-words", "section-body-remove-dotted-words",
    "section-body-remove-slashed-words",
    "section-body-hyphenated-word-percentage", "section-body-underscored-word-percentage",
    "section-body-apostrophe-word-percentage", "section-body-dotted-word-percentage",
    "section-body-slashed-word-percentage",
    "section-body-hyphenated-word-count", "section-body-underscored-word-count",
    "section-body-apostrophe-word-count", "section-body-dotted-word-count",
    "section-body-slashed-word-count",
    "section-body-insert-hyphenated-words", "section-body-insert-underscored-words",
    "section-body-insert-apostrophe-words", "section-body-insert-dotted-words",
    "section-body-insert-slashed-words",
    "section-body-keep-indented-lines", "section-body-keep-trailing-whitespace-lines",
    "section-body-keep-tab-lines", "section-body-keep-double-space-lines",
    "section-body-keep-whitespace-only-lines",
    "section-body-remove-indented-lines", "section-body-remove-trailing-whitespace-lines",
    "section-body-remove-tab-lines", "section-body-remove-double-space-lines",
    "section-body-remove-whitespace-only-lines",
    "section-body-indented-line-percentage", "section-body-trailing-whitespace-line-percentage",
    "section-body-tab-line-percentage", "section-body-double-space-line-percentage",
    "section-body-whitespace-only-line-percentage",
    "section-body-indented-line-count", "section-body-trailing-whitespace-line-count",
    "section-body-tab-line-count", "section-body-double-space-line-count",
    "section-body-whitespace-only-line-count",
    "section-body-insert-indented-lines", "section-body-insert-trailing-whitespace-lines",
    "section-body-insert-tab-lines", "section-body-insert-double-space-lines",
    "section-body-insert-whitespace-only-lines",
    "section-body-keep-http-url-lines", "section-body-keep-https-url-lines",
    "section-body-keep-ftp-url-lines", "section-body-keep-mailto-url-lines",
    "section-body-keep-file-url-lines",
    "section-body-remove-http-url-lines", "section-body-remove-https-url-lines",
    "section-body-remove-ftp-url-lines", "section-body-remove-mailto-url-lines",
    "section-body-remove-file-url-lines",
    "section-body-http-url-line-percentage", "section-body-https-url-line-percentage",
    "section-body-ftp-url-line-percentage", "section-body-mailto-url-line-percentage",
    "section-body-file-url-line-percentage",
    "section-body-http-url-line-count", "section-body-https-url-line-count",
    "section-body-ftp-url-line-count", "section-body-mailto-url-line-count",
    "section-body-file-url-line-count",
    "section-body-insert-http-url-lines", "section-body-insert-https-url-lines",
    "section-body-insert-ftp-url-lines", "section-body-insert-mailto-url-lines",
    "section-body-insert-file-url-lines",
    "section-body-keep-period-sentences", "section-body-keep-ellipsis-sentences",
    "section-body-keep-question-sentences", "section-body-keep-exclamation-sentences",
    "section-body-keep-mixed-ending-sentences",
    "section-body-remove-period-sentences", "section-body-remove-ellipsis-sentences",
    "section-body-remove-question-sentences", "section-body-remove-exclamation-sentences",
    "section-body-remove-mixed-ending-sentences",
    "section-body-period-sentence-percentage", "section-body-ellipsis-sentence-percentage",
    "section-body-question-sentence-percentage", "section-body-exclamation-sentence-percentage",
    "section-body-mixed-ending-sentence-percentage",
    "section-body-period-sentence-count", "section-body-ellipsis-sentence-count",
    "section-body-question-sentence-count", "section-body-exclamation-sentence-count",
    "section-body-mixed-ending-sentence-count",
    "section-body-insert-period-sentences", "section-body-insert-ellipsis-sentences",
    "section-body-insert-question-sentences", "section-body-insert-exclamation-sentences",
    "section-body-insert-mixed-ending-sentences",
    "section-body-keep-dash-list-lines", "section-body-keep-asterisk-list-lines",
    "section-body-keep-plus-list-lines", "section-body-keep-ordered-dot-list-lines",
    "section-body-keep-ordered-paren-list-lines",
    "section-body-remove-dash-list-lines", "section-body-remove-asterisk-list-lines",
    "section-body-remove-plus-list-lines", "section-body-remove-ordered-dot-list-lines",
    "section-body-remove-ordered-paren-list-lines",
    "section-body-dash-list-line-percentage", "section-body-asterisk-list-line-percentage",
    "section-body-plus-list-line-percentage", "section-body-ordered-dot-list-line-percentage",
    "section-body-ordered-paren-list-line-percentage",
    "section-body-dash-list-line-count", "section-body-asterisk-list-line-count",
    "section-body-plus-list-line-count", "section-body-ordered-dot-list-line-count",
    "section-body-ordered-paren-list-line-count",
    "section-body-insert-dash-list-lines", "section-body-insert-asterisk-list-lines",
    "section-body-insert-plus-list-lines", "section-body-insert-ordered-dot-list-lines",
    "section-body-insert-ordered-paren-list-lines",
    "section-body-copy-h1-lines", "section-body-copy-h2-lines",
    "section-body-copy-h3-lines", "section-body-copy-h4-lines",
    "section-body-copy-h5-plus-lines",
    "section-body-copy-dash-list-lines", "section-body-copy-asterisk-list-lines",
    "section-body-copy-plus-list-lines", "section-body-copy-ordered-dot-list-lines",
    "section-body-copy-ordered-paren-list-lines",
    "section-body-copy-period-sentences", "section-body-copy-ellipsis-sentences",
    "section-body-copy-question-sentences", "section-body-copy-exclamation-sentences",
    "section-body-copy-mixed-ending-sentences",
    "section-body-copy-http-url-lines", "section-body-copy-https-url-lines",
    "section-body-copy-ftp-url-lines", "section-body-copy-mailto-url-lines",
    "section-body-copy-file-url-lines",
    "section-body-copy-indented-lines", "section-body-copy-trailing-whitespace-lines",
    "section-body-copy-tab-lines", "section-body-copy-double-space-lines",
    "section-body-copy-whitespace-only-lines",
    "section-body-copy-hyphenated-words", "section-body-copy-underscored-words",
    "section-body-copy-apostrophe-words", "section-body-copy-dotted-words",
    "section-body-copy-slashed-words",
    "section-body-copy-uppercase-words", "section-body-copy-lowercase-words",
    "section-body-copy-capitalized-words", "section-body-copy-mixed-case-words",
    "section-body-copy-numeric-words",
    "section-body-copy-markdown-link-lines",
    "section-body-copy-wiki-link-lines", "section-body-copy-tag-lines",
    "section-body-copy-inline-code-lines", "section-body-copy-emphasis-lines",
    "section-body-copy-todo-lines", "section-body-copy-fixme-lines",
    "section-body-copy-note-lines", "section-body-copy-warning-lines",
    "section-body-copy-hack-lines", "section-body-copy-period-lines", "section-body-copy-question-lines",
    "section-body-copy-exclamation-lines", "section-body-copy-colon-lines",
    "section-body-copy-semicolon-lines", "section-body-copy-short-lines",
    "section-body-copy-medium-lines",
    "section-body-copy-long-lines", "section-body-copy-very-long-lines",
    "section-body-copy-huge-lines",
    "section-body-short-line-count", "section-body-medium-line-count",
    "section-body-long-line-count", "section-body-very-long-line-count",
    "section-body-huge-line-count", "section-body-short-line-length-percentage",
    "section-body-medium-line-length-percentage",
    "section-body-long-line-length-percentage",
    "section-body-very-long-line-percentage",
    "section-body-huge-line-percentage",
    "section-body-keep-heading-lines", "section-body-keep-list-lines",
    "section-body-keep-quote-lines", "section-body-keep-fence-lines",
    "section-body-keep-table-lines", "section-body-remove-heading-lines",
    "section-body-remove-list-lines",
    "section-body-remove-quote-lines", "section-body-remove-fence-lines",
    "section-body-remove-table-lines", "section-body-insert-heading-lines",
    "section-body-insert-list-lines",
    "section-body-insert-quote-lines", "section-body-insert-fence-lines",
    "section-body-insert-table-lines", "section-body-copy-heading-lines",
    "section-body-copy-list-lines",
    "section-body-copy-quote-lines", "section-body-copy-fence-lines",
    "section-body-copy-table-lines", "section-body-heading-line-percentage",
    "section-body-list-line-percentage",
    "section-body-quote-line-percentage",
    "section-body-fence-line-percentage",
    "section-body-table-line-percentage",
    "section-body-hapax-word-percentage",
    "section-body-long-word-percentage",
    "section-body-short-word-percentage",
    "section-body-capitalized-word-percentage",
    "section-body-numeric-word-percentage",
    "section-body-insert-upper", "section-body-insert-lower",
    "section-body-insert-title", "section-body-insert-sentence-case",
    "section-body-insert-toggle", "section-body-copy-upper",
    "section-body-copy-lower",
    "section-body-copy-title", "section-body-copy-sentence-case",
    "section-body-copy-toggle", "section-body-insert-first-10-words",
    "section-body-insert-first-25-words",
    "section-body-insert-first-50-words",
    "section-body-insert-last-10-words",
    "section-body-insert-last-25-words",
    "section-body-copy-first-10-words", "section-body-copy-first-25-words",
    "section-body-copy-first-50-words", "section-body-copy-last-10-words",
    "section-body-copy-last-25-words", "section-body-insert-first-3-sentences",
    "section-body-insert-first-5-sentences",
    "section-body-insert-first-10-sentences",
    "section-body-insert-last-5-sentences",
    "section-body-insert-last-10-sentences",
    "section-body-tiny-sentence-count", "section-body-short-sentence-count",
    "section-body-medium-sentence-count",
    "section-body-long-sentence-band-count",
    "section-body-huge-sentence-count",
    "section-body-tiny-sentence-percentage",
    "section-body-short-sentence-percentage",
    "section-body-medium-sentence-percentage",
    "section-body-long-sentence-band-percentage",
    "section-body-huge-sentence-percentage",
    "section-body-keep-tiny-sentences",
    "section-body-keep-short-sentences",
    "section-body-keep-medium-sentences",
    "section-body-keep-long-sentences-band",
    "section-body-keep-huge-sentences",
    "section-body-remove-tiny-sentences",
    "section-body-remove-short-sentences",
    "section-body-remove-medium-sentences",
    "section-body-remove-long-sentences-band",
    "section-body-remove-huge-sentences",
    "section-body-insert-tiny-sentences",
    "section-body-insert-short-sentences",
    "section-body-insert-medium-sentences",
    "section-body-insert-long-sentences-band",
    "section-body-insert-huge-sentences",
    "section-body-keep-up-to-40-char-sentences",
    "section-body-keep-41-80-char-sentences",
    "section-body-keep-81-120-char-sentences",
    "section-body-keep-121-200-char-sentences",
    "section-body-keep-over-200-char-sentences",
    "section-body-remove-up-to-40-char-sentences",
    "section-body-remove-41-80-char-sentences",
    "section-body-remove-81-120-char-sentences",
    "section-body-remove-121-200-char-sentences",
    "section-body-remove-over-200-char-sentences",
    "section-body-up-to-40-char-sentence-percentage",
    "section-body-41-80-char-sentence-percentage",
    "section-body-81-120-char-sentence-percentage",
    "section-body-121-200-char-sentence-percentage",
    "section-body-over-200-char-sentence-percentage",
    "section-body-up-to-40-char-sentence-count",
    "section-body-41-80-char-sentence-count",
    "section-body-81-120-char-sentence-count",
    "section-body-121-200-char-sentence-count",
    "section-body-over-200-char-sentence-count",
    "section-body-insert-up-to-40-char-sentences",
    "section-body-insert-41-80-char-sentences",
    "section-body-insert-81-120-char-sentences",
    "section-body-insert-121-200-char-sentences",
    "section-body-insert-over-200-char-sentences",
    "section-body-copy-up-to-40-char-sentences",
    "section-body-copy-41-80-char-sentences",
    "section-body-copy-81-120-char-sentences",
    "section-body-copy-121-200-char-sentences",
    "section-body-copy-over-200-char-sentences",
    "section-body-copy-tiny-sentences",
    "section-body-copy-short-sentences",
    "section-body-copy-medium-sentences",
    "section-body-copy-long-sentences-band",
    "section-body-copy-huge-sentences", "section-body-copy-first-3-sentences",
    "section-body-copy-first-5-sentences",
    "section-body-copy-first-10-sentences",
    "section-body-copy-last-5-sentences",
    "section-body-copy-last-10-sentences",
    "section-body-insert-first-paragraph-block",
    "section-body-insert-first-3-paragraph-blocks",
    "section-body-insert-first-5-paragraph-blocks",
    "section-body-insert-last-3-paragraph-blocks",
    "section-body-insert-last-5-paragraph-blocks",
    "section-body-copy-first-paragraph-block",
    "section-body-copy-first-3-paragraph-blocks",
    "section-body-copy-first-5-paragraph-blocks",
    "section-body-copy-last-3-paragraph-blocks",
    "section-body-copy-last-5-paragraph-blocks",
    "section-body-insert-first-3-lines",
    "section-body-insert-first-5-lines",
    "section-body-insert-first-10-lines",
    "section-body-insert-last-5-lines",
    "section-body-insert-last-10-lines",
    "section-body-copy-first-3-lines", "section-body-copy-first-5-lines",
    "section-body-copy-first-10-lines", "section-body-copy-last-5-lines",
    "section-body-copy-last-10-lines", "section-body-strip-colon-numbers",
    "section-body-strip-dot-numbers",
    "section-body-strip-paren-numbers", "section-body-strip-pipe-numbers",
    "section-body-strip-any-numbers", "section-body-number-lines", "section-body-number-zero-lines",
    "section-body-number-right-lines", "section-body-number-nonblank",
    "section-body-renumber-nonblank", "section-body-insert-line-numbers",
    "section-body-insert-zero-padded-lines",
    "section-body-insert-right-aligned-lines",
    "section-body-insert-nonblank-line-numbers",
    "section-body-insert-renumbered-nonblank",
    "section-body-copy-line-numbers",
    "section-body-copy-zero-padded-lines",
    "section-body-copy-right-aligned-lines",
    "section-body-copy-nonblank-line-numbers",
    "section-body-copy-renumbered-nonblank",
    "section-body-insert-overview-yaml", "section-body-insert-line-yaml",
    "section-body-insert-vocabulary-yaml",
    "section-body-insert-sentence-yaml",
    "section-body-insert-paragraph-yaml", "section-body-overview-yaml",
    "section-body-line-yaml",
    "section-body-vocabulary-yaml", "section-body-sentence-yaml",
    "section-body-paragraph-yaml", "section-body-insert-overview-html",
    "section-body-insert-line-html",
    "section-body-insert-vocabulary-html",
    "section-body-insert-sentence-html",
    "section-body-insert-paragraph-html", "section-body-overview-html",
    "section-body-line-html", "section-body-vocabulary-html",
    "section-body-sentence-html", "section-body-paragraph-html",
    "section-body-overview-tsv",
    "section-body-line-tsv",
    "section-body-vocabulary-tsv", "section-body-sentence-tsv",
    "section-body-paragraph-tsv", "section-body-overview-csv",
    "section-body-line-csv",
    "section-body-vocabulary-csv", "section-body-sentence-csv",
    "section-body-paragraph-csv", "section-body-insert-overview-table",
    "section-body-insert-line-table",
    "section-body-insert-vocabulary-table",
    "section-body-insert-sentence-table",
    "section-body-insert-paragraph-table", "section-body-overview-table",
    "section-body-line-table",
    "section-body-vocabulary-table", "section-body-sentence-table",
    "section-body-paragraph-table", "section-body-insert-overview-json",
    "section-body-insert-line-json",
    "section-body-insert-vocabulary-json",
    "section-body-insert-sentence-json",
    "section-body-insert-paragraph-json", "section-body-overview-json",
    "section-body-line-json",
    "section-body-vocabulary-json", "section-body-sentence-json",
    "section-body-paragraph-json", "section-body-insert-overview-summary",
    "section-body-insert-line-summary",
    "section-body-insert-vocabulary-summary",
    "section-body-insert-sentence-summary",
    "section-body-insert-paragraph-summary",
    "section-body-copy-overview-summary",
    "section-body-copy-line-summary", "section-body-copy-vocabulary-summary",
    "section-body-copy-sentence-summary",
    "section-body-copy-paragraph-summary", "section-body-first-line-number",
    "section-body-last-line-number",
    "section-body-shortest-line-number", "section-body-longest-line-number",
    "section-body-middle-line-number", "section-body-first-paragraph-column",
    "section-body-last-paragraph-column",
    "section-body-shortest-paragraph-column",
    "section-body-longest-paragraph-column",
    "section-body-middle-paragraph-column", "section-body-first-sentence-column",
    "section-body-last-sentence-column",
    "section-body-shortest-sentence-column",
    "section-body-longest-sentence-column",
    "section-body-middle-sentence-column", "section-body-first-sentence-line",
    "section-body-last-sentence-line",
    "section-body-shortest-sentence-line",
    "section-body-longest-sentence-line",
    "section-body-middle-sentence-line", "section-body-first-paragraph-line",
    "section-body-last-paragraph-line",
    "section-body-shortest-paragraph-line",
    "section-body-longest-paragraph-line",
    "section-body-middle-paragraph-line", "section-body-first-word-column",
    "section-body-last-word-column",
    "section-body-longest-word-column", "section-body-shortest-word-column",
    "section-body-common-word-column", "section-body-first-word-line",
    "section-body-last-word-line",
    "section-body-longest-word-line", "section-body-shortest-word-line",
    "section-body-common-word-line", "section-body-first-word-occurrences",
    "section-body-last-word-occurrences",
    "section-body-longest-word-occurrences",
    "section-body-shortest-word-occurrences",
    "section-body-common-word-occurrences",
    "section-body-keep-two-occurrence-words",
    "section-body-keep-three-to-five-occurrence-words",
    "section-body-keep-six-to-ten-occurrence-words",
    "section-body-keep-eleven-to-twenty-occurrence-words",
    "section-body-keep-twenty-one-plus-occurrence-words",
    "section-body-remove-two-occurrence-words",
    "section-body-remove-three-to-five-occurrence-words",
    "section-body-remove-six-to-ten-occurrence-words",
    "section-body-remove-eleven-to-twenty-occurrence-words",
    "section-body-remove-twenty-one-plus-occurrence-words",
    "section-body-insert-two-occurrence-words",
    "section-body-insert-three-to-five-occurrence-words",
    "section-body-insert-six-to-ten-occurrence-words",
    "section-body-insert-eleven-to-twenty-occurrence-words",
    "section-body-insert-twenty-one-plus-occurrence-words",
    "section-body-copy-two-occurrence-words",
    "section-body-copy-three-to-five-occurrence-words",
    "section-body-copy-six-to-ten-occurrence-words",
    "section-body-copy-eleven-to-twenty-occurrence-words",
    "section-body-copy-twenty-one-plus-occurrence-words",
    "section-body-two-occurrence-word-percentage",
    "section-body-three-to-five-occurrence-word-percentage",
    "section-body-six-to-ten-occurrence-word-percentage",
    "section-body-eleven-to-twenty-occurrence-word-percentage",
    "section-body-twenty-one-plus-occurrence-word-percentage",
    "section-body-two-occurrence-word-count",
    "section-body-three-to-five-occurrence-word-count",
    "section-body-six-to-ten-occurrence-word-count",
    "section-body-eleven-to-twenty-occurrence-word-count",
    "section-body-twenty-one-plus-occurrence-word-count",
    "section-body-copy-first-line",
    "section-body-copy-last-line",
    "section-body-copy-shortest-line", "section-body-copy-longest-line",
    "section-body-copy-middle-line", "section-body-copy-first-paragraph",
    "section-body-copy-last-paragraph",
    "section-body-copy-shortest-paragraph",
    "section-body-copy-longest-paragraph",
    "section-body-copy-middle-paragraph", "section-body-copy-first-sentence",
    "section-body-copy-last-sentence",
    "section-body-copy-shortest-sentence", "section-body-copy-longest-sentence",
    "section-body-copy-middle-sentence", "section-body-first-word",
    "section-body-last-word",
    "section-body-longest-word", "section-body-shortest-word",
    "section-body-common-word", "section-body-paragraphs-list",
    "section-body-paragraphs-numbered",
    "section-body-paragraphs-unique", "section-body-paragraphs-long",
    "section-body-paragraphs-counts", "section-body-sentences-list",
    "section-body-sentences-numbered",
    "section-body-sentences-unique", "section-body-sentences-long",
    "section-body-sentences-counts", "section-body-copy-json",
    "section-body-copy-inline-code",
    "section-body-copy-numbered", "section-body-copy-html-pre",
    "section-body-copy-fence", "section-body-join",
    "section-body-normalize",
    "section-body-split-sentences", "section-body-wrap-60",
    "section-body-wrap-70", "section-body-wrap-72", "section-body-wrap-80",
    "section-body-wrap-90", "section-body-wrap-100",
    "section-body-wrap-120",
    "section-body-lines-alpha-desc", "section-body-lines-length-desc",
    "section-body-lines-words-asc", "section-body-lines-words-desc",
    "section-body-lines-indent", "section-body-lines-alpha",
    "section-body-lines-reverse",
    "section-body-lines-length", "section-body-lines-dedupe",
    "section-body-lines-number", "section-body-longest-paragraph",
    "section-body-shortest-paragraph",
    "section-body-average-paragraph", "section-body-longest-paragraph-text",
    "section-body-paragraphs-per-heading", "section-body-longest-sentence",
    "section-body-shortest-sentence",
    "section-body-longest-sentence-text",
    "section-body-sentences-per-paragraph", "section-body-long-sentences",
    "section-body-shortest-line", "section-body-average-line",
    "section-body-blank-lines", "section-body-nonblank-lines",
    "section-body-longest-line-text", "section-body-second-word",
    "section-body-least-word",
    "section-body-hapax", "section-body-longest-word-length",
    "section-body-shortest-word-length", "section-body-vocab-frequency",
    "section-body-vocab-top",
    "section-body-vocab-alphabetical", "section-body-vocab-hapax",
    "section-body-vocab-json", "section-body-unique-words",
    "section-body-longest-line",
    "section-body-average-word-length", "section-body-sentences",
    "section-body-reading-time", "section-body-copy-markdown-links",
    "section-body-copy-wiki-links",
    "section-body-copy-tags", "section-body-copy-code",
    "section-body-copy-tables", "section-body-markdown-links",
    "section-body-wiki-links",
    "section-body-tags", "section-body-code-fences",
    "section-body-table-rows", "section-body-characters",
    "section-body-words", "section-body-lines",
    "section-body-paragraphs", "section-body-headings",
    "section-body-strip-links", "section-body-strip-wiki",
    "section-body-strip-tags", "section-body-strip-emphasis",
    "section-body-strip-code", "section-body-note", "section-body-tip",
    "section-body-important",
    "section-body-warning", "section-body-caution", "section-body-quote",
    "section-body-bullets", "section-body-ordered",
    "section-body-tasks", "section-body-plain", "section-body-bold",
    "section-body-italic", "section-body-code",
    "section-body-strike", "section-body-highlight", "section-body-upper",
    "section-body-lower", "section-body-title",
    "section-body-sentence", "section-body-toggle", "section-sort-alpha",
    "section-sort-reverse", "section-sort-length",
    "section-sort-words", "section-sort-alpha-desc",
    "section-sort-length-desc", "section-sort-words-desc",
    "section-sort-lines", "section-sort-lines-desc", "section-dedupe",
    "section-strip-links",
    "section-strip-wiki", "section-strip-tags",
    "section-strip-emphasis", "section-strip-code",
    "section-copy-markdown-links", "section-copy-wiki-links",
    "section-copy-tags", "section-copy-fences", "section-copy-tables",
    "section-markdown-links", "section-wiki-links", "section-tags",
    "section-code-fences", "section-table-rows", "section-characters",
    "section-words", "section-lines",
    "section-paragraphs", "section-longest-paragraph",
    "section-shortest-paragraph", "section-average-paragraph",
    "section-longest-paragraph-text", "section-paragraphs-per-heading",
    "section-headings", "section-unique-words",
    "section-longest-line", "section-shortest-line", "section-average-line",
    "section-blank-lines", "section-nonblank-lines",
    "section-longest-line-text", "section-average-word-length",
    "section-sentences", "section-longest-sentence",
    "section-shortest-sentence", "section-longest-sentence-text",
    "section-sentences-per-paragraph", "section-long-sentences",
    "section-reading-time", "section-longest-word",
    "section-shortest-word", "section-average-sentence",
    "section-type-token", "section-common-word", "section-second-word",
    "section-least-word", "section-hapax", "section-longest-word-length",
    "section-shortest-word-length", "section-copy",
    "section-copy-json", "section-copy-code",
    "section-copy-numbered", "section-copy-html-pre", "section-copy-fence",
    "section-vocab-frequency", "section-vocab-top",
    "section-vocab-alphabetical", "section-vocab-hapax",
    "section-vocab-json",
    "section-duplicate", "section-delete", "paragraph-h1",
    "paragraph-h2",
    "paragraph-h3", "paragraph-h4",
    "paragraph-h5", "paragraph-quote", "paragraph-bullets", "paragraph-ordered",
    "paragraph-tasks", "paragraph-plain", "paragraph-upper",
    "paragraph-lower", "paragraph-title", "paragraph-sentence",
    "paragraph-toggle", "paragraph-join-lines", "paragraph-normalize-spaces",
    "paragraph-split-sentences", "paragraph-wrap-72", "paragraph-wrap-80",
    "paragraph-bold", "paragraph-italic", "paragraph-code",
    "paragraph-strike", "paragraph-highlight",
    "paragraph-count", "paragraph-words",
    "paragraph-average", "longest-paragraph-words",
    "longest-paragraph-text", "copy-paragraph", "cut-paragraph",
    "copy-paragraph-quote", "copy-paragraph-comment",
    "copy-paragraph-bullets", "copy-paragraph-json", "copy-paragraph-code",
    "copy-paragraph-numbered", "copy-paragraph-html-pre",
    "copy-paragraph-fence", "cursor-word-start",
    "cursor-word-end", "cursor-next-sentence", "cursor-prev-sentence",
    "next-inline-link", "prev-inline-link", "next-wiki-link",
    "prev-wiki-link", "next-any-link", "prev-any-link",
    "insert-toc", "insert-outline", "insert-heading-count", "insert-h1-count",
    "insert-h2-count", "insert-h3-count", "insert-h4-count", "insert-h5-count",
    "insert-h6-count", "insert-heading-trail", "insert-current-heading",
    "insert-current-heading-level", "insert-parent-heading",
    "insert-heading-anchor", "insert-heading-md-link",
    "insert-heading-wiki-link", "insert-heading-reference",
    "copy-heading-anchor", "copy-heading-link", "copy-heading-wiki",
    "copy-heading-reference", "copy-heading-trail", "copy-heading-text",
    "copy-parent-heading", "insert-major-heading-count",
    "insert-deepest-heading",
    "insert-shallowest-heading", "insert-common-heading",
    "insert-first-heading", "insert-last-heading", "insert-wiki-list",
    "insert-wiki-inline", "insert-wiki-count", "insert-first-wiki",
    "insert-last-wiki", "insert-tag-list", "insert-tag-inline",
    "insert-tag-frequency", "insert-first-tag", "insert-last-tag",
    "insert-task-total", "insert-task-done", "insert-task-open",
    "insert-task-percent", "insert-task-summary", "insert-notebook-path",
    "insert-save-dir", "insert-exports-dir", "insert-title-text",
    "insert-cell-kind", "insert-cell-count", "insert-code-count",
    "insert-markdown-count", "insert-line-count", "insert-char-count",
    "insert-output-count", "insert-error-count", "insert-scene-count",
    "insert-widget-count", "insert-tag-count", "list-indent",
    "list-outdent", "list-to-ordered", "list-to-bullet", "list-renumber",
    "table-column-left", "table-column-right",
    "table-column-duplicate", "table-delete", "table-clear-body",
    "table-copy-csv", "table-copy-tsv", "table-sort-cols-asc",
    "table-sort-cols-desc", "table-normalize", "table-json-rows",
    "table-json-objects", "table-html", "table-lua", "table-list", "footnote",
    "move-line-up",
    "move-line-down", "duplicate-line", "duplicate-line-above", "delete-line",
    "join-line-previous", "blank-line-above", "blank-line-below",
    "indent-line", "outdent-line",
    "delete-word-back", "delete-word-forward", "join-line", "cell-start",
    "cell-end", "go-to-line", "tree-sort", "prev-heading", "next-heading",
    "next-h1", "prev-h1", "next-h2", "prev-h2", "next-h3", "prev-h3",
    "next-h4", "prev-h4", "next-h5", "prev-h5",
    "collapse-headings", "expand-headings" }) do
  assert(commands[id] ~= nil, "missing palette command: " .. id)
end

ui:run_palette_command("move-up")
ui:run_palette_command("move-down")
assert(calls.move == 0, "palette move commands are miswired")
ui:run_palette_command("move-top")
ui:run_palette_command("move-bottom")
assert(calls.move_edge == 4, "palette cell-edge commands are miswired")
ui:run_palette_command("split-cell")
assert(calls.split == 1, "palette split-cell is miswired")
ui:run_palette_command("join-cell")
assert(calls.join == 1, "palette join-cell is miswired")
ui:run_palette_command("join-cell-previous")
ui:run_palette_command("join-adjacent-cells")
ui:run_palette_command("split-blank-lines")
ui:run_palette_command("split-headings")
ui:run_palette_command("split-rules")
assert(calls.join_previous == 1 and calls.join_adjacent == 1 and
  calls.split_blank == 1 and calls.split_headings == 1 and
  calls.split_rules == 1, "palette cell-structure commands are miswired")
ui:run_palette_command("split-blockquotes")
ui:run_palette_command("split-lists")
ui:run_palette_command("split-tables")
ui:run_palette_command("split-fences")
ui:run_palette_command("split-callouts")
assert(calls.split_quotes == 1 and calls.split_lists == 1 and
  calls.split_tables == 1 and calls.split_fences == 1 and
  calls.split_callouts == 1, "palette block-split commands are miswired")
ui:run_palette_command("next-code")
ui:run_palette_command("prev-code")
assert(calls.code_nav == 0, "palette code-cell navigation is miswired")
ui:run_palette_command("first-cell")
ui:run_palette_command("last-cell")
assert(calls.cell_edge == 4, "palette cell-edge navigation is miswired")
ui:run_palette_command("first-code-cell")
ui:run_palette_command("last-code-cell")
assert(calls.kind_edge == 2, "palette code-edge navigation is miswired")
ui:run_palette_command("next-error-cell")
ui:run_palette_command("prev-error-cell")
assert(calls.error_cell == 0, "palette error-cell navigation is miswired")
ui:run_palette_command("next-output-cell")
ui:run_palette_command("prev-output-cell")
ui:run_palette_command("next-scene-cell")
ui:run_palette_command("prev-scene-cell")
ui:run_palette_command("next-widget-cell")
ui:run_palette_command("prev-widget-cell")
assert(calls.content_output == 0 and calls.content_scene == 0 and
  calls.content_widgets == 0, "palette content-cell navigation is miswired")
ui:run_palette_command("next-markdown-cell")
ui:run_palette_command("prev-markdown-cell")
ui:run_palette_command("next-long-output")
ui:run_palette_command("prev-long-output")
ui:run_palette_command("next-running-cell")
ui:run_palette_command("prev-running-cell")
assert(calls.content_markdown == 0 and calls.content_long == 0 and
  calls.content_running == 0, "palette extra content navigation is miswired")
ui:run_palette_command("next-open-task")
ui:run_palette_command("prev-open-task")
ui:run_palette_command("next-done-task")
ui:run_palette_command("prev-done-task")
ui:run_palette_command("next-task-item")
ui:run_palette_command("prev-task-item")
assert(calls.open_next == 1 and calls.open_prev == 1 and
  calls.done_next == 1 and calls.done_prev == 1 and
  calls.any_next == 1 and calls.any_prev == 1,
  "palette task-item navigation is miswired")
ui:run_palette_command("next-h1")
ui:run_palette_command("prev-h1")
ui:run_palette_command("next-h2")
ui:run_palette_command("prev-h2")
ui:run_palette_command("next-h3")
ui:run_palette_command("prev-h3")
ui:run_palette_command("next-h4")
ui:run_palette_command("prev-h4")
ui:run_palette_command("next-h5")
ui:run_palette_command("prev-h5")
assert(calls.h1_next == 1 and calls.h1_prev == 1 and
  calls.h2_next == 1 and calls.h2_prev == 1 and
  calls.h3_next == 1 and calls.h3_prev == 1 and
  calls.h4_next == 1 and calls.h4_prev == 1 and
  calls.h5_next == 1 and calls.h5_prev == 1,
  "palette heading-level navigation is miswired")
ui:run_palette_command("next-heading")
ui:run_palette_command("prev-heading")
assert(calls.heading == 0, "palette heading commands are miswired")
ui:run_palette_command("copy-cell")
assert(calls.copy == 2, "palette copy command is miswired")
ui:run_palette_command("copy-cell-fence")
ui:run_palette_command("copy-cell-quote")
ui:run_palette_command("copy-cell-comment")
ui:run_palette_command("copy-cell-bullets")
ui:run_palette_command("copy-cell-output")
assert(calls.cell_fence == 1 and calls.cell_quote == 1 and
  calls.cell_comment == 1 and calls.cell_bullets == 1 and
  calls.cell_output == 1, "palette cell-copy formats are miswired")
ui:run_palette_command("copy-cell-numbered")
ui:run_palette_command("copy-cell-json")
ui:run_palette_command("copy-cell-html-pre")
ui:run_palette_command("copy-cell-inline")
ui:run_palette_command("copy-cell-trimmed")
ui:run_palette_command("copy-line")
ui:run_palette_command("cut-line")
ui:run_palette_command("copy-line-numbered")
ui:run_palette_command("copy-line-quote")
ui:run_palette_command("copy-line-comment")
assert(calls.copy_line == 1 and calls.cut_line == 1 and
  calls.copy_line_numbered == 1 and calls.copy_line_quote == 1 and
  calls.copy_line_comment == 1, "palette line-copy commands are miswired")
assert(calls.cell_numbered == 1 and calls.cell_json == 1 and
  calls.cell_html == 1 and calls.cell_inline == 1 and
  calls.cell_trimmed == 1, "palette extra cell-copy formats are miswired")
notebook:select(2)
notebook.cells[2].cursor = #notebook.cells[2].source + 1
ui:run_palette_command("paste-cell")
assert(notebook.cells[2].source:sub(-6) == "pasted",
  "palette paste command is miswired")
notebook:undo()
ui:run_palette_command("copy-output")
assert(calls.copy_output == 2, "palette copy-output command is miswired")
ui:run_palette_command("copy-md")
ui:run_palette_command("copy-html")
ui:run_palette_command("copy-code")
assert(calls.copy_md == 1 and calls.copy_html == 1 and calls.copy_code == 1,
  "palette notebook-copy commands are miswired")
ui:run_palette_command("copy-nb-path")
ui:run_palette_command("copy-save-dir")
ui:run_palette_command("copy-exports-dir")
assert(calls.copy_nb_path == 1 and calls.copy_save_dir == 1 and
  calls.copy_exports_dir == 1, "palette path-copy commands are miswired")
ui:run_palette_command("open-path")
assert(ui.rename_prompt and ui.rename_prompt.kind == "open-path",
  "palette open-path did not open the prompt")
ui.rename_prompt.value = "notebooks/sample.luanb"
ui:keypressed("return")
assert(calls.open_path_custom == 1 and calls.path == "notebooks/sample.luanb",
  "open-path prompt is miswired")
ui:run_palette_command("save-as")
assert(ui.rename_prompt and ui.rename_prompt.kind == "save-path",
  "palette save-as did not open the prompt")
ui.rename_prompt.value = "notebooks/copy.luanb"
ui:keypressed("return")
assert(calls.save_as == 1 and calls.save_path == "notebooks/copy.luanb",
  "save-as prompt is miswired")
ui:run_palette_command("export-text")
ui:run_palette_command("export-code")
assert(calls.export_text == 1 and calls.export_code == 1,
  "palette text/code export commands are miswired")
ui:run_palette_command("copy-all-outputs")
ui:run_palette_command("export-cell-output")
ui:run_palette_command("export-all-outputs")
ui:run_palette_command("copy-scene-json")
ui:run_palette_command("export-scene-json")
assert(calls.copy_all_outputs == 1 and calls.export_cell_output == 1 and
  calls.export_all_outputs == 1 and calls.copy_scene == 1 and
  calls.export_scene == 1,
  "palette output/scene commands are miswired")
ui:run_palette_command("run-below")
assert(calls.run_below == 2, "palette run-below command is miswired")
ui:run_palette_command("run-above")
assert(calls.run_above == 2, "palette run-above command is miswired")
ui:run_palette_command("run-next")
assert(calls.run_next == 2, "palette run-next command is miswired")
ui:run_palette_command("run-insert")
assert(calls.run_insert == 2, "palette run-insert command is miswired")
ui:run_palette_command("clear-rerun")
assert(calls.clear_rerun == 2, "palette clear-rerun command is miswired")
ui:run_palette_command("restart-clear")
assert(calls.restart_clear == 1, "palette restart-clear command is miswired")
ui:run_palette_command("stop-run-all")
assert(calls.stop_run_all == 1, "palette stop-run-all command is miswired")
ui:run_palette_command("duplicate-notebook")
assert(calls.duplicate_notebook == 1,
  "palette duplicate-notebook command is miswired")
notebook._path = "notebooks/work/current.luanb"
ui:run_palette_command("move-notebook")
assert(ui.rename_prompt and ui.rename_prompt.kind == "move-notebook",
  "palette move-notebook did not open the folder prompt")
ui.rename_prompt.value = "notebooks/other"
ui:keypressed("return")
assert(calls.move_notebook == 1 and calls.move_to == "notebooks/other",
  "move-notebook prompt was miswired")
ui:run_palette_command("rename-title")
assert(ui.rename_prompt and ui.rename_prompt.kind == "title",
  "palette rename-title did not open the title prompt")
ui.rename_prompt.value = "New title"
ui:keypressed("return")
assert(calls.rename_title == 1 and calls.title == "New title",
  "rename-title prompt was miswired")
notebook._path = "notebooks/deep/work.luanb"
ui:run_palette_command("reveal-notebook")
assert(ui.show_tree and app.tree_expanded["notebooks/deep"] == true,
  "reveal-notebook did not expand the active notebook ancestors")
ui.show_tree = false
notebook._path = nil
ui:run_palette_command("clear-cell-output")
assert(calls.clear_output == 2, "palette clear-cell-output is miswired")
ui:run_palette_command("reopen-closed")
assert(calls.reopen == 2, "palette reopen-closed is miswired")
ui:run_palette_command("save-all")
assert(calls.save_all == 2, "palette save-all is miswired")
ui:run_palette_command("restart-all-kernels")
assert(calls.restart_all == 2, "palette restart-all is miswired")
ui:run_palette_command("expand-outputs")
ui:run_palette_command("collapse-outputs")
assert(calls.expand_outputs == 0, "palette output-fold commands are miswired")
ui:run_palette_command("duplicate-cell")
assert(calls.duplicate == 2, "palette duplicate-cell is miswired")
ui:run_palette_command("comment-line")
assert(calls.comment_line == 2, "palette comment-line is miswired")
ui:run_palette_command("word-upper")
ui:run_palette_command("word-lower")
ui:run_palette_command("word-title")
ui:run_palette_command("trim-cell")
ui:run_palette_command("tabs-to-spaces")
assert(calls.upper == 1 and calls.lower == 1 and calls.title_case == 1 and
  calls.trim == 1 and calls.tabs == 1,
  "palette text-transform commands are miswired")
ui:run_palette_command("word-bold")
ui:run_palette_command("word-italic")
ui:run_palette_command("word-code")
ui:run_palette_command("word-strike")
ui:run_palette_command("word-highlight")
ui:run_palette_command("word-duplicate")
ui:run_palette_command("word-delete")
ui:run_palette_command("word-reverse")
ui:run_palette_command("word-move-left")
ui:run_palette_command("word-move-right")
ui:run_palette_command("word-snake")
ui:run_palette_command("word-kebab")
ui:run_palette_command("word-camel")
ui:run_palette_command("word-pascal")
ui:run_palette_command("word-constant")
ui:run_palette_command("word-double-quote")
ui:run_palette_command("word-single-quote")
ui:run_palette_command("word-parentheses")
ui:run_palette_command("word-brackets")
ui:run_palette_command("word-braces")
ui:run_palette_command("next-word-occurrence")
ui:run_palette_command("prev-word-occurrence")
ui:run_palette_command("word-occurrence-count")
ui:run_palette_command("unique-word-count")
ui:run_palette_command("most-frequent-word")
ui:run_palette_command("copy-word")
ui:run_palette_command("cut-word")
ui:run_palette_command("copy-word-json")
ui:run_palette_command("copy-word-code")
ui:run_palette_command("copy-word-quote")
ui:run_palette_command("word-length")
ui:run_palette_command("word-letters")
ui:run_palette_command("word-digits")
ui:run_palette_command("word-uppers")
ui:run_palette_command("word-lowers")
assert(calls.word_length == 1 and calls.word_letters == 1 and
  calls.word_digits == 1 and calls.word_uppers == 1 and
  calls.word_lowers == 1, "palette word-metric commands are miswired")
assert(calls.copy_word == 1 and calls.cut_word == 1 and
  calls.copy_word_json == 1 and calls.copy_word_code == 1 and
  calls.copy_word_quote == 1, "palette word-copy commands are miswired")
assert(calls.occ_next == 1 and calls.occ_prev == 1 and
  calls.occ_count == 1 and calls.unique_words == 1 and
  calls.frequent_word == 1, "palette word-occurrence commands are miswired")
assert(calls.word_dquote == 1 and calls.word_squote == 1 and
  calls.word_parens == 1 and calls.word_brackets == 1 and
  calls.word_braces == 1, "palette word-wrap commands are miswired")
assert(calls.word_snake == 1 and calls.word_kebab == 1 and
  calls.word_camel == 1 and calls.word_pascal == 1 and
  calls.word_constant == 1, "palette word-naming commands are miswired")
assert(calls.word_duplicate == 1 and calls.word_delete == 1 and
  calls.word_reverse == 1 and calls.word_move_left == 1 and
  calls.word_move_right == 1, "palette word-edit commands are miswired")
assert(calls.word_bold == 1 and calls.word_italic == 1 and
  calls.word_code == 1 and calls.word_strike == 1 and
  calls.word_highlight == 1, "palette word-style commands are miswired")
ui:run_palette_command("cell-upper")
ui:run_palette_command("cell-lower")
ui:run_palette_command("cell-title")
ui:run_palette_command("cell-sentence")
ui:run_palette_command("cell-toggle")
ui:run_palette_command("trim-line")
ui:run_palette_command("line-upper")
ui:run_palette_command("line-lower")
ui:run_palette_command("line-title")
ui:run_palette_command("line-sentence")
ui:run_palette_command("line-toggle")
ui:run_palette_command("line-reverse")
ui:run_palette_command("line-sort-words")
ui:run_palette_command("line-sort-words-length")
ui:run_palette_command("line-dedupe-words")
ui:run_palette_command("line-h1")
ui:run_palette_command("line-h2")
ui:run_palette_command("line-h3")
ui:run_palette_command("line-quote")
ui:run_palette_command("line-bullet")
assert(calls.line_h1 == 1 and calls.line_h2 == 1 and calls.line_h3 == 1 and
  calls.line_quote == 1 and calls.line_bullet == 1,
  "palette line-prefix commands are miswired")
ui:run_palette_command("line-h4")
ui:run_palette_command("line-h5")
ui:run_palette_command("line-h6")
ui:run_palette_command("line-rule")
ui:run_palette_command("line-plain")
assert(calls.line_h4 == 1 and calls.line_h5 == 1 and calls.line_h6 == 1 and
  calls.line_rule == 1 and calls.line_plain == 1,
  "palette extra line-prefix commands are miswired")
ui:run_palette_command("line-ordered")
ui:run_palette_command("line-code")
ui:run_palette_command("line-bold")
ui:run_palette_command("line-italic")
ui:run_palette_command("line-strike")
assert(calls.line_ordered == 1 and calls.line_code == 1 and
  calls.line_bold == 1 and calls.line_italic == 1 and
  calls.line_strike == 1, "palette line-style commands are miswired")
assert(calls.line_toggle == 1 and calls.line_reverse == 1 and
  calls.line_sort == 1 and calls.line_sort_length == 1 and
  calls.line_dedupe == 1, "palette line-transform commands are miswired")
assert(calls.trim_line == 1 and calls.line_upper == 1 and
  calls.line_lower == 1 and calls.line_title == 1 and
  calls.line_sentence == 1, "palette line-case commands are miswired")
assert(calls.cell_upper == 1 and calls.cell_lower == 1 and
  calls.cell_title == 1 and calls.cell_sentence == 1 and
  calls.cell_toggle == 1, "palette cell-case commands are miswired")
ui:run_palette_command("sort-lines-asc")
ui:run_palette_command("sort-lines-desc")
ui:run_palette_command("reverse-lines")
ui:run_palette_command("dedupe-lines")
ui:run_palette_command("remove-blank-lines")
assert(calls.sort_asc == 1 and calls.sort_desc == 1 and
  calls.reverse_lines == 1 and calls.dedupe == 1 and calls.blank == 1,
  "palette line-transform commands are miswired")
ui:run_palette_command("indent-cell")
ui:run_palette_command("outdent-cell")
ui:run_palette_command("dedent-cell")
ui:run_palette_command("trim-leading-blanks")
ui:run_palette_command("trim-trailing-blanks")
assert(calls.indent_cell == 0 and calls.dedent == 1 and
  calls.trim_lead == 1 and calls.trim_trail == 1,
  "palette indentation commands are miswired")
ui:run_palette_command("normalize-eol")
ui:run_palette_command("strip-bom")
ui:run_palette_command("ensure-eof-newline")
ui:run_palette_command("remove-eof-newline")
ui:run_palette_command("collapse-blanks")
assert(calls.normalize_eol == 1 and calls.strip_bom == 1 and
  calls.ensure_eof == 1 and calls.remove_eof == 1 and
  calls.collapse_blanks == 1, "palette normalization commands are miswired")
ui:run_palette_command("typography-quotes")
ui:run_palette_command("typography-dashes")
ui:run_palette_command("typography-ellipsis")
ui:run_palette_command("typography-nbsp")
ui:run_palette_command("typography-zero-width")
assert(calls.typo_quotes == 1 and calls.typo_dashes == 1 and
  calls.typo_ellipsis == 1 and calls.typo_nbsp == 1 and
  calls.typo_zero == 1, "palette typography commands are miswired")
ui:run_palette_command("bold")
ui:run_palette_command("italic")
ui:run_palette_command("inline-code")
ui:run_palette_command("highlight")
ui:run_palette_command("strikethrough")
assert(calls.bold == 2 and calls.italic == 2 and calls.inline_code == 2 and
  calls.highlight == 2 and calls.strike == 2,
  "palette Markdown formatting commands are miswired")
ui:run_palette_command("blockquote")
ui:run_palette_command("bullet-list")
ui:run_palette_command("ordered-list")
assert(calls.quote == 2 and calls.bullet == 2 and calls.ordered == 2,
  "palette block formatting commands are miswired")
ui:run_palette_command("cycle-heading")
assert(calls.cycle_heading == 2, "palette cycle-heading is miswired")
ui:run_palette_command("insert-link")
assert(ui.rename_prompt and ui.rename_prompt.kind == "link",
  "palette insert-link did not open the URL prompt")
ui:keypressed("escape")
ui:run_palette_command("line-to-open-task")
ui:run_palette_command("line-to-done-task")
ui:run_palette_command("line-clear-task")
ui:run_palette_command("insert-open-task")
ui:run_palette_command("insert-done-task")
assert(calls.line_open == 1 and calls.line_done == 1 and
  calls.line_clear == 1 and calls.insert_open == 1 and
  calls.insert_done == 1, "palette line-task editing is miswired")
ui:run_palette_command("task-item")
assert(calls.task_item == 1, "palette task-item is miswired")
ui:run_palette_command("check-all-tasks")
ui:run_palette_command("uncheck-all-tasks")
ui:run_palette_command("toggle-all-tasks")
ui:run_palette_command("tasks-to-bullets")
ui:run_palette_command("bullets-to-tasks")
assert(calls.check_all == 1 and calls.uncheck_all == 1 and
  calls.toggle_all == 1 and calls.to_bullets == 1 and calls.to_tasks == 1,
  "palette bulk-task commands are miswired")
ui:run_palette_command("horizontal-rule")
assert(calls.rule == 1, "palette horizontal-rule is miswired")
ui:run_palette_command("code-block")
assert(ui.rename_prompt and ui.rename_prompt.kind == "code-language",
  "palette code-block did not open the language prompt")
ui.rename_prompt.value = "lua"
ui:keypressed("return")
assert(calls.code_block == 1 and calls.code_language == "lua",
  "code-block language prompt is miswired")
ui:run_palette_command("markdown-table")
assert(calls.table == 1, "palette markdown-table is miswired")
ui:run_palette_command("table-row-after")
ui:run_palette_command("table-column-after")
ui:run_palette_command("table-row-delete")
ui:run_palette_command("table-column-delete")
ui:run_palette_command("table-align")
assert(calls.table_insert_row == 1 and calls.table_insert_col == 1 and
  calls.table_delete_row == 1 and calls.table_delete_col == 1 and
  calls.table_align == 1, "palette table-edit commands are miswired")
ui:run_palette_command("table-row-up")
ui:run_palette_command("table-row-down")
ui:run_palette_command("table-row-duplicate")
ui:run_palette_command("table-sort-asc")
ui:run_palette_command("table-sort-desc")
assert(calls.table_move == 0 and calls.table_dup == 1 and
  calls.table_sort_asc == 1 and calls.table_sort_desc == 1,
  "palette table row/move/sort commands are miswired")
ui:run_palette_command("table-column-left")
ui:run_palette_command("table-column-right")
ui:run_palette_command("table-column-duplicate")
ui:run_palette_command("table-delete")
ui:run_palette_command("table-clear-body")
assert(calls.table_move_col == 0 and calls.table_dup_col == 1 and
  calls.table_delete == 1 and calls.table_clear == 1,
  "palette table column/delete/clear commands are miswired")
ui:run_palette_command("table-copy-csv")
ui:run_palette_command("table-copy-tsv")
ui:run_palette_command("table-sort-cols-asc")
ui:run_palette_command("table-sort-cols-desc")
ui:run_palette_command("table-normalize")
assert(calls.table_csv == 1 and calls.table_tsv == 1 and
  calls.table_sort_cols_asc == 1 and calls.table_sort_cols_desc == 1 and
  calls.table_normalize == 1, "palette table utility commands are miswired")
ui:run_palette_command("table-json-rows")
ui:run_palette_command("table-json-objects")
ui:run_palette_command("table-html")
ui:run_palette_command("table-lua")
ui:run_palette_command("table-list")
assert(calls.table_json_rows == 1 and calls.table_json_objs == 1 and
  calls.table_html == 1 and calls.table_lua == 1 and calls.table_list == 1,
  "palette table export commands are miswired")
ui:run_palette_command("table-trim-cells")
ui:run_palette_command("table-fill-headers")
ui:run_palette_command("table-title-headers")
ui:run_palette_command("table-remove-empty-rows")
ui:run_palette_command("table-remove-empty-columns")
assert(calls.table_trim == 1 and calls.table_fill == 1 and
  calls.table_title == 1 and calls.table_remove_rows == 1 and
  calls.table_remove_cols == 1, "palette table cleanup commands are miswired")
ui:run_palette_command("table-row-count")
ui:run_palette_command("table-column-count")
ui:run_palette_command("table-sum")
ui:run_palette_command("table-average")
ui:run_palette_command("table-minmax")
assert(calls.table_row_count == 1 and calls.table_col_count == 1 and
  calls.table_sum == 1 and calls.table_average == 1 and
  calls.table_minmax == 1, "palette table statistics commands are miswired")
ui:run_palette_command("table-nonempty-count")
ui:run_palette_command("table-unique-count")
ui:run_palette_command("table-numeric-count")
ui:run_palette_command("table-median")
ui:run_palette_command("table-mode")
assert(calls.table_nonempty == 1 and calls.table_unique == 1 and
  calls.table_numeric == 1 and calls.table_median == 1 and
  calls.table_mode == 1, "palette column-statistics commands are miswired")
ui:run_palette_command("footnote")
assert(calls.footnote == 1, "palette footnote is miswired")
ui:run_palette_command("callout-note")
ui:run_palette_command("callout-tip")
ui:run_palette_command("callout-important")
ui:run_palette_command("callout-warning")
ui:run_palette_command("callout-caution")
assert(calls.callouts == 5, "palette callout commands are miswired")
ui:run_palette_command("insert-date")
ui:run_palette_command("insert-time")
ui:run_palette_command("insert-timestamp")
ui:run_palette_command("insert-title-heading")
ui:run_palette_command("insert-title-link")
assert(calls.insert_date == 1 and calls.insert_time == 1 and
  calls.insert_timestamp == 1 and calls.insert_title_heading == 1 and
  calls.insert_title_link == 1, "palette context-insert commands are miswired")
ui:run_palette_command("insert-date-utc")
ui:run_palette_command("insert-time-utc")
ui:run_palette_command("insert-timestamp-utc")
ui:run_palette_command("insert-filename")
ui:run_palette_command("insert-cell-number")
assert(calls.insert_date_utc == 1 and calls.insert_time_utc == 1 and
  calls.insert_timestamp_utc == 1 and calls.insert_filename == 1 and
  calls.insert_cell_number == 1, "palette UTC/context commands are miswired")
ui:run_palette_command("insert-notebook-path")
ui:run_palette_command("insert-save-dir")
ui:run_palette_command("insert-exports-dir")
ui:run_palette_command("insert-title-text")
ui:run_palette_command("insert-cell-kind")
ui:run_palette_command("insert-cursor-line")
ui:run_palette_command("insert-cursor-column")
ui:run_palette_command("insert-line-text")
ui:run_palette_command("insert-cell-words")
ui:run_palette_command("insert-cell-lines")
ui:run_palette_command("insert-first-line-word")
ui:run_palette_command("insert-last-line-word")
ui:run_palette_command("insert-line-words")
ui:run_palette_command("insert-line-chars")
ui:run_palette_command("insert-line-nonspace")
ui:run_palette_command("cursor-line-start")
ui:run_palette_command("cursor-line-end")
ui:run_palette_command("cursor-first-nonblank")
ui:run_palette_command("cursor-next-word")
ui:run_palette_command("cursor-prev-word")
ui:run_palette_command("cursor-cell-start")
ui:run_palette_command("cursor-cell-end")
ui:run_palette_command("cursor-next-line")
ui:run_palette_command("cursor-prev-line")
ui:run_palette_command("cursor-next-paragraph")
ui:run_palette_command("paragraph-duplicate")
ui:run_palette_command("paragraph-delete")
ui:run_palette_command("paragraph-reverse")
ui:run_palette_command("paragraph-sort-length")
ui:run_palette_command("paragraph-sort-length-desc")
ui:run_palette_command("paragraph-sort-words")
ui:run_palette_command("paragraph-sort-words-desc")
ui:run_palette_command("paragraph-sort-nocase")
assert(calls.para_sort_len == 1 and calls.para_sort_len_desc == 1 and
  calls.para_sort_words == 1 and calls.para_sort_words_desc == 1 and
  calls.para_sort_nocase == 1, "palette paragraph-sort commands are miswired")
ui:run_palette_command("paragraph-sort")
ui:run_palette_command("paragraph-dedupe")
ui:run_palette_command("paragraph-count")
ui:run_palette_command("paragraph-words")
ui:run_palette_command("paragraph-average")
ui:run_palette_command("longest-paragraph-words")
ui:run_palette_command("longest-paragraph-text")
ui:run_palette_command("copy-paragraph")
ui:run_palette_command("cut-paragraph")
ui:run_palette_command("copy-paragraph-quote")
ui:run_palette_command("copy-paragraph-comment")
ui:run_palette_command("copy-paragraph-bullets")
ui:run_palette_command("copy-paragraph-json")
ui:run_palette_command("copy-paragraph-code")
ui:run_palette_command("copy-paragraph-numbered")
ui:run_palette_command("copy-paragraph-html-pre")
ui:run_palette_command("copy-paragraph-fence")
assert(calls.copy_para_json == 1 and calls.copy_para_code == 1 and
  calls.copy_para_numbered == 1 and calls.copy_para_html == 1 and
  calls.copy_para_fence == 1, "palette paragraph-format copy is miswired")
assert(calls.copy_paragraph == 1 and calls.cut_paragraph == 1 and
  calls.copy_para_quote == 1 and calls.copy_para_comment == 1 and
  calls.copy_para_bullets == 1, "palette paragraph-copy commands are miswired")
assert(calls.para_count == 1 and calls.para_words == 1 and
  calls.para_average == 1 and calls.para_longest_words == 1 and
  calls.para_longest_text == 1, "palette paragraph-metric commands are miswired")
ui:run_palette_command("paragraph-up")
ui:run_palette_command("paragraph-down")
ui:run_palette_command("paragraph-merge-next")
ui:run_palette_command("paragraph-merge-prev")
ui:run_palette_command("paragraph-merge-all")
ui:run_palette_command("paragraph-note")
ui:run_palette_command("paragraph-tip")
ui:run_palette_command("paragraph-important")
ui:run_palette_command("paragraph-warning")
ui:run_palette_command("paragraph-caution")
assert(calls.para_note == 1 and calls.para_tip == 1 and
  calls.para_important == 1 and calls.para_warning == 1 and
  calls.para_caution == 1, "palette paragraph-callout commands are miswired")
ui:run_palette_command("section-upper")
ui:run_palette_command("section-lower")
ui:run_palette_command("section-title")
ui:run_palette_command("section-sentence")
ui:run_palette_command("section-toggle")
ui:run_palette_command("section-bold")
ui:run_palette_command("section-italic")
ui:run_palette_command("section-code")
ui:run_palette_command("section-strike")
ui:run_palette_command("section-highlight")
ui:run_palette_command("section-note")
ui:run_palette_command("section-tip")
ui:run_palette_command("section-important")
ui:run_palette_command("section-warning")
ui:run_palette_command("section-caution")
assert(calls.section_note == 1 and calls.section_tip == 1 and
  calls.section_important == 1 and calls.section_warning == 1 and
  calls.section_caution == 1, "palette section-callout commands are miswired")
ui:run_palette_command("section-quote")
ui:run_palette_command("section-bullets")
ui:run_palette_command("section-ordered")
ui:run_palette_command("section-tasks")
ui:run_palette_command("section-plain")
assert(calls.section_quote == 1 and calls.section_bullets == 1 and
  calls.section_ordered == 1 and calls.section_tasks == 1 and
  calls.section_plain == 1, "palette section-prefix commands are miswired")
assert(calls.section_bold == 1 and calls.section_italic == 1 and
  calls.section_code == 1 and calls.section_strike == 1 and
  calls.section_highlight == 1, "palette section-style commands are miswired")
assert(calls.section_upper == 1 and calls.section_lower == 1 and
  calls.section_title == 1 and calls.section_sentence == 1 and
  calls.section_toggle == 1, "palette section-case commands are miswired")
ui:run_palette_command("section-parent")
ui:run_palette_command("section-next-sibling")
ui:run_palette_command("section-prev-sibling")
ui:run_palette_command("section-first-child")
ui:run_palette_command("section-last-child")
assert(calls.section_parent == 1 and calls.section_next_sibling == 1 and
  calls.section_prev_sibling == 1 and calls.section_first_child == 1 and
  calls.section_last_child == 1, "palette section relations are miswired")
ui:run_palette_command("section-start")
ui:run_palette_command("section-end")
ui:run_palette_command("section-body-capitalize-sentences")
ui:run_palette_command("section-body-add-period")
ui:run_palette_command("section-body-remove-space-before-punctuation")
ui:run_palette_command("section-body-fix-space-after-sentence")
ui:run_palette_command("section-body-trim-line-ends")
assert(calls.section_body_capitalize == 1 and calls.section_body_add_period == 1 and
  calls.section_body_space_before_punct == 1 and
  calls.section_body_space_after_sentence == 1 and
  calls.section_body_trim_line_ends == 1,
  "palette section-body-text cleanup commands are miswired")
ui:run_palette_command("section-body-first-blank-line")
ui:run_palette_command("section-body-last-blank-line")
ui:run_palette_command("section-body-first-indented-line")
ui:run_palette_command("section-body-first-trailing-line")
ui:run_palette_command("section-body-first-tab-line")
assert(calls.section_body_first_blank_line == 1 and
  calls.section_body_last_blank_line == 1 and
  calls.section_body_first_indented_line == 1 and
  calls.section_body_first_trailing_line == 1 and
  calls.section_body_first_tab_line == 1,
  "palette section-body-special lines are miswired")
ui:run_palette_command("section-body-blank-percentage")
ui:run_palette_command("section-body-nonblank-percentage")
ui:run_palette_command("section-body-indented-percentage")
ui:run_palette_command("section-body-trailing-percentage")
ui:run_palette_command("section-body-tabs-percentage")
assert(calls.section_body_blank_pct == 1 and
  calls.section_body_nonblank_pct == 1 and
  calls.section_body_indented_pct == 1 and
  calls.section_body_trailing_pct == 1 and
  calls.section_body_tabs_pct == 1,
  "palette section-body-line percentages are miswired")
ui:run_palette_command("section-body-trim-leading-blanks")
ui:run_palette_command("section-body-collapse-blanks")
ui:run_palette_command("section-body-remove-blanks")
ui:run_palette_command("section-body-blank-after-heading")
ui:run_palette_command("section-body-unblank-after-heading")
assert(calls.section_body_trim_leading_blanks == 1 and
  calls.section_body_collapse_blanks == 1 and
  calls.section_body_remove_blanks == 1 and
  calls.section_body_blank_after_heading == 1 and
  calls.section_body_unblank_after_heading == 1,
  "palette section-body-blank commands are miswired")
ui:run_palette_command("section-body-indent")
ui:run_palette_command("section-body-outdent")
ui:run_palette_command("section-body-trim-trailing")
ui:run_palette_command("section-body-trim-leading")
ui:run_palette_command("section-body-expand-tabs")
assert(calls.section_body_indent == 1 and calls.section_body_outdent == 1 and
  calls.section_body_trim_trailing == 1 and calls.section_body_trim_leading == 1 and
  calls.section_body_expand_tabs == 1,
  "palette section-body-indent commands are miswired")
ui:run_palette_command("section-body-first-line-indent")
ui:run_palette_command("section-body-last-line-indent")
ui:run_palette_command("section-body-shortest-line-indent")
ui:run_palette_command("section-body-longest-line-indent")
ui:run_palette_command("section-body-average-line-indent")
assert(calls.section_body_first_line_indent == 1 and
  calls.section_body_last_line_indent == 1 and
  calls.section_body_short_line_indent == 1 and
  calls.section_body_long_line_indent == 1 and
  calls.section_body_avg_line_indent == 1,
  "palette section-body-indent metrics are miswired")
ui:run_palette_command("section-body-insert-overview-csv")
ui:run_palette_command("section-body-insert-line-csv")
ui:run_palette_command("section-body-insert-vocabulary-csv")
ui:run_palette_command("section-body-insert-sentence-csv")
ui:run_palette_command("section-body-insert-paragraph-csv")
assert(calls.section_body_ins_overview_csv == 1 and
  calls.section_body_ins_line_csv == 1 and
  calls.section_body_ins_vocab_csv == 1 and
  calls.section_body_ins_sentence_csv == 1 and
  calls.section_body_ins_paragraph_csv == 1,
  "palette section-body summary CSV insertions are miswired")
ui:run_palette_command("section-body-insert-overview-tsv")
ui:run_palette_command("section-body-insert-line-tsv")
ui:run_palette_command("section-body-insert-vocabulary-tsv")
ui:run_palette_command("section-body-insert-sentence-tsv")
ui:run_palette_command("section-body-insert-paragraph-tsv")
assert(calls.section_body_ins_overview_tsv == 1 and
  calls.section_body_ins_line_tsv == 1 and
  calls.section_body_ins_vocab_tsv == 1 and
  calls.section_body_ins_sentence_tsv == 1 and
  calls.section_body_ins_paragraph_tsv == 1,
  "palette section-body summary TSV insertions are miswired")
ui:run_palette_command("section-body-keep-one-line-paragraphs")
ui:run_palette_command("section-body-keep-two-line-paragraphs")
ui:run_palette_command("section-body-keep-three-to-five-line-paragraphs")
ui:run_palette_command("section-body-keep-six-to-ten-line-paragraphs")
ui:run_palette_command("section-body-keep-eleven-plus-line-paragraphs")
assert(calls.section_body_keep_one_line_paragraphs == 1 and
  calls.section_body_keep_two_line_paragraphs == 1 and
  calls.section_body_keep_three_five_line_paragraphs == 1 and
  calls.section_body_keep_six_ten_line_paragraphs == 1 and
  calls.section_body_keep_eleven_plus_line_paragraphs == 1,
  "palette section-body paragraph line keeps are miswired")
ui:run_palette_command("section-body-remove-one-line-paragraphs")
ui:run_palette_command("section-body-remove-two-line-paragraphs")
ui:run_palette_command("section-body-remove-three-to-five-line-paragraphs")
ui:run_palette_command("section-body-remove-six-to-ten-line-paragraphs")
ui:run_palette_command("section-body-remove-eleven-plus-line-paragraphs")
assert(calls.section_body_remove_one_line_paragraphs == 1 and
  calls.section_body_remove_two_line_paragraphs == 1 and
  calls.section_body_remove_three_five_line_paragraphs == 1 and
  calls.section_body_remove_six_ten_line_paragraphs == 1 and
  calls.section_body_remove_eleven_plus_line_paragraphs == 1,
  "palette section-body paragraph line removals are miswired")
ui:run_palette_command("section-body-insert-one-line-paragraphs")
ui:run_palette_command("section-body-insert-two-line-paragraphs")
ui:run_palette_command("section-body-insert-three-to-five-line-paragraphs")
ui:run_palette_command("section-body-insert-six-to-ten-line-paragraphs")
ui:run_palette_command("section-body-insert-eleven-plus-line-paragraphs")
assert(calls.section_body_insert_one_line_paragraphs == 1 and
  calls.section_body_insert_two_line_paragraphs == 1 and
  calls.section_body_insert_three_five_line_paragraphs == 1 and
  calls.section_body_insert_six_ten_line_paragraphs == 1 and
  calls.section_body_insert_eleven_plus_line_paragraphs == 1,
  "palette section-body paragraph line insertions are miswired")
ui:run_palette_command("section-body-1-10-word-paragraph-percentage")
ui:run_palette_command("section-body-11-25-word-paragraph-percentage")
ui:run_palette_command("section-body-26-50-word-paragraph-percentage")
ui:run_palette_command("section-body-51-100-word-paragraph-percentage")
ui:run_palette_command("section-body-101-plus-word-paragraph-percentage")
assert(calls.section_body_paragraph_pct_1_10_words == 1 and
  calls.section_body_paragraph_pct_11_25_words == 1 and
  calls.section_body_paragraph_pct_26_50_words == 1 and
  calls.section_body_paragraph_pct_51_100_words == 1 and
  calls.section_body_paragraph_pct_101_plus_words == 1,
  "palette section-body paragraph word band percentages are miswired")
ui:run_palette_command("section-body-1-10-word-paragraph-count")
ui:run_palette_command("section-body-11-25-word-paragraph-count")
ui:run_palette_command("section-body-26-50-word-paragraph-count")
ui:run_palette_command("section-body-51-100-word-paragraph-count")
ui:run_palette_command("section-body-101-plus-word-paragraph-count")
assert(calls.section_body_paragraph_count_1_10_words == 1 and
  calls.section_body_paragraph_count_11_25_words == 1 and
  calls.section_body_paragraph_count_26_50_words == 1 and
  calls.section_body_paragraph_count_51_100_words == 1 and
  calls.section_body_paragraph_count_101_plus_words == 1,
  "palette section-body paragraph word band counts are miswired")
ui:run_palette_command("section-body-keep-1-10-word-paragraphs")
ui:run_palette_command("section-body-keep-11-25-word-paragraphs")
ui:run_palette_command("section-body-keep-26-50-word-paragraphs")
ui:run_palette_command("section-body-keep-51-100-word-paragraphs")
ui:run_palette_command("section-body-keep-101-plus-word-paragraphs")
assert(calls.section_body_keep_paragraphs_1_10_words == 1 and
  calls.section_body_keep_paragraphs_11_25_words == 1 and
  calls.section_body_keep_paragraphs_26_50_words == 1 and
  calls.section_body_keep_paragraphs_51_100_words == 1 and
  calls.section_body_keep_paragraphs_101_plus_words == 1,
  "palette section-body paragraph word band keeps are miswired")
ui:run_palette_command("section-body-remove-1-10-word-paragraphs")
ui:run_palette_command("section-body-remove-11-25-word-paragraphs")
ui:run_palette_command("section-body-remove-26-50-word-paragraphs")
ui:run_palette_command("section-body-remove-51-100-word-paragraphs")
ui:run_palette_command("section-body-remove-101-plus-word-paragraphs")
assert(calls.section_body_remove_paragraphs_1_10_words == 1 and
  calls.section_body_remove_paragraphs_11_25_words == 1 and
  calls.section_body_remove_paragraphs_26_50_words == 1 and
  calls.section_body_remove_paragraphs_51_100_words == 1 and
  calls.section_body_remove_paragraphs_101_plus_words == 1,
  "palette section-body paragraph word band removals are miswired")
ui:run_palette_command("section-body-insert-1-10-word-paragraphs")
ui:run_palette_command("section-body-insert-11-25-word-paragraphs")
ui:run_palette_command("section-body-insert-26-50-word-paragraphs")
ui:run_palette_command("section-body-insert-51-100-word-paragraphs")
ui:run_palette_command("section-body-insert-101-plus-word-paragraphs")
assert(calls.section_body_insert_paragraphs_1_10_words == 1 and
  calls.section_body_insert_paragraphs_11_25_words == 1 and
  calls.section_body_insert_paragraphs_26_50_words == 1 and
  calls.section_body_insert_paragraphs_51_100_words == 1 and
  calls.section_body_insert_paragraphs_101_plus_words == 1,
  "palette section-body paragraph word band insertions are miswired")
ui:run_palette_command("section-body-keep-one-sentence-paragraphs")
ui:run_palette_command("section-body-keep-two-sentence-paragraphs")
ui:run_palette_command("section-body-keep-three-to-five-sentence-paragraphs")
ui:run_palette_command("section-body-keep-six-to-ten-sentence-paragraphs")
ui:run_palette_command("section-body-keep-eleven-plus-sentence-paragraphs")
assert(calls.section_body_keep_one_sentence_paragraphs == 1 and
  calls.section_body_keep_two_sentence_paragraphs == 1 and
  calls.section_body_keep_three_five_sentence_paragraphs == 1 and
  calls.section_body_keep_six_ten_sentence_paragraphs == 1 and
  calls.section_body_keep_eleven_plus_sentence_paragraphs == 1,
  "palette section-body paragraph sentence band keeps are miswired")
ui:run_palette_command("section-body-remove-one-sentence-paragraphs")
ui:run_palette_command("section-body-remove-two-sentence-paragraphs")
ui:run_palette_command("section-body-remove-three-to-five-sentence-paragraphs")
ui:run_palette_command("section-body-remove-six-to-ten-sentence-paragraphs")
ui:run_palette_command("section-body-remove-eleven-plus-sentence-paragraphs")
assert(calls.section_body_remove_one_sentence_paragraphs == 1 and
  calls.section_body_remove_two_sentence_paragraphs == 1 and
  calls.section_body_remove_three_five_sentence_paragraphs == 1 and
  calls.section_body_remove_six_ten_sentence_paragraphs == 1 and
  calls.section_body_remove_eleven_plus_sentence_paragraphs == 1,
  "palette section-body paragraph sentence band removals are miswired")
ui:run_palette_command("section-body-one-sentence-paragraph-percentage")
ui:run_palette_command("section-body-two-sentence-paragraph-percentage")
ui:run_palette_command("section-body-three-to-five-sentence-paragraph-percentage")
ui:run_palette_command("section-body-six-to-ten-sentence-paragraph-percentage")
ui:run_palette_command("section-body-eleven-plus-sentence-paragraph-percentage")
assert(calls.section_body_one_sentence_paragraph_pct == 1 and
  calls.section_body_two_sentence_paragraph_pct == 1 and
  calls.section_body_three_five_sentence_paragraph_pct == 1 and
  calls.section_body_six_ten_sentence_paragraph_pct == 1 and
  calls.section_body_eleven_plus_sentence_paragraph_pct == 1,
  "palette section-body paragraph sentence band percentages are miswired")
ui:run_palette_command("section-body-one-sentence-paragraph-count")
ui:run_palette_command("section-body-two-sentence-paragraph-count")
ui:run_palette_command("section-body-three-to-five-sentence-paragraph-count")
ui:run_palette_command("section-body-six-to-ten-sentence-paragraph-count")
ui:run_palette_command("section-body-eleven-plus-sentence-paragraph-count")
assert(calls.section_body_one_sentence_paragraph_count == 1 and
  calls.section_body_two_sentence_paragraph_count == 1 and
  calls.section_body_three_five_sentence_paragraph_count == 1 and
  calls.section_body_six_ten_sentence_paragraph_count == 1 and
  calls.section_body_eleven_plus_sentence_paragraph_count == 1,
  "palette section-body paragraph sentence band counts are miswired")
ui:run_palette_command("section-body-insert-one-sentence-paragraphs")
ui:run_palette_command("section-body-insert-two-sentence-paragraphs")
ui:run_palette_command("section-body-insert-three-to-five-sentence-paragraphs")
ui:run_palette_command("section-body-insert-six-to-ten-sentence-paragraphs")
ui:run_palette_command("section-body-insert-eleven-plus-sentence-paragraphs")
assert(calls.section_body_insert_one_sentence_paragraphs == 1 and
  calls.section_body_insert_two_sentence_paragraphs == 1 and
  calls.section_body_insert_three_five_sentence_paragraphs == 1 and
  calls.section_body_insert_six_ten_sentence_paragraphs == 1 and
  calls.section_body_insert_eleven_plus_sentence_paragraphs == 1,
  "palette section-body paragraph sentence band insertions are miswired")
ui:run_palette_command("section-body-keep-up-to-80-char-paragraphs")
ui:run_palette_command("section-body-keep-81-200-char-paragraphs")
ui:run_palette_command("section-body-keep-201-500-char-paragraphs")
ui:run_palette_command("section-body-keep-501-1000-char-paragraphs")
ui:run_palette_command("section-body-keep-over-1000-char-paragraphs")
assert(calls.section_body_keep_up_to_80_char_paragraphs == 1 and
  calls.section_body_keep_81_200_char_paragraphs == 1 and
  calls.section_body_keep_201_500_char_paragraphs == 1 and
  calls.section_body_keep_501_1000_char_paragraphs == 1 and
  calls.section_body_keep_over_1000_char_paragraphs == 1,
  "palette section-body paragraph length band keeps are miswired")
ui:run_palette_command("section-body-remove-up-to-80-char-paragraphs")
ui:run_palette_command("section-body-remove-81-200-char-paragraphs")
ui:run_palette_command("section-body-remove-201-500-char-paragraphs")
ui:run_palette_command("section-body-remove-501-1000-char-paragraphs")
ui:run_palette_command("section-body-remove-over-1000-char-paragraphs")
assert(calls.section_body_remove_up_to_80_char_paragraphs == 1 and
  calls.section_body_remove_81_200_char_paragraphs == 1 and
  calls.section_body_remove_201_500_char_paragraphs == 1 and
  calls.section_body_remove_501_1000_char_paragraphs == 1 and
  calls.section_body_remove_over_1000_char_paragraphs == 1,
  "palette section-body paragraph length band removals are miswired")
ui:run_palette_command("section-body-up-to-80-char-paragraph-percentage")
ui:run_palette_command("section-body-81-200-char-paragraph-percentage")
ui:run_palette_command("section-body-201-500-char-paragraph-percentage")
ui:run_palette_command("section-body-501-1000-char-paragraph-percentage")
ui:run_palette_command("section-body-over-1000-char-paragraph-percentage")
assert(calls.section_body_up_to_80_char_paragraph_pct == 1 and
  calls.section_body_81_200_char_paragraph_pct == 1 and
  calls.section_body_201_500_char_paragraph_pct == 1 and
  calls.section_body_501_1000_char_paragraph_pct == 1 and
  calls.section_body_over_1000_char_paragraph_pct == 1,
  "palette section-body paragraph length band percentages are miswired")
ui:run_palette_command("section-body-up-to-80-char-paragraph-count")
ui:run_palette_command("section-body-81-200-char-paragraph-count")
ui:run_palette_command("section-body-201-500-char-paragraph-count")
ui:run_palette_command("section-body-501-1000-char-paragraph-count")
ui:run_palette_command("section-body-over-1000-char-paragraph-count")
assert(calls.section_body_up_to_80_char_paragraph_count == 1 and
  calls.section_body_81_200_char_paragraph_count == 1 and
  calls.section_body_201_500_char_paragraph_count == 1 and
  calls.section_body_501_1000_char_paragraph_count == 1 and
  calls.section_body_over_1000_char_paragraph_count == 1,
  "palette section-body paragraph length band counts are miswired")
ui:run_palette_command("section-body-insert-up-to-80-char-paragraphs")
ui:run_palette_command("section-body-insert-81-200-char-paragraphs")
ui:run_palette_command("section-body-insert-201-500-char-paragraphs")
ui:run_palette_command("section-body-insert-501-1000-char-paragraphs")
ui:run_palette_command("section-body-insert-over-1000-char-paragraphs")
assert(calls.section_body_insert_up_to_80_char_paragraphs == 1 and
  calls.section_body_insert_81_200_char_paragraphs == 1 and
  calls.section_body_insert_201_500_char_paragraphs == 1 and
  calls.section_body_insert_501_1000_char_paragraphs == 1 and
  calls.section_body_insert_over_1000_char_paragraphs == 1,
  "palette section-body paragraph length band insertions are miswired")
ui:run_palette_command("section-body-copy-up-to-80-char-paragraphs")
ui:run_palette_command("section-body-copy-81-200-char-paragraphs")
ui:run_palette_command("section-body-copy-201-500-char-paragraphs")
ui:run_palette_command("section-body-copy-501-1000-char-paragraphs")
ui:run_palette_command("section-body-copy-over-1000-char-paragraphs")
assert(calls.section_body_copy_up_to_80_char_paragraphs == 1 and
  calls.section_body_copy_81_200_char_paragraphs == 1 and
  calls.section_body_copy_201_500_char_paragraphs == 1 and
  calls.section_body_copy_501_1000_char_paragraphs == 1 and
  calls.section_body_copy_over_1000_char_paragraphs == 1,
  "palette section-body paragraph length band copies are miswired")
ui:run_palette_command("section-body-copy-one-sentence-paragraphs")
ui:run_palette_command("section-body-copy-two-sentence-paragraphs")
ui:run_palette_command("section-body-copy-three-to-five-sentence-paragraphs")
ui:run_palette_command("section-body-copy-six-to-ten-sentence-paragraphs")
ui:run_palette_command("section-body-copy-eleven-plus-sentence-paragraphs")
assert(calls.section_body_copy_one_sentence_paragraphs == 1 and
  calls.section_body_copy_two_sentence_paragraphs == 1 and
  calls.section_body_copy_three_five_sentence_paragraphs == 1 and
  calls.section_body_copy_six_ten_sentence_paragraphs == 1 and
  calls.section_body_copy_eleven_plus_sentence_paragraphs == 1,
  "palette section-body paragraph sentence band copies are miswired")
ui:run_palette_command("section-body-copy-1-10-word-paragraphs")
ui:run_palette_command("section-body-copy-11-25-word-paragraphs")
ui:run_palette_command("section-body-copy-26-50-word-paragraphs")
ui:run_palette_command("section-body-copy-51-100-word-paragraphs")
ui:run_palette_command("section-body-copy-101-plus-word-paragraphs")
assert(calls.section_body_copy_paragraphs_1_10_words == 1 and
  calls.section_body_copy_paragraphs_11_25_words == 1 and
  calls.section_body_copy_paragraphs_26_50_words == 1 and
  calls.section_body_copy_paragraphs_51_100_words == 1 and
  calls.section_body_copy_paragraphs_101_plus_words == 1,
  "palette section-body paragraph word band copies are miswired")
ui:run_palette_command("section-body-copy-one-line-paragraphs")
ui:run_palette_command("section-body-copy-two-line-paragraphs")
ui:run_palette_command("section-body-copy-three-to-five-line-paragraphs")
ui:run_palette_command("section-body-copy-six-to-ten-line-paragraphs")
ui:run_palette_command("section-body-copy-eleven-plus-line-paragraphs")
assert(calls.section_body_copy_one_line_paragraphs == 1 and
  calls.section_body_copy_two_line_paragraphs == 1 and
  calls.section_body_copy_three_five_line_paragraphs == 1 and
  calls.section_body_copy_six_ten_line_paragraphs == 1 and
  calls.section_body_copy_eleven_plus_line_paragraphs == 1,
  "palette section-body paragraph line copies are miswired")
ui:run_palette_command("section-body-one-line-paragraph-percentage")
ui:run_palette_command("section-body-two-line-paragraph-percentage")
ui:run_palette_command("section-body-three-to-five-line-paragraph-percentage")
ui:run_palette_command("section-body-six-to-ten-line-paragraph-percentage")
ui:run_palette_command("section-body-eleven-plus-line-paragraph-percentage")
assert(calls.section_body_one_line_paragraph_percentage == 1 and
  calls.section_body_two_line_paragraph_percentage == 1 and
  calls.section_body_three_five_line_paragraph_percentage == 1 and
  calls.section_body_six_ten_line_paragraph_percentage == 1 and
  calls.section_body_eleven_plus_line_paragraph_percentage == 1,
  "palette section-body paragraph line percentages are miswired")
ui:run_palette_command("section-body-one-line-paragraph-count")
ui:run_palette_command("section-body-two-line-paragraph-count")
ui:run_palette_command("section-body-three-to-five-line-paragraph-count")
ui:run_palette_command("section-body-six-to-ten-line-paragraph-count")
ui:run_palette_command("section-body-eleven-plus-line-paragraph-count")
assert(calls.section_body_one_line_paragraph_count == 1 and
  calls.section_body_two_line_paragraph_count == 1 and
  calls.section_body_three_five_line_paragraph_count == 1 and
  calls.section_body_six_ten_line_paragraph_count == 1 and
  calls.section_body_eleven_plus_line_paragraph_count == 1,
  "palette section-body paragraph line count metrics are miswired")
ui:run_palette_command("section-body-insert-1-2-words")
ui:run_palette_command("section-body-insert-3-4-words")
ui:run_palette_command("section-body-insert-5-6-words")
ui:run_palette_command("section-body-insert-7-10-words")
ui:run_palette_command("section-body-insert-11-plus-words")
assert(calls.section_body_insert_1_2_words == 1 and
  calls.section_body_insert_3_4_words == 1 and
  calls.section_body_insert_5_6_words == 1 and
  calls.section_body_insert_7_10_words == 1 and
  calls.section_body_insert_11_plus_words == 1,
  "palette section-body ranged word insertions are miswired")
ui:run_palette_command("section-body-copy-1-2-words")
ui:run_palette_command("section-body-copy-3-4-words")
ui:run_palette_command("section-body-copy-5-6-words")
ui:run_palette_command("section-body-copy-7-10-words")
ui:run_palette_command("section-body-copy-11-plus-words")
assert(calls.section_body_copy_1_2_words == 1 and
  calls.section_body_copy_3_4_words == 1 and
  calls.section_body_copy_5_6_words == 1 and
  calls.section_body_copy_7_10_words == 1 and
  calls.section_body_copy_11_plus_words == 1,
  "palette section-body ranged word copies are miswired")
ui:run_palette_command("section-body-word-length-tiny-count")
ui:run_palette_command("section-body-word-length-small-count")
ui:run_palette_command("section-body-word-length-medium-count")
ui:run_palette_command("section-body-word-length-long-count")
ui:run_palette_command("section-body-word-length-huge-count")
assert(calls.section_body_word_length_tiny_count == 1 and
  calls.section_body_word_length_small_count == 1 and
  calls.section_body_word_length_medium_count == 1 and
  calls.section_body_word_length_long_count == 1 and
  calls.section_body_word_length_huge_count == 1,
  "palette section-body word length counts are miswired")
ui:run_palette_command("section-body-word-length-tiny-percentage")
ui:run_palette_command("section-body-word-length-small-percentage")
ui:run_palette_command("section-body-word-length-medium-percentage")
ui:run_palette_command("section-body-word-length-long-percentage")
ui:run_palette_command("section-body-word-length-huge-percentage")
assert(calls.section_body_word_length_tiny_pct == 1 and
  calls.section_body_word_length_small_pct == 1 and
  calls.section_body_word_length_medium_pct == 1 and
  calls.section_body_word_length_long_pct == 1 and
  calls.section_body_word_length_huge_pct == 1,
  "palette section-body word length percentages are miswired")
ui:run_palette_command("section-body-insert-short-words")
ui:run_palette_command("section-body-insert-medium-words")
ui:run_palette_command("section-body-insert-long-words")
ui:run_palette_command("section-body-insert-very-long-words")
ui:run_palette_command("section-body-insert-huge-words")
assert(calls.section_body_insert_short_words == 1 and
  calls.section_body_insert_medium_words == 1 and
  calls.section_body_insert_long_words == 1 and
  calls.section_body_insert_very_long_words == 1 and
  calls.section_body_insert_huge_words == 1,
  "palette section-body word length insertions are miswired")
ui:run_palette_command("section-body-copy-short-words")
ui:run_palette_command("section-body-copy-medium-words")
ui:run_palette_command("section-body-copy-long-words")
ui:run_palette_command("section-body-copy-very-long-words")
ui:run_palette_command("section-body-copy-huge-words")
assert(calls.section_body_copy_short_words == 1 and
  calls.section_body_copy_medium_words == 1 and
  calls.section_body_copy_long_words == 1 and
  calls.section_body_copy_very_long_words == 1 and
  calls.section_body_copy_huge_words == 1,
  "palette section-body word length copies are miswired")
ui:run_palette_command("section-body-keep-short-lines")
ui:run_palette_command("section-body-keep-medium-lines")
ui:run_palette_command("section-body-keep-long-lines")
ui:run_palette_command("section-body-keep-very-long-lines")
ui:run_palette_command("section-body-keep-huge-lines")
assert(calls.section_body_keep_short_lines == 1 and
  calls.section_body_keep_medium_lines == 1 and
  calls.section_body_keep_long_lines == 1 and
  calls.section_body_keep_very_long_lines == 1 and
  calls.section_body_keep_huge_lines == 1,
  "palette section-body line length keeps are miswired")
ui:run_palette_command("section-body-remove-short-lines")
ui:run_palette_command("section-body-remove-medium-lines")
ui:run_palette_command("section-body-remove-long-lines")
ui:run_palette_command("section-body-remove-very-long-lines")
ui:run_palette_command("section-body-remove-huge-lines")
assert(calls.section_body_remove_short_lines == 1 and
  calls.section_body_remove_medium_lines == 1 and
  calls.section_body_remove_long_lines == 1 and
  calls.section_body_remove_very_long_lines == 1 and
  calls.section_body_remove_huge_lines == 1,
  "palette section-body line length removals are miswired")
ui:run_palette_command("section-body-insert-short-lines")
ui:run_palette_command("section-body-insert-medium-lines")
ui:run_palette_command("section-body-insert-long-lines")
ui:run_palette_command("section-body-insert-very-long-lines")
ui:run_palette_command("section-body-insert-huge-lines")
assert(calls.section_body_insert_short_lines == 1 and
  calls.section_body_insert_medium_lines == 1 and
  calls.section_body_insert_long_lines == 1 and
  calls.section_body_insert_very_long_lines == 1 and
  calls.section_body_insert_huge_lines == 1,
  "palette section-body line length insertions are miswired")
ui:run_palette_command("section-body-keep-1-3-word-lines")
ui:run_palette_command("section-body-keep-4-6-word-lines")
ui:run_palette_command("section-body-keep-7-10-word-lines")
ui:run_palette_command("section-body-keep-11-15-word-lines")
ui:run_palette_command("section-body-keep-16-plus-word-lines")
assert(calls.section_body_keep_lines_1_3_words == 1 and
  calls.section_body_keep_lines_4_6_words == 1 and
  calls.section_body_keep_lines_7_10_words == 1 and
  calls.section_body_keep_lines_11_15_words == 1 and
  calls.section_body_keep_lines_16_plus_words == 1,
  "palette section-body line word band keeps are miswired")
ui:run_palette_command("section-body-keep-1-2-char-words")
ui:run_palette_command("section-body-keep-3-4-char-words")
ui:run_palette_command("section-body-keep-5-6-char-words")
ui:run_palette_command("section-body-keep-7-10-char-words")
ui:run_palette_command("section-body-keep-11-plus-char-words")
assert(calls.section_body_keep_1_2_char_words == 1 and
  calls.section_body_keep_3_4_char_words == 1 and
  calls.section_body_keep_5_6_char_words == 1 and
  calls.section_body_keep_7_10_char_words == 1 and
  calls.section_body_keep_11_plus_char_words == 1,
  "palette section-body word length band keeps are miswired")
ui:run_palette_command("section-body-remove-1-2-char-words")
ui:run_palette_command("section-body-remove-3-4-char-words")
ui:run_palette_command("section-body-remove-5-6-char-words")
ui:run_palette_command("section-body-remove-7-10-char-words")
ui:run_palette_command("section-body-remove-11-plus-char-words")
assert(calls.section_body_remove_1_2_char_words == 1 and
  calls.section_body_remove_3_4_char_words == 1 and
  calls.section_body_remove_5_6_char_words == 1 and
  calls.section_body_remove_7_10_char_words == 1 and
  calls.section_body_remove_11_plus_char_words == 1,
  "palette section-body word length band removals are miswired")
ui:run_palette_command("section-body-remove-1-3-word-lines")
ui:run_palette_command("section-body-remove-4-6-word-lines")
ui:run_palette_command("section-body-remove-7-10-word-lines")
ui:run_palette_command("section-body-remove-11-15-word-lines")
ui:run_palette_command("section-body-remove-16-plus-word-lines")
assert(calls.section_body_remove_lines_1_3_words == 1 and
  calls.section_body_remove_lines_4_6_words == 1 and
  calls.section_body_remove_lines_7_10_words == 1 and
  calls.section_body_remove_lines_11_15_words == 1 and
  calls.section_body_remove_lines_16_plus_words == 1,
  "palette section-body line word band removals are miswired")
ui:run_palette_command("section-body-1-3-word-line-percentage")
ui:run_palette_command("section-body-4-6-word-line-percentage")
ui:run_palette_command("section-body-7-10-word-line-percentage")
ui:run_palette_command("section-body-11-15-word-line-percentage")
ui:run_palette_command("section-body-16-plus-word-line-percentage")
assert(calls.section_body_line_pct_1_3_words == 1 and
  calls.section_body_line_pct_4_6_words == 1 and
  calls.section_body_line_pct_7_10_words == 1 and
  calls.section_body_line_pct_11_15_words == 1 and
  calls.section_body_line_pct_16_plus_words == 1,
  "palette section-body line word band percentages are miswired")
ui:run_palette_command("section-body-1-3-word-line-count")
ui:run_palette_command("section-body-4-6-word-line-count")
ui:run_palette_command("section-body-7-10-word-line-count")
ui:run_palette_command("section-body-11-15-word-line-count")
ui:run_palette_command("section-body-16-plus-word-line-count")
assert(calls.section_body_line_count_1_3_words == 1 and
  calls.section_body_line_count_4_6_words == 1 and
  calls.section_body_line_count_7_10_words == 1 and
  calls.section_body_line_count_11_15_words == 1 and
  calls.section_body_line_count_16_plus_words == 1,
  "palette section-body line word band counts are miswired")
ui:run_palette_command("section-body-insert-1-3-word-lines")
ui:run_palette_command("section-body-insert-4-6-word-lines")
ui:run_palette_command("section-body-insert-7-10-word-lines")
ui:run_palette_command("section-body-insert-11-15-word-lines")
ui:run_palette_command("section-body-insert-16-plus-word-lines")
assert(calls.section_body_insert_lines_1_3_words == 1 and
  calls.section_body_insert_lines_4_6_words == 1 and
  calls.section_body_insert_lines_7_10_words == 1 and
  calls.section_body_insert_lines_11_15_words == 1 and
  calls.section_body_insert_lines_16_plus_words == 1,
  "palette section-body line word band insertions are miswired")
ui:run_palette_command("section-body-copy-1-3-word-lines")
ui:run_palette_command("section-body-copy-4-6-word-lines")
ui:run_palette_command("section-body-copy-7-10-word-lines")
ui:run_palette_command("section-body-copy-11-15-word-lines")
ui:run_palette_command("section-body-copy-16-plus-word-lines")
assert(calls.section_body_copy_lines_1_3_words == 1 and
  calls.section_body_copy_lines_4_6_words == 1 and
  calls.section_body_copy_lines_7_10_words == 1 and
  calls.section_body_copy_lines_11_15_words == 1 and
  calls.section_body_copy_lines_16_plus_words == 1,
  "palette section-body line word band copies are miswired")
ui:run_palette_command("section-body-keep-period-lines")
ui:run_palette_command("section-body-keep-question-lines")
ui:run_palette_command("section-body-keep-exclamation-lines")
ui:run_palette_command("section-body-keep-colon-lines")
ui:run_palette_command("section-body-keep-semicolon-lines")
assert(calls.section_body_keep_period_lines == 1 and
  calls.section_body_keep_question_lines == 1 and
  calls.section_body_keep_exclamation_lines == 1 and
  calls.section_body_keep_colon_lines == 1 and
  calls.section_body_keep_semicolon_lines == 1,
  "palette section-body punctuation line keeps are miswired")
ui:run_palette_command("section-body-remove-period-lines")
ui:run_palette_command("section-body-remove-question-lines")
ui:run_palette_command("section-body-remove-exclamation-lines")
ui:run_palette_command("section-body-remove-colon-lines")
ui:run_palette_command("section-body-remove-semicolon-lines")
assert(calls.section_body_remove_period_lines == 1 and
  calls.section_body_remove_question_lines == 1 and
  calls.section_body_remove_exclamation_lines == 1 and
  calls.section_body_remove_colon_lines == 1 and
  calls.section_body_remove_semicolon_lines == 1,
  "palette section-body punctuation line removals are miswired")
ui:run_palette_command("section-body-period-line-percentage")
ui:run_palette_command("section-body-question-line-percentage")
ui:run_palette_command("section-body-exclamation-line-percentage")
ui:run_palette_command("section-body-colon-line-percentage")
ui:run_palette_command("section-body-semicolon-line-percentage")
assert(calls.section_body_period_line_pct == 1 and
  calls.section_body_question_line_pct == 1 and
  calls.section_body_exclamation_line_pct == 1 and
  calls.section_body_colon_line_pct == 1 and
  calls.section_body_semicolon_line_pct == 1,
  "palette section-body punctuation line percentages are miswired")
ui:run_palette_command("section-body-period-line-count")
ui:run_palette_command("section-body-question-line-count")
ui:run_palette_command("section-body-exclamation-line-count")
ui:run_palette_command("section-body-colon-line-count")
ui:run_palette_command("section-body-semicolon-line-count")
assert(calls.section_body_period_line_count == 1 and
  calls.section_body_question_line_count == 1 and
  calls.section_body_exclamation_line_count == 1 and
  calls.section_body_colon_line_count == 1 and
  calls.section_body_semicolon_line_count == 1,
  "palette section-body punctuation line counts are miswired")
ui:run_palette_command("section-body-insert-period-lines")
ui:run_palette_command("section-body-insert-question-lines")
ui:run_palette_command("section-body-insert-exclamation-lines")
ui:run_palette_command("section-body-insert-colon-lines")
ui:run_palette_command("section-body-insert-semicolon-lines")
assert(calls.section_body_insert_period_lines == 1 and
  calls.section_body_insert_question_lines == 1 and
  calls.section_body_insert_exclamation_lines == 1 and
  calls.section_body_insert_colon_lines == 1 and
  calls.section_body_insert_semicolon_lines == 1,
  "palette section-body punctuation line insertions are miswired")
ui:run_palette_command("section-body-keep-todo-lines")
ui:run_palette_command("section-body-keep-fixme-lines")
ui:run_palette_command("section-body-keep-note-lines")
ui:run_palette_command("section-body-keep-warning-lines")
ui:run_palette_command("section-body-keep-hack-lines")
assert(calls.section_body_keep_todo_lines == 1 and
  calls.section_body_keep_fixme_lines == 1 and
  calls.section_body_keep_note_lines == 1 and
  calls.section_body_keep_warning_lines == 1 and
  calls.section_body_keep_hack_lines == 1,
  "palette section-body marker line keeps are miswired")
ui:run_palette_command("section-body-remove-todo-lines")
ui:run_palette_command("section-body-remove-fixme-lines")
ui:run_palette_command("section-body-remove-note-lines")
ui:run_palette_command("section-body-remove-warning-lines")
ui:run_palette_command("section-body-remove-hack-lines")
assert(calls.section_body_remove_todo_lines == 1 and
  calls.section_body_remove_fixme_lines == 1 and
  calls.section_body_remove_note_lines == 1 and
  calls.section_body_remove_warning_lines == 1 and
  calls.section_body_remove_hack_lines == 1,
  "palette section-body marker line removals are miswired")
ui:run_palette_command("section-body-todo-line-percentage")
ui:run_palette_command("section-body-fixme-line-percentage")
ui:run_palette_command("section-body-note-line-percentage")
ui:run_palette_command("section-body-warning-line-percentage")
ui:run_palette_command("section-body-hack-line-percentage")
assert(calls.section_body_todo_line_pct == 1 and
  calls.section_body_fixme_line_pct == 1 and
  calls.section_body_note_line_pct == 1 and
  calls.section_body_warning_line_pct == 1 and
  calls.section_body_hack_line_pct == 1,
  "palette section-body marker line percentages are miswired")
ui:run_palette_command("section-body-todo-line-count")
ui:run_palette_command("section-body-fixme-line-count")
ui:run_palette_command("section-body-note-line-count")
ui:run_palette_command("section-body-warning-line-count")
ui:run_palette_command("section-body-hack-line-count")
assert(calls.section_body_todo_line_count == 1 and
  calls.section_body_fixme_line_count == 1 and
  calls.section_body_note_line_count == 1 and
  calls.section_body_warning_line_count == 1 and
  calls.section_body_hack_line_count == 1,
  "palette section-body marker line counts are miswired")
ui:run_palette_command("section-body-insert-todo-lines")
ui:run_palette_command("section-body-insert-fixme-lines")
ui:run_palette_command("section-body-insert-note-lines")
ui:run_palette_command("section-body-insert-warning-lines")
ui:run_palette_command("section-body-insert-hack-lines")
assert(calls.section_body_insert_todo_lines == 1 and
  calls.section_body_insert_fixme_lines == 1 and
  calls.section_body_insert_note_lines == 1 and
  calls.section_body_insert_warning_lines == 1 and
  calls.section_body_insert_hack_lines == 1,
  "palette section-body marker line insertions are miswired")
ui:run_palette_command("section-body-keep-markdown-link-lines")
ui:run_palette_command("section-body-keep-wiki-link-lines")
ui:run_palette_command("section-body-keep-tag-lines")
ui:run_palette_command("section-body-keep-inline-code-lines")
ui:run_palette_command("section-body-keep-emphasis-lines")
assert(calls.section_body_keep_markdown_link_lines == 1 and
  calls.section_body_keep_wiki_link_lines == 1 and
  calls.section_body_keep_tag_lines == 1 and
  calls.section_body_keep_inline_code_lines == 1 and
  calls.section_body_keep_emphasis_lines == 1,
  "palette section-body inline markup line keeps are miswired")
ui:run_palette_command("section-body-remove-markdown-link-lines")
ui:run_palette_command("section-body-remove-wiki-link-lines")
ui:run_palette_command("section-body-remove-tag-lines")
ui:run_palette_command("section-body-remove-inline-code-lines")
ui:run_palette_command("section-body-remove-emphasis-lines")
assert(calls.section_body_remove_markdown_link_lines == 1 and
  calls.section_body_remove_wiki_link_lines == 1 and
  calls.section_body_remove_tag_lines == 1 and
  calls.section_body_remove_inline_code_lines == 1 and
  calls.section_body_remove_emphasis_lines == 1,
  "palette section-body inline markup line removals are miswired")
ui:run_palette_command("section-body-markdown-link-line-percentage")
ui:run_palette_command("section-body-wiki-link-line-percentage")
ui:run_palette_command("section-body-tag-line-percentage")
ui:run_palette_command("section-body-inline-code-line-percentage")
ui:run_palette_command("section-body-emphasis-line-percentage")
assert(calls.section_body_markdown_link_line_pct == 1 and
  calls.section_body_wiki_link_line_pct == 1 and
  calls.section_body_tag_line_pct == 1 and
  calls.section_body_inline_code_line_pct == 1 and
  calls.section_body_emphasis_line_pct == 1,
  "palette section-body inline markup line percentages are miswired")
ui:run_palette_command("section-body-markdown-link-line-count")
ui:run_palette_command("section-body-wiki-link-line-count")
ui:run_palette_command("section-body-tag-line-count")
ui:run_palette_command("section-body-inline-code-line-count")
ui:run_palette_command("section-body-emphasis-line-count")
assert(calls.section_body_markdown_link_line_count == 1 and
  calls.section_body_wiki_link_line_count == 1 and
  calls.section_body_tag_line_count == 1 and
  calls.section_body_inline_code_line_count == 1 and
  calls.section_body_emphasis_line_count == 1,
  "palette section-body inline markup line counts are miswired")
ui:run_palette_command("section-body-insert-markdown-link-lines")
ui:run_palette_command("section-body-insert-wiki-link-lines")
ui:run_palette_command("section-body-insert-tag-lines")
ui:run_palette_command("section-body-insert-inline-code-lines")
ui:run_palette_command("section-body-insert-emphasis-lines")
assert(calls.section_body_insert_markdown_link_lines == 1 and
  calls.section_body_insert_wiki_link_lines == 1 and
  calls.section_body_insert_tag_lines == 1 and
  calls.section_body_insert_inline_code_lines == 1 and
  calls.section_body_insert_emphasis_lines == 1,
  "palette section-body inline markup line insertions are miswired")
ui:run_palette_command("section-body-keep-uppercase-words")
ui:run_palette_command("section-body-keep-lowercase-words")
ui:run_palette_command("section-body-keep-capitalized-words")
ui:run_palette_command("section-body-keep-mixed-case-words")
ui:run_palette_command("section-body-keep-numeric-words")
assert(calls.section_body_keep_uppercase_words == 1 and
  calls.section_body_keep_lowercase_words == 1 and
  calls.section_body_keep_capitalized_words == 1 and
  calls.section_body_keep_mixed_case_words == 1 and
  calls.section_body_keep_numeric_words == 1,
  "palette section-body word case keeps are miswired")
ui:run_palette_command("section-body-remove-uppercase-words")
ui:run_palette_command("section-body-remove-lowercase-words")
ui:run_palette_command("section-body-remove-capitalized-words")
ui:run_palette_command("section-body-remove-mixed-case-words")
ui:run_palette_command("section-body-remove-numeric-words")
assert(calls.section_body_remove_uppercase_words == 1 and
  calls.section_body_remove_lowercase_words == 1 and
  calls.section_body_remove_capitalized_words == 1 and
  calls.section_body_remove_mixed_case_words == 1 and
  calls.section_body_remove_numeric_words == 1,
  "palette section-body word case removals are miswired")
ui:run_palette_command("section-body-uppercase-word-percentage")
ui:run_palette_command("section-body-lowercase-word-percentage")
ui:run_palette_command("section-body-mixed-case-word-percentage")
ui:run_palette_command("section-body-alphabetic-word-percentage")
ui:run_palette_command("section-body-digit-only-word-percentage")
assert(calls.section_body_uppercase_word_pct == 1 and
  calls.section_body_lowercase_word_pct == 1 and
  calls.section_body_mixed_case_word_pct == 1 and
  calls.section_body_alphabetic_word_pct == 1 and
  calls.section_body_digit_only_word_pct == 1,
  "palette section-body word case percentages are miswired")
ui:run_palette_command("section-body-uppercase-word-count")
ui:run_palette_command("section-body-lowercase-word-count")
ui:run_palette_command("section-body-capitalized-word-count")
ui:run_palette_command("section-body-mixed-case-word-count")
ui:run_palette_command("section-body-numeric-word-count")
assert(calls.section_body_uppercase_word_count == 1 and
  calls.section_body_lowercase_word_count == 1 and
  calls.section_body_capitalized_word_count == 1 and
  calls.section_body_mixed_case_word_count == 1 and
  calls.section_body_numeric_word_count == 1,
  "palette section-body word case counts are miswired")
ui:run_palette_command("section-body-insert-uppercase-words")
ui:run_palette_command("section-body-insert-lowercase-words")
ui:run_palette_command("section-body-insert-capitalized-words")
ui:run_palette_command("section-body-insert-mixed-case-words")
ui:run_palette_command("section-body-insert-numeric-words")
assert(calls.section_body_insert_uppercase_words == 1 and
  calls.section_body_insert_lowercase_words == 1 and
  calls.section_body_insert_capitalized_words == 1 and
  calls.section_body_insert_mixed_case_words == 1 and
  calls.section_body_insert_numeric_words == 1,
  "palette section-body word case insertions are miswired")
ui:run_palette_command("section-body-keep-hyphenated-words")
ui:run_palette_command("section-body-keep-underscored-words")
ui:run_palette_command("section-body-keep-apostrophe-words")
ui:run_palette_command("section-body-keep-dotted-words")
ui:run_palette_command("section-body-keep-slashed-words")
assert(calls.section_body_keep_hyphenated_words == 1 and
  calls.section_body_keep_underscored_words == 1 and
  calls.section_body_keep_apostrophe_words == 1 and
  calls.section_body_keep_dotted_words == 1 and
  calls.section_body_keep_slashed_words == 1,
  "palette section-body symbol word keeps are miswired")
ui:run_palette_command("section-body-remove-hyphenated-words")
ui:run_palette_command("section-body-remove-underscored-words")
ui:run_palette_command("section-body-remove-apostrophe-words")
ui:run_palette_command("section-body-remove-dotted-words")
ui:run_palette_command("section-body-remove-slashed-words")
assert(calls.section_body_remove_hyphenated_words == 1 and
  calls.section_body_remove_underscored_words == 1 and
  calls.section_body_remove_apostrophe_words == 1 and
  calls.section_body_remove_dotted_words == 1 and
  calls.section_body_remove_slashed_words == 1,
  "palette section-body symbol word removals are miswired")
ui:run_palette_command("section-body-hyphenated-word-percentage")
ui:run_palette_command("section-body-underscored-word-percentage")
ui:run_palette_command("section-body-apostrophe-word-percentage")
ui:run_palette_command("section-body-dotted-word-percentage")
ui:run_palette_command("section-body-slashed-word-percentage")
assert(calls.section_body_hyphenated_word_pct == 1 and
  calls.section_body_underscored_word_pct == 1 and
  calls.section_body_apostrophe_word_pct == 1 and
  calls.section_body_dotted_word_pct == 1 and
  calls.section_body_slashed_word_pct == 1,
  "palette section-body symbol word percentages are miswired")
ui:run_palette_command("section-body-hyphenated-word-count")
ui:run_palette_command("section-body-underscored-word-count")
ui:run_palette_command("section-body-apostrophe-word-count")
ui:run_palette_command("section-body-dotted-word-count")
ui:run_palette_command("section-body-slashed-word-count")
assert(calls.section_body_hyphenated_word_count == 1 and
  calls.section_body_underscored_word_count == 1 and
  calls.section_body_apostrophe_word_count == 1 and
  calls.section_body_dotted_word_count == 1 and
  calls.section_body_slashed_word_count == 1,
  "palette section-body symbol word counts are miswired")
ui:run_palette_command("section-body-insert-hyphenated-words")
ui:run_palette_command("section-body-insert-underscored-words")
ui:run_palette_command("section-body-insert-apostrophe-words")
ui:run_palette_command("section-body-insert-dotted-words")
ui:run_palette_command("section-body-insert-slashed-words")
assert(calls.section_body_insert_hyphenated_words == 1 and
  calls.section_body_insert_underscored_words == 1 and
  calls.section_body_insert_apostrophe_words == 1 and
  calls.section_body_insert_dotted_words == 1 and
  calls.section_body_insert_slashed_words == 1,
  "palette section-body symbol word insertions are miswired")
ui:run_palette_command("section-body-keep-indented-lines")
ui:run_palette_command("section-body-keep-trailing-whitespace-lines")
ui:run_palette_command("section-body-keep-tab-lines")
ui:run_palette_command("section-body-keep-double-space-lines")
ui:run_palette_command("section-body-keep-whitespace-only-lines")
assert(calls.section_body_keep_indented_lines == 1 and
  calls.section_body_keep_trailing_whitespace_lines == 1 and
  calls.section_body_keep_tab_lines == 1 and
  calls.section_body_keep_double_space_lines == 1 and
  calls.section_body_keep_whitespace_only_lines == 1,
  "palette section-body whitespace line keeps are miswired")
ui:run_palette_command("section-body-remove-indented-lines")
ui:run_palette_command("section-body-remove-trailing-whitespace-lines")
ui:run_palette_command("section-body-remove-tab-lines")
ui:run_palette_command("section-body-remove-double-space-lines")
ui:run_palette_command("section-body-remove-whitespace-only-lines")
assert(calls.section_body_remove_indented_lines == 1 and
  calls.section_body_remove_trailing_whitespace_lines == 1 and
  calls.section_body_remove_tab_lines == 1 and
  calls.section_body_remove_double_space_lines == 1 and
  calls.section_body_remove_whitespace_only_lines == 1,
  "palette section-body whitespace line removals are miswired")
ui:run_palette_command("section-body-indented-line-percentage")
ui:run_palette_command("section-body-trailing-whitespace-line-percentage")
ui:run_palette_command("section-body-tab-line-percentage")
ui:run_palette_command("section-body-double-space-line-percentage")
ui:run_palette_command("section-body-whitespace-only-line-percentage")
assert(calls.section_body_indented_line_pct == 1 and
  calls.section_body_trailing_whitespace_line_pct == 1 and
  calls.section_body_tab_line_pct == 1 and
  calls.section_body_double_space_line_pct == 1 and
  calls.section_body_whitespace_only_line_pct == 1,
  "palette section-body whitespace line percentages are miswired")
ui:run_palette_command("section-body-indented-line-count")
ui:run_palette_command("section-body-trailing-whitespace-line-count")
ui:run_palette_command("section-body-tab-line-count")
ui:run_palette_command("section-body-double-space-line-count")
ui:run_palette_command("section-body-whitespace-only-line-count")
assert(calls.section_body_indented_line_count == 1 and
  calls.section_body_trailing_whitespace_line_count == 1 and
  calls.section_body_tab_line_count == 1 and
  calls.section_body_double_space_line_count == 1 and
  calls.section_body_whitespace_only_line_count == 1,
  "palette section-body whitespace line counts are miswired")
ui:run_palette_command("section-body-insert-indented-lines")
ui:run_palette_command("section-body-insert-trailing-whitespace-lines")
ui:run_palette_command("section-body-insert-tab-lines")
ui:run_palette_command("section-body-insert-double-space-lines")
ui:run_palette_command("section-body-insert-whitespace-only-lines")
assert(calls.section_body_insert_indented_lines == 1 and
  calls.section_body_insert_trailing_whitespace_lines == 1 and
  calls.section_body_insert_tab_lines == 1 and
  calls.section_body_insert_double_space_lines == 1 and
  calls.section_body_insert_whitespace_only_lines == 1,
  "palette section-body whitespace line insertions are miswired")
ui:run_palette_command("section-body-keep-http-url-lines")
ui:run_palette_command("section-body-keep-https-url-lines")
ui:run_palette_command("section-body-keep-ftp-url-lines")
ui:run_palette_command("section-body-keep-mailto-url-lines")
ui:run_palette_command("section-body-keep-file-url-lines")
assert(calls.section_body_keep_http_url_lines == 1 and
  calls.section_body_keep_https_url_lines == 1 and
  calls.section_body_keep_ftp_url_lines == 1 and
  calls.section_body_keep_mailto_url_lines == 1 and
  calls.section_body_keep_file_url_lines == 1,
  "palette section-body URL line keeps are miswired")
ui:run_palette_command("section-body-remove-http-url-lines")
ui:run_palette_command("section-body-remove-https-url-lines")
ui:run_palette_command("section-body-remove-ftp-url-lines")
ui:run_palette_command("section-body-remove-mailto-url-lines")
ui:run_palette_command("section-body-remove-file-url-lines")
assert(calls.section_body_remove_http_url_lines == 1 and
  calls.section_body_remove_https_url_lines == 1 and
  calls.section_body_remove_ftp_url_lines == 1 and
  calls.section_body_remove_mailto_url_lines == 1 and
  calls.section_body_remove_file_url_lines == 1,
  "palette section-body URL line removals are miswired")
ui:run_palette_command("section-body-http-url-line-percentage")
ui:run_palette_command("section-body-https-url-line-percentage")
ui:run_palette_command("section-body-ftp-url-line-percentage")
ui:run_palette_command("section-body-mailto-url-line-percentage")
ui:run_palette_command("section-body-file-url-line-percentage")
assert(calls.section_body_http_url_line_pct == 1 and
  calls.section_body_https_url_line_pct == 1 and
  calls.section_body_ftp_url_line_pct == 1 and
  calls.section_body_mailto_url_line_pct == 1 and
  calls.section_body_file_url_line_pct == 1,
  "palette section-body URL line percentages are miswired")
ui:run_palette_command("section-body-http-url-line-count")
ui:run_palette_command("section-body-https-url-line-count")
ui:run_palette_command("section-body-ftp-url-line-count")
ui:run_palette_command("section-body-mailto-url-line-count")
ui:run_palette_command("section-body-file-url-line-count")
assert(calls.section_body_http_url_line_count == 1 and
  calls.section_body_https_url_line_count == 1 and
  calls.section_body_ftp_url_line_count == 1 and
  calls.section_body_mailto_url_line_count == 1 and
  calls.section_body_file_url_line_count == 1,
  "palette section-body URL line counts are miswired")
ui:run_palette_command("section-body-insert-http-url-lines")
ui:run_palette_command("section-body-insert-https-url-lines")
ui:run_palette_command("section-body-insert-ftp-url-lines")
ui:run_palette_command("section-body-insert-mailto-url-lines")
ui:run_palette_command("section-body-insert-file-url-lines")
assert(calls.section_body_insert_http_url_lines == 1 and
  calls.section_body_insert_https_url_lines == 1 and
  calls.section_body_insert_ftp_url_lines == 1 and
  calls.section_body_insert_mailto_url_lines == 1 and
  calls.section_body_insert_file_url_lines == 1,
  "palette section-body URL line insertions are miswired")
ui:run_palette_command("section-body-keep-period-sentences")
ui:run_palette_command("section-body-keep-ellipsis-sentences")
ui:run_palette_command("section-body-keep-question-sentences")
ui:run_palette_command("section-body-keep-exclamation-sentences")
ui:run_palette_command("section-body-keep-mixed-ending-sentences")
assert(calls.section_body_keep_period_sentences == 1 and
  calls.section_body_keep_ellipsis_sentences == 1 and
  calls.section_body_keep_question_sentences == 1 and
  calls.section_body_keep_exclamation_sentences == 1 and
  calls.section_body_keep_mixed_ending_sentences == 1,
  "palette section-body sentence ending keeps are miswired")
ui:run_palette_command("section-body-remove-period-sentences")
ui:run_palette_command("section-body-remove-ellipsis-sentences")
ui:run_palette_command("section-body-remove-question-sentences")
ui:run_palette_command("section-body-remove-exclamation-sentences")
ui:run_palette_command("section-body-remove-mixed-ending-sentences")
assert(calls.section_body_remove_period_sentences == 1 and
  calls.section_body_remove_ellipsis_sentences == 1 and
  calls.section_body_remove_question_sentences == 1 and
  calls.section_body_remove_exclamation_sentences == 1 and
  calls.section_body_remove_mixed_ending_sentences == 1,
  "palette section-body sentence ending removals are miswired")
ui:run_palette_command("section-body-period-sentence-percentage")
ui:run_palette_command("section-body-ellipsis-sentence-percentage")
ui:run_palette_command("section-body-question-sentence-percentage")
ui:run_palette_command("section-body-exclamation-sentence-percentage")
ui:run_palette_command("section-body-mixed-ending-sentence-percentage")
assert(calls.section_body_period_sentence_pct == 1 and
  calls.section_body_ellipsis_sentence_pct == 1 and
  calls.section_body_question_sentence_pct == 1 and
  calls.section_body_exclamation_sentence_pct == 1 and
  calls.section_body_mixed_ending_sentence_pct == 1,
  "palette section-body sentence ending percentages are miswired")
ui:run_palette_command("section-body-period-sentence-count")
ui:run_palette_command("section-body-ellipsis-sentence-count")
ui:run_palette_command("section-body-question-sentence-count")
ui:run_palette_command("section-body-exclamation-sentence-count")
ui:run_palette_command("section-body-mixed-ending-sentence-count")
assert(calls.section_body_period_sentence_count == 1 and
  calls.section_body_ellipsis_sentence_count == 1 and
  calls.section_body_question_sentence_count == 1 and
  calls.section_body_exclamation_sentence_count == 1 and
  calls.section_body_mixed_ending_sentence_count == 1,
  "palette section-body sentence ending counts are miswired")
ui:run_palette_command("section-body-insert-period-sentences")
ui:run_palette_command("section-body-insert-ellipsis-sentences")
ui:run_palette_command("section-body-insert-question-sentences")
ui:run_palette_command("section-body-insert-exclamation-sentences")
ui:run_palette_command("section-body-insert-mixed-ending-sentences")
assert(calls.section_body_insert_period_sentences == 1 and
  calls.section_body_insert_ellipsis_sentences == 1 and
  calls.section_body_insert_question_sentences == 1 and
  calls.section_body_insert_exclamation_sentences == 1 and
  calls.section_body_insert_mixed_ending_sentences == 1,
  "palette section-body sentence ending insertions are miswired")
ui:run_palette_command("section-body-keep-dash-list-lines")
ui:run_palette_command("section-body-keep-asterisk-list-lines")
ui:run_palette_command("section-body-keep-plus-list-lines")
ui:run_palette_command("section-body-keep-ordered-dot-list-lines")
ui:run_palette_command("section-body-keep-ordered-paren-list-lines")
assert(calls.section_body_keep_dash_list_lines == 1 and
  calls.section_body_keep_asterisk_list_lines == 1 and
  calls.section_body_keep_plus_list_lines == 1 and
  calls.section_body_keep_ordered_dot_list_lines == 1 and
  calls.section_body_keep_ordered_paren_list_lines == 1,
  "palette section-body list line keeps are miswired")
ui:run_palette_command("section-body-remove-dash-list-lines")
ui:run_palette_command("section-body-remove-asterisk-list-lines")
ui:run_palette_command("section-body-remove-plus-list-lines")
ui:run_palette_command("section-body-remove-ordered-dot-list-lines")
ui:run_palette_command("section-body-remove-ordered-paren-list-lines")
assert(calls.section_body_remove_dash_list_lines == 1 and
  calls.section_body_remove_asterisk_list_lines == 1 and
  calls.section_body_remove_plus_list_lines == 1 and
  calls.section_body_remove_ordered_dot_list_lines == 1 and
  calls.section_body_remove_ordered_paren_list_lines == 1,
  "palette section-body list line removals are miswired")
ui:run_palette_command("section-body-dash-list-line-percentage")
ui:run_palette_command("section-body-asterisk-list-line-percentage")
ui:run_palette_command("section-body-plus-list-line-percentage")
ui:run_palette_command("section-body-ordered-dot-list-line-percentage")
ui:run_palette_command("section-body-ordered-paren-list-line-percentage")
assert(calls.section_body_dash_list_line_pct == 1 and
  calls.section_body_asterisk_list_line_pct == 1 and
  calls.section_body_plus_list_line_pct == 1 and
  calls.section_body_ordered_dot_list_line_pct == 1 and
  calls.section_body_ordered_paren_list_line_pct == 1,
  "palette section-body list line percentages are miswired")
ui:run_palette_command("section-body-dash-list-line-count")
ui:run_palette_command("section-body-asterisk-list-line-count")
ui:run_palette_command("section-body-plus-list-line-count")
ui:run_palette_command("section-body-ordered-dot-list-line-count")
ui:run_palette_command("section-body-ordered-paren-list-line-count")
assert(calls.section_body_dash_list_line_count == 1 and
  calls.section_body_asterisk_list_line_count == 1 and
  calls.section_body_plus_list_line_count == 1 and
  calls.section_body_ordered_dot_list_line_count == 1 and
  calls.section_body_ordered_paren_list_line_count == 1,
  "palette section-body list line counts are miswired")
ui:run_palette_command("section-body-insert-dash-list-lines")
ui:run_palette_command("section-body-insert-asterisk-list-lines")
ui:run_palette_command("section-body-insert-plus-list-lines")
ui:run_palette_command("section-body-insert-ordered-dot-list-lines")
ui:run_palette_command("section-body-insert-ordered-paren-list-lines")
assert(calls.section_body_insert_dash_list_lines == 1 and
  calls.section_body_insert_asterisk_list_lines == 1 and
  calls.section_body_insert_plus_list_lines == 1 and
  calls.section_body_insert_ordered_dot_list_lines == 1 and
  calls.section_body_insert_ordered_paren_list_lines == 1,
  "palette section-body list line insertions are miswired")
ui:run_palette_command("section-body-copy-h1-lines")
ui:run_palette_command("section-body-copy-h2-lines")
ui:run_palette_command("section-body-copy-h3-lines")
ui:run_palette_command("section-body-copy-h4-lines")
ui:run_palette_command("section-body-copy-h5-plus-lines")
assert(calls.section_body_copy_h1_lines == 1 and
  calls.section_body_copy_h2_lines == 1 and
  calls.section_body_copy_h3_lines == 1 and
  calls.section_body_copy_h4_lines == 1 and
  calls.section_body_copy_h5_plus_lines == 1,
  "palette section-body heading level line copies are miswired")
ui:run_palette_command("section-body-copy-dash-list-lines")
ui:run_palette_command("section-body-copy-asterisk-list-lines")
ui:run_palette_command("section-body-copy-plus-list-lines")
ui:run_palette_command("section-body-copy-ordered-dot-list-lines")
ui:run_palette_command("section-body-copy-ordered-paren-list-lines")
assert(calls.section_body_copy_dash_list_lines == 1 and
  calls.section_body_copy_asterisk_list_lines == 1 and
  calls.section_body_copy_plus_list_lines == 1 and
  calls.section_body_copy_ordered_dot_list_lines == 1 and
  calls.section_body_copy_ordered_paren_list_lines == 1,
  "palette section-body list line copies are miswired")
ui:run_palette_command("section-body-copy-period-sentences")
ui:run_palette_command("section-body-copy-ellipsis-sentences")
ui:run_palette_command("section-body-copy-question-sentences")
ui:run_palette_command("section-body-copy-exclamation-sentences")
ui:run_palette_command("section-body-copy-mixed-ending-sentences")
assert(calls.section_body_copy_period_sentences == 1 and
  calls.section_body_copy_ellipsis_sentences == 1 and
  calls.section_body_copy_question_sentences == 1 and
  calls.section_body_copy_exclamation_sentences == 1 and
  calls.section_body_copy_mixed_ending_sentences == 1,
  "palette section-body sentence ending copies are miswired")
ui:run_palette_command("section-body-copy-http-url-lines")
ui:run_palette_command("section-body-copy-https-url-lines")
ui:run_palette_command("section-body-copy-ftp-url-lines")
ui:run_palette_command("section-body-copy-mailto-url-lines")
ui:run_palette_command("section-body-copy-file-url-lines")
assert(calls.section_body_copy_http_url_lines == 1 and
  calls.section_body_copy_https_url_lines == 1 and
  calls.section_body_copy_ftp_url_lines == 1 and
  calls.section_body_copy_mailto_url_lines == 1 and
  calls.section_body_copy_file_url_lines == 1,
  "palette section-body URL line copies are miswired")
ui:run_palette_command("section-body-copy-indented-lines")
ui:run_palette_command("section-body-copy-trailing-whitespace-lines")
ui:run_palette_command("section-body-copy-tab-lines")
ui:run_palette_command("section-body-copy-double-space-lines")
ui:run_palette_command("section-body-copy-whitespace-only-lines")
assert(calls.section_body_copy_indented_lines == 1 and
  calls.section_body_copy_trailing_whitespace_lines == 1 and
  calls.section_body_copy_tab_lines == 1 and
  calls.section_body_copy_double_space_lines == 1 and
  calls.section_body_copy_whitespace_only_lines == 1,
  "palette section-body whitespace line copies are miswired")
ui:run_palette_command("section-body-copy-hyphenated-words")
ui:run_palette_command("section-body-copy-underscored-words")
ui:run_palette_command("section-body-copy-apostrophe-words")
ui:run_palette_command("section-body-copy-dotted-words")
ui:run_palette_command("section-body-copy-slashed-words")
assert(calls.section_body_copy_hyphenated_words == 1 and
  calls.section_body_copy_underscored_words == 1 and
  calls.section_body_copy_apostrophe_words == 1 and
  calls.section_body_copy_dotted_words == 1 and
  calls.section_body_copy_slashed_words == 1,
  "palette section-body symbol word copies are miswired")
ui:run_palette_command("section-body-copy-uppercase-words")
ui:run_palette_command("section-body-copy-lowercase-words")
ui:run_palette_command("section-body-copy-capitalized-words")
ui:run_palette_command("section-body-copy-mixed-case-words")
ui:run_palette_command("section-body-copy-numeric-words")
assert(calls.section_body_copy_uppercase_words == 1 and
  calls.section_body_copy_lowercase_words == 1 and
  calls.section_body_copy_capitalized_words == 1 and
  calls.section_body_copy_mixed_case_words == 1 and
  calls.section_body_copy_numeric_words == 1,
  "palette section-body word case copies are miswired")
ui:run_palette_command("section-body-copy-markdown-link-lines")
ui:run_palette_command("section-body-copy-wiki-link-lines")
ui:run_palette_command("section-body-copy-tag-lines")
ui:run_palette_command("section-body-copy-inline-code-lines")
ui:run_palette_command("section-body-copy-emphasis-lines")
assert(calls.section_body_copy_markdown_link_lines == 1 and
  calls.section_body_copy_wiki_link_lines == 1 and
  calls.section_body_copy_tag_lines == 1 and
  calls.section_body_copy_inline_code_lines == 1 and
  calls.section_body_copy_emphasis_lines == 1,
  "palette section-body inline markup line copies are miswired")
ui:run_palette_command("section-body-copy-todo-lines")
ui:run_palette_command("section-body-copy-fixme-lines")
ui:run_palette_command("section-body-copy-note-lines")
ui:run_palette_command("section-body-copy-warning-lines")
ui:run_palette_command("section-body-copy-hack-lines")
assert(calls.section_body_copy_todo_lines == 1 and
  calls.section_body_copy_fixme_lines == 1 and
  calls.section_body_copy_note_lines == 1 and
  calls.section_body_copy_warning_lines == 1 and
  calls.section_body_copy_hack_lines == 1,
  "palette section-body marker line copies are miswired")
ui:run_palette_command("section-body-copy-period-lines")
ui:run_palette_command("section-body-copy-question-lines")
ui:run_palette_command("section-body-copy-exclamation-lines")
ui:run_palette_command("section-body-copy-colon-lines")
ui:run_palette_command("section-body-copy-semicolon-lines")
assert(calls.section_body_copy_period_lines == 1 and
  calls.section_body_copy_question_lines == 1 and
  calls.section_body_copy_exclamation_lines == 1 and
  calls.section_body_copy_colon_lines == 1 and
  calls.section_body_copy_semicolon_lines == 1,
  "palette section-body punctuation line copies are miswired")
ui:run_palette_command("section-body-copy-short-lines")
ui:run_palette_command("section-body-copy-medium-lines")
ui:run_palette_command("section-body-copy-long-lines")
ui:run_palette_command("section-body-copy-very-long-lines")
ui:run_palette_command("section-body-copy-huge-lines")
assert(calls.section_body_copy_short_lines == 1 and
  calls.section_body_copy_medium_lines == 1 and
  calls.section_body_copy_long_lines == 1 and
  calls.section_body_copy_very_long_lines == 1 and
  calls.section_body_copy_huge_lines == 1,
  "palette section-body line length copies are miswired")
ui:run_palette_command("section-body-short-line-count")
ui:run_palette_command("section-body-medium-line-count")
ui:run_palette_command("section-body-long-line-count")
ui:run_palette_command("section-body-very-long-line-count")
ui:run_palette_command("section-body-huge-line-count")
assert(calls.section_body_short_line_count == 1 and
  calls.section_body_medium_line_count == 1 and
  calls.section_body_long_line_count == 1 and
  calls.section_body_very_long_line_count == 1 and
  calls.section_body_huge_line_count == 1,
  "palette section-body line length counts are miswired")
ui:run_palette_command("section-body-short-line-length-percentage")
ui:run_palette_command("section-body-medium-line-length-percentage")
ui:run_palette_command("section-body-long-line-length-percentage")
ui:run_palette_command("section-body-very-long-line-percentage")
ui:run_palette_command("section-body-huge-line-percentage")
assert(calls.section_body_short_line_pct == 1 and
  calls.section_body_medium_line_pct == 1 and
  calls.section_body_long_line_pct == 1 and
  calls.section_body_very_long_line_pct == 1 and
  calls.section_body_huge_line_pct == 1,
  "palette section-body line length percentages are miswired")
ui:run_palette_command("section-body-keep-heading-lines")
ui:run_palette_command("section-body-keep-list-lines")
ui:run_palette_command("section-body-keep-quote-lines")
ui:run_palette_command("section-body-keep-fence-lines")
ui:run_palette_command("section-body-keep-table-lines")
assert(calls.section_body_keep_heading_lines == 1 and
  calls.section_body_keep_list_lines == 1 and
  calls.section_body_keep_quote_lines == 1 and
  calls.section_body_keep_fence_lines == 1 and
  calls.section_body_keep_table_lines == 1,
  "palette section-body markup line keeps are miswired")
ui:run_palette_command("section-body-remove-heading-lines")
ui:run_palette_command("section-body-remove-list-lines")
ui:run_palette_command("section-body-remove-quote-lines")
ui:run_palette_command("section-body-remove-fence-lines")
ui:run_palette_command("section-body-remove-table-lines")
assert(calls.section_body_remove_heading_lines == 1 and
  calls.section_body_remove_list_lines == 1 and
  calls.section_body_remove_quote_lines == 1 and
  calls.section_body_remove_fence_lines == 1 and
  calls.section_body_remove_table_lines == 1,
  "palette section-body markup line removals are miswired")
ui:run_palette_command("section-body-insert-heading-lines")
ui:run_palette_command("section-body-insert-list-lines")
ui:run_palette_command("section-body-insert-quote-lines")
ui:run_palette_command("section-body-insert-fence-lines")
ui:run_palette_command("section-body-insert-table-lines")
assert(calls.section_body_insert_heading_lines == 1 and
  calls.section_body_insert_list_lines == 1 and
  calls.section_body_insert_quote_lines == 1 and
  calls.section_body_insert_fence_lines == 1 and
  calls.section_body_insert_table_lines == 1,
  "palette section-body markup line insertions are miswired")
ui:run_palette_command("section-body-copy-heading-lines")
ui:run_palette_command("section-body-copy-list-lines")
ui:run_palette_command("section-body-copy-quote-lines")
ui:run_palette_command("section-body-copy-fence-lines")
ui:run_palette_command("section-body-copy-table-lines")
assert(calls.section_body_copy_heading_lines == 1 and
  calls.section_body_copy_list_lines == 1 and
  calls.section_body_copy_quote_lines == 1 and
  calls.section_body_copy_fence_lines == 1 and
  calls.section_body_copy_table_lines == 1,
  "palette section-body markup line copies are miswired")
ui:run_palette_command("section-body-heading-line-percentage")
ui:run_palette_command("section-body-list-line-percentage")
ui:run_palette_command("section-body-quote-line-percentage")
ui:run_palette_command("section-body-fence-line-percentage")
ui:run_palette_command("section-body-table-line-percentage")
assert(calls.section_body_heading_line_pct == 1 and
  calls.section_body_list_line_pct == 1 and
  calls.section_body_quote_line_pct == 1 and
  calls.section_body_fence_line_pct == 1 and
  calls.section_body_table_line_pct == 1,
  "palette section-body markup line percentages are miswired")
ui:run_palette_command("section-body-hapax-word-percentage")
ui:run_palette_command("section-body-long-word-percentage")
ui:run_palette_command("section-body-short-word-percentage")
ui:run_palette_command("section-body-capitalized-word-percentage")
ui:run_palette_command("section-body-numeric-word-percentage")
assert(calls.section_body_hapax_pct == 1 and
  calls.section_body_long_word_pct == 1 and
  calls.section_body_short_word_pct == 1 and
  calls.section_body_capitalized_pct == 1 and
  calls.section_body_numeric_word_pct == 1,
  "palette section-body word percentages are miswired")
ui:run_palette_command("section-body-insert-upper")
ui:run_palette_command("section-body-insert-lower")
ui:run_palette_command("section-body-insert-title")
ui:run_palette_command("section-body-insert-sentence-case")
ui:run_palette_command("section-body-insert-toggle")
assert(calls.section_body_insert_upper == 1 and
  calls.section_body_insert_lower == 1 and
  calls.section_body_insert_title == 1 and
  calls.section_body_insert_sentence_case == 1 and
  calls.section_body_insert_toggle == 1,
  "palette section-body case insertions are miswired")
ui:run_palette_command("section-body-copy-upper")
ui:run_palette_command("section-body-copy-lower")
ui:run_palette_command("section-body-copy-title")
ui:run_palette_command("section-body-copy-sentence-case")
ui:run_palette_command("section-body-copy-toggle")
assert(calls.section_body_copy_upper == 1 and
  calls.section_body_copy_lower == 1 and
  calls.section_body_copy_title == 1 and
  calls.section_body_copy_sentence_case == 1 and
  calls.section_body_copy_toggle == 1,
  "palette section-body case copies are miswired")
ui:run_palette_command("section-body-insert-first-10-words")
ui:run_palette_command("section-body-insert-first-25-words")
ui:run_palette_command("section-body-insert-first-50-words")
ui:run_palette_command("section-body-insert-last-10-words")
ui:run_palette_command("section-body-insert-last-25-words")
assert(calls.section_body_insert_first_10_words == 1 and
  calls.section_body_insert_first_25_words == 1 and
  calls.section_body_insert_first_50_words == 1 and
  calls.section_body_insert_last_10_words == 1 and
  calls.section_body_insert_last_25_words == 1,
  "palette section-body word slice insertions are miswired")
ui:run_palette_command("section-body-copy-first-10-words")
ui:run_palette_command("section-body-copy-first-25-words")
ui:run_palette_command("section-body-copy-first-50-words")
ui:run_palette_command("section-body-copy-last-10-words")
ui:run_palette_command("section-body-copy-last-25-words")
assert(calls.section_body_copy_first_10_words == 1 and
  calls.section_body_copy_first_25_words == 1 and
  calls.section_body_copy_first_50_words == 1 and
  calls.section_body_copy_last_10_words == 1 and
  calls.section_body_copy_last_25_words == 1,
  "palette section-body word slices are miswired")
ui:run_palette_command("section-body-insert-first-3-sentences")
ui:run_palette_command("section-body-insert-first-5-sentences")
ui:run_palette_command("section-body-insert-first-10-sentences")
ui:run_palette_command("section-body-insert-last-5-sentences")
ui:run_palette_command("section-body-insert-last-10-sentences")
assert(calls.section_body_insert_first_3_sentences == 1 and
  calls.section_body_insert_first_5_sentences == 1 and
  calls.section_body_insert_first_10_sentences == 1 and
  calls.section_body_insert_last_5_sentences == 1 and
  calls.section_body_insert_last_10_sentences == 1,
  "palette section-body sentence slice insertions are miswired")
ui:run_palette_command("section-body-tiny-sentence-count")
ui:run_palette_command("section-body-short-sentence-count")
ui:run_palette_command("section-body-medium-sentence-count")
ui:run_palette_command("section-body-long-sentence-band-count")
ui:run_palette_command("section-body-huge-sentence-count")
assert(calls.section_body_tiny_sentence_count == 1 and
  calls.section_body_short_sentence_count == 1 and
  calls.section_body_medium_sentence_count == 1 and
  calls.section_body_long_sentence_band_count == 1 and
  calls.section_body_huge_sentence_count == 1,
  "palette section-body sentence word band counts are miswired")
ui:run_palette_command("section-body-tiny-sentence-percentage")
ui:run_palette_command("section-body-short-sentence-percentage")
ui:run_palette_command("section-body-medium-sentence-percentage")
ui:run_palette_command("section-body-long-sentence-band-percentage")
ui:run_palette_command("section-body-huge-sentence-percentage")
assert(calls.section_body_tiny_sentence_pct == 1 and
  calls.section_body_short_sentence_pct == 1 and
  calls.section_body_medium_sentence_pct == 1 and
  calls.section_body_long_sentence_band_pct == 1 and
  calls.section_body_huge_sentence_pct == 1,
  "palette section-body sentence word band percentages are miswired")
ui:run_palette_command("section-body-keep-tiny-sentences")
ui:run_palette_command("section-body-keep-short-sentences")
ui:run_palette_command("section-body-keep-medium-sentences")
ui:run_palette_command("section-body-keep-long-sentences-band")
ui:run_palette_command("section-body-keep-huge-sentences")
assert(calls.section_body_keep_tiny_sentences == 1 and
  calls.section_body_keep_short_sentences == 1 and
  calls.section_body_keep_medium_sentences == 1 and
  calls.section_body_keep_long_sentences_band == 1 and
  calls.section_body_keep_huge_sentences == 1,
  "palette section-body sentence word band keeps are miswired")
ui:run_palette_command("section-body-remove-tiny-sentences")
ui:run_palette_command("section-body-remove-short-sentences")
ui:run_palette_command("section-body-remove-medium-sentences")
ui:run_palette_command("section-body-remove-long-sentences-band")
ui:run_palette_command("section-body-remove-huge-sentences")
assert(calls.section_body_remove_tiny_sentences == 1 and
  calls.section_body_remove_short_sentences == 1 and
  calls.section_body_remove_medium_sentences == 1 and
  calls.section_body_remove_long_sentences_band == 1 and
  calls.section_body_remove_huge_sentences == 1,
  "palette section-body sentence word band removals are miswired")
ui:run_palette_command("section-body-insert-tiny-sentences")
ui:run_palette_command("section-body-insert-short-sentences")
ui:run_palette_command("section-body-insert-medium-sentences")
ui:run_palette_command("section-body-insert-long-sentences-band")
ui:run_palette_command("section-body-insert-huge-sentences")
assert(calls.section_body_insert_tiny_sentences == 1 and
  calls.section_body_insert_short_sentences == 1 and
  calls.section_body_insert_medium_sentences == 1 and
  calls.section_body_insert_long_sentences_band == 1 and
  calls.section_body_insert_huge_sentences == 1,
  "palette section-body sentence word band insertions are miswired")
ui:run_palette_command("section-body-keep-up-to-40-char-sentences")
ui:run_palette_command("section-body-keep-41-80-char-sentences")
ui:run_palette_command("section-body-keep-81-120-char-sentences")
ui:run_palette_command("section-body-keep-121-200-char-sentences")
ui:run_palette_command("section-body-keep-over-200-char-sentences")
assert(calls.section_body_keep_up_to_40_char_sentences == 1 and
  calls.section_body_keep_41_80_char_sentences == 1 and
  calls.section_body_keep_81_120_char_sentences == 1 and
  calls.section_body_keep_121_200_char_sentences == 1 and
  calls.section_body_keep_over_200_char_sentences == 1,
  "palette section-body sentence length band keeps are miswired")
ui:run_palette_command("section-body-remove-up-to-40-char-sentences")
ui:run_palette_command("section-body-remove-41-80-char-sentences")
ui:run_palette_command("section-body-remove-81-120-char-sentences")
ui:run_palette_command("section-body-remove-121-200-char-sentences")
ui:run_palette_command("section-body-remove-over-200-char-sentences")
assert(calls.section_body_remove_up_to_40_char_sentences == 1 and
  calls.section_body_remove_41_80_char_sentences == 1 and
  calls.section_body_remove_81_120_char_sentences == 1 and
  calls.section_body_remove_121_200_char_sentences == 1 and
  calls.section_body_remove_over_200_char_sentences == 1,
  "palette section-body sentence length band removals are miswired")
ui:run_palette_command("section-body-up-to-40-char-sentence-percentage")
ui:run_palette_command("section-body-41-80-char-sentence-percentage")
ui:run_palette_command("section-body-81-120-char-sentence-percentage")
ui:run_palette_command("section-body-121-200-char-sentence-percentage")
ui:run_palette_command("section-body-over-200-char-sentence-percentage")
assert(calls.section_body_up_to_40_char_sentence_pct == 1 and
  calls.section_body_41_80_char_sentence_pct == 1 and
  calls.section_body_81_120_char_sentence_pct == 1 and
  calls.section_body_121_200_char_sentence_pct == 1 and
  calls.section_body_over_200_char_sentence_pct == 1,
  "palette section-body sentence length band percentages are miswired")
ui:run_palette_command("section-body-up-to-40-char-sentence-count")
ui:run_palette_command("section-body-41-80-char-sentence-count")
ui:run_palette_command("section-body-81-120-char-sentence-count")
ui:run_palette_command("section-body-121-200-char-sentence-count")
ui:run_palette_command("section-body-over-200-char-sentence-count")
assert(calls.section_body_up_to_40_char_sentence_count == 1 and
  calls.section_body_41_80_char_sentence_count == 1 and
  calls.section_body_81_120_char_sentence_count == 1 and
  calls.section_body_121_200_char_sentence_count == 1 and
  calls.section_body_over_200_char_sentence_count == 1,
  "palette section-body sentence length band counts are miswired")
ui:run_palette_command("section-body-insert-up-to-40-char-sentences")
ui:run_palette_command("section-body-insert-41-80-char-sentences")
ui:run_palette_command("section-body-insert-81-120-char-sentences")
ui:run_palette_command("section-body-insert-121-200-char-sentences")
ui:run_palette_command("section-body-insert-over-200-char-sentences")
assert(calls.section_body_insert_up_to_40_char_sentences == 1 and
  calls.section_body_insert_41_80_char_sentences == 1 and
  calls.section_body_insert_81_120_char_sentences == 1 and
  calls.section_body_insert_121_200_char_sentences == 1 and
  calls.section_body_insert_over_200_char_sentences == 1,
  "palette section-body sentence length band insertions are miswired")
ui:run_palette_command("section-body-copy-up-to-40-char-sentences")
ui:run_palette_command("section-body-copy-41-80-char-sentences")
ui:run_palette_command("section-body-copy-81-120-char-sentences")
ui:run_palette_command("section-body-copy-121-200-char-sentences")
ui:run_palette_command("section-body-copy-over-200-char-sentences")
assert(calls.section_body_copy_up_to_40_char_sentences == 1 and
  calls.section_body_copy_41_80_char_sentences == 1 and
  calls.section_body_copy_81_120_char_sentences == 1 and
  calls.section_body_copy_121_200_char_sentences == 1 and
  calls.section_body_copy_over_200_char_sentences == 1,
  "palette section-body sentence length band copies are miswired")
ui:run_palette_command("section-body-copy-tiny-sentences")
ui:run_palette_command("section-body-copy-short-sentences")
ui:run_palette_command("section-body-copy-medium-sentences")
ui:run_palette_command("section-body-copy-long-sentences-band")
ui:run_palette_command("section-body-copy-huge-sentences")
assert(calls.section_body_copy_tiny_sentences == 1 and
  calls.section_body_copy_short_sentences == 1 and
  calls.section_body_copy_medium_sentences == 1 and
  calls.section_body_copy_long_sentences_band == 1 and
  calls.section_body_copy_huge_sentences == 1,
  "palette section-body sentence word band copies are miswired")
ui:run_palette_command("section-body-copy-first-3-sentences")
ui:run_palette_command("section-body-copy-first-5-sentences")
ui:run_palette_command("section-body-copy-first-10-sentences")
ui:run_palette_command("section-body-copy-last-5-sentences")
ui:run_palette_command("section-body-copy-last-10-sentences")
assert(calls.section_body_copy_first_3_sentences == 1 and
  calls.section_body_copy_first_5_sentences == 1 and
  calls.section_body_copy_first_10_sentences == 1 and
  calls.section_body_copy_last_5_sentences == 1 and
  calls.section_body_copy_last_10_sentences == 1,
  "palette section-body sentence slices are miswired")
ui:run_palette_command("section-body-insert-first-paragraph-block")
ui:run_palette_command("section-body-insert-first-3-paragraph-blocks")
ui:run_palette_command("section-body-insert-first-5-paragraph-blocks")
ui:run_palette_command("section-body-insert-last-3-paragraph-blocks")
ui:run_palette_command("section-body-insert-last-5-paragraph-blocks")
assert(calls.section_body_insert_first_paragraph == 1 and
  calls.section_body_insert_first_3_paragraphs == 1 and
  calls.section_body_insert_first_5_paragraphs == 1 and
  calls.section_body_insert_last_3_paragraphs == 1 and
  calls.section_body_insert_last_5_paragraphs == 1,
  "palette section-body paragraph slice insertions are miswired")
ui:run_palette_command("section-body-copy-first-paragraph-block")
ui:run_palette_command("section-body-copy-first-3-paragraph-blocks")
ui:run_palette_command("section-body-copy-first-5-paragraph-blocks")
ui:run_palette_command("section-body-copy-last-3-paragraph-blocks")
ui:run_palette_command("section-body-copy-last-5-paragraph-blocks")
assert(calls.section_body_copy_first_paragraph == 1 and
  calls.section_body_copy_first_3_paragraphs == 1 and
  calls.section_body_copy_first_5_paragraphs == 1 and
  calls.section_body_copy_last_3_paragraphs == 1 and
  calls.section_body_copy_last_5_paragraphs == 1,
  "palette section-body paragraph slices are miswired")
ui:run_palette_command("section-body-insert-first-3-lines")
ui:run_palette_command("section-body-insert-first-5-lines")
ui:run_palette_command("section-body-insert-first-10-lines")
ui:run_palette_command("section-body-insert-last-5-lines")
ui:run_palette_command("section-body-insert-last-10-lines")
assert(calls.section_body_insert_first_3_lines == 1 and
  calls.section_body_insert_first_5_lines == 1 and
  calls.section_body_insert_first_10_lines == 1 and
  calls.section_body_insert_last_5_lines == 1 and
  calls.section_body_insert_last_10_lines == 1,
  "palette section-body line slice insertions are miswired")
ui:run_palette_command("section-body-copy-first-3-lines")
ui:run_palette_command("section-body-copy-first-5-lines")
ui:run_palette_command("section-body-copy-first-10-lines")
ui:run_palette_command("section-body-copy-last-5-lines")
ui:run_palette_command("section-body-copy-last-10-lines")
assert(calls.section_body_copy_first_3_lines == 1 and
  calls.section_body_copy_first_5_lines == 1 and
  calls.section_body_copy_first_10_lines == 1 and
  calls.section_body_copy_last_5_lines == 1 and
  calls.section_body_copy_last_10_lines == 1,
  "palette section-body line slices are miswired")
ui:run_palette_command("section-body-strip-colon-numbers")
ui:run_palette_command("section-body-strip-dot-numbers")
ui:run_palette_command("section-body-strip-paren-numbers")
ui:run_palette_command("section-body-strip-pipe-numbers")
ui:run_palette_command("section-body-strip-any-numbers")
assert(calls.section_body_strip_colon_numbers == 1 and
  calls.section_body_strip_dot_numbers == 1 and
  calls.section_body_strip_paren_numbers == 1 and
  calls.section_body_strip_pipe_numbers == 1 and
  calls.section_body_strip_any_numbers == 1,
  "palette section-body-number stripping edits are miswired")
ui:run_palette_command("section-body-number-lines")
ui:run_palette_command("section-body-number-zero-lines")
ui:run_palette_command("section-body-number-right-lines")
ui:run_palette_command("section-body-number-nonblank")
ui:run_palette_command("section-body-renumber-nonblank")
assert(calls.section_body_number_lines == 1 and
  calls.section_body_number_zero_lines == 1 and
  calls.section_body_number_right_lines == 1 and
  calls.section_body_number_nonblank == 1 and
  calls.section_body_renumber_nonblank == 1,
  "palette section-body-numbering edits are miswired")
ui:run_palette_command("section-body-insert-line-numbers")
ui:run_palette_command("section-body-insert-zero-padded-lines")
ui:run_palette_command("section-body-insert-right-aligned-lines")
ui:run_palette_command("section-body-insert-nonblank-line-numbers")
ui:run_palette_command("section-body-insert-renumbered-nonblank")
assert(calls.section_body_insert_line_numbers == 1 and
  calls.section_body_insert_zero_padded_lines == 1 and
  calls.section_body_insert_right_aligned_lines == 1 and
  calls.section_body_insert_nonblank_line_numbers == 1 and
  calls.section_body_insert_renumbered_nonblank == 1,
  "palette section-body-numbered insertions are miswired")
ui:run_palette_command("section-body-copy-line-numbers")
ui:run_palette_command("section-body-copy-zero-padded-lines")
ui:run_palette_command("section-body-copy-right-aligned-lines")
ui:run_palette_command("section-body-copy-nonblank-line-numbers")
ui:run_palette_command("section-body-copy-renumbered-nonblank")
assert(calls.section_body_copy_line_numbers == 1 and
  calls.section_body_copy_zero_padded_lines == 1 and
  calls.section_body_copy_right_aligned_lines == 1 and
  calls.section_body_copy_nonblank_line_numbers == 1 and
  calls.section_body_copy_renumbered_nonblank == 1,
  "palette section-body-numbered copies are miswired")
ui:run_palette_command("section-body-insert-overview-yaml")
ui:run_palette_command("section-body-insert-line-yaml")
ui:run_palette_command("section-body-insert-vocabulary-yaml")
ui:run_palette_command("section-body-insert-sentence-yaml")
ui:run_palette_command("section-body-insert-paragraph-yaml")
assert(calls.section_body_ins_overview_yaml == 1 and
  calls.section_body_ins_line_yaml == 1 and
  calls.section_body_ins_vocab_yaml == 1 and
  calls.section_body_ins_sentence_yaml == 1 and
  calls.section_body_ins_paragraph_yaml == 1,
  "palette section-body summary YAML insertions are miswired")
ui:run_palette_command("section-body-overview-yaml")
ui:run_palette_command("section-body-line-yaml")
ui:run_palette_command("section-body-vocabulary-yaml")
ui:run_palette_command("section-body-sentence-yaml")
ui:run_palette_command("section-body-paragraph-yaml")
assert(calls.section_body_overview_yaml == 1 and
  calls.section_body_line_yaml == 1 and calls.section_body_vocab_yaml == 1 and
  calls.section_body_sentence_yaml == 1 and
  calls.section_body_paragraph_yaml == 1,
  "palette section-body summary YAML commands are miswired")
ui:run_palette_command("section-body-insert-overview-html")
ui:run_palette_command("section-body-insert-line-html")
ui:run_palette_command("section-body-insert-vocabulary-html")
ui:run_palette_command("section-body-insert-sentence-html")
ui:run_palette_command("section-body-insert-paragraph-html")
assert(calls.section_body_ins_overview_html == 1 and
  calls.section_body_ins_line_html == 1 and
  calls.section_body_ins_vocab_html == 1 and
  calls.section_body_ins_sentence_html == 1 and
  calls.section_body_ins_paragraph_html == 1,
  "palette section-body summary HTML insertions are miswired")
ui:run_palette_command("section-body-overview-html")
ui:run_palette_command("section-body-line-html")
ui:run_palette_command("section-body-vocabulary-html")
ui:run_palette_command("section-body-sentence-html")
ui:run_palette_command("section-body-paragraph-html")
assert(calls.section_body_overview_html == 1 and
  calls.section_body_line_html == 1 and calls.section_body_vocab_html == 1 and
  calls.section_body_sentence_html == 1 and
  calls.section_body_paragraph_html == 1,
  "palette section-body summary HTML commands are miswired")
ui:run_palette_command("section-body-overview-tsv")
ui:run_palette_command("section-body-line-tsv")
ui:run_palette_command("section-body-vocabulary-tsv")
ui:run_palette_command("section-body-sentence-tsv")
ui:run_palette_command("section-body-paragraph-tsv")
assert(calls.section_body_overview_tsv == 1 and
  calls.section_body_line_tsv == 1 and calls.section_body_vocab_tsv == 1 and
  calls.section_body_sentence_tsv == 1 and
  calls.section_body_paragraph_tsv == 1,
  "palette section-body summary TSV commands are miswired")
ui:run_palette_command("section-body-overview-csv")
ui:run_palette_command("section-body-line-csv")
ui:run_palette_command("section-body-vocabulary-csv")
ui:run_palette_command("section-body-sentence-csv")
ui:run_palette_command("section-body-paragraph-csv")
assert(calls.section_body_overview_csv == 1 and
  calls.section_body_line_csv == 1 and calls.section_body_vocab_csv == 1 and
  calls.section_body_sentence_csv == 1 and
  calls.section_body_paragraph_csv == 1,
  "palette section-body summary CSV commands are miswired")
ui:run_palette_command("section-body-insert-overview-table")
ui:run_palette_command("section-body-insert-line-table")
ui:run_palette_command("section-body-insert-vocabulary-table")
ui:run_palette_command("section-body-insert-sentence-table")
ui:run_palette_command("section-body-insert-paragraph-table")
assert(calls.section_body_ins_overview_table == 1 and
  calls.section_body_ins_line_table == 1 and
  calls.section_body_ins_vocab_table == 1 and
  calls.section_body_ins_sentence_table == 1 and
  calls.section_body_ins_paragraph_table == 1,
  "palette section-body summary table insertions are miswired")
ui:run_palette_command("section-body-overview-table")
ui:run_palette_command("section-body-line-table")
ui:run_palette_command("section-body-vocabulary-table")
ui:run_palette_command("section-body-sentence-table")
ui:run_palette_command("section-body-paragraph-table")
assert(calls.section_body_overview_table == 1 and
  calls.section_body_line_table == 1 and calls.section_body_vocab_table == 1 and
  calls.section_body_sentence_table == 1 and
  calls.section_body_paragraph_table == 1,
  "palette section-body summary tables are miswired")
ui:run_palette_command("section-body-insert-overview-json")
ui:run_palette_command("section-body-insert-line-json")
ui:run_palette_command("section-body-insert-vocabulary-json")
ui:run_palette_command("section-body-insert-sentence-json")
ui:run_palette_command("section-body-insert-paragraph-json")
assert(calls.section_body_ins_overview_json == 1 and
  calls.section_body_ins_line_json == 1 and
  calls.section_body_ins_vocab_json == 1 and
  calls.section_body_ins_sentence_json == 1 and
  calls.section_body_ins_paragraph_json == 1,
  "palette section-body summary JSON insertions are miswired")
ui:run_palette_command("section-body-overview-json")
ui:run_palette_command("section-body-line-json")
ui:run_palette_command("section-body-vocabulary-json")
ui:run_palette_command("section-body-sentence-json")
ui:run_palette_command("section-body-paragraph-json")
assert(calls.section_body_overview_json == 1 and
  calls.section_body_line_json == 1 and
  calls.section_body_vocab_summary_json == 1 and
  calls.section_body_sentence_json == 1 and
  calls.section_body_paragraph_json == 1,
  "palette section-body summary JSON commands are miswired")
ui:run_palette_command("section-body-insert-overview-summary")
ui:run_palette_command("section-body-insert-line-summary")
ui:run_palette_command("section-body-insert-vocabulary-summary")
ui:run_palette_command("section-body-insert-sentence-summary")
ui:run_palette_command("section-body-insert-paragraph-summary")
assert(calls.section_body_ins_overview == 1 and
  calls.section_body_ins_line == 1 and calls.section_body_ins_vocab == 1 and
  calls.section_body_ins_sentence == 1 and
  calls.section_body_ins_paragraph == 1,
  "palette section-body summary insertions are miswired")
ui:run_palette_command("section-body-copy-overview-summary")
ui:run_palette_command("section-body-copy-line-summary")
ui:run_palette_command("section-body-copy-vocabulary-summary")
ui:run_palette_command("section-body-copy-sentence-summary")
ui:run_palette_command("section-body-copy-paragraph-summary")
assert(calls.section_body_overview_summary == 1 and
  calls.section_body_line_summary == 1 and
  calls.section_body_vocabulary_summary == 1 and
  calls.section_body_sentence_summary == 1 and
  calls.section_body_paragraph_summary == 1,
  "palette section-body summaries are miswired")
ui:run_palette_command("section-body-first-line-number")
ui:run_palette_command("section-body-last-line-number")
ui:run_palette_command("section-body-shortest-line-number")
ui:run_palette_command("section-body-longest-line-number")
ui:run_palette_command("section-body-middle-line-number")
assert(calls.section_body_first_line_number == 1 and
  calls.section_body_last_line_number == 1 and
  calls.section_body_short_line_number == 1 and
  calls.section_body_long_line_number == 1 and
  calls.section_body_mid_line_number == 1,
  "palette section-body-line numbers are miswired")
ui:run_palette_command("section-body-first-paragraph-column")
ui:run_palette_command("section-body-last-paragraph-column")
ui:run_palette_command("section-body-shortest-paragraph-column")
ui:run_palette_command("section-body-longest-paragraph-column")
ui:run_palette_command("section-body-middle-paragraph-column")
assert(calls.section_body_first_para_col == 1 and
  calls.section_body_last_para_col == 1 and
  calls.section_body_short_para_col == 1 and
  calls.section_body_long_para_col == 1 and
  calls.section_body_mid_para_col == 1,
  "palette section-body-paragraph columns are miswired")
ui:run_palette_command("section-body-first-sentence-column")
ui:run_palette_command("section-body-last-sentence-column")
ui:run_palette_command("section-body-shortest-sentence-column")
ui:run_palette_command("section-body-longest-sentence-column")
ui:run_palette_command("section-body-middle-sentence-column")
assert(calls.section_body_first_sent_col == 1 and
  calls.section_body_last_sent_col == 1 and
  calls.section_body_short_sent_col == 1 and
  calls.section_body_long_sent_col == 1 and
  calls.section_body_mid_sent_col == 1,
  "palette section-body-sentence columns are miswired")
ui:run_palette_command("section-body-first-sentence-line")
ui:run_palette_command("section-body-last-sentence-line")
ui:run_palette_command("section-body-shortest-sentence-line")
ui:run_palette_command("section-body-longest-sentence-line")
ui:run_palette_command("section-body-middle-sentence-line")
assert(calls.section_body_first_sent_line == 1 and
  calls.section_body_last_sent_line == 1 and
  calls.section_body_short_sent_line == 1 and
  calls.section_body_long_sent_line == 1 and
  calls.section_body_mid_sent_line == 1,
  "palette section-body-sentence lines are miswired")
ui:run_palette_command("section-body-first-paragraph-line")
ui:run_palette_command("section-body-last-paragraph-line")
ui:run_palette_command("section-body-shortest-paragraph-line")
ui:run_palette_command("section-body-longest-paragraph-line")
ui:run_palette_command("section-body-middle-paragraph-line")
assert(calls.section_body_first_para_line == 1 and
  calls.section_body_last_para_line == 1 and
  calls.section_body_short_para_line == 1 and
  calls.section_body_long_para_line == 1 and
  calls.section_body_mid_para_line == 1,
  "palette section-body-paragraph lines are miswired")
ui:run_palette_command("section-body-first-word-column")
ui:run_palette_command("section-body-last-word-column")
ui:run_palette_command("section-body-longest-word-column")
ui:run_palette_command("section-body-shortest-word-column")
ui:run_palette_command("section-body-common-word-column")
assert(calls.section_body_first_word_col == 1 and
  calls.section_body_last_word_col == 1 and
  calls.section_body_long_word_col == 1 and
  calls.section_body_short_word_col == 1 and
  calls.section_body_common_word_col == 1,
  "palette section-body-word columns are miswired")
ui:run_palette_command("section-body-first-word-line")
ui:run_palette_command("section-body-last-word-line")
ui:run_palette_command("section-body-longest-word-line")
ui:run_palette_command("section-body-shortest-word-line")
ui:run_palette_command("section-body-common-word-line")
assert(calls.section_body_first_word_line == 1 and
  calls.section_body_last_word_line == 1 and
  calls.section_body_long_word_line == 1 and
  calls.section_body_short_word_line == 1 and
  calls.section_body_common_word_line == 1,
  "palette section-body-word lines are miswired")
ui:run_palette_command("section-body-first-word-occurrences")
ui:run_palette_command("section-body-last-word-occurrences")
ui:run_palette_command("section-body-longest-word-occurrences")
ui:run_palette_command("section-body-shortest-word-occurrences")
ui:run_palette_command("section-body-common-word-occurrences")
ui:run_palette_command("section-body-keep-two-occurrence-words")
ui:run_palette_command("section-body-keep-three-to-five-occurrence-words")
ui:run_palette_command("section-body-keep-six-to-ten-occurrence-words")
ui:run_palette_command("section-body-keep-eleven-to-twenty-occurrence-words")
ui:run_palette_command("section-body-keep-twenty-one-plus-occurrence-words")
assert(calls.section_body_keep_freq_two == 1 and
  calls.section_body_keep_freq_three_five == 1 and
  calls.section_body_keep_freq_six_ten == 1 and
  calls.section_body_keep_freq_eleven_twenty == 1 and
  calls.section_body_keep_freq_twenty_one_plus == 1,
  "palette section-body word frequency band keeps are miswired")
ui:run_palette_command("section-body-remove-two-occurrence-words")
ui:run_palette_command("section-body-remove-three-to-five-occurrence-words")
ui:run_palette_command("section-body-remove-six-to-ten-occurrence-words")
ui:run_palette_command("section-body-remove-eleven-to-twenty-occurrence-words")
ui:run_palette_command("section-body-remove-twenty-one-plus-occurrence-words")
assert(calls.section_body_remove_freq_two == 1 and
  calls.section_body_remove_freq_three_five == 1 and
  calls.section_body_remove_freq_six_ten == 1 and
  calls.section_body_remove_freq_eleven_twenty == 1 and
  calls.section_body_remove_freq_twenty_one_plus == 1,
  "palette section-body word frequency band removals are miswired")
ui:run_palette_command("section-body-insert-two-occurrence-words")
ui:run_palette_command("section-body-insert-three-to-five-occurrence-words")
ui:run_palette_command("section-body-insert-six-to-ten-occurrence-words")
ui:run_palette_command("section-body-insert-eleven-to-twenty-occurrence-words")
ui:run_palette_command("section-body-insert-twenty-one-plus-occurrence-words")
assert(calls.section_body_insert_freq_two == 1 and
  calls.section_body_insert_freq_three_five == 1 and
  calls.section_body_insert_freq_six_ten == 1 and
  calls.section_body_insert_freq_eleven_twenty == 1 and
  calls.section_body_insert_freq_twenty_one_plus == 1,
  "palette section-body word frequency band insertions are miswired")
ui:run_palette_command("section-body-copy-two-occurrence-words")
ui:run_palette_command("section-body-copy-three-to-five-occurrence-words")
ui:run_palette_command("section-body-copy-six-to-ten-occurrence-words")
ui:run_palette_command("section-body-copy-eleven-to-twenty-occurrence-words")
ui:run_palette_command("section-body-copy-twenty-one-plus-occurrence-words")
assert(calls.section_body_copy_freq_two == 1 and
  calls.section_body_copy_freq_three_five == 1 and
  calls.section_body_copy_freq_six_ten == 1 and
  calls.section_body_copy_freq_eleven_twenty == 1 and
  calls.section_body_copy_freq_twenty_one_plus == 1,
  "palette section-body word frequency band copies are miswired")
ui:run_palette_command("section-body-two-occurrence-word-percentage")
ui:run_palette_command("section-body-three-to-five-occurrence-word-percentage")
ui:run_palette_command("section-body-six-to-ten-occurrence-word-percentage")
ui:run_palette_command("section-body-eleven-to-twenty-occurrence-word-percentage")
ui:run_palette_command("section-body-twenty-one-plus-occurrence-word-percentage")
assert(calls.section_body_word_freq_pct_two == 1 and
  calls.section_body_word_freq_pct_three_five == 1 and
  calls.section_body_word_freq_pct_six_ten == 1 and
  calls.section_body_word_freq_pct_eleven_twenty == 1 and
  calls.section_body_word_freq_pct_twenty_one_plus == 1,
  "palette section-body word frequency band percentages are miswired")
ui:run_palette_command("section-body-two-occurrence-word-count")
ui:run_palette_command("section-body-three-to-five-occurrence-word-count")
ui:run_palette_command("section-body-six-to-ten-occurrence-word-count")
ui:run_palette_command("section-body-eleven-to-twenty-occurrence-word-count")
ui:run_palette_command("section-body-twenty-one-plus-occurrence-word-count")
assert(calls.section_body_word_freq_two == 1 and
  calls.section_body_word_freq_three_five == 1 and
  calls.section_body_word_freq_six_ten == 1 and
  calls.section_body_word_freq_eleven_twenty == 1 and
  calls.section_body_word_freq_twenty_one_plus == 1,
  "palette section-body word frequency band counts are miswired")
assert(calls.section_body_first_word_occ == 1 and
  calls.section_body_last_word_occ == 1 and
  calls.section_body_long_word_occ == 1 and
  calls.section_body_short_word_occ == 1 and
  calls.section_body_common_word_occ == 1,
  "palette section-body-word occurrences are miswired")
ui:run_palette_command("section-body-copy-first-line")
ui:run_palette_command("section-body-copy-last-line")
ui:run_palette_command("section-body-copy-shortest-line")
ui:run_palette_command("section-body-copy-longest-line")
ui:run_palette_command("section-body-copy-middle-line")
assert(calls.section_body_copy_first_line == 1 and
  calls.section_body_copy_last_line == 1 and
  calls.section_body_copy_short_line == 1 and
  calls.section_body_copy_long_line == 1 and
  calls.section_body_copy_mid_line == 1,
  "palette section-body-line copies are miswired")
ui:run_palette_command("section-body-copy-first-paragraph")
ui:run_palette_command("section-body-copy-last-paragraph")
ui:run_palette_command("section-body-copy-shortest-paragraph")
ui:run_palette_command("section-body-copy-longest-paragraph")
ui:run_palette_command("section-body-copy-middle-paragraph")
assert(calls.section_body_copy_first_para == 1 and
  calls.section_body_copy_last_para == 1 and
  calls.section_body_copy_short_para == 1 and
  calls.section_body_copy_long_para == 1 and
  calls.section_body_copy_mid_para == 1,
  "palette section-body-paragraph copies are miswired")
ui:run_palette_command("section-body-copy-first-sentence")
ui:run_palette_command("section-body-copy-last-sentence")
ui:run_palette_command("section-body-copy-shortest-sentence")
ui:run_palette_command("section-body-copy-longest-sentence")
ui:run_palette_command("section-body-copy-middle-sentence")
assert(calls.section_body_copy_first_sent == 1 and
  calls.section_body_copy_last_sent == 1 and
  calls.section_body_copy_short_sent == 1 and
  calls.section_body_copy_long_sent == 1 and
  calls.section_body_copy_mid_sent == 1,
  "palette section-body-sentence copies are miswired")
ui:run_palette_command("section-body-first-word")
ui:run_palette_command("section-body-last-word")
ui:run_palette_command("section-body-longest-word")
ui:run_palette_command("section-body-shortest-word")
ui:run_palette_command("section-body-common-word")
assert(calls.section_body_first_word == 1 and calls.section_body_last_word == 1 and
  calls.section_body_longest_word == 1 and calls.section_body_shortest_word == 1 and
  calls.section_body_common_word == 1,
  "palette section-body-word copies are miswired")
ui:run_palette_command("section-body-paragraphs-list")
ui:run_palette_command("section-body-paragraphs-numbered")
ui:run_palette_command("section-body-paragraphs-unique")
ui:run_palette_command("section-body-paragraphs-long")
ui:run_palette_command("section-body-paragraphs-counts")
assert(calls.section_body_para_list == 1 and
  calls.section_body_para_numbered == 1 and
  calls.section_body_para_unique == 1 and calls.section_body_para_long == 1 and
  calls.section_body_para_counts == 1,
  "palette section-body-paragraph exports are miswired")
ui:run_palette_command("section-body-sentences-list")
ui:run_palette_command("section-body-sentences-numbered")
ui:run_palette_command("section-body-sentences-unique")
ui:run_palette_command("section-body-sentences-long")
ui:run_palette_command("section-body-sentences-counts")
assert(calls.section_body_sent_list == 1 and
  calls.section_body_sent_numbered == 1 and
  calls.section_body_sent_unique == 1 and calls.section_body_sent_long == 1 and
  calls.section_body_sent_counts == 1,
  "palette section-body-sentence exports are miswired")
ui:run_palette_command("section-body-copy-json")
ui:run_palette_command("section-body-copy-inline-code")
ui:run_palette_command("section-body-copy-numbered")
ui:run_palette_command("section-body-copy-html-pre")
ui:run_palette_command("section-body-copy-fence")
assert(calls.section_body_copy_json == 1 and calls.section_body_copy_inline == 1 and
  calls.section_body_copy_numbered == 1 and calls.section_body_copy_html == 1 and
  calls.section_body_copy_fence == 1,
  "palette section-body-copy formats are miswired")
ui:run_palette_command("section-body-join")
ui:run_palette_command("section-body-normalize")
ui:run_palette_command("section-body-split-sentences")
ui:run_palette_command("section-body-wrap-60")
ui:run_palette_command("section-body-wrap-70")
ui:run_palette_command("section-body-wrap-72")
ui:run_palette_command("section-body-wrap-80")
ui:run_palette_command("section-body-wrap-90")
ui:run_palette_command("section-body-wrap-100")
ui:run_palette_command("section-body-wrap-120")
assert(calls.section_body_wrap60 == 1 and calls.section_body_wrap70 == 1 and
  calls.section_body_wrap90 == 1 and calls.section_body_wrap100 == 1 and
  calls.section_body_wrap120 == 1,
  "palette section-body extra wraps are miswired")
assert(calls.section_body_join == 1 and calls.section_body_normalize == 1 and
  calls.section_body_split_sentences == 1 and
  calls.section_body_wrap72 == 1 and calls.section_body_wrap80 == 1,
  "palette section-body-reflow commands are miswired")
ui:run_palette_command("section-body-lines-alpha-desc")
ui:run_palette_command("section-body-lines-length-desc")
ui:run_palette_command("section-body-lines-words-asc")
ui:run_palette_command("section-body-lines-words-desc")
ui:run_palette_command("section-body-lines-indent")
assert(calls.section_body_lines_alpha_desc == 1 and
  calls.section_body_lines_length_desc == 1 and
  calls.section_body_lines_words_asc == 1 and
  calls.section_body_lines_words_desc == 1 and
  calls.section_body_lines_indent == 1,
  "palette section-body extra line arrangements are miswired")
ui:run_palette_command("section-body-lines-alpha")
ui:run_palette_command("section-body-lines-reverse")
ui:run_palette_command("section-body-lines-length")
ui:run_palette_command("section-body-lines-dedupe")
ui:run_palette_command("section-body-lines-number")
assert(calls.section_body_lines_alpha == 1 and
  calls.section_body_lines_reverse == 1 and
  calls.section_body_lines_length == 1 and
  calls.section_body_lines_dedupe == 1 and
  calls.section_body_lines_number == 1,
  "palette section-body-line-arrange commands are miswired")
ui:run_palette_command("section-body-longest-paragraph")
ui:run_palette_command("section-body-shortest-paragraph")
ui:run_palette_command("section-body-average-paragraph")
ui:run_palette_command("section-body-longest-paragraph-text")
ui:run_palette_command("section-body-paragraphs-per-heading")
assert(calls.section_body_longest_para == 1 and
  calls.section_body_shortest_para == 1 and calls.section_body_avg_para == 1 and
  calls.section_body_longest_para_text == 1 and
  calls.section_body_paras_per_heading == 1,
  "palette section-body-paragraph-stats commands are miswired")
ui:run_palette_command("section-body-longest-sentence")
ui:run_palette_command("section-body-shortest-sentence")
ui:run_palette_command("section-body-longest-sentence-text")
ui:run_palette_command("section-body-sentences-per-paragraph")
ui:run_palette_command("section-body-long-sentences")
assert(calls.section_body_longest_sentence == 1 and
  calls.section_body_shortest_sentence == 1 and
  calls.section_body_longest_sentence_text == 1 and
  calls.section_body_sentences_per_para == 1 and
  calls.section_body_long_sentences == 1,
  "palette section-body-sentence-stats commands are miswired")
ui:run_palette_command("section-body-shortest-line")
ui:run_palette_command("section-body-average-line")
ui:run_palette_command("section-body-blank-lines")
ui:run_palette_command("section-body-nonblank-lines")
ui:run_palette_command("section-body-longest-line-text")
assert(calls.section_body_shortest_line == 1 and
  calls.section_body_avg_line == 1 and calls.section_body_blank_lines == 1 and
  calls.section_body_nonblank_lines == 1 and
  calls.section_body_longest_line_text == 1,
  "palette section-body-line-stats commands are miswired")
ui:run_palette_command("section-body-second-word")
ui:run_palette_command("section-body-least-word")
ui:run_palette_command("section-body-hapax")
ui:run_palette_command("section-body-longest-word-length")
ui:run_palette_command("section-body-shortest-word-length")
assert(calls.section_body_second_word == 1 and
  calls.section_body_least_word == 1 and calls.section_body_hapax == 1 and
  calls.section_body_longest_word_length == 1 and
  calls.section_body_shortest_word_length == 1,
  "palette section-body-word-ranking commands are miswired")
ui:run_palette_command("section-body-vocab-frequency")
ui:run_palette_command("section-body-vocab-top")
ui:run_palette_command("section-body-vocab-alphabetical")
ui:run_palette_command("section-body-vocab-hapax")
ui:run_palette_command("section-body-vocab-json")
assert(calls.section_body_vocab_freq == 1 and calls.section_body_vocab_top == 1 and
  calls.section_body_vocab_alpha == 1 and calls.section_body_vocab_hapax == 1 and
  calls.section_body_vocab_json == 1,
  "palette section-body-vocabulary exports are miswired")
ui:run_palette_command("section-body-unique-words")
ui:run_palette_command("section-body-longest-line")
ui:run_palette_command("section-body-average-word-length")
ui:run_palette_command("section-body-sentences")
ui:run_palette_command("section-body-reading-time")
assert(calls.section_body_unique == 1 and calls.section_body_longest_line == 1 and
  calls.section_body_avg_word == 1 and calls.section_body_sentences == 1 and
  calls.section_body_reading == 1,
  "palette section-body-metric commands are miswired")
ui:run_palette_command("section-body-copy-markdown-links")
ui:run_palette_command("section-body-copy-wiki-links")
ui:run_palette_command("section-body-copy-tags")
ui:run_palette_command("section-body-copy-code")
ui:run_palette_command("section-body-copy-tables")
assert(calls.section_body_copy_md_links == 1 and
  calls.section_body_copy_wiki_links == 1 and
  calls.section_body_copy_tags == 1 and calls.section_body_copy_code == 1 and
  calls.section_body_copy_tables == 1,
  "palette section-body-markup exports are miswired")
ui:run_palette_command("section-body-markdown-links")
ui:run_palette_command("section-body-wiki-links")
ui:run_palette_command("section-body-tags")
ui:run_palette_command("section-body-code-fences")
ui:run_palette_command("section-body-table-rows")
assert(calls.section_body_md_links == 1 and calls.section_body_wiki_links == 1 and
  calls.section_body_tags == 1 and calls.section_body_fences == 1 and
  calls.section_body_tables == 1,
  "palette section-body-markup commands are miswired")
ui:run_palette_command("section-body-characters")
ui:run_palette_command("section-body-words")
ui:run_palette_command("section-body-lines")
ui:run_palette_command("section-body-paragraphs")
ui:run_palette_command("section-body-headings")
assert(calls.section_body_chars == 1 and calls.section_body_words == 1 and
  calls.section_body_lines == 1 and calls.section_body_paragraphs == 1 and
  calls.section_body_headings == 1,
  "palette section-body-stats commands are miswired")
ui:run_palette_command("section-body-strip-links")
ui:run_palette_command("section-body-strip-wiki")
ui:run_palette_command("section-body-strip-tags")
ui:run_palette_command("section-body-strip-emphasis")
ui:run_palette_command("section-body-strip-code")
assert(calls.section_body_strip_links == 1 and
  calls.section_body_strip_wiki == 1 and
  calls.section_body_strip_tags == 1 and
  calls.section_body_strip_emphasis == 1 and
  calls.section_body_strip_code == 1,
  "palette section-body-strip commands are miswired")
ui:run_palette_command("section-body-note")
ui:run_palette_command("section-body-tip")
ui:run_palette_command("section-body-important")
ui:run_palette_command("section-body-warning")
ui:run_palette_command("section-body-caution")
assert(calls.section_body_note == 1 and calls.section_body_tip == 1 and
  calls.section_body_important == 1 and calls.section_body_warning == 1 and
  calls.section_body_caution == 1, "palette section-body-callouts are miswired")
ui:run_palette_command("section-body-quote")
ui:run_palette_command("section-body-bullets")
ui:run_palette_command("section-body-ordered")
ui:run_palette_command("section-body-tasks")
ui:run_palette_command("section-body-plain")
assert(calls.section_body_quote == 1 and calls.section_body_bullets == 1 and
  calls.section_body_ordered == 1 and calls.section_body_tasks == 1 and
  calls.section_body_plain == 1, "palette section-body-prefix commands are miswired")
ui:run_palette_command("section-body-bold")
ui:run_palette_command("section-body-italic")
ui:run_palette_command("section-body-code")
ui:run_palette_command("section-body-strike")
ui:run_palette_command("section-body-highlight")
assert(calls.section_body_bold == 1 and calls.section_body_italic == 1 and
  calls.section_body_code == 1 and calls.section_body_strike == 1 and
  calls.section_body_highlight == 1, "palette section-body-style commands are miswired")
ui:run_palette_command("section-body-upper")
ui:run_palette_command("section-body-lower")
ui:run_palette_command("section-body-title")
ui:run_palette_command("section-body-sentence")
ui:run_palette_command("section-body-toggle")
assert(calls.section_body_upper == 1 and calls.section_body_lower == 1 and
  calls.section_body_title == 1 and calls.section_body_sentence == 1 and
  calls.section_body_toggle == 1, "palette section-body-case commands are miswired")
ui:run_palette_command("section-sort-alpha")
ui:run_palette_command("section-sort-reverse")
ui:run_palette_command("section-sort-length")
ui:run_palette_command("section-sort-words")
ui:run_palette_command("section-sort-alpha-desc")
ui:run_palette_command("section-sort-length-desc")
ui:run_palette_command("section-sort-words-desc")
ui:run_palette_command("section-sort-lines")
ui:run_palette_command("section-sort-lines-desc")
assert(calls.section_sort_alpha_desc == 1 and
  calls.section_sort_length_desc == 1 and calls.section_sort_words_desc == 1 and
  calls.section_sort_lines == 1 and calls.section_sort_lines_desc == 1,
  "palette section paragraph extra sorts are miswired")
ui:run_palette_command("section-dedupe")
assert(calls.section_sort_alpha == 1 and calls.section_sort_reverse == 1 and
  calls.section_sort_length == 1 and calls.section_sort_words == 1 and
  calls.section_dedupe == 1, "palette section-arrange commands are miswired")
ui:run_palette_command("section-strip-links")
ui:run_palette_command("section-strip-wiki")
ui:run_palette_command("section-strip-tags")
ui:run_palette_command("section-strip-emphasis")
ui:run_palette_command("section-strip-code")
assert(calls.section_strip_links == 1 and calls.section_strip_wiki == 1 and
  calls.section_strip_tags == 1 and calls.section_strip_emphasis == 1 and
  calls.section_strip_code == 1, "palette section-strip commands are miswired")
ui:run_palette_command("section-copy-markdown-links")
ui:run_palette_command("section-copy-wiki-links")
ui:run_palette_command("section-copy-tags")
ui:run_palette_command("section-copy-fences")
ui:run_palette_command("section-copy-tables")
assert(calls.section_copy_md_links == 1 and calls.section_copy_wiki_links == 1 and
  calls.section_copy_tags == 1 and calls.section_copy_fences == 1 and
  calls.section_copy_tables == 1, "palette section-markup exports are miswired")
ui:run_palette_command("section-markdown-links")
ui:run_palette_command("section-wiki-links")
ui:run_palette_command("section-tags")
ui:run_palette_command("section-code-fences")
ui:run_palette_command("section-table-rows")
assert(calls.section_md_links == 1 and calls.section_wiki_links == 1 and
  calls.section_tags == 1 and calls.section_code_fences == 1 and
  calls.section_table_rows == 1, "palette section-markup stats are miswired")
ui:run_palette_command("section-characters")
ui:run_palette_command("section-words")
ui:run_palette_command("section-lines")
ui:run_palette_command("section-longest-paragraph")
ui:run_palette_command("section-shortest-paragraph")
ui:run_palette_command("section-average-paragraph")
ui:run_palette_command("section-longest-paragraph-text")
ui:run_palette_command("section-paragraphs-per-heading")
assert(calls.section_longest_para == 1 and calls.section_shortest_para == 1 and
  calls.section_avg_para == 1 and calls.section_longest_para_text == 1 and
  calls.section_paras_per_heading == 1,
  "palette section-paragraph-stats commands are miswired")
ui:run_palette_command("section-paragraphs")
ui:run_palette_command("section-unique-words")
ui:run_palette_command("section-shortest-line")
ui:run_palette_command("section-average-line")
ui:run_palette_command("section-blank-lines")
ui:run_palette_command("section-nonblank-lines")
ui:run_palette_command("section-longest-line-text")
assert(calls.section_shortest_line == 1 and calls.section_avg_line == 1 and
  calls.section_blank_lines == 1 and calls.section_nonblank_lines == 1 and
  calls.section_longest_line_text == 1,
  "palette section-line-stats commands are miswired")
ui:run_palette_command("section-longest-line")
ui:run_palette_command("section-average-word-length")
ui:run_palette_command("section-longest-sentence")
ui:run_palette_command("section-shortest-sentence")
ui:run_palette_command("section-longest-sentence-text")
ui:run_palette_command("section-sentences-per-paragraph")
ui:run_palette_command("section-long-sentences")
assert(calls.section_longest_sentence == 1 and
  calls.section_shortest_sentence == 1 and
  calls.section_longest_sentence_text == 1 and
  calls.section_sentences_per_para == 1 and
  calls.section_long_sentences == 1,
  "palette section-sentence-stats commands are miswired")
ui:run_palette_command("section-sentences")
ui:run_palette_command("section-longest-word")
ui:run_palette_command("section-shortest-word")
ui:run_palette_command("section-average-sentence")
ui:run_palette_command("section-type-token")
ui:run_palette_command("section-second-word")
ui:run_palette_command("section-least-word")
ui:run_palette_command("section-hapax")
ui:run_palette_command("section-longest-word-length")
ui:run_palette_command("section-shortest-word-length")
assert(calls.section_second_word == 1 and calls.section_least_word == 1 and
  calls.section_hapax == 1 and calls.section_longest_word_length == 1 and
  calls.section_shortest_word_length == 1,
  "palette section-word-ranking commands are miswired")
ui:run_palette_command("section-common-word")
assert(calls.section_longest_word == 1 and calls.section_shortest_word == 1 and
  calls.section_avg_sentence == 1 and calls.section_ttr == 1 and
  calls.section_common_word == 1, "palette section-vocabulary commands are miswired")
ui:run_palette_command("section-reading-time")
assert(calls.section_unique == 1 and calls.section_longest == 1 and
  calls.section_avg_word == 1 and calls.section_sentences == 1 and
  calls.section_reading == 1, "palette section-metrics commands are miswired")
ui:run_palette_command("section-headings")
assert(calls.section_chars == 1 and calls.section_words == 1 and
  calls.section_lines == 1 and calls.section_paragraphs == 1 and
  calls.section_headings == 1, "palette section-stats commands are miswired")
ui:run_palette_command("section-vocab-frequency")
ui:run_palette_command("section-vocab-top")
ui:run_palette_command("section-vocab-alphabetical")
ui:run_palette_command("section-vocab-hapax")
ui:run_palette_command("section-vocab-json")
assert(calls.section_vocab_frequency == 1 and calls.section_vocab_top == 1 and
  calls.section_vocab_alpha == 1 and calls.section_vocab_hapax == 1 and
  calls.section_vocab_json == 1,
  "palette section-vocabulary exports are miswired")
ui:run_palette_command("section-copy-json")
ui:run_palette_command("section-copy-code")
ui:run_palette_command("section-copy-numbered")
ui:run_palette_command("section-copy-html-pre")
ui:run_palette_command("section-copy-fence")
assert(calls.section_copy_json == 1 and calls.section_copy_code == 1 and
  calls.section_copy_numbered == 1 and calls.section_copy_html == 1 and
  calls.section_copy_fence == 1, "palette section-copy formats are miswired")
ui:run_palette_command("section-copy")
ui:run_palette_command("section-duplicate")
ui:run_palette_command("section-delete")
assert(calls.section_start == 1 and calls.section_end == 1 and
  calls.section_copy == 1 and calls.section_duplicate == 1 and
  calls.section_delete == 1, "palette section commands are miswired")
ui:run_palette_command("paragraph-h1")
ui:run_palette_command("paragraph-h2")
ui:run_palette_command("paragraph-h3")
ui:run_palette_command("paragraph-h4")
ui:run_palette_command("paragraph-h5")
assert(calls.para_h1 == 1 and calls.para_h2 == 1 and calls.para_h3 == 1 and
  calls.para_h4 == 1 and calls.para_h5 == 1,
  "palette paragraph-heading commands are miswired")
ui:run_palette_command("paragraph-quote")
ui:run_palette_command("paragraph-bullets")
ui:run_palette_command("paragraph-ordered")
ui:run_palette_command("paragraph-tasks")
ui:run_palette_command("paragraph-plain")
ui:run_palette_command("paragraph-upper")
ui:run_palette_command("paragraph-lower")
ui:run_palette_command("paragraph-title")
ui:run_palette_command("paragraph-sentence")
ui:run_palette_command("paragraph-toggle")
ui:run_palette_command("paragraph-join-lines")
ui:run_palette_command("paragraph-normalize-spaces")
ui:run_palette_command("paragraph-split-sentences")
ui:run_palette_command("paragraph-wrap-72")
ui:run_palette_command("paragraph-wrap-80")
ui:run_palette_command("paragraph-bold")
ui:run_palette_command("paragraph-italic")
ui:run_palette_command("paragraph-code")
ui:run_palette_command("paragraph-strike")
ui:run_palette_command("paragraph-highlight")
assert(calls.para_bold == 1 and calls.para_italic == 1 and
  calls.para_code == 1 and calls.para_strike == 1 and
  calls.para_highlight == 1, "palette paragraph-style commands are miswired")
assert(calls.para_join == 1 and calls.para_normalize == 1 and
  calls.para_split_sent == 1 and calls.para_wrap72 == 1 and
  calls.para_wrap80 == 1, "palette paragraph-reflow commands are miswired")
assert(calls.para_upper == 1 and calls.para_lower == 1 and
  calls.para_title == 1 and calls.para_sentence == 1 and
  calls.para_toggle == 1, "palette paragraph-case commands are miswired")
assert(calls.para_quote == 1 and calls.para_bullets == 1 and
  calls.para_ordered == 1 and calls.para_tasks == 1 and
  calls.para_plain == 1, "palette paragraph-prefix commands are miswired")
assert(calls.para_up == 1 and calls.para_down == 1 and
  calls.para_merge_next == 1 and calls.para_merge_prev == 1 and
  calls.para_merge_all == 1, "palette paragraph-arrange commands are miswired")
assert(calls.para_duplicate == 1 and calls.para_delete == 1 and
  calls.para_reverse == 1 and calls.para_sort == 1 and
  calls.para_dedupe == 1, "palette paragraph-edit commands are miswired")
ui:run_palette_command("cursor-prev-paragraph")
ui:run_palette_command("cursor-word-start")
ui:run_palette_command("cursor-word-end")
ui:run_palette_command("cursor-next-sentence")
ui:run_palette_command("cursor-prev-sentence")
ui:run_palette_command("next-inline-link")
ui:run_palette_command("prev-inline-link")
ui:run_palette_command("next-wiki-link")
ui:run_palette_command("prev-wiki-link")
ui:run_palette_command("next-any-link")
ui:run_palette_command("prev-any-link")
assert(calls.inline_next == 1 and calls.inline_prev == 1 and
  calls.wiki_next == 1 and calls.wiki_prev == 1 and
  calls.link_any_next == 1 and calls.link_any_prev == 1,
  "palette link-motion commands are miswired")
assert(calls.cursor_prev_para == 1 and calls.cursor_word_start == 1 and
  calls.cursor_word_end == 1 and calls.cursor_next_sentence == 1 and
  calls.cursor_prev_sentence == 1, "palette sentence/paragraph motion is miswired")
assert(calls.cursor_cell_start == 1 and calls.cursor_cell_end == 1 and
  calls.cursor_next_line == 1 and calls.cursor_prev_line == 1 and
  calls.cursor_next_para == 1, "palette structural cursor motion is miswired")
assert(calls.cursor_start == 1 and calls.cursor_end == 1 and
  calls.cursor_nonblank == 1 and calls.cursor_next == 1 and
  calls.cursor_prev == 1, "palette cursor-motion commands are miswired")
assert(calls.first_line_word == 1 and calls.last_line_word == 1 and
  calls.line_words == 1 and calls.line_chars == 1 and
  calls.line_nonspace == 1, "palette line-metric insertion is miswired")
ui:run_palette_command("insert-toc")
ui:run_palette_command("insert-outline")
ui:run_palette_command("insert-h1-count")
ui:run_palette_command("insert-h2-count")
ui:run_palette_command("insert-h3-count")
ui:run_palette_command("insert-h4-count")
ui:run_palette_command("insert-heading-trail")
ui:run_palette_command("insert-current-heading")
ui:run_palette_command("insert-current-heading-level")
ui:run_palette_command("insert-parent-heading")
ui:run_palette_command("insert-heading-md-link")
ui:run_palette_command("insert-heading-wiki-link")
ui:run_palette_command("insert-heading-reference")
ui:run_palette_command("copy-heading-anchor")
ui:run_palette_command("copy-heading-wiki")
ui:run_palette_command("copy-heading-reference")
ui:run_palette_command("copy-heading-trail")
ui:run_palette_command("copy-heading-text")
ui:run_palette_command("copy-parent-heading")
assert(calls.copy_heading_wiki == 1 and calls.copy_heading_ref == 1 and
  calls.copy_heading_trail == 1 and calls.copy_heading_text == 1 and
  calls.copy_parent_heading == 1,
  "palette heading-copy variants are miswired")
ui:run_palette_command("copy-heading-link")
assert(calls.heading_md_link == 1 and calls.heading_wiki_link == 1 and
  calls.heading_reference == 1 and calls.copy_heading_anchor == 1 and
  calls.copy_heading_link == 1, "palette heading-link commands are miswired")
ui:run_palette_command("insert-heading-anchor")
assert(calls.heading_trail == 1 and calls.current_heading == 1 and
  calls.current_heading_level == 1 and calls.parent_heading == 1 and
  calls.heading_anchor == 1, "palette current-heading commands are miswired")
ui:run_palette_command("insert-h6-count")
ui:run_palette_command("insert-major-heading-count")
ui:run_palette_command("insert-deepest-heading")
ui:run_palette_command("insert-shallowest-heading")
ui:run_palette_command("insert-common-heading")
assert(calls.h6_count == 1 and calls.major_count == 1 and
  calls.deepest_heading == 1 and calls.shallowest_heading == 1 and
  calls.common_heading == 1, "palette heading-level stats are miswired")
ui:run_palette_command("insert-h5-count")
assert(calls.h1_count == 1 and calls.h2_count == 1 and calls.h3_count == 1 and
  calls.h4_count == 1 and calls.h5_count == 1,
  "palette heading-level counts are miswired")
ui:run_palette_command("insert-heading-count")
ui:run_palette_command("insert-first-heading")
ui:run_palette_command("insert-last-heading")
ui:run_palette_command("insert-wiki-list")
ui:run_palette_command("insert-wiki-inline")
ui:run_palette_command("insert-wiki-count")
ui:run_palette_command("insert-first-wiki")
ui:run_palette_command("insert-last-wiki")
ui:run_palette_command("insert-tag-list")
ui:run_palette_command("insert-tag-inline")
ui:run_palette_command("insert-tag-frequency")
ui:run_palette_command("insert-first-tag")
ui:run_palette_command("insert-last-tag")
ui:run_palette_command("insert-task-total")
ui:run_palette_command("insert-task-done")
ui:run_palette_command("insert-task-open")
ui:run_palette_command("insert-task-percent")
ui:run_palette_command("insert-task-summary")
assert(calls.task_total == 1 and calls.task_done == 1 and
  calls.task_open == 1 and calls.task_percent == 1 and
  calls.task_summary == 1, "palette task-statistics insertion is miswired")
assert(calls.tag_list == 1 and calls.tag_inline == 1 and
  calls.tag_frequency == 1 and calls.first_tag == 1 and
  calls.last_tag == 1, "palette tag insertion is miswired")
assert(calls.wiki_list == 1 and calls.wiki_inline == 1 and
  calls.wiki_count == 1 and calls.first_wiki == 1 and
  calls.last_wiki == 1, "palette wiki-link insertion is miswired")
assert(calls.insert_toc == 1 and calls.insert_outline == 1 and
  calls.heading_count == 1 and calls.first_heading == 1 and
  calls.last_heading == 1, "palette heading insertion is miswired")
assert(calls.cursor_line == 1 and calls.cursor_col == 1 and
  calls.line_text == 1 and calls.cell_words == 1 and
  calls.cell_lines == 1, "palette cursor metrics are miswired")
assert(calls.insert_nb_path == 1 and calls.insert_save_dir == 1 and
  calls.insert_exports_dir == 1 and calls.insert_title_text == 1 and
  calls.insert_cell_kind == 1, "palette environment-insert commands are miswired")
ui:run_palette_command("insert-cell-count")
ui:run_palette_command("insert-code-count")
ui:run_palette_command("insert-markdown-count")
ui:run_palette_command("insert-line-count")
ui:run_palette_command("insert-char-count")
assert(calls.insert_cell_count == 1 and calls.insert_code_count == 1 and
  calls.insert_markdown_count == 1 and calls.insert_line_count == 1 and
  calls.insert_char_count == 1, "palette statistics-insert commands are miswired")
ui:run_palette_command("insert-output-count")
ui:run_palette_command("insert-error-count")
ui:run_palette_command("insert-scene-count")
ui:run_palette_command("insert-widget-count")
ui:run_palette_command("insert-tag-count")
assert(calls.insert_output_count == 1 and calls.insert_error_count == 1 and
  calls.insert_scene_count == 1 and calls.insert_widget_count == 1 and
  calls.insert_tag_count == 1,
  "palette content-statistics commands are miswired")
ui:run_palette_command("list-indent")
ui:run_palette_command("list-outdent")
ui:run_palette_command("list-to-ordered")
ui:run_palette_command("list-to-bullet")
ui:run_palette_command("list-renumber")
assert(calls.list_indent == 0 and calls.list_ordered == 1 and
  calls.list_bullet == 1 and calls.list_renumber == 1,
  "palette list-edit commands are miswired")
ui:run_palette_command("move-line-up")
ui:run_palette_command("move-line-down")
assert(calls.shift_line == 0, "palette line-move commands are miswired")
ui:run_palette_command("duplicate-line-above")
ui:run_palette_command("delete-line")
ui:run_palette_command("join-line-previous")
ui:run_palette_command("blank-line-above")
ui:run_palette_command("blank-line-below")
assert(calls.dup_above == 1 and calls.delete_line == 1 and
  calls.join_previous_line == 1 and calls.blank_above == 1 and
  calls.blank_below == 1, "palette line-edit commands are miswired")
ui:run_palette_command("duplicate-line")
assert(calls.duplicate_line == 2, "palette duplicate-line is miswired")
ui:run_palette_command("indent-line")
ui:run_palette_command("outdent-line")
assert(calls.indent_line == 0, "palette indent commands are miswired")
notebook:select(2)
notebook.cells[2].source = "alpha beta"
notebook.cells[2].cursor = #notebook.cells[2].source + 1
ui:run_palette_command("delete-word-back")
assert(notebook.cells[2].source == "alpha ",
  "palette delete-word-back is miswired")
notebook.cells[2].source = "alpha beta"
notebook.cells[2].cursor = 1
ui:run_palette_command("delete-word-forward")
assert(notebook.cells[2].source == "beta",
  "palette delete-word-forward is miswired")
notebook.cells[2].source = "a\nb"
notebook.cells[2].cursor = 1
ui:run_palette_command("cell-end")
assert(notebook.cells[2].cursor == 4, "palette cell-end is miswired")
ui:run_palette_command("cell-start")
assert(notebook.cells[2].cursor == 1, "palette cell-start is miswired")
notebook.cells[2].source = "a\nb"
ui:run_palette_command("join-line")
assert(notebook.cells[2].source == "a b", "palette join-line is miswired")
ui:run_palette_command("go-to-line")
assert(ui.show_cell_prompt and ui.cell_prompt_kind == "line",
  "palette go-to-line did not open the line prompt")
ui:keypressed("escape")
ui:run_palette_command("close-others")
assert(calls.close_others == 2, "palette close-others is miswired")
ui:run_palette_command("move-tab-left")
ui:run_palette_command("move-tab-right")
assert(calls.move_tab == 0, "palette tab-move commands are miswired")
ui:run_palette_command("close-tabs-left")
assert(calls.close_side == 1 and calls.close_side_name == "left",
  "palette close-tabs-left is miswired")
ui:run_palette_command("close-tabs-right")
assert(calls.close_side == 2 and calls.close_side_name == "right",
  "palette close-tabs-right is miswired")
ui:run_palette_command("tree-sort")
assert(calls.cycle_sort == 1, "palette tree-sort is miswired")
ui:open_tree()
assert(ui.show_tree, "open_tree did not show the filetree")
ui:keypressed("down")
assert(ui.tree_selected == 2, "filetree Down did not move the selection")
ui:keypressed("right")
assert(app.tree_expanded["notebooks/work"] == true,
  "filetree Right did not expand the folder")
ui:keypressed("left")
assert(app.tree_expanded["notebooks/work"] == false,
  "filetree Left did not collapse the folder")
ui:keypressed("down")
assert(ui.tree_selected == 2, "filetree Down exceeded the item count")
ui:keypressed("home")
assert(ui.tree_selected == 1, "filetree Home did not jump to the first row")
ui:keypressed("end")
assert(ui.tree_selected == 2, "filetree End did not jump to the last row")
ui:keypressed("up")
ui:keypressed("return")
assert(calls.open_path == 1 and not ui.show_tree,
  "filetree Enter did not open the selected file")
ui.tree_selected = 2
assert(ui:tree_parent_path() == "notebooks/work",
  "tree_parent_path did not choose the selected folder")
ui:open_tree()
ui.tree_selected = 2
ui.tree_rects = { { x = 0, y = 0, w = 20, h = 20, action = "new" } }
ui:mousepressed(5, 5, 1)
assert(ui.rename_prompt ~= nil and
  ui.rename_prompt.kind == "new-notebook",
  "New notebook did not open the name prompt")
ui:keypressed("return")
assert(calls.new_notebook == 1 and calls.new_folder == "notebooks/work" and
  calls.new_name == "untitled",
  "New notebook did not use the selected folder and name")
ui.show_tree = false
ui.folder_prompt = { value = "child", parent = "notebooks/work" }
ui:keypressed("return")
assert(calls.create_folder == 1 and calls.folder_parent == "notebooks/work",
  "folder creation did not inherit the selected folder")
ui.rename_prompt = {
  old = "notebooks/work", value = "renamed", kind = "folder",
}
ui:keypressed("return")
assert(calls.rename_folder == 1, "folder rename prompt was miswired")
ui.confirm_delete = {
  name = "work", path = "notebooks/work", kind = "folder",
}
ui:keypressed("return")
assert(calls.delete_path == 1, "folder delete confirmation was miswired")
ui:run_palette_command("tree-expand-all")
ui:run_palette_command("tree-collapse-all")
assert(calls.expand_folders == 0,
  "palette folder expand/collapse commands are miswired")
ui:run_palette_command("go-to-cell")
assert(ui.show_cell_prompt, "palette go-to-cell did not open the prompt")
ui:keypressed("escape")
ui:run_palette_command("restart-run-all")
assert(calls.restart == 2, "palette restart-run-all is miswired")
ui:run_palette_command("collapse-headings")
ui:run_palette_command("expand-headings")
assert(calls.collapse == 0, "palette heading-fold commands are miswired")

ui:keypressed("f11")
assert(ui.show_outline, "F11 does not open the outline")
ui:textinput("TWO")
assert(#ui.outline_matches == 1, "outline filter did not narrow to one heading")
ui:keypressed("return")
assert(notebook.active == 3, "outline Enter did not jump to the heading")
assert(not ui.show_outline, "outline did not close after a jump")

ui:keypressed("t", { ctrl = true })
assert(ui.show_tags, "Ctrl+T does not open the tag index")
ui:textinput("ALP")
assert(#ui.tag_entries == 1, "tag filter did not narrow to one tag")
ui:keypressed("return")
assert(not ui.show_tags, "tag Enter did not close the overlay")
assert(ui.find_query == "#alpha", "tag Enter did not open the tag search")
ui:keypressed("escape")
assert(not ui.show_find, "find overlay did not close")

local original_search_cell = notebook.cells[2].source
local original_markdown = notebook.cells[4].source
local needle_lines = {}
for line = 1, 15 do needle_lines[line] = "needle " .. line end
notebook.cells[2].source = table.concat(needle_lines, "\n")
notebook.cells[4].source = "needle prose"
ui:open_find()
ui.find_query = "needle"
ui:update_find()
assert(#ui.find_results == 16, "find did not collect every matching row")
ui:keypressed("pagedown")
assert(ui.find_selected == 11 and ui.find_offset == 6,
  "find PageDown did not advance one page")
ui:keypressed("home")
assert(ui.find_selected == 1 and ui.find_offset == 0,
  "find Home did not return to the first row")
ui:keypressed("end")
assert(ui.find_selected == 16 and ui.find_offset == 6,
  "find End did not jump to the last page")
ui:keypressed("k", { alt = true })
assert(ui.find_kind == "code" and #ui.find_results == 15,
  "find Alt+K did not select code cells")
ui:keypressed("k", { alt = true })
assert(ui.find_kind == "markdown" and #ui.find_results == 1,
  "find Alt+K did not select markdown cells")
ui:keypressed("k", { alt = true })
assert(ui.find_kind == "all" and #ui.find_results == 16,
  "find Alt+K did not return to all cells")
ui.find_rects = { { x = 0, y = 0, w = 20, h = 20, index = 11 } }
ui:mousepressed(5, 5, 1)
assert(not ui.show_find and notebook.active == 2,
  "clicking a paged find result did not open it")

ui:open_global_find()
ui.global_find_query = "needle"
ui:update_global_find()
assert(#ui.global_find_results == 16,
  "global find did not collect every matching row")
ui:keypressed("pagedown")
assert(ui.global_find_selected == 11 and ui.global_find_offset == 6,
  "global find PageDown did not advance one page")
ui:keypressed("k", { alt = true })
assert(ui.global_find_kind == "code" and
  #ui.global_find_results == 15,
  "global find Alt+K did not select code cells")
ui:keypressed("escape")
notebook.cells[2].source = original_search_cell
notebook.cells[4].source = original_markdown
notebook:select(4)
ui:keypressed("l", { ctrl = true, alt = true })
ui:textinput("2")
ui:keypressed("return")
local line_two = notebook.cells[4].source:find("\n", 1, true) + 1
assert(notebook.cells[4].cursor == line_two,
  "Ctrl+Alt+L did not move the caret to line 2")
assert(not ui.show_cell_prompt, "line prompt did not close")

notebook:select(2)
notebook.cells[2].source = "alpha beta"
notebook.cells[2].cursor = 1
ui:keypressed("right", { ctrl = true })
assert(notebook.cells[2].cursor == 7,
  "Ctrl+Right did not move to the next word")
ui:keypressed("left", { ctrl = true })
assert(notebook.cells[2].cursor == 1,
  "Ctrl+Left did not move to the previous word")
notebook.cells[2].cursor = #notebook.cells[2].source + 1
ui:keypressed("backspace", { ctrl = true })
assert(notebook.cells[2].source == "alpha ",
  "Ctrl+Backspace did not delete the previous word")
notebook.cells[2].source = "alpha beta"
notebook.cells[2].cursor = 1
ui:keypressed("delete", { ctrl = true })
assert(notebook.cells[2].source == "beta",
  "Ctrl+Delete did not delete the next word")
notebook.cells[2].source = "a\nb"
notebook.cells[2].cursor = 2
ui:keypressed("home", { ctrl = true })
assert(notebook.cells[2].cursor == 1, "Ctrl+Home did not go to cell start")
ui:keypressed("end", { ctrl = true })
assert(notebook.cells[2].cursor == 4, "Ctrl+End did not go to cell end")
notebook.cells[2].source = "alpha\n  beta"
notebook.cells[2].cursor = 3
ui:keypressed("j", { ctrl = true })
assert(notebook.cells[2].source == "alpha beta",
  "Ctrl+J did not join the next line")

ui.link_rects = { { x = 0, y = 0, w = 20, h = 20, target = "Two" } }
ui:mousepressed(5, 5, 1)
assert(calls.open_title == 1, "clicking a wiki link did not open its title")

notebook.cells[4].source = "- [ ] task"
ui.link_rects = {}
ui.task_rects = { { x = 0, y = 0, w = 20, h = 20, cell = 4, line = 1 } }
ui:mousepressed(5, 5, 1)
assert(notebook.cells[4].source == "- [x] task",
  "clicking a preview task marker did not check it")
assert(app.status == "checked task", "task click status is wrong")

ui:run_palette_command("move-up")
ui:keypressed("f1")
ui.palette_query = ""
local palette_items = ui:palette_commands()
assert(palette_items[1].id == "move-up",
  "recent palette command was not moved to the top")
assert(#palette_items > 12, "palette fixture is too short for paging")
ui:keypressed("pagedown")
assert(ui.palette_selected == 13 and ui.palette_offset == 12,
  "palette PageDown did not advance one page")
ui:keypressed("home")
assert(ui.palette_selected == 1 and ui.palette_offset == 0,
  "palette Home did not return to the first command")
ui:keypressed("end")
assert(ui.palette_selected == #palette_items,
  "palette End did not select the last command")
ui:keypressed("escape")

ui.tag_entries = {}
for index = 1, 12 do
  ui.tag_entries[index] = { tag = "t" .. index, count = 1, notebooks = {} }
end
ui.show_tags = true
ui.tag_selected = 1
ui:keypressed("pagedown")
assert(ui.tag_selected == 11 and ui.tag_offset == 2,
  "tag PageDown did not advance one page")
ui:keypressed("home")
assert(ui.tag_selected == 1 and ui.tag_offset == 0,
  "tag Home did not return to the first tag")
ui.show_tags = false

ui.outline_matches = {}
for index = 1, 15 do
  ui.outline_matches[index] = { index = index, level = 1,
    text = "Heading " .. index, collapsed = false }
end
ui.show_outline = true
ui.outline_selected = 1
ui:keypressed("pagedown")
assert(ui.outline_selected == 13 and ui.outline_offset == 3,
  "outline PageDown did not advance one page")
ui:keypressed("home")
assert(ui.outline_selected == 1 and ui.outline_offset == 0,
  "outline Home did not return to the first heading")
ui.show_outline = false

local base_library_items = app.library_items
app.library_items = function(self, query)
  local items = {}
  for index = 1, 20 do
    items[index] = { path = "notebooks/n" .. index .. ".luanb",
      name = "n" .. index .. ".luanb", kind = "file", depth = 0 }
  end
  return items
end
ui:open_tree()
ui:keypressed("pagedown")
assert(ui.tree_selected == 15 and ui.tree_offset == 6,
  "filetree PageDown did not advance one page")
ui:keypressed("home")
assert(ui.tree_selected == 1 and ui.tree_offset == 0,
  "filetree Home did not return to the first row")
ui.show_tree = false
app.library_items = base_library_items

print("workflow shortcut tests ok")
