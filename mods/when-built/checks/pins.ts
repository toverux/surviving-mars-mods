#!/usr/bin/env bun
// Tripwire for game updates: the game rules the mod's header, buttons, rows, Ctrl+click, and copies
// mirror, read in the game's source (ModTools/Src), and those deciding what a building ends up as,
// each held by a hash of its code.
// Each pin that no longer holds prints the mod code to look at.
// Prints PASS, or FAIL with those lines. Exit 1 on FAIL. Needs no running game.

import { body, digest, file, files, isKind, params, xdefs } from '../../../tools/game-source.ts';
import { appliesByMessage, readsDefaults, takesPlainTexts } from '../../../tools/mod-options.ts';
import { entries } from './lib/settings.ts';

const failures: string[] = [];

// A toggle broadcasts in the game when one of its definitions takes a broadcast parameter. A
// SETTINGS entry with broadcast = false has a control that does not.
for (const { key, toggle, text } of entries) {
  if (!toggle) {
    continue;
  }

  const single = /\bbroadcast = false\b/.test(text);
  const definitions = params(toggle);

  if (!definitions) {
    failures.push(`${toggle}: the game defines it nowhere (SETTINGS ${key})`);
  } else if (definitions.some(list => list.includes('broadcast')) === single) {
    failures.push(
      single
        ? `${toggle} now takes broadcast: drop broadcast = false from SETTINGS ${key}`
        : `${toggle} no longer takes broadcast: give SETTINGS ${key} broadcast = false`,
    );
  }
}

// The traits filter dialog (DomeTraits) on a site: the site stands in for the dialog's dome, so
// every member the dialog reads from its dome is one the site answers while the dialog is open, and
// every function the dome is handed to is one that takes a site or one the mod keeps a site from.
const DOME_MEMBERS = new Set(['labels', 'GetDisplayName', 'traits_filter', 'ApplyTraitsFilter']);
const DOME_CALLEES = [
  'ViewAndSelectDome(', // Native calls a site answers.
  'table.find(communities, ', // CycleFilterTraits, behind the PREVIOUS/NEXT DOME the mod removes.
  'OpenCommandCenter({dome = ', // Behind the double-click the guard blocks.
  'TraitCycle(trait, ', // SelectColonistsInDome, which nothing calls.
];
const DOME_ACCESS = /\b(?:self\.context|self|obj|context)\.dome\b(?:[.:](\w+))?/g;

for (const path of [
  'Lua/Traits.lua',
  'Lua/XDef/PropDomeFilter.generated.lua',
  'Lua/XDef/DomeTraits.generated.lua',
]) {
  for (const line of file(path).split('\n')) {
    for (const match of line.matchAll(DOME_ACCESS)) {
      const before = line.slice(0, match.index);
      const after = line.slice(match.index + match[0].length);
      const member = match[1];
      const read = member
        ? DOME_MEMBERS.has(member)
        : /^\s*(then|and|or|=[^=]|$)/.test(after) ||
          DOME_CALLEES.some(callee => before.endsWith(callee));

      if (!read) {
        failures.push(
          `the traits filter dialog now uses its dome in ${path}: ${line.trim()}: check that a ` +
            'site answers it while the dialog is open (OpenTraitsFilter, ' +
            'mod/Code/TraitsFilter.lua)',
        );
      }
    }
  }
}

// The game's link mode on an extender's site (LinkButton, mod/Code/Header.lua), and on any site
// picking the one it waits for (TogglePick, mod/Code/BuildAfter.lua): the site stands
// in for the mode dialog's controlled unit, so every member the unit-control code reads from its
// unit (or its target, also named obj there), and the extender methods the site runs as its own
// (its CanBeControlled, the Link button's toggle and update, and InteractionController's) read from
// self, is one the site answers (SITE_METHODS, mod/Code/Hooks.lua), one the game guards with
// HasMember, or one of a mode a site never enters (a move, a route, a multi-selection).
const UNIT_MEMBERS = new Set([
  'CanBeControlled',
  'CanInteractWithObject',
  'GetCursor',
  'HasMember',
  'InteractWithObject',
  'OnInteractionModeChanged',
  'OnUnitControlActiveChanged', // Behind HasMember.
  'ResolveObjAt',
  'interaction_mode',
  'ui_data_propagate', // Read, or cleared once read.
  'GetAttaches', // On the target.
  'group', // On the target.
  'objects', // A multi-selection's.
  'SetSafariRoute', // A route's.
  'SetTransportRoute', // A route's.
  'GetMap', // A move's, behind CanBeControlled("move").
  'GoToPos',
  'IsKindOf',
  'SetCommandUserInteraction',
  'pfclass',
]);
const UNIT_ACCESS = /\b(?:self\.unit|unit|u|obj)\s*[:.]\s*(\w+)/g;

for (const line of file('Lua/UnitControl.lua').split('\n')) {
  for (const match of line.matchAll(UNIT_ACCESS)) {
    if (!UNIT_MEMBERS.has(match[1]!)) {
      failures.push(
        `the unit-control code now uses its unit in Lua/UnitControl.lua: ${line.trim()}: check ` +
          "that a site answers it in the link mode, an extender's or one picking the site it " +
          'waits for (SITE_METHODS, mod/Code/Hooks.lua)',
      );
    }
  }
}

const extender = 'Lua/Buildings/DroneHubExtender.lua';
const SITE_RUNS = [
  'DroneHubExtenderBase:CanBeControlled',
  'DroneHubExtenderBase:ToggleLinkInteractionMode',
  'DroneHubExtenderBase:ToggleLinkInteractionMode_Update',
  'Lua/InteractionController.lua',
];

for (const where of SITE_RUNS) {
  const text = where.endsWith('.lua') ? file(where) : body(extender, where);

  for (const match of text.matchAll(/\bself\s*[:.]\s*(\w+)/g)) {
    if (!['interaction_mode', 'SetInteractionState'].includes(match[1]!)) {
      failures.push(
        `${where} now uses self.${match[1]}: check that an extender's site answers it ` +
          '(LinkButton, mod/Code/Header.lua, and SITE_METHODS, mod/Code/Hooks.lua)',
      );
    }
  }
}

// Whitespace runs as one space, so a pin on a whole body ignores the layout.
const flat = (text: string) => text.replace(/\s+/g, ' ').trim();
const count = (text: string, part: string) => text.split(part).length - 1;
const uncommented = (text: string) => flat(text.replace(/\s*--\[\[.*?\]\]\s*/g, ' '));

// The link mode's target rule, its loop check, and its pick, which the site copies
// (CanInteractWithObject and InteractWithObject in SITE_METHODS, mod/Code/Hooks.lua, the loop check
// walking UplinkChain, mod/Code/Core.lua), and the uplink-chain arrows, whose walk UplinkChain
// repeats.
const canInteract = flat(`function DroneHubExtenderBase:CanInteractWithObject(obj)
	if not IsKindOfClasses(obj, "DroneHubExtenderBase", "DroneHubBase") or IsKindOf(obj, "AncientArtifactInterfaceBase") then
		return false
	end
	if self.interaction_mode == "set_uplink" then
		if self == obj then
			return false, T(13051, "<red>Cannot link with self</red>")
		end
		if HexAxialDistance(self, obj) > obj.work_radius then
			return false, T(13052, "<red>Extender is out of Uplink range</red>")
		end
		if not self:IsValidUplink(obj) then
			return false, T(13053, "<red>Link would cause a loop</red>")
		end
		if IsKindOf(obj, "DroneHubExtenderBase") then
			return true, T(13054, "Connect to Extender")
		elseif IsKindOf(obj, "DroneHubBase") then
			return true, T(13055, "Connect to Hub")
		end
	end
	return false`);
const validUplink = flat(`function DroneHubExtenderBase:IsValidUplink(uplink)
	if uplink == self then
		return false
	end
	for _,extender in ipairs(self.linked_extenders) do
		if not extender:IsValidUplink(uplink) then
			return false
		end
	end
	return true`);
const interact = flat(`function DroneHubExtenderBase:InteractWithObject(obj, mode, point)
	assert(mode == "set_uplink")
	assert(IsKindOfClasses(obj, "DroneHubBase", "DroneHubExtenderBase"))
	self:SetUplink(obj)
	self:SetInteractionState(false)
	return true`);

// The button of a built switch or valve, inline in its panel, which SwitchButton
// (mod/Code/Header.lua) draws again.
const switchPanel = uncommented(body('Lua/XDef/ipSwitch.generated.lua', 'ipSwitch:Init'));
const switchButton = uncommented(`InfopanelButton:new({
		RolloverText = T(607170415280, "A switch or a valve can be used to split the grid into two sections."),
		RolloverHint = T(7650, "<left_click> Activate/Deactivate <newline><em>Ctrl + <left_click></em> Activate/Deactivate all"),
		OnContextUpdate = function (self, context, ...)
			if context.switched_state then
				self:SetRolloverTitle(T(598, "Connect"))
				self:SetIcon("UI/IconsRemaster/IPButtons/turn_on.png")
				self:SetRolloverImageColor("red")
			else
				self:SetRolloverTitle(T(599, "Split grid"))
				self:SetIcon("UI/IconsRemaster/IPButtons/turn_off.png")
				self:SetRolloverImageColor("green")
			end
		end,
		OnPressParam = "Switch",`);

// The title bar of the panel's main header, which DrawBar (mod/Code/Header.lua) builds again: its
// left part up to the title, then its right one, with the line under it.
const titleLeft = flat(`XFrame:new({
	Margins = box(0, 0, -8, 0),
	Dock = "box",
	Transparency = 128,
	Image = "UI/CommonRemaster/rollover_title_left.png",
	FrameBox = box(10, 0, 20, 20),
},`);
const titleText = flat(`Margins = box(80, 0, 10, 0),
	Padding = box(2, 8, 2, 8),
	HAlign = "left",`);
const titleRight = [
  `Margins = box(8, 0, -8, 0),
	Clip = "self",`,
  `XImage:new({
	Margins = box(0, -13, 0, 10),
	MaxHeight = 26,
	Background = 16777215,
	Transparency = 128,
	Image = "UI/CommonRemaster/rollover_title_right.png",
	ImageFit = "stretch",
},`,
  `XWindow:new({
	Margins = box(0, 0, 0, 13),
	VAlign = "bottom",
	MinHeight = 1,
	MaxHeight = 1,
	Background = 4294966511,
	Transparency = 220,
},`,
].map(flat);
const headerFrame = flat(`Image = "UI/CommonRemaster/rollover_background_2.png",
	FrameBox = box(35, 45, 35, 35),`);
const infopanel = flat(file('Lua/XDef/Infopanel.generated.lua'));

const arrows = flat(`local current = SelectedObj.uplink
	while current do
		SelectionArrowAdd(current)
		current = current:HasMember("uplink") and current.uplink
	end`);

// The steps OpenTraitsFilter repeats, whole: a step added or changed is one the mod lacks.
const openFilterTraits = `function Community:OpenFilterTraits(category)
	local camera = DomeTraitsCameraParams or {GetCamera()}
	DomeTraitsCameraParams = false
	CloseDialog("DomeTraits")
	local dlg = OpenDialog("DomeTraits", nil, {category = category, dome = self, filter = self.traits_filter, colonists = self.labels.Colonist})
	if category and type(category) == "string" then
		local prop_meta = table.find_value(dlg.context:GetProperties(), "id", category)
		if prop_meta then
			SetDialogMode(dlg, "items", prop_meta)
		end
	end
	self.accept_colonists = true
	DomeTraitsCameraParams = camera
	if HintsEnabled ~= "off" then
		HintTrigger("HintFilters")
	end`;

const copyParams = [...files].flatMap(([path, text]) =>
  [...text.matchAll(/function (\w+:(?:Apply|Gather)CopyParams)\(/g)].map(match =>
    body(path, match[1]!),
  ),
);

const traits = file('Lua/Traits.lua');
const domeTraits = file('Lua/XDef/DomeTraits.generated.lua');
const propDomeFilter = file('Lua/XDef/PropDomeFilter.generated.lua');
const sectionDome = file('Lua/XDef/sectionDome.generated.lua');
const sectionHabitat = file('Lua/XDef/sectionMicroGHabitat.generated.lua');
// Where TraitsObject:ApplyDomeFilter writes the dome's whole filter, then one category's, then
// calls its ApplyTraitsFilter, in that order.
const applySteps = [
  'self.dome.traits_filter = table.copy(self.filter)',
  'dome_traits[trait.id] = self.filter[trait.id]',
  'self.dome:ApplyTraitsFilter()',
].map(step => body('Lua/Traits.lua', 'TraitsObject:ApplyDomeFilter').indexOf(step));
const serviceHintBlanked =
  /if ActiveLaws\.Policy_Services_DomeFocused then\s*(--[^\n]*\s*)?self:SetRolloverHint\(""\)/;
const stationCycle =
  /local transport_states = \{\s*\{ "balance",[^\n]*\n\s*\{ "stockpile",[^\n]*\n\s*\{ "disabled",/;

const sectionUpgrades = file('Lua/XDef/sectionUpgrades.generated.lua');
const storageDepot = file('Lua/Buildings/StorageDepot.lua');
const sectionResourceGroupStorage = file('Lua/XDef/sectionResourceGroupStorage.generated.lua');
const sectionStorageRow = file('Lua/XDef/sectionStorageRow.generated.lua');
const contextResourceAcceptToggles = file('Lua/XDef/contextResourceAcceptToggles.generated.lua');
const station = file('Lua/Buildings/Station.lua');

// The buildings that only place what the player builds (Places, mod/Code/Core.lua).
const rocket = 'Lua/UniversalRocket.lua';
const rocketBuilding = 'Lua/Buildings/RocketBuildingBase.lua';
const rocketPlacer =
  'function RocketBuildingBase:GameInit() CreateGameTimeThread(function(self) ' +
  'local rocket_class = self:GetConstructionRocketEntity() local map = self:GetMap() ' +
  'local rocket = PlaceBuildingIn(rocket_class, map, ' +
  '{name = GenerateMachineName(GetMachineType(rocket_class))}) ' +
  'rocket:SetPos(self:GetSpotPosXYZ(self:GetSpotBeginIndex("Rocket"))) ' +
  'rocket:SetAngle(self:GetAngle()) rocket:SetCommand("CmdUnload") ' +
  'local landing_site = PlaceBuildingIn("RocketLandingSite", map) ' +
  'rocket:AddLandingSite(landing_site) landing_site:SetPos(self:GetPosXYZ()) ' +
  'landing_site:SetAngle(self:GetAngle()) DeleteRocketConstruction(self, map) ' +
  'DoneObject(self) end, self)';
const roverPlacer =
  'function BaseRoverBuilding:GameInit() if self.rover_class then ' +
  'CreateGameTimeThread(function(self) local rover = PlaceObjectIn(self.rover_class, self) ' +
  'local posx, posy, posz, angle = self:GetSpotLocXYZ(self:GetSpotBeginIndex("Rover")) ' +
  'rover:SetPosAngle(posx, posy, posz, angle) ' +
  'rover:TransformToEnvironment(GetEnvironment(self)) DoneObject(self) end, self) end';
// Every class whose GameInit deletes the object, the buildings among them.
const placers = [...files.values()]
  .flatMap(text => [...text.matchAll(/^function (\w+):GameInit\([\s\S]*?^end/gm)])
  .filter(([text]) => text.includes('DoneObject(self)'))
  .map(match => match[1]!)
  .filter(name => isKind(name, 'Building'))
  .sort();

const linkButton = file('Lua/XDef/customDroneHubExtender.generated.lua');

// The game's Uplink section, which an extender's site shows whole (UplinkSection,
// mod/Code/Rows.lua) on a stand-in context holding its target: ADR 0005 says what a section must
// hold to be spawned.
const sectionUplink = file('Lua/XDef/sectionUplink.generated.lua');
const uplinkInit = flat(body('Lua/XDef/sectionUplink.generated.lua', 'sectionUplink:Init'));
// Its Init without the places it may name its context: its parameter, the target taken from it, the
// context given to a window it creates or taken by a handler, and a window's own, the target.
const uplinkReads = [
  /^function sectionUplink:Init\(parent, context\)/,
  /InfopanelSection\.__content\(self, context\)/,
  /local context = context\.uplink\b/,
  /\}, \w+, context\)/g,
  /function \(self, context, \.\.\.\)/g,
  /\bself\.context\b/g,
].reduce((text: string, place) => text.replace(place, ''), uplinkInit);
const UPLINK_TEXTS = [
  '192470796479, "Drone Hub or Extender to which this one is linked."',
  '932386690225, "Uplink"',
  '957705978986, "Uplink"',
  '836581396126, "No Uplink"',
  '7604, "<left_click> Select"',
  '14531, "Select <ButtonA>"',
];
const UPLINK_FALLBACK =
  'check AddPill, mod/Code/BuildAfter.lua, and UplinkSection, mod/Code/Rows.lua, and if the ' +
  'section no longer fits a site, fall back to one built from the generic controls ' +
  '(InfopanelSection), as RangeSection is there';

// The game's Work Shifts title, which AddShiftsTitle (mod/Code/Rows.lua) builds again: the first
// window of its section, over Heavy Workload and the shifts. Its icons are the game's own update,
// run on the View: what it reads of the building and of the title.
const workplace = file('Lua/Buildings/Workplace.lua');
const shifts = 'Lua/Buildings/ShiftsBuilding.lua';
const trainingPower = body(
  'Lua/Buildings/TrainingBuilding.lua',
  'TrainingBuilding:OnSetUIWorking',
);
const workshiftsInit = uncommented(
  body('Lua/XDef/sectionWorkshifts.generated.lua', 'sectionWorkshifts:Init'),
);
const titleStart = flat(`function sectionWorkshifts:Init(parent, context)
	if IsContextOfKind(context, "ShiftsBuilding") then
		local cond = context:ShowUIWorkshiftsTitle()
		if cond then
			InfopanelSection:new({`);
const shiftsTitle = flat(`InfopanelSection:new({
	RolloverText = T(923443312319, "<UIWorkshiftsRollover>"),
	RolloverTitle = T(840230680628, "Work Shifts"),
	OnContextUpdate = function (self, context, ...)
		UIWorkshiftsTitleUpdate(self, ResolvePropObj(context))
	end,
	Title = T(888354654725, "Work Shifts"),
	ShowRightTitle = false,
	Icon = "UI/IconsRemaster/Sections/workshifts.png",
}, self, context)`);
const titleUpdate = body('Lua/Buildings/Workplace.lua', 'UIWorkshiftsTitleUpdate');
const TITLE_READS = [
  'building.GetRobotShiftAvailability',
  'building:GetRobotShiftAvailability',
  'building.IsRobotsOnly',
  'building:IsRobotsOnly',
  'self.idSectionTitle',
];

const schoolPicker = body('Lua/Buildings/School.lua', 'SchoolBase:GetInfopanelSelectorItems');

// A shift row's rollover, up to the lines of a running building's performance, which ShiftRollover
// (mod/Code/Rows.lua) composes again.
const shiftRollover = flat(`self.GetRolloverText = function (self)
	local shift = self.context.shift
	local building = ResolvePropObj(self.context)
	local can_use_robots = building.CanUseRobots and building:CanUseRobots()
	local items = {
		can_use_robots and shift == 3 and ActiveLaws.Policy_NightWork_Protection and building.automation == 0
			and T(180242867132, "Set the Night Shift to OFF or <em>Robots</em>. The <em><name('LawDef','Policy_NightWork_Protection')></em> law bans colonists from working Night Shifts.")
		or can_use_robots and ActiveLaws.Policy_RobotUse_FullAutomation
			and T(197322195531, "Set the current work shift to ON, OFF or <em>Robots</em>. The <em><name('LawDef','Policy_RobotUse_FullAutomation')></em> law bans colonist and Robots shifts in the same building. Switching a shift between colonists and <em>Robots</em> switches all active shifts.")
		or can_use_robots
			and T(725179235081, "Set the current work shift to ON, OFF or <em>Robots</em>. The building will operate only during active work shifts.")
			or T(7360, "Toggle the current work shift ON or OFF. The building will operate only during active work shifts.")
	}
	if can_use_robots and shift == 3 and ActiveLaws.Policy_NightWork_Protection and building.automation == 0
		and ActiveLaws.Policy_RobotUse_FullAutomation and not building:IsRobotsOnly()
	then
		items[#items + 1] = T(864697965208, "The <em><name('LawDef','Policy_RobotUse_FullAutomation')></em> law bans colonist and Robots shifts in the same building. Switching a shift between colonists and <em>Robots</em> switches all active shifts.")
	end
	local is_workplace = building:IsKindOf("Workplace")
	if is_workplace then
		if building.active_shift > 0 then
			items[#items + 1] = T(228, "<em>This building operates on a single work shift</em>")
		else
			local crew = T(7361, "You’ll need a separate crew of workers for each shift.")
			if building.CanUseRobots and building:CanUseRobots() then
				crew = T{335095837268, "<crew><newline><newline><em>Robots</em> can work consecutive shifts while the Robotics Hub providing them is operational.", crew = crew}
			end
			items[#items + 1] = crew
		end
		if shift == 3 then
			local night = StatsImpacts.NightShift
			local stats = night and night:Condition(nil, building, shift) and night:GetUIStatText() or ""
			if stats ~= "" then
				items[#items + 1] = ""
				items[#items + 1] = T{948271635260, "<em>Night shift: <stats></em>", stats = stats}
			end
		end
	end
	items[#items + 1] = ""
	items[#items + 1] = T{7363, "Working hours<right><number1>-<number2>h", number1 = const.DefaultWorkshifts[shift][1], number2 = const.DefaultWorkshifts[shift][2]}
	local status
	if building.IsRobotShift and building:IsRobotShift(shift) then
		status = (#building:GetRobotWorkers(shift) > 0 or building:GetOpenRobotSlots(shift) == 0) and T(448696100812, "<em>ROBOTS</em>")
			or T(756968633639, "<infopanel_yellow>ROBOTS (No Robots)</infopanel_yellow>")
	elseif building:IsClosedShift(shift) then
		status = T(6771, "<red>OFF</red>")
	else
		local reason = building:IsWorkshiftUnstaffed(shift) and T(748230915634, "No Workers")
		if reason then
			status = T{831108551302, "<infopanel_yellow>ON (<reason>)</infopanel_yellow>", reason = reason}
		else
			status = T(6772, "<green>ON</green>")
		end
	end
	items[#items + 1] = T{7364, "Status:<right><status>", status = status}`);

const plants = 'Lua/Buildings/TerraformingBuilding.lua';

const robotCenter = uncommented(
  file('DLC/alan/Code/XDef/customRobotCenterBase.generated.lua'),
);

// The trade pad's panel, whose Black Market section, export and import rows and Export Amount
// section the mod builds again (ExportRows, ImportRow and TradeAmountSection, mod/Code/Rows.lua).
const tradePad = uncommented(file('Lua/XDef/customTradePad.generated.lua'));
const tradePadLua = 'Lua/Buildings/TradePad.lua';
const blackMarket = [
  `local cond = ActiveLaws["Policy_BlackMarketTrading"]
	if cond then
		-- black market
		local idBlackMarket = InfopanelSection:new({
			RolloverText = T(771072658397,`,
  `Title = T(741973700326, "Black Market"),
	Icon = "UI/IconsRemaster/Sections/facility.png",`,
  'local array, first, last, step = table.keys(RivalAIs)',
  `local price = MulDivRound(ai_sponsor.black_market_price, context.TradeAmount, const.ResourceScale)
	self:SetValueText(T{415300404357, "<funding(price)>", price = price})`,
  `local resource = ai_sponsor.black_market_resource
	child:SetNameText(T{820485519205, "<icon> <resource(resource)>", resource = resource, icon = TLookupTag("<icon_" .. resource .. ">")})`,
].map(flat);
const tradeRows = [
  `InfopanelActiveSection:new({
		RolloverText = T(170747035825, "Select a resource that's offered for export from this building."),
		RolloverHint = T(7604, "<left_click> Select"),
		RolloverHintGamepad = T(3545, "<ButtonA> Select"),`,
  `if resource then
		self:SetIcon("UI/IconsRemaster/Sections/"..resource .. "_6.tga")
		self:SetTitle(T{11503, "Offering: <resource(res)>", res = resource})
	else
		self:SetIcon("UI/IconsRemaster/Sections/resource_no_accept.png")
		self:SetTitle(T(11504, "Choose export resource"))
	end`,
  'OpenInfopanelItems(context, self, 1)',
  `InfopanelActiveSection:new({
		RolloverText = T(604691162884, "Select a resource that is asked for import in this building."),
		RolloverHint = T(7604, "<left_click> Select"),
		RolloverHintGamepad = T(3545, "<ButtonA> Select"),`,
  `if resource then
		if resource == "Funding" then
			self:SetIcon(string.format("UI/IconsRemaster/Sections/Funding.png"))
		else
			self:SetIcon("UI/IconsRemaster/Sections/"..resource .. "_5.tga")
		end
		self:SetTitle(T{11505, "Requesting: <resource(res)>", res = resource})
	else
		self:SetIcon("UI/IconsRemaster/Sections/resource_no_accept.png")
		self:SetTitle(T(11506, "Choose import resource"))
	end`,
  'OpenInfopanelItems(context, self, 2)',
].map(flat);
const tradeAmount = [
  `InfopanelSection:new({
		RolloverText = T(988022647874, "Determines the amount of tradable resource to load."),
		RolloverHintGamepad = T(11553, "<LB> / <RB> change export amount"),`,
  `Title = T(701791429323, "Export Amount"),
		TitleRight = T(475305973923, "<resource(TradeAmount)>"),
		Icon = "UI/IconsRemaster/Sections/facility.png",`,
  'InfopanelSlider:new({ BindTo = "TradeAmount",',
].map(flat);

// The projects: every landscaping tool's site, and Blast Mining's (mod/Code/Projects.lua).
const LANDSCAPE_SITE = 'Lua/Landscape/LandscapeConstructionSiteBase.lua';
const BLAST_MINING = 'DLC/alan/Code/BlastMining.lua';
const NOTIFICATIONS = 'CommonLua/Libs/Notifications/Notifications.lua';
const NOTIFICATION_UI = 'CommonLua/Libs/Notifications/NotificationUI.lua';
const IN_GAME = 'Lua/UI/InGameInterface.lua';

// The upgrades a tech unlocks by code, which no effect of it names, as "tech:upgrade".
const BUILDING = 'Lua/Buildings/Building.lua';
const UNLOCKS = 'Lua/UpgradeUnlocks.lua';
const techs = flat(
  ['Data/Tech.lua', ...[...files.keys()].filter(path => /^DLC\/.+\/Tech\.lua$/.test(path))]
    .map(file)
    .join('\n'),
);
const byCode = techs
  .split("PlaceObj('Tech', {")
  .flatMap(tech =>
    [...tech.matchAll(/:UnlockUpgrade\("(\w+)"\)/g)].map(
      match => `${tech.match(/ id = "(\w+)"/)?.[1]}:${match[1]}`,
    ),
  )
  .sort();

const ownCompletes = [...files.values()]
  .flatMap(text => [...text.matchAll(/^function (\w+):Complete\(/gm)].map(match => match[1]!))
  .filter(name => isKind(name, 'LandscapeConstructionSiteBase'))
  .sort()
  .join(' ');

// The game's own copying of the orders of a Vehicle Bay, a Shuttle Hub or a Station, which it does
// not do: a method of the bay's, or one naming the fields the orders are in, which are the keys the
// mod stores them under.
const BAY = 'Lua/Buildings/DroneFactory.lua';
const HUB = 'Lua/Buildings/ShuttleHub.lua';
const ORDER_KEYS = [
  'construction_queue',
  'rover_construction_class',
  'queued_shuttles_for_construction',
  'trains_in_construction',
];
const orderCopies = [...files].flatMap(([path, text]) =>
  [...text.matchAll(/^function (\w+:(?:Gather|Get|Apply)CopyParams)\(/gm)]
    .map(match => match[1]!)
    .filter(
      name =>
        isKind(name.split(':')[0]!, 'DroneFactoryBase') ||
        ORDER_KEYS.some(key => new RegExp(`\\b${key}\\b`).test(body(path, name))),
    ),
);

// The methods by which nanites work on a site, which its hooks (mod/Code/Hooks.lua) name.
const nanites = [...files]
  .flatMap(([path, text]) =>
    [...text.matchAll(/^function (\w+:BuildingUpdate\w*)\(/gm)]
      .map(match => match[1]!)
      .filter(name => {
        const code = body(path, name);
        return (
          isKind(name.split(':')[0]!, 'ConstructionSite') &&
          /nanites/i.test(code) &&
          !code.includes('self:BuildingUpdateNanites(')
        );
      }),
  )
  .sort();

const pins: [boolean, string][] = [
  [
    orderCopies.length === 0,
    `the game may copy a building's orders itself now (${orderCopies.join(', ')}), and place ` +
      `them twice: check ${ORDER_KEYS.join(', ')}, mod/Code/Settings.lua, giving what the game ` +
      'applies apply = false',
  ],
  [
    blackMarket.every(text => tradePad.includes(text)),
    "the trade pad's Black Market section (customTradePad) changed its condition, texts, icon or " +
      'prices: check AddBlackMarket, mod/Code/Rows.lua',
  ],
  [
    tradeRows.every(text => tradePad.includes(text)),
    "the trade pad's export or import row (customTradePad) changed its texts, icons or picker: " +
      'check TradeRow, ExportRows and ImportRow, mod/Code/Rows.lua',
  ],
  [
    tradeAmount.every(text => tradePad.includes(text)),
    "the trade pad's Export Amount section (customTradePad) changed its texts, icon or slider: " +
      'check TradeAmountSection, mod/Code/Rows.lua',
  ],
  [
    body(tradePadLua, 'TradePadBase:SetTradeOfferResource').includes(
      'table.find(pad:GetTradeResources(idx), resource)',
    ),
    "the trade pad's Ctrl+click no longer keeps to the pads whose picker offers the resource: " +
      'check SetTradeOfferResource in SITE_METHODS, mod/Code/Hooks.lua',
  ],
  [
    flat(body(tradePadLua, 'ResetBlackMarketTradeOffers')).includes(
      flat(`local stale_import = pad.import_resource == "Funding"
		local stale_export = pad.export_resource and not table.find(pad.trade_resources, pad.export_resource)`),
    ),
    'the repealed Black Market Trading law clears other choices from a built trade pad: check ' +
      'valid on export_resource and import_resource, mod/Code/Settings.lua',
  ],
  [
    !copyParams.some(text => /\b(?:export_resource|import_resource|TradeAmount)\b/.test(text)),
    "the game now copies a trade pad's export, import or amount itself: check their apply and " +
      'gather, mod/Code/Settings.lua',
  ],
  [
    [
      'RolloverText = T(366908776814, "The radius around the Hub in which its Robots can staff ' +
        'Workplaces.")',
      'Title = T(416358064936, "Service Area")',
    ].every(text => robotCenter.includes(text)),
    "the Robotics Hub's Service Area section (customRobotCenterBase) changed its texts: check " +
      'its entry in RANGE_SECTIONS, mod/Code/Rows.lua',
  ],
  [
    robotCenter.includes(
      'self:SetScrollRange(context.service_area_min, context.service_area_max)',
    ),
    "the Robotics Hub's Service Area slider (customRobotCenterBase) has other bounds: check " +
      'range on work_radius, mod/Code/Settings.lua',
  ],
  [
    workshiftsInit.includes(shiftsTitle),
    "the game's Work Shifts title (sectionWorkshifts:Init) changed its text, icon, rollover, " +
      'update or another property: check AddShiftsTitle, mod/Code/Rows.lua',
  ],
  [
    workshiftsInit.startsWith(titleStart),
    "the game's Work Shifts title is no longer the first window of its section, or shows under " +
      'another condition (sectionWorkshifts:Init): check where AddShiftsTitle is called and its ' +
      'condition, mod/Code/Rows.lua',
  ],
  [
    titleUpdate !== '' &&
      [...titleUpdate.matchAll(/\b(?:self|building)[.:]\w+/g)].every(match =>
        TITLE_READS.includes(match[0]),
      ),
    "the Work Shifts title's icons (UIWorkshiftsTitleUpdate) now read something else of the " +
      'building or of the title: check that the View and the title AddShiftsTitle builds answer ' +
      'it, mod/Code/Rows.lua',
  ],
  [
    uncommented(workplace).includes(shiftRollover),
    "a shift row's rollover (GetRolloverText in UIWorkshiftUpdate) changed: check ShiftRollover, " +
      'mod/Code/Rows.lua',
  ],
  [
    !file('Lua/XDef/sectionTraits.generated.lua').includes('TitleHAlign') &&
      /id = "TitleHAlign",\s*editor = "text", default = "center"/.test(
        file('Lua/XDef/InfopanelActiveSection.generated.lua'),
      ),
    "a school's trait rows (sectionTraits) are no longer centred: give TraitRows the game's new " +
      'title_align, as the crop rows have theirs, mod/Code/Rows.lua',
  ],
  [
    flat(body(extender, 'DroneHubExtenderBase:CanInteractWithObject')) === canInteract,
    "the extender's link target rule (DroneHubExtenderBase:CanInteractWithObject) changed: " +
      'check CanInteractWithObject in SITE_METHODS, mod/Code/Hooks.lua',
  ],
  [
    flat(body(extender, 'DroneHubExtenderBase:IsValidUplink')) === validUplink,
    "the extender's link loop check (DroneHubExtenderBase:IsValidUplink) changed: check the loop " +
      'check of CanInteractWithObject in SITE_METHODS, mod/Code/Hooks.lua, and UplinkChain, ' +
      'mod/Code/Core.lua',
  ],
  [
    flat(body(extender, 'DroneHubExtenderBase:InteractWithObject')) === interact,
    "the extender's link pick (DroneHubExtenderBase:InteractWithObject) changed: check " +
      'InteractWithObject in SITE_METHODS, mod/Code/Hooks.lua',
  ],
  [
    flat(body(extender, 'OnMsg.SelectionChange')).includes(arrows),
    "the extender's uplink-chain arrows (OnMsg.SelectionChange, DroneHubExtender.lua) changed " +
      'their walk: check UplinkChain, mod/Code/Core.lua, and the uplink arrows, mod/Code/Hooks.lua',
  ],
  [
    body('Lua/Buildings/Building.lua', 'Building:AddToCityLabels').includes(
      'self.city:AddToLabel(self.class, self)',
    ),
    'a built building no longer joins the label of its class: check LabelBuilt, ' +
      'mod/Code/Core.lua, which finds the built extenders waiting on a site (FollowUplink, ' +
      'mod/Code/Hooks.lua)',
  ],
  [
    body('Lua/Buildings/Building.lua', 'Building:Destroy').includes(
      'self.orig_state = {pos, angle, copy_params}',
    ) &&
      body('Lua/Buildings/Building.lua', 'Building:Rebuild').includes(
        'pos, angle, copy_params = unpack(self.orig_state)',
      ),
    "a ruin no longer keeps its rebuild's settings in orig_state: check the ruins' rebuild in " +
      'FollowUplink, mod/Code/Hooks.lua',
  ],
  [
    body('Lua/Buildings/ConstructionSite.lua', 'ConstructionSite:Complete').includes(
      'DoneObject(self)',
    ) &&
      body('Lua/Buildings/ConstructionSite.lua', 'ConstructionSite:Done').includes(
        'Msg("ConstructionSiteRemoved", self)',
      ),
    'a completing site is no longer removed during its Complete, or a removed site no longer ' +
      'sends ConstructionSiteRemoved: check the completing sites and ' +
      'OnMsg.ConstructionSiteRemoved, mod/Code/Hooks.lua, which end the wait of the built ' +
      'extenders on a site gone, and SiteGone, mod/Code/BuildAfter.lua',
  ],
  [
    flat(body('Lua/Buildings/ConstructionSite.lua', 'ConstructionSite:SetUIWorking')).includes(
      'self.construction_group[1]:SetUIWorking(working) else Building.SetUIWorking(self, working)',
    ) &&
      flat(
        body('Lua/Buildings/ConstructionSite.lua', 'ConstructionGroupLeader:SetUIWorking'),
      ).endsWith('Building.SetUIWorking(self, working)') &&
      body('Lua/Buildings/BaseBuilding.lua', 'BaseBuilding:SetUIWorking').includes(
        'self:OnSetUIWorking(work)',
      ),
    "a site is no longer turned on and off through its group's leader, or no longer calls " +
      'OnSetUIWorking: check Defer and Start, mod/Code/BuildAfter.lua, and the ForgetDeferred ' +
      'hook, mod/Code/Hooks.lua',
  ],
  [
    [
      'self.auto_connect = working and',
      'self:InterruptDrones(',
      'self:InterruptRovers(',
      'self:DisconnectFromCommandCenters(',
    ].every(text =>
      body('Lua/Buildings/ConstructionSite.lua', 'ConstructionSite:OnSetWorking').includes(text),
    ),
    'a site turned off may be served all the same: check what keeps a deferred site from being ' +
      'built, Defer, mod/Code/BuildAfter.lua',
  ],
  [
    nanites.join() ===
      [
        'ClearWasteRockConstructionSite:BuildingUpdateNanites',
        'ConstructionSite:BuildingUpdate',
        'LandscapeConstructionSite:BuildingUpdateNanites',
        'TerrainPaintConstructionSite:BuildingUpdate',
      ].join(),
    `the methods by which nanites work on a site are now ${nanites.join(', ')}: hook those, ` +
      'mod/Code/Hooks.lua, to keep them off a deferred site',
  ],
  [
    body('Lua/Buildings/ConstructionSite.lua', 'ConstructionSite:Cancel')
      .split('DoneObject(')[0]!
      .includes('Msg("ConstructionSiteCanceled", self)'),
    'a site canceled is no longer announced before it is removed: check SiteCanceled, ' +
      'mod/Code/BuildAfter.lua, which hands on what it waited for',
  ],
  [
    ['CanInteractWithObject', 'InteractWithObject'].every(method =>
      body('Lua/UnitControl.lua', `UnitController:${method}`).includes(
        'if not self.unit:CanBeControlled(m) then return false end',
      ),
    ) &&
      body('Lua/UnitControl.lua', 'UnitController:CanInteractWithObject').includes(
        'return self.unit:CanInteractWithObject(o, m)',
      ) &&
      body('Lua/UnitControl.lua', 'UnitController:InteractWithObject').includes(
        'return self.unit:InteractWithObject(o, m, p)',
      ),
    'the unit-control code no longer hands its mode to its unit, by which a site tells a pick of ' +
      'Build After from a link: check SITE_METHODS, mod/Code/Hooks.lua',
  ],
  [
    ['RolloverText = T(12867,', 'RolloverTitle = T(12868,'].every(text =>
      linkButton.includes(text),
    ) &&
      linkButton.includes('OnPressParam = "ToggleLinkInteractionMode",') &&
      !linkButton.includes('RolloverHint'),
    "the extender's Link button (customDroneHubExtender) changed its texts, hints or action: " +
      'check LinkButton, mod/Code/Header.lua',
  ],
  [
    /^function sectionUplink:Init\(/.test(uplinkInit) &&
      count(uplinkInit, 'local context = context.uplink') === 1 &&
      count(uplinkInit, 'XTextButton:new(') === 1 &&
      !/\bcontext\b|\b(?:GetContext|GetParentContext|SelectedObj)\b/.test(uplinkReads) &&
      [...uplinkInit.matchAll(/\bself\.context\s*[.:]\s*(\w+)/g)].every(match =>
        ['GetDisplayName', 'Select'].includes(match[1]!),
      ),
    `the game's Uplink section (sectionUplink:Init) no longer only reads its target from its ` +
      `context, for one button naming and selecting it: ${UPLINK_FALLBACK}`,
  ],
  [
    [...sectionUplink.matchAll(/\bfunction sectionUplink[:.](\w+)/g)]
      .map(match => match[1])
      .join() === 'Init' &&
      !/DefineClass\.sectionUplink = \{[^]*?\n\}/.exec(sectionUplink)?.[0].includes('function'),
    "the game's Uplink section (sectionUplink) gained an update function, or another method, " +
      `beside its Init: ${UPLINK_FALLBACK}`,
  ],
  [
    [...sectionUplink.matchAll(/\bT\s*[({]\s*(\d+,[^"]*"[^"]*")/g)]
      .map(match => uncommented(match[1]!))
      .join('\n') === UPLINK_TEXTS.join('\n'),
    `the game's Uplink section (sectionUplink) changed the texts it shows: ${UPLINK_FALLBACK}`,
  ],
  [
    body('Lua/Buildings/Community.lua', 'Community:SetPolicyState').includes(
      'self.city.labels.Community',
    ),
    'Community:SetPolicyState no longer reaches every Community: check which sites the policies ' +
      'reach (broadcast = "DomeBuildings" and broadcast_name in mod/Code/Settings.lua)',
  ],
  [
    file('Lua/Buildings/Workplace.lua').includes(
      'state == obj:GetWorkshiftState(shift)',
    ),
    "the game's shift broadcast no longer keeps to shifts in the clicked one's state: check " +
      'CycleShift in mod/Code/Shifts.lua',
  ],
  [
    [titleLeft, titleText, ...titleRight, headerFrame].every(text => infopanel.includes(text)),
    "the main header's title bar (Infopanel) changed: compare the When Built bar with a " +
      "building's header, and fix DrawBar, mod/Code/Header.lua",
  ],
  [
    flat(body('Lua/XDef/InfopanelButton.generated.lua', 'InfopanelButton:new')).endsWith(
      'parent = GetActionsHost(parent).idMainButtons local cond = parent ' +
        'if not cond then return end return XTextButton.new(self, args, parent, context)',
    ),
    "the strip button's class (InfopanelButton:new) no longer only moves the button to the " +
      'main strip, or no longer does: check NewButton, mod/Code/Header.lua, which goes around it ' +
      'by XTextButton.new',
  ],
  [
    flat(body('Lua/XDef/InfopanelButton.generated.lua', 'InfopanelButton:Open')).includes(
      'self:SetRolloverImageColor(self.button_color or "blue")',
    ),
    'a strip button no longer opens on its button_color (InfopanelButton:Open): check that the ' +
      "Notify button's halo is green as the panel opens, NotifyButton, mod/Code/Header.lua",
  ],
  [
    count(switchPanel, 'InfopanelButton:new(') === 2 && switchPanel.includes(switchButton),
    "a built switch or valve's panel (ipSwitch) changed its button, or has another control " +
      'beside it and Salvage: check SwitchButton, mod/Code/Header.lua, and switched_state, ' +
      'mod/Code/Settings.lua',
  ],
  [
    ['self.obj_to_turn_into_switch:MakeSwitch(self)', 'DoneObject(self)'].every(text =>
      body('Lua/Buildings/ConstructionSite.lua', 'GridSwitchConstructionSite:Complete').includes(
        text,
      ),
    ),
    "a switch or valve's site no longer turns the element it stands on into the switch " +
      '(GridSwitchConstructionSite:Complete): check its Complete hook, mod/Code/Hooks.lua, and ' +
      'SiteClass, mod/Code/Core.lua',
  ],
  [
    body(LANDSCAPE_SITE, 'LandscapeConstructionSiteBase:Complete').includes('DoneObject(self)'),
    'a completing project no longer removes its site (LandscapeConstructionSiteBase:Complete): ' +
      'check its Complete hook, mod/Code/Hooks.lua, which notifies only once the site is gone',
  ],
  [
    ownCompletes === 'BlastMiningConstructionSite LandscapeConstructionSiteBase',
    `the project classes with a Complete of their own are ${ownCompletes}: check that each still ` +
      'completes through LandscapeConstructionSiteBase.Complete, its hook, mod/Code/Hooks.lua',
  ],
  [
    body(BLAST_MINING, 'BlastMiningConstructionSite:EndProject').includes(
      'LandscapeConstructionSiteBase.Complete(self)',
    ) &&
      !body(BLAST_MINING, 'BlastMiningConstructionSite:Complete').includes(
        'LandscapeConstructionSiteBase.Complete',
      ),
    'a Blast Mining project no longer ends through LandscapeConstructionSiteBase.Complete, or ' +
      'calls it at a blast: check its hook, mod/Code/Hooks.lua',
  ],
  [
    body(NOTIFICATIONS, 'AddObjectToNotification').includes(
      'objects:insert(object, object_params)',
    ) &&
      !/IsValid|IsKindOf\(object/.test(body(NOTIFICATIONS, 'AddObjectToNotification')) &&
      body(NOTIFICATION_UI, 'NotificationGetItemObj').includes(
        'if item.obj then return item.obj end',
      ),
    'a notification no longer takes an entry that is no object, or tells entries apart by their ' +
      'obj: check the notifications of mod/Code/Projects.lua, mod/Code/Upgrades.lua and ' +
      'mod/Code/Waiting.lua',
  ],
  [
    body(IN_GAME, 'ViewObjectMars').includes(
      'if not IsValidPos(obj) and not IsValid(obj) then return end',
    ),
    'ViewObjectMars no longer takes a point: check ViewProject, mod/Code/Projects.lua',
  ],
  [
    body('CommonLua/Core/map.lua', 'ChangeCurrentMapSlot').includes(
      'if not map_slot or map_slot == GetCurrentMapSlot() then return end',
    ),
    'ChangeCurrentMapSlot no longer returns at once on the map in view: check ViewProject, ' +
      'mod/Code/Projects.lua',
  ],
  [
    body(NOTIFICATION_UI, 'XGameNotification:CycleItems').includes(
      'local index = self.last_cycle_idx or 0',
    ) &&
      flat(body(NOTIFICATION_UI, 'OnMsg.CurrentMapChangeDone')).endsWith(
        'RebuildNotifications()',
      ) &&
      /Msg\("CurrentMapChange",[^]*Msg\("CurrentMapChangeDone",/.test(
        body('CommonLua/Core/map.lua', 'ChangeCurrentMapSlot'),
      ),
    'a notification no longer counts its clicks in last_cycle_idx, or a change of map no longer ' +
      'draws it anew between its two messages: check cycles, mod/Code/Hooks.lua',
  ],
  [
    body(NOTIFICATIONS, 'AddObjectToNotification').includes(
      'Msg("AddNotificationObject", notification,',
    ) &&
      body('Lua/MarsNotifications.lua', 'CloseNotificationPopup').includes(
        'if ctrl ~= except and ctrl.popup then',
      ),
    'a notification no longer tells of a new entry, or a click on the map no longer spares one ' +
      'with no hover list: check OnMsg.AddNotificationObject, mod/Code/Hooks.lua',
  ],
  [
    body('Lua/MarsNotifications.lua', 'XMarsNotification:SelectItem').includes(
      'self.close_popup_on_leave = false',
    ) &&
      body('Lua/MarsNotifications.lua', 'XMarsNotification:ScheduleClosePopupCheck').includes(
        'if not self.close_popup_on_leave then return end',
      ),
    'a click on a notification no longer holds its hover list open through close_popup_on_leave: ' +
      'check cycles, mod/Code/Hooks.lua',
  ],
  [
    ['normal_priority', 'high_priority', 'urgent_priority'].every(icon =>
      file('Lua/XDef/ipBuilding.generated.lua').includes(
        `self:SetIcon("UI/IconsRemaster/IPButtons/${icon}.png")`,
      ),
    ),
    "the priority button's icons changed: check PRIORITY_ICONS, mod/Code/Header.lua",
  ],
  [
    body('Lua/Buildings/Building.lua', 'Building:TogglePriority').includes(
      'broadcast and not self:CanBuildOnlyOnce()',
    ) &&
      file('Lua/XDef/ipBuilding.generated.lua').includes(
        'context:CanBuildOnlyOnce()',
      ),
    'the priority button no longer drops its broadcast on a building built only once: check ' +
      'BuiltOnlyOnce, mod/Code/Controls.lua',
  ],
  [
    serviceHintBlanked.test(file('Lua/XDef/sectionDome.generated.lua')),
    "sectionDome's service row no longer blanks its hint under Policy_Services_DomeFocused: " +
      'check overridden on allow_service_in_connected, mod/Code/Settings.lua',
  ],
  [
    file('Lua/XDef/sectionWorkshifts.generated.lua').includes(
      'self:SetEnabled(not (building.HasAnyRobotShift and ' +
        'building:HasAnyRobotShift() and not building:HasShiftInState("open")))',
    ),
    'Heavy Workload no longer disables while every shift is a Robots one: check SetEnabled in ' +
      'OvertimeRow, mod/Code/Rows.lua',
  ],
  [
    file('Lua/XDef/sectionWorkshifts.generated.lua').includes(
      'local on = building.overtime',
    ),
    "Heavy Workload no longer draws its icon from the building's overtime alone: check " +
      'update in OvertimeRow, mod/Code/Rows.lua',
  ],
  [
    body('Lua/Buildings/Workplace.lua', 'Workplace:ToggleOvertime').includes(
      'if not old_overtime and ActiveLaws.Policy_HeavyWorkload_Protection then return end',
    ),
    'Workplace:ToggleOvertime no longer refuses only turning Heavy Workload on under ' +
      'Policy_HeavyWorkload_Protection: check change in OvertimeRow, mod/Code/Rows.lua, and the ' +
      'settle of overtime, mod/Code/Settings.lua',
  ],
  [
    sectionUpgrades.includes('if not obj:CanDisableUpgrade(id) or obj:IsUpgradeOn(id) then'),
    'sectionUpgrades no longer shows a built upgrade as working by CanDisableUpgrade and ' +
      'IsUpgradeOn: check gather in queued_upgrades, mod/Code/Settings.lua',
  ],
  [
    sectionUpgrades.includes('local cond = UIColony:IsUpgradeUnlocked(context:GetUpgradeID(i))'),
    'sectionUpgrades no longer offers only unlocked upgrades: check which upgrades UpgradeRows ' +
      'offers, mod/Code/Rows.lua, and the rows AddLocked puts among them, mod/Code/Locked.lua',
  ],
  [
    body(BUILDING, 'Building:ConstructUpgrade').includes(
      'if UIColony:IsUpgradeUnlocked(id) and not self:HasUpgrade(id) then',
    ),
    'a building no longer refuses an upgrade the colony has not unlocked ' +
      '(Building:ConstructUpgrade): check StartOn, mod/Code/Waiting.lua, and apply in ' +
      'queued_upgrades, mod/Code/Settings.lua',
  ],
  [
    ['UnlockUpgrade', 'IsUpgradeUnlocked'].every(name => body(UNLOCKS, `UpgradeUnlocks:${name}`)) &&
      body(UNLOCKS, 'UpgradeUnlocks:UnlockUpgrade').includes('Msg("UpgradeUnlocked", id, self)') &&
      body(UNLOCKS, 'UpgradeUnlocks:IsUpgradeUnlocked').includes(
        'self.force_locked_upgrades and self.force_locked_upgrades[id]',
      ),
    'an upgrade unlocked no longer sends UpgradeUnlocked, or one locked by force no longer stays ' +
      'locked (Lua/UpgradeUnlocks.lua): check what runs StartWaiting, mod/Code/Hooks.lua, and ' +
      'UnlockingTech, mod/Code/Locked.lua',
  ],
  [
    flat(body('CommonLua/Savegame.lua', 'UnpersistGame')).includes(
      'FixupSavegame(metadata, LoadData) ' +
        '--@@@msg PostLoadGame, metadata, version - fired after LoadGame and with fixups.',
    ),
    'the game no longer sends PostLoadGame once it has brought a save up to date: check what ' +
      'runs StartWaiting on a load, mod/Code/Hooks.lua',
  ],
  [
    byCode.join(' ') === 'DeepSpaceScanning:ReconCenter_Slot3 ReconCenter:ReconCenter_Slot2' &&
      count(techs, 'if AsteroidsNeverLeave107 then UIColony:UnlockUpgrade("') === byCode.length,
    `the techs that unlock an upgrade by code are ${byCode.join(' ') || 'gone'}, or do so in ` +
      'another game: check UNLOCKED_BY_CODE and UnlockingTech, mod/Code/Locked.lua',
  ],
  [
    /state == "locked" then(?:(?!elseif state).)*if context\.Unknown and not in_editor then/.test(
      flat(file('Lua/XDef/XTechNode.generated.lua')),
    ) &&
      body('Lua/TechTree.lua', 'Tech:IsVisibleOnMap').includes(
        'return GetTechState(self.id, UIPlayer) ~= "hidden"',
      ),
    'the tech tree no longer leaves a hidden tech out, or draws a locked one as unknown by its ' +
      'Unknown: check IsSecret, mod/Code/Locked.lua',
  ],
  [
    body('Lua/Research.lua', 'Research:TechAvailableCondition').includes(
      'return (tech.Mystery or current_mystery) == current_mystery and tech:Condition()',
    ),
    'TechAvailableCondition no longer says a tech is in this game by its mystery and its ' +
      'Condition: check UnlockingTech, mod/Code/Locked.lua',
  ],
  [
    file('Lua/XDef/Infopanel.generated.lua').includes('\tMargins = box(0, 80, -8, 130),'),
    "an infopanel's margins are no longer 80 above and 130 below: check LEAST_BOTTOM, " +
      'mod/Code/Locked.lua, against the room a gamepad hint list or the HUD takes there',
  ],
  [
    body(NOTIFICATION_UI, 'XGameNotification:SelectItem').includes('return self:ViewItem(item)') &&
      body(NOTIFICATION_UI, 'XGameNotification:ViewItem').includes(
        'procall(ViewFunc, notification, obj, item)',
      ) &&
      count(file(NOTIFICATION_UI), 'self:CycleItems(-1)') === 2,
    'a click on a notification no longer goes through CycleItems, backwards by -1, then ViewFunc ' +
      'with the entry: check CycleStarted, mod/Code/Waiting.lua, and its hook, mod/Code/Hooks.lua',
  ],
  [
    file('CommonLua/Features/LockablePreset.lua').includes(
      'Msg("PresetLockStateChanged", preset, old_state, state, owner)',
    ),
    'a tech revealed no longer sends PresetLockStateChanged with the tech first: check what ' +
      'refreshes an open panel as one is, mod/Code/Locked.lua',
  ],
  [
    /if not MainMap and map\.City then[^]*?Msg\("CityStart", MainCity\)/.test(
      file('Lua/_init.lua'),
    ) &&
      /function OnMsg\.NewGame\(\)\s+Colony:new\(UIColony\)/.test(file('Lua/Colony.lua')) &&
      [...files.values()].join('\n').match(/\bMsg\("CityStart"/g)?.length === 1,
    'CityStart is no longer sent once per new game, its colony made: check StartColony, ' +
      'mod/Code/Defaults.lua',
  ],
  [
    /return nil, AccountStorage\.ModPersistentData and AccountStorage\.ModPersistentData\[mod\.id\]/.test(
      body('CommonLua/Modding/Mod.lua', 'ReadModPersistentData'),
    ) &&
      /return "data must be a string\/pstr"[^]*#data > max_data_length[^]*SaveAccountStorage\(/.test(
        body('CommonLua/Modding/Mod.lua', 'WriteModPersistentData'),
      ),
    "a mod's storage no longer takes a string, answers an error for one too long, or gives it " +
      'back: check ReadKept and Keep, mod/Code/Defaults.lua',
  ],
  [
    /g_Tutorial = \{[^]*?ChangeMap\(def\.map\)/.test(body('Lua/Tutorial.lua', 'StartTutorial')),
    'a tutorial no longer sets g_Tutorial before its map is made: check Keeps, ' +
      'mod/Code/Defaults.lua',
  ],
  [
    /if crop and IsCropAvailable\(crop\) then/.test(
      body('Lua/Buildings/Farm.lua', 'FarmBase:GetInfopanelSelectorItems'),
    ) &&
      /self:GetCropPresets\(\)[^]*min_terraforming_param1/.test(
        body('Lua/Buildings/TerraformingBuilding.lua', 'VegetationPlant:GetInfopanelSelectorItems'),
      ) &&
      /GetPresetLockStateAndText\(recipe, self\.player\)\s+local enabled = state == "enabled"/.test(
        body(
          'Lua/Buildings/RecipeProductionBuilding.lua',
          'RecipeProductionBuilding:GetInfopanelSelectorItems',
        ),
      ),
    "a farm's, a plant building's or a recipe building's picker no longer offers what it did: " +
      'check the offered of selected_crop, harvest_type and selected_recipes, ' +
      'mod/Code/Settings.lua',
  ],
  [
    [
      'SchoolTraitsCombo(self)',
      'IsTechResearched("InterplanetaryLearning")',
      'BuildingTraitsCombo(self, const.SchoolExtraTraits)',
      'IsTechResearched("DreamSimulation")',
      '{{value = "Dreamer"',
    ].every(text => schoolPicker.includes(text)) &&
      schoolPicker.split('FillTraitSelectorItems(').length === 4 &&
      body('Lua/X/InfopanelItems.lua', 'FillTraitSelectorItems').includes(
        'if IsTraitAvailable(trait) then',
      ),
    "a School's picker no longer offers the traits it did: check OfferedTrait, " +
      'mod/Code/Settings.lua',
  ],
  [
    appliesByMessage,
    'the mod options applied no longer send ApplyModOptions: the panel follows the option Locked ' +
      'Upgrades on it (mod/Code/Locked.lua), and the stuck sites theirs (mod/Code/Stuck.lua)',
  ],
  [
    readsDefaults,
    "the game no longer reads a mod's options from its metadata's default_options: check " +
      'mod/metadata.lua, mod/items.lua, Level, mod/Code/Locked.lua, Keeps, ' +
      'mod/Code/Defaults.lua, and the options of mod/Code/Stuck.lua',
  ],
  [
    takesPlainTexts,
    'a mod option may now take translated texts, or a choice no longer stores its label: see ' +
      "whether mod/items.lua's texts can be translated, keeping every value LEVELS reads, " +
      'mod/Code/Locked.lua',
  ],
  [
    ['"_01", "_02"', '"_01", "_03"'].every(swap =>
      sectionUpgrades.includes(`string.gsub(icon,${swap})`),
    ),
    "sectionUpgrades no longer swaps an upgrade icon's _01 for _02 or _03: check the icon in " +
      'DrawUpgrade, mod/Code/Rows.lua',
  ],
  [
    [
      '"<description><newline><newline><status>"',
      'obj:GetCostsTArray(upgrade_id, obj:IsUpgradeBeingConstructedAndCanceled(upgrade_id))',
      'T(7516, "Upgrade construction cost: ") .. costs',
      'T(11433, "Available resources: ") .. available',
    ].every(text =>
      body('Lua/Buildings/UpgradableBuilding.lua', 'UISetupUpgradeButtonRollover').includes(text),
    ),
    "the game's upgrade rollover no longer reads description, then cost and available " +
      'resources: check QueuedRollover, mod/Code/Rows.lua',
  ],
  [
    /IsKindOf\(SelectedObj, "UpgradableBuilding"\) then\s+ReopenSelectionXInfopanel/.test(
      body('Lua/UpgradeUnlocks.lua', 'RefreshUpgradeInfopanel'),
    ) &&
      /DefineClass\.Building = \{\s*__parents = \{[^}]*"UpgradableBuilding"/.test(
        file('Lua/Buildings/Building.lua'),
      ),
    "an upgrade unlocked or locked no longer reopens a site's panel (UpgradeUnlocks.lua, " +
      "Building's parents): refresh UpgradeRows on UpgradeUnlocked and UpgradeLocked, " +
      'mod/Code/Rows.lua',
  ],
  [
    storageDepot.includes('local StorageDepotModes = { "store", "auto", "stockpile", "remove" }'),
    "the depot's resource row no longer cycles Store, Auto, Stockpile, Remove: check modes on " +
      'storage_modes, mod/Code/Settings.lua',
  ],
  [
    storageDepot.includes('for _, res in ipairs(params.forbidden_resources) do') &&
      storageDepot.includes('for _, res in ipairs(self.copy_forbidden_resources) do'),
    'the universal depot no longer reads forbidden_resources as a list of resources: check ' +
      'write on storage_modes, mod/Code/Settings.lua',
  ],
  [
    body('Lua/XDef/ipWasteRockSite.generated.lua', 'ipWasteRockSite:Init').includes(
      '\tcontextResourceAcceptToggles:new(nil, parent, context)',
    ) &&
      file('Lua/XDef/sectionMultiResourceStorage.generated.lua').includes(
        'IsKindOfClasses(context, "MultiResourceDepotBase", "UniversalStorageDepotBase", ' +
          '"MechanizedDepot") and context.show_depot_details',
      ),
    "the dump or the multi-resource depot shows its storage rows under another condition: " +
      'check when on storage_modes, mod/Code/Settings.lua',
  ],
  [
    body('Lua/Buildings/StorageDepot.lua', 'StorageDepot:SetResStorageMode').includes(
      'if mode == "remove" and has_requests then return end',
    ),
    'Remove on a depot with requests now records the mode in storage_modes: check gather on ' +
      'storage_modes, mod/Code/Settings.lua, and the PendingRemoval hook, mod/Code/Hooks.lua',
  ],
  [
    !body('Lua/WasteRock.lua', 'WasteRockDumpSite:CreateResourceRequests').includes('"remove"'),
    "the dump's requests now take a pending removal themselves: drop the PendingRemoval hook, " +
      'mod/Code/Hooks.lua',
  ],
  [
    body('Lua/Buildings/MultiResourceDepot.lua', 'MultiResourceDepotBase:RegisterResourceRequest')
      .includes('self:ApplyResStorageMode(resource)') &&
      body('Lua/Buildings/MultiResourceDepot.lua', 'MultiResourceDepotBase:ApplyResStorageMode')
        .includes('modes[resource] == "remove"'),
    "a multi-resource depot's requests no longer take a pending removal as they are created: " +
      'check gather on storage_modes, mod/Code/Settings.lua, and the PendingRemoval hook, ' +
      'mod/Code/Hooks.lua',
  ],
  [
    body('Lua/Buildings/MultiResourceDepot.lua', 'MultiResourceDepotBase:Init').includes(
      'table.copy(self.storable_resource_groups)',
    ) &&
      body('Lua/Buildings/MultiResourceDepot.lua', 'MultiResourceDepotBase:CreateResourceRequests')
        .includes('self.storable_resources = self:ExpandStorableResources()'),
    "a multi-resource depot no longer lists its template's resource groups expanded: check " +
      'DepotResources, mod/Code/Settings.lua',
  ],
  [
    [
      'not self:IsStoring(res) then\n\t\treturn "remove"',
      'self.storage_modes[res] or "auto"',
    ].every(text =>
      body('Lua/Buildings/StorageDepot.lua', 'StorageDepot:GetResStorageMode').includes(text),
    ),
    "the depot's resource mode no longer reads Remove from refused resources, then " +
      'storage_modes, then Auto: check DepotMode, mod/Code/Settings.lua',
  ],
  [
    [
      'GroupResourceIds[context.group.id]  or context.group.id == "other_resources"',
      'not (context.group.id == "other_resources" and #context.ip_calculated_resources == 1)',
    ].every(text => sectionResourceGroupStorage.includes(text)),
    "the depot's storage section no longer shows only the known resource groups, each titled " +
      'but a lone group of other resources: check ResourceRows, mod/Code/Rows.lua',
  ],
  [
    sectionStorageRow.includes('shortcut == "ButtonX" and self.context[1].storage_row_hint'),
    "the depot's resource row no longer sets every resource on the gamepad's X under " +
      'storage_row_hint: check all on ResourceRow, mod/Code/Rows.lua',
  ],
  [
    stationCycle.test(station) &&
      body('Lua/Buildings/Station.lua', 'Station:ToggleAcceptResource').includes('idx % #'),
    "the station's resource row no longer cycles Balance, Stockpile, Remove: check modes on " +
      'transport_states, mod/Code/Settings.lua',
  ],
  [
    [
      'if not self:IsResourceEnabled(res_id) then\n\t\treturn "disabled"',
      'return self.transport_policy[res_id] or "balance"',
    ].every(text => body('Lua/Buildings/Station.lua', 'Station:GetTransportState').includes(text)),
    "the station's transport state no longer reads Disabled from refused resources, then " +
      'transport_policy, then Balance: check StationState, mod/Code/Settings.lua',
  ],
  [
    /DefineClass\.Station = \{[^]*?\n\tstorage_row_hint = false,/.test(station) &&
      sectionStorageRow.includes(
        'if context[1].storage_row_hint then\n\t\tlocal hint, hint_gamepad = ' +
          'context[1]:GetStorageRowHints()',
      ),
    "the station's resource row no longer keeps sectionStorageRow's own hints (storage_row_hint " +
      'false): check the hints in ResourceRow, mod/Code/Rows.lua',
  ],
  [
    body('Lua/Buildings/Station.lua', 'Station:GetResDesiredAmount').includes(
      'return req:GetDesiredAmount()',
    ) &&
      body(
        'Lua/Buildings/MultiResourceCubeVisuals.lua',
        'MultiResourceCubeVisuals:RegisterResourceRequest',
      ).includes('nil, self.desired_amount)') &&
      body('Lua/Buildings/StorageDepot.lua', 'StorageDepot:GetResModeDesiredAmount').includes(
        'return self.desired_amount',
      ) &&
      body('Lua/Buildings/StorageDepot.lua', 'StorageDepot:SetDesiredAmount').includes(
        'Clamp(amount, 0, self:GetMaxStorageForAnyOneResource())',
      ),
    "the station's per-resource desired amount is no longer its desired_amount, clamped to " +
      'GetMaxStorageForAnyOneResource: check StationDesired, mod/Code/Settings.lua',
  ],
  [
    body('Lua/Buildings/StorageDepot.lua', 'MechanizedDepot:GameInit').includes(
      'local resource = self.storable_resources[1]\n\tself.resource = resource',
    ) &&
      body(
        'Lua/Buildings/MultiResourceCubeVisuals.lua',
        'MultiResourceCubeVisuals:GetMaxStorage',
      ).includes('if self.max_storage_per_resource then\n') &&
      body('DLC/alan/Code/Buildings/FreightStation.lua', 'FreightStationBase:AddPart').includes(
        'self:SetBase("max_storage_per_resource", ' +
          'self:GetClassValue("max_storage_per_resource") * lines)',
      ),
    "a depot's capacity no longer comes from its first resource, its amount per resource or else " +
      "its columns, or a freight station's lines: check MaxStorage, mod/Code/Rows.lua",
  ],
  [
    body(
      'Lua/Buildings/MultiResourceDepot.lua',
      'MultiResourceDepotBase:ApplyResStorageMode',
    ).includes(
      'if modes and modes[resource] == "remove" then\n\t\tmodes[resource] = nil\n\t\t' +
        'self:SetAcceptResource(resource, false',
    ) &&
      body(
        'Lua/Buildings/MultiResourceDepot.lua',
        'MultiResourceDepotBase:RegisterResourceRequest',
      ).includes('self:ApplyResStorageMode(resource)'),
    'a station no longer refuses a resource whose request is created under a pending "remove" ' +
      'in storage_modes: check transport_states and StationState, mod/Code/Settings.lua',
  ],
  [
    body('Lua/Buildings/Station.lua', 'Station:SetAcceptResourceState').includes(
      'for _, station in ipairs(self.city.labels.Station) do',
    ) &&
      body('Lua/Buildings/ConstructionSite.lua', 'ConstructionSite:AddToCityLabels').includes(
        'self.city:AddToLabel(class .. suffix, self)',
      ),
    "the station's Ctrl+click no longer reaches every Station, or a site no longer joins its " +
      "template's label: check broadcast on transport_states, mod/Code/Settings.lua, and " +
      'LabelSites, mod/Code/Core.lua',
  ],
  [
    [
      'or table.copy(TransportableResourceIds)',
      'if IsGameRuleActive("NoTerraforming") then',
      'table.remove_entry(self.active_resource_groups, "Seeds")',
    ].every(text => body('Lua/Buildings/Station.lua', 'Station:Init').includes(text)),
    "the station's resource list no longer comes from every transportable resource, Seeds left " +
      'out under NoTerraforming: check StationResources, mod/Code/Settings.lua',
  ],
  [
    [
      'hide_expand = #context.ip_calculated_resources <= 1 or context.hide_ip_res_expansion',
      'child ~= section and child.Expanded then\n\t\t\t\tchild:SetExpanded(false)',
      'SetLastExpandedResourceGroup(section.group_id)',
    ].every(text => contextResourceAcceptToggles.includes(text)) &&
      [
        'if not expand_all and g_LastExpandedResourceGroup then',
        'target_win = target_win or sections[1]',
      ].every(text =>
        body('Lua/Resources.lua', 'ApplyStoredResourceGroupExpansion').includes(text),
      ),
    "the storage section's groups no longer open one at a time, the last one opened or the " +
      'first: check ResourceGroupTitle and ResourceRows, mod/Code/Rows.lua',
  ],
  [
    body('Lua/Buildings/Community.lua', 'Community:OpenFilterTraits') === openFilterTraits &&
      body('Lua/XDef/DomeTraits.generated.lua', 'DomeTraits:Close').includes(
        'SetCamera(table.unpack(DomeTraitsCameraParams))',
      ),
    "the dome's Filter by Traits button opens the dialog with other steps " +
      '(Community:OpenFilterTraits, DomeTraits:Close): check OpenTraitsFilter, ' +
      'mod/Code/TraitsFilter.lua',
  ],
  [
    applySteps.every((at, i) => at > (applySteps[i - 1] ?? -1)),
    "the traits filter dialog's APPLY no longer writes the dome's traits_filter, then calls its " +
      'ApplyTraitsFilter: check ApplyTraitsFilter in SITE_METHODS, mod/Code/Hooks.lua, and apply ' +
      'on traits_filter, mod/Code/Settings.lua',
  ],
  [
    body('Lua/Traits.lua', 'CycleFilterTraits').includes('UICity.labels.Community') &&
      ['ActionId = "prev"', 'ActionId = "next"'].every(id => domeTraits.includes(id)),
    "the traits filter dialog's PREVIOUS/NEXT DOME no longer cycle the built domes, or changed " +
      'their action ids: check OpenTraitsFilter, mod/Code/TraitsFilter.lua',
  ],
  [
    /ActionId = "apply",[^]*?if not host\.context:CanApplyFilter\(category\) then\s*return "disabled"/.test(
      domeTraits,
    ) &&
      body('Lua/Traits.lua', 'TraitsObject:WaitAskToApplyTraitsFilter').includes(
        'if self:CanApplyFilter() then',
      ),
    "the traits filter dialog's APPLY changed its action id, or it or CLOSE's question no longer " +
      'follows CanApplyFilter: check SetForAll, mod/Code/TraitsFilter.lua',
  ],
  [
    body('Lua/Traits.lua', 'TraitsObject:GetDomeName').includes(
      'local name = self.dome:GetDisplayName()\n\treturn GetCargoSumTitle(name)',
    ) && domeTraits.includes('"<DomeName>"'),
    "the traits filter dialog's header no longer shows its dome's display name through " +
      'TraitsObject:GetDomeName: check SetForAll, mod/Code/TraitsFilter.lua',
  ],
  [
    body('Lua/XDef/PropDomeFilter.generated.lua', 'PropDomeFilter:OnMouseButtonDoubleClick')
      .includes('OpenCommandCenter({dome = obj.dome') &&
      propDomeFilter.includes(
        'shortcut == "ButtonX" then\n\t  return self:OnMouseButtonDoubleClick(nil, "L")',
      ),
    "a trait's double-click or gamepad X no longer opens the Command Center on the dialog's dome " +
      "through PropDomeFilter:OnMouseButtonDoubleClick: check the traits guard, mod/Code/Hooks.lua",
  ],
  [
    [
      'local gamepad_hint = T(7580, "<DPadLeft> Change value <DPadRight>")',
      'gamepad_hint = gamepad_hint .. T(7776, "<newline><ButtonX> to select colonists")',
      'hint = T(7777, "<left_click><left_click> to select colonists")',
    ].every(text => traits.includes(text)) &&
      ['context:GetProperties()', 'GetDialogModeParam(parent).items(context)'].every(text =>
        file('Lua/XDef/FilterTable.generated.lua').includes(text),
      ) &&
      body('CommonLua/X/XDef.lua', 'XContentTemplate:Init').includes('self:RequestRespawn()') &&
      ['if self.request_respawn then', 'self:RespawnContent()'].every(text =>
        body('CommonLua/X/XDef.lua', 'XContentList:Measure').includes(text),
      ),
    "a trait's select colonists line, or how or when the dialog lists categories and traits, " +
      'changed: check DropSelectHints, mod/Code/TraitsFilter.lua',
  ],
  [
    body('CommonLua/X/XDialog.lua', 'XDialog:Done').includes('Msg("DialogClose", self, result)'),
    'a dialog closing no longer sends DialogClose: check OnMsg.DialogClose, ' +
      'mod/Code/TraitsFilter.lua',
  ],
  [
    ['Layer = "XHideInGameInterfaceLayer"', 'Layer = "XPauseLayer"'].every(text =>
      body('Lua/XDef/DomeTraits.generated.lua', 'DomeTraits:Init').includes(text),
    ),
    'the traits filter dialog no longer pauses the game or hides its interface, so a save can ' +
      "happen while it is open: strip a site's traits_filter and labels on load " +
      '(OpenTraitsFilter, mod/Code/TraitsFilter.lua)',
  ],
  [
    [
      'RolloverText = T(363,',
      'RolloverTitle = T(362,',
      'self:SetRolloverHint(T{10947, "<left_click><hint> Activate", hint = hint})',
      'OnPressParam = "OpenFilterTraits",\n\t\t\t' +
        'Icon = "UI/IconsRemaster/IPButtons/colonists_accept.png"',
    ].every(text => sectionDome.includes(text)) &&
      file('Lua/XDef/ipBuilding.generated.lua').includes(
        'local cond = context.life_support\n\t\t\tif cond then\n\t\t\t\tsectionDome:new',
      ),
    "the dome's Filter by Traits button changed its texts, icon or condition (sectionDome, " +
      'ipBuilding): check TraitsFilterButton, mod/Code/Header.lua, TraitsFilterControl, ' +
      'mod/Code/TraitsFilter.lua, and Shelters, mod/Code/Settings.lua',
  ],
  [
    [
      'RolloverText = T(13561,',
      'RolloverTitle = T(362,',
      'self:SetRolloverHint(T{10947, "<left_click><hint> Activate", hint = hint})',
      'OnPressParam = "OpenFilterTraits",\n\t\t\t' +
        'Icon = "UI/IconsRemaster/IPButtons/colonists_accept.png"',
      'self:SetRolloverTitle(T(364,',
      'self:SetTitle(T(8735,',
      'self:SetTitle(T(8736,',
      'self:SetRolloverText(T(13568,',
      'self:SetRolloverText(T(13571,',
    ].every(text => sectionHabitat.includes(text)) &&
      file('Lua/XDef/ipBuilding.generated.lua').includes(
        'if IsContextOfKind(context, "MicroGHabitatBase") then\n\t\t\tsectionMicroGHabitat:new',
      ),
    "a Habitat's Filter by Traits button or Immigration row changed its texts, icon or condition " +
      '(sectionMicroGHabitat, ipBuilding): check TraitsFilterButton, mod/Code/Header.lua, and ' +
      'Shelters, PolicyText and accept_colonists, mod/Code/Settings.lua',
  ],
  [
    count(sectionHabitat, 'InfopanelButton:new(') === 1 &&
      count(sectionHabitat, 'InfopanelActiveSection:new(') === 1,
    "a Habitat's panel (sectionMicroGHabitat) has another control beside Filter by Traits and " +
      'Immigration: check whether a policy a Dome has reaches it (class, mod/Code/Settings.lua)',
  ],
  [
    traits.includes('T(13926, "Dome/Habitat")'),
    "the game's text for a Dome or a Habitat, Dome/Habitat, is gone from Lua/Traits.lua: name " +
      'what a policy reaches with another (broadcast_name, mod/Code/Settings.lua)',
  ],
  [
    copyParams.length > 0 && !copyParams.some(text => text.includes('traits_filter')),
    "the game now copies a dome's traits_filter itself: check gather and apply on traits_filter, " +
      'mod/Code/Settings.lua',
  ],
  [
    body('Lua/X/Infopanel.lua', 'CopyBuilding').includes('copy_params = copy_params,') &&
      body('Lua/Construction/Construction.lua', 'ConstructionController:Place').includes(
        'instance.copy_params = self.copy_params',
      ) &&
      body('Lua/Buildings/ConstructionSite.lua', 'PlaceConstructionSite').includes(
        'Msg("ConstructionSitePlaced", site,',
      ),
    "a site placed from a copy no longer holds the copy's table, or is no longer announced by " +
      'ConstructionSitePlaced: check OnMsg.ConstructionSitePlaced, mod/Code/Hooks.lua',
  ],
  [
    body('Lua/X/Infopanel.lua', 'CopyBuilding').includes('copy_params.is_copy = true'),
    'the Copy button no longer marks its copy is_copy, so a Copy keeps the uplink: check the drop ' +
      'in OnMsg.ConstructionSitePlaced, mod/Code/Hooks.lua, and the marks smoke/check.lua and ' +
      'smoke/uplink.lua set',
  ],
  [
    flat(body('Lua/Construction/Construction.lua', 'ConstructionController:Place')).includes(
      'if self.copy_params then bld:ApplyCopyParams(self.copy_params) end',
    ),
    'a building that stands as soon as it is placed no longer takes the copy its construction ' +
      'controller holds, so it misses its default: check the InstantDefault hook, ' +
      'mod/Code/Hooks.lua',
  ],
  [
    count(body('Lua/Sequences/SA_Gameplay.lua', 'TryPlaceObject'), ':Place(class_name,') === 2 &&
      body(
        'Lua/Construction/Construction.lua',
        'ConstructionModeDialog:OnMouseButtonDown',
      ).includes(':Place(nil,') &&
      body(
        'Lua/Construction/LayoutConstruction.lua',
        'LayoutConstructionController:PlaceCursors',
      ).includes('controller:Place(false,'),
    "naming the building to ConstructionController:Place no longer tells a script's placement " +
      "from the player's, so a default goes to the wrong one: check the InstantDefault hook, " +
      'mod/Code/Hooks.lua',
  ],
  [
    body('Lua/Buildings/Building.lua', 'Building:Rebuild').includes('params.rebuild = self'),
    'the site of a rebuild no longer names its ruin in rebuild, so it can start from a default: ' +
      'check StartFromDefault, mod/Code/Defaults.lua',
  ],
  [
    /count_as_bld = template\.count_as_building or IsKindOf\(self, "StorageDepot"\)\s*\n/.test(
      body('Lua/Buildings/BaseBuilding.lua', 'BaseBuilding:CanCopy'),
    ) &&
      body('Lua/Buildings/BaseBuilding.lua', 'ResolveBaseBuildingTemplate').includes(
        'class_name = obj.class',
      ),
    "CanCopy no longer refuses a depot's site, or no longer resolves a class's template from its " +
      'name: if a depot site copies without the mod, drop the CanCopy hook, mod/Code/Hooks.lua',
  ],
  [
    flat(body(plants, 'OpenFarmBase:GetPlantHexes')).includes(
      'if map:IsPassable(HexToWorld(cur_pos:x(), cur_pos:y())) then',
    ) &&
      flat(body(plants, 'ForestationPlantBase:GetPlantHexes')).includes(
        'self.plant_hexes = GetHexesInCircle(self, self:GetForestationRange())',
      ),
    'a plant building picks the hexes it plants another way (GetPlantHexes): check PlantHexes, ' +
      'mod/Code/Core.lua',
  ],
  [
    flat(
      body('Lua/Buildings/ThreeHarvestTypesBuilding.lua', 'ThreeHarvestTypesBuilding:Init'),
    ).replace(/^[^)]*\) /, '') ===
      'self.harvest_type = {} self.harvest_type[1] = self:GetDefaultHarvestTypeId() ' +
        'self.harvest_type[2] = self.no_harvest_type_id ' +
        'self.harvest_type[3] = self.no_harvest_type_id',
    'a plant building or a ranch starts with other harvests, or with another count of slots ' +
      '(ThreeHarvestTypesBuilding:Init): check initial on harvest_type, mod/Code/Settings.lua, ' +
      'and HARVEST_SLOTS, mod/Code/Rows.lua',
  ],
  [
    ['sectionCrop', 'sectionVegetationPlant', 'sectionPasture'].every(name =>
      flat(file(`Lua/XDef/${name}.generated.lua`)).includes(
        'Id = "idCropProduction", Dock = "right", VAlign = "center", FoldWhenHidden = true, ' +
          'TextStyle = "FarmCropLine", Translate = true, Text = T(',
      ),
    ),
    "a harvest slot's output text looks another way (idCropProduction in sectionCrop, " +
      'sectionVegetationPlant or sectionPasture): check AddHarvestParts, mod/Code/Rows.lua',
  ],
  [
    body('Lua/SupplyGrid.lua', 'SupplyGridObject:SupplyGridConnectElement').includes(
      'dome:AddToLabel("SupplyGridBuildings", self)',
    ) &&
      file('Lua/Buildings/WaterReclamation.lua').includes(
        'SetLabelModifier("SupplyGridBuildings", WaterReclamationSpireModifierId, mod',
      ),
    'the Water Reclamation Spire lowers water use by another label than SupplyGridBuildings: ' +
      'check Labels, mod/Code/Core.lua',
  ],
  [
    ['T(12633,', 'T(484355656658,'].every(id =>
      file('Lua/XDef/sectionVegetationPlant.generated.lua').includes(id),
    ) &&
      ['T(12639,', 'T(12640,', 'T(12641,', 'T(12642,'].every(id =>
        file('Lua/XDef/sectionPasture.generated.lua').includes(id),
      ),
    'the plant or breed slots have other hints (sectionVegetationPlant, sectionPasture): check ' +
      'the ids in HarvestRows, mod/Code/Rows.lua',
  ],
  [
    flat(body(rocketBuilding, 'RocketBuildingBase:GameInit')) === rocketPlacer &&
      flat(body(rocketBuilding, 'RocketBuildingBase:GetConstructionRocketEntity')) ===
        'function RocketBuildingBase:GetConstructionRocketEntity() local construction_class = ' +
          'self.construction_rocket_class if construction_class then return construction_class ' +
          'end return GetRocketClass()',
    "a rocket's building places its rocket in another way (RocketBuildingBase): check Places, " +
      'PlacedBy and ApplyExtras, mod/Code/Core.lua',
  ],
  [
    flat(body('Lua/Buildings/RoverBuilding.lua', 'BaseRoverBuilding:GameInit')) === roverPlacer,
    "a rover's building places its rover in another way (BaseRoverBuilding:GameInit): check " +
      'Places, PlacedBy and ApplyExtras, mod/Code/Core.lua',
  ],
  [
    placers.join(' ') === 'BaseRoverBuilding RocketBuildingBase',
    `the buildings that delete themselves in their GameInit are now ${placers.join(', ')}: ` +
      'what a site sets is lost with one Places does not know, mod/Code/Core.lua',
  ],
  [
    flat(body(rocket, 'UniversalRocketBase:AddToCityLabels')).replace(/^[^)]*\) /, '') ===
      'self.city:AddToLabel("AllRockets", self) ' +
        'self.city:AddToLabel("UniversalRocketBase", self) ' +
        'self.city:AddToLabel(self.RocketType, self)',
    'a rocket joins other labels (UniversalRocketBase:AddToCityLabels): copy them into Labels, ' +
      'mod/Code/Core.lua',
  ],
  [
    [
      ...new Set(
        body('Lua/Buildings/Building.lua', 'Building:ApplyCopyParams').match(/params\.\w+/g),
      ),
    ].join(' ') === 'params.priority params.name',
    'the game applies other keys of a copy to any building (Building:ApplyCopyParams): check ' +
      'that a rocket takes them too, ApplyExtras, mod/Code/Core.lua',
  ],
  [
    ['self.landed = true', 'self.accept_requester_connects = true', 'self:ConnectTaskRequesters()']
      .every(line => body(rocket, 'UniversalRocketBase:StartDroneControl').includes(line)) &&
      body('Lua/Buildings/DroneControl.lua', 'DroneControl:SetWorkRadius')
        .includes('if radius == self.work_radius then return end'),
    'a rocket connects to what is in its range in another way (StartDroneControl, ' +
      'SetWorkRadius): check how UIWorkRadius applies, mod/Code/Settings.lua',
  ],
  [
    body(rocket, 'UniversalRocketBase:IsRocketLanded').includes('command == "CmdWaitOrder"'),
    'a rocket waiting for orders no longer counts as landed (IsRocketLanded): check the command ' +
      'RefuelRow gives the site, mod/Code/Rows.lua',
  ],
  [
    body(rocket, 'UniversalRocketBase:SetFlightData').includes('self.refuel_disabled = false') &&
      flat(body(rocket, 'UniversalRocketBase:GetFuelResourceRequest')).includes(
        'if not self.arrival_loc then return self:IsPlayerControlled() and not ' +
          'self:IsSpecialAutomode() and amount or 0 end',
      ),
    'a rocket with no destination no longer takes fuel by itself, or keeps refusing it once it ' +
      'has one: check whether refuel_disabled is still worth a row, mod/Code/Settings.lua',
  ],
  [
    file('Lua/XDef/ipBuilding.generated.lua').includes(
      'IsKindOfClasses(context, "StorageDepot", "MechanizedDepot", "Elevator") and not ' +
        'IsKindOf(context, "UniversalRocketBase")',
    ),
    "the panel shows Shuttle Access on other buildings (ToggleLRTService's button in " +
      'ipBuilding): check class and except on user_include_in_lrt, mod/Code/Settings.lua',
  ],
  [
    !sectionStorageRow.includes('OnAltActivate'),
    "the depot's resource row now takes a right click: give ResourceRow's control alt, " +
      'mod/Code/Rows.lua',
  ],
  [
    flat(body(shifts, 'ShiftsBuilding:CloseShift')).includes(
      'if self:AreAllShiftsClosed() then self:SetUIWorking(false) end',
    ) &&
      flat(body(shifts, 'ShiftsBuilding:OpenShift')).includes(
        'if all_closed then self:SetUIWorking(true) end',
      ) &&
      flat(body(shifts, 'ShiftsBuilding:OnSetUIWorking')).includes(
        'if work and self:AreAllShiftsClosed() then self:OpenShift(2) end',
      ) &&
      trainingPower.includes('Building.OnSetUIWorking(self, work)') &&
      !/ShiftsBuilding\.OnSetUIWorking|OpenShift/.test(trainingPower) &&
      flat(
        body('DLC/alan/Code/RobotWorkplace.lua', 'RobotWorkplace:EnforceMachineDomeShifts'),
      ).includes(
        'if self:CanUseRobots() then self:SetShiftRobots(shift, true) else ' +
          'self:CloseShift(shift) end',
      ),
    'closing the last shift, opening one while all are closed, or turning a building on then ' +
      'changes its shifts or power in another way: StoreShifts, PowerShifts and OpenShifts, ' +
      "mod/Code/Shifts.lua, and ui_working's apply, mod/Code/Settings.lua",
  ],
];

for (const [holds, text] of pins) {
  if (!holds) {
    failures.push(text);
  }
}

// The game's rules the mod follows whole, each group pinned by a hash of its functions: what a law,
// a bonus, or a place where only Robots work makes of the shifts a site chose (SettleShifts), what
// a click makes of them, and what a building does of its closed slots.
const laws = 'Lua/Factions/Laws.lua';
const workplaces = 'Lua/Buildings/Workplace.lua';
const training = 'Lua/Buildings/TrainingBuilding.lua';
const residence = 'Lua/Buildings/Residence.lua';
const robots = 'DLC/alan/Code/RobotWorkplace.lua';
const elevator = 'Lua/Buildings/Elevator.lua';

const robotShifts = file(robots);
const cycle = robotShifts.slice(
  robotShifts.indexOf('CycleWorkshiftState = function('),
  robotShifts.indexOf('GetWorkshiftUIRow = function('),
);

const groups: { what: string; texts: string[]; hash: string; check: string }[] = [
  {
    what: 'Night Shift Protection',
    texts: [
      body(laws, 'BanWorkplaceNightShift'),
      body(laws, 'IsNightShiftLawAffected'),
      body(laws, 'UpdateNightShiftBan'),
      body(laws, 'OnMsg.ConstructionComplete'),
      body(robots, 'IsColonistShiftBanned'),
    ],
    hash: '8f34c8d731e2b43a',
    check: 'NightRule, LosesNight, SettleShifts and OpenShifts, mod/Code/Shifts.lua',
  },
  {
    what: "Full Automation, or a Robots-only workplace's shifts",
    texts: [
      body(robots, 'RobotWorkplace:EnforceFullAutomation'),
      body(robots, 'RobotWorkplace:EnforceMachineDomeShifts'),
      body(robots, 'RobotWorkplace:IsRobotsOnly'),
      body(robots, 'RobotWorkplace:CanUseRobots'),
      body(robots, 'OnMsg.WorkshiftOpen'),
      body(robots, 'OnMsg.WorkshiftClose'),
    ],
    hash: 'fcdf05f707359c0d',
    check:
      'OpenState, SettleShifts, CycledStates and PowerShifts, mod/Code/Shifts.lua, and ' +
      'RobotsUnlocked, mod/Code/Settings.lua',
  },
  {
    what: "a click on a shift, Full Automation's second one included",
    texts: [
      robotShifts.match(/^local robot_shift_cycle = .*$/m)?.[0] ?? '',
      body(robots, 'CanCycleToState'),
      body(robots, 'OnMsg.SelectedObjChange'),
      body(robots, 'RobotWorkplace:IsLawSwitchedShift'),
      body(robots, 'CycleFullAutomationShift'),
      cycle,
      body(shifts, 'ShiftsBuilding:CycleWorkshiftState'),
    ],
    hash: '5586d197a884eae5',
    check: 'CYCLE, CycledStates, ClickShift and CycleShift, mod/Code/Shifts.lua',
  },
  {
    what: 'the slots of a shift that opens, closes, or turns to Robots',
    texts: [
      body(workplaces, 'Workplace:OpenShift'),
      body(workplaces, 'Workplace:CloseShift'),
      body(workplaces, 'Workplace:CloseAllWorkplacesWithoutClosingShift'),
      body(training, 'TrainingBuilding:OpenShift'),
      body(training, 'TrainingBuilding:CloseShift'),
      body(robots, 'RobotWorkplace:SetShiftState'),
      body(robots, 'RobotWorkplace:SetShiftRobots'),
    ],
    hash: 'b6ffe9f998f0341d',
    check: 'StoreShifts and SettleShifts, mod/Code/Shifts.lua, and Offered, mod/Code/Defaults.lua',
  },
  {
    what: 'the slots a click opens or closes',
    texts: [
      body(workplaces, 'Workplace:OpenPositions'),
      body(workplaces, 'Workplace:ClosePositions'),
      body(training, 'TrainingBuilding:OpenPositions'),
      body(training, 'TrainingBuilding:ClosePositions'),
      body(residence, 'Residence:ClosePositions'),
    ],
    hash: 'a05430321f2587b5',
    check:
      'SlotsClosedAfterToggle and ClickHome, mod/Code/Core.lua, ClickSlot and CloseShiftSlots, ' +
      'mod/Code/Shifts.lua, and closed_residence_slots, mod/Code/Settings.lua',
  },
  {
    what: 'the closed slots of a building whose workers, trainees or homes change in number',
    texts: [
      body(workplaces, 'Workplace:OnModifiableValueChanged'),
      body(training, 'TrainingBuilding:OnModifiableValueChanged'),
      body(residence, 'Residence:OnModifiableValueChanged'),
      body(robots, 'RobotWorkplace:OnModifiableValueChanged'),
    ],
    hash: '228d0b88bbf0b50d',
    check:
      'FitClosed, mod/Code/Core.lua, LosesNight, mod/Code/Shifts.lua, and counted_slots and the ' +
      'apply of closed_workplaces, closed_visitor_slots and closed_residence_slots, ' +
      'mod/Code/Settings.lua',
  },
  {
    what: "a property's value under a label's modifiers",
    texts: [
      body('Lua/Modifiers.lua', 'Modifiable:UpdateModifier'),
      body('Lua/Modifiers.lua', 'Modifiable:ModifyValue'),
      body('Lua/Modifiers.lua', 'Modifiable:ModifyValueWithNonAppliedModifications'),
    ],
    hash: '700750275a7979b3',
    check: 'Modified, mod/Code/Core.lua',
  },
  {
    what: 'the traits a Sanatorium keeps',
    texts: [
      body('Lua/Buildings/Sanatorium.lua', 'SanatoriumBase:ValidateTraits'),
      body('Lua/Buildings/Sanatorium.lua', 'SanatoriumBase:CanCureRenegade'),
    ],
    hash: '4b66f18160f4bea9',
    check: "trait1's settle, which runs ValidateTraits on a stand-in, mod/Code/Settings.lua",
  },
  {
    what: "a new building's shifts, copied or not",
    texts: [
      body(shifts, 'ShiftsBuilding:GameInit'),
      body(shifts, 'ShiftsBuilding:ApplyCopyParams'),
      body(workplaces, 'Workplace:ApplyCopyParams'),
      body(robots, 'RobotWorkplace:ApplyCopyParams'),
    ],
    hash: '469c15c19d6ad372',
    check:
      'HandOver, mod/Code/Core.lua, OpenShifts, mod/Code/Shifts.lua, and closed_shifts and ' +
      'active_shift, mod/Code/Settings.lua',
  },
  {
    what: "a Dome's birth policies, or the order a click goes through them",
    texts: [
      file('Lua/Buildings/Community.lua').match(/^BirthPolicy = \{[^]*?^\}/m)?.[0] ?? '',
      body('Lua/Buildings/Community.lua', 'Community:CycleBirthPolicy'),
      body('Lua/Buildings/Community.lua', 'Community:CyclePolicy'),
    ],
    hash: '90f38f710ebca65a',
    check: "birth_policy's values and looks, mod/Code/Settings.lua",
  },
  {
    what: "how a setting moves its building's model, or how a site's ghost is made",
    texts: [
      body('Lua/Buildings/StirlingGenerator.lua', 'StirlingGeneratorBase:UpdateAnim'),
      body('Lua/SupplyGridSwitch.lua', 'SupplyGridSwitch:UpdateAnim'),
      body('Lua/Buildings/TriboelectricScrubber.lua', 'TriboelectricScrubberBase:MoveSphere'),
      body('Lua/Buildings/ConstructionSite.lua', 'proxy_clone_attaches'),
      body('Lua/Buildings/ConstructionSite.lua', 'GetConstructionProxy'),
    ],
    hash: '1c7feb4da99b5a4b',
    check:
      'PoseState, PoseBall and PoseSite, mod/Code/Pose.lua, and the pose of UIRange, opened and ' +
      'switched_state, mod/Code/Settings.lua',
  },
  {
    what: "what an elevator's two ends share, its resource states, or their copy",
    texts: [
      ...[...file(elevator).matchAll(/^function ElevatorBase:(Set\w+|Toggle\w+)\(/gm)].map(
        match => body(elevator, `ElevatorBase:${match[1]}`),
      ),
      body(elevator, 'ElevatorBase:GatherCopyParams'),
      body(elevator, 'ElevatorBase:ApplyCopyParams'),
      body(elevator, 'ElevatorBase:Rebuild'),
      body(elevator, 'MapSharedDepot:Init'),
      body(elevator, 'MapSharedDepot:Done'),
      body(elevator, 'MapSharedDepot:GetNextResourceState'),
      file(elevator).match(/^local res_states = \{[^]*?^\}/m)?.[0] ?? '',
      body('Lua/XDef/customElevator.generated.lua', 'customElevator:Init').slice(-160),
    ],
    hash: '97e741534efc69d5',
    check:
      'own on UIWorkRadius, a setting its two ends keep apart, and resource_storage_states and ' +
      'ELEVATOR_STATES, mod/Code/Settings.lua',
  },
  {
    what: "a Vehicle Bay's orders, which bays a Ctrl+click orders in, or the panel showing them",
    texts: [
      ...[
        'CreateRoverConstructionRequests',
        'ConstructDrone',
        'ConstructAndroid',
        'GetAllAssemblers',
        'GetConstructResourceAmount',
        'GetConstructResourceTotal',
        'IsConstructingRover',
        'SetRoverConstruction',
        'GetRoverConstructionResourceAmount',
        'GetUIRoverConstructionTitle',
        'GetUIRoverConstructionIcon',
        'GetUIRoverConstructionResourcesText',
        'GetInfopanelSelectorItems',
      ].map(name => body(BAY, `DroneFactoryBase:${name}`)),
      body('Lua/XDef/customDroneFactory.generated.lua', 'customDroneFactory:Init'),
    ],
    hash: '111a5defcdd6d7c0',
    check:
      'Orders.lua, OrderButtons and OrderHint, mod/Code/Header.lua, RoverRow and OrderSection, ' +
      'mod/Code/Rows.lua, and LabelSites, mod/Code/Core.lua',
  },
  {
    what: "a Shuttle Hub's orders, their cap, or the panel showing them",
    texts: [
      ...[
        'GameInit',
        'CreateResourceRequests',
        'QueueConstructShuttle',
        'GetShuttleConstructionCostsStr',
        'GetSingleShuttleCostStr',
      ].map(name => body(HUB, `ShuttleHubBase:${name}`)),
      ...['customShuttleHub', 'customJumperShuttleHub'].map(name =>
        body(xdefs.get(name) ?? '', `${name}:Init`),
      ),
    ],
    hash: '0a7a8bab8464e7e1',
    check:
      'ShuttleRoom and StockedHub, mod/Code/Orders.lua, ShuttleButton, mod/Code/Header.lua, and ' +
      'ShuttleSection, mod/Code/Rows.lua',
  },
  {
    what: "a Station's orders, or the panel showing them",
    texts: [
      ...[
        'ConstructTrain',
        'ConstructTrain_Update',
        'GetServicingTrains',
        'GetTrainsSectionRollover',
      ].map(name => body('Lua/Buildings/Station.lua', `Station:${name}`)),
      body(xdefs.get('customStation') ?? '', 'customStation:Init'),
    ],
    hash: '2ec4fae85ecf44fd',
    check: 'TrainButton, mod/Code/Header.lua, and TrainSection, mod/Code/Rows.lua',
  },
  {
    what: "which section of its own a building's panel has",
    texts: [body(xdefs.get('sectionCustom') ?? '', 'sectionCustom:Init')],
    hash: '4660448c0c56df23',
    check: 'HasOwnPanel, mod/Code/Orders.lua',
  },
];

for (const { what, texts, hash, check } of groups) {
  const found = digest(...texts);

  if (texts.includes('')) {
    failures.push(`the game no longer has a function that decides ${what}: check ${check}`);
  } else if (found !== hash) {
    failures.push(
      `the game changed ${what}: check ${check}, then set its hash in checks/pins.ts to ${found}`,
    );
  }
}

if (failures.length > 0) {
  console.log(`FAIL pins\n${failures.join('\n')}`);
  process.exitCode = 1;
} else {
  console.log(
    `PASS pins: ${pins.length + groups.length} game rules, the toggles' broadcast parameters`,
  );
}
