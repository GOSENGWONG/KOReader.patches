-- 2-anv-interface-tweak.lua — KOReader Patch
--
-- Tweak the interface of Annotations Viewer:
--  · Reader: relabel the plugin's "Annotations" entry as "Annotations and Bookmarks" and drop
--    its "Annotations: Bookmarks" entry. With "KOReader's Bookmarks open here" on, the built-in
--    `NAVIGATION` -> "Bookmarks" entry takes that name and the plugin entry is dropped instead.
--  · Filemanager: relabel the plugin's "Annotations" entry as "Annotations and Bookmarks" and drop
--    its "Annotations: Bookmarks" entry, keeping the full-library view with its filters.
--  · Keep all four tabs visible in both reader and file manager views, regardless of bookmark
--    count. Both relabeled entries open on the All tab.

local _ = require("gettext")
local menu_sorter = require("ui/menusorter")
local UIManager = require("ui/uimanager")

local _merge_hook_flag = "_anv_interface_tweak_merge_hooked"
local _tabs_hook_flag = "_anv_interface_tweak_tabs_hooked"
local _reader_annotations_key = "current_book_notes_viewer"
local _reader_bookmarks_key = "current_book_bookmarks_viewer"
local _filemanager_annotations_key = "all_notes_viewer"
local _filemanager_bookmarks_key = "all_bookmarks_viewer"
local _builtin_bookmarks_key = "bookmarks"

local opening_from_annotations = false

local function open_on_all_tab(callback)
    return function(...)
        local saved = opening_from_annotations
        opening_from_annotations = true
        local ok, err = pcall(callback, ...)
        opening_from_annotations = saved
        if not ok then error(err, 0) end
    end
end

local function force_all_tab(widget)
    local af = widget.active_filter
    if type(af) == "table" and af.notes_presence ~= nil then
        widget:setNotesPresence(nil)
    end
end

local function rewrite_reader_items(items)
    local av = items[_reader_annotations_key]
    if type(av) ~= "table" or type(av.callback) ~= "function" then
        return
    end
    local text = _("Annotations and Bookmarks")
    local callback = open_on_all_tab(av.callback)
    local take_over = items[_reader_bookmarks_key] == nil
    local bm = items[_builtin_bookmarks_key]
    if take_over and type(bm) == "table" then
        bm.callback = callback
        bm.text = text
        items[_reader_annotations_key] = nil
    else
        av.callback = callback
        av.text = text
    end
    items[_reader_bookmarks_key] = nil
end

local function rewrite_filemanager_items(items)
    local av = items[_filemanager_annotations_key]
    if type(av) == "table" then
        local text = _("Annotations and Bookmarks")
        if type(av.callback) == "function" then
            av.callback = open_on_all_tab(av.callback)
        end
        av.text = text
    end
    items[_filemanager_bookmarks_key] = nil
end

local function rewrite_items(prefix, items)
    if type(items) ~= "table" then
        return
    end
    if prefix == "reader" then
        rewrite_reader_items(items)
    elseif prefix == "filemanager" then
        rewrite_filemanager_items(items)
    end
end

local function force_all_tabs(widget)
    local show = widget and widget.buildHeader
    if type(show) ~= "function" or widget[_tabs_hook_flag] then return end
    widget[_tabs_hook_flag] = true
    local orig_build = show
    local build_with_tabs = function(self, ...)
        local saved = self.tab_totals and self.tab_totals.bookmarks
        if self.tab_totals then self.tab_totals.bookmarks = 1 end
        local ok, header = pcall(orig_build, self, ...)
        if self.tab_totals then self.tab_totals.bookmarks = saved end
        if not ok then error(header, 0) end
        return header
    end
    widget.buildHeader = build_with_tabs
    widget:updatePage()
end

local function show_all_tabs_in_reader()
    if UIManager[_tabs_hook_flag] then return end
    UIManager[_tabs_hook_flag] = true
    local orig_show = UIManager.show
    UIManager.show = function(self, widget, ...)
        if type(widget) == "table" then
            if opening_from_annotations and type(widget.setNotesPresence) == "function" then
                pcall(force_all_tab, widget)
            end
            if widget.single_book == true or opening_from_annotations then
                pcall(force_all_tabs, widget)
            end
        end
        return orig_show(self, widget, ...)
    end
end

if not menu_sorter[_merge_hook_flag] then
    menu_sorter[_merge_hook_flag] = true
    local orig_merge = menu_sorter.mergeAndSort
    menu_sorter.mergeAndSort = function(self, prefix, items, order)
        pcall(rewrite_items, prefix, items)
        return orig_merge(self, prefix, items, order)
    end
end

pcall(show_all_tabs_in_reader)
