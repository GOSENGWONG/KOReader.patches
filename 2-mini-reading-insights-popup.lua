-- 2-mini-reading-insights-popup.lua — KOReader Patch
-- Copyright remains with the original author(s)
--
-- A gesture-triggered dashboard that visualizes reading stats via cards and boxes, 
-- powered by local statistics.sqlite3 data only (offline, read-only).
--
-- HOW TO USE:
-- 1. Copy this patch into KOReader's patches directory.
-- 2. Set up a gesture in "Settings" -> "Taps and Gestures", choose "General" -> "Reading Insights".

local Blitbuffer      = require("ffi/blitbuffer")
local CenterContainer = require("ui/widget/container/centercontainer")
local DataStorage     = require("datastorage")
local Device          = require("device")
local Dispatcher      = require("dispatcher")
local FileManager     = require("apps/filemanager/filemanager")
local Font            = require("ui/font")
local FrameContainer  = require("ui/widget/container/framecontainer")
local Geom            = require("ui/geometry")
local GestureRange    = require("ui/gesturerange")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan  = require("ui/widget/horizontalspan")
local InputContainer  = require("ui/widget/container/inputcontainer")
local LeftContainer   = require("ui/widget/container/leftcontainer")
local LineWidget      = require("ui/widget/linewidget")
local ReaderUI        = require("apps/reader/readerui")
local RightContainer  = require("ui/widget/container/rightcontainer")
local SQ3             = require("lua-ljsqlite3/init")
local TextWidget      = require("ui/widget/textwidget")
local UIManager       = require("ui/uimanager")
local VerticalGroup   = require("ui/widget/verticalgroup")
local VerticalSpan    = require("ui/widget/verticalspan")
local Screen          = Device.screen
local _               = require("gettext")

local db_path = DataStorage:getSettingsDir() .. "/statistics.sqlite3"
local ReadingDashboard

local function getFonts()
    return {
        title = Font:getFace("cfont", 24),
        nav   = Font:getFace("cfont", 20),
        text  = Font:getFace("cfont", 18),
        small = Font:getFace("cfont", 15),
        value = Font:getFace("cfont", 32),
    }
end

-- Formatting helpers
local function formatDuration(seconds)
    seconds = math.max(0, seconds or 0)
    local h = math.floor(seconds / 3600)
    local m = math.floor((seconds % 3600) / 60)
    if h > 0 then
        return string.format(_("%dh %dm"), h, m)
    else
        return string.format(_("%dm"), m)
    end
end

local function getBoxDisplayData(seconds)
    if not seconds or seconds <= 0 then
        return "0", _("minutes")
    end
    if seconds < 3600 then
        local mins = math.max(1, math.floor(seconds / 60))
        return string.format("%d", mins), _("minutes")
    end
    local hours = seconds / 3600
    if hours >= 1000 then
        return string.format("%d", math.floor(hours / 24)), _("days")
    end
    return string.format("%d", math.floor(hours)), _("hours")
end

-- Database access
local function withStatsDb(fallback, fn)
    local lfs = require("libs/libkoreader-lfs")
    if lfs.attributes(db_path, "mode") ~= "file" then return fallback end
    local open_ok, conn = pcall(SQ3.open, db_path, "ro")
    if not open_ok or not conn then return fallback end
    local ok, result = pcall(fn, conn)
    conn:close()
    if ok then return result end
    return fallback
end

local function fetchDashboardData(year, month)
    local data = { total_duration = 0, year_duration = 0, month_duration = 0, today_duration = 0, ranking = {} }
    withStatsDb(nil, function(conn)
        local stmt
        stmt = conn:prepare("SELECT SUM(duration) FROM page_stat")
        if stmt then for row in stmt:rows() do data.total_duration = tonumber(row[1]) or 0 end; stmt:close() end

        local now_t = os.date("*t", os.time())
        local ts_today = os.time({year=now_t.year, month=now_t.month, day=now_t.day, hour=0, min=0, sec=0})
        stmt = conn:prepare(string.format("SELECT SUM(duration) FROM page_stat WHERE start_time >= %d", ts_today))
        if stmt then for row in stmt:rows() do data.today_duration = tonumber(row[1]) or 0 end; stmt:close() end

        stmt = conn:prepare(string.format("SELECT SUM(duration) FROM page_stat WHERE strftime('%%Y', start_time, 'unixepoch', 'localtime') = '%04d'", year))
        if stmt then for row in stmt:rows() do data.year_duration = tonumber(row[1]) or 0 end; stmt:close() end

        local target_month = string.format("%04d-%02d", year, month)
        stmt = conn:prepare(string.format("SELECT SUM(duration) FROM page_stat WHERE strftime('%%Y-%%m', start_time, 'unixepoch', 'localtime') = '%s'", target_month))
        if stmt then for row in stmt:rows() do data.month_duration = tonumber(row[1]) or 0 end; stmt:close() end

        local sql_rank = "SELECT b.title, SUM(p.duration) AS total_dur FROM page_stat p JOIN book b ON p.id_book = b.id GROUP BY p.id_book ORDER BY total_dur DESC LIMIT 100"
        stmt = conn:prepare(sql_rank)
        if stmt then
            for row in stmt:rows() do table.insert(data.ranking, { title = row[1] or _("Unknown book"), duration = tonumber(row[2]) or 0 }) end
            stmt:close()
        end
    end)
    return data
end

-- Generic text button (with enlarged vertical tap area)
local function createTextButton(text, font, callback, bold)
    local tw = TextWidget:new{ text = text, face = font, bold = bold }
    local btn_w = tw:getSize().w + Screen:scaleBySize(20)
    local btn_h = tw:getSize().h + Screen:scaleBySize(16)
    local btn_fc = FrameContainer:new{
        background = Blitbuffer.COLOR_WHITE, bordersize = 0, padding = 0, margin = 0,
        CenterContainer:new{ dimen = Geom:new{ w = btn_w, h = btn_h }, tw }
    }
    local tappable = InputContainer:new{ dimen = Geom:new{ w = btn_w, h = btn_h }, btn_fc }
    tappable.ges_events = { Tap = { GestureRange:new{ ges = "tap", range = function() return tappable.dimen end } } }
    tappable.onTap = callback
    return tappable
end

-- Main widget
ReadingDashboard = InputContainer:extend{
    ranking_page   = 1,
    items_per_page = 8,
}

function ReadingDashboard:init()
    -- full-screen tap zone: onTapOutside dismisses the popup when tapped outside it
    if Device:isTouchDevice() then
        self.ges_events.TapOutside = {
            GestureRange:new{
                ges = "tap",
                range = function()
                    return Geom:new{ x = 0, y = 0, w = Screen:getWidth(), h = Screen:getHeight() }
                end,
            }
        }
    end
    self.selected_year  = tonumber(os.date("%Y"))
    self.selected_month = tonumber(os.date("%m"))
    self:buildUI()
end

function ReadingDashboard:buildUI()
    local screen_w = Screen:getWidth()
    local layout_w = math.floor(screen_w * 0.88)
    if layout_w > 820 then layout_w = 820 end

    -- Base unit: every spacing value is a multiple of U, so vertical rhythm stays consistent
    local U       = Screen:scaleBySize(8)
    local padding = U * 2                       -- 16px outer frame padding
    local content_w = layout_w - padding * 2

    local fonts = getFonts()

    -- cached across page turns; invalidated by changeDate so only a period switch re-queries
    local data = self.dashboard_data or fetchDashboardData(self.selected_year, self.selected_month)
    self.dashboard_data = data

    -- 1. Header bar
    local title_tw  = TextWidget:new{ text = _("Reading Insights"), face = fonts.title, bold = true }
    local close_btn = createTextButton("×", fonts.title, function() UIManager:close(self); return true end, true)
    local header_row = HorizontalGroup:new{
        align = "center",
        LeftContainer:new{
            dimen = Geom:new{ w = content_w - close_btn:getSize().w, h = title_tw:getSize().h },
            title_tw
        },
        close_btn,
    }

    -- Divider
    local line_sep = LineWidget:new{
        dimen = Geom:new{ w = content_w, h = Screen:scaleBySize(1) },
        background = Blitbuffer.COLOR_GRAY_D
    }

    -- Year / month navigator
    local nav_row = CenterContainer:new{
        dimen = Geom:new{ w = content_w, h = U * 6 },
        HorizontalGroup:new{
            align = "center",
            createTextButton("〈", fonts.nav, function() self:changeDate(-1, 0); return true end),
            CenterContainer:new{
                dimen = Geom:new{ w = Screen:scaleBySize(64), h = U * 3 },
                TextWidget:new{ text = tostring(self.selected_year), face = fonts.nav }
            },
            createTextButton("〉", fonts.nav, function() self:changeDate(1, 0); return true end),

            -- dot removed; replaced with a 16px-wide whitespace spacer
            HorizontalSpan:new{ width = Screen:scaleBySize(16) },

            createTextButton("〈", fonts.nav, function() self:changeDate(0, -1); return true end),
            CenterContainer:new{
                dimen = Geom:new{ w = Screen:scaleBySize(56), h = U * 3 },
                TextWidget:new{ text = tostring(self.selected_month), face = fonts.nav }
            },
            createTextButton("〉", fonts.nav, function() self:changeDate(0, 1); return true end),
        }
    }

    -- Total reading time line: centered, single text size
    local total_row = CenterContainer:new{
        dimen = Geom:new{ w = content_w, h = U * 4 },
        TextWidget:new{ text = _("Total Reading Time: ") .. formatDuration(data.total_duration), face = fonts.text }
    }

    -- Three data boxes whose combined width equals content_w
    -- last_box_w absorbs the floor() remainder so left/right edges line up cleanly.
    local box_gap     = U * 2
    local box_w       = math.floor((content_w - box_gap * 2) / 3)
    local last_box_w  = content_w - box_gap * 2 - box_w * 2   -- absorbs remainder; 1-2px wider than box_w is fine
    local box_h       = U * 13

    local function createDataBox(label, seconds, w)
        w = w or box_w
        local val_text, unit_text = getBoxDisplayData(seconds)
        return FrameContainer:new{
            width = w, height = box_h,
            bordersize = Screen:scaleBySize(1),
            color = Blitbuffer.COLOR_GRAY_B,
            radius = Screen:scaleBySize(10), padding = 0, margin = 0,
            CenterContainer:new{
                dimen = Geom:new{ w = w, h = box_h },
                VerticalGroup:new{
                    align = "center",
                    TextWidget:new{ text = label, face = fonts.small, fgcolor = Blitbuffer.COLOR_GRAY_7 },
                    VerticalSpan:new{ height = U },
                    TextWidget:new{ text = val_text, face = fonts.value, bold = true },
                    VerticalSpan:new{ height = U },
                    TextWidget:new{ text = unit_text, face = fonts.small, fgcolor = Blitbuffer.COLOR_GRAY_7 },
                }
            }
        }
    end

    local boxes_row = HorizontalGroup:new{
        createDataBox(_("This year"), data.year_duration),
        HorizontalSpan:new{ width = box_gap },
        createDataBox(_("This month"), data.month_duration),
        HorizontalSpan:new{ width = box_gap },
        createDataBox(_("Today"), data.today_duration, last_box_w),
    }

    -- Ranking
    local rank_padding = U                      -- inner padding: 8px
    local rank_title_row = CenterContainer:new{
        dimen = Geom:new{ w = content_w, h = U * 4 },
        TextWidget:new{ text = _("Reading Ranking"), face = fonts.text }
    }
    local inner_w  = content_w - rank_padding * 2
    local rank_w   = Screen:scaleBySize(28)     -- rank column
    local row_w    = inner_w - rank_w           -- width for the title and duration columns
    local row_h    = U * 4                      -- row height: 32px

    self.total_books   = math.min(#data.ranking, 100)
    local total_pages  = math.max(1, math.ceil(self.total_books / self.items_per_page))
    if self.ranking_page > total_pages then self.ranking_page = total_pages end
    local start_idx = (self.ranking_page - 1) * self.items_per_page + 1

    -- build fresh separators each call to avoid Lua object-tree reuse issues
    local function makeSep()
        return LineWidget:new{
            dimen = Geom:new{ w = inner_w, h = Screen:scaleBySize(1) },
            background = Blitbuffer.COLOR_GRAY_D
        }
    end

    -- title column stops 3 units left of the duration text (width varies: "45 min" vs
    -- "1000 h 0 min"); duration column absorbs the rest; floor guards max_width
    local function splitRowColumns(dur_text_w)
        local title_col = math.max(row_w - dur_text_w - U * 3, U * 6)
        return title_col, row_w - title_col
    end

    local rank_list = VerticalGroup:new{ align = "left" }

    for slot = 0, self.items_per_page - 1 do
        local i = start_idx + slot
        -- insert a thin separator between rows (not before the first row)
        if slot > 0 then
            table.insert(rank_list, makeSep())
        end
        if i <= self.total_books then
            local book = data.ranking[i]
            local dur_tw = TextWidget:new{
                text = formatDuration(book.duration),
                face = fonts.small,
                fgcolor = Blitbuffer.COLOR_GRAY_7
            }
            local title_col, dur_col = splitRowColumns(dur_tw:getWidth())
            table.insert(rank_list, HorizontalGroup:new{
                align = "center",
                LeftContainer:new{
                    dimen = Geom:new{ w = rank_w, h = row_h },
                    TextWidget:new{
                        text = tostring(i) .. ".",
                        face = fonts.small,
                        fgcolor = Blitbuffer.COLOR_GRAY_7
                    }
                },
                LeftContainer:new{
                    dimen = Geom:new{ w = title_col, h = row_h },
                    TextWidget:new{ text = book.title, face = fonts.small, max_width = title_col }
                },
                RightContainer:new{
                    dimen = Geom:new{ w = dur_col, h = row_h },
                    dur_tw
                },
            })
        else
            -- empty slot: keep the row's container structure so every page has the same total height
            -- a bare VerticalSpan inside VerticalGroup can occasionally be unreliable; fixed dimen is safer
            local title_col, dur_col = splitRowColumns(0)   -- no duration text in an empty slot
            table.insert(rank_list, HorizontalGroup:new{
                align = "center",
                LeftContainer:new{ dimen = Geom:new{w = rank_w,    h = row_h}, HorizontalSpan:new{width = 1} },
                LeftContainer:new{ dimen = Geom:new{w = title_col, h = row_h}, HorizontalSpan:new{width = 1} },
                RightContainer:new{ dimen = Geom:new{w = dur_col,   h = row_h}, HorizontalSpan:new{width = 1} },
            })
        end
    end

    local rank_frame = FrameContainer:new{
        width     = content_w,
        bordersize = Screen:scaleBySize(1),
        color     = Blitbuffer.COLOR_GRAY_B,
        padding   = rank_padding, margin = 0,
        radius    = Screen:scaleBySize(10),
        rank_list
    }

    -- Pagination row
    local page_str = string.format("%d / %d", self.ranking_page, total_pages)
    local page_row = CenterContainer:new{
        dimen = Geom:new{ w = content_w, h = U * 5 },
        HorizontalGroup:new{
            align = "center",
            createTextButton("〈", fonts.small, function() self:changePage(-1); return true end),
            CenterContainer:new{
                dimen = Geom:new{ w = Screen:scaleBySize(72), h = U * 3 },
                TextWidget:new{ text = page_str, face = fonts.small }
            },
            createTextButton("〉", fonts.small, function() self:changePage(1); return true end),
        }
    }

    -- Final assembly
    -- Spacings are unified multiples of U to keep vertical rhythm predictable
    local dashboard_content = VerticalGroup:new{
        header_row,
        VerticalSpan:new{ height = U },         -- 8px
        line_sep,
        VerticalSpan:new{ height = U },         -- 8px
        nav_row,
        VerticalSpan:new{ height = U * 4 },     -- 32px (top gap)
        total_row,
        VerticalSpan:new{ height = U * 6 },     -- 48px (extra gap before the data boxes)
        boxes_row,
        VerticalSpan:new{ height = U * 2 },     -- 16px
        rank_title_row,
        rank_frame,
        page_row,
    }

    self.popup_frame = FrameContainer:new{
        background = Blitbuffer.COLOR_WHITE,
        bordersize = Screen:scaleBySize(1),
        radius     = Screen:scaleBySize(14),    -- slightly larger corner than the inner boxes for visual hierarchy
        padding    = padding,
        dashboard_content,
    }

    self[1] = CenterContainer:new{ dimen = Screen:getSize(), self.popup_frame }
    self.dimen = Screen:getSize()
end

-- State refresh
function ReadingDashboard:refresh()
    self:buildUI()
    UIManager:setDirty(self, function() return "ui", self.popup_frame.dimen end)
end

function ReadingDashboard:changeDate(y_delta, m_delta)
    self.selected_month = self.selected_month + m_delta
    self.selected_year  = self.selected_year  + y_delta
    if self.selected_month > 12 then
        self.selected_month = 1
        self.selected_year  = self.selected_year + 1
    elseif self.selected_month < 1 then
        self.selected_month = 12
        self.selected_year  = self.selected_year - 1
    end
    self.dashboard_data = nil
    self:refresh()
end

function ReadingDashboard:changePage(delta)
    local total_books = self.total_books or 0
    local total_pages = math.max(1, math.ceil(total_books / self.items_per_page))
    local new_page = self.ranking_page + delta
    if new_page >= 1 and new_page <= total_pages then
        self.ranking_page = new_page
        self:refresh()
    end
end

function ReadingDashboard:onShow()
    UIManager:setDirty(self, function() return "ui", self.popup_frame.dimen end)
    return true
end

function ReadingDashboard:onTapOutside(arg, ges)
    if ges.pos:notIntersectWith(self.popup_frame.dimen) then UIManager:close(self) end
    return true
end

function ReadingDashboard:onCloseWidget()
    if self.popup_frame.dimen then
        UIManager:setDirty(nil, function() return "ui", self.popup_frame.dimen end)
    end
end

-- Mount points for both reader and file manager
Dispatcher:registerAction("reading_insights_popup", {
    category = "none",
    event    = "ShowReadingInsightsPopup",
    title    = _("Reading Insights"),
    general  = true,
})

function ReaderUI:onShowReadingInsightsPopup()
    UIManager:show(ReadingDashboard:new{ ui = self })
    return true
end

function FileManager:onShowReadingInsightsPopup()
    UIManager:show(ReadingDashboard:new{ ui = self })
    return true
end

return ReadingDashboard
