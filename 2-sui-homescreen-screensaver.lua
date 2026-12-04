-- 2-sui-homescreen-screensaver.lua — KOReader Patch
-- Based on: https://github.com/omer-faruq/simpleui_ext.koplugin/blob/main/patches/patch_screensaver_homescreen.lua
-- Copyright remains with the original author(s)
--
-- Adds "Show SimpleUI home screen on sleep screen" to Wallpaper settings.
--
-- HOW TO USE:
-- 1. Copy this patch into KOReader's patches directory.
-- 2. Go to "Settings" -> "Screen" -> "Sleep screen" -> "Wallpaper".
-- 3. Select "Show SimpleUI home screen on sleep screen".
-- 4. Open "Home screen page" to choose a page or random，0 = random, other numbers = the corresponding page.

local T               = require("ffi/util").template
local bit             = require("bit")
local Device          = require("device")
local UIManager       = require("ui/uimanager")
local Blitbuffer      = require("ffi/blitbuffer")
local Geom            = require("ui/geometry")
local Font            = require("ui/font")
local Screensaver     = require("ui/screensaver")
local ScreenSaverWidget = require("ui/widget/screensaverwidget")
local FrameContainer  = require("ui/widget/container/framecontainer")
local CenterContainer = require("ui/widget/container/centercontainer")
local OverlapGroup    = require("ui/widget/overlapgroup")
local VerticalGroup   = require("ui/widget/verticalgroup")
local TextBoxWidget   = require("ui/widget/textboxwidget")
local userpatch       = require("userpatch")

local TYPE_VALUE = "simpleui_homescreen"
local SK_TYPE    = "screensaver_type"
local SK_PAGE    = "screensaver_simpleui_hs_page"
local PFX        = "simpleui_hs_"

local Screen = Device.screen
local _last_snap_widget = nil
local _active_snap = nil
local _spare_bb = nil
local _wake_refreshed = false

math.randomseed(os.time())

-- Translation is handled by SimpleUI's.
local function _lc(sui, s)
    if type(sui) ~= "table" then return s end
    if sui.I18n and type(sui.I18n.translate) == "function" then
        local ok, t = pcall(sui.I18n.translate, s)
        if ok and type(t) == "string" and t ~= "" then return t end
    end
    return s
end

-- Wallpaper radio with metadata for dual-state discovery.
local function genRadioItem(setting, value, text, checked_func)
    return {
        text = text,
        checked_func = checked_func,
        callback = function()
            G_reader_settings:saveSetting(setting, value)
        end,
        radio = true,
        screensaver_value = value,
    }
end

local function _injectIntoMenuTable(tbl, sui)
    if not (type(tbl) == "table"
            and type(tbl[1]) == "table"
            and type(tbl[1].sub_item_table) == "table") then
        return
    end
    local sub = tbl[1].sub_item_table

    table.insert(sub, math.min(5, #sub + 1), genRadioItem(
        SK_TYPE, TYPE_VALUE,
        _lc(sui, "Show SimpleUI home screen on sleep screen"),
        function()
            return G_reader_settings:readSetting(SK_TYPE) == TYPE_VALUE
        end))

    table.insert(sub, math.min(6, #sub + 1), {
        text_func = function()
            local page = G_reader_settings:readSetting(SK_PAGE) or 1
            if page == 0 then return _lc(sui, "Home screen page: Random") end
            return T(_lc(sui, "Home screen page: %1"), page)
        end,
        enabled_func = function()
            return G_reader_settings:readSetting(SK_TYPE) == TYPE_VALUE
        end,
        keep_menu_open = true,
        callback = function(touchmenu_instance)
            local SpinWidget = require("ui/widget/spinwidget")
            UIManager:show(SpinWidget:new{
                title_text      = _lc(sui, "Home screen page"),
                info_text       = _lc(sui, "Select which SimpleUI home screen page to display on the sleep screen.\n0 = a different random page each time."),
                value           = G_reader_settings:readSetting(SK_PAGE) or 1,
                value_min       = 0,
                value_max       = 10,
                value_step      = 1,
                value_hold_step = 1,
                default_value   = 1,
                ok_text         = _lc(sui, "Set page"),
                callback        = function(w)
                    G_reader_settings:saveSetting(SK_PAGE, w.value)
                    if touchmenu_instance then
                        touchmenu_instance:updateItems()
                    end
                end,
            })
        end,
    })
end

-- Re-resolve SimpleUI modules on each show; package.loaded wins over require.
local function _live(name)
    local m = package.loaded[name]
    if type(m) == "table" then return m end
    local ok, mod = pcall(require, name)
    if ok and type(mod) == "table" then return mod end
    return nil
end

local function _loadSimpleUI()
    local ok_se, SE = pcall(require, "screens/sui_homescreen")
    if not (ok_se and type(SE) == "table") then return nil end
    local ok_ui, UI = pcall(require, "infra/sui_core")
    if not (ok_ui and type(UI) == "table") then return nil end
    local ok_sl, SL = pcall(require, "engines/sui_section_label")
    if not (ok_sl and type(SL) == "table") then return nil end
    local ok_clk, CLK = pcall(require, "modules/module_clock")
    if not (ok_clk and type(CLK) == "table") then return nil end
    local ok_cfg, CFG = pcall(require, "infra/sui_config")
    if not (ok_cfg and type(CFG) == "table") then return nil end
    return {
        SE    = SE,
        UI    = UI,
        SL    = SL,
        CLK   = CLK,
        CFG   = CFG,
        REG   = _live("modules/moduleregistry"),
        STORE = _live("infra/sui_store"),
    }
end

local function _visiblePageCount(sui, SE)
    local Store = sui.STORE
    local layout = Store and Store:readSetting("simpleui_layout")
    local count = 0
    if layout and type(layout.pages) == "table" then
        for _, page in ipairs(layout.pages) do
            if not page.hidden then count = count + 1 end
        end
        return math.max(1, count)
    end

    local Registry = sui.REG
    local raw = Registry.loadOrder(PFX)
    local PAGE_BREAK_ID = SE.PAGE_BREAK_ID
    count = 1
    for _, id in ipairs(raw) do
        if id == PAGE_BREAK_ID then count = count + 1 end
    end
    local chosen_pages = Store:readSetting(PFX .. "homescreen_num_pages")
    if chosen_pages and chosen_pages > count then count = chosen_pages end
    return count
end

local function _choosePage(sui, SE)
    local total = _visiblePageCount(sui, SE)
    local target = G_reader_settings:readSetting(SK_PAGE) or 1
    if target == 0 then
        return math.random(1, math.max(1, total))
    end
    return math.max(1, math.min(target, total))
end

local function _freeBuffer(bb)
    if bb then pcall(function() bb:free() end) end
end

local function _takeBuffer(screen_w, screen_h)
    if _spare_bb then
        local spare = _spare_bb
        _spare_bb = nil
        if spare.w == screen_w and spare.h == screen_h then
            return spare.bb
        end
        _freeBuffer(spare.bb)
    end
    return Blitbuffer.new(screen_w, screen_h, Screen.bb:getType())
end

local function _recycleBuffer(bb, screen_w, screen_h)
    if _spare_bb and _spare_bb.bb ~= bb then
        _freeBuffer(_spare_bb.bb)
    end
    _spare_bb = { bb = bb, w = screen_w, h = screen_h }
end

-- Isolate cover requests created by the offscreen render from the live queue.
local function _freezeCoverExtraction(Config)
    local state = {
        flush = Config.flushCoverQueue,
        queue = Config._cover_extract_queue,
        pending = Config._cover_extract_pending,
        specs = Config._cover_extract_specs,
        extraction_pending = Config.cover_extraction_pending,
    }
    Config.flushCoverQueue = function() end
    Config._cover_extract_queue = {}
    Config._cover_extract_pending = {}
    Config._cover_extract_specs = {}
    Config.cover_extraction_pending = false

    local restored = false
    return function()
        if restored then return end
        restored = true
        Config.flushCoverQueue = state.flush
        Config._cover_extract_queue = state.queue
        Config._cover_extract_pending = state.pending
        Config._cover_extract_specs = state.specs
        Config.cover_extraction_pending = state.extraction_pending
    end
end

local function _renderCleanup(widget, overlap, sui)
    if widget and sui.CLK and sui.CLK.cancelRefresh then
        pcall(function() sui.CLK.cancelRefresh() end)
    end
    if widget and widget._cover_poll_timer then
        pcall(function() UIManager:unschedule(widget._cover_poll_timer) end)
        widget._cover_poll_timer = nil
    end
    if widget and widget._label_cache and sui.SL and sui.SL.release then
        pcall(function() sui.SL.release(widget._label_cache) end)
        widget._label_cache = nil
    end
    if widget and widget._db_conn then
        pcall(function() widget._db_conn:close() end)
        widget._db_conn = nil
    end
    if widget then pcall(function() widget:free() end) end
    if overlap then pcall(function() overlap:free() end) end
end

-- Paint into a caller-owned buffer; this function never frees that buffer.
local function _paintHomeIntoBB(screen_w, screen_h, page, buf, sui)
    local widget, overlap
    local restore_cover_extraction = _freezeCoverExtraction(sui.CFG)
    local ok_build, has_clock = pcall(function()
        local SE = sui.SE
        local ScreenWidget = userpatch.getUpValue(SE._open, "ScreenWidget")
        if type(ScreenWidget) ~= "table" or type(ScreenWidget.new) ~= "function" then
            error("ScreenWidget upvalue is unavailable", 0)
        end

        local getLive = SE.alive or SE.visible or SE.getInstance
        local live = getLive and getLive("hs") or nil
        widget = ScreenWidget:new{
            instance = { id = "hs", pfx = PFX, layout_key = "simpleui_layout" },
            _current_page        = page,
            _cached_books_state  = SE.getCachedBooksState("hs"),
            _cfg_cache           = live and live._cfg_cache or nil,
        }
        if type(widget) ~= "table" then
            error("ScreenWidget:new did not return a widget", 0)
        end
        overlap = widget:_initLayout()
        if type(overlap) ~= "table" then
            error("ScreenWidget:_initLayout did not return a layout", 0)
        end

        -- Suppress dirty notifications during the offscreen build.
        local orig_setDirty = UIManager.setDirty
        UIManager.setDirty = function() end
        local ok_update, update_err = pcall(function()
            widget:_updatePage(true)
        end)
        UIManager.setDirty = orig_setDirty
        if not ok_update then error(update_err, 0) end

        buf:paintRect(0, 0, screen_w, screen_h, Blitbuffer.COLOR_WHITE)
        local content = overlap[1] and overlap[1][1]
        if not content then error("SimpleUI home screen content is unavailable", 0) end
        local ok_paint, paint_err = pcall(function()
            content:paintTo(buf, 0, sui.UI.getContentTop())
        end)
        if not ok_paint then error(paint_err, 0) end
        return widget._clock_body_idx ~= nil
    end)
    local ok_cleanup = pcall(_renderCleanup, widget, overlap, sui)
    restore_cover_extraction()
    if not ok_cleanup then
        return false
    end
    if not ok_build then
        return false
    end
    return true, has_clock
end

-- Build the real home screen via SimpleUI's engine and rasterise to a snapshot.
local function _renderSnapshot(screen_w, screen_h, opts)
    local sui = _loadSimpleUI()
    if not (sui and sui.REG and sui.STORE) then
        return nil
    end

    local page = opts and opts.page or _choosePage(sui, sui.SE)
    local bb = _takeBuffer(screen_w, screen_h)
    local ok_render, has_clock = _paintHomeIntoBB(screen_w, screen_h, page, bb, sui)
    if not ok_render then
        _freeBuffer(bb)
        return nil
    end

    local snapshot = {
        bb = bb,
        w = screen_w,
        h = screen_h,
        page = page,
        has_clock = has_clock,
    }
    local ok_snap, snap_or_err = pcall(function()
        local snap = FrameContainer:new{
            bordersize = 0,
            padding    = 0,
            dimen      = Geom:new{ w = screen_w, h = screen_h },
            background = Blitbuffer.COLOR_WHITE,
            VerticalGroup:new{},
        }
        function snap:paintTo(dst_bb, x, y)
            if snapshot.bb then
                dst_bb:blitFrom(snapshot.bb, x, y, 0, 0, snapshot.w, snapshot.h)
            end
        end
        function snap:free()
            if not snapshot.bb then return end
            local owned_bb = snapshot.bb
            snapshot.bb = nil
            if _active_snap == snapshot then _active_snap = nil end
            _recycleBuffer(owned_bb, snapshot.w, snapshot.h)
        end
        return snap
    end)
    if not ok_snap then
        snapshot.bb = nil
        _freeBuffer(bb)
        return nil
    end

    _active_snap = snapshot
    return snap_or_err
end

-- Repaint through a temporary buffer so a failure leaves the old image intact.
local function _repaintActiveSnapshot(snapshot)
    if not (snapshot and snapshot.bb) then return false end
    local sui = _loadSimpleUI()
    if not (sui and sui.REG and sui.STORE) then
        return false
    end

    local tmp_bb = _takeBuffer(snapshot.w, snapshot.h)
    local ok_render, has_clock = _paintHomeIntoBB(
        snapshot.w, snapshot.h, snapshot.page, tmp_bb, sui)
    if not ok_render then
        _freeBuffer(tmp_bb)
        return false
    end
    if _active_snap ~= snapshot or not snapshot.bb then
        _recycleBuffer(tmp_bb, snapshot.w, snapshot.h)
        return false
    end

    local ok_blit = pcall(function()
        snapshot.bb:blitFrom(tmp_bb, 0, 0, 0, 0, snapshot.w, snapshot.h)
    end)
    _recycleBuffer(tmp_bb, snapshot.w, snapshot.h)
    if not ok_blit then
        return false
    end
    snapshot.has_clock = has_clock
    return true
end

-- Redraw the frozen clock once when waking in "Until a tap" mode.
local function _refreshFrozenClockOnce()
    if G_reader_settings:readSetting("screensaver_delay") ~= "tap" then return end
    if _wake_refreshed then return end
    if not (Device.screen_saver_mode and _active_snap and _active_snap.has_clock) then return end
    local ss = package.loaded["ui/screensaver"]
    if not (ss and ss.screensaver_widget) then return end
    _wake_refreshed = true
    local snapshot = _active_snap
    local ok, refreshed = pcall(_repaintActiveSnapshot, snapshot)
    if not (ok and refreshed) then
        _wake_refreshed = false
        return
    end
    UIManager:setDirty(ss.screensaver_widget, "ui")
    UIManager:forceRePaint()
end

local function _whiteWidget(screen_w, screen_h)
    return FrameContainer:new{
        bordersize = 0,
        padding    = 0,
        dimen      = Geom:new{ w = screen_w, h = screen_h },
        background = Blitbuffer.COLOR_WHITE,
        VerticalGroup:new{},
    }
end

-- Sleep screen message overlay (respects screensaver_show_message setting).
local function _withMessageOverlay(snap, screen_w, screen_h, overlay_message)
    local msg_text = G_reader_settings:isTrue("screensaver_show_message")
                  and G_reader_settings:readSetting("screensaver_message")
    local overlays = {}
    local mul_widgets = {}

    local function addMessage(text, at_top)
        if not (text and text ~= "") then return end
        local face  = Font:getFace("infofont")
        local max_w = screen_w - Screen:scaleBySize(16) * 4
        local tbw   = TextBoxWidget:new{
            text      = text,
            face      = face,
            width     = max_w,
            alignment = "center",
            fgcolor   = Blitbuffer.COLOR_BLACK,
        }
        local tbh = tbw:getSize().h
        local mul_widget = {
            _tbw = tbw,
            _w   = max_w,
            _h   = tbh,
            getSize  = function(s) return Geom:new{ w = s._w, h = s._h } end,
            paintTo  = function(s, dst_bb, x, y)
                if s._tbw and s._tbw._bb then
                    dst_bb:blitFrom(s._tbw._bb, x, y, 0, 0, s._w, s._h,
                                    dst_bb.setPixelMultiply)
                end
            end,
            free = function(s)
                if s._tbw then
                    pcall(function() s._tbw:free() end)
                    s._tbw = nil
                end
            end,
        }
        local msg_y = at_top and Screen:scaleBySize(24)
                      or screen_h - tbh - Screen:scaleBySize(24)
        overlays[#overlays + 1] = CenterContainer:new{
            dimen          = Geom:new{ w = screen_w, h = tbh },
            overlap_offset = { 0, msg_y },
            mul_widget,
        }
        mul_widgets[#mul_widgets + 1] = mul_widget
    end

    addMessage(msg_text, false)
    addMessage(overlay_message, true)
    if #overlays == 0 then return snap end

    local with_msg = OverlapGroup:new{
        dimen           = Geom:new{ w = screen_w, h = screen_h },
        allow_mirroring = false,
        snap,
    }
    for _, overlay in ipairs(overlays) do
        with_msg[#with_msg + 1] = overlay
    end
    function with_msg:free()
        if snap and snap.free then pcall(function() snap:free() end) end
        for _, mul_widget in ipairs(mul_widgets) do
            pcall(function() mul_widget.free(mul_widget) end)
        end
    end
    return with_msg
end

local function _releaseLastSnapshot()
    local snap = _last_snap_widget
    _last_snap_widget = nil
    if snap and snap.free then pcall(snap.free, snap) end
    _active_snap = nil
end

local function _patchScreensaverShow(orig_show, ss_table)
    ss_table.show = function(self)
        if self.screensaver_type ~= TYPE_VALUE then
            return orig_show(self)
        end
        if not self.ui then
            return
        end

        Device.screen_saver_mode = true

        local with_gesture_lock = Device:isTouchDevice()
            and G_reader_settings:readSetting("screensaver_delay") == "gesture"

        local screen_w = Screen:getWidth()
        local screen_h = Screen:getHeight()
        local rotation_mode = Screen:getRotationMode()
        local orig_dimen

        Device.orig_rotation_mode = rotation_mode
        if bit.band(rotation_mode, 1) == 1 then
            Screen:setRotationMode(Screen.DEVICE_ROTATED_UPRIGHT)
            if with_gesture_lock then
                orig_dimen = { w = screen_w, h = screen_h }
            end
            screen_w, screen_h = screen_h, screen_w
        else
            Device.orig_rotation_mode = nil
        end

        local function restoreAndFallback()
            if bit.band(rotation_mode, 1) == 1 then
                pcall(Screen.setRotationMode, Screen, rotation_mode)
                if orig_dimen and self.ui
                        and type(self.ui.updateTouchZonesOnScreenResize) == "function" then
                    pcall(self.ui.updateTouchZonesOnScreenResize, self.ui, orig_dimen)
                end
            end
            Device.orig_rotation_mode = nil
            Device.screen_saver_mode = false
            _releaseLastSnapshot()
            _wake_refreshed = false
            return orig_show(self)
        end

        if Device:hasEinkScreen() then
            Screen:clear()
            Screen:refreshFull(0, 0, screen_w, screen_h)
            if Device:isKobo() and Device:isSunxi() then
                require("ffi/util").usleep(150 * 1000)
            end
        end

        -- Release the previous snapshot and reset the wake guard.
        _releaseLastSnapshot()
        _wake_refreshed = false

        local ok_render, snap = pcall(_renderSnapshot, screen_w, screen_h)
        if not ok_render then
            snap = nil
        end

        if not snap then snap = _whiteWidget(screen_w, screen_h) end
        snap = _withMessageOverlay(snap, screen_w, screen_h, self.overlay_message)
        _last_snap_widget = snap

        UIManager:setIgnoreTouchInput(false)

        local ok_sw, sw_or_err = pcall(ScreenSaverWidget.new, ScreenSaverWidget, {
            widget            = snap,
            background        = Blitbuffer.COLOR_WHITE,
            covers_fullscreen = true,
        })
        if not ok_sw then
            return restoreAndFallback()
        end
        self.screensaver_widget          = sw_or_err
        self.screensaver_widget.modal    = true
        self.screensaver_widget.dithered = true
        local ok_us = pcall(UIManager.show, UIManager, self.screensaver_widget, "full")
        if not ok_us then
            return restoreAndFallback()
        end

        -- Install the instance onResume hook for the wake redraw.
        local orig_onResume = self.screensaver_widget.onResume
        self.screensaver_widget.onResume = function(w, ...)
            if orig_onResume then orig_onResume(w, ...) end
            _refreshFrozenClockOnce()
        end

        -- Reset the wake guard on suspend.
        local orig_onSuspend = self.screensaver_widget.onSuspend
        self.screensaver_widget.onSuspend = function(w, ...)
            if orig_onSuspend then orig_onSuspend(w, ...) end
            _wake_refreshed = false
        end

        if with_gesture_lock then
            local ScreenSaverLockWidget = require("ui/widget/screensaverlockwidget")
            self.screensaver_lock_widget = ScreenSaverLockWidget:new{
                ui         = self.ui,
                orig_dimen = orig_dimen,
            }
            UIManager:show(self.screensaver_lock_widget)
        end
    end
end

local _show_patched = false
local _our_show_fn = nil

local function _patchScreensaverShowOnce(Screensaver)
    if _show_patched then return true end
    if type(Screensaver) ~= "table" then return false end

    local orig_show = Screensaver.show
    local orig_show_type = type(orig_show)
    if orig_show_type ~= "function" then
        local mt = type(orig_show) == "table" and getmetatable(orig_show)
        if not (mt and mt.__call) then
            return false
        end
    end

    _show_patched = true
    _patchScreensaverShow(orig_show, Screensaver)
    _our_show_fn = Screensaver.show

    if not Screensaver._hs_saver_patched then
        Screensaver._hs_saver_patched = true
        local orig_setup = Screensaver.setup
        Screensaver.setup = function(self_ss, event, event_message)
            if _our_show_fn and Screensaver.show ~= _our_show_fn then
                _show_patched = false
                _patchScreensaverShowOnce(Screensaver)
            end
            return orig_setup(self_ss, event, event_message)
        end
    end
    return true
end

if type(Screensaver) == "table" and Screensaver.show ~= nil then
    _patchScreensaverShowOnce(Screensaver)
end

local _orig_dofile = _G.dofile
local _unpack = table.unpack or unpack
local function _packResults(...)
    return { n = select("#", ...), ... }
end

_G.dofile = function(path, ...)
    local results = _packResults(_orig_dofile(path, ...))
    if type(path) == "string" and path:find("screensaver_menu%.lua$") then
        local i18n = _live("infra/sui_i18n")
        _injectIntoMenuTable(results[1], { I18n = i18n })
        local ss = package.loaded["ui/screensaver"]
        if ss then
            if _our_show_fn and ss.show ~= _our_show_fn then
                _show_patched = false
                _patchScreensaverShowOnce(ss)
            elseif not _show_patched then
                _patchScreensaverShowOnce(ss)
            end
        end
    end
    return _unpack(results, 1, results.n)
end
