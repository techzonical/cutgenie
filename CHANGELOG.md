# Changelog

## 26.3.0 (16 December 2026)

- New: virtual stabilisation. Effects ▸ Quick ▸ Steady (0-100 %) on V1 and V2+ clips; control command
  `stabilize clip= amount=0…1`. Each file's camera path (shift and roll) is measured once by phase correlation on four
  areas of the frame (sub-pixel), cached in ~/Library/Application Support/Cutgenie/stabilize/, smoothed (Gaussian, up to
  1.5 s each side) and applied with just enough zoom to hide the edges (at most 20 %). Phone clips stored lying down are
  turned to match.
- New: Claude and the person work at the same time. A command with `project=<path>` goes to that project's own editor;
  if the window shows another project it runs in the background and saves after every change. Claude's projects show
  as ✦ tabs. The connector and `cutgeniectl` (env `CUTGENIE_PROJECT`) keep to Claude's own project. Commands from the
  control port never show the match-format question.
- New: the Claude desktop extension carries the 11 skills (skills/<name>.md inside Cutgenie.mcpb). A new tool
  `cutgenie_skill {name}` returns a skill with a note on using the extension's tools in place of `cg`/curl; the server
  instructions list the skills, and they are offered as prompts (`prompts/list`, `prompts/get`). Connector tests: 34.
- The Claude Code plugin also starts the connector (`mcpServers` in plugin.json, `${CLAUDE_PLUGIN_ROOT}/mcp/server/index.js`),
  so Claude Code gets the same guarded tools beside the skills.
- New: each project keeps its own media list (`Project.media`); the Media panel switches between This project and All
  media.
- New: « » buttons under the viewer and ⌥← / ⌥→ jump to the previous / next marker, and the timeline scrolls to keep
  it in view (`next_marker` returns `inView`).
- Fixed: a clip of a file at another frame rate added again stored its end time as its length.
- Fixed: `new_project` with a chosen fps was changed by the first clip's frame rate.
- Fixed: export failed ("read failed") when no clip had a sound track.
- Tests: the smoke tests keep their own media library (they used to add hlg.mov to the person's library); new checks
  framerate, parallel, projectmedia, stabilize, stabturned and silentexport (30 checks).

## 26.2.0 (10 December 2026)

- Fixed: the level meter showed nothing when the sound was a separate recording on A1 (camera sound removed). Every
  sound track now adds to the meter.
- Fixed: moving a clip from V2+ down to V1 put it where it was dropped (leaving a gap on an empty V1) and pushed
  everything on every track right by the clip's length. It now joins the end of the storyline (0 on an empty V1) and
  nothing else moves; dropped inside the storyline it goes in at the nearest cut. A separate recording linked to it
  stays with it as its sound (it used to be removed).
- Fixed: ⌘A (and ⌃A) selected only V1 clips and graphics; it now selects everything on every unlocked track.
- Fixed: resizing a track could change the previous track you resized. The edge you grab now lights up.
- The timeline's tool strip shows each tool's name at once beside the button.
- New: a clip with linked sound can be dragged to any video track (V1 ↔ V2+, V2 ↔ V3...); the sound stays linked and
  moves with it.
- New: drag a track's name (V2 and up, A2 and up) to move the whole track. Right-click a track name to add a track
  above it, move it up or down, or delete it when it's empty (`move_track`, `delete_track`, `add_track above=`).
- Snapping: things also stick to titles and the end of the timeline, and a Force Touch trackpad gives a small click
  the moment something snaps.
- Drop shadow on clips (V2+) has an Angle: point it any way, 0-360°. Older projects keep their down-right shadow.
- Save your own clip looks: Effects ▸ Presets ▸ Save this look as a preset… keeps the crop, shadow, mask, position, size,
  rotation, opacity and their keyframes; pick it from the same menu to give other clips that look
  (`save_clip_preset`, `apply_clip_preset`, `delete_clip_preset`).
- More mask shapes: diamond, triangle, hexagon, star, heart and wipe (a straight soft edge, for split screens), each with
  a rotation (`clip_mask kind=… rotation=`).
- Fixed: A1's effects (EQ, gate, compressor, limiter, output gain) did nothing to a separate recording placed on A1 -
  only the camera's own sound was processed, in playback and in export. They now work on both.
- 16 ready-made sound presets, each doing one job (voice clarity, warm voice, bass boost, de-ess, phone effect, music
  under voice, noise gate, podcast compression, punchy YouTube voice, loudness-safe limiter...). Audio ▸ Presets ▸ Add
  stacks them on the track's own effects, so several can be combined; Clear all effects starts again
  (`apply_audio_preset mode=add`, `clear_audio_effects`).
- New Effects, Color and Audio panels. A Quick / Full controls switch sits at the top of each: Quick has plain sliders
  and tiles, and Full controls has every setting, one section at a time, picked from a column of icons on the left.
  - Color: sliders that show their effect in colour (dark to light, blue to orange...), looks as small pictures of
    your clip, your own looks in their own row, and the clip and "All clips of this file" in one thin line.
  - Audio: Clarity, Warmth, Bass, Even level, Less noise, Volume and Safe peaks drive the real EQ, compressor, gate and
    limiter. Sound tiles light up when they're on; tap again to take one off.
  - Effects: Size, Round corners, Shadow, See-through, a click-to-place grid, and layout tiles.
- Fixed: trimming a V1 clip (select tool or trim tool: trim, roll, slip, slide) left its linked sound recording (a
  separate WAV) as it was, so picture and sound came apart. Any edge of the sound that lines up with the picture now
  keeps lining up, and the sound follows on screen while you drag.
- Fixed: with the magnetic timeline on, trimming the start of a V1 clip only moved what came after the clip's end;
  clips on V2+ and sound above it stayed put. Everything after the trim point now moves with it, like Premiere.
- Trim tool on a cut with the magnetic timeline on: a ripple trim (the clips after it close up or make room, like
  Premiere's ripple edit). Hold ⇧, or switch magnetic off, to roll the cut instead.
- Track headers: each line between tracks resizes one track only (video tracks from their top line, audio from their
  bottom line, like Premiere), and the track that will change lights up. Double-click a header for small / large;
  right-click ▸ Size for small, medium, large, all tracks of that kind, or reset.
- Magnetic timeline: V1 never keeps a gap. Any edit that would leave one (delete, move, trim, drop) closes it, and
  everything after moves up with it. Switch magnetic off (⌥P) to leave gaps.
- Tool strip: removed Cut at playhead and Delete, leave gap (still ⌘B and ⇧⌫). Delete follows the magnet. Trim start /
  end to playhead use the clip under the playhead when nothing is selected (they showed an error).
- Timeline glide: after an edit (delete, ripple trim, roll, gap closing, undo) clips slide and resize smoothly into
  their new place, and with magnetic on the clips making room while you drag glide into their slots, like Final Cut.
- Magnetic on works like Final Cut: what sits on a V1 clip (V2+ clips, extra sound, graphics, titles, markers) moves
  with it when it moves. Magnetic off works like Premiere: a V1 clip goes exactly where you drop it and overwrites what's
  there.
- Magnetic timeline: dragging a V1 clip shows the other clips making room live, so it reorders instead of moving freely.
- Track resizing is smooth: only the timeline redraws while you drag.
- V1 can be moved like the other video tracks: drag its name, or right-click ▸ Move track up.

## 26.1.3 (9 December 2026)

- Versions now read year.feature.fix. Earlier releases renamed: 0.1.0 → 26.1.0, 0.1.1 → 26.1.1, 0.1.2 → 26.1.2.

- Fixed: a cut in the sound clicked or jumped in level. Every cut between two clips on the main track now gets a tiny
  fade (6 ms) on each side, too short to hear as a fade.
- Fixed: clips that meet on the timeline now meet exactly when the timeline is built for playback and export (start
  and length were rounded separately, which could leave a sliver of a frame empty).
- Fixed: a gap between two clips shorter than half a frame (too small to see on the timeline) no longer plays or
  exports as a blank flash; the clip before it simply runs on to meet the next one. Project files are not changed.
- Video clips an edit touches (trim, speed change, ripple delete, commands) now start and end on whole frames, so an
  edit can no longer leave a hairline gap.
- New: gaps shorter than a frame between two video clips show as a red mark on the timeline, and File ▸ Close tiny gaps
  (or `close_gaps`) closes them all.
- New export progress bar: wider, with an amber gradient (static, so it costs nothing), the file name, and time left.
  Exports from `cutgeniectl` and Claude now show their file name and the "Exported · Show" note too.
- Closing the last project shows a clean start screen (new, open, recent projects) instead of an empty editor with
  offline media. The start screen is also what Cutgenie shows when it starts with nothing to reopen.
- Project tabs: every tab has a close button, the open one too, and it is easy to hit (it no longer selects the tab).

## 26.1.2 (was 0.1.2)

- Close project now really closes it when it is the only one open: Cutgenie shows the project browser with nothing
  open, and the next launch starts there instead of reopening it. New control command `close_project`.
- Fixed: export hung for ever (0-byte file, later exports refused) on big projects with many sound clips and layers.
  Drawing the waveforms of every sound file used up the threads export needed. The same fix stops `render_frame`
  and `analyze_audio` timing out on those projects.
- Stop now ends an export even when it is stuck, and the new control command `cancel_export` does the same from
  `cutgeniectl` or Claude.
- Fixed: transparent videos (ProRes 4444 with alpha) on V2 and up covered the whole picture or showed nothing; their
  transparency now works in the viewer and in exports. Adding a video as a graphic now says to put it on a track as a clip.
- Fixed: a duplicated project kept the original's name (shown in the title bar), and a new project was always called
  "Untitled". Both are now called by their own file name.
- If the open project's file is moved to the Trash in Finder, saving puts it back and now says so, instead of
  bringing it back silently. (Tabs, recent projects and the last-opened project already skip files that are gone.)
- Spotlight shows only the installed Cutgenie, not the build copies.

## 26.1.1 (was 0.1.1)

- Documentation: 13 chapters for beginners in `docs/`, with screenshots made by `scripts/make_screenshots.sh`.
- Claude Code skills (`skills/`) and plugin (`.claude-plugin/`) for editing by asking Claude.
- Cutgenie extension for the Claude desktop app (`mcp/`, packed by `scripts/make_mcpb.sh`): an MCP server with no
  dependencies that saves a version before editing and never replaces an export without a yes.
- Connector tool `cutgenie_transcribe`: word-by-word transcript of a clip with Whisper (whisper.cpp) on this Mac, with a choice of speech model (base, small, or large for Hindi and Hinglish), so
  Claude can place titles, zooms and cuts by what is said. New pages *Transcripts* and *Example: place things by what you say*.
- Clip masks: any video clip (V1 or above) can be shown in a rounded rectangle or a circle, with feather, keyframes and
  easing; the drop shadow follows the shape; works on HLG. Inspector section *Mask*, new control commands `clip_mask`
  and `clip_key` (keyframes for any clip transform), `pip` takes `mask=` and `shadow=`, `paste_attrs` copies masks.
- Fix: splitting a clip keeps its transform keyframes on both halves.
- New control command `set_zoom` (main-track zoom keyframes); testing aids `ui_size`, `ui_sections`, `ui_split`.
- Fix: `seek` now moves the playhead as well as the picture.

## 26.1.0 (was 0.1.0, first public release)

- Timeline editing: magnetic main track, multiple video / graphics / sound tracks, blade, trim, roll, slip, slide,
  groups, markers, snapping, sync by sound.
- Clip transforms with keyframes, easing presets and a bezier graph editor; on-screen handles.
- Colour: primary controls, colour wheels, LUTs, HLG / log handling, saved looks.
- Graphics: text, shapes, blur / pixelate areas, builds, behaviours, masks, effects, saved titles.
- Sound: volume keyframes, fades, EQ, compressor, gate, limiter, loudness measuring.
- Project management: project browser, versions, relink and collect media, autosave and crash recovery.
- Export presets including constant-quality "Smart size" HEVC; background export.
- Final Cut Pro XML import.
- Local control interface (`cutgeniectl`) with about 150 commands.
