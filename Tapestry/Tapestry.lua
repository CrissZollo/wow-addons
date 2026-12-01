-- Tapestry
--  Your character's story as pictures that fill in. Every chapter (Chapters.lua: storylines, whole
--  zones, dungeons, class quests) is shown as a map painting, cut into one piece per quest
--  (Quests.lua). Pieces start faded and grey; each quest you hand in weaves its piece into full
--  colour. /tapestry or the minimap button.

local ADDON, ns = ...

local WINDOW_W, WINDOW_H = 860, 572
local LIST_W, ROW_H = 238, 32
local LIST_TOP = 90                      -- the chapter list starts below the tabs
local TABS = {
    { kind = "story", label = "Stories", what = "storylines" },
    { kind = "zone", label = "Zones", what = "zones" },
    { kind = "dungeon", label = "Dungeons", what = "dungeons" },
}
local CANVAS_W, CANVAS_H = 584, 390      -- the most the picture may take
local REVEAL_TIME = 1.1                  -- seconds for one piece to weave in
local GOLD = { 1, 0.82, 0 }

local band = bit and bit.band or function(a, b)  -- bit.band is always there in WoW; just in case
    local r, p = 0, 1
    while a > 0 and b > 0 do
        if a % 2 == 1 and b % 2 == 1 then r = r + p end
        a, b, p = math.floor(a / 2), math.floor(b / 2), p * 2
    end
    return r
end

local DB, CHAR          -- TapestryDB, and this character's part of it
local raceBit, classBit = 0, 0
local lists = {}        -- kind -> the chapters this character sees, with their own step lists
local chapters = {}     -- the list of the tab that's open
local tab = "story"
local byQuest = {}      -- quest id -> { chapters it's in }, for turn-ins
local justDone = {}     -- turned in this session (the completed-quest list can lag a moment)
local completedList     -- fallback when the client can't ask about one quest

local function say(msg)
    print("|cffd8b45aTapestry:|r " .. msg)
end

-- --------------------------------------------------------------------- progress
local IsCompleted = (C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted) or IsQuestFlaggedCompleted

local function refreshCompletedList()
    if IsCompleted then return end
    if C_QuestLog and C_QuestLog.GetAllCompletedQuestIDs then
        completedList = {}
        for _, id in ipairs(C_QuestLog.GetAllCompletedQuestIDs() or {}) do completedList[id] = true end
    elseif GetQuestsCompleted then
        completedList = GetQuestsCompleted() or {}
    end
end

local function questDone(id)
    if justDone[id] then return true end
    if IsCompleted then
        local ok, done = pcall(IsCompleted, id)
        return ok and done and true or false
    end
    return completedList and completedList[id] and true or false
end

local function stepDone(step)
    for _, id in ipairs(step.ids) do
        if questDone(id) then return true end
    end
    return false
end

local function forMe(mask, bitOfMine)
    return mask == 0 or band(mask, bitOfMine or raceBit) ~= 0
end

-- A step: { ids = the quest IDs (any one counts), n = name, l = level, o = objective }.
-- Steps of quests this character can't take (race or class) are left out.
local function makeStep(entry)
    local ids = type(entry) == "table" and entry or { entry }
    for _, id in ipairs(ids) do
        local q = ns.quests[id]
        if q and forMe(q[3]) and forMe(q[4], classBit) then
            return { ids = ids, n = q[1], l = q[2], o = q[5] }
        end
    end
end

local function buildChapters()
    wipe(byQuest)
    for _, t in ipairs(TABS) do lists[t.kind] = {} end
    for _, src in ipairs(ns.chapters) do
        local ch = { key = src.key, kind = src.kind, title = src.title, map = src.map, map2 = src.map2, steps = {} }
        if src.kind == "class" then
            ch.kind = "story"
            ch.title = (UnitClass("player") or "Class") .. " quests"
        end
        local anyDone = false
        for _, entry in ipairs(src.steps) do
            local s = makeStep(entry)
            if s then
                table.insert(ch.steps, s)
                if stepDone(s) then anyDone = true end
            end
        end
        -- Starting zones only show for their races, unless you've been there anyway; a zone with
        -- just a quest or two for your side isn't a picture worth showing.
        local enough = #ch.steps >= (src.kind == "zone" and 3 or 1)
        if enough and (forMe(src.races) or anyDone) and lists[ch.kind] then
            local levels = {}
            for _, s in ipairs(ch.steps) do
                table.insert(levels, s.l)
                for _, id in ipairs(s.ids) do
                    byQuest[id] = byQuest[id] or {}
                    table.insert(byQuest[id], ch)
                end
            end
            table.sort(levels)
            ch.minLevel, ch.maxLevel = levels[1], levels[#levels]
            ch.midLevel = levels[math.floor((#levels + 1) / 2)]
            table.insert(lists[ch.kind], ch)
        end
    end
    -- Zones and dungeons in the order you'd meet them; stories keep their hand-picked order.
    for kind, list in pairs(lists) do
        if kind ~= "story" then
            table.sort(list, function(a, b)
                if a.midLevel ~= b.midLevel then return a.midLevel < b.midLevel end
                return a.title < b.title
            end)
        end
    end
    chapters = lists[tab]
end

local function progress(ch)
    local done, nextStep, nextIndex = 0, nil, nil
    for i, s in ipairs(ch.steps) do
        s.done = stepDone(s)
        if s.done then
            done = done + 1
        elseif not nextStep then
            nextStep, nextIndex = s, i
        end
    end
    ch.done, ch.nextStep, ch.nextIndex = done, nextStep, nextIndex
    return done, #ch.steps
end

-- Which pieces you've already watched weave in, per chapter (a quest can be in a story and its zone).
local function seenKey(ch, step) return ch.key .. ":" .. step.ids[1] end

-- --------------------------------------------------------------------- map art
-- The world map's own paintings. A zone's picture is two layers: C_Map's base art (mostly bare
-- parchment for a zone) and on top of it the explored-area pictures that hold the land itself.
-- Explored ones come from the client; the rest from OpenMap's reveal data (MapReveal.lua), so
-- the whole zone shows whether or not you've been everywhere.
-- art.tiles: { file, x, y, w, h (the part of the layer it covers), fw, fh (its file's size) }
local OVERLAY_TILE = 256

local function pow2(n)
    local p = 16
    while p < n do p = p * 2 end
    return p
end

local function addOverlay(tiles, files, ox, oy, w, h)
    local cols, rows = math.ceil(w / OVERLAY_TILE), math.ceil(h / OVERLAY_TILE)
    for j = 0, rows - 1 do
        for i = 0, cols - 1 do
            local file = files[j * cols + i + 1]
            local pw = i < cols - 1 and OVERLAY_TILE or w - OVERLAY_TILE * (cols - 1)
            local ph = j < rows - 1 and OVERLAY_TILE or h - OVERLAY_TILE * (rows - 1)
            if file and pw > 0 and ph > 0 then
                table.insert(tiles, { file = tonumber(file) or file, x = ox + i * OVERLAY_TILE,
                                      y = oy + j * OVERLAY_TILE, w = pw, h = ph,
                                      fw = pow2(pw), fh = pow2(ph), sub = 2 })
            end
        end
    end
end

local artCache = {}
local function mapArt(mapID)
    if artCache[mapID] ~= nil then return artCache[mapID] end
    local art = false
    if C_Map and C_Map.GetMapArtLayers and C_Map.GetMapArtLayerTextures then
        local ok, layers = pcall(C_Map.GetMapArtLayers, mapID)
        local L = ok and layers and layers[1]
        if L and L.layerWidth and L.layerWidth > 0 then
            local ok2, files = pcall(C_Map.GetMapArtLayerTextures, mapID, 1)
            if ok2 and files and #files > 0 then
                art = { w = L.layerWidth, h = L.layerHeight, tiles = {} }
                local cols = math.ceil(L.layerWidth / L.tileWidth)
                for idx, file in ipairs(files) do
                    local x = ((idx - 1) % cols) * L.tileWidth
                    local y = math.floor((idx - 1) / cols) * L.tileHeight
                    local w, h = math.min(L.tileWidth, art.w - x), math.min(L.tileHeight, art.h - y)
                    if w > 0 and h > 0 then
                        table.insert(art.tiles, { file = file, x = x, y = y, w = w, h = h,
                                                  fw = L.tileWidth, fh = L.tileHeight, sub = 1 })
                    end
                end
                local seenKeys = {}
                local explored = C_MapExplorationInfo and C_MapExplorationInfo.GetExploredMapTextures
                local okE, list = pcall(explored or error, mapID)
                for _, info in ipairs(okE and list or {}) do
                    seenKeys[info.textureWidth .. ":" .. info.textureHeight .. ":" .. info.offsetX .. ":" .. info.offsetY] = true
                    if not info.isShownByMouseOver and info.fileDataIDs then
                        addOverlay(art.tiles, info.fileDataIDs, info.offsetX, info.offsetY,
                                   info.textureWidth, info.textureHeight)
                    end
                end
                local okA, artID = pcall(C_Map.GetMapArtID or error, mapID)
                local reveal = okA and artID and ns.MapReveal and ns.MapReveal[artID]
                for key, ids in pairs(reveal or {}) do
                    if not seenKeys[key] then
                        local w, h, x, y = strsplit(":", key)
                        local fileList = { strsplit(",", ids) }
                        for i, f in ipairs(fileList) do fileList[i] = tonumber(f) end
                        addOverlay(art.tiles, fileList, tonumber(x), tonumber(y), tonumber(w), tonumber(h))
                    end
                end
            end
        end
    end
    artCache[mapID] = art
    return art
end

-- One piece per step, in rows like a woven cloth: left to right, top to bottom.
local function cutPieces(n, w, h)
    local rows = math.min(n, math.max(1, math.floor(math.sqrt(n * h / w) + 0.5)))
    local base, extra = math.floor(n / rows), n % rows
    local pieces = {}
    for r = 0, rows - 1 do
        local count = base + (r < extra and 1 or 0)
        for c = 0, count - 1 do
            table.insert(pieces, { x0 = w * c / count, y0 = h * r / rows,
                                   x1 = w * (c + 1) / count, y1 = h * (r + 1) / rows })
        end
    end
    return pieces
end

-- --------------------------------------------------------------------- UI helpers
local function newFrame(name, parent)
    local ok, f = pcall(CreateFrame, "Frame", name, parent, "BasicFrameTemplateWithInset")
    if ok and f then return f, true end
    f = CreateFrame("Frame", name, parent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    if f.SetBackdrop then
        f:SetBackdrop({ bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
                        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
                        tile = true, tileSize = 32, edgeSize = 32,
                        insets = { left = 11, right = 12, top = 12, bottom = 11 } })
    end
    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -4, -4)
    return f, false
end

local function text(parent, font, layer)
    return parent:CreateFontString(nil, layer or "OVERLAY", font)
end

-- A simple pool, so switching chapters reuses textures instead of making new ones.
local function pool(create)
    local p = { items = {}, used = 0 }
    function p:get()
        self.used = self.used + 1
        local item = self.items[self.used]
        if not item then
            item = create()
            self.items[self.used] = item
        end
        item:Show()
        return item
    end
    function p:releaseAll()
        for i = 1, #self.items do self.items[i]:Hide() end
        self.used = 0
    end
    return p
end

local function playSound(name)
    local id = SOUNDKIT and SOUNDKIT[name]
    if id then pcall(PlaySound, id) end
end

-- --------------------------------------------------------------------- the window
local UI = {}
local selected   -- chapter shown in the picture
local anim = { t = 0, items = {} }

local function canvasTexture(layer, sub)
    local tex = UI.canvas:CreateTexture(nil, layer, nil, sub)
    return tex
end

local function resetTexture(tex, layer, sub)
    tex:ClearAllPoints()
    tex:SetDrawLayer(layer, sub or 0)
    tex:SetTexCoord(0, 1, 0, 1)
    tex:SetVertexColor(1, 1, 1, 1)
    tex:SetBlendMode("BLEND")
    if tex.SetDesaturated then tex:SetDesaturated(false) end
    tex:SetAlpha(1)
    return tex
end

local function place(tex, x, y, w, h)
    tex:SetPoint("TOPLEFT", UI.canvas, "TOPLEFT", x, -y)
    tex:SetSize(math.max(w, 0.01), math.max(h, 0.01))
end

local function outline(list, x, y, w, h, thick, r, g, b, a)
    local edges = { { x, y, w, thick }, { x, y + h - thick, w, thick },
                    { x, y, thick, h }, { x + w - thick, y, thick, h } }
    for _, e in ipairs(edges) do
        local t = resetTexture(UI.tex:get(), "OVERLAY", 2)
        t:SetColorTexture(r, g, b, a)
        place(t, e[1], e[2], e[3], e[4])
        if list then table.insert(list, t) end
    end
end

local renderList

-- The part of an art tile inside a rectangle of the layer (x0, y0)-(x1, y1), as a texture.
local function drawTile(tile, x0, y0, x1, y1, layer, scale)
    local ix0, ix1 = math.max(x0, tile.x), math.min(x1, tile.x + tile.w)
    local iy0, iy1 = math.max(y0, tile.y), math.min(y1, tile.y + tile.h)
    if ix1 <= ix0 or iy1 <= iy0 then return end
    local t = resetTexture(UI.tex:get(), layer, tile.sub)
    t:SetTexture(tile.file)
    t:SetTexCoord((ix0 - tile.x) / tile.fw, (ix1 - tile.x) / tile.fw,
                  (iy0 - tile.y) / tile.fh, (iy1 - tile.y) / tile.fh)
    place(t, ix0 * scale, iy0 * scale, (ix1 - ix0) * scale, (iy1 - iy0) * scale)
    return t
end

local function stepTooltip(btn)
    local ch, i = selected, btn.index
    local s = ch and ch.steps[i]
    if not s then return end
    GameTooltip:SetOwner(btn, "ANCHOR_CURSOR")
    GameTooltip:AddLine(s.n, 1, 1, 1)
    GameTooltip:AddLine(("Piece %d of %d  -  level %d"):format(i, #ch.steps, s.l), 0.75, 0.75, 0.75)
    if s.done then
        GameTooltip:AddLine("Done", 0.3, 1, 0.3)
    elseif i == ch.nextIndex then
        GameTooltip:AddLine("Next up", unpack(GOLD))
    else
        GameTooltip:AddLine("Not done yet", 0.6, 0.6, 0.6)
    end
    if s.o and s.o ~= "" then GameTooltip:AddLine(s.o, 0.7, 0.7, 0.7, true) end
    GameTooltip:Show()
    btn.hl:Show()
end

local function renderPicture()
    local ch = selected
    UI.tex:releaseAll()
    UI.hit:releaseAll()
    wipe(anim.items)
    anim.t = 0
    anim.pulse = nil
    anim.done = false
    if not ch then return end
    local done, total = progress(ch)

    -- the chapter's own map; a dungeon without a painting uses its zone's; last, the whole world's
    local art = mapArt(ch.map) or (ch.map2 and mapArt(ch.map2)) or mapArt(947)
    local aw, ah = art and art.w or 1002, art and art.h or 668
    local scale = math.min(CANVAS_W / aw, CANVAS_H / ah)
    local W, H = aw * scale, ah * scale
    UI.canvas:SetSize(W, H)

    -- the faded picture underneath
    if art then
        for _, tile in ipairs(art.tiles) do
            local t = drawTile(tile, 0, 0, aw, ah, "BACKGROUND", scale)
            if t then
                if t.SetDesaturated then t:SetDesaturated(true) end
                t:SetVertexColor(0.42, 0.38, 0.32)
            end
        end
    else
        local t = resetTexture(UI.tex:get(), "BACKGROUND", 1)
        t:SetColorTexture(0.16, 0.13, 0.09, 1)
        place(t, 0, 0, W, H)
    end

    local pieces = cutPieces(total, aw, ah)
    local fresh = {}
    for i, p in ipairs(pieces) do
        local s = ch.steps[i]
        local frags = {}
        if art then
            for _, tile in ipairs(art.tiles) do
                local t = drawTile(tile, p.x0, p.y0, p.x1, p.y1, "ARTWORK", scale)
                if t then table.insert(frags, t) end
            end
        else
            local t = resetTexture(UI.tex:get(), "ARTWORK", 1)
            local hue = (i - 1) / math.max(total, 1)
            t:SetColorTexture(0.45 + 0.4 * hue, 0.55 - 0.2 * hue, 0.35 + 0.3 * (1 - hue), 1)
            place(t, p.x0 * scale, p.y0 * scale, (p.x1 - p.x0) * scale, (p.y1 - p.y0) * scale)
            table.insert(frags, t)
        end

        local isNew = s.done and not CHAR.seen[seenKey(ch, s)]
        for _, t in ipairs(frags) do
            t:SetAlpha(s.done and not isNew and 1 or 0)
        end
        if isNew then
            local glow = resetTexture(UI.tex:get(), "OVERLAY", 1)
            glow:SetColorTexture(1, 0.85, 0.4, 1)
            glow:SetBlendMode("ADD")
            glow:SetAlpha(0)
            place(glow, p.x0 * scale, p.y0 * scale, (p.x1 - p.x0) * scale, (p.y1 - p.y0) * scale)
            table.insert(fresh, { key = seenKey(ch, s), frags = frags, glow = glow })
        end

        -- seams between pieces, like the weave of a cloth
        local seam = resetTexture(UI.tex:get(), "OVERLAY", 0)
        seam:SetColorTexture(0.85, 0.7, 0.35, s.done and 0.25 or 0.45)
        place(seam, p.x1 * scale - 0.5, p.y0 * scale, 1, (p.y1 - p.y0) * scale)
        local seam2 = resetTexture(UI.tex:get(), "OVERLAY", 0)
        seam2:SetColorTexture(0.85, 0.7, 0.35, s.done and 0.25 or 0.45)
        place(seam2, p.x0 * scale, p.y1 * scale - 0.5, (p.x1 - p.x0) * scale, 1)

        if i == ch.nextIndex then
            anim.pulse = {}
            outline(anim.pulse, p.x0 * scale, p.y0 * scale, (p.x1 - p.x0) * scale, (p.y1 - p.y0) * scale,
                    2, 1, 0.82, 0, 1)
        end

        local btn = UI.hit:get()
        btn.index = i
        btn:ClearAllPoints()
        btn:SetPoint("TOPLEFT", UI.canvas, "TOPLEFT", p.x0 * scale, -p.y0 * scale)
        btn:SetSize((p.x1 - p.x0) * scale, (p.y1 - p.y0) * scale)
        btn.hl:Hide()
    end

    -- a gold frame around the picture once the chapter is whole (shown after any reveal)
    UI.frameEdges = {}
    outline(UI.frameEdges, 0, 0, W, H, 3, 1, 0.82, 0.2, 1)
    local whole = done == total
    for _, t in ipairs(UI.frameEdges) do t:SetAlpha(whole and #fresh == 0 and 1 or 0) end
    UI.complete:SetShown(whole and #fresh == 0)

    -- weave in what's new since you last looked
    local gap = #fresh > 1 and math.min(0.45, 3 / #fresh) or 0
    for i, f in ipairs(fresh) do
        f.start = 0.3 + (i - 1) * gap
        table.insert(anim.items, f)
    end
    anim.whole = whole
    anim.many = #fresh > 4
end

local function onCanvasUpdate(_, elapsed)
    anim.t = anim.t + elapsed
    local pending = false
    for _, f in ipairs(anim.items) do
        if not f.finished then
            local p = (anim.t - f.start) / REVEAL_TIME
            if p > 0 then
                if not f.started then
                    f.started = true
                    if not anim.many or f == anim.items[1] then playSound("IG_QUEST_LIST_COMPLETE") end
                end
                local a = math.min(p, 1)
                for _, t in ipairs(f.frags) do t:SetAlpha(a) end
                f.glow:SetAlpha(p < 0.35 and p / 0.35 * 0.7 or math.max(0, 0.7 * (1 - (p - 0.35) / 0.65)))
                if p >= 1 then
                    f.finished = true
                    f.glow:SetAlpha(0)
                    CHAR.seen[f.key] = true
                end
            end
            if not f.finished then pending = true end
        end
    end
    if #anim.items > 0 and not pending and not anim.done then
        anim.done = true
        if anim.whole then
            for _, t in ipairs(UI.frameEdges) do t:SetAlpha(1) end
            UI.complete:Show()
            playSound("LEVELUP")
        end
    end
    if anim.pulse then
        local a = 0.55 + 0.45 * math.sin(anim.t * 3.5)
        for _, t in ipairs(anim.pulse) do t:SetAlpha(a) end
    end
end

local function renderDetails()
    local ch = selected
    if not ch then
        UI.title:SetText("No chapters for this character yet")
        UI.sub:SetText("")
        UI.next:SetText("")
        UI.obj:SetText("")
        return
    end
    local done, total = ch.done, #ch.steps
    UI.title:SetText(ch.title)
    local levels = ch.minLevel == ch.maxLevel and ("Level " .. ch.minLevel)
        or ("Levels " .. ch.minLevel .. "-" .. ch.maxLevel)
    UI.sub:SetText(("%s   |cffffffff%d of %d pieces woven|r"):format(levels, done, total))
    if done == total then
        UI.next:SetText("|cffffd100Chapter complete. The picture is whole.|r")
        UI.obj:SetText("")
    else
        local s = ch.nextStep
        UI.next:SetText(("Next: |cffffffff%s|r  (level %d)"):format(s.n, s.l))
        UI.obj:SetText(s.o or "")
    end
end

local function selectChapter(ch)
    selected = ch
    if ch then
        if type(CHAR.last) ~= "table" then CHAR.last = {} end
        CHAR.last[tab] = ch.key
    end
    renderPicture()
    renderDetails()
    renderList()
end

local VISIBLE_ROWS = math.floor((WINDOW_H - LIST_TOP - 14) / ROW_H)

function renderList()
    local totalSteps, doneSteps, whole = 0, 0, 0
    for _, ch in ipairs(chapters) do
        local d, t = progress(ch)
        totalSteps, doneSteps = totalSteps + t, doneSteps + d
        if d == t then whole = whole + 1 end
    end
    local what
    for _, t in ipairs(TABS) do
        if t.kind == tab then what = t.what end
        UI.tabs[t.kind].selected:SetShown(t.kind == tab)
    end
    UI.journey:SetText(("%s: |cffffffff%d of %d|r quests   |cffffffff%d of %d|r %s whole")
        :format(UI.tabs[tab].label, doneSteps, totalSteps, whole, #chapters, what))

    local visible = VISIBLE_ROWS
    UI.offset = math.max(0, math.min(UI.offset or 0, #chapters - visible))
    -- scroll bar: only when the list is longer than the window
    if #chapters > visible then
        local h = visible * ROW_H
        local thumb = math.max(24, h * visible / #chapters)
        UI.thumb:SetHeight(thumb)
        UI.thumb:SetPoint("TOP", UI.track, "TOP", 0, -(h - thumb) * UI.offset / (#chapters - visible))
        UI.track:Show()
    else
        UI.track:Hide()
    end
    for r = 1, visible do
        local row = UI.rows[r]
        if not row then
            row = CreateFrame("Button", nil, UI.frame)
            row:SetSize(LIST_W - 8, ROW_H - 2)
            row:SetPoint("TOPLEFT", UI.frame, "TOPLEFT", 14, -LIST_TOP - (r - 1) * ROW_H)
            row.bg = row:CreateTexture(nil, "BACKGROUND")
            row.bg:SetAllPoints()
            row.bg:SetColorTexture(1, 0.82, 0, 0.18)
            row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
            row.name = text(row, "GameFontNormal")
            row.name:SetPoint("TOPLEFT", 6, -3)
            row.name:SetPoint("RIGHT", -40, 0)
            row.name:SetJustifyH("LEFT")
            row.name:SetWordWrap(false)
            row.count = text(row, "GameFontHighlightSmall")
            row.count:SetPoint("TOPRIGHT", -6, -4)
            row.bar = CreateFrame("StatusBar", nil, row)
            row.bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
            row.bar:SetPoint("BOTTOMLEFT", 6, 4)
            row.bar:SetPoint("BOTTOMRIGHT", -6, 4)
            row.bar:SetHeight(5)
            row.bar.bg = row.bar:CreateTexture(nil, "BACKGROUND")
            row.bar.bg:SetAllPoints()
            row.bar.bg:SetColorTexture(0, 0, 0, 0.5)
            row:SetScript("OnClick", function(self) selectChapter(self.chapter) end)
            UI.rows[r] = row
        end
        local ch = chapters[r + UI.offset]
        row.chapter = ch
        if ch then
            local whole = ch.done == #ch.steps
            row.name:SetText(ch.title)
            row.name:SetTextColor(whole and 1 or 0.9, whole and 0.82 or 0.9, whole and 0 or 0.9)
            row.count:SetText(whole and "|cffffd100Whole|r" or (ch.done .. "/" .. #ch.steps))
            row.bar:SetMinMaxValues(0, #ch.steps)
            row.bar:SetValue(ch.done)
            row.bar:SetStatusBarColor(whole and 1 or 0.85, whole and 0.82 or 0.65, whole and 0 or 0.3)
            row.bg:SetShown(ch == selected)
            row:Show()
        else
            row:Hide()
        end
    end
end

local function bestChapter()
    local last = CHAR.last and CHAR.last[tab]
    if last then
        for _, ch in ipairs(chapters) do if ch.key == last then return ch end end
    end
    local level = UnitLevel("player") or 1
    local first
    for _, ch in ipairs(chapters) do
        progress(ch)
        if ch.done < #ch.steps then
            first = first or ch
            if ch.minLevel <= level and ch.maxLevel >= level then return ch end
        end
    end
    return first or chapters[1]
end

local function createUI()
    local f, templated = newFrame("TapestryFrame", UIParent)
    UI.frame = f
    f:SetSize(WINDOW_W, WINDOW_H)
    f:SetPoint("CENTER")
    f:SetFrameStrata("HIGH")
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:Hide()
    table.insert(UISpecialFrames, "TapestryFrame")

    local title = templated and (f.TitleText or f.title) or nil
    if not title then
        title = text(f, "GameFontNormal")
        title:SetPoint("TOP", 0, templated and -5 or -16)
    end
    title:SetText("Tapestry")

    UI.journey = text(f, "GameFontNormal")
    UI.journey:SetPoint("TOPLEFT", 16, -34)

    -- tabs above the list
    UI.tabs = {}
    local tabW = math.floor((LIST_W - 8) / #TABS)
    for i, t in ipairs(TABS) do
        local b = CreateFrame("Button", nil, f)
        b:SetSize(tabW - 4, 24)
        b:SetPoint("TOPLEFT", f, "TOPLEFT", 14 + (i - 1) * tabW, -58)
        local bg = b:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(0.2, 0.16, 0.08, 0.8)
        b.selected = b:CreateTexture(nil, "BORDER")
        b.selected:SetAllPoints()
        b.selected:SetColorTexture(0.75, 0.55, 0.15, 0.55)
        b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        local label = text(b, "GameFontNormal")
        label:SetPoint("CENTER")
        label:SetText(t.label)
        b.label = t.label
        b:SetScript("OnClick", function()
            tab = t.kind
            chapters = lists[tab]
            UI.offset = 0
            selectChapter(bestChapter())
            playSound("IG_CHARACTER_INFO_TAB")
        end)
        UI.tabs[t.kind] = b
    end

    UI.track = CreateFrame("Frame", nil, f)
    UI.track:SetPoint("TOPLEFT", f, "TOPLEFT", 14 + LIST_W - 6, -LIST_TOP)
    UI.track:SetSize(4, VISIBLE_ROWS * ROW_H - 2)
    local trackBg = UI.track:CreateTexture(nil, "BACKGROUND")
    trackBg:SetAllPoints()
    trackBg:SetColorTexture(0, 0, 0, 0.5)
    UI.thumb = UI.track:CreateTexture(nil, "ARTWORK")
    UI.thumb:SetWidth(4)
    UI.thumb:SetColorTexture(0.85, 0.65, 0.3, 0.9)

    UI.rows = {}
    f:EnableMouseWheel(true)
    f:SetScript("OnMouseWheel", function(_, delta)
        UI.offset = (UI.offset or 0) - delta
        renderList()
    end)

    -- picture area
    local area = CreateFrame("Frame", nil, f)
    area:SetSize(CANVAS_W, CANVAS_H)
    area:SetPoint("TOPLEFT", f, "TOPLEFT", LIST_W + 24, -58)
    local back = area:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints()
    back:SetColorTexture(0, 0, 0, 0.55)

    UI.canvas = CreateFrame("Frame", nil, area)
    UI.canvas:SetPoint("CENTER")
    UI.canvas:SetSize(CANVAS_W, CANVAS_H)
    UI.canvas:SetScript("OnUpdate", onCanvasUpdate)
    UI.tex = pool(function() return UI.canvas:CreateTexture() end)
    UI.hit = pool(function()
        local b = CreateFrame("Button", nil, UI.canvas)
        b:SetFrameLevel(UI.canvas:GetFrameLevel() + 2)
        b.hl = b:CreateTexture(nil, "HIGHLIGHT")
        b.hl:SetAllPoints()
        b.hl:SetColorTexture(1, 1, 1, 0.12)
        b:SetScript("OnEnter", stepTooltip)
        b:SetScript("OnLeave", function(self) GameTooltip:Hide() self.hl:Hide() end)
        return b
    end)

    UI.complete = CreateFrame("Frame", nil, UI.canvas)
    UI.complete:SetFrameLevel(UI.canvas:GetFrameLevel() + 5)
    UI.complete:SetSize(260, 40)
    UI.complete:SetPoint("BOTTOM", UI.canvas, "BOTTOM", 0, 10)
    local cb = UI.complete:CreateTexture(nil, "BACKGROUND")
    cb:SetAllPoints()
    cb:SetColorTexture(0, 0, 0, 0.7)
    local ct = text(UI.complete, "GameFontNormalLarge")
    ct:SetPoint("CENTER")
    ct:SetText("Chapter complete")
    UI.complete:Hide()

    UI.title = text(f, "GameFontNormalLarge")
    UI.title:SetPoint("TOPLEFT", area, "BOTTOMLEFT", 2, -10)
    UI.sub = text(f, "GameFontNormal")
    UI.sub:SetPoint("TOPLEFT", UI.title, "BOTTOMLEFT", 0, -4)
    UI.next = text(f, "GameFontNormal")
    UI.next:SetPoint("TOPLEFT", UI.sub, "BOTTOMLEFT", 0, -10)
    UI.next:SetWidth(CANVAS_W)
    UI.next:SetJustifyH("LEFT")
    UI.obj = text(f, "GameFontHighlightSmall")
    UI.obj:SetPoint("TOPLEFT", UI.next, "BOTTOMLEFT", 0, -4)
    UI.obj:SetWidth(CANVAS_W)
    UI.obj:SetJustifyH("LEFT")
    UI.obj:SetTextColor(0.75, 0.75, 0.75)

    f:SetScript("OnShow", function()
        refreshCompletedList()
        selectChapter(selected or bestChapter())
        playSound("IG_SPELLBOOK_OPEN")
    end)
    f:SetScript("OnHide", function() playSound("IG_SPELLBOOK_CLOSE") end)
end

local function toggle(ch)
    if not UI.frame then createUI() end
    if ch then
        tab, chapters, selected = ch.kind, lists[ch.kind], ch
        for i, c in ipairs(chapters) do
            if c == ch then UI.offset = math.max(0, i - VISIBLE_ROWS) end
        end
        if UI.frame:IsShown() then selectChapter(ch) else UI.frame:Show() end
        return
    end
    UI.frame:SetShown(not UI.frame:IsShown())
end

-- --------------------------------------------------------------------- toast after a turn-in
local toast
local function showToast(list)
    local ch = list[1]
    if not toast then
        toast = CreateFrame("Button", "TapestryToast", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
        toast:SetSize(320, 72)
        toast:SetPoint("TOP", 0, -150)
        toast:SetFrameStrata("DIALOG")
        if toast.SetBackdrop then
            toast:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
                                edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                                tile = true, tileSize = 16, edgeSize = 16,
                                insets = { left = 4, right = 4, top = 4, bottom = 4 } })
            toast:SetBackdropColor(0.08, 0.06, 0.03, 0.92)
            toast:SetBackdropBorderColor(1, 0.82, 0.2)
        end
        toast.icon = toast:CreateTexture(nil, "ARTWORK")
        toast.icon:SetSize(38, 38)
        toast.icon:SetPoint("LEFT", 10, 0)
        toast.icon:SetTexture("Interface\\Icons\\INV_Misc_Map_01")
        toast.title = text(toast, "GameFontNormal")
        toast.title:SetPoint("TOPLEFT", toast.icon, "TOPRIGHT", 8, -2)
        toast.title:SetPoint("RIGHT", -10, 0)
        toast.title:SetJustifyH("LEFT")
        toast.line = text(toast, "GameFontHighlightSmall")
        toast.line:SetPoint("TOPLEFT", toast.title, "BOTTOMLEFT", 0, -4)
        toast.bar = CreateFrame("StatusBar", nil, toast)
        toast.bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
        toast.bar:SetStatusBarColor(1, 0.75, 0.2)
        toast.extra = text(toast, "GameFontDisableSmall")
        toast.extra:SetPoint("TOPLEFT", toast.line, "BOTTOMLEFT", 0, -3)
        toast.extra:SetPoint("RIGHT", -10, 0)
        toast.extra:SetJustifyH("LEFT")
        toast.extra:SetWordWrap(false)
        toast.bar:SetPoint("BOTTOMLEFT", toast.icon, "BOTTOMRIGHT", 8, -6)
        toast.bar:SetPoint("RIGHT", -12, 0)
        toast.bar:SetHeight(5)
        toast:SetScript("OnClick", function(self) self:Hide() toggle(self.chapter) end)
        toast:SetScript("OnUpdate", function(self, elapsed)
            self.left = self.left - elapsed
            if self.left <= 0 then self:Hide()
            elseif self.left < 1 then self:SetAlpha(self.left) end
        end)
    end
    local done, total = progress(ch)
    toast.chapter = ch
    toast.title:SetText(ch.title)
    toast.line:SetText(done == total and "|cffffd100The picture is whole!|r  Click to see it."
        or ("A new piece is woven: %d of %d.  Click to see it."):format(done, total))
    local others = {}
    for i = 2, #list do
        local d, t = progress(list[i])
        table.insert(others, ("%s %d/%d"):format(list[i].title, d, t))
    end
    toast.extra:SetText(table.concat(others, "   "))
    toast.bar:SetMinMaxValues(0, total)
    toast.bar:SetValue(done)
    toast.left = 7
    toast:SetAlpha(1)
    toast:Show()
end

-- --------------------------------------------------------------------- minimap button
local function minimapButton()
    local b = CreateFrame("Button", "TapestryMinimapButton", Minimap)
    b:SetSize(31, 31)
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(8)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:RegisterForDrag("LeftButton")
    b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    local icon = b:CreateTexture(nil, "BACKGROUND")
    icon:SetSize(20, 20)
    icon:SetPoint("CENTER", 0, 1)
    icon:SetTexture("Interface\\Icons\\INV_Misc_Map_01")
    local border = b:CreateTexture(nil, "OVERLAY")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

    local function position()
        local a = math.rad(DB.minimap.angle)
        b:ClearAllPoints()
        b:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * 80, math.sin(a) * 80)
    end
    b:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local cx, cy = GetCursorPosition()
            local s = Minimap:GetEffectiveScale()
            DB.minimap.angle = math.deg(math.atan2(cy / s - my, cx / s - mx))
            position()
        end)
    end)
    b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    b:SetScript("OnClick", function() toggle() end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("Tapestry")
        GameTooltip:AddLine("Click to see your story chapters.", 1, 1, 1)
        GameTooltip:AddLine("Drag to move this button.", 0.7, 0.7, 0.7)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    position()
    b:SetShown(not DB.minimap.hide)
    return b
end

-- --------------------------------------------------------------------- events
local mmButton
local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("QUEST_TURNED_IN")
events:SetScript("OnEvent", function(self, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 ~= ADDON then return end
        TapestryDB = TapestryDB or {}
        DB = TapestryDB
        DB.chars = DB.chars or {}
        DB.minimap = DB.minimap or { angle = 200, hide = false }
        self:UnregisterEvent("ADDON_LOADED")

    elseif event == "PLAYER_LOGIN" then
        local key = UnitName("player") .. "-" .. (GetRealmName() or "")
        DB.chars[key] = DB.chars[key] or {}
        CHAR = DB.chars[key]
        CHAR.seen = CHAR.seen or {}
        local raceID = select(3, UnitRace("player"))
        raceBit = raceID and 2 ^ (raceID - 1) or 0
        local classID = select(3, UnitClass("player"))
        classBit = classID and 2 ^ (classID - 1) or 0
        refreshCompletedList()
        buildChapters()
        mmButton = minimapButton()

    elseif event == "QUEST_TURNED_IN" then
        local id = arg1
        if not CHAR or not id then return end
        justDone[id] = true
        local list = byQuest[id]
        if not list then return end
        local parts = {}
        for _, ch in ipairs(list) do
            local done, total = progress(ch)
            table.insert(parts, done == total and ("|cffffd100%s|r is whole!"):format(ch.title)
                or ("|cffffd100%s|r %d/%d"):format(ch.title, done, total))
        end
        say("a new piece is woven: " .. table.concat(parts, ", ") .. ". /tapestry to see it.")
        showToast(list)
        if UI.frame and UI.frame:IsShown() then
            local shown = false
            for _, ch in ipairs(list) do if ch == selected then shown = true end end
            if shown then selectChapter(selected) else renderList() end
        end
    end
end)

SLASH_TAPESTRY1 = "/tapestry"
SlashCmdList.TAPESTRY = function(msg)
    msg = (msg or ""):lower():match("^%s*(.-)%s*$")
    if msg == "minimap" then
        DB.minimap.hide = not DB.minimap.hide
        if mmButton then mmButton:SetShown(not DB.minimap.hide) end
        say(DB.minimap.hide and "minimap button hidden (/tapestry minimap shows it again)"
            or "minimap button shown")
    elseif msg == "replay" then
        wipe(CHAR.seen)
        say("every finished piece will weave in again the next time you look at a chapter")
        if UI.frame and UI.frame:IsShown() then selectChapter(selected) end
    elseif msg == "help" then
        say("/tapestry opens the window. /tapestry minimap hides or shows the minimap button. "
            .. "/tapestry replay plays the weave animation again.")
    else
        toggle()
    end
end
