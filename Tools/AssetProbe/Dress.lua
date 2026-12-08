-- /probe dress (M0b): the Hub's player model (hub-and-story.md, "For the M0b probe").
-- Two questions:
--   1. Does a dressed model (the dressing room's "try on") load Classic set appearances
--      in Forever? Round 2 of this page: Dungeon Set 2 plus controls (see SETS).
--   2. Can the model play sleep and stand animations for the waking screens (D66)?
-- The model is your own character; try-on swaps the gear shown, not your real gear.
-- Item data may need a moment to arrive from the server; if a set looks half-dressed,
-- press Reapply once before judging it. The info line shows how many of the set's
-- items the client knows by name, which also catches a wrong item ID.
-- Results: AssetProbeDB.review.dress = {
--   api = { setUnit, tryOn, undress, setAnimation },
--   sets = { [key] = { verdict = "loaded" | "partial" | "failed", known = n, names = { ... },
--                      tried = n, errors = n } },
--   anims = { sleep = id, wake = id, jolt = id, stand = id } }

local ADDON, ns = ...

-- Sets to try on, 8 pieces each (head, shoulder, chest, wrist, waist, hands, legs, feet).
-- Round 1 tried T1 and T2: Undress() stripped the model and TryOn() added nothing. Forever's
-- public ItemSparse table has no rows for T0, T1 or T2 (their raid tier isn't open yet), though
-- their appearances exist. Dungeon Set 2 (T0.5) has both, so it's the first row now; the second
-- row holds controls: your own equipped items by link (does TryOn work at all?), the 2269xx copy
-- of Sorcerer's, one T0.5 chest over your own gear, and T1/T2 Mage for comparison.
local SETS = {
  { key = "mage05",    label = "T0.5 Mage",    name = "Sorcerer's",    items = { 22065, 22068, 22069, 22063, 22062, 22066, 22067, 22064 } },
  { key = "warrior05", label = "T0.5 Warrior", name = "Heroism",       items = { 21999, 22001, 21997, 21996, 21994, 21998, 22000, 21995 } },
  { key = "rogue05",   label = "T0.5 Rogue",   name = "Darkmantle",    items = { 22005, 22008, 22009, 22004, 22002, 22006, 22007, 22003 } },
  { key = "hunter05",  label = "T0.5 Hunter",  name = "Beastmaster's", items = { 22013, 22016, 22060, 22011, 22010, 22015, 22017, 22061 } },
  { key = "warlock05", label = "T0.5 Warlock", name = "Deathmist",     items = { 22074, 22073, 22075, 22071, 22070, 22077, 22072, 22076 } },
  { key = "own",       label = "Own (links)",  name = "your equipped items, by link", own = true },
  { key = "mage05alt", label = "T0.5 Mage alt", name = "Sorcerer's (2269xx)", items = { 226941, 226939, 226944, 226937, 226938, 226942, 226940, 226943 } },
  { key = "chest05",   label = "1 chest, no strip", name = "Sorcerer's Robes over your gear", items = { 22069 }, keepGear = true },
  { key = "mage1",     label = "T1 Mage",      name = "Arcanist",      items = { 16795, 16797, 16798, 16799, 16802, 16801, 16796, 16800 } },
  { key = "mage2",     label = "T2 Mage",      name = "Netherwind",    items = { 16914, 16917, 16916, 16918, 16818, 16913, 16915, 16912 } },
}

-- Animation IDs to try first (AnimationData). The stepper reaches any other ID.
local PRESETS = {
  { label = "Stand 0",      id = 0 },
  { label = "Rise 7",       id = 7 },
  { label = "SleepDown 99", id = 99 },
  { label = "Sleep 100",    id = 100 },
  { label = "SleepUp 101",  id = 101 },
  { label = "SitGround 97", id = 97 },
}
-- What each saved animation is for on the waking screens (D66).
local ROLES = {
  { key = "sleep", label = "Sleep" },  -- lying asleep at the Gate
  { key = "wake",  label = "Wake" },   -- a calm wake (victory)
  { key = "jolt",  label = "Jolt" },   -- a sudden wake (death)
  { key = "stand", label = "Stand" },  -- standing idle afterwards
}

local panel, model, current, anim = nil, nil, nil, 0

local function itemName(id)
  local name = GetItemInfo(id)
  return name
end

-- The links (or "item:ID" strings) a set tries on.
local function setLinks(set)
  local links = {}
  if set.own then
    for slot = 1, 19 do
      local link = GetInventoryItemLink and GetInventoryItemLink("player", slot)
      if link then links[#links + 1] = link end
    end
  else
    for _, id in ipairs(set.items) do links[#links + 1] = "item:" .. id end
  end
  return links
end

local function requestItems(set)
  for _, id in ipairs(set.items or {}) do
    if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id)
    else pcall(GetItemInfo, id) end
  end
end

local function dressIn(set)
  current = set
  -- Save the entry first, so a later error still leaves a record of the attempt.
  local review = ns.Review("dress")
  review.sets = review.sets or {}
  local entry = review.sets[set.key] or {}
  review.sets[set.key] = entry
  requestItems(set)
  pcall(model.SetUnit, model, "player")
  if model.Undress and not set.keepGear then pcall(model.Undress, model) end
  local links, errors = setLinks(set), 0
  for _, link in ipairs(links) do
    if not pcall(model.TryOn, model, link) then errors = errors + 1 end
  end
  local known, names = 0, {}
  for i, id in ipairs(set.items or {}) do
    local ok, name = pcall(GetItemInfo, id)
    name = ok and name or nil
    if name then known = known + 1 end
    names[i] = name or ("?" .. id)
  end
  entry.known, entry.names, entry.tried, entry.errors = known, names, #links, errors
  local knownText = set.own and ("%d equipped items by link"):format(#links)
    or ("%d of %d items known by name"):format(known, #set.items)
  panel.info:SetText(("%s (%s): %s%s%s. Mark it below.")
    :format(set.label, set.name, knownText, errors > 0 and (", " .. errors .. " TryOn errors") or "",
      entry.verdict and (", saved: " .. entry.verdict) or ""))
end

local function playAnim(id)
  anim = math.max(0, id)
  local ok = pcall(model.SetAnimation, model, anim)
  panel.anim:SetText(("Animation %d%s"):format(anim, ok and "" or " (SetAnimation failed)"))
end

local function build()
  panel = ns.MakePanel("AssetProbeDress", 640, 470, "Dressed model and animations")
  model = CreateFrame("DressUpModel", nil, panel)
  model:SetSize(260, 330)
  model:SetPoint("TOPLEFT", 12, -100)
  local bg = model:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  bg:SetColorTexture(0.12, 0.12, 0.16, 1)

  local review = ns.Review("dress")
  review.api = {
    setUnit = model.SetUnit ~= nil, tryOn = model.TryOn ~= nil,
    undress = model.Undress ~= nil, setAnimation = model.SetAnimation ~= nil,
  }

  -- Set buttons: T0.5 on the top row, the controls below.
  for i, set in ipairs(SETS) do
    local b = ns.Button(panel, set.label, 118, function() dressIn(set) end)
    local col, row = (i - 1) % 5, math.floor((i - 1) / 5)
    b:SetPoint("TOPLEFT", 12 + col * 122, -36 - row * 26)
  end

  -- Verdict for the set on show.
  local x0 = 290
  local q = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  q:SetPoint("TOPLEFT", x0, -104)
  q:SetText("This set's appearance:")
  local prev
  for _, v in ipairs({ { "Loaded", "loaded" }, { "Partial", "partial" }, { "Failed", "failed" } }) do
    local b = ns.Button(panel, v[1], 80, function()
      if not current then return end
      local sets = ns.Review("dress").sets
      sets[current.key] = sets[current.key] or {}
      sets[current.key].verdict = v[2]
      dressIn(current)
    end)
    if prev then b:SetPoint("LEFT", prev, "RIGHT", 4, 0) else b:SetPoint("TOPLEFT", x0, -124) end
    prev = b
  end
  local again = ns.Button(panel, "Reapply", 80, function() if current then dressIn(current) end end)
  again:SetPoint("TOPLEFT", x0, -152)
  local plain = ns.Button(panel, "Own gear", 80, function() current = nil; model:SetUnit("player") end)
  plain:SetPoint("LEFT", again, "RIGHT", 4, 0)

  -- Animation stepper and presets.
  panel.anim = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  panel.anim:SetPoint("TOPLEFT", x0, -196)
  panel.anim:SetText("Animation 0")
  local minus = ns.Button(panel, "-", 30, function() playAnim(anim - 1) end)
  minus:SetPoint("TOPLEFT", x0, -216)
  local plus = ns.Button(panel, "+", 30, function() playAnim(anim + 1) end)
  plus:SetPoint("LEFT", minus, "RIGHT", 4, 0)
  local box = CreateFrame("EditBox", nil, panel, "InputBoxTemplate")
  box:SetSize(50, 20)
  box:SetPoint("LEFT", plus, "RIGHT", 10, 0)
  box:SetAutoFocus(false)
  box:SetNumeric(true)
  box:SetScript("OnEnterPressed", function(self) playAnim(tonumber(self:GetText()) or 0); self:ClearFocus() end)
  for i, p in ipairs(PRESETS) do
    local b = ns.Button(panel, p.label, 106, function() playAnim(p.id) end)
    local col, row = (i - 1) % 3, math.floor((i - 1) / 3)
    b:SetPoint("TOPLEFT", x0 + col * 110, -244 - row * 26)
  end

  -- Save the animation on show for one of the waking-screen roles.
  local s = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  s:SetPoint("TOPLEFT", x0, -310)
  s:SetText("Save the current animation as:")
  prev = nil
  for _, r in ipairs(ROLES) do
    local b = ns.Button(panel, r.label, 74, function()
      local d = ns.Review("dress")
      d.anims = d.anims or {}
      d.anims[r.key] = anim
      ns.Print(("dress: saved animation %d as '%s'."):format(anim, r.key))
    end)
    if prev then b:SetPoint("LEFT", prev, "RIGHT", 4, 0) else b:SetPoint("TOPLEFT", x0, -330) end
    prev = b
  end
  local none = ns.Button(panel, "No animation works", 160, function()
    local d = ns.Review("dress")
    d.anims = { none = true }
    ns.Print("dress: saved 'no animation works' (the waking screens fall back to a fade).")
  end)
  none:SetPoint("TOPLEFT", x0, -362)

  panel.info:SetWidth(600)
end

ns.commands.dress = function()
  if not panel then build() end
  panel:Show()
  model:SetUnit("player")
  for _, set in ipairs(SETS) do requestItems(set) end -- start fetching every item now
  panel.info:SetText("Pick a set. If it looks half-dressed, press Reapply before judging.")
end
