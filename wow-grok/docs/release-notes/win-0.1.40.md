# WoW Grok Windows v0.1.40 — reads the new pixel strip, plus the 0.1.37 to 0.1.40 fixes

This is the Windows build of WoWGrok 0.1.40. It matches the Mac release: https://github.com/Odysseaus/wow-addons/releases/tag/wow-grok-mac-v0.1.40-r2

## What was wrong, and what this fixes on Windows

- **The Windows app can now read the in-game message strip from add-on 0.1.38 and newer.** Add-on 0.1.38 added a small ruler above the strip so the app can find it on any screen size. The old Windows reader only looked at the top-left corner, so it could not see that strip and messages would not get through. The Windows reader now finds the ruler, measures the cell size, and reads the strip below it. If the ruler is not there (an older add-on), it still reads the old top-left strip.
- **Connect works again after WoW crashes or is killed** (0.1.37). If WoW closes before it saves its message counter, the app no longer ignores every new message.
- **Pixel strip no longer depends on your screen** (0.1.38). Scale changes such as unplugging a monitor are picked up on the fly. The capture log now says why it can't read the strip instead of staying silent.
- **Status light and sound fixes** (0.1.38). The add-on's sound self-test no longer thinks an empty sound file works, so the "bridge is alive" light behaves.
- **Replies show up when an old reply sound is left over from the last message** (0.1.39).
- **Typing `/target` and other protected commands no longer gets blocked** (0.1.40). The add-on no longer hooks the chat box, so it can't taint them.
- The add-on is version **0.1.40**. The app copies it into AddOns when it starts (it backs up the old files first). Type `/reload` in game to load it.

## Mac only, not in this build

- The Quit cleanup that stops leftover helper processes is Mac-only (the menu bar app and its screen-capture helper). Windows has no capture helper process. The tray icon's **Quit** works as before.
- The removal of background `osascript` calls, the Mac screen capture changes, Move to Applications and Mac signing do not apply here.

## Set up in 2 to 3 minutes

1. **Download the app. It installs the add-on.** Run `WoWGrok.exe`. It is unsigned, so if SmartScreen says "Windows protected your PC", click **More info → Run anyway**. Confirm your AddOns folder.
2. **Connect your AI.** Choose xAI or Claude and paste that API key. Keys are stored in Windows Credential Manager.
3. **Log in and play.** Leave the tray icon **Running**. Use Windowed or Windowed (Fullscreen), restart WoW, enable WoW Grok, then type `/wow-grok` or `/grok`.

Full guide: https://github.com/Odysseaus/wow-addons/blob/main/wow-grok/docs/INSTALL-WINDOWS.md
