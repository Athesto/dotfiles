-- Navigation — VLC 3.x Lua Extension
-- Compact panel for chapters, persistent .cap.txt bookmarks, customizable playback
-- speed presets, quick seeks, and subtitle switching, with local settings.
--
-- Author:  Athesto
-- License: MIT
-- Source:  https://github.com/Athesto/dotfiles/tree/main/vlc/extensions
--
-- Install (place or symlink in VLC's lua/extensions/ directory, then restart VLC):
--   macOS:   ~/Library/Application Support/org.videolan.vlc/lua/extensions/
--   Windows: %APPDATA%\vlc\lua\extensions\
--   Linux:   ~/.local/share/vlc/lua/extensions/

----------------------------------------------------------------------------------------
-- MODULE, METADATA AND STATE
----------------------------------------------------------------------------------------

local M = {}

local VERSION = "1.2.0"
local LICENSE = "MIT"
local AUTHOR = "Athesto"
local REPO_URL = "https://github.com/Athesto/dotfiles/tree/main/vlc/extensions"

local DEFAULT_PAGE_SIZE = 12
local MIN_PAGE_SIZE = 1
local MAX_PAGE_SIZE = 50
local DEFAULT_RATE_STEP = 0.10
local MIN_RATE_STEP = 0.05
local MAX_RATE_STEP = 1.00
local MIN_RATE = 0.25
local MAX_RATE = 4.00
local MIN_RATE_PCT = 25
local MAX_RATE_PCT = 400
local RATE_SYNC_TOLERANCE = 0.02
local PRESET_COUNT = 4
local DEFAULT_SPEED_PRESETS = { 0.50, 0.80, 1.50, 2.00 }
local MAX_STATUS_CHARS = 22
local MAX_CHAPTER_CHARS = 48
local MAX_SUB_CHARS = 34
local MAX_BOOKMARK_CHARS = 28

local dlg = nil
local widgets = {}
local chapters = {}
local subtitles = {}
local chapter_source = "none" -- "vlc" | "cap" | "none"
local page_size = DEFAULT_PAGE_SIZE
local rate_step = DEFAULT_RATE_STEP
local speed_presets = { 0.50, 0.80, 1.50, 2.00 }
local current_page = 1
local last_uri = nil
local last_rate_pct = nil
local bookmark_cap_path = nil
local bookmark_seconds = 0
local bookmark_items = {}
local active_view = "main" -- "main" | "bookmarks" | "settings"

function M.descriptor()
    return {
        title = "Navigation",
        version = VERSION,
        author = AUTHOR,
        url = REPO_URL,
        shortdesc = "Chapters, bookmarks, speed & subtitles",
        description = "Compact VLC panel for chapters, persistent .cap.txt " ..
            "bookmarks, customizable speed presets, quick seeks, and subtitles.",
        capabilities = { "input-listener", "meta-listener" }
    }
end

----------------------------------------------------------------------------------------
-- LIFECYCLE (VLC hooks)
----------------------------------------------------------------------------------------

function M.activate()
    active_view = "main"
    current_page = 1
    M._load_config()
    M.refresh_all()
end

function M.deactivate()
    if dlg then
        dlg:delete()
        dlg = nil
    end
    widgets = {}
    chapters = {}
    subtitles = {}
    chapter_source = "none"
    current_page = 1
    last_uri = nil
    last_rate_pct = nil
    bookmark_cap_path = nil
    bookmark_seconds = 0
    bookmark_items = {}
    active_view = "main"
end

function M.close()
    local vlc = M._vlc()
    if vlc and vlc.deactivate then
        vlc.deactivate()
    end
end

function M.input_changed()
    if active_view ~= "main" then
        return
    end
    current_page = 1
    last_rate_pct = nil
    M.refresh_all()
end

function M.meta_changed()
    if active_view ~= "main" then
        return
    end
    local input = M._get_input()
    local uri = M._get_item_info()
    if uri ~= last_uri then
        current_page = 1
        last_rate_pct = nil
        M.refresh_all()
        return
    end
    if #chapters == 0 and input and #M._load_embedded_chapters(input) > 0 then
        current_page = 1
        M.refresh_all()
        return
    end
    M._update_speed_label(input)
end

----------------------------------------------------------------------------------------
-- UI LAYOUTS (main panel, bookmarks view, settings view)
----------------------------------------------------------------------------------------

function M._rebuild_dialog(name, active_idx)
    local vlc = M._vlc()
    if not (vlc and vlc.dialog) then
        return
    end
    if dlg then
        dlg:delete()
        dlg = nil
    end

    local has_pages = #chapters > page_size
    dlg = vlc.dialog("Navigation")
    widgets = {}
    active_view = "main"
    local input = M._get_input()

    -- Row 1: active media summary + bookmarks + settings + refresh (5-column grid)
    widgets.status_label = dlg:add_label(M._format_status_text(name), 1, 1, 2, 1)
    dlg:add_button("★", M.open_bookmarks, 3, 1, 1, 1)
    dlg:add_button("⚙", M.open_settings, 4, 1, 1, 1)
    dlg:add_button("↻", M.refresh_all, 5, 1, 1, 1)

    -- Chapter rows: 1 full-width button per chapter on the current page
    local row = 2
    if #chapters == 0 then
        dlg:add_label("(No chapters detected)", 1, row, 5, 1)
        row = row + 1
    else
        local start_idx = (current_page - 1) * page_size + 1
        local end_idx = math.min(#chapters, start_idx + page_size - 1)
        for idx = start_idx, end_idx do
            local chap_idx = idx
            local title = M._truncate(chapters[idx].label, MAX_CHAPTER_CHARS)
            local label = string.format("%02d. %s", idx, title)
            local on_click = function() M._jump_to_chapter(chap_idx) end
            dlg:add_button(label, on_click, 1, row, 5, 1)
            row = row + 1
        end
    end

    -- Chapter & page nav row: [«] [◀] #01/13 [▶] [»] (cols 1 & 5 only if paginated)
    if #chapters > 0 then
        if has_pages then
            dlg:add_button("«", M.prev_page, 1, row, 1, 1)
        end
        dlg:add_button("◀", M.prev_chapter, 2, row, 1, 1)
        local chap_text = M._format_chapter_counter(active_idx)
        widgets.chapter_label = dlg:add_label(chap_text, 3, row, 1, 1)
        dlg:add_button("▶", M.next_chapter, 4, row, 1, 1)
        if has_pages then
            dlg:add_button("»", M.next_page, 5, row, 1, 1)
        end
        row = row + 1
    end

    -- Speed readout + fine step row: centered on cols 2-4
    dlg:add_button("−", function() M.step_rate(-rate_step) end, 2, row, 1, 1)
    widgets.speed_label = dlg:add_label(M._format_speed_text(input), 3, row, 1, 1)
    dlg:add_button("+", function() M.step_rate(rate_step) end, 4, row, 1, 1)
    row = row + 1

    -- Speed presets row: preset1 preset2 | 1x | preset3 preset4
    local p = speed_presets
    dlg:add_button(M._format_preset(p[1]), function() M.set_rate(p[1]) end, 1, row, 1, 1)
    dlg:add_button(M._format_preset(p[2]), function() M.set_rate(p[2]) end, 2, row, 1, 1)
    dlg:add_button("1x", function() M.set_rate(1.00) end, 3, row, 1, 1)
    dlg:add_button(M._format_preset(p[3]), function() M.set_rate(p[3]) end, 4, row, 1, 1)
    dlg:add_button(M._format_preset(p[4]), function() M.set_rate(p[4]) end, 5, row, 1, 1)
    row = row + 1

    -- Transport row: -30s -10s | ▶ ❚❚ | +10s +30s
    dlg:add_button("-30s", function() M.seek_by(-30) end, 1, row, 1, 1)
    dlg:add_button("-10s", function() M.seek_by(-10) end, 2, row, 1, 1)
    dlg:add_button("▶ ❚❚", M.toggle_play_pause, 3, row, 1, 1)
    dlg:add_button("+10s", function() M.seek_by(10) end, 4, row, 1, 1)
    dlg:add_button("+30s", function() M.seek_by(30) end, 5, row, 1, 1)
    row = row + 1

    -- Bottom row: Sub ✓ (1) + Subtitles (2-3 + Pg X/Y in 5, or 2-5 without pages)
    dlg:add_button("Sub ✓", M.apply_subtitle, 1, row, 1, 1)
    widgets.sub_dropdown = dlg:add_dropdown(2, row, has_pages and 2 or 4, 1)
    M._render_subtitles(input)
    if has_pages then
        local page_text = string.format("Pg %d/%d", current_page, M._total_pages())
        dlg:add_label(page_text, 5, row, 1, 1)
    end

    if dlg.show then
        pcall(dlg.show, dlg)
    end
end

function M._build_bookmarks_dialog(status_msg)
    local vlc = M._vlc()
    if not (vlc and vlc.dialog) then
        return
    end
    if dlg then
        dlg:delete()
        dlg = nil
    end

    dlg = vlc.dialog("Navigation - Bookmarks")
    widgets = {}
    active_view = "bookmarks"

    dlg:add_button("← Back", M.return_from_bookmarks, 1, 1, 1, 1)
    dlg:add_label("Add bookmark (.cap.txt)", 2, 1, 2, 1)
    dlg:add_label(" ", 4, 1, 1, 1)

    widgets.bm_input = dlg:add_text_input("", 1, 2, 3, 1)

    local at_text = "At " .. M._format_hms(bookmark_seconds)
    dlg:add_button("↻ Now", M.refresh_bookmark_time, 1, 3, 1, 1)
    widgets.bm_time_label = dlg:add_label(at_text, 2, 3, 1, 1)
    dlg:add_button("+ Add", M.add_bookmark, 3, 3, 1, 1)

    local msg = status_msg or ""
    if msg == "" and not bookmark_cap_path then
        msg = "No local media file open."
    elseif msg == "" and #bookmark_items == 0 and chapter_source == "vlc" then
        msg = ".cap.txt overrides embedded."
    end
    widgets.bm_msg = dlg:add_label(msg, 1, 4, 3, 1)

    if #bookmark_items > 0 then
        dlg:add_label("Remove bookmark", 1, 5, 3, 1)
        widgets.bm_dropdown = dlg:add_dropdown(1, 6, 3, 1)
        M._render_bookmarks_dropdown()
        dlg:add_button("Del", M.delete_bookmark, 3, 7, 1, 1)
    end

    if dlg.show then
        pcall(dlg.show, dlg)
    end
end

function M._build_settings_dialog()
    local vlc = M._vlc()
    if not (vlc and vlc.dialog) then
        return
    end
    if dlg then
        dlg:delete()
        dlg = nil
    end

    dlg = vlc.dialog("Navigation - Settings")
    widgets = {}
    active_view = "settings"

    dlg:add_button("← Back", M.return_to_main, 1, 1, 1, 1)
    dlg:add_label("Preferences (navigation.conf)", 2, 1, 2, 1)

    dlg:add_label("Chapters per page (1-50):", 1, 2, 2, 1)
    widgets.page_input = dlg:add_text_input(tostring(page_size), 3, 2, 1, 1)

    dlg:add_label("Speed step (0.05-1):", 1, 3, 2, 1)
    widgets.step_input = dlg:add_text_input(M._format_step(rate_step), 3, 3, 1, 1)

    dlg:add_label("4 speeds (0.25-4, CSV):", 1, 4, 2, 1)
    widgets.presets_input = dlg:add_text_input(
        M._format_presets(speed_presets), 3, 4, 1, 1
    )

    dlg:add_button("Defaults", M.reset_settings_defaults, 2, 5, 1, 1)
    dlg:add_button("Save", M.save_settings, 3, 5, 1, 1)
    widgets.settings_msg = dlg:add_label("", 1, 6, 3, 1)

    dlg:add_label("About", 1, 7, 3, 1)
    local about_text = string.format(
        "Navigation v%s · %s (%s)", VERSION, AUTHOR, LICENSE
    )
    dlg:add_label(about_text, 1, 8, 2, 1)
    dlg:add_button("GitHub ↗", M.open_repo, 3, 8, 1, 1)

    if dlg.show then
        pcall(dlg.show, dlg)
    end
end

----------------------------------------------------------------------------------------
-- COMMANDS (high-level user actions)
----------------------------------------------------------------------------------------

function M.refresh_all()
    M._load_config()
    local input = M._get_input()
    local uri, name = M._get_item_info()
    if uri ~= last_uri then
        last_rate_pct = nil
    end
    last_uri = uri

    M._load_chapters(input, uri)
    M._load_subtitles(input)

    local active_idx = M._get_active_chapter_index(input)
    local max_page = M._total_pages()
    if active_idx then
        current_page = math.floor((active_idx - 1) / page_size) + 1
    end
    current_page = math.max(1, math.min(max_page, current_page))

    M._rebuild_dialog(name, active_idx)
end

function M.open_bookmarks()
    local input = M._get_input()
    local uri = M._get_item_info()
    bookmark_cap_path = M._cap_path_from_uri(uri)
    bookmark_seconds = M._get_current_seconds(input)
    bookmark_items = bookmark_cap_path and M._parse_cap_file(bookmark_cap_path) or {}
    M._build_bookmarks_dialog("")
end

function M.refresh_bookmark_time()
    local input = M._get_input()
    bookmark_seconds = M._get_current_seconds(input)
    if widgets.bm_time_label then
        widgets.bm_time_label:set_text("At " .. M._format_hms(bookmark_seconds))
    end
    if widgets.bm_msg then
        widgets.bm_msg:set_text("Timestamp updated.")
    end
    M._update_dialog()
end

function M.add_bookmark()
    if not bookmark_cap_path then
        if widgets.bm_msg then
            widgets.bm_msg:set_text("Open a local media file first.")
            M._update_dialog()
        end
        return
    end
    local raw = ""
    if widgets.bm_input then
        local ok, txt = pcall(widgets.bm_input.get_text, widgets.bm_input)
        if ok and txt then
            raw = txt
        end
    end
    local clean_title = M._trim(raw:gsub("[\r\n]+", " "))
    if clean_title == "" then
        clean_title = string.format("Bookmark %02d", #bookmark_items + 1)
    end

    local updated = {}
    for i, item in ipairs(bookmark_items) do
        updated[i] = item
    end
    updated[#updated + 1] = {
        kind = "cap",
        seconds = bookmark_seconds,
        title = clean_title,
        label = string.format("%s %s", M._format_time(bookmark_seconds), clean_title)
    }
    table.sort(updated, function(a, b) return a.seconds < b.seconds end)

    if not M._write_cap_file(bookmark_cap_path, updated) then
        if widgets.bm_msg then
            widgets.bm_msg:set_text("Could not write .cap.txt file.")
            M._update_dialog()
        end
        return
    end
    bookmark_items = M._parse_cap_file(bookmark_cap_path)
    local msg = "Saved at " .. M._format_hms(bookmark_seconds)
    M._build_bookmarks_dialog(msg)
end

function M.delete_bookmark()
    if not (bookmark_cap_path and widgets.bm_dropdown and #bookmark_items > 0) then
        return
    end
    local ok, selected_idx = pcall(widgets.bm_dropdown.get_value, widgets.bm_dropdown)
    if not ok or type(selected_idx) ~= "number" or not bookmark_items[selected_idx] then
        return
    end
    local updated = {}
    for i, item in ipairs(bookmark_items) do
        if i ~= selected_idx then
            updated[#updated + 1] = item
        end
    end
    if not M._write_cap_file(bookmark_cap_path, updated) then
        if widgets.bm_msg then
            widgets.bm_msg:set_text("Could not update .cap.txt file.")
            M._update_dialog()
        end
        return
    end
    bookmark_items = M._parse_cap_file(bookmark_cap_path)
    M._build_bookmarks_dialog("Bookmark deleted.")
end

function M.return_from_bookmarks()
    M.refresh_all()
end

function M.open_settings()
    M._build_settings_dialog()
end

function M.open_repo()
    if package.config:sub(1, 1) == "\\" then
        os.execute('start "" "' .. REPO_URL .. '"')
        return
    end
    if M._is_macos() then
        os.execute('open "' .. REPO_URL .. '" >/dev/null 2>&1')
        return
    end
    os.execute('xdg-open "' .. REPO_URL .. '" >/dev/null 2>&1 &')
end

function M.reset_settings_defaults()
    if widgets.page_input then
        local page_txt = tostring(DEFAULT_PAGE_SIZE)
        pcall(widgets.page_input.set_text, widgets.page_input, page_txt)
    end
    if widgets.step_input then
        local step_txt = M._format_step(DEFAULT_RATE_STEP)
        pcall(widgets.step_input.set_text, widgets.step_input, step_txt)
    end
    if widgets.presets_input then
        local presets_txt = M._format_presets(DEFAULT_SPEED_PRESETS)
        pcall(widgets.presets_input.set_text, widgets.presets_input, presets_txt)
    end
    if widgets.settings_msg then
        widgets.settings_msg:set_text("Defaults loaded. Click Save to apply.")
    end
    M._update_dialog()
end

function M.save_settings()
    if not (widgets.page_input and widgets.step_input and widgets.presets_input) then
        return
    end
    local ok_p, raw_page = pcall(widgets.page_input.get_text, widgets.page_input)
    local ok_s, raw_step = pcall(widgets.step_input.get_text, widgets.step_input)
    local ok_r, raw_presets = pcall(
        widgets.presets_input.get_text, widgets.presets_input
    )
    local clean_step = ok_s and M._trim(raw_step):gsub(",", ".") or ""
    local parsed_page = ok_p and tonumber(M._trim(raw_page)) or nil
    local parsed_step = tonumber(clean_step)

    if not parsed_page or parsed_page <= 0 or not parsed_step or parsed_step <= 0 then
        if widgets.settings_msg then
            widgets.settings_msg:set_text("Enter valid positive numeric values.")
            M._update_dialog()
        end
        return
    end

    local parsed_presets, presets_err = M._parse_speed_presets(ok_r and raw_presets or "")
    if not parsed_presets then
        if widgets.settings_msg then
            widgets.settings_msg:set_text(presets_err)
            M._update_dialog()
        end
        return
    end

    page_size = M._clamp_page_size(parsed_page)
    rate_step = M._clamp_rate_step(parsed_step)
    speed_presets = parsed_presets
    local saved = M._save_config()
    if not saved and widgets.settings_msg then
        widgets.settings_msg:set_text("Applied for session (could not write .conf).")
        M._update_dialog()
        return
    end
    M.return_to_main()
end

function M.return_to_main()
    active_view = "main"
    local input = M._get_input()
    local _, name = M._get_item_info()
    local active_idx = M._get_active_chapter_index(input)
    local max_page = M._total_pages()
    current_page = math.max(1, math.min(max_page, current_page))
    M._rebuild_dialog(name, active_idx)
end

function M.prev_page()
    if current_page <= 1 then
        return
    end
    current_page = current_page - 1
    local input = M._get_input()
    local _, name = M._get_item_info()
    M._rebuild_dialog(name, M._get_active_chapter_index(input))
end

function M.next_page()
    if current_page >= M._total_pages() then
        return
    end
    current_page = current_page + 1
    local input = M._get_input()
    local _, name = M._get_item_info()
    M._rebuild_dialog(name, M._get_active_chapter_index(input))
end

function M.prev_chapter()
    local input = M._get_input()
    if not input or #chapters == 0 then
        return
    end
    local active_idx = M._get_active_chapter_index(input) or 1
    M._jump_to_chapter(math.max(1, active_idx - 1))
end

function M.next_chapter()
    local input = M._get_input()
    if not input or #chapters == 0 then
        return
    end
    local active_idx = M._get_active_chapter_index(input) or 0
    M._jump_to_chapter(math.min(#chapters, active_idx + 1))
end

function M.toggle_play_pause()
    local vlc = M._vlc()
    if vlc and vlc.playlist and vlc.playlist.pause then
        pcall(vlc.playlist.pause)
    end
end

function M.apply_subtitle()
    local input = M._get_input()
    if not input or not widgets.sub_dropdown or #subtitles == 0 then
        return
    end
    local ok, selected_idx = pcall(widgets.sub_dropdown.get_value, widgets.sub_dropdown)
    if not ok or type(selected_idx) ~= "number" or not subtitles[selected_idx] then
        return
    end
    M._set_var(input, "spu-es", subtitles[selected_idx].id)
    M._render_subtitles(input)
    M._update_dialog()
end

function M.set_rate(target_rate)
    local input = M._get_input()
    if not input then
        last_rate_pct = nil
        M._update_speed_label(nil)
        return
    end
    M._set_rate_pct(input, M._to_rate_pct(target_rate))
end

function M.step_rate(delta)
    local input = M._get_input()
    if not input then
        last_rate_pct = nil
        M._update_speed_label(nil)
        return
    end
    local current_pct = M._resolve_rate_pct(input) or 100
    M._set_rate_pct(input, current_pct + M._to_rate_pct(delta))
end

function M.seek_by(delta_seconds)
    local input = M._get_input()
    if not input then
        return
    end
    local current_us = M._get_var(input, "time")
    if not current_us then
        return
    end
    local target_us = math.floor(math.max(0, current_us + delta_seconds * 1000000))
    M._set_var(input, "time", target_us)
    if chapter_source == "cap" then
        local active_idx = M._get_active_chapter_index(input, target_us)
        M._update_chapter_label(active_idx)
    end
end

----------------------------------------------------------------------------------------
-- HELPERS (chapters, subtitles, config, rendering, VLC bridge, strings)
----------------------------------------------------------------------------------------

function M._load_chapters(input, uri)
    chapters = {}
    chapter_source = "none"
    if not input then
        return
    end

    if uri then
        chapters = M._load_sidecar_chapters(uri)
        if #chapters > 0 then
            chapter_source = "cap"
            return
        end
    end

    chapters = M._load_embedded_chapters(input)
    if #chapters > 0 then
        chapter_source = "vlc"
    end
end

function M._load_embedded_chapters(input)
    local vlc = M._vlc()
    local result = {}
    if not (vlc and vlc.var) then
        return result
    end
    local ok, values, texts = pcall(vlc.var.get_list, input, "chapter")
    if not ok or type(values) ~= "table" or #values == 0 then
        return result
    end

    local start_i = 1
    if #values > 1 and type(texts) == "table" then
        local first_label = M._trim(texts[1] or "")
        local second_label = M._trim(texts[2] or "")
        if first_label == "" and second_label ~= "" then
            start_i = 2
        end
    end

    for i = start_i, #values do
        local label = M._trim((type(texts) == "table" and texts[i]) or "")
        if label == "" then
            label = string.format("Chapter %02d", #result + 1)
        end
        result[#result + 1] = { kind = "vlc", id = values[i], label = label }
    end
    return result
end

function M._cap_path_from_uri(uri)
    local video_path = M._uri_to_path(uri)
    if not video_path then
        return nil
    end
    return video_path:gsub("%.[^./\\]+$", "") .. ".cap.txt"
end

function M._load_sidecar_chapters(uri)
    local cap_path = M._cap_path_from_uri(uri)
    if not cap_path then
        return {}
    end
    return M._parse_cap_file(cap_path)
end

function M._write_cap_file(path, items)
    if not path then
        return false
    end
    if #items == 0 then
        os.remove(path)
        return true
    end
    table.sort(items, function(a, b) return (a.seconds or 0) < (b.seconds or 0) end)
    local file = io.open(path, "w")
    if not file then
        return false
    end
    for _, item in ipairs(items) do
        local title = M._trim((item.title or item.label or ""):gsub("[\r\n]+", " "))
        if title ~= "" then
            file:write(string.format("%s %s\n", M._format_hms(item.seconds), title))
        end
    end
    file:close()
    return true
end

function M._clean_subtitle_label(label, track_id, index)
    local cleaned = M._trim(label or "")
    if cleaned == "" then
        return (track_id == -1) and "Disable" or string.format("Track %d", index)
    end
    return M._truncate(cleaned, MAX_SUB_CHARS)
end

function M._load_subtitles(input)
    local vlc = M._vlc()
    subtitles = {}
    if not (input and vlc and vlc.var) then
        return
    end
    local ok, values, texts = pcall(vlc.var.get_list, input, "spu-es")
    if not ok or type(values) ~= "table" or #values == 0 then
        return
    end
    for i, track_id in ipairs(values) do
        local raw = (type(texts) == "table" and texts[i]) or ""
        local label = M._clean_subtitle_label(raw, track_id, i)
        subtitles[#subtitles + 1] = { id = track_id, label = label }
    end
end

function M._parse_cap_file(path)
    local result = {}
    local file = io.open(path, "r")
    if not file then
        return result
    end
    for raw_line in file:lines() do
        local line = M._trim(raw_line:gsub("\r$", ""))
        if line ~= "" and not line:match("^#") then
            local h, m, s, title = line:match("^(%d+):(%d%d):(%d%d)%s+(.+)$")
            local seconds = nil
            if h then
                seconds = tonumber(h) * 3600 + tonumber(m) * 60 + tonumber(s)
            else
                local mm, ss, short_title = line:match("^(%d+):(%d%d)%s+(.+)$")
                if mm then
                    seconds = tonumber(mm) * 60 + tonumber(ss)
                    title = short_title
                end
            end
            if seconds and title then
                local clean_title = M._trim(title)
                local formatted = string.format(
                    "%s %s",
                    M._format_time(seconds),
                    clean_title
                )
                result[#result + 1] = {
                    kind = "cap",
                    seconds = seconds,
                    title = clean_title,
                    label = formatted
                }
            end
        end
    end
    file:close()
    return result
end

function M._get_active_chapter_index(input, time_us_override)
    if not input or #chapters == 0 then
        return nil
    end
    if chapter_source == "vlc" then
        local current_id = M._get_var(input, "chapter")
        for i, ch in ipairs(chapters) do
            if ch.id == current_id then
                return i
            end
        end
        return nil
    end
    if chapter_source == "cap" then
        local time_us = time_us_override or M._get_var(input, "time")
        if not time_us then
            return nil
        end
        local current_sec = time_us / 1000000
        local active = 1
        for i, ch in ipairs(chapters) do
            if ch.seconds <= current_sec + 0.5 then
                active = i
            else
                break
            end
        end
        return active
    end
    return nil
end

function M._jump_to_chapter(idx)
    local input = M._get_input()
    local ch = chapters[idx]
    if not input or not ch then
        return
    end
    if ch.kind == "vlc" then
        M._set_var(input, "chapter", ch.id)
    elseif ch.kind == "cap" then
        M._set_var(input, "time", math.floor(ch.seconds * 1000000))
    end
    -- Update counter in place so stepping chapters never rebuilds or moves the window.
    M._update_chapter_label(idx)
end

function M._total_pages()
    if #chapters == 0 then
        return 1
    end
    return math.floor((#chapters - 1) / page_size) + 1
end

function M._clamp_page_size(val)
    local n = math.floor(val + 0.5)
    return math.max(MIN_PAGE_SIZE, math.min(MAX_PAGE_SIZE, n))
end

function M._clamp_rate_step(val)
    local clamped = math.max(MIN_RATE_STEP, math.min(MAX_RATE_STEP, val))
    return math.floor(clamped * 100 + 0.5) / 100
end

function M._format_step(val)
    return (string.format("%.2f", val):gsub("0+$", ""):gsub("%.$", ""))
end

function M._format_preset(val)
    return M._format_step(val) .. "x"
end

function M._format_presets(list)
    local parts = {}
    for i = 1, PRESET_COUNT do
        parts[i] = M._format_step(list[i] or DEFAULT_SPEED_PRESETS[i])
    end
    return table.concat(parts, ", ")
end

function M._copy_presets(list)
    local copy = {}
    for i = 1, PRESET_COUNT do
        copy[i] = list[i] or DEFAULT_SPEED_PRESETS[i]
    end
    return copy
end

function M._parse_speed_presets(raw)
    if type(raw) ~= "string" then
        return nil, "Enter 4 speeds (0.25-4), e.g. 0.5, 0.8, 1.5, 2"
    end
    local parsed = {}
    for token in (raw .. ","):gmatch("([^,]*),") do
        local clean = M._trim(token):gsub("[xX]$", "")
        if clean == "" then
            return nil, "Enter 4 speeds (0.25-4), e.g. 0.5, 0.8, 1.5, 2"
        end
        if clean:match("^[+-]") then
            return nil, "Use positive speeds (0.25-4), no +/- signs."
        end
        local num = tonumber(clean)
        if not num or num ~= num or num < MIN_RATE or num > MAX_RATE then
            return nil, "Each speed must be between 0.25 and 4."
        end
        parsed[#parsed + 1] = math.floor(num * 100 + 0.5) / 100
    end
    if #parsed ~= PRESET_COUNT then
        return nil, "Enter exactly 4 speeds separated by commas."
    end
    table.sort(parsed)
    return parsed, nil
end

function M._is_macos()
    local plist = io.open("/System/Library/CoreServices/SystemVersion.plist", "r")
    if plist then
        plist:close()
        return true
    end
    return false
end

function M._config_paths()
    local paths = {}
    local sep = package.config:sub(1, 1)
    local home = os.getenv("HOME")
    if home and home ~= "" and sep == "/" then
        paths[#paths + 1] = home .. "/.config/vlc/navigation.conf"
    end
    local vlc = M._vlc()
    if vlc and vlc.config and vlc.config.userdatadir then
        local ok, dir = pcall(vlc.config.userdatadir)
        if ok and dir and dir ~= "" then
            paths[#paths + 1] = table.concat(
                { dir, "lua", "extensions", "navigation.conf" }, sep
            )
        end
    end
    return paths
end

function M._load_config()
    page_size = DEFAULT_PAGE_SIZE
    rate_step = DEFAULT_RATE_STEP
    speed_presets = M._copy_presets(DEFAULT_SPEED_PRESETS)

    local env_page = tonumber(os.getenv("VLC_NAV_PAGE_SIZE") or "")
    if env_page then
        page_size = M._clamp_page_size(env_page)
    end

    for _, path in ipairs(M._config_paths()) do
        local file = io.open(path, "r")
        if file then
            for raw_line in file:lines() do
                local line = M._trim(raw_line:gsub("\r$", ""))
                if line ~= "" and not line:match("^#") then
                    local key, val = line:match("^([%w_]+)%s*=%s*(.+)$")
                    if key == "page_size" and tonumber(val) then
                        page_size = M._clamp_page_size(tonumber(val))
                    elseif key == "rate_step" and tonumber(val) then
                        rate_step = M._clamp_rate_step(tonumber(val))
                    elseif key == "speed_presets" then
                        local parsed = M._parse_speed_presets(val)
                        if parsed then
                            speed_presets = parsed
                        end
                    end
                end
            end
            file:close()
            return
        end
    end
end

function M._save_config()
    local paths = M._config_paths()
    local target = paths[#paths]
    for _, path in ipairs(paths) do
        local f = io.open(path, "r")
        if f then
            f:close()
            target = path
            break
        end
    end
    if not target then
        return false
    end
    local file = io.open(target, "w")
    if not file then
        return false
    end
    file:write("# Local preferences for VLC Navigation extension\n")
    file:write(string.format("page_size=%d\n", page_size))
    file:write(string.format("rate_step=%s\n", M._format_step(rate_step)))
    file:write(string.format("speed_presets=%s\n", M._format_presets(speed_presets)))
    file:close()
    return true
end

function M._render_subtitles(input)
    if not widgets.sub_dropdown then
        return
    end
    widgets.sub_dropdown:clear()
    if #subtitles == 0 then
        widgets.sub_dropdown:add_value("(No subtitles)", 0)
        return
    end
    local current_id = M._get_var(input, "spu-es")
    for i, track in ipairs(subtitles) do
        if track.id == current_id then
            widgets.sub_dropdown:add_value("* " .. track.label, i)
        end
    end
    for i, track in ipairs(subtitles) do
        if track.id ~= current_id then
            widgets.sub_dropdown:add_value(track.label, i)
        end
    end
end

function M._format_chapter_counter(active_idx)
    if #chapters == 0 then
        return ""
    end
    if active_idx and chapters[active_idx] then
        return string.format("#%02d/%d", active_idx, #chapters)
    end
    return string.format("--/%d", #chapters)
end

function M._update_chapter_label(active_idx)
    if not widgets.chapter_label then
        return
    end
    widgets.chapter_label:set_text(M._format_chapter_counter(active_idx))
    M._update_dialog()
end

function M._format_status_text(name)
    if not name or name == "" then
        return "No active media"
    end
    if chapter_source == "cap" then
        return M._truncate(name, MAX_STATUS_CHARS - 6) .. " (cap)"
    end
    return M._truncate(name, MAX_STATUS_CHARS)
end

function M._to_rate_pct(rate)
    if rate >= 0 then
        return math.floor(rate * 100 + 0.5)
    end
    return -math.floor((-rate) * 100 + 0.5)
end

function M._resolve_rate_pct(input)
    local actual = M._get_var(input, "rate")
    if type(actual) ~= "number" or actual <= 0 then
        return nil
    end
    if last_rate_pct
        and math.abs(actual - (last_rate_pct / 100)) < RATE_SYNC_TOLERANCE then
        return last_rate_pct
    end
    last_rate_pct = nil
    return M._to_rate_pct(actual)
end

function M._set_rate_pct(input, target_pct)
    local clamped_pct = math.max(MIN_RATE_PCT, math.min(MAX_RATE_PCT, target_pct))
    last_rate_pct = clamped_pct
    local rate = clamped_pct / 100
    M._set_var(input, "rate", rate)
    M._update_speed_label(input, rate)
end

function M._format_speed_text(input, rate_override)
    local rate = rate_override
    if not rate and input then
        local pct = M._resolve_rate_pct(input)
        if pct then
            rate = pct / 100
        end
    end
    if type(rate) == "number" and rate > 0 then
        return string.format("%.2fx", rate)
    end
    return "--"
end

function M._update_speed_label(input, rate_override)
    if not widgets.speed_label then
        return
    end
    widgets.speed_label:set_text(M._format_speed_text(input, rate_override))
    M._update_dialog()
end

function M._update_dialog()
    if dlg and dlg.update then
        pcall(dlg.update, dlg)
    end
end

function M._vlc()
    ---@diagnostic disable-next-line: undefined-global
    return vlc
end

function M._get_input()
    local vlc = M._vlc()
    if not (vlc and vlc.object and vlc.object.input) then
        return nil
    end
    local ok, input = pcall(vlc.object.input)
    return ok and input or nil
end

function M._get_item_info()
    local vlc = M._vlc()
    if not (vlc and vlc.input and vlc.input.item) then
        return nil, nil
    end
    local ok, item = pcall(vlc.input.item)
    if not ok or not item then
        return nil, nil
    end
    local ok_uri, uri = pcall(item.uri, item)
    local ok_name, name = pcall(item.name, item)
    return ok_uri and uri or nil, ok_name and name or nil
end

function M._get_var(input, name)
    local vlc = M._vlc()
    if not (input and vlc and vlc.var) then
        return nil
    end
    local ok, val = pcall(vlc.var.get, input, name)
    return ok and val or nil
end

function M._set_var(input, name, value)
    local vlc = M._vlc()
    if not (input and vlc and vlc.var) then
        return false
    end
    return (pcall(vlc.var.set, input, name, value))
end

function M._uri_to_path(uri)
    if not uri or not uri:match("^file://") then
        return nil
    end
    local stripped = uri:gsub("^file://localhost/", "/"):gsub("^file://", "")
    local path = M._decode_uri(stripped)
    return (path:gsub("^/([A-Za-z]:)", "%1"))
end

function M._decode_uri(uri)
    local vlc = M._vlc()
    if vlc and vlc.strings and vlc.strings.decode_uri then
        local ok, decoded = pcall(vlc.strings.decode_uri, uri)
        if ok and decoded then
            return decoded
        end
    end
    return (uri:gsub("%%(%x%x)", function(hex)
        return string.char(tonumber(hex, 16))
    end))
end

function M._render_bookmarks_dropdown()
    if not widgets.bm_dropdown then
        return
    end
    widgets.bm_dropdown:clear()
    for i, item in ipairs(bookmark_items) do
        widgets.bm_dropdown:add_value(M._truncate(item.label, MAX_BOOKMARK_CHARS), i)
    end
end

function M._get_current_seconds(input)
    local time_us = M._get_var(input, "time")
    if type(time_us) == "number" and time_us >= 0 then
        return math.floor(time_us / 1000000 + 0.5)
    end
    return 0
end

function M._format_hms(total_seconds)
    local secs = math.max(0, math.floor((total_seconds or 0) + 0.5))
    local hours = math.floor(secs / 3600)
    local minutes = math.floor((secs % 3600) / 60)
    local seconds = secs % 60
    return string.format("%02d:%02d:%02d", hours, minutes, seconds)
end

function M._format_time(total_seconds)
    local secs = math.max(0, math.floor((total_seconds or 0) + 0.5))
    local hours = math.floor(secs / 3600)
    local minutes = math.floor((secs % 3600) / 60)
    local seconds = secs % 60
    if hours > 0 then
        return string.format("%02d:%02d:%02d", hours, minutes, seconds)
    end
    return string.format("%02d:%02d", minutes, seconds)
end

function M._trim(text)
    if not text then
        return ""
    end
    return (text:gsub("^%s+", ""):gsub("%s+$", ""))
end

function M._truncate(text, max_bytes)
    if not text or #text <= max_bytes then
        return text or ""
    end
    local cut = max_bytes - 3
    -- Avoid splitting a multi-byte UTF-8 sequence (continuation bytes: 0x80..0xBF).
    while cut > 1 do
        local next_byte = text:byte(cut + 1)
        if not next_byte or next_byte < 0x80 or next_byte >= 0xC0 then
            break
        end
        cut = cut - 1
    end
    return text:sub(1, cut) .. "..."
end

----------------------------------------------------------------------------------------
-- VLC ENTRYPOINTS (globals required by VLC's Lua extension host)
----------------------------------------------------------------------------------------

---@diagnostic disable-next-line: lowercase-global
function descriptor() return M.descriptor() end

---@diagnostic disable-next-line: lowercase-global
function activate() M.activate() end

---@diagnostic disable-next-line: lowercase-global
function deactivate() M.deactivate() end

---@diagnostic disable-next-line: lowercase-global
function close() M.close() end

---@diagnostic disable-next-line: lowercase-global
function input_changed() M.input_changed() end

---@diagnostic disable-next-line: lowercase-global
function meta_changed() M.meta_changed() end
