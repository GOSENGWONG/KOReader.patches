# KOReader Patches Collection

这是我收藏的一些 KOReader 用户补丁合集。

## 1-gettext-translate.lua

### 功能

- 为用户补丁和插件中使用 KOReader 内建翻译表的可翻译文本补充译文。
- 注入时机在官方 `.po` 文件载入之后，仅补齐官方缺失的词条，不覆盖已有官方译文。
- 当前已内置本补丁合集的简体与繁体译文。

### 使用

1. 在 `LANG_CODES` 中加入语言代码，例如 `{ "zh_CN", "zh_TW", "ja" }`。
2. 在 `translations` 表中按 `["msgid"] = { "msgstr1", "msgstr2", ... }` 格式添加译文，
3. `msgid` 必须与源码字符串完全一致，否则无法匹配译文。
4. `msgstr` 顺序必须和 `LANG_CODES` 的一致，某语言缺译文可留空，届时回退原文。
5. 复制补丁到 `patches/` 目录并重启 KOReader。

```lua
-- 结构示例
local LANG_CODES = { "zh_CN", "zh_TW", "ja", ... }
local translations = {
     ["msgid"] = { 
        "msgstr for zh_CN", 
        "msgstr for zh_TW", 
        "msgstr for ja", 
        "msgstr for ...", },
      }
```

## 2-anv-interface-tweak.lua

### 功能

- 扩展 Annotations Viewer 插件的标注/书签入口：
  - 文件管理器：将插件的 `标注` 菜单改名为 `标注和书签`，并移除 `标签: 书签` 菜单项，保留带筛选器的全库视图。
  - 阅读界面：和文件管理器一致只保留 `标注和书签` 一个菜单项，并且在设置选项 `KOReader 的书签在此显示` 启用时，将 KOReader 顶部菜单 `导航` 里的 `书签` 菜单替换为 `标注和书签`，并指向本插件的当前书籍视图。
- 无论书签数量多少，阅读界面与文件管理器视图的四个标签页（全部/高亮/笔记/书签）始终可见；上述改名后的入口均从 `全部` 标签打开。

### 使用

1. 安装并启用 Annotations Viewer 插件。
2. 复制补丁到 `patches/` 目录并重启 KOReader。

## 2-dual-state-mode-screensaver.lua

### 功能

- 新增屏保：根据当前界面状态（书库/阅读）自动切换休眠屏保壁纸。
- 两种状态可分别选用 KOReader 原生任意壁纸模式，实际可选模式以当前 KOReader 壁纸菜单为准（源码从菜单动态提取）。

### 使用

1. 复制补丁到 `patches/` 目录并重启 KOReader。
2. 进入 `设置 -> 屏幕 -> 屏保 -> 壁纸`。
3. 选中 `在休眠屏幕上依据阅读状态显示屏保`。
4. 打开 `双态屏保设置`，分别为 `数据模式` 与 `阅读模式` 选择壁纸模式。

## 2-mini-reading-insights-popup.lua

### 功能

- 提供一个阅读统计小弹窗，数据仅来自本地 `statistics.sqlite3`，离线只读，不写入数据库。
- 阅读界面与文件管理器均可呼出。

### 使用

1. 复制补丁到 `patches/` 目录并重启 KOReader。
2. 需 KOReader 统计功能已开启并生成 `statistics.sqlite3`（位于设置目录）；没有数据库时弹窗显示 0。
3. 在 `设置 -> 手势 -> 手势管理` 里，为 `阅历` 绑定一个手势。
4. 在书库或阅读界面用该手势呼出弹窗。

### 截图

<div style="display: flex; flex-direction: row; flex-wrap: wrap; gap: 10px; max-width: 1000px; justify-content: left;">
<img src="pic/mini-reading-insights-popup-1.png" width="240" height="324" alt="" style="object-fit: contain;" />
</div>

## 2-random-book-cover-screensaver.lua

### 功能

- 新增屏保：显示随机书籍封面
  - 阅读界面：显示当前书的封面。
  - 文件管理器：从当前目录随机取一本书，显示其封面。

### 使用

1. 复制补丁到 `patches/` 目录并重启 KOReader。
2. 进入 `设置 -> 屏幕 -> 屏保 -> 壁纸`，选中 `在休眠屏幕上显示随机书籍封面`。

## 2-sui-homescreen-screensaver.lua

### 功能

- 新增屏保模式： 显示 SimpleUI 主页。
- 休眠时离屏渲染一张 SimpleUI 主页快照作为屏保，可指定页面或随机页面。
- 本补丁依赖 SimpleUI 插件。

### 使用

1. 安装并启用 SimpleUI 插件。
2. 复制补丁到 `patches/` 目录并重启 KOReader。
3. 进入 `设置 -> 屏幕 -> 屏保 -> 壁纸`，选中 `在休眠屏幕上显示 SimpleUI 主页`。
4. 点击 `主页页面` 设定页码，0 为随机，其他为对应页面。

## 2-sui-mclock-lunar.lua

### 功能

- 为 SimpleUI 的时钟模块（module_clock）添加农历日期格式和时辰时钟样式，例如 `丙午年（马） 八月初一` 和 `午正三刻`。
- 仅在中文系统语言下生效，其他语言返回系统默认设置。
- 本补丁依赖 SimpleUI 插件。

### 使用

1. 安装并启用 SimpleUI 插件且 `时钟` 模块已加入主页布局，并将 KOReader 语言设为中文语言（简体/繁体）。
2. 复制补丁到 `patches/` 目录并重启 KOReader。
3. 进入 `SimpleUI 设置 -> 主页 -> 编辑主页布局`，打开 `时钟` 模块设置。
4. 在 `外观` 中：`时钟样式` 切换到时辰时钟样式；`日期格式` 切换到农历格式。

### 截图

<div style="display: flex; flex-direction: row; flex-wrap: wrap; gap: 10px; max-width: 1000px; justify-content: left;">
<img src="pic/sui-mclock-lunar-1.png" width="240" height="324" alt="" style="object-fit: contain;" />
<img src="pic/sui-mclock-lunar-2.png" width="240" height="324" alt="" style="object-fit: contain;" />
<img src="pic/sui-mclock-lunar-3.png" width="240" height="324" alt="" style="object-fit: contain;" />
</div>

## 2-sui-mcoverdeck-desc.lua

### 功能

- 为 SimpleUI 的封面轮播模块（module_coverdeck）添加书籍描述行。
- 本补丁依赖 SimpleUI 插件。

### 使用

1. 安装并启用 SimpleUI 插件，且 `封面轮播` 模块已加入主页布局。
2. 复制补丁到 `patches/` 目录并重启 KOReader。
3. 进入 `SimpleUI 设置 -> 主页 -> 编辑主页布局`，打开 `封面轮播` 模块设置。
4. 点击 `描述行` 设置并启用功能，按需设置 `显示行数` 与 `文本对齐`。

### 截图

<div style="display: flex; flex-direction: row; flex-wrap: wrap; gap: 10px; max-width: 1000px; justify-content: left;">
<img src="pic/sui-mclock-lunar-1.png" width="240" height="324" alt="" style="object-fit: contain;" />
<img src="pic/sui-mcoverdeck-desc-1.png" width="240" height="324" alt="" style="object-fit: contain;" />
<img src="pic/sui-mcoverdeck-desc-2.png" width="240" height="324" alt="" style="object-fit: contain;" />
</div>
