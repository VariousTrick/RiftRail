-- scripts/util.lua
-- 【Rift Rail - 工具库】
-- 功能：提供通用实体操作、向量计算及兼容性强的物品/流体转移功能。
-- [修改] 移除所有第三方代码引用

local Util = {}

function Util.init(_deps) end

---------------------------------------------------------------------------
-- 1. 向量与几何计算
---------------------------------------------------------------------------

-- 坐标偏移：返回基准坐标应用偏移后的新坐标
function Util.add_offset(base, offset)
    return { x = base.x + offset.x, y = base.y + offset.y }
end

---------------------------------------------------------------------------
-- 4. 其他辅助工具
---------------------------------------------------------------------------

local RICHTEXT_IMG_TYPES = {
    ["item"] = true,
    ["fluid"] = true,
    ["virtual-signal"] = true,
    ["entity"] = true,
    ["recipe"] = true,
    ["technology"] = true,
    ["equipment"] = true,
    ["tile"] = true,
}

--- 判断富文本标签类型是否为图标类型（排除 color/font/gps 等排版/链接标签）
---@param kind string|nil
---@return boolean
function Util.is_richtext_icon_type(kind)
    return kind ~= nil and (RICHTEXT_IMG_TYPES[kind] == true or kind == "virtual")
end

--- 将富文本物品/信号标签（如 [item=iron-plate]）转为纯图标 [img=item.iron-plate]
--- 仅用于聊天通知等纯展示场景，避免生成可点击的物品链接；不处理 [gps=...] 等非图标标签。
---@param text string|nil
---@return string
function Util.richtext_to_img(text)
    if type(text) ~= "string" or text == "" then
        return text or ""
    end
    local formatted = text:gsub("%[([%w%-]+)=([^%]]+)%]", function(kind, raw)
        if not RICHTEXT_IMG_TYPES[kind] then
            return "[" .. kind .. "=" .. raw .. "]"
        end
        local name = raw:match("^([^,]+)")
        if not name or name == "" then
            return "[" .. kind .. "=" .. raw .. "]"
        end
        return "[img=" .. kind .. "." .. name .. "]"
    end)
    return formatted
end

--- 构建包含图标的传送门显示名称（与 GUI 规则一致：无自定义图标时在最前面补默认传送门图标）
---@param portaldata table|nil
---@param as_img boolean|nil 为 true 时将图标与名称中的富文本标签转为 [img=...] 纯图标
---@return string
function Util.build_portal_display_name(portaldata, as_img)
    if not portaldata then
        return ""
    end
    local icon_type = "item"
    local icon_name = "rift-rail-placer"
    if portaldata.icon and portaldata.icon.name and Util.is_richtext_icon_type(portaldata.icon.type) then
        icon_type = portaldata.icon.type == "virtual" and "virtual-signal" or portaldata.icon.type
        icon_name = portaldata.icon.name
    end

    local prefix = as_img and ("[img=" .. icon_type .. "." .. icon_name .. "] ")
        or ("[" .. icon_type .. "=" .. icon_name .. "] ")
    local name = portaldata.name or "RiftRail"
    if as_img then
        name = Util.richtext_to_img(name)
    end
    return prefix .. name
end

function Util.format_duration(ticks)
    if not ticks or ticks <= 0 then
        return { "gui.rift-rail-stats-time-seconds", 0 }
    end
    local total_seconds = math.floor(ticks / 60)
    if total_seconds < 60 then
        return { "gui.rift-rail-stats-time-seconds", total_seconds }
    end

    local total_minutes = math.floor(total_seconds / 60)
    if total_minutes < 60 then
        return { "gui.rift-rail-stats-time-minutes", total_minutes }
    else
        local hours = math.floor(total_minutes / 60)
        local mins = total_minutes % 60
        return { "gui.rift-rail-stats-time-hours", hours, mins }
    end
end

return Util
