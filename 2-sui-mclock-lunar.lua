-- 2-sui-mclock-lunar.lua — KOReader Patch
-- Based on: https://github.com/omer-faruq/simpleui_ext.koplugin/blob/main/patches/patch_clock_date_cn.lua
-- Copyright remains with the original author(s)
--
-- Adds a lunar date format and a shichen clock style to SimpleUI's Clock module:
-- (simpleui.koplugin/modules/module_clock.lua)
--  · Date Format: add "lunar" value,  -> "丙午年（马） 八月初一".
--  · Clock Style: add "shichen" value,  -> "午正 三刻".
--  · Clock Style: "Word" row renders as "汉字  (十二 五十)".
--
-- HOW TO USE:
-- 1. Copy this patch into KOReader's patches directory.
-- 2. Go to "SimpleUI Setting" -> "Home Screen" -> "Edit Home Screen Layout".
-- 3. Find the "Clock" module and open its settings menu.
-- 4. Under "Appearance", open "Clock Style" and switch like "时辰  (午正 三刻)".
-- 5. Under "Appearance", open "Date Format" and switch like "丙午年（马） 八月初一".

-- Language gate: load only for zh_CN / zh_TW; skip otherwise.
local function _detectLang()
    local ok, lang = pcall(function()
        return G_reader_settings:readSetting("language")
    end)
    if not ok or type(lang) ~= "string" then return "" end
    return lang:match("^([a-zA-Z_]+)") or ""
end

local _lang = _detectLang()
local _trad = _lang == "zh_TW"
if not (_lang == "zh_CN" or _trad) then return end

local userpatch = require("userpatch")
local lfs       = require("libs/libkoreader-lfs")

-- Registry state survives dofile() without a _G name.
local _REG_KEY = "2-sui-mclock-lunar/state"
local _reg = debug.getregistry()
local _state = _reg[_REG_KEY]
if type(_state) ~= "table" then
    _state = {}
    _reg[_REG_KEY] = _state
end
local _marks = _state.marks
local _marks_mt = getmetatable(_marks)
if type(_marks) ~= "table" or not _marks_mt or _marks_mt.__mode ~= "k" then
    _marks = setmetatable({}, { __mode = "k" })
    _state.marks = _marks
end

local _MONTH_TRAD   = { "正", "二", "三", "四", "五", "六", "七", "八", "九", "十", "冬", "臘" }
local _MONTH_SIMPL  = { "正", "二", "三", "四", "五", "六", "七", "八", "九", "十", "冬", "腊" }
local _ZODIAC_TRAD  = { "鼠", "牛", "虎", "兔", "龍", "蛇", "馬", "羊", "猴", "雞", "狗", "豬" }
local _ZODIAC_SIMPL = { "鼠", "牛", "虎", "兔", "龙", "蛇", "马", "羊", "猴", "鸡", "狗", "猪" }
local _GAN          = { "甲", "乙", "丙", "丁", "戊", "己", "庚", "辛", "壬", "癸" }
local _ZHI          = { "子", "丑", "寅", "卯", "辰", "巳", "午", "未", "申", "酉", "戌", "亥" }
local _DAY          = { "一", "二", "三", "四", "五", "六", "七", "八", "九", "十" }
local _SHIKE        = { "初刻", "一刻", "二刻", "三刻" }
local _MONTH        = _trad and _MONTH_TRAD or _MONTH_SIMPL
local _ZODIAC       = _trad and _ZODIAC_TRAD or _ZODIAC_SIMPL
local _LEAP         = _trad and "閏" or "闰"

-- 1) 12 shichen x 4 ke, rendered by the host's "word" two-line widget.
--    The timeToWords proxy (build's "word" branch) returns "line1\nline2":
--   line1 = shichen, e.g. "巳正"
--   line2 = ke,      e.g. "初刻"
-- The shichen system has no 12h/24h split, so is_12h is ignored.
local function _shiChenWords(hour, min, is_12h)
    -- One shichen spans two modern hours; odd hour = 初, even hour = 正.
    local line1 = _ZHI[math.floor((hour + 1) / 2) % 12 + 1]
               .. (hour % 2 == 1 and "初" or "正")
    local line2 = _SHIKE[math.floor(min / 15) + 1]
    return line1 .. "\n" .. line2
end

-- 2) Lunar table (1900-2100): one hex entry per Gregorian year.
--    Month lengths and the leap month are unpacked via div+mod, not bit ops.
--    Epoch: 1900-01-31 = lunar 1900-01-01.
local _LUNAR = {
    0x04bd8,0x04ae0,0x0a570,0x054d5,0x0d260,0x0d950,0x16554,0x056a0,0x09ad0,0x055d2,
    0x04ae0,0x0a5b6,0x0a4d0,0x0d250,0x1d255,0x0b540,0x0d6a0,0x0ada2,0x095b0,0x14977,
    0x04970,0x0a4b0,0x0b4b5,0x06a50,0x06d40,0x1ab54,0x02b60,0x09570,0x052f2,0x04970,
    0x06566,0x0d4a0,0x0ea50,0x06e95,0x05ad0,0x02b60,0x186e3,0x092e0,0x1c8d7,0x0c950,
    0x0d4a0,0x1d8a6,0x0b550,0x056a0,0x1a5b4,0x025d0,0x092d0,0x0d2b2,0x0a950,0x0b557,
    0x06ca0,0x0b550,0x15355,0x04da0,0x0a5b0,0x14573,0x052b0,0x0a9a8,0x0e950,0x06aa0,
    0x0aea6,0x0ab50,0x04b60,0x0aae4,0x0a570,0x05260,0x0f263,0x0d950,0x05b57,0x056a0,
    0x096d0,0x04dd5,0x04ad0,0x0a4d0,0x0d4d4,0x0d250,0x0d558,0x0b540,0x0b6a0,0x195a6,
    0x095b0,0x049b0,0x0a974,0x0a4b0,0x0b27a,0x06a50,0x06d40,0x0af46,0x0ab60,0x09570,
    0x04af5,0x04970,0x064b0,0x074a3,0x0ea50,0x06b58,0x055c0,0x0ab60,0x096d5,0x092e0,
    0x0c960,0x0d954,0x0d4a0,0x0da50,0x07552,0x056a0,0x0abb7,0x025d0,0x092d0,0x0cab5,
    0x0a950,0x0b4a0,0x0baa4,0x0ad50,0x055d9,0x04ba0,0x0a5b0,0x15176,0x052b0,0x0a930,
    0x07954,0x06aa0,0x0ad50,0x05b52,0x04b60,0x0a6e6,0x0a4e0,0x0d260,0x0ea65,0x0d530,
    0x05aa0,0x076a3,0x096d0,0x04afb,0x04ad0,0x0a4d0,0x1d0b6,0x0d250,0x0d520,0x0dd45,
    0x0b5a0,0x056d0,0x055b2,0x049b0,0x0a577,0x0a4b0,0x0aa50,0x1b255,0x06d20,0x0ada0,
    0x14b63,0x09370,0x049f8,0x04970,0x064b0,0x168a6,0x0ea50,0x06b20,0x1a6c4,0x0aae0,
    0x0a2e0,0x0d2e3,0x0c960,0x0d557,0x0d4a0,0x0da50,0x05d55,0x056a0,0x0a6d0,0x055d4,
    0x052d0,0x0a9b8,0x0a950,0x0b4a0,0x0b6a6,0x0ad50,0x055a0,0x0aba4,0x0a5b0,0x052b0,
    0x0b273,0x06930,0x07337,0x06aa0,0x0ad50,0x14b55,0x04b60,0x0a570,0x054e4,0x0d160,
    0x0e968,0x0d520,0x0daa0,0x16aa6,0x056d0,0x04ae0,0x0a9d4,0x0a2d0,0x0d150,0x0f252,
    0x0d520,
}

local function _leapMonth(y) return _LUNAR[y - 1899] % 16 end

local function _leapDays(y)
    if _leapMonth(y) == 0 then return 0 end
    return (math.floor(_LUNAR[y - 1899] / 65536) % 2 == 1) and 30 or 29
end

local function _monthDays(y, m)
    -- m=1 reads bit 15, m=12 reads bit 4
    return (math.floor(_LUNAR[y - 1899] / (2 ^ (16 - m))) % 2 == 1) and 30 or 29
end

local function _lunarYearDays(y)
    local sum = 348  -- 12 * 29 baseline
    for i = 15, 4, -1 do
        if math.floor(_LUNAR[y - 1899] / (2 ^ i)) % 2 == 1 then
            sum = sum + 1
        end
    end
    return sum + _leapDays(y)
end

-- Julian Day Number for a Gregorian date.
local function _julianDay(yr, mo, dy)
    local a  = math.floor((14 - mo) / 12)
    local y2 = yr + 4800 - a
    local m2 = mo + 12 * a - 3
    return dy + math.floor((153 * m2 + 2) / 5) + 365 * y2
           + math.floor(y2 / 4) - math.floor(y2 / 100) + math.floor(y2 / 400) - 32045
end

-- Gregorian (y, m, d) -> lunar. Epoch 1900-01-31 = lunar 1900-01-01 (offset 0).
local function _solarToLunar(y, m, d)
    -- 1900-01-31 JDN = 2415051 (1900-01-01 JDN 2415021 + 30 days)
    local offset = _julianDay(y, m, d) - 2415051
    if offset < 0 then return nil end
    local i      = 1900
    while i <= 2100 do
        local yd = _lunarYearDays(i)
        if offset < yd then break end
        offset = offset - yd
        i      = i + 1
    end
    if i > 2100 then return nil end

    local ly        = i
    local leap      = _leapMonth(ly)
    local i2        = 1
    local leap_done = false
    -- i2 = the real month number; the leap month is flagged separately and does not advance i2.
    -- The loop runs at most 13 times; i2 advances only after a regular month.
    while i2 <= 12 do
        local mlen, cur_leap
        if leap > 0 and i2 == leap + 1 and not leap_done then
            -- leap month follows month `leap`
            cur_leap, leap_done, mlen = true, true, _leapDays(ly)
        else
            cur_leap, mlen = false, _monthDays(ly, i2)
        end
        if offset < mlen then
            return { year = ly, month = cur_leap and leap or i2,
                     day = offset + 1, isLeap = cur_leap }
        end
        offset = offset - mlen
        if not cur_leap then i2 = i2 + 1 end
    end
    -- Defensive guard: this branch is unreachable for valid dates in 1900-2100.
    return nil
end

-- 1864 = 甲子, the start of the 60-year cycle.
local function _ganZhi(y)
    local idx = ((y - 1864) % 60 + 60) % 60
    return _GAN[idx % 10 + 1] .. _ZHI[idx % 12 + 1]
end

local function _shuXiang(y)
    return _ZODIAC[(((y - 4) % 12) + 12) % 12 + 1]
end

local function _lunarDay(d)
    if d == 10 then return "初十" end
    if d == 20 then return "二十" end
    if d == 30 then return "三十" end
    local u = d % 10
    if d < 10 then return "初" .. _DAY[d] end
    if d < 20 then return "十" .. _DAY[u] end
    return "廿" .. _DAY[u]
end

-- Cache by calendar day. `now` is optional, defaults to os.time;
-- the host's two-arg menu preview passes its own timestamp.
local _lunarKey, _lunarText

local function _localDateLunar(now)
    local t = os.date("*t", now or os.time())
    if not t or not t.year or not t.month or not t.day then return nil end
    local key = t.year * 10000 + t.month * 100 + t.day
    if key == _lunarKey then return _lunarText end
    local r = _solarToLunar(t.year, t.month, t.day)
    if not r or not r.year or not r.month or not r.day then return nil end
    _lunarKey, _lunarText = key, string.format("%s年（%s） %s%s月%s",
        _ganZhi(r.year), _shuXiang(r.year), r.isLeap and _LEAP or "", _MONTH[r.month], _lunarDay(r.day))
    return _lunarText
end

-- 3) Lunar date adapter and raw style reader.
-- Depends on upstream: getClockStyle whitelists "shichen" to "digital", so read
-- the raw store value; _style_key comes from its SETTING_STYLE upvalue.
local _style_key = "clock_style"
local _sui_settings
-- Depends on upstream: timeToWords takes no pfx, so the style wrapper records it.
local _currentPfx

local function _getStore()
    if type(_sui_settings) ~= "table" then
        local ok, store = pcall(require, "infra/sui_store")
        if not ok or type(store) ~= "table" then return nil end
        _sui_settings = store
    end
    return _sui_settings
end

-- build calls the shared _formatDate(date_fmt); the Date Format menu preview calls _formatDate(fmt, now). 
-- Both shapes are forwarded unchanged for Gregorian formats.
local _format_orig
local function _formatDateLunarAdapter(fmt, now, ...)
    if fmt == "lunar" then
        local ok, v = pcall(_localDateLunar, now)
        if ok and type(v) == "string" then return v end
    end
    return _format_orig(fmt, now, ...)
end
_marks[_formatDateLunarAdapter] = true

local function _rawStyle(pfx)
    local store = _getStore()
    if not store then return nil end
    local ok, v = pcall(store.readSetting, store, (pfx or "") .. _style_key)
    if ok then return v end
    return nil
end

local MODULE_NAME = "modules/module_clock"

local function _searchPath(name)
    local filename = name:gsub("%.", "/")
    for tpl in tostring(package.path or ""):gmatch("[^;]+") do
        local p = tpl:gsub("%?", (filename:gsub("%%", "%%%%")))
        if lfs.attributes(p, "mode") == "file" then return p end
    end
    return nil
end

local function _appendRoot(root)
    if not root or root == "" then return end
    local entry = root .. "/?.lua"
    if not tostring(package.path):find(entry, 1, true) then
        package.path = tostring(package.path)
            .. (tostring(package.path):sub(-1) == ";" and "" or ";") .. entry
    end
end

-- The patch loads before PluginLoader, so package.path lacks SimpleUI's root.
-- Scan plugins/ and the data dir's plugins/.
local function _ensurePaths()
    local roots = { "plugins" }
    local ok_ds, DataStorage = pcall(require, "datastorage")
    if ok_ds and DataStorage and DataStorage.getDataDir then
        local ok_dd, data_dir = pcall(DataStorage.getDataDir, DataStorage)
        if ok_dd and data_dir then
            table.insert(roots, tostring(data_dir) .. "/plugins")
        end
    end

    for _, dir in ipairs(roots) do
        if lfs.attributes(dir, "mode") == "directory" then
            for entry in lfs.dir(dir) do
                if entry:match("%.koplugin$") then
                    local root = dir .. "/" .. entry
                    if lfs.attributes(root .. "/" .. MODULE_NAME .. ".lua", "mode") == "file" then
                        _appendRoot(root)
                    end
                end
            end
        end
    end
end

-- 4) Menu: keep the host's static "Clock Style" sub_item_table; relabel the
--    Word row, fix its checked_func, and append the shichen row.
local _SHICHEN_NAME  = _trad and "時辰" or "时辰"
local _SHICHEN_LABEL = _SHICHEN_NAME .. "  (午正 三刻)"
local _TEXT_LABEL    = (_trad and "漢字" or "汉字") .. "  (十二 五十)"
-- The host suffix is a literal (no _()), so it stays stable across locales.
-- The callback-dump check is a fallback in case the suffix changes.
local function _isWordRow(item)
    if type(item) ~= "table" then return false end
    if type(item.text) == "string" and item.text:find("(Twelve Fifty)", 1, true) then
        return true
    end
    if type(item.callback) == "function" then
        local ok, dump = pcall(string.dump, item.callback)
        if ok and type(dump) == "string" and dump:find("word", 1, true) then
            return true
        end
    end
    return false
end

local function _findWordRow(items, parent)
    if type(items) ~= "table" then return nil end
    for _, item in ipairs(items) do
        if type(item) == "table" then
            if _isWordRow(item) then return item, parent end
            local row, par = _findWordRow(item.sub_item_table, item)
            if row then return row, par end
        end
    end
    return nil
end

local function _wrapMenuItems(mod, set_style_fn)
    local orig = mod.getMenuItems
    if type(orig) ~= "function" or _marks[orig] then return end
    local wrapper = function(ctx_menu)
        local pfx = type(ctx_menu) == "table" and ctx_menu.pfx or ""
        local refresh = type(ctx_menu) == "table" and ctx_menu.refresh or nil
        local items = orig(ctx_menu)
        local row, parent = _findWordRow(items, nil)
        if row and parent and type(parent.sub_item_table) == "table" then
            -- Relabel Word row; zh-only, PO optional.
            row.text = _TEXT_LABEL
            -- Compare raw so Word and shichen never both tick.
            row.checked_func = function() return _rawStyle(pfx) == "word" end
            if type(parent.value_func) == "function" then
                local orig_vf = parent.value_func
                parent.value_func = function(...)
                    if _rawStyle(pfx) == "shichen" then return _SHICHEN_NAME end
                    return orig_vf(...)
                end
            end
            local subs = parent.sub_item_table
            local has_shichen, word_idx = false, nil
            for i, r in ipairs(subs) do
                if r == row then word_idx = i end
                if type(r) == "table" and r.text == _SHICHEN_LABEL then
                    has_shichen = true
                    break
                end
            end
            if not has_shichen then
                local apply_style = set_style_fn
                if type(apply_style) ~= "function" then
                    -- Fallback: setClockStyle is a raw saveSetting.
                    apply_style = function(prefix, val)
                        local store = _getStore()
                        if store then
                            pcall(store.saveSetting, store, (prefix or "") .. _style_key, val)
                        end
                    end
                end
                local shichen_row = {
                    text           = _SHICHEN_LABEL,
                    radio          = true,
                    checked_func   = function() return _rawStyle(pfx) == "shichen" end,
                    keep_menu_open = true,
                    callback       = function()
                        apply_style(pfx, "shichen")
                        if type(refresh) == "function" then refresh() end
                    end,
                }
                -- Place after Word, before Analogue; fall back to append if
                -- the Word row is not a direct child of subs.
                table.insert(subs, (word_idx or #subs) + 1, shichen_row)
            end
        end
        return items
    end
    _marks[wrapper] = true
    mod.getMenuItems = wrapper
end

-- 5) Injection
--    Weak keys: when SimpleUI rebuilds the module on Reader<->FM switches,
--    the old key dies and the new table is patched again.
local _applied = setmetatable({}, { __mode = "k" })

local function _replaceUpValue(fn, up_name, replacement)
    if type(fn) ~= "function" then return false end
    -- getUpValue returns "last index + 1" for a missing name, so check both
    -- the value type and the index type, not just whether idx == nil.
    local cur, idx = userpatch.getUpValue(fn, up_name)
    if type(cur) ~= "function" or type(idx) ~= "number" then return false end
    if cur == replacement or _marks[cur] then return true end
    userpatch.replaceUpValue(fn, idx, replacement)
    return true
end

local function _apply(mod)
    if type(mod) ~= "table" or type(mod.build) ~= "function" then return false end
    if _marks[mod.getMenuItems] then return true end
    if _applied[mod] then return true end

    -- Phase 1: read all slots; defer writes until all found.
    local build = userpatch.getUpValue(mod.build, "build")
    local words_fn, style_fn, style_idx, get_date_format, values
    local format_fn, format_idx
    local orig_menu, set_style_fn
    if type(build) == "function" then
        words_fn        = userpatch.getUpValue(build, "timeToWords")
        style_fn, style_idx = userpatch.getUpValue(build, "getClockStyle")
        get_date_format = userpatch.getUpValue(build, "getDateFormat")
        format_fn, format_idx = userpatch.getUpValue(build, "_formatDate")
    end
    local style_key
    if type(style_fn) == "function" then
        style_key = userpatch.getUpValue(style_fn, "SETTING_STYLE")
    end
    if type(get_date_format) == "function" then
        values = userpatch.getUpValue(get_date_format, "DATE_FORMAT_VALUES")
    end
    orig_menu = mod.getMenuItems
    if type(orig_menu) == "function" then
        -- Shared with build; try both entry points so either can supply _formatDate / DATE_FORMAT_VALUES.
        local menu_format, menu_format_idx = userpatch.getUpValue(orig_menu, "_formatDate")
        if type(format_fn) ~= "function" and type(menu_format) == "function" then
            format_fn, format_idx = menu_format, menu_format_idx
        end
        if type(values) ~= "table" then
            local menu_values = userpatch.getUpValue(orig_menu, "DATE_FORMAT_VALUES")
            if type(menu_values) == "table" then values = menu_values end
        end
        set_style_fn = userpatch.getUpValue(orig_menu, "setClockStyle")
    end
    if type(style_key) ~= "string" then style_key = "clock_style" end

    -- Phase 2: abort on upvalue-layout drift; never inject a half clock.
    local missing = {}
    if type(build) ~= "function" then missing[#missing + 1] = "build" end
    if type(words_fn) ~= "function" then missing[#missing + 1] = "timeToWords" end
    if type(style_fn) ~= "function" or type(style_idx) ~= "number" then
        missing[#missing + 1] = "getClockStyle"
    end
    if type(values) ~= "table" then missing[#missing + 1] = "DATE_FORMAT_VALUES" end
    if type(format_fn) ~= "function" or type(format_idx) ~= "number" then
        missing[#missing + 1] = "_formatDate"
    end
    if #missing > 0 then return false end

    -- Phase 3: fixed commit order; mark each wrapper (no re-nesting).
    -- 1. Append lunar if absent; shared: menu + getDateFormat's readChoice whitelist.
    local has_lunar = false
    for _, v in ipairs(values) do
        if v == "lunar" then has_lunar = true; break end
    end
    if not has_lunar then values[#values + 1] = "lunar" end

    -- 2. Lunar-only _formatDate adapter before menu wrapper; previews see it. Try both slots; marks dedupe.
    -- Recover the original formatter when retrying an existing adapter.
    local format_orig = format_fn
    if _marks[format_fn] then
        format_orig = userpatch.getUpValue(format_fn, "_format_orig")
    end
    if type(format_orig) ~= "function" or _marks[format_orig] then
        return false
    end
    _format_orig = format_orig
    local lunar_adapter = _formatDateLunarAdapter
    _replaceUpValue(build, "_formatDate", lunar_adapter)
    if type(orig_menu) == "function" then
        _replaceUpValue(orig_menu, "_formatDate", lunar_adapter)
    end

    -- 3. getClockStyle word-mask: shichen -> "word" for build/getHeight; they pick the two-line widget/height.
    _style_key = style_key
    local orig_style = style_fn
    local style_wrapper = function(pfx)
        -- timeToWords has no pfx; record the last caller (build calls first).
        _currentPfx = pfx
        if _rawStyle(pfx) == "shichen" then return "word" end
        return orig_style(pfx)
    end
    _marks[style_wrapper] = true
    _replaceUpValue(build, "getClockStyle", style_wrapper)

    -- 4. timeToWords dispatcher: shichen words only for the shichen style.
    local orig_words = words_fn
    local words_dispatcher = function(hour, min, is_12h)
        if _currentPfx and _rawStyle(_currentPfx) == "shichen" then
            return _shiChenWords(hour, min, is_12h)
        end
        return orig_words(hour, min, is_12h)
    end
    _marks[words_dispatcher] = true
    _replaceUpValue(build, "timeToWords", words_dispatcher)

    -- 5. Menu: append shichen row, relabel Word, fix its check and parent value_func.
    if type(orig_menu) == "function" then
        _wrapMenuItems(mod, set_style_fn)
    end

    _applied[mod] = true
    return true
end

local function _tryApply(mod)
    pcall(_apply, mod)
end

-- 6) Loading
--    SimpleUI drops the clock module from package.loaded on each switch, 
--    but package.preload persists; each rebuild re-runs the loader and re-injects.
local function _makeLoader()
    local loader
    loader = function()
        -- LuaJIT seeds package.loaded[MODULE_NAME] with a sentinel before
        -- calling the preload loader; clear both the sentinel and our own
        -- entry to avoid a false cycle on the inner require.
        package.preload[MODULE_NAME] = nil
        package.loaded[MODULE_NAME]  = nil
        local ok, mod = pcall(require, MODULE_NAME)
        if not ok then
            package.loaded[MODULE_NAME] = nil
            package.preload[MODULE_NAME] = loader  -- keep hook for retry
            error(mod, 0)  -- behave like an unpatched require failure
        end
        _tryApply(mod)
        package.preload[MODULE_NAME] = loader  -- reinstall for next rebuild
        return mod
    end
    return loader
end

-- Runs on dofile and on every SimpleUI instantiation,
-- so hot reload and plugins loaded after this patch are covered as well.
local function install()
    pcall(function()
        local mod = package.loaded[MODULE_NAME]
        if type(mod) == "table" and type(mod.build) == "function" then
            _tryApply(mod)  -- already loaded: patch now
        end
        _ensurePaths()  -- For source lookup only.
        if _searchPath(MODULE_NAME) then
            package.preload[MODULE_NAME] = _makeLoader()
        end
    end)
end

-- One forwarding callback instead of one per dofile(): the framework appends
-- unconditionally, and the trampoline always reaches the newest install().
_state.install = install
if not _state.registered then
    local ok = pcall(userpatch.registerPatchPluginFunc, "simpleui", function(...)
        local fn = _state.install
        if fn then return fn(...) end
    end)
    if ok then _state.registered = true end
end
install()
