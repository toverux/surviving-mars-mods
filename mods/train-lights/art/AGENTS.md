# Art

Train Lights' lit entities, built into the payload by `payload.py` (its header says what each is), and kept out of git. The repo's `art/AGENTS.md` holds the rules every mod's art follows. Run the commands from the repo's root.

Requirements: the repo's art requirements, plus SciPy.

- `mise build train-lights` builds them, a no-op while current; restart the game after. A changed script or a game update to the train files it reads makes the payload stale: `mise check`, smoke and the release stop on it with one line until it is rebuilt.
- A change to the look goes through an art checkpoint with the user. `paint` in `payload.py` paints, `LOCOMOTIVE` sets each locomotive variant's base colour and lenses; a new variant also goes in `UNITS` and in `metadata.lua`'s `entities`.
- `hgrm.py` reads the game's meshes, for where the glass and lenses sit on the model.
