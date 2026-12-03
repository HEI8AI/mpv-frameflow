# Changelog

## v0.2.1 — 2026-12-03

- Replace custom shortcut OSD messages with a readable, auto-dismissing notice card. Adaptive placement prevents overlap with export HUD; duplicate progress messages are suppressed.

- Rounded export HUD with a capsule progress track, compact adaptive layout, distinct encoding/success/error states, and verified libass rendering.

- Real FFmpeg export HUD with weighted progress, elapsed time, ETA and verification state.
- Safe close confirmation: defer exit until successful export; failed exports remain open.
- Faster x264 preset at CRF 18 and bounded input decoding for multi-range clips.

- Replay from the beginning on a click after natural EOF. Preserve normal pause/resume and scrubbing, including rapid second clicks and clicks near the last frame.


### Export filename improvements

- Simplified export filenames: one prefix only, no timestamp or random suffix.
- Merge / segment labels take precedence; mute takes precedence over speed, then trim / full export.
- Existing generated labels are replaced on re-export. Duplicate filenames receive a numeric suffix; source videos are never overwritten.
- Added filename regression tests and updated the Windows installer.


## v0.2.0 — 2026-11-30

- One-click Windows x64 installer: download, SHA-256 verify and install pinned mpv, uosc and FFmpeg.
- Standalone FrameFlow launcher with isolated configuration, process-local FFmpeg PATH and per-user Open With registrations.
- Start menu shortcut and uninstall registration; existing mpv and default apps stay unchanged.
- Short Chinese README, separate detailed manual and reproducible installer source.

Verified installation and launch with actual pinned dependencies, registry registration, and FFmpeg export. The installer is unsigned and requires internet for first installation. Windows 10 has not been independently tested.

## v0.1.0 — 2026-11-30

First public preview of FrameFlow for mpv.

- Symmetric Q/E boundary editing, W split, non-overlapping ranges and undo/redo.
- Explicit single/multiple range selection, selected-only or full-list export.
- Relative hold-to-scrub, click-to-play/pause, boundary seeking, playback/edit state handling.
- Speed mode and double-click reset, mute, frame stepping and folder navigation.
- FFmpeg H.264/AAC export, clip ordering and multi-file merge dialogs.
- Version-checked Windows installer, backup/restore manifest, Chinese user guide, upstream LGPL-2.1 license and attribution.
- Automated gesture and real export tests; test media cleaned up after validation.

Tested with mpv 0.42.0 and uosc 5.13.0 on Windows 11. Preview release: physical mouse and broader media/OS compatibility remain to be validated.