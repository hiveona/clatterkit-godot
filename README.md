# Clatterkit for Godot 1.3

Find sound effects and music inside Godot 4.5 or later. Compare takes, customize a game kit or assign several variations to a scene player. The catalog requires an internet connection. No API key is needed.

[Download the plugin ZIP](https://github.com/hiveona/clatterkit-godot/releases/latest/download/clatterkit-godot.zip)

![Footsteps and the selected audio player](media/panel.png)

## Install

1. Extract the ZIP beside `project.godot`. Check for `res://addons/clatterkit/plugin.cfg` and avoid a second nested `addons` folder.
2. Open **Project → Project Settings → Plugins** and enable **Clatterkit**.
3. Open **Clatterkit** in the bottom panel. The arrow at the right opens a larger window. Close it to dock again.

## Choose a sound

- **Explore** opens the library. Try **Music**, a topic or a search such as “footsteps on gravel”. Click a tag to search for it. **Find similar** opens related sounds and **Back** restores the previous selection.
- Click a play icon or use the arrow keys and Space. Click the waveform to seek. **Pitch**, **Loop** and volume adjust playback in the browser. Imported files keep their original pitch and volume.
- A gold crown identifies **Pro** sounds. Turn off **Free only** to see them. Check the license in the preview. Some previews have a voice tag or play an excerpt.
- Use the star to save a project favorite. **Saved** lists these stars. **Recent** keeps the last 50 sounds imported in this project. A heart and **Account favorites** are available when the server supports favorites and you grant access at sign-in. Account changes also appear on the website. Project stars stay separate.

![Gold crown and Pro license on a premium sound](media/pro.png)

## Import, trim and assign

Choose an available format. Game-ready OGG and WAV versions reduce silence and balance loudness when the catalog provides them. Some sounds, including the bundled loops, come as original WAV files. The panel shows the effective format. **Show file** reveals an existing file in that exact format. Use the folder icon to change the project destination from `res://audio/clatterkit/`.

**Trim** switches to WAV. Drag the pink handles, preview the selected region and click **Import** or **Assign** to save a separate cut. Toggle Trim off to reset. Cuts require a full preview and a 16-bit PCM WAV. Kit and randomizer imports use full sounds.

Select one AudioStreamPlayer, AudioStreamPlayer2D or AudioStreamPlayer3D. Check the target name and click **Assign**. Keep the same player selected until import completes. Undo restores its previous stream and keeps the file. Once Godot has imported a file, drag its row to a compatible audio property in the Inspector.

## Build a kit or a randomizer

- Open **Game kits** and choose a set. Use **Next take** to cycle alternatives. **Replace** opens search for a slot. Select a result and choose **Use for** to return to the kit. Uncheck unwanted slots, then click **Import kit**. You can switch panels while it downloads. **Cancel** stops a transfer. Retry reuses completed files.
- For footsteps, search for your chosen surface and click **Randomizer**. Check at least two sounds. Optionally select **±5% pitch**. Select a player, then click **Assign variations**. This creates a Godot AudioStreamRandomizer that avoids immediate repeats. **Done** clears the checklist.

![The Platformer kit in the expanded browser](media/platformer.png)

## Account and privacy

Signed-out downloads have a daily limit. Sign in through your browser for a free account or use Pro to access premium sounds. Reconnect to grant account favorites if an older sign-in lacks this permission. Preview requests do not count as imports.

Sign-in uses OAuth with PKCE. The plugin never sees your password. Sign-in tokens are kept in Godot’s editor settings folder in `clatterkit_account.cfg`, outside the project. Sign out from the account menu.

Searches, sound requests and account favorite changes go to [Clatterkit](https://clatterkit.com/). Visible waveform rows can load preview audio when shapes are missing from the catalog. The plugin caches up to 16 MiB of previews in memory. Project preferences, stars and recent sounds use local editor metadata. No project files are uploaded. Requests time out after 30 seconds and sound downloads are limited to 32 MiB each. See the [privacy policy](https://clatterkit.com/privacy).

Disable the plugin and remove `addons/clatterkit/` to uninstall. Imported audio remains in the project. [Report an issue](https://github.com/hiveona/clatterkit-godot/issues) with your Godot version, operating system and steps to reproduce it.
