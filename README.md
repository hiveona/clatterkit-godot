# Clatterkit for Godot

Search for sound effects and music, listen to takes and assign one to a scene without leaving the Godot editor. Pick a game kit (platformer, RPG combat, UI and more) and import a sound for every slot in one click. Requires Godot 4.5 or later and internet access for the catalog. No API key is needed.

![Searching footsteps and assigning a sound to a 2D player](media/panel.png)

## Install

1. Extract the [release ZIP](https://github.com/hiveona/clatterkit-godot/releases/latest) beside `project.godot`. Check for `res://addons/clatterkit/plugin.cfg` and avoid a second nested `addons` folder.
2. Open **Project → Project Settings → Plugins** and enable **Clatterkit**.
3. Open **Clatterkit** in the bottom panel. Search for **footsteps** and press Enter.

## Find a sound

Click a row’s play icon, or browse with the arrow keys and press Space to play or stop. Click the waveform to seek. Tracks over 30 seconds use a seek bar. The volume slider affects the preview only. Star a sound to keep it in this project's Favorites. Previews never count as downloads.

**Game kits** lists ready-made sets. Pick one to see a sound for each slot (Jump, Coin, Hurt…), then use **Import kit** to import them all.

## Import and assign

- Choose a file type: **OGG** or **WAV** game-ready takes (silence trimmed, even loudness) or the original **MP3**. OGG is the smallest and loops cleanly in Godot.
- **Import** saves the file in `res://audio/clatterkit/`. **Show file** reveals a sound you already imported.
- To import and assign in one step, select one AudioStreamPlayer, AudioStreamPlayer2D or AudioStreamPlayer3D in the scene and click **Assign**. Keep the node selected until import completes. Undo restores the previous stream and keeps the file.
- To uninstall, disable the plugin and remove `addons/clatterkit/`. Imported sounds stay in your project.

## Accounts and downloads

Without an account you can import a few sounds a day. Click **Sign in** to link a free Clatterkit account in your browser: every free (CC0) sound then imports as often as a project needs. **Pro** adds the rest of the library, shown with a gold **Pro** label. Untick **Free only** to see Pro sounds. Their previews carry a soft voice tag; the imported file is clean.

Sign-in uses OAuth with PKCE through your browser. The plugin never sees your password. Its tokens are stored in Godot's editor settings folder (`clatterkit_account.cfg`), outside your project, so they are never committed. Sign out from the menu under your name.

## Network and licenses

Search terms and sound requests go to [Clatterkit](https://clatterkit.com/). Previews are kept in memory, up to 16 MiB of recent audio. Favorites, volume and the chosen file type are stored in local editor project metadata. The plugin does not upload project files. Requests time out after 30 seconds and have a 32 MiB response limit. See the [privacy policy](https://clatterkit.com/privacy).

The plugin code is MIT licensed. No sounds are bundled. Free sounds are CC0 (public domain). Pro sounds use the [Clatterkit paid license](https://clatterkit.com/license.html): use them forever in anything you make, even after Pro ends, without credit, but don't register them with Content ID or similar systems. Check the license of each sound before use. Catalog availability can change.

[Report an issue](https://github.com/hiveona/clatterkit-godot/issues) with your Godot version, OS and steps to reproduce it.
