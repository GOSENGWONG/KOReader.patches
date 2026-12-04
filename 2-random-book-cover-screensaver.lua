-- 2-random-book-cover-screensaver.lua — KOReader Patch
-- Based on: https://github.com/omer-faruq/koreader-user-patches/blob/main/2-random-book-cover-screensaver.lua
-- Copyright remains with the original author(s)
--
-- Adds a new screensaver type, Show random book cover on sleep screen, that dynamically picks what to display:
--  · In Reader: shows the current book cover.
--  · In Filemanager: picks a random book under the current folder (skipping dot-directories) and shows its cover.
--  · If no suitable book/cover is found, it falls back to KOReader's existing screensaver behavior 
--    (e.g., random_image when a folder is configured, or the configured custom image).
--
-- HOW TO USE:
-- 1. Copy this patch into KOReader's patches directory.
-- 2. Go to "Settings" -> "Screen" -> "Sleep screen" -> "Wallpaper".
-- 3. Select "Show random book cover on sleep screen".

local DocumentRegistry = require("document/documentregistry")
local Screensaver      = require("ui/screensaver")
local filemanagerutil  = require("apps/filemanager/filemanagerutil")
local ffiUtil          = require("ffi/util")
local lfs              = require("libs/libkoreader-lfs")
local time             = require("ui/time")
local _                = require("gettext")

local RANDOM_BOOK_COVER_MODE = "random_book_cover"
local RANDOM_BOOK_COVER_DEFAULT_MAX_FILES = 256
local RANDOM_BOOK_COVER_MAX_ATTEMPTS = 10
local RANDOM_BOOK_COVER_ATTEMPT_TIME_BUDGET = 1.5

-- os.time() only has 1s resolution, so mix in a per-allocation address to keep
-- consecutive suspends inside the same second from picking the same book.
local function seedRandom()
    local entropy = tonumber(tostring({}):match("(%x%x%x%x)$") or "0", 16) or 0
    math.randomseed(os.time() + entropy)
end

-- Mirrors the cap Screensaver uses for its own random image scan.
local function getMaxScanFiles()
    local configured = tonumber(G_reader_settings:readSetting("screensaver_max_files")) or 0
    if configured > 0 then
        return configured
    end
    return RANDOM_BOOK_COVER_DEFAULT_MAX_FILES
end

local function collectDocumentCandidatesSkippingDotDirs(root, max_files, out)
    if not root then
        return
    end

    local resolved_root = ffiUtil.realpath(root) or root
    local function scan(current)
        local ok, iter, dir_obj = pcall(lfs.dir, current)
        if not ok then
            return
        end
        for name in iter, dir_obj do
            if #out >= max_files then
                return
            end
            local fullpath = current .. "/" .. name
            local attr = lfs.attributes(fullpath) or {}
            if attr.mode == "directory" then
                if name ~= "." and name ~= ".." and name:sub(1, 1) ~= "." then
                    scan(fullpath)
                end
            elseif attr.mode == "file" or attr.mode == "link" then
                if DocumentRegistry:hasProvider(fullpath) then
                    out[#out + 1] = fullpath
                end
            end
        end
    end

    scan(resolved_root)
end

-- Runs fn with every key in `overrides` temporarily written to G_reader_settings,
-- then restores them in reverse order. Returns the pcall results so each caller
-- decides whether an error should propagate.
local function withTemporarySettings(overrides, fn)
    local saved = {}
    for key, value in pairs(overrides) do
        saved[#saved + 1] = { key, G_reader_settings:has(key), G_reader_settings:readSetting(key) }
        G_reader_settings:saveSetting(key, value)
    end

    local ok, res = pcall(fn)

    for i = #saved, 1, -1 do
        local key, existed, old = saved[i][1], saved[i][2], saved[i][3]
        if existed then
            G_reader_settings:saveSetting(key, old)
        else
            G_reader_settings:delSetting(key)
        end
    end

    return ok, res
end

local function getEffectiveScreensaverType(prefix)
    local settings = G_reader_settings
    local prefixed_key = prefix and prefix ~= "" and (prefix .. "screensaver_type") or nil
    if prefixed_key and settings:has(prefixed_key) then
        return settings:readSetting(prefixed_key)
    end
    return settings:readSetting("screensaver_type")
end

local function getUI()
    return require("apps/reader/readerui").instance or require("apps/filemanager/filemanager").instance
end

local function getFileManagerFolder(ui)
    local path = ui and ui.file_chooser and ui.file_chooser.path

    if type(path) ~= "string" or path == "" then
        path = G_reader_settings:readSetting("lastdir")
    end

    if type(path) ~= "string" or path == "" then
        local lastfile = G_reader_settings:readSetting("lastfile")
        path = type(lastfile) == "string" and lastfile:match("(.*)/")
    end

    if type(path) ~= "string" or path == "" then
        path = filemanagerutil.getDefaultDir()
    end

    if type(path) ~= "string" or path == "" then
        return nil
    end

    return ffiUtil.realpath(path) or path
end

-- Picks a random book under `folder`, preferring one whose cover can actually be rendered.
local function pickRandomBookUnderFolder(ui, folder)
    if not folder or lfs.attributes(folder, "mode") ~= "directory" then
        return nil
    end

    local candidates = {}
    collectDocumentCandidatesSkippingDotDirs(folder, getMaxScanFiles(), candidates)
    if #candidates == 0 then
        return nil
    end

    seedRandom()

    -- Opening documents is expensive, so stop at whichever comes first: the attempt cap or the time budget.
    local bookinfo = ui and ui.bookinfo
    local attempts = math.min(#candidates, RANDOM_BOOK_COVER_MAX_ATTEMPTS)
    local deadline = time.now() + time.s(RANDOM_BOOK_COVER_ATTEMPT_TIME_BUDGET)
    for i = 1, attempts do
        if not bookinfo or time.now() >= deadline then
            break
        end
        local idx = math.random(#candidates)
        local file = candidates[idx]
        candidates[idx] = candidates[#candidates]
        candidates[#candidates] = nil
        local ok, cover_bb = pcall(bookinfo.getCoverImage, bookinfo, nil, file)
        if ok and cover_bb then
            if cover_bb.free then
                cover_bb:free()
            end
            return file
        end
        if cover_bb and cover_bb.free then
            cover_bb:free()
        end
    end

    if #candidates == 0 then
        return nil
    end
    return candidates[math.random(#candidates)]
end

local function hasRandomImageFolderConfigured(prefix)
    local settings = G_reader_settings
    local dir = settings:readSetting((prefix or "") .. "screensaver_dir") or settings:readSetting("screensaver_dir")
    if not dir or lfs.attributes(dir, "mode") ~= "directory" then
        return false
    end

    local picked = filemanagerutil.getRandomFile(dir, function(file)
        return DocumentRegistry:isImageFile(file)
    end, getMaxScanFiles())

    return picked ~= nil
end

local function hasCustomImageConfigured()
    local file = G_reader_settings:readSetting("screensaver_document_cover")
    return file and lfs.attributes(file, "mode") == "file"
end

local orig_setup = Screensaver.setup
function Screensaver:setup(event, event_message)
    local prefix = event and (event .. "_") or ""
    local effective_type = getEffectiveScreensaverType(prefix)
    if effective_type ~= RANDOM_BOOK_COVER_MODE then
        return orig_setup(self, event, event_message)
    end

    local ui = getUI()

    local desired_type
    local desired_document_cover

    if ui and ui.document then
        desired_type = "cover"
    else
        local folder = getFileManagerFolder(ui)
        desired_document_cover = pickRandomBookUnderFolder(ui, folder)
        if desired_document_cover then
            desired_type = "document_cover"
        end
    end

    if not desired_type then
        if hasRandomImageFolderConfigured(prefix) then
            desired_type = "random_image"
        elseif hasCustomImageConfigured() then
            desired_type = "document_cover"
        else
            desired_type = "random_image"
        end
    end

    local prefixed_type_key = prefix ~= "" and (prefix .. "screensaver_type") or nil

    local overrides = { screensaver_type = desired_type }
    if prefixed_type_key then
        overrides[prefixed_type_key] = desired_type
    end
    if desired_document_cover then
        overrides.screensaver_document_cover = desired_document_cover
    end

    local ok, res = withTemporarySettings(overrides, function()
        return orig_setup(self, event, event_message)
    end)
    if not ok then
        error(res)
    end

    if (self.screensaver_type ~= "cover") and (self.screensaver_type ~= "random_image") then
        return
    end

    if self.screensaver_type == "random_image" and hasCustomImageConfigured() and not hasRandomImageFolderConfigured(prefix) then
        local fallback = { screensaver_type = "document_cover" }
        if prefixed_type_key then
            fallback[prefixed_type_key] = "document_cover"
        end

        -- A failure here is not fatal: the first setup already produced a usable screensaver.
        withTemporarySettings(fallback, function()
            return orig_setup(self, event, event_message)
        end)
    end
end

-- Our mode resolves its real screensaver type only at suspend time, so keep the
-- related entries reachable while it is selected.
local function forceEnabledForRandomBookCover(item)
    local orig_enabled = item.enabled_func
    if type(orig_enabled) ~= "function" then
        return
    end
    item.enabled_func = function()
        if G_reader_settings:readSetting("screensaver_type") == RANDOM_BOOK_COVER_MODE then
            return true
        end
        return orig_enabled()
    end
end

local orig_dofile = _G.dofile
_G.dofile = function(filepath)
    local result = orig_dofile(filepath)

    if not (filepath and filepath:match("screensaver_menu%.lua$")) then
        return result
    end
    if not (result and result[1] and result[1].sub_item_table) then
        return result
    end

    local wallpaper_submenu = result[1].sub_item_table

    local function genMenuItem(text, setting, value)
        return {
            text = text,
            checked_func = function()
                return G_reader_settings:readSetting(setting) == value
            end,
            callback = function()
                G_reader_settings:saveSetting(setting, value)
            end,
            radio = true,
        }
    end

    local item_text = _("Show random book cover on sleep screen")

    local random_item_exists = false

    for i, item in ipairs(wallpaper_submenu) do
        if type(item) == "table" and item.text == item_text then
            random_item_exists = true
            break
        end
    end

    if not random_item_exists then
        local insert_at = 2
        table.insert(wallpaper_submenu, insert_at, genMenuItem(item_text, "screensaver_type", RANDOM_BOOK_COVER_MODE))
    end

    local border_text = _("Border fill, rotation, and fit")

    for i, item in ipairs(wallpaper_submenu) do
        if type(item) == "table" and item.text == border_text then
            forceEnabledForRandomBookCover(item)
        end
    end

    return result
end
