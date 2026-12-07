-- ============================================================================
-- Save：双端存档与独立偏好架构（本地原子写 + 云端三键 BatchSet + 10s 看门狗 + 防覆盖）
--   严格对齐 minigame-ui-spec/references/save-architecture.md
-- ============================================================================

local Save = {
    VERSION = 1,
    LOCAL_INTERVAL = 30.0,
    CLOUD_INTERVAL = 120.0,
    CLOUD_TIMEOUT = 10.0,

    KEY_HAS  = "mcs_has_save",
    KEY_META = "mcs_save_meta",
    KEY_DATA = "mcs_save_data",

    state = nil, -- 由 GameState 绑定
    cloudLocked = false,
    syncStatus = "idle", -- idle / checking / ready / conflict / failed
    localTimeStr = "未保存",
    cloudTimeStr = "未同步",
    localSaveFailed = false,
    cloudSaveFailed = false,
    localTimer = 0,
    cloudTimer = 0,
    inFlightCloud = nil, -- { seq, elapsed, onTimeout }
    nextReqSeq = 0,
    cloudVerified = false,
}

-- 可注入文件系统与云存储适配器（测试环境使用内存桩，引擎环境使用 UrhoX File/clientCloud）
local ioBackend = nil

local function jsonEncode(tbl)
    if type(cjson) == "table" and cjson.encode then
        return cjson.encode(tbl)
    end
    -- 纯 Lua 兜底 JSON 编码器（仅在无 cjson 的纯 Lua 单元测试下使用）
    local function esc(s)
        return '"' .. s:gsub('\\', '\\\\'):gsub('"', '\\"'):gsub('\n', '\\n') .. '"'
    end
    local function enc(v)
        local t = type(v)
        if t == "nil" then return "null"
        elseif t == "boolean" then return v and "true" or "false"
        elseif t == "number" then return tostring(v)
        elseif t == "string" then return esc(v)
        elseif t == "table" then
            local isArr = (#v > 0)
            if isArr then
                for k, _ in pairs(v) do
                    if type(k) ~= "number" then isArr = false; break end
                end
            end
            local parts = {}
            if isArr then
                for i = 1, #v do parts[#parts + 1] = enc(v[i]) end
                return "[" .. table.concat(parts, ",") .. "]"
            else
                for k, val in pairs(v) do
                    parts[#parts + 1] = esc(tostring(k)) .. ":" .. enc(val)
                end
                return "{" .. table.concat(parts, ",") .. "}"
            end
        end
        return "null"
    end
    return enc(tbl)
end

local function jsonDecode(str)
    if type(str) ~= "string" or str == "" then return nil end
    if type(cjson) == "table" and cjson.decode then
        local ok, res = pcall(cjson.decode, str)
        if ok then return res end
        return nil
    end
    -- 纯 Lua 安全解析（仅限受信任本地测试，支持标准 JSON 字面量）
    if type(_G._TestJsonDecode) == "function" then
        return _G._TestJsonDecode(str)
    end
    return nil
end

Save._jsonEncode = jsonEncode
Save._jsonDecode = jsonDecode

function Save.SetIOBackend(backend)
    ioBackend = backend
end

local function getSaveDir()
    if ioBackend and ioBackend.dir then return ioBackend.dir end
    -- 使用引擎沙盒相对路径（避免 GetAppPreferencesDir 在 Maker 沙盒受限）
    return "mcs_"
end

local function readFileStr(path)
    if ioBackend and ioBackend.read then return ioBackend.read(path) end
    if type(File) ~= "nil" and type(fileSystem) ~= "nil" then
        if not fileSystem:FileExists(path) then return nil end
        local f = File(path, FILE_READ)
        if not f or not f:IsOpen() then return nil end
        local sz = f:GetSize()
        local s = sz > 0 and f:ReadString() or ""
        f:Close()
        return s
    end
    local f = io.open(path, "rb")
    if not f then return nil end
    local s = f:read("*a")
    f:close()
    return s
end

local function writeFileStr(path, content)
    if ioBackend and ioBackend.write then return ioBackend.write(path, content) end
    if type(File) ~= "nil" then
        local f = File(path, FILE_WRITE)
        if not f or not f:IsOpen() then return false end
        local ok = f:WriteString(content)
        f:Close()
        return ok ~= false
    end
    local f = io.open(path, "wb")
    if not f then return false end
    f:write(content)
    f:close()
    return true
end

local function removeFile(path)
    if ioBackend and ioBackend.remove then return ioBackend.remove(path) end
    if type(fileSystem) ~= "nil" and fileSystem.Delete then
        if fileSystem:FileExists(path) then return fileSystem:Delete(path) end
        return true
    end
    os.remove(path)
    return true
end

local function atomicWriteJson(basePath, tbl)
    local encoded = jsonEncode(tbl)
    if not encoded or #encoded < 2 then return false end
    local tmpPath = basePath .. ".tmp"
    local bakPath = basePath .. ".bak"
    if not writeFileStr(tmpPath, encoded) then return false end
    local verify = readFileStr(tmpPath)
    if verify ~= encoded then return false end
    local old = readFileStr(basePath)
    if old and #old > 0 then writeFileStr(bakPath, old) end
    local ok = writeFileStr(basePath, encoded)
    removeFile(tmpPath)
    return ok
end

function Save.ServerTime()
    if type(common) == "table" and type(common.get_server_time) == "function" then
        local ok, t = pcall(common.get_server_time)
        if ok and type(t) == "number" and t > 0 then return math.floor(t) end
    end
    return os.time()
end

function Save.FormatTime(ts)
    if not ts or ts <= 0 then return "未保存" end
    return os.date("%m-%d %H:%M:%S", ts)
end

-- ---------------------------------------------------------------------------
-- 独立偏好（prefs.json）
-- ---------------------------------------------------------------------------
function Save.LoadPrefs()
    local path = getSaveDir() .. "prefs.json"
    local raw = readFileStr(path)
    local data = jsonDecode(raw)
    if type(data) ~= "table" then
        return { bgm = true, sfx = true, seenUpdateNoteId = "" }
    end
    return {
        bgm = data.bgm ~= false,
        sfx = data.sfx ~= false,
        seenUpdateNoteId = tostring(data.seenUpdateNoteId or ""),
    }
end

function Save.SavePrefs(prefs)
    local path = getSaveDir() .. "prefs.json"
    return atomicWriteJson(path, {
        bgm = prefs.bgm ~= false,
        sfx = prefs.sfx ~= false,
        seenUpdateNoteId = tostring(prefs.seenUpdateNoteId or ""),
    })
end

-- ---------------------------------------------------------------------------
-- 本地主存档（save.json + .bak）
-- ---------------------------------------------------------------------------
function Save.PeekLocal()
    local dir = getSaveDir()
    local raw = readFileStr(dir .. "save.json")
    local data = jsonDecode(raw)
    if type(data) == "table" and data.v then return data end
    local bak = readFileStr(dir .. "save.json.bak")
    local bakData = jsonDecode(bak)
    if type(bakData) == "table" and bakData.v then return bakData end
    return nil
end

local function countMap(t)
    local n = 0
    for _ in pairs(t or {}) do n = n + 1 end
    return n
end

function Save.ProgressScore(d)
    if not d then return 0 end
    local p = d.player or {}
    return (p.realm or 1) * 10000 + (p.stage or 1) * 1000 + countMap(d.known)
end

--- 返回 true 表示 a 比 b 领先
function Save.IsNewer(a, b)
    if not b then return a ~= nil end
    if not a then return false end
    local ta, tb = a.savedAt or 0, b.savedAt or 0
    if ta ~= tb then return ta > tb end
    local sa, sb = a.saveSeq or 0, b.saveSeq or 0
    if sa ~= sb then return sa > sb end
    return Save.ProgressScore(a) > Save.ProgressScore(b)
end

function Save.SaveLocal(data, opts)
    opts = opts or {}
    if not data then return false end
    if not opts.keepTimestamp then
        data.savedAt = Save.ServerTime()
        data.saveSeq = (data.saveSeq or 0) + 1
    end
    data.v = Save.VERSION
    local ok = atomicWriteJson(getSaveDir() .. "save.json", data)
    Save.localSaveFailed = not ok
    if ok then
        Save.localTimeStr = Save.FormatTime(data.savedAt)
        Save.localTimer = 0
    else
        Save.localTimeStr = "保存失败"
    end
    return ok
end

-- ---------------------------------------------------------------------------
-- 云存档（clientCloud 三键 BatchSet / BatchGet）
-- ---------------------------------------------------------------------------
function Save.IsCloudAvailable()
    if ioBackend and ioBackend.cloud then return ioBackend.cloud.available() end
    if type(clientCloud) ~= "nil" and clientCloud.IsAvailable then
        local ok, res = pcall(function() return clientCloud:IsAvailable() end)
        return ok and res == true
    end
    return false
end

local function cloudBatchGet(keys, cb)
    if ioBackend and ioBackend.cloud then
        ioBackend.cloud.batchGet(keys, cb)
        return true
    end
    if type(clientCloud) ~= "nil" and clientCloud.BatchGet then
        local req = clientCloud:BatchGet(keys, function(ok, res) cb(ok, res) end)
        return req ~= nil
    end
    return false
end

local function cloudBatchSet(entries, cb)
    if ioBackend and ioBackend.cloud then
        ioBackend.cloud.batchSet(entries, cb)
        return true
    end
    if type(clientCloud) ~= "nil" and clientCloud.BatchSet then
        local batch = clientCloud:BatchSet()
        for _, e in ipairs(entries) do
            if e.kind == "int" then batch:SetInt(e.key, e.val)
            else batch:Set(e.key, e.val) end
        end
        batch:Save(function(ok, err) cb(ok, err) end)
        return true
    end
    return false
end

local function startWatchdog(onTimeout)
    Save.nextReqSeq = Save.nextReqSeq + 1
    local seq = Save.nextReqSeq
    Save.inFlightCloud = { seq = seq, elapsed = 0, onTimeout = onTimeout }
    return seq
end

local function clearWatchdog(seq)
    if Save.inFlightCloud and Save.inFlightCloud.seq == seq then
        Save.inFlightCloud = nil
        return true
    end
    return false
end

function Save.SaveCloud(data, cb)
    if not data then if cb then cb(false) end return false end
    if Save.cloudLocked then
        Save.cloudSaveFailed = true
        Save.cloudTimeStr = "云同步已锁"
        if cb then cb(false) end
        return false
    end
    if not Save.IsCloudAvailable() then
        Save.cloudSaveFailed = true
        Save.cloudTimeStr = "未连接云端"
        if cb then cb(false) end
        return false
    end
    local meta = {
        savedAt = data.savedAt or Save.ServerTime(),
        saveSeq = data.saveSeq or 1,
        progress = Save.ProgressScore(data),
        version = Save.VERSION,
    }
    local payloadStr = jsonEncode(data)
    if #payloadStr > 900 * 1024 then
        Save.cloudSaveFailed = true
        Save.cloudTimeStr = "存档过大"
        if cb then cb(false) end
        return false
    end
    local seq = startWatchdog(function()
        Save.cloudSaveFailed = true
        Save.cloudTimeStr = "保存失败"
        if cb then cb(false) end
    end)
    cloudBatchSet({
        { kind = "int", key = Save.KEY_HAS, val = 1 },
        { kind = "str", key = Save.KEY_META, val = jsonEncode(meta) },
        { kind = "str", key = Save.KEY_DATA, val = payloadStr },
    }, function(ok)
        if not clearWatchdog(seq) then return end
        Save.cloudSaveFailed = not ok
        if ok then
            Save.cloudTimeStr = Save.FormatTime(meta.savedAt)
            Save.cloudTimer = 0
        else
            Save.cloudTimeStr = "保存失败"
        end
        if cb then cb(ok) end
    end)
    return true
end

--- 启动双端对齐：cb({ action = "use_local"|"use_cloud"|"new_game"|"need_confirm", data = ... })
function Save.StartupSync(cb)
    local localData = Save.PeekLocal()
    if localData then
        Save.localTimeStr = Save.FormatTime(localData.savedAt)
    end

    if not Save.IsCloudAvailable() then
        if localData then
            Save.cloudLocked = true
            Save.syncStatus = "ready"
            cb({ action = "use_local", data = localData })
        else
            Save.cloudLocked = false
            Save.syncStatus = "ready"
            cb({ action = "new_game" })
        end
        return
    end

    Save.syncStatus = "checking"
    local seq = startWatchdog(function()
        Save.cloudLocked = true
        if localData then
            Save.syncStatus = "ready"
            Save.cloudTimeStr = "读取超时"
            cb({ action = "use_local", data = localData })
        else
            Save.syncStatus = "failed"
            cb({ action = "need_confirm" })
        end
    end)

    cloudBatchGet({ Save.KEY_HAS, Save.KEY_META }, function(ok, res)
        if not clearWatchdog(seq) then return end
        if not ok then
            Save.cloudLocked = true
            if localData then
                Save.syncStatus = "ready"
                cb({ action = "use_local", data = localData })
            else
                Save.syncStatus = "failed"
                cb({ action = "need_confirm" })
            end
            return
        end

        local hasSave = res and tonumber(res[Save.KEY_HAS] or 0) == 1
        local meta = res and jsonDecode(res[Save.KEY_META])
        if not hasSave and not meta then
            Save.cloudLocked = false
            Save.cloudVerified = true
            Save.syncStatus = "ready"
            if localData then cb({ action = "use_local", data = localData })
            else cb({ action = "new_game" }) end
            return
        end

        -- 云端存在存档：对比本地与云 meta
        if localData and not Save.IsNewer(meta, localData) then
            Save.cloudLocked = false
            Save.cloudVerified = true
            Save.syncStatus = "ready"
            Save.cloudTimeStr = Save.FormatTime(meta and meta.savedAt)
            cb({ action = "use_local", data = localData })
            return
        end

        -- 拉取完整云端 save_data
        local seq2 = startWatchdog(function()
            Save.cloudLocked = true
            if localData then
                Save.syncStatus = "ready"
                cb({ action = "use_local", data = localData })
            else
                Save.syncStatus = "failed"
                cb({ action = "need_confirm" })
            end
        end)
        cloudBatchGet({ Save.KEY_DATA }, function(ok2, res2)
            if not clearWatchdog(seq2) then return end
            local cloudData = ok2 and res2 and jsonDecode(res2[Save.KEY_DATA])
            if not ok2 or type(cloudData) ~= "table" or not cloudData.v then
                Save.cloudLocked = true
                if localData then
                    Save.syncStatus = "ready"
                    cb({ action = "use_local", data = localData })
                else
                    Save.syncStatus = "failed"
                    cb({ action = "need_confirm" })
                end
                return
            end
            Save.cloudLocked = false
            Save.cloudVerified = true
            Save.syncStatus = "ready"
            Save.cloudTimeStr = Save.FormatTime(cloudData.savedAt)
            if localData and Save.IsNewer(localData, cloudData) then
                cb({ action = "use_local", data = localData })
            else
                Save.SaveLocal(cloudData, { keepTimestamp = true })
                cb({ action = "use_cloud", data = cloudData })
            end
        end)
    end)
end

--- 玩家在防覆盖弹窗主动确认「开始新档」
function Save.ConfirmNewGameResetLock()
    Save.cloudLocked = false
    Save.cloudVerified = true
    Save.syncStatus = "ready"
end

--- 彻底清空本地与云端存档（保留 prefs.json）
function Save.ResetAll(cb)
    local dir = getSaveDir()
    removeFile(dir .. "save.json")
    removeFile(dir .. "save.json.bak")
    removeFile(dir .. "save.json.tmp")
    Save.localTimeStr = "未保存"
    Save.cloudTimeStr = "已清空"
    if Save.IsCloudAvailable() then
        cloudBatchSet({
            { kind = "int", key = Save.KEY_HAS, val = 0 },
            { kind = "str", key = Save.KEY_META, val = "" },
            { kind = "str", key = Save.KEY_DATA, val = "" },
        }, function(ok) if cb then cb(ok) end end)
    else
        if cb then cb(true) end
    end
end

function Save.Migrate(d)
    if type(d) ~= "table" then return nil end
    d.v = Save.VERSION
    return d
end

function Save.Tick(dt, inRoomIdle, exportFn)
    dt = math.min(math.max(dt or 0, 0), 0.05)
    if Save.inFlightCloud then
        Save.inFlightCloud.elapsed = Save.inFlightCloud.elapsed + dt
        if Save.inFlightCloud.elapsed >= Save.CLOUD_TIMEOUT then
            local fn = Save.inFlightCloud.onTimeout
            Save.inFlightCloud = nil
            if fn then fn() end
        end
    end
    if not inRoomIdle or Save.syncStatus ~= "ready" or not exportFn then return end
    Save.localTimer = Save.localTimer + dt
    if Save.localTimer >= Save.LOCAL_INTERVAL then
        Save.localTimer = 0
        Save.SaveLocal(exportFn())
    end
    if not Save.cloudLocked and Save.cloudVerified then
        Save.cloudTimer = Save.cloudTimer + dt
        if Save.cloudTimer >= Save.CLOUD_INTERVAL then
            Save.cloudTimer = 0
            local data = exportFn()
            Save.SaveLocal(data)
            Save.SaveCloud(data)
        end
    end
end

return Save
