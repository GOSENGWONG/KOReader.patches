-- 1-gettext-translate.lua — KOReader Patch
-- Based on: https://github.com/Craftwork2720/koreader-patches/blob/main/1-gettext-translate.lua
-- Copyright remains with the original author(s)
--
-- Lets you add translations for any string in a community patch or plugin，
-- Without modifying any official KOReader files.
-- Translates only strings wrapped in _("...") calls across patches and plugins.
-- Injected after official .po files load, so it only fills in missing strings without overwriting existing official translations.
--
-- HOW TO USE:
-- 1. Add the new locale code to LANG_CODES (e.g., local LANG_CODES = { "zh_CN", "zh_TW", "ja" })
-- 2. Find the string in the source file — it will look like _("Some text") and _([[Some text]])
-- 3. Add the target strings to the translations table using the required format.
--    Keys must match exactly (case, spacing, and punctuation all count).
-- 4. Add translation strings for each entry. The order of msgstr fields must match LANG_CODES. 
--    If a translation is missing at a given index, fall back to using the source msgid.
-- 5. Copy this patch into KOReader's patches directory and set the language in KOReader (Settings -> Language).
--    The patch auto-detects the language and plugs in the right translation.
--
-- FOR EXAMPLE:
-- local LANG_CODES = { "zh_CN", "zh_TW", "ja", ... }
-- local translations = {
--     ["msgid"] = { 
--        "msgstr for zh_CN", 
--        "msgstr for zh_TW", 
--        "msgstr for ja", 
--        "msgstr for ...", },
-- }

local GetText = require("gettext")
if GetText._patch_injected then return end
GetText._patch_injected = true

-- Configure your own translations here
local LANG_CODES   = { "zh_CN", "zh_TW" }
local translations = {

    -- === KOReader Patch / 2-anv-interface-tweak ===
    ["Annotations and Bookmarks"] = {
        "标注和书签",
        "註解和書籤", },

    -- === KOReader Patch / 2-dual-state-mode-screensaver ===
    ["Show dual-state screensaver on sleep screen"] = {
        "在休眠屏幕上依据阅读状态显示屏保",
        "在休眠畫面上依閱讀狀態顯示螢幕保護程式", },
    ["Dual-State Settings"] = {
        "双态屏保设置",
        "雙態螢幕保護設定", },
    ["Library Mode"] = {
        "书库模式",
        "書庫模式", },
    ["Reading Mode"] = {
        "阅读模式",
        "閱讀模式", },

    -- === KOReader Patch / 2-mini-reading-insights-popup ===
    ["%dh %dm"] = {
        "%d小时 %d分",
        "%d小時 %d分", },
    ["%dm"] = {
        "%d分",
        "%d分", },
    ["hours"] = {
        "小时",
        "小時", },
    ["minutes"] = {
        "分钟",
        "分鐘", },
    ["days"] = {
        "天",
        "天", },
    ["Unknown book"] = {
        "未知书籍",
        "未知書籍", },
    ["Reading Insights"] = {
        "阅历",
        "閱歷", },
    ["Total Reading Time: "] = {
        "阅读总时长：",
        "閱讀總時長：", },
    ["This year"] = {
        "本年",
        "本年", },
    ["This month"] = {
        "本月",
        "本月", },
    ["Today"] = {
        "本日",
        "本日", },
    ["Reading Ranking"] = {
        "阅读排行",
        "閱讀排行", },

    -- === KOReader Patch / 2-random-book-cover-screensaver ===
    ["Show random book cover on sleep screen"] = {
        "在休眠屏幕上显示随机书籍封面",
        "在休眠畫面隨機顯示書籍封面", },
    ["Border fill, rotation, and fit"] = {
        "边框填充、旋转与缩放适应",
        "邊框填滿、旋轉與縮放適應", },

    -- === KOReader Patch / 2-sui-homescreen-screensaver ===
    ["Show SimpleUI home screen on sleep screen"] = {
        "在休眠屏幕上显示主页页面",
        "在休眠畫面上顯示主頁頁面", },
    ["Home screen page: Random"] = {
        "主页页面：随机",
        "主頁頁面：隨機", },
    ["Home screen page: %1"] = {
        "主页页面：%1",
        "主頁頁面：%1", },
    ["Home screen page"] = {
        "主页页面",
        "主頁頁面", },
    ["Select which SimpleUI home screen page to display on the sleep screen.\n0 = a different random page each time."] = {
        "选择要在休眠屏幕上显示的 SimpleUI 主页页面。\n0 = 每次休眠随机选择不同页面。",
        "選擇要在休眠畫面上顯示的 SimpleUI 主頁頁面。\n0 = 每次休眠隨機選擇不同頁面。", },
    ["Set page"] = {
        "设置页面",
        "設定頁面", },

    -- === KOReader Patch / 2-sui-mcoverdeck-desc ===
    ["No book description available"] = {
        "暂无书籍描述",
        "暫無書籍描述", },
    ["Number of Lines"] = {
        "显示行数",
        "顯示行數", },
    ["Number of lines to display for the book description, ranging from 1 to 5, with a default value of 3."] = {
        "书籍简介的显示行数，范围为 1–5，默认值为 3。",
        "書籍簡介的顯示行數，範圍為 1–5，預設值為 3。", },
    ["Text Alignment"] = {
        "文本对齐",
        "文字對齊", },
    ["Text alignment of the book description."] = {
        "书籍简介的文本对齐方式。",
        "書籍簡介的文字對齊方式。", },
    ["Description Line"] = {
        "描述行",
        "描述行", },

    -- === KOReader Plugin / candidatebar.koplugin ===
    ["Candidate Bar"] = {
        "候选词栏",
        "候選詞列", },
    ["Display the typed pinyin in the input box and show a candidate row above the keyboard."] = {
        "在输入框中显示已输入的拼音，并在键盘上方展示候选词行。",
        "在輸入框中顯示已輸入的拼音，並在鍵盤上方顯示候選詞列。", },
    ["Dynamic Sorting"] = {
        "动态排序",
        "動態排序", },

    -- === KOReader Plugin / solariconpack.koplugin ===
    ["SimpleUI: the Solar pack has been applied (%1 icons)."] = {
        "SimpleUI：已应用 Solar 图标包（%1 个图标）。",
        "SimpleUI：已套用 Solar 圖示包（%1 個圖示）。", },
    ["SimpleUI: to finish, apply \"Solar %1\" in SimpleUI → Style → Icons → Icon Packs."] = {
        "SimpleUI：请在 SimpleUI -> 样式 -> 图标 -> 图标包中应用“Solar %1”，以完成设置。",
        "SimpleUI：請在 SimpleUI -> 樣式 -> 圖示 -> 圖示包中套用「Solar %1」，以完成設定。", },
    ["ZenOS: custom icons turned on and the \"Solar %1\" icon pack selected."] = {
        "ZenOS：已开启自定义图标，并选中“Solar %1”图标包。",
        "ZenOS：已開啟自訂圖示，並選取「Solar %1」圖示包。", },
    ["ZenOS: to use the Solar icons, turn on Zen Settings → Interface → Custom icons, then choose \"Solar %1\" under Custom icon pack."] = {
        "ZenOS：要使用 Solar 图标，请开启 Zen 设置 -> 界面 -> 自定义图标，然后在“自定义图标包”中选择“Solar %1”。",
        "ZenOS：要使用 Solar 圖示，請開啟 Zen 設定 -> 介面 -> 自訂圖示，然後在「自訂圖示包」中選擇「Solar %1」。", },
    ["Project Title: its title bar icons and book and folder images have been replaced."] = {
        "ProjectTitle：其标题栏图标以及书籍和文件夹图片已替换。",
        "ProjectTitle：其標題列圖示以及書籍和資料夾圖片已取代。", },
    ["Solar %1 installed."] = {
        "Solar %1 已安装。",
        "Solar %1 已安裝。", },
    ["KOReader needs to restart to show the new icons."] = {
        "KOReader 需要重启才能显示新图标。",
        "KOReader 需要重新啟動才能顯示新圖示。", },
    ["Solar turned off, and your previous icons restored.\n\nKOReader needs to restart to finish."] = {
        "已关闭 Solar，并恢复原有图标。\n\nKOReader 需要重启以完成操作。",
        "已關閉 Solar，並還原原有圖示。\n\nKOReader 需要重新啟動以完成操作。", },
    ["Downloading update…"] = {
        "正在下载更新…",
        "正在下載更新…", },
    ["Couldn't update Solar Icon Pack. Please try again later."] = {
        "无法更新 Solar 图标包，请稍后重试。",
        "無法更新 Solar 圖示包，請稍後再試。", },
    ["Solar Icon Pack updated to v%1.\n\nKOReader needs to restart to finish. Afterwards, choose your Solar style again to install the latest icons."] = {
        "Solar 图标包已更新至 v%1。\n\nKOReader 需要重启以完成操作。之后请再次选择 Solar 样式，以安装最新图标。",
        "Solar 圖示包已更新至 v%1。\n\nKOReader 需要重新啟動以完成操作。之後請再次選擇 Solar 樣式，以安裝最新圖示。", },
    ["Checking for updates…"] = {
        "正在检查更新…",
        "正在檢查更新…", },
    ["Couldn't check for updates. Please try again later."] = {
        "无法检查更新，请稍后重试。",
        "無法檢查更新，請稍後再試。", },
    ["Solar Icon Pack is up to date (v%1)."] = {
        "Solar 图标包已是最新版本（v%1）。",
        "Solar 圖示包已是最新版本（v%1）。", },
    ["Solar Icon Pack v%1 is available, but has no download yet. Please try again later."] = {
        "Solar 图标包 v%1 已发布，但暂无下载，请稍后重试。",
        "Solar 圖示包 v%1 已發布，但尚無下載，請稍後再試。", },
    ["Solar Icon Pack v%1 is available.\n\nYou have v%2."] = {
        "Solar 图标包 v%1 已发布。\n\n当前版本为 v%2。",
        "Solar 圖示包 v%1 已發布。\n\n目前版本為 v%2。", },
    ["Update"] = {
        "更新",
        "更新", },
    ["Later"] = {
        "稍后",
        "稍後", },
    ["Solar Icon Pack"] = {
        "扩展图标包（Solar）",
        "擴展圖標包（Solar）", },
    ["Solar %1"] = {
        "Solar %1",
        "Solar %1", },
    ["Reinstall Solar %1?\n\nDo this after turning on SimpleUI, ZenOS or Project Title, or after updating Solar, to get the right icons."] = {
        "重新安装 Solar %1？\n\n在开启 SimpleUI、ZenOS 或 ProjectTitle 之后，或更新 Solar 之后执行此操作，以获取正确的图标。",
        "重新安裝 Solar %1？\n\n在開啟 SimpleUI、ZenOS 或 ProjectTitle 之後，或更新 Solar 之後執行此操作，以取得正確的圖示。", },
    ["Reinstall"] = {
        "重新安装",
        "重新安裝", },
    ["Switch to Solar %1?"] = {
        "切换到 Solar %1？",
        "切換到 Solar %1？", },
    ["Install Solar %1?\n\nAny icons it replaces are backed up, and choosing Off later restores them."] = {
        "安装 Solar %1？\n\n被替换的图标均已备份，日后选择“关闭”即可恢复。",
        "安裝 Solar %1？\n\n被取代的圖示均已備份，日後選擇「關閉」即可還原。", },
    ["Switch"] = {
        "切换",
        "切換", },
    ["Install"] = {
        "安装",
        "安裝", },
    ["Off"] = {
        "关闭",
        "關閉", },
    ["Turn off Solar and restore your previous icons?"] = {
        "关闭 Solar 并恢复原有图标？",
        "關閉 Solar 並還原原有圖示？", },
    ["Turn off"] = {
        "关闭",
        "關閉", },
    ["Check for updates"] = {
        "检查更新",
        "檢查更新", },
    ["About"] = {
        "关于",
        "關於", },
    ["Solar Icon Pack v%1\n\nModern, rounded icons for KOReader, SimpleUI, ZenOS and Project Title\n\nBased on the Solar Icon Set by 480 Design (CC BY 4.0).\n\nTo remove Solar, choose Off before removing this plugin, so your previous icons are restored.\n\ngithub.com/pxlflux/solariconpack.koplugin"] = {
        "Solar 图标包 v%1\n\n为 KOReader、SimpleUI、ZenOS 和 ProjectTitle 打造的现代图标，基于 480 Design 的 Solar Icon Set（CC BY 4.0）。卸载本插件前请先选择“关闭”，以恢复原有图标。\n\ngithub.com/pxlflux/solariconpack.koplugin",
        "Solar 圖示包 v%1\n\n為 KOReader、SimpleUI、ZenOS 和 ProjectTitle 打造的現代圖示，基於 480 Design 的 Solar Icon Set（CC BY 4.0）。移除此外掛前請先選擇「關閉」，以還原原有圖示。\n\ngithub.com/pxlflux/solariconpack.koplugin", },
    ["Modern, rounded icons for KOReader, SimpleUI, ZenOS and Project Title, in Colour or Mono."] = {
        "为 KOReader、SimpleUI、ZenOS 和 ProjectTitle 打造的现代图标，提供彩色与单色版本。",
        "為 KOReader、SimpleUI、ZenOS 和 ProjectTitle 打造的現代圖示，提供彩色與單色版本。", },

    -- === KOReader Plugin / livelight.koplugin ===
    ["Brightness"] = {
        "亮度",
        "亮度", },
    ["Warmth"] = {
        "色温",
        "色溫", },
    ["Off leaves this edge to whatever is set in the gesture manager."] = {
        "关闭后，此边缘将交由手势管理器中的设置决定。",
        "關閉後，此邊緣將交由手勢管理器中的設定決定。", },
    ["LiveLight"] = {
        "无极前光调节",
        "無極前光調節", },
    ["Enable LiveLight"] = {
        "启用无极前光调节",
        "啟用無極前光調節", },
    ["Slide a finger up or down the left edge for brightness, or the right edge for warmth (each edge can be changed below). The light follows your finger as it moves. When this is off, the edges go back to whatever is set in the gesture manager."] = {
        "沿左边缘上下滑动可调节亮度，沿右边缘上下滑动可调节色温（各边缘可在下方更改）。光线会随手指移动而变化。关闭此功能后，边缘将恢复为手势管理器中的设置。",
        "沿左邊緣上下滑動可調整亮度，沿右邊緣上下滑動可調整色溫（各邊緣可在下方變更）。光線會隨手指移動而變化。關閉此功能後，邊緣將還原為手勢管理器中的設定。", },
    ["Show level while sliding"] = {
        "滑动时显示数值",
        "滑動時顯示數值", },
    ["A small box near the top of the screen with the current brightness or warmth. It disappears a moment after you lift your finger."] = {
        "屏幕顶部附近的一个小框，显示当前亮度或色温。抬起手指后片刻即消失。",
        "螢幕頂部附近的一個小框，顯示目前亮度或色溫。放開手指後片刻即消失。", },
    ["Left edge"] = {
        "左边缘",
        "左邊緣", },
    ["Right edge"] = {
        "右边缘",
        "右邊緣", },
    ["Slide a finger up or down the left edge of the screen to change brightness, or the right edge to change warmth, in a book, the file browser or a Bookshelf home screen. The light follows your finger as it moves, and a small box shows the level."] = {
        "在阅读或文件浏览器中，沿屏幕左边缘上下滑动可改变亮度，沿右边缘上下滑动可改变色温。光线会随手指移动而变化，并有一个小框显示数值。",
        "在閱讀或檔案瀏覽器中，沿螢幕左邊緣上下滑動可改變亮度，沿右邊緣上下滑動可改變色溫。光線會隨手指移動而變化，並有一個小框顯示數值。", },
}

local function resolve_lang_index(lang)
    if type(lang) ~= "string" or lang == "" then return nil end
    for i, code in ipairs(LANG_CODES) do
        if lang == code then return i end
    end
    for i, code in ipairs(LANG_CODES) do
        if lang:sub(1, #code) == code then
            return i
        end
    end
    for i, code in ipairs(LANG_CODES) do
        if code:sub(1, #lang) == lang then
            return i
        end
    end
    return nil
end

local function inject(lang)
    local idx = resolve_lang_index(lang)
    if not idx then return end
    for msgid, msgstr_list in pairs(translations) do
        if not GetText.translation[msgid] then
            local msgstr = msgstr_list[idx]
            if type(msgstr) ~= "string" or msgstr == "" then
                msgstr = msgid
            end
            GetText.translation[msgid] = { [0] = msgstr }
        end
    end
end

local orig = GetText.changeLang
GetText.changeLang = function(lang, ...)
    local result = orig(lang, ...)
    inject(lang)
    return result
end
