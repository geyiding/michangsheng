-- ============================================================================
-- GardenScreen：等距药圃（9 畦开垦 / 播种 / 灵泉免费+广告 / 采收 / 全收）
-- ============================================================================

local UI = require("urhox-libs/UI")
local Theme = require("ui/Theme")
local Atlas = require("ui/Atlas")
local NineSlice = require("ui/NineSlice")
local Components = require("ui/Components")
local GardenView = require("render/GardenView")
local Herbs = require("data/Herbs")
local Defs = require("data/Defs")
local Garden = require("game/Garden")
local AdService = require("game/AdService")
local Audio = require("game/Audio")
local G = require("game/GameState")

local GardenScreen = {}
local C = Theme.C
local min, max = math.min, math.max

local SEED_PAGE = 6
local root, gView, titleLbl, statusLbl, mainBtn, springBtn, harvAllBtn
local seedModal, seedSlots, seedPager, seedPage = nil, {}, nil, 1
local seedList = {}

local function refreshSeedModal()
    if not seedModal or not seedModal:IsVisible() then return end
    seedList = {}
    for _, h in ipairs(Herbs.list) do
        local cnt = G.state.seeds[h.id] or 0
        if h.grow and cnt > 0 then
            seedList[#seedList + 1] = { herb = h, count = cnt }
        end
    end
    local tp = max(1, math.ceil(#seedList / SEED_PAGE))
    seedPage = min(seedPage, tp)
    seedPager:SetPage(seedPage, tp)

    local sIdx = (seedPage - 1) * SEED_PAGE
    for i = 1, SEED_PAGE do
        local item = seedList[sIdx + i]
        local sw = seedSlots[i]
        if item then
            sw.empty = false
            sw.grade = item.herb.grade
            sw.imgPath = Atlas.HerbImg(item.herb.id)
            sw.glowColor = Defs.WX[item.herb.wx].color
            sw.badgeText = tostring(item.count)
            sw.badgeColor = C.good
            sw:SetVisible(true)
        else
            sw.empty = true; sw.grade = nil; sw.imgPath = nil; sw.glowColor = nil; sw.badgeText = ""; sw:SetVisible(true)
        end
    end
end

function GardenScreen.Build(onBack)
    local topBar = UI.Row {
        width = "100%", height = 40, paddingRight = 110, alignItems = "center", justifyContent = "space-between",
        children = {
            Components.GameButton { text = "返回", width = 68, height = 34, fontSize = 14, onClick = onBack },
            UI.Label { text = "山后药圃", fontSize = 18, fontWeight = "bold", fontColor = C.ink },
            UI.Label { text = "点击药畦即可播种采收", fontSize = 13, fontWeight = "normal", fontColor = C.inkSoft },
        },
    }

    gView = GardenView {
        width = "100%", flexGrow = 1,
        -- 直接点击药畦即执行该畦当前可做的动作：未开垦→开垦、空地→选种、成熟→采收、生长中→仅选中
        onPlotTap = function(idx)
            local plot = G.state.garden[idx]
            if not plot then return end
            if not plot.unlocked then
                local cost = Garden.UnlockCost(idx)
                if G.state.stones < cost then
                    G.Toast("灵石不足", "bad"); GardenScreen.Refresh(); return
                end
                local ok = Garden.UnlockPlot(G.state, idx)
                if ok then
                    Audio.PlaySFX("success"); G.Toast("开垦第" .. idx .. "畦", "gold"); G.Bump()
                end
            elseif plot.herbId and Garden.IsReady(plot) then
                local r = Garden.Harvest(G.state, idx)
                if r then
                    Audio.PlaySFX("success")
                    G.Toast("收获" .. Herbs.byId[r.herbId].name, "gold")
                    G.Bump()
                end
            elseif not plot.herbId then
                seedPage = 1
                seedModal:SetVisible(true)
                refreshSeedModal()
            end
            GardenScreen.Refresh()
        end,
    }

    titleLbl  = UI.Label { text = "第 1 畦", fontSize = 17, fontWeight = "bold", fontColor = C.ink }
    statusLbl = UI.Label { text = "空地待种", fontSize = 14, fontWeight = "normal", fontColor = C.inkSoft }

    mainBtn = Components.GameButton {
        text = "播种", variant = "primary", grow = true, height = 42,
        onClick = function()
            local idx = gView.selectedPlot or 1
            local plot = G.state.garden[idx]
            if not plot.unlocked then
                local ok, err = Garden.UnlockPlot(G.state, idx)
                if ok then Audio.PlaySFX("success"); G.Toast("新开垦第" .. idx .. "畦", "gold")
                else G.Toast(err, "bad") end
            elseif Garden.IsReady(plot) then
                local r = Garden.Harvest(G.state, idx)
                if r then
                    Audio.PlaySFX("success")
                    local nm = Herbs.byId[r.herbId].name
                    G.Toast(r.spirit and ("得灵株" .. nm) or ("收获" .. nm), "gold")
                end
            elseif not plot.herbId then
                seedPage = 1
                seedModal:SetVisible(true)
                refreshSeedModal()
                return
            end
            G.Bump(); GardenScreen.Refresh()
        end,
    }

    springBtn = Components.GameButton {
        text = "灵泉", variant = "secondary", width = 90, height = 42,
        onClick = function()
            local idx = gView.selectedPlot or 1
            if (G.state.springLeft or 0) > 0 then
                local ok, err = Garden.WaterSpring(G.state, idx, false)
                if ok then Audio.PlaySFX("click"); G.Toast("灵泉催熟+5天", "good")
                else G.Toast(err, "bad") end
                G.Bump(); GardenScreen.Refresh()
            else
                springBtn:SetDisabled(true)
                springBtn:SetText("广告加载中")
                AdService.ShowRewarded(G.state, "spring", {
                    onRestore = function()
                        springBtn:SetText("灵泉")
                        springBtn:SetDisabled(false)
                    end,
                    onReward = function()
                        Garden.WaterSpring(G.state, idx, true)
                        G.Toast("灵泉催熟+5天", "good")
                        G.Bump(); GardenScreen.Refresh()
                    end,
                    onFail = function() G.Toast("广告暂未就绪", "info") end,
                })
            end
        end,
    }

    harvAllBtn = Components.GameButton {
        text = "全收", variant = "secondary", width = 76, height = 42,
        onClick = function()
            local got = Garden.HarvestAll(G.state)
            if #got > 0 then
                Audio.PlaySFX("success")
                G.Toast("共收获" .. #got .. "株草药", "gold")
                G.Bump()
            else
                G.Toast("暂无成熟药草", "info")
            end
            GardenScreen.Refresh()
        end,
    }

    local dock = UI.Column {
        width = "100%", paddingHorizontal = 16, paddingVertical = 12, gap = 8,
        children = {
            NineSlice { position = "absolute", left = 0, top = 0, width = "100%", height = "100%", preset = "panel" },
            UI.Row { width = "100%", paddingHorizontal = 2, justifyContent = "space-between", alignItems = "center", children = { titleLbl, statusLbl } },
            UI.Row { width = "100%", gap = 8, children = { harvAllBtn, springBtn, mainBtn } },
        },
    }

    -- 选种弹窗
    seedSlots = {}
    local sCells = {}
    for i = 1, SEED_PAGE do
        local sw = Components.PureSlot {
            height = 72,
            onClick = function()
                local item = seedList[(seedPage - 1) * SEED_PAGE + i]
                if not item then return end
                local ok, err = Garden.Plant(G.state, gView.selectedPlot or 1, item.herb.id)
                if ok then
                    Audio.PlaySFX("click")
                    seedModal:SetVisible(false)
                    G.Toast("播下" .. item.herb.name, "good")
                    G.Bump(); GardenScreen.Refresh()
                else
                    G.Toast(err, "bad")
                end
            end,
        }
        seedSlots[i] = sw
        sCells[#sCells + 1] = sw
    end
    seedPager = Components.PagerBar {
        onPrev = function() if seedPage > 1 then seedPage = seedPage - 1; refreshSeedModal() end end,
        onNext = function()
            local tp = max(1, math.ceil(#seedList / SEED_PAGE))
            if seedPage < tp then seedPage = seedPage + 1; refreshSeedModal() end
        end,
    }
    seedModal = Components.ModalShell {
        title = "选择种子",
        height = 282,
        zIndex = 70,
        onClose = function() seedModal:SetVisible(false) end,
        children = {
            UI.Panel { width = "100%", height = 154, flexShrink = 0, children = { UI.SimpleGrid { columns = 3, gap = 10, width = "100%", children = sCells } } },
            seedPager,
        },
    }
    seedModal:SetVisible(false)

    root = UI.Column {
        position = "absolute", left = 0, top = 0, width = "100%", height = "100%",
        backgroundColor = C.paper, paddingHorizontal = 12, paddingTop = 8, paddingBottom = 10, gap = 8,
        children = { topBar, gView, dock },
    }
    root:AddChild(seedModal)
    root:SetVisible(false)
    return root
end

function GardenScreen.Refresh()
    if not root or not G.state then return end
    local idx = gView.selectedPlot or 1
    local plot = G.state.garden[idx]
    titleLbl:SetText("第 " .. idx .. " 畦")
    if not plot or not plot.unlocked then
        local cost = Garden.UnlockCost(idx)
        statusLbl:SetText("开垦需 " .. Theme.FormatNum(cost) .. " 灵石")
        mainBtn:SetText("开垦"); mainBtn:SetDisabled(G.state.stones < cost)
        springBtn:SetDisabled(true)
    elseif not plot.herbId then
        statusLbl:SetText("空地可播种")
        mainBtn:SetText("播种"); mainBtn:SetDisabled(false)
        springBtn:SetDisabled(true)
    elseif Garden.IsReady(plot) then
        local h = Herbs.byId[plot.herbId]
        statusLbl:SetText((plot.spirit and "灵株·" or "") .. h.name .. "已成熟")
        mainBtn:SetText("采收"); mainBtn:SetDisabled(false)
        springBtn:SetDisabled(true)
    else
        local h = Herbs.byId[plot.herbId]
        local left = math.max(1, math.ceil(plot.growDays - plot.progress))
        statusLbl:SetText(string.format("%s · 还需%d天", h.name, left))
        mainBtn:SetText("生长中"); mainBtn:SetDisabled(true)
        springBtn:SetDisabled(false)
        springBtn:SetText((G.state.springLeft or 0) > 0 and "灵泉" or "看泉")
    end
end

function GardenScreen.Show()
    GardenScreen.Refresh()
    if root then root:SetVisible(true) end
end

function GardenScreen.Hide()
    if root then root:SetVisible(false) end
end

return GardenScreen
