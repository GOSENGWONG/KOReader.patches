-- 2-dual-state-mode-screensaver.lua — KOReader Patch
-- Based on: https://github.com/omer-faruq/koreader-user-patches/blob/main/2-dual-state-screensaver-mode.lua
-- Copyright remains with the original author(s)
--
-- Automatically switches screensaver wallpapers based on the current UI state (Library / Reading).
-- Each state can use any wallpaper mode available in KOReader
-- (cover / random_image / readingprogress / bookstatus / disable).
--
-- HOW TO USE:
-- 1. Copy this patch into KOReader's patches directory.
-- 2. Go to "Settings" -> "Screen" -> "Sleep screen" -> "Wallpaper".
-- 3. Select "Show dual-state screensaver on sleep screen".
-- 4. Open "Dual state settings" to pick a wallpaper mode for Library or Reading.

local Screensaver = require("ui/screensaver")
local _ = require("gettext")

local PATCHED_FLAG           = "__dual_state_screensaver_patched"
local SCREENSAVER_DUAL_STATE = "dual_state"
local SETTINGS_KEY_LIBRARY   = "dual_state_library_choice"
local SETTINGS_KEY_READING   = "dual_state_reading_choice"
local DEFAULT_CHOICE_LIBRARY = "random_image"
local DEFAULT_CHOICE_READING = "cover"

local function extractRadioValue(item)
    if type(item) ~= "table" or not item.radio then
        return nil
    end
    if type(item.screensaver_value) == "string" then
        return item.screensaver_value
    end
    if type(item.callback) ~= "function" then
        return nil
    end

    local setting
    local value

    local i = 1
    while true do
        local name, up = debug.getupvalue(item.callback, i)
        if not name then
            break
        end
        if name == "setting" then
            setting = up
        elseif name == "value" then
            value = up
        end
        if setting and value then
            break
        end
        i = i + 1
    end

    if setting == "screensaver_type" and type(value) == "string" then
        return value
    end

    return nil
end

local function settingsKeyFor(mode)
    return mode == "reading" and SETTINGS_KEY_READING or SETTINGS_KEY_LIBRARY
end

local function ensureDefaultChoices()
    if G_reader_settings:hasNot(SETTINGS_KEY_LIBRARY) then
        G_reader_settings:saveSetting(SETTINGS_KEY_LIBRARY, DEFAULT_CHOICE_LIBRARY)
    end
    if G_reader_settings:hasNot(SETTINGS_KEY_READING) then
        G_reader_settings:saveSetting(SETTINGS_KEY_READING, DEFAULT_CHOICE_READING)
    end
end

local function buildAvailableWallpaperTypes(wallpaper_submenu)
    local out = {}
    local seen = {}
    for _, item in ipairs(wallpaper_submenu) do
        local val = extractRadioValue(item)
        if val and val ~= SCREENSAVER_DUAL_STATE and not seen[val] then
            seen[val] = true
            table.insert(out, {
                value = val, label = item.text or val,
            })
        end
    end
    return out
end

local function genChoiceItem(text, settings_key, choice_value)
    return {
        text = text,
        checked_func = function()
            return G_reader_settings:readSetting(settings_key) == choice_value
        end,
        callback = function()
            G_reader_settings:saveSetting(settings_key, choice_value)
        end,
        radio = true, screensaver_value = choice_value,
    }
end

local function genModeMenu(mode)
    ensureDefaultChoices()

    local orig_menu = dofile("frontend/ui/elements/screensaver_menu.lua")
    local wallpaper_submenu = orig_menu and orig_menu[1] and orig_menu[1].sub_item_table
    if type(wallpaper_submenu) ~= "table" then
        return {}
    end

    local settings_key = settingsKeyFor(mode)
    local menu = {}
    for _, entry in ipairs(buildAvailableWallpaperTypes(wallpaper_submenu)) do
        table.insert(menu, genChoiceItem(entry.label, settings_key, entry.value))
    end

    return menu
end

local function patchScreensaverMenu(result)
    if type(result) ~= "table" or result[PATCHED_FLAG] then
        return result
    end

    local wallpaper = result[1]
    if type(wallpaper) ~= "table" or type(wallpaper.sub_item_table) ~= "table" then
        return result
    end

    local wallpaper_submenu = wallpaper.sub_item_table

    local insert_at
    for idx, item in ipairs(wallpaper_submenu) do
        if extractRadioValue(item) == "disable" then
            insert_at = idx
            break
        end
    end
    if not insert_at then
        insert_at = #wallpaper_submenu + 1
    end

    local function genModeMenuItem(text, mode)
        return {
            text = text,
            sub_item_table_func = function()
                return genModeMenu(mode)
            end,
        }
    end

    table.insert(wallpaper_submenu, insert_at, genChoiceItem(_("Show dual-state screensaver on sleep screen"), "screensaver_type", SCREENSAVER_DUAL_STATE))
    table.insert(wallpaper_submenu, insert_at + 1, {
        text = _("Dual-State Settings"),
        enabled_func = function()
            return G_reader_settings:readSetting("screensaver_type") == SCREENSAVER_DUAL_STATE
        end,
        sub_item_table_func = function()
            return {
                genModeMenuItem(_("Library Mode"), "library"),
                genModeMenuItem(_("Reading Mode"), "reading"),
            }
        end,
        separator = true,
    })

    result[PATCHED_FLAG] = true
    return result
end

local orig_dofile = _G.dofile
_G.dofile = function(filepath)
    local res = orig_dofile(filepath)

    if type(filepath) == "string" and filepath:match("screensaver_menu%.lua$") then
        res = patchScreensaverMenu(res)
    end

    return res
end

local function getContextMode()
    local ui = require("apps/reader/readerui").instance or require("apps/filemanager/filemanager").instance
    if ui and ui.document then
        return "reading"
    end
    return "library"
end

local function backupSetting(key)
    if G_reader_settings:has(key) then
        return true, G_reader_settings:readSetting(key)
    end
    return false, nil
end

local function restoreSetting(key, existed, value)
    if existed then
        G_reader_settings:saveSetting(key, value)
    else
        G_reader_settings:delSetting(key)
    end
end

local orig_setup = Screensaver.setup
Screensaver.setup = function(self, event, event_message)
    if self._dual_state_dispatching then
        return orig_setup(self, event, event_message)
    end

    local prefix = event and (event .. "_") or ""
    local type_key = prefix .. "screensaver_type"

    local current_type = G_reader_settings:readSetting(type_key)
        or G_reader_settings:readSetting("screensaver_type")

    if current_type ~= SCREENSAVER_DUAL_STATE then
        return orig_setup(self, event, event_message)
    end

    ensureDefaultChoices()

    local context = getContextMode()
    local selection_key = settingsKeyFor(context)
    local effective_type = G_reader_settings:readSetting(selection_key)

    if type(effective_type) ~= "string" then
        effective_type = context == "reading" and DEFAULT_CHOICE_READING or DEFAULT_CHOICE_LIBRARY
    end

    local type_existed, type_old = backupSetting(type_key)

    G_reader_settings:saveSetting(type_key, effective_type)

    local top_setup = Screensaver.setup
    self._dual_state_dispatching = true
    local ok, err = pcall(top_setup, self, event, event_message)
    self._dual_state_dispatching = nil

    restoreSetting(type_key, type_existed, type_old)

    if not ok then
        error(err)
    end

    return true
end
