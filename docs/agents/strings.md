# A mod's strings

The rules for text any mod shows.

- Text a mod shows is a `T`; `Untranslated` only for values.
- What a mod adds to the interface shows the game's own text wherever the game has some, found in the control's section under `<game>/ModTools/Src/` (`Lua/XDef/`).
- Read game text from the game where it is data: a section class's `Title` or `RolloverText`, a class's text getter. Text the game builds inline is `T(id)`, the game's id with no English, and a short comment naming it: the game shows its own wording by id, in the player's language. `T{id, tag = value}` is only for a tag the mod computes.
- A mod string is `T(id, "English")`, taking the next id of the mod's block (its `manifest.json`, then three digits) after the highest in its `mod/Code/`, and only for what the game has no words for: the mod's own concepts and its failures. It says what the mod does and leaves every game mechanic to the game's text.
- A mod option's texts (`mod/items.lua`) are plain English, which the game never translates; its help takes `<em>` and line breaks.
- Another mod's text, in a mod's `Compat.lua` alone, is that mod's own: `T(<its id>, "its English")`, or `Untranslated` where it gives it no id.
- English is simple, fluent, active, in the game's words for its concepts: a row name or button title in Title Case, a hint line an imperative after its click tag (`<left_click> Toggle`). No semicolons. A thing keeps one name everywhere; a description stays true at every value. A number joins its unit with U+00A0.
- A `T` string added, reworded or removed reaches every table of the mod's `mod/Localization/` in the same change, through `/smr-translate <mod>`, which only the user can run: ask for it.
