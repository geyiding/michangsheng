-- ============================================================================
-- UpdateNotes：倒序更新公告（最新一期永远在 entries[1]）
-- ============================================================================

local UpdateNotes = {}

UpdateNotes.entries = {
    {
        date = "2026-12-07",
        title = "正式版上线",
        items = {
            "实装九宫自由配伍与手动按住风箱控火",
            "新增药圃种植、坊市拍卖、八荒历练与委托",
            "实装丹录药录全收集、神品丹劫与轮回飞升",
            "接入双端自动存档与换设备防覆盖保护",
        },
    },
    {
        date = "2026-12-01",
        title = "丹房主界面初版",
        items = {
            "开放等距丹房场景与七处可点物件热点",
            "实装基础炼丹演算与六十七种丹药图鉴",
        },
    },
}

function UpdateNotes.Latest()
    return UpdateNotes.entries[1]
end

local function hashStr(s)
    local h = 5381
    for i = 1, #s do
        h = (h * 33 + s:byte(i)) % 1000000007
    end
    return h
end

function UpdateNotes.LatestId()
    local e = UpdateNotes.entries[1]
    if not e then return "" end
    local raw = (e.date or "") .. "|" .. (e.title or "") .. "|" .. table.concat(e.items or {}, "|")
    return string.format("%s#%d", e.date or "", hashStr(raw))
end

function UpdateNotes.HasUnread(state)
    local latest = UpdateNotes.LatestId()
    if latest == "" then return false end
    local seen = state and state.settings and state.settings.seenUpdateNoteId or ""
    return seen ~= latest
end

function UpdateNotes.MarkRead(state)
    local latest = UpdateNotes.LatestId()
    if latest == "" or not state or not state.settings then return false end
    if state.settings.seenUpdateNoteId == latest then return false end
    state.settings.seenUpdateNoteId = latest
    return true
end

return UpdateNotes
