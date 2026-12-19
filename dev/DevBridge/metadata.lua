return PlaceObj('ModDef', {
	'title', "Dev Bridge (local only)",
	'description', "Runs Lua sent by tools/sm.ts, turns on developer mode, and never flags itself in an error popup. Never publish.",
	'id', "SmrDevBridge",
	'author', "toverux",
	'version', 1,
	'lua_revision', 413407,
	'saved_with_revision', 413407,
	'code', {
		"Code/DevBridge.lua",
		"Code/DevDepot.lua",
	},
})
