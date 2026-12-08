-- /probe dress (M0b): the Hub's player model (hub-and-story.md, "For the M0b probe").
-- Two questions:
--   1. Does a dressed model (the dressing room's "try on") load Classic set appearances
--      in Forever? Ten sets: tier 1 and tier 2 for each launch spec's class.
--   2. Can the model play sleep and stand animations for the waking screens (D66)?
-- The model is your own character; try-on swaps the gear shown, not your real gear.
-- Item data may need a moment to arrive from the server; if a set looks half-dressed,
-- press Reapply once before judging it. The info line shows how many of the set's
-- items the client knows by name, which also catches a wrong item ID.
-- Results: AssetProbeDB.review.dress = {
--   api = { setUnit, tryOn, undress, setAnimation },
--   sets = { [key] = { verdict = "loaded" | "partial" | "failed", known = n, names = { ... } } },
--   anims = { sleep = id, wake = id, jolt = id, stand = id } }

local ADDON, ns = ...

-- Classic tier sets, 8 pieces each (head, shoulder, chest, wrist, waist, hands, legs, feet).
local SETS = {
  { key = "mage1",    label = "T1 Mage",    name = "Arcanist",      items = { 16795, 16797, 16798, 16799, 16802, 16801, 16796, 16800 } },
  { key = "warrior1", label = "T1 Warrior", name = "Might",         items = { 16866, 16868, 16865, 16861, 16864, 16863, 16867, 16862 } },
  { key = "rogue1",   label = "T1 Rogue",   name = "Nightslayer",   items = { 16821, 16823, 16820, 16825, 16827, 16826, 16822, 16824 } },
  { key = "hunter1",  label = "T1 Hunter",  name = "Giantstalker",  items = { 16846, 16848, 16845, 16850, 16851, 16852, 16847, 16849 } },
  { key = "warlock1", label = "T1 Warlock", name = "Felheart",      items = { 16808, 16807, 16809, 16804, 16806, 16805, 16810, 16803 } },
  { key = "mage2",    label = "T2 Mage",    name = "Netherwind",    items = { 16914, 16917, 16916, 16918, 16818, 16913, 16915, 16912 } },
  { key = "warrior2", label = "T2 Warrior", name = "Wrath",         items = { 16963, 16961, 16966, 16959, 16960, 16964, 16962, 16965 } },
  { key = "rogue2",   label = "T2 Rogue",   name = "Bloodfang",     items = { 16908, 16832, 16905, 16911, 16910, 16907, 16909, 16906 } },
  { key = "hunter2",  label = "T2 Hunter",  name = "Dragonstalker", items = { 16939, 16937, 16942, 16935, 16936, 16940, 16938, 16941 } },
  { key = "warlock2", label = "T2 Warlock", name = "Nemesis",       items = { 16929, 16932, 16931, 16934, 16933, 16928, 16930, 16927 } },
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

local function requestItems(set)
  for _, id in ipairs(set.items) do
    if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id)
    else GetItemInfo(id) end
  end
end

local function dressIn(set)
  current = set
  requestItems(set)
  model:SetUnit("player")
  if model.Undress then model:Undress() end
  for _, id in ipairs(set.items) do pcall(model.TryOn, model, "item:" .. id) end
  local known, names = 0, {}
  for i, id in ipairs(set.items) do
    local name = itemName(id)
    if name then known = known + 1 end
    names[i] = name or ("?" .. id)
  end
  local review = ns.Review("dress")
  review.sets = review.sets or {}
  local entry = review.sets[set.key] or {}
  entry.known, entry.names = known, names
  review.sets[set.key] = entry
  panel.info:SetText(("%s (%s): %d of 8 items known by name%s. Mark it below.")
    :format(set.label, set.name, known, entry.verdict and (", saved: " .. entry.verdict) or ""))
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

  -- Set buttons: tier 1 on the top row, tier 2 below.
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
