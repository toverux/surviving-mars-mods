-- A trade pad's export, import and Export Amount, run four times (tools/game.sh smoke).
--   1  places the sites and a built pad.
--   2  picks through the site's picker, as a player does, and compares the site's rows, prices,
--      slider and picker with the built pad's own, with and without the Black Market Trading law.
--      A choice the law alone allows reads as unset without it, and is back with it unless the
--      other side was set to a resource it does not go with; a pair one of the two pickers offers
--      stands. A Ctrl+click sets a resource on every site whose picker offers it, the amounts
--      staying. A stored value a pad does not take reads as unset. Then completes a site holding
--      choices of the repealed law.
--   3  the pad has none of them. Under the law, left on until the next run, completes a site with a
--      pair no picker offers, and one with a pair for the black market.
--   4  the first pad has its import left unset, the second holds the pair, and its copy's site too.
-- The fixture's rivals are drawn at random, and what each buys with them: all buy RARE meanwhile,
-- which no mod of the test game adds to what a pad always trades (Extra Exports adds Rare Metals).

local M = WhenBuilt

local LAW = "Policy_BlackMarketTrading"
local RARE, FUNDING = "Fuel", "Funding"
local EXPORT, IMPORT = 1, 2

local failures = {}
local function Expect(ok, text)
  if not ok then
    failures[#failures + 1] = text
  end
end

local function Result(text)
  return (#failures == 0 and "PASS " or "FAIL ")
    .. text
    .. (#failures > 0 and "\n" .. table.concat(failures, "\n") or "")
end

local state = rawget(_G, "WhenBuiltTrade")

local function Law(on)
  ActiveLaws[LAW] = on and LawDefs[LAW] or nil
end

-- The export, import and amount of a site's future pad, or of a built pad, as one text.
local function Trade(obj)
  local pad = IsKindOf(obj, "ConstructionSite") and M.View(obj) or obj

  return string.format(
    "%s > %s, %d",
    tostring(pad.export_resource),
    tostring(pad.import_resource),
    pad.TradeAmount // const.ResourceScale
  )
end

local function ExpectTrade(what, obj, want)
  local got = Trade(obj)

  Expect(got == want, what .. ": " .. got .. ", want " .. want)
end

local function Place(x)
  return PlaceConstructionSite(UICity, "TradePad", point(x, 470000), 0)
end

if not state then
  Expect(next(RivalAIs or empty_table), "the fixture has no rival")
  Expect(not table.find(TradePad.trade_resources, RARE), "a pad always trades " .. RARE)
  Expect(not ActiveLaws[LAW], "the Black Market Trading law is active in the fixture")

  local bought = {}
  for rival in pairs(RivalAIs or empty_table) do
    bought[rival] = MissionSponsors[rival].black_market_resource
  end

  rawset(_G, "WhenBuiltTrade", {
    run = 2,
    a = Place(150000),
    b = Place(220000),
    c = Place(290000),
    pad = Place(360000):Complete(true),
    bought = bought,
  })
  return Result("trade: placed")
end

-- The texts and looks of the trade sections shown in window, by their rollovers, top to bottom.
local SECTIONS = {
  [771072658397] = "prices",
  [170747035825] = "export",
  [604691162884] = "import",
  [988022647874] = "amount",
}

local function ReadRows(window)
  local shown = {}

  local function Texts(win, getters)
    local texts = {}
    for _, getter in ipairs(getters) do
      texts[#texts + 1] = TTranslate(win[getter](win) or "", win.context)
    end
    return table.concat(texts, " | ")
  end

  local function walk(win)
    local name = win.GetRolloverText and SECTIONS[TGetID(win:GetRolloverText() or "") or 0]

    if name and win:GetVisible() then
      shown[#shown + 1] = name
        .. ": "
        .. win.class
        .. " "
        .. win.idIcon:GetImage()
        .. " "
        .. Texts(win, {
          "GetTitle",
          "GetTitleRight",
          "GetRolloverTitle",
          "GetRolloverText",
          "GetRolloverHint",
          "GetRolloverHintGamepad",
        })

      for _, line in ipairs(GetChildrenOfKind(win, "InfopanelTextValue")) do
        shown[#shown + 1] = TTranslate(line.idLeftText:GetText(), line.idLeftText.context)
          .. " "
          .. TTranslate(line.idRightText:GetText(), line.idRightText.context)
      end

      local slider = GetFirstChildOfKind(win.idContent, "InfopanelSlider")
      if slider then
        shown[#shown + 1] = string.format(
          "slider %d in %d-%d by %d",
          slider.Scroll,
          slider.Min,
          slider.Max,
          slider.StepSize
        )
      end
    end
    for _, child in ipairs(win) do
      walk(child)
    end
  end
  walk(window)

  return shown
end

-- What obj's picker idx offers: its items, by the resource each picks, and their texts.
local function Items(obj, idx)
  local list = XWindow:new({}, terminal.desktop)
  local items, texts = {}, {}

  for _, item in ipairs(obj:GetInfopanelSelectorItems({ object = obj, idx = idx }, list)) do
    items[item.name] = item.action
    texts[#texts + 1] = table.concat({
      item.name,
      item.icon,
      TTranslate(item.display_name or "", obj),
      TTranslate(item.description or "", obj),
      TTranslate(item.hint or "", obj),
      TTranslate(item.gamepad_hint or "", obj),
    }, " | ")
  end
  list:delete()

  return items, texts
end

-- Picks a resource, "" for None, on the site's picker, for all with the gamepad's X. Always as a
-- gamepad does: a mouse's pick reads the keyboard's Ctrl, which the player may be holding.
local function Pick(site, idx, res, all)
  local action = Items(site, idx)[res]

  Expect(action, "picker " .. idx .. " offers no " .. res .. " beside " .. Trade(site))
  if action then
    action({ object = site, idx = idx }, all and -1 or 1, true)
  end
end

local function Compare(what, got, want)
  Expect(#got == #want, what .. ": " .. #got .. " lines, want " .. #want)
  for i = 1, Min(#got, #want) do
    if got[i] ~= want[i] then
      Expect(false, what .. ": " .. got[i] .. "\n  want " .. want[i])
      return -- One each: the bridge cuts a long reply.
    end
  end
end

-- Sets the same on the site, by its picker, and on the built pad, and compares what both show.
local function CompareWithPad(site, export, import, amount)
  local pad = state.pad

  pad.export_resource, pad.import_resource, pad.TradeAmount = export, import, amount
  M.Params(site).TradeAmount = amount
  for _, idx in ipairs { EXPORT, IMPORT } do
    site:SetTradeOfferResource(idx, false)
  end
  Pick(site, IMPORT, import or "")
  Pick(site, EXPORT, export or "")

  local what = Trade(pad) .. (ActiveLaws[LAW] and " under the law" or "")
  ExpectTrade("picked on the site", site, Trade(pad))

  local window = WhenBuiltPanel.Open(site)
  local panel = XTemplateSpawn(pad:GetInfopanelTemplate(), terminal.desktop, pad)

  panel:Open()

  local got, want = ReadRows(window), ReadRows(panel)

  window:delete()
  panel:delete()

  Expect(
    #want >= (ActiveLaws[LAW] and 5 or 4),
    what .. ": the pad's panel has " .. #want .. " lines"
  )
  Compare(what, got, want)
  for _, idx in ipairs { EXPORT, IMPORT } do
    Compare(what .. ", picker " .. idx, select(2, Items(site, idx)), (select(2, Items(pad, idx))))
  end
end

local runs = {}

runs[2] = function()
  local a, b = state.a, state.b

  CompareWithPad(a, false, false, 50000)
  CompareWithPad(a, "Concrete", "Metals", 20000)

  for rival in pairs(state.bought) do
    MissionSponsors[rival].black_market_resource = RARE
  end
  Law(true)
  CompareWithPad(a, false, FUNDING, 50000)
  CompareWithPad(a, RARE, FUNDING, 30000)
  CompareWithPad(a, RARE, "Concrete", 5000) -- Its import picker offers Funding alone.

  Law(false)
  ExpectTrade("the law repealed, " .. RARE, a, "false > Concrete, 5")

  Law(true)
  Pick(a, IMPORT, FUNDING)
  Law(false)
  ExpectTrade("the law repealed, " .. RARE .. " for Funding", a, "false > false, 5")
  Law(true)
  ExpectTrade("the law back", a, RARE .. " > Funding, 5")
  Law(false)
  Pick(a, EXPORT, "")
  Law(true)
  ExpectTrade("the law back, None picked meanwhile", a, "false > Funding, 5")
  Law(false)
  Pick(a, EXPORT, "Metals")
  Law(true)
  ExpectTrade("the law back, Metals picked meanwhile", a, "Metals > false, 5")

  -- A resource picked on one side is cleared from the other.
  Pick(a, IMPORT, "Metals")
  ExpectTrade("Metals picked on both sides", a, "false > Metals, 5")

  -- Set for all: Funding beside Metals is not offered.
  Pick(a, IMPORT, "")
  Pick(b, EXPORT, "Metals")
  Pick(a, IMPORT, FUNDING, true)
  ExpectTrade("Funding set for all, on the clicked site", a, "false > Funding, 5")
  ExpectTrade("Funding set for all, beside Metals", b, "Metals > false, 50")
  Pick(a, IMPORT, "Concrete", true)
  ExpectTrade("Concrete set for all, on the clicked site", a, "false > Concrete, 5")
  ExpectTrade("Concrete set for all, on the other", b, "Metals > Concrete, 50")
  Pick(a, IMPORT, "Polymers")
  ExpectTrade("Polymers picked on one site, on the other", b, "Metals > Concrete, 50")
  Expect(
    state.pad.import_resource == "Concrete" and state.pad.export_resource == RARE,
    "Set for all reached a built pad: " .. Trade(state.pad)
  )
  Pick(a, IMPORT, "", true)
  ExpectTrade("None set for all, on the other", b, "Metals > false, 50")

  -- The slider steps with the shoulder buttons, within its bounds, and the prices follow it.
  local window = WhenBuiltPanel.Open(a)
  local amount = WhenBuiltPanel.Control(window, "TradeAmount")
  local prices = WhenBuiltPanel.Control(window, "export_resource", "prices")
  local slider = amount and GetFirstChildOfKind(amount.idContent, "InfopanelSlider")

  Expect(slider and prices, "no Export Amount slider, or no Black Market section, under the law")
  if slider and prices then
    local line = GetFirstChildOfKind(prices.idContent, "InfopanelTextValue")
    local before = TTranslate(line.idRightText:GetText(), a)

    slider:OnShortcut("LeftShoulder", "gamepad")
    ExpectTrade("the left shoulder at the least amount", a, "false > false, 5")
    slider:OnShortcut("RightShoulder", "gamepad")
    ExpectTrade("the right shoulder", a, "false > false, 10")
    ExpectTrade("the slider, on the other site", b, "Metals > false, 50")
    amount:OnContextUpdate(a)
    prices:OnContextUpdate(a)
    Expect(
      TTranslate(amount:GetTitleRight(), a):match("%d+") == "10",
      "the Export Amount does not say 10"
    )
    Expect(
      TTranslate(line.idRightText:GetText(), a) ~= before,
      "the prices do not follow the Export Amount"
    )
  end
  window:delete()

  -- Stored values a pad does not take.
  local params = M.Params(b)

  for _, bad in ipairs { "WhenBuiltGone", "WasteRock", 5, true } do
    params.export_resource, params.import_resource = bad, bad
    params.TradeAmount = bad == 5 and 999999 or bad
    ExpectTrade("a stored " .. tostring(bad), b, "false > false, 50")
  end

  -- What the next runs complete.
  params.export_resource, params.import_resource, params.TradeAmount = "Metals", FUNDING, 15000
  CompareWithPad(state.c, RARE, FUNDING, 25000)
  CompareWithPad(a, RARE, FUNDING, 20000)
  Law(false)
  state.a = a:Complete(true)
end

runs[3] = function()
  ExpectTrade("completed with the law repealed", state.a, "false > false, 20")
  DoneObject(state.a)

  Law(true)
  state.b, state.c = state.b:Complete(true), state.c:Complete(true)
end

runs[4] = function()
  ExpectTrade("completed with a pair no picker offers", state.b, "Metals > false, 15")
  ExpectTrade("completed for the black market", state.c, RARE .. " > Funding, 25")

  local copy = Place(150000)

  copy.copy_params = state.c:GetCopyParams()
  ExpectTrade("the copy's site", copy, RARE .. " > Funding, 25")

  for _, obj in ipairs { copy, state.b, state.c, state.pad } do
    DoneObject(obj)
  end
end

local run = state.run
local ok, err = pcall(runs[run])

Expect(ok, "run " .. run .. ": " .. tostring(err))

-- The law stays on after the third run, whose sites complete under it.
if run ~= 3 or not ok then
  Law(false)
end
if run == 4 then
  for rival, res in pairs(state.bought) do
    MissionSponsors[rival].black_market_resource = res
  end
  rawset(_G, "WhenBuiltTrade", nil)
else
  state.run = run + 1
end

return Result("trade " .. run)
