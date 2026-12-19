-- Uploads a mod to Steam Workshop and Paradox Mods through the game's own Mod Editor, for the
-- smr-release skill. Load it with `bun tools/sm.ts -f dev/release.lua`, then call SmrRelease.* from
-- the bridge, open() first with the mod's id. Mods may not call the uploaders (ModEnvBlacklist);
-- the Mod Editor's upload ops are what its toolbar buttons run. The release answers their
-- confirmation question itself, since the skill's invocation is the go-ahead to upload; any other
-- question, and an error's dialog, still shows in the editor window.
--
-- The in-memory ModDef is adjusted before each upload, never the file:
-- - description: Paradox Mods answers 406, with no body, to a description holding the GitHub link
--   (as a link or as text); its sidebar shows the ModDef's external_links instead. Links become
--   their text for Paradox.
-- - image: Steam fits the preview into a square tile, Paradox Mods crops it to fill a 16:9 frame:
--   Steam gets the payload's Images/preview-steam.jpg, Paradox its 16:9 Images/preview.jpg (a
--   mod's art scripts make both).
-- - screenshots: Steam gets copies named for the version, which the release copies to
--   %AppData%/<ModId>Upload/ first. The game's Steam uploader re-sends a screenshot in place when
--   Steam holds one of the same name, and Steam drops one whose file has not changed: a new name
--   makes the uploader remove every old screenshot and add each one anew.
-- - version: every save of the ModDef adds 1 to its version in memory, so the file's is restored.
-- An upload that saves the ModDef (a first upload, a Paradox one) rewrites metadata.lua and
-- items.lua from memory, in the game's own format.

SmrRelease = SmrRelease or {}
local R = SmrRelease

local function Mod()
  return table.find_value(ModsLoaded, "id", R.id)
end

-- Opens the Mod Editor on the mod of this id, which the upload ops need, and keeps the file's
-- description, screenshots and version.
-- The editor takes up to a minute to open, past the bridge's reply timeout.
function R.open(id)
  if id and id ~= R.id then
    R.description, R.screenshots, R.version, R.editor = nil, nil, nil, nil
  end

  R.id = id or R.id
  local mod = Mod()

  if not mod then
    return "no loaded mod " .. tostring(R.id)
  end

  R.description = R.description or mod.description
  R.screenshots = R.screenshots or mod.screenshots
  R.version = R.version or mod.version

  CreateRealTimeThread(function()
    R.editor = OpenModEditor(mod)
  end)

  return table.concat(g_Classes.ModManagerTag:ConvertToProviderTags(mod.tags, "steam"), ", ")
end

local function UploadFolder()
  return R.id .. "Upload/"
end

-- Steam's screenshots: each file's copy in %AppData%/<ModId>Upload/, named for the version.
local function SteamScreenshots()
  local shots, missing = {}, {}

  for i, shot in ipairs(R.screenshots) do
    local name = shot.path:match("([^/]+)%.jpg$") .. "-" .. R.version .. ".jpg"
    local path = "AppData/" .. UploadFolder() .. name

    shots[i] = ModScreenshot:new { path = path }

    if UIL.MeasureImage(path) == 0 then
      missing[#missing + 1] = name
    end
  end

  return shots, missing
end

-- Starts an upload, confirmed on the user's behalf. store: "steam" or "paradox".
-- Answers "editor not open yet" until open() has opened it: the upload needs its window.
-- A Steam upload then names the screenshot copies still missing, until they exist.
function R.upload(store)
  local mod = Mod()

  if not R.editor then
    return "editor not open yet"
  end

  mod.version = R.version

  local images = mod:GetModContentPath() .. "Images/"

  if store == "paradox" then
    mod.description = R.description:gsub("<h OpenUrl [^>]*>(.-)</h>", "%1")
    mod.image = images .. "preview.jpg"
    mod.screenshots = R.screenshots
  else
    local shots, missing = SteamScreenshots()

    if #missing > 0 then
      return "copy to %AppData%/" .. UploadFolder() .. " first: " .. table.concat(missing, ", ")
    end

    mod.description = R.description
    mod.image = images .. "preview-steam.jpg"
    mod.screenshots = shots
  end

  local op = store == "paradox" and GedOpUploadModToParadox or GedOpUploadModToSteam

  local editor = R.editor
  local ask = editor.WaitQuestion

  -- The op asks its "Confirmation" before it starts the upload thread, and returns once it has.
  CreateRealTimeThread(function()
    editor.WaitQuestion = function(socket, title, ...)
      if title == "Confirmation" then
        return "ok"
      end

      return ask(socket, title, ...)
    end

    op(editor, { mod })
    editor.WaitQuestion = nil
  end)

  return "uploading"
end

-- The mod's ids and versions in memory, where a Paradox upload records its new pdx_version.
function R.state()
  local mod = Mod()

  FlushLogFile()

  return {
    version = mod:GetDisplayVersion(),
    steam_id = mod.steam_id,
    pdx_id = mod.pdx_id,
    pdx_version = mod.pdx_version,
  }
end

return "SmrRelease loaded"
