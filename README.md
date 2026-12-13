# Clatterkit for Godot

Search for sound effects and music, listen to takes and assign one to a scene without leaving the Godot editor. Requires Godot 4.5 or later and internet access for the catalog. No account or API key is needed.

![Searching footsteps and assigning a sound to a 2D player](media/panel.png)

## Install

1. Extract the [release ZIP](https://github.com/hiveona/clatterkit-godot/releases/latest) beside `project.godot`. Check for `res://addons/clatterkit/plugin.cfg` and avoid a second nested `addons` folder.
2. Open **Project → Project Settings → Plugins** and enable **Clatterkit**.
3. Open **Clatterkit** in the bottom panel. Search for **footsteps** and press Enter.

## Find a sound

Click a row’s play icon, or browse with the arrow keys and press Space to play or stop. Click the waveform to seek. Tracks over 30 seconds use a seek bar. The volume slider affects the preview only. Star a sound to keep it in this project's Favorites.

## Import and assign

- **Import** saves an MP3 or WAV in `res://audio/clatterkit/`. **Show file** reveals an existing file.
- To import and assign in one step, select one AudioStreamPlayer, AudioStreamPlayer2D or AudioStreamPlayer3D in the scene and click **Assign**. Keep the node selected until import completes. Undo restores the previous stream and keeps the file.
- If a different file has the same name, the plugin leaves it alone. Move or rename that file in Godot before retrying.
- To uninstall, disable the plugin and remove `addons/clatterkit/`. Imported sounds stay in your project.

## Network and licenses

Search terms and sound requests go to [Clatterkit](https://clatterkit.com/). Previewing downloads the audio into memory. The plugin keeps up to 16 MiB of recent audio in memory and stores favorites and volume in local editor project metadata. It does not upload project files. Requests time out after 30 seconds and have a 32 MiB response limit. See the [privacy policy](https://clatterkit.com/privacy).

The plugin code is MIT licensed. No sounds are bundled. Each audio file has its own [license](https://clatterkit.com/license.html). Sounds marked **Free in beta** retain the Clatterkit paid license. Check the selected sound's license before use, especially before redistributing source projects. Catalog availability can change.

[Report an issue](https://github.com/hiveona/clatterkit-godot/issues) with your Godot version, OS and steps to reproduce it.

## Development

The plugin is written in GDScript. Copy `addons/clatterkit` into a test project or use a local symlink. Verify playback, seeking, favorites, import, assignment and Undo in a disposable scene. The 1.1.0 release was tested on Linux in Godot 4.5.1 and 4.7.2 with the dummy audio driver.

To package a committed version, run `git archive --format=zip -o clatterkit-godot.zip HEAD addons/clatterkit`. The archive contains only the add-on, its guide and its license.

AI tools helped write the GDScript, documentation and tests. The screenshots are captures from the running editor.
