# Third-party notices / 绗笁鏂瑰０鏄?
## uosc 5.13.0

Original project: https://github.com/tomasklaen/uosc
Original release: https://github.com/tomasklaen/uosc/releases/tag/5.13.0
License: GNU Lesser General Public License, version 2.1 (the original upstream license text is reproduced in LICENSE).

FrameFlow distributes modified source files from uosc 5.13.0. Copyright in upstream portions remains with the original authors and contributors. This is an independent modification, not an official uosc or mpv release.

Modified files and changes (2026-11-19 through 2026-11-30):
- profile/scripts/uosc/elements/Timeline.lua: precision timeline, multiple range visualization, boundary separators, click-to-seek, selection, wider interaction area, relative hold-scrubbing, tap playback toggle, playback/edit state handling.
- profile/scripts/uosc/elements/Speed.lua: double-click reset to 1x.
- profile/scripts/uosc/lib/utils.lua: time display formatting.
- profile/scripts/uosc/lib/brocin_scrub_intent.lua: new gesture classifier.

- profile/scripts/uosc/main.lua and elements/TopBar.lua (2026-12-03): route ordinary close commands through the export completion guard and block source deletion via delete-and-quit during export.

The modified source is included in full in this repository; the remaining unmodified uosc distribution is obtained directly from upstream by the user. The complete corresponding upstream source is available from the exact release tag above. Upstream notices must be retained in redistributed versions.

## Other dependencies (not redistributed)

- mpv: https://github.com/mpv-player/mpv 鈥?player, decoder, rendering and Lua API.
- FFmpeg: https://ffmpeg.org/ 鈥?encoding, filters and concatenation. Its distribution license depends on enabled build options; use an appropriate build including libx264.
- FFprobe: included with FFmpeg 鈥?stream probing and output duration verification.
- Optional Quick Cut: https://github.com/wha4up/quick_cut 鈥?a separate mpv editing plugin. The existing C-key binding opens it if installed. Its original code, fonts and user settings are not included.
- Windows PowerShell and Windows Forms 鈥?clip management and file merge dialogs.

No third-party binary, font, video, playback history, credentials, or personal workspace data is distributed here.
The v0.2.0 setup obtains pinned dependency archives directly from upstream at install time (see installer/dependencies.json). The release EXE embeds only the FrameFlow launcher, configuration and setup scripts. It does not embed upstream binaries or fonts.
