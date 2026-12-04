-- 2-sui-mcoverdeck-desc.lua — KOReader Patch
-- Based on: https://github.com/omer-faruq/simpleui_ext.koplugin/blob/main/patches/patch_coverdeck_description.lua
-- Copyright remains with the original author(s)
--
-- Adds a book-description block to SimpleUI's Coverdeck module.
-- (simpleui.koplugin/modules/module_coverdeck.lua)
--
-- HOW TO USE:
-- 1. Copy this patch into KOReader's patches directory.
-- 2. Go to "SimpleUI Setting" -> "Home Screen" -> "Edit Home Screen Layout".
-- 3. Find the "Cover Deck" module and open its settings menu to toggle the "Description Line" option.

local userpatch       = require("userpatch")
local Blitbuffer      = require("ffi/blitbuffer")
local Font            = require("ui/font")
local Geom            = require("ui/geometry")
local CenterContainer = require("ui/widget/container/centercontainer")
local TextBoxWidget   = require("ui/widget/textboxwidget")
local TextWidget      = require("ui/widget/textwidget")
local VerticalSpan    = require("ui/widget/verticalspan")
local Widget          = require("ui/widget/widget")

local MODULE_ID         = "coverdeck"
local SETTING_KEY       = "coverdeck_desc_enabled"
local LINES_KEY         = "coverdeck_desc_lines"
local ALIGN_KEY         = "coverdeck_desc_align"
local MODULE_KEY        = "coverdeck_enabled"
local DEFAULT_PFX       = "simpleui_hs_"
local DEFAULT_ENABLED   = false
local LINES_MIN         = 1
local LINES_MAX         = 5
local DEFAULT_LINES     = 3
local DEFAULT_ALIGN     = "justified"
local LINE_HEIGHT_F     = 1.3
local PLACEHOLDER_RATIO = 0.8
local BLURB_MAX_BYTES   = 2400
local ITALIC_SLANT      = 0.22

local _ALIGN_LABELS = {
    { value = "left",      label = "Left",      alignment = "left",   justified = false },
    { value = "right",     label = "Right",     alignment = "right",  justified = false },
    { value = "center",    label = "Center",    alignment = "center", justified = false },
    { value = "justified", label = "Justified", alignment = "left",   justified = true  },
}

local _ALIGN_BY_VALUE = {}
for _, o in ipairs(_ALIGN_LABELS) do _ALIGN_BY_VALUE[o.value] = o end

local _marks = _G.__suicddesc_marks
if type(_marks) ~= "table" then
    _marks = setmetatable({}, { __mode = "k" })
    _G.__suicddesc_marks = _marks
end

-- SimpleUI modules, loaded lazily from install().
local _REQUIRED = {
    UI       = "infra/sui_core",
    Config   = "infra/sui_config",
    Style    = "features/sui_style",
    Store    = "infra/sui_store",
    Registry = "modules/moduleregistry",
}

local _OPTIONAL = {
    SH       = "modules/module_books_shared",
    I18n     = "infra/sui_i18n",
}

local _sui

local function _loadSui()
    if _sui ~= nil and package.loaded["infra/sui_core"] == _sui.UI then
        return _sui
    end

    local fresh, missing = {}
    for k, path in pairs(_REQUIRED) do
        local ok, m = pcall(require, path)
        if not (ok and m) then missing = k .. " (" .. path .. ")"; break end
        fresh[k] = m
    end
    if missing then
        return _sui
    end
    for k, path in pairs(_OPTIONAL) do
        local ok, m = pcall(require, path)
        fresh[k] = (ok and m) or nil
    end
    if _sui ~= nil then
        for k, v in pairs(fresh) do _sui[k] = v end
    else
        _sui = fresh
    end
    return _sui
end


local function _pfx(p)
    return (type(p) == "string" and p ~= "") and p or DEFAULT_PFX
end

local _rk_pfx, _rk_slot

local function _readKey(pfx, key)
    local p = pfx or ""
    if _rk_pfx ~= p then
        _rk_slot = {
            [SETTING_KEY] = p .. SETTING_KEY,
            [LINES_KEY]   = p .. LINES_KEY,
            [ALIGN_KEY]   = p .. ALIGN_KEY,
        }
        _rk_pfx = p
    end
    return _rk_slot[key]
end

local function _writeKey(pfx, key) return _readKey(pfx, key) end

local function _read(sui, pfx, key, default, coerce)
    local v = sui.Store:readSetting(_readKey(pfx, key))
    if v == nil then return default end
    return coerce(v)
end

local function _asBool(v) return v == true end

local function _asLines(v)
    local n = tonumber(v)
    if not n then return DEFAULT_LINES end
    n = math.floor(n)
    return math.min(LINES_MAX, math.max(LINES_MIN, n))
end

local function _asAlign(v)
    return _ALIGN_BY_VALUE[v] and v or DEFAULT_ALIGN
end

local function _enabled(sui, pfx) return _read(sui, pfx, SETTING_KEY, DEFAULT_ENABLED, _asBool) end
local function _lines(sui, pfx)   return _read(sui, pfx, LINES_KEY,   DEFAULT_LINES,   _asLines) end
local function _align(sui, pfx)   return _read(sui, pfx, ALIGN_KEY,   DEFAULT_ALIGN,   _asAlign) end

local function _moduleOn(sui, mod, pfx)
    local ok, on = pcall(sui.Registry.isEnabled, mod, _pfx(pfx))
    return ok and on == true
end

local function _lc(sui, s)
    if sui.I18n and type(sui.I18n.translate) == "function" then
        local ok, t = pcall(sui.I18n.translate, s)
        if ok and type(t) == "string" and t ~= "" then return t end
    end
    return s
end
-- Geometry: font sizing matched to the module's info text.
local function _infoFace(sui, ctx, ratio)
    local Config, Style = sui.Config, sui.Style
    if not (Style and Style.FS_DETAIL and Style.FACE_REGULAR) then return nil end
    if not (Config.getModuleScale and Config.getItemLabelScale) then return nil end

    local pfx = (ctx and ctx.pfx) or ""
    local c   = ctx and ctx.cfg and ctx.cfg.coverdeck
    local lf  = (ctx and ctx.landscape_factor) or 1

    local scale     = (c and c.scale     or Config.getModuleScale("coverdeck", pfx)) * lf
    local lbl_scale = (c and c.lbl_scale or Config.getItemLabelScale("coverdeck", pfx)) * lf
    local fs0 = math.max(7, math.floor(Style.FS_DETAIL * scale * lbl_scale))
    local fs  = math.max(1, math.floor(fs0 * (ratio or 1)))
    return Font:getFace(Style.FACE_REGULAR, fs)
end

-- Synthetic italic: an offscreen mask blitted row-by-row with a slant offset.
local ItalicText = Widget:extend{
    text = nil, face = nil, fgcolor = nil,
    _w = 0, _h = 0, _mask = nil,
}

local _mask_key, _mask_w, _mask_h, _mask_bb

local function _italicMask(text, face)
    local key = tostring(text) .. "\0" .. tostring(face and face.size)
    if _mask_key == key then return _mask_bb end

    local tw = TextWidget:new{
        text = text, face = face, fgcolor = Blitbuffer.COLOR_WHITE, padding = 0,
    }
    local size = tw:getSize()
    local w, h = size.w, size.h
    if not (w > 0 and h > 0) then
        tw:free()
        return nil
    end

    -- White-on-black glyphs form an alpha coverage mask.
    local src = Blitbuffer.new(w, h, Blitbuffer.TYPE_BB8)
    src:fill(Blitbuffer.COLOR_BLACK)
    tw:paintTo(src, 0, 0)
    tw:free()

    local pad = math.ceil(ITALIC_SLANT * h)
    local dst = Blitbuffer.new(w + pad, h, Blitbuffer.TYPE_BB8)
    dst:fill(Blitbuffer.COLOR_BLACK)
    for y = 0, h - 1 do
        dst:colorblitFrom(src, math.floor(ITALIC_SLANT * (h - 1 - y)), y, 0, y,
                          w, 1, Blitbuffer.COLOR_WHITE)
    end
    src:free()

    _mask_key, _mask_w, _mask_h, _mask_bb = key, w + pad, h, dst
    return dst
end

function ItalicText:_measure()
    if self._mask or self._failed then return end
    if not _italicMask(self.text, self.face) then
        self._failed = true   -- stop retrying on every repaint
        return
    end
    self._w, self._h, self._mask = _mask_w, _mask_h, _mask_bb
end

function ItalicText:getSize()
    self:_measure()
    return Geom:new{ w = self._w, h = self._h }
end

function ItalicText:paintTo(bb, x, y)
    self:_measure()
    if not self._mask then return end
    bb:colorblitFrom(self._mask, x, y, 0, 0, self._w, self._h, self.fgcolor)
end

local function _italicOrNil(text, face, fgcolor)
    local it = ItalicText:new{ text = text, face = face, fgcolor = fgcolor }
    return it:getSize().w > 0 and it or nil
end

-- Build the blurb widget and append it to the module's outer VerticalGroup.
-- Trim to a byte budget on a character boundary.
local function _trimUtf8(s, max_bytes)
    if #s <= max_bytes then return s end
    local i = max_bytes
    while i > 1 do
        local b = s:byte(i)
        if not (b >= 0x80 and b < 0xC0) then break end   -- stop at a lead byte
        i = i - 1
    end
    local b = s:byte(i) or 0
    local need = b >= 0xF0 and 4 or b >= 0xE0 and 3 or b >= 0xC0 and 2 or 1
    if i + need - 1 > max_bytes then
        i = i - 1            -- the character at i does not fit: drop it whole
    else
        i = i + need - 1     -- it fits: keep it whole
    end
    if i <= 0 then return "…" end
    return s:sub(1, i) .. "…"
end

-- Fold whitespace so the widget can reflow the text.
local function _normalizeWhitespace(s)
    local t = s:gsub("%s+", " ")
    return t:match("^%s*(.-)%s*$")
end

-- Fixed-size centred box keeps the module height stable.
local function _fixedBox(child, inner_w, box_h)
    return CenterContainer:new{ dimen = Geom:new{ w = inner_w, h = box_h }, child }
end

local function _try(cur, fn, ...)
    local ok, v = pcall(fn, ...)
    if ok and v then return v end
    return cur
end

local function _blurb(sui, ctx, text, face, inner_w, box_h, align)
    local o = _ALIGN_BY_VALUE[align] or _ALIGN_BY_VALUE[DEFAULT_ALIGN]
    local args = {
        text      = _trimUtf8(text, BLURB_MAX_BYTES),
        face      = face,
        width     = inner_w,
        height    = box_h,
        height_adjust = true,
        height_overflow_show_ellipsis = true,
        alignment = o.alignment,
        justified = o.justified,
        fgcolor   = sui.UI.CLR_TEXT_SUB or Blitbuffer.COLOR_BLACK,
    }

    local tb
    if ctx and ctx.has_wallpaper and sui.UI.makeAlphaTextBox then
        tb = _try(tb, sui.UI.makeAlphaTextBox, args)
    end
    if not tb then tb = TextBoxWidget:new(args) end

    return tb
end

-- Placeholder for books without a description; upright fallback if rasterising is unavailable.
local function _placeholder(sui, face)
    if not face then return nil end
    local fgcolor = sui.UI.CLR_TEXT_SUB or Blitbuffer.COLOR_BLACK
    local line = _lc(sui, "No book description available")

    local child
    child = _try(child, _italicOrNil, line, face, fgcolor)
    if not child then
        child = TextWidget:new{ text = line, face = face, fgcolor = fgcolor, padding = 0 }
    end

    return child
end

local function _descFor(sui, fp, ctx)
    local SH = sui.SH
    if not (SH and type(SH.getBookData) == "function") then return nil end
    local ok, bd = pcall(SH.getBookData, fp, ctx and ctx.prefetched and ctx.prefetched[fp])
    if not (ok and type(bd) == "table") then return nil end
    local d = bd.description
    if type(d) ~= "string" then return nil end
    d = _normalizeWhitespace(d)
    if d == "" then return nil end
    return d
end

local function _appendDescription(result, w, ctx, sui, mod)
    local pfx = ctx and ctx.pfx
    if not _moduleOn(sui, mod, pfx) then return end
    if not _enabled(sui, pfx) then return end

    -- Depends on coverdeck build return: _center_fp and a VerticalGroup at [1].
    local fp = result and result._center_fp
    if type(fp) ~= "string" then return end

    local vg = result[1]
    if type(vg) ~= "table" or #vg == 0 then return end

    local face = _infoFace(sui, ctx)
    if not (face and type(face.size) == "number") then return end
    local line_h = math.floor(LINE_HEIGHT_F * face.size + 0.5)
    local inner_w = w - (sui.UI.PAD or 0) * 2
    if inner_w <= 0 then return end

    local box_h = line_h * _lines(sui, pfx)
    local text  = _descFor(sui, fp, ctx)
    local widget
    if text then
        widget = _blurb(sui, ctx, text, face, inner_w, box_h, _align(sui, pfx))
    else
        widget = _placeholder(sui, _infoFace(sui, ctx, PLACEHOLDER_RATIO))
    end
    if not widget then return end
    widget = _fixedBox(widget, inner_w, box_h)

    local pad2 = sui.UI.PAD2 or 0
    -- Reuse the module's span pool.
    local span
    if sui.SH and type(sui.SH.vspan) == "function" then
        span = _try(span, sui.SH.vspan, pad2, ctx and ctx.vspan_pool)
    end
    vg[#vg + 1] = span or VerticalSpan:new{ width = pad2 }
    vg[#vg + 1] = widget
end

local function _wrapBuild(mod, sui)
    if _marks[mod.build] then return end
    local orig = mod.build
    local wrapper = function(w, ctx, ...)
        local result = orig(w, ctx, ...)
        pcall(_appendDescription, result, w, ctx, sui, mod)
        return result
    end
    _marks[wrapper] = true
    mod.build = wrapper
end

-- setEnabled(): reset the blurb switch when the module leaves the layout.
local function _wrapSetEnabled(mod, sui)
    if _marks[mod.setEnabled] then return end
    local orig = mod.setEnabled
    local mkey = mod.enabled_key or MODULE_KEY
    local wrapper = function(pfx, on)
        pfx = pfx or ""
        local p   = _pfx(pfx)
        local now = (on == true)
        pcall(function()
            local prev = sui.Store:readSetting(p .. mkey)
            if type(orig) == "function" then
                pcall(orig, pfx, now)
            end
            sui.Store:saveSetting(p .. mkey, now)
            if prev ~= nil and prev ~= now then
                sui.Store:saveSetting(_writeKey(pfx, SETTING_KEY), false)
            end
        end)
    end
    _marks[wrapper] = true
    mod.setEnabled = wrapper
end

-- getMenuItems(): add a "Description" group after "Progress Badge".
-- Rows carry text or text_func; match by translated label.
local function _labelIndex(items, label)
    for i, it in ipairs(items) do
        if type(it) == "table" then
            if it.text == label then return i end
            if type(it.text_func) == "function" then
                local ok, t = pcall(it.text_func)
                if ok and t == label then return i end
            end
        end
    end
end

local function _descRow(sui, pfx, refresh)
    local Config = sui.Config
    local refresh = (type(refresh) == "function") and refresh or function() end

    local function state()
        return _enabled(sui, pfx) and _lc(sui, "On") or _lc(sui, "Off")
    end

    -- Requires Config.makeStepperItem / makeRadioSubmenuItem from upstream.
    local lines_item = Config.makeStepperItem({
        text_func     = function() return _lc(sui, "Number of Lines") end,
        title         = _lc(sui, "Number of Lines"),
        info          = _lc(sui, "Number of lines to display for the book description, ranging from 1 to 5, with a default value of 3."),
        value_min     = LINES_MIN,
        value_max     = LINES_MAX,
        value_step    = 1,
        default_value = DEFAULT_LINES,
        get           = function() return _lines(sui, pfx) end,
        set           = function(v) sui.Store:saveSetting(_writeKey(pfx, LINES_KEY), v) end,
        refresh       = refresh,
    })
    local options = {}
    for _, o in ipairs(_ALIGN_LABELS) do
        options[#options + 1] = { value = o.value, label = _lc(sui, o.label) }
    end
    local align_item = Config.makeRadioSubmenuItem({
        text         = _lc(sui, "Text Alignment"),
        options      = options,
        get          = function() return _align(sui, pfx) end,
        set          = function(v) sui.Store:saveSetting(_writeKey(pfx, ALIGN_KEY), v) end,
        refresh      = refresh,
    })
    align_item.help_text = _lc(sui, "Text alignment of the book description.")

    return {
        text_func      = function() return _lc(sui, "Description Line") end,
        value_func     = state,
        mandatory_func = state,
        sub_item_table = {
            {
                text           = _lc(sui, "Description Line"),
                checked_func   = function() return _enabled(sui, pfx) end,
                keep_menu_open = true,
                callback       = function()
                    sui.Store:saveSetting(_writeKey(pfx, SETTING_KEY), not _enabled(sui, pfx))
                    refresh()
                end,
            },
            lines_item,
            align_item,
        },
    }
end

local function _wrapMenuItems(mod, sui)
    if type(mod.getMenuItems) ~= "function" or _marks[mod.getMenuItems] then return end
    local orig = mod.getMenuItems
    local wrapper = function(ctx_menu, ...)
        local items = orig(ctx_menu, ...)
        if type(items) == "table" and type(ctx_menu) == "table"
           and _moduleOn(sui, mod, ctx_menu.pfx) then
            local ok_e, entry = pcall(_descRow, sui, ctx_menu.pfx or "", ctx_menu.refresh)
            if ok_e and type(entry) == "table" then
                local idx = _labelIndex(items, _lc(sui, "Progress Badge"))
                table.insert(items, (idx or #items) + 1, entry)
            end
        end
        return items
    end
    _marks[wrapper] = true
    mod.getMenuItems = wrapper
end

-- Weak-keyed so a reloaded module is re-wrapped.
local _applied = setmetatable({}, { __mode = "k" })

local function _apply(mod)
    -- Requires coverdeck.build to hook; without it nothing is injected.
    if type(mod.build) ~= "function" then return false end
    if _applied[mod] then return true end

    local sui = _loadSui()
    if not sui then return false end

    _wrapBuild(mod, sui)
    _wrapMenuItems(mod, sui)
    _wrapSetEnabled(mod, sui)

    _applied[mod] = true
    return true
end

-- Load the module through the registry on dofile and every instantiation.
local function install()
    pcall(function()
        local sui = _loadSui()
        -- Requires Registry.get("coverdeck") from upstream.
        if not (sui and type(sui.Registry.get) == "function") then return end
        local ok_m, mod = pcall(sui.Registry.get, MODULE_ID)
        if not (ok_m and type(mod) == "table") then return end
        pcall(_apply, mod)
    end)
end

pcall(userpatch.registerPatchPluginFunc, "simpleui", install)
install()
