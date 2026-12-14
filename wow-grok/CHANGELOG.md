# Changelog

All notable changes to this project are recorded here. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the project uses [Semantic Versioning](https://semver.org/).

## [Unreleased]

## [0.1.40] - 2026-12-11 (Mac)

- Windows: the capture reader (`capture.ps1`) now finds the finder ruler that add-on 0.1.38 and newer paints above the strip, measures the cell size, and decodes the payload below it, the same way as the Mac app. Without the finder it still reads the old top-left strip. Before this, the Windows app could not read a 0.1.38+ strip. Tests run the real script under PowerShell against strips from the Mac decoder (finder, legacy, offsets, 1.25x and 1.5x scale, blank and corrupted frames), and CI runs them on Windows.
- Removed the /r-to-Grok chat-box integration. It replaced `ProcessChatType`, `SendMessage` and `SendText` on the game's chat edit boxes, so every Enter in the game chat ran add-on code and tainted the protected `/target` command (and other secure slash commands). `HookReplyCommand`, the `grokTarget` state, the "To Grok [chat]:" header, the /r help line and the whisper tracking used only by that feature are gone. `/r` is now always the normal whisper reply. `/ai`, `/ask`, `/grok` and `/wow-grok` are unchanged.
- Tests load the add-on in Lua 5.1 and check that the chat edit boxes' `ProcessChatType`, `SendMessage` and `SendText` are still the original functions after login.
- Quit from the menu bar now stops every WoWGrok process, including the `--run-capture-mac` capture helper and helpers orphaned to PID 1. On 2026-12-11 a capture helper started on Dec 3 survived Quit; macOS treated it as the running WoWGrok and only brought it to the front, so reopening the app did nothing.
  - Cause: menu Quit calls `rumps.quit_application()`, which ends the process inside AppKit (`NSApplication.terminate_`), so the helper cleanup placed after the menu loop never ran. That cleanup also searched with `pgrep -f`, which on macOS never lists the calling process or its ancestors, and it sent SIGTERM only.
  - The cleanup now runs inside the Quit handler before the app terminates, and again when the supervisor exits. It lists processes with `ps`, matches only this app's own `WoWGrok` binary, sends SIGTERM, and sends SIGKILL to anything still alive after about 3 seconds.
  - On launch, leftover capture helpers and any other WoWGrok process orphaned to PID 1 are ended first, so the menu-bar app starts. A capture helper also exits by itself when its parent bridge is gone.
  - The version stays 0.1.40. The add-on files are unchanged from the earlier 0.1.40 build.
- The in-game add-on is now version 0.1.40. The app copies it into AddOns on start (with a backup of the old files); type `/reload` in game to load it.

## [0.1.39] - 2026-12-03 (Mac)

- Live replies work again when an ack or sig `.wav` from an earlier message is still sitting on the reused slot. The add-on snapshots whether that file is already playable at send (and hello / resend) and only treats a missing-to-valid edge as a new ack or “reply ready” signal, so a leftover file can no longer hide the pixel strip before the bridge reads it.
- The bridge unlinks ack/sig files when it turns a signal off (it no longer writes a 0-byte file). Turning a signal on unlinks first, then writes the silent wav, so the add-on can hear the edge. At startup and after each inbox publish, ack/sig files for slots with no in-flight job are unlinked.
- Legacy (no-finder) scale inference no longer treats a 1200-pixel-wide 1× crop as 2× Retina. The finder path is unchanged.
- The in-game add-on is now version 0.1.39. The app copies it into AddOns on start (with a backup of the old files); type `/reload` in game to load it.

## [0.1.38] - 2026-11-30 (Mac)

- The pixel strip no longer depends on a particular display, Retina scale, or ultrawide. The add-on paints a short finder/ruler above the payload; the Mac app locates that pattern and measures the cell size (including fractional scales like the 14-inch “More Space” 1800×1169 @ 1.68). A generous capture region covers a title bar. If no finder is present, the previous 0,0 + scale inference still works, so a 0.1.37 add-on keeps talking until you `/reload`.
- The strip scale is recomputed on `DISPLAY_SIZE_CHANGED` and `UI_SCALE_CHANGED` (for example after unplugging a monitor).
- Capture logs a miss every few seconds (bitmap size, whether a finder was found, measured cell size) instead of staying silent when the magic is not seen.
- Presence/sound: the self-test now uses a missing file as the negative control (a 0-byte `empty.wav` was reporting as playable on Forever, which disabled presence for the session). Presence lookahead no longer wraps into files 0001+ after the beat passes 1950; those slots are unlinked rather than written empty.
- Presence only proves the bridge is alive (Connect / the status light). Sending still uses the pixel strip.
- The in-game add-on is now version 0.1.38. The app copies it into AddOns on start (with a backup of the old files); type `/reload` in game to load it.

## [0.1.37] - 2026-11-16 (Mac)

### Fixed

- **Connect works again after WoW crashes or is killed** (bridge + add-on): the add-on numbers every message it sends, and WoW only saves that counter on `/reload` or logout. If WoW dies first (on 2026-11-16 a WindowServer crash did this), the counter comes back lower than the last message the bridge already handled. The bridge then ignored every new message and hello as "already done", with no reply and nothing in the log, so Connect ended in "no answer".
  - The bridge now always acks a hello it has already seen and logs `seq rewind: hello #N … (bridge last #M)`.
  - The bridge sends its last handled message number for each session along with its reply data (`seqs`). The add-on moves its counter up to it, never down, so the next message gets a fresh number. `/wow-grok diag` shows the counter.
  - A repeated chat message is still never sent to Grok twice, but it is now logged once as `duplicate seq N ignored` instead of being dropped silently.
- The in-game add-on is now version 0.1.37. The app copies it into AddOns on start (with a backup of the old files); type `/reload` in game to load it.

## [0.1.36] - 2026-11-16 (Mac)

### Fixed

- **No more background `osascript` while you play** (Mac): the capture loop used to start two short `osascript` helper processes every tick (about 8 a second): one to find the WoW window and one to read the display's Retina scale. Heavy use of these was linked to WindowServer crashes. Both are now read directly inside WoWGrok through CoreGraphics, so nothing extra is started during play. The display scale is read once and only re-read when the WoW window moves to another display, changes size, or every 30 seconds. Window matching rules are unchanged. If CoreGraphics can't be loaded in-process, WoWGrok falls back to the old `osascript` lookup only until it finds the window, and says so once in `bridge.log`.
- If the first capture method keeps failing and a fallback works, WoWGrok now tries the method that last worked first, so a method that keeps failing (for example `screencapture`) isn't retried every tick. Chat capture and decoding are otherwise unchanged.

## [0.1.35] - 2026-11-05 (Mac)

### Added

- If you open WoWGrok straight from the installer disk, it now asks "Move WoWGrok to Applications?". Choosing **Move to Applications** closes any older WoWGrok, moves the old app to `~/Documents/WoWGrok-Mac/WoWGrok-<old version>.app` (nothing is deleted), copies the new app into Applications, checks its signature and version, opens it, and ejects the installer disk. If `/Applications` can't be written, it uses `~/Applications` and tells you. If something goes wrong, you see the error and WoWGrok keeps running from the disk. **Not now** carries on as before.

### Changed

- The Mac release build log now shows the signing Authority (`codesign -dvv`).

### Added

- **Screen Recording permission sticks across updates** (**0.1.34**, Mac): the Mac app used to be signed "ad-hoc", so every new build looked like a different app to macOS and it asked for Screen Recording again after each update. Release builds are now signed with one stable self-signed certificate, "WoWGrok Local Signing", kept in its own keychain on the build Mac. Run `wow-grok/scripts/mac-setup-signing.sh` once on that Mac to create it. The build stops with a clear message if it is missing instead of quietly going back to ad-hoc. macOS will still ask once more for the first signed version (0.1.34), then not again for later updates.
- **The in-game add-on updates itself** (**0.1.34**, Mac + Windows): when the bridge starts and the add-on in your AddOns folder is older than the one inside the app (or has no version), it backs up the old `.lua`/`.toc` files to an `addon-backup-<date>` folder next to the app's config, then copies in the new `Codec.lua`, `WoWGrok.lua` and `WoWGrok.toc`. `Inbox.lua`, the reply folders (ack/act/ctl/presence/sig) and your WTF settings are never touched. The log says "Add-on updated to 0.1.34, /reload in game"; type `/reload` in game to load it.

- **Web search is back, with an in-game on/off switch** (**0.1.33**): with the xAI (Grok) provider, Grok can again search the web and X while answering (`web_search` and `x_search` tools, config `webSearch` / `xSearch`, both on by default). For WoW game facts it is told to check Wowhead's WoW Forever section (https://www.wowhead.com/forever) first and use other sites only as a fallback. The WoW Grok window has a new **Web search** checkbox under Send. It is off by default (also for existing players upgrading the addon) and remembered between sessions. While it is off, Grok answers from what it already knows, without searching; tick it to let Grok search. Messages from older addons that don't send the setting still get search, and older bridges simply ignore it. Claude is unchanged (no web search).

- **Wizard gate = version bump OR missing/invalid key** (**0.1.31**, CoS product rule, Mac + Windows): the Connect-your-AI wizard auto-shows when `lastSeenAppVersion` is missing / != `__version__`, OR the configured provider has no key, OR the key is invalid/expired (new `key_health`: persisted `providerKeyInvalid` flag set by a rejected chat or a quick startup `GET …/models` probe; xAI 400 "Incorrect API key"/401/403, Anthropic 401; offline/5xx/429 never count), OR AddOns is missing. Same version + working key stays menu-bar only; **Setup…** unchanged. A new key in the wizard clears the flag. `keyProbeOnStartup: false` skips the probe. `bridge.log` gate line now has `reason=` / `token=`.
- **Provider picker = xAI (Grok) + Claude only**: ChatGPT / Gemini / Other "Coming soon" rows removed from the wizard.
- **Old sequential first-run popups removed on Mac/Windows GUI**: the wizard is the only install UI (no more wizard + legacy provider/key/AddOns dialogs). Headless and the Linux no-wizard dev path keep the old prompts / exit 2.
- **Menu bar shows app version** (**0.1.31**, Mac): disabled dropdown row `WoWGrok <version>` from `bridge_py.__version__` so a wrong-binary launch (e.g. leftover `~/wowgrok-build-*`) is obvious. Startup always logs `app_version` / `executable` / `frozen` / `applications` to `bridge.log` before the onboard gate; frozen binaries outside `/Applications` or `~/Applications` get a soft warning (no hard block). Docs: launch from Applications; Setup… path unchanged.
- **Menu bar Setup…** (toward **0.1.29**, Mac): re-opens the onboard wizard (Connect your AI) on demand without quitting. The wizard runs in its own `--onboard-setup` process (Tk never shares the rumps/AppKit run loop); if provider / key / AddOns changed, the bridge exits with code 75 and the supervisor relaunches it immediately with the new config. An already-stored key shows as "{Provider} is connected." so Continue works without re-pasting.
- **Show the onboard wizard once per app version bump** (locked product rule): auto-open the NQA wizard **only** when the running `bridge_py.__version__` differs from `lastSeenAppVersion` in `config.json` (missing → show once). Closing it (Done / Finish later / close) writes `lastSeenAppVersion`. Same app version never auto-shows — even when setup is incomplete (menu bar only; **Setup…** still opens it; incomplete same-version GUI uses the sequential provider/key/AddOns prompts). Legacy `onboardWizardVersion` (PR #45) is deleted only — never invented as `lastSeenAppVersion`. Headless exit 2 is unchanged.
- **In-app setup wizard** (toward **0.1.28**, Mac + Windows): first launch shows a dark two-pane onboarding UI (Download → Connect your AI → Say hi in game) with **WoWGrok** branding (not a NeverQuestAlone clone). Provider picker lists Claude / ChatGPT / Grok / Gemini / Other; **Claude** and **Grok (xAI)** connect with a real API-key flow (`provider` `claude` / `xai`); ChatGPT / Gemini / Other are Coming soon. Wired through `ensure_first_run_config` + `onboard_wizard.py` (reuses key storage / Windows Credential Manager, `install_addon` / slots; Screen Recording onboarding stays Mac-only). Windows copy uses tray / SmartScreen / Windowed wording; Mac keeps Applications / menu bar. Headless CLI unchanged.
- Optional Claude provider on the shared Python bridge (`provider`: `xai` or `claude`). xAI stays the default. Claude calls the Anthropic Messages API (`ANTHROPIC_API_KEY` or `claudeApiKey`, default model `claude-sonnet-4-5`) through the same inbox/outbox, so the in-game addon protocol stays the same. Set the keys in local `config.json` (dev: `bridge_py/config.json`; Mac app: Application Support; Windows: next to the exe).
- First-run GUI (Mac app / Windows exe, shared `first_run.py`) prompts for **xAI or Claude**; Enter / default button keeps xAI. Choosing Claude without a key asks for the Anthropic key in the same setup flow.
- Windows: API keys (`apiKey`, `claudeApiKey`) are stored in **Windows Credential Manager** (generic credentials `WoWGrok/apiKey`, `WoWGrok/claudeApiKey`, via advapi32 `CredWriteW`/`CredReadW`; no new dependency). Saving config moves a non-empty key into Credential Manager, checks the read-back, and only then blanks it in `config.json`. Existing installs migrate on the next launch, and if the write fails the key stays in `config.json`. Lookup order: env var, then `config.json`, then Credential Manager. Keys are never logged. Mac and Linux are unchanged (`config.json`).
- Windows install docs rewritten as **Set up in 2 to 3 minutes** (download the app, paste an API key, log in and play), with fair questions covering SmartScreen (unsigned: More info → Run anyway), why the desktop app and the top-left pixel bar exist, Windowed / Windowed (Fullscreen), and where the key is stored.
- Mac install docs rewritten as **Set up in 2 to 3 minutes** (download the app and addon, connect your AI, start questing), with fair questions covering Gatekeeper (Control-click → Open / Open Anyway), Screen Recording + Quit/reopen, why the desktop app and the top-left pixel bar exist, Windowed / borderless, and where the key is stored (`config.json` in Application Support).

### Changed

- Bridge talks to the xAI Grok API (`POST /v1/responses`, default model `grok-4-latest`) instead of spawning the Claude Code CLI. Conversations use `previous_response_id` with a local history fallback.
- macOS support: `setup.js` finds the client under `/Applications` and `~/Applications`; experimental `bridge/capture-mac.js` captures the pixel strip (Screen Recording, Retina).
- `claudePath` / `permissionMode` removed. `allowedTools` is an ignored empty array. The in-game Allow button is a no-op (Grok API chat has no local tool allowlist).
- Requires Node 20+ (`fetch`). Auth is `XAI_API_KEY` or `config.json` `apiKey`.
- Rename and Folder moved off the bottom row into a small menu that opens when you right-click a chat in the left panel.
- Each chat row has a trash can that deletes the chat after an OK/Cancel confirm; `/wow-grok delete` still deletes without asking.
- Send sits at the right end of the input box instead of at the left of the bottom row.
- The bridge no longer exits when the addon folder is missing from `Interface\AddOns`; it logs one warning and the banner shows `addon : NOT INSTALLED`.

### Fixed

- **Pick any AddOns folder; `_forever_` first** (**0.1.32**, Mac + Windows wizard): with several AddOns folders (e.g. `_classic_beta_`, `_forever_`, `_classic_era_`) the Download step now lists each one as a clickable row plus **Choose another folder…**; a pick is saved to `config.json` immediately and shown under "Currently using (config.json)". `FLAVORS` lists `_forever_` first and the wizard preselects it when present (an explicit earlier pick, `addonDirChosen`, is kept). Root cause of "can't pick `_forever_`": (1) the wizard's picker ran the legacy `prompt_addons_dir`, which only *listed* the folders in an info dialog and opened the native panel on a separate hidden Tk root beside the topmost wizard (now parented on the wizard window, topmost dropped while open, starts in the WoW root); (2) picking the `World of Warcraft` root coerced to the first flavor, `_classic_beta_`; (3) changing `addonDir` kept the old `savedVariablesFile` whenever the new flavor had no `WTF/Account` folder yet, so the bridge kept watching `_classic_beta_`. `addonDir`, `inboxFile` and `savedVariablesFile` now always move to the same flavor root (account kept from the old path, path computed only — nothing created under `WTF`). Setup… treats a SavedVariables/inbox change as a change: reinstalls the addon + slots into the new folder and restarts the bridge.

- **Mac onboard version-bump gate** (**0.1.30**): do not invent `lastSeenAppVersion` from legacy `onboardWizardVersion`. PR #46 migrate previously set `lastSeenAppVersion` to the *current* build when only the legacy key was present, so first launch of **0.1.29** skipped the NQA wizard. Migrate now **deletes** the legacy key only and leaves `lastSeen` missing so this build still auto-shows once. Gate decisions (seen / current / show / legacy_key) are always logged to `bridge.log`. Users stuck with `lastSeenAppVersion` = `0.1.29` get a real bump via this version. To re-force: delete `lastSeenAppVersion` (and any `onboardWizardVersion`) from `~/Library/Application Support/WoWGrok/config.json`, or use **Setup…**.

- Deleting a chat in game now tells the bridge to forget its transcript and Grok conversation (a `d` strip record), so a later restore no longer brings the chat back. Deletions made while the bridge was away are resent with the next hello.
- On clients where the sound-file self-test fails (an empty `.wav` reports as playable), the addon can't hear the bridge's 30-second presence beats, and the status light went yellow 90 s after every reply, so each new message needed a Reconnect click and burned a slot. In that mode the light now allows for the 10-minute idle slot poll (green up to 12 min without news, "down" after 22), so it stays green while the bridge is running.
- A message sent while the light is not green is now sent automatically once the bridge answers the reconnect, instead of waiting for a second click on Send.

## [0.1.21] - 2026-09-24

### Added

- Mac release based on **0.1.13** trunk plus **shift-click link expansion** and **panel version title** only (from 0.1.20 BuildUI / ExpandLinks path).
- Panel title shows AddOn version via `GetAddOnMetadata` / `C_AddOns.GetAddOnMetadata` (e.g. `WoW Grok v0.1.21`).
- Shift-click ExpandLinks: with the WoWGrok input focused, InsertLink hooks insert item/spell/quest links; on Send, links become `[Name]` plus a "Linked from the game" tooltip block.

### Changed

- Bridge/app capture path restored from **0.1.19** (`capture_mac.py` CG strip / `screencapture -l`, `permissionPaused` resume smoke) without game-context protocol extras.

### Notes

- Keeps 0.1.13 pixel Send path, 7-field RecordFor (no ctx), and strip `SetScale(768 / physH)`.
- **Not included:** `GameContext` / `ContextToSend` / RecordFor ctx / hello ctx / `/wow-grok context` / SafeReload-on-Send / loadfile Inbox / SetScale(1) / capturePaused chat UX from 0.1.14–0.1.20.

## [0.3.0] - 2026-09-22

First public release.

### Added

- In-game chat window (`/wow-grok`) with multiple chats, each backed by its own persistent Claude Code session, running in parallel up to `maxParallel`.
- Outbound transport: messages drawn as a pixel strip in the top-left corner and decoded by a PowerShell screen capture.
- Inbound transport: a pool of 200 load-on-demand slot addons the bridge writes replies into, plus `Inbox.lua` for the `/reload` fallback.
- Empty-wav signal files for acknowledgements, reply readiness, per-action heartbeats, and a 30-second presence beat that drives the status light.
- Live progress in the working bubble: action count, elapsed time, and the files and commands Claude is touching.
- Replies echoed into the game chat; `/r` replies to Claude when it was the last to message you; `/ai <text>` sends from the chat box.
- **Allow & retry** button when Claude is denied a tool, which appends the rule to `allowedTools` and resumes.
- Per-chat working folder (`/wow-grok cd`, **Folder** button) resolved against the bridge's default folder.
- Bridge-side transcripts and automatic restore of chats after the client wipes addon saved data.
- `wow-grok` command (`npm link`) that uses the folder it is started from as the default project.
- `setup.js` installer: finds the client, copies the addon, writes `config.json`, builds the slot pool.
- Test suite: addon in a Lua VM with a stub client, protocol unit tests, slot-file round trip, codec-to-decoder round trip, and a live inject test.

[Unreleased]: https://github.com/chelinho139/wow-grok/compare/v0.3.0...HEAD
[0.3.0]: https://github.com/chelinho139/wow-grok/releases/tag/v0.3.0
