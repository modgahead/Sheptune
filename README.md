<p align="center">
  <img src="docs/icon.png" width="128" height="128" alt="Sheptune icon: a sheep whose wool is a voice waveform">
</p>

<h1 align="center">Sheptune</h1>

<p align="center">
  <b>Silent but wordy.</b> A local voice keyboard for macOS.<br>
  Hold a key, speak, release: the text appears at your cursor in any app.
</p>

<p align="center">English · <a href="README.uk.md">Українська</a></p>

---

Sheptune turns speech into text on your Mac with Whisper, so audio never leaves the computer.
It understands English and Ukrainian, including sentences that mix the two. If you hold Shift,
Claude tidies the text through the Claude Code sign-in you already have: no API key and no
extra subscription.

The name is the Ukrainian word "шептун" (whisperer) with a tune in it.

## Features

- **Works in any app.** The text is inserted where your cursor is.
- **Private.** Speech recognition runs on the Mac. Audio is never sent anywhere.
- **English and Ukrainian**, also mixed in one sentence.
- **Optional cleanup with Claude.** Fixes punctuation, removes filler words, applies
  self-corrections ("on Friday, no wait, Thursday" becomes "on Thursday") and writes English
  terms spoken inside a Ukrainian sentence in Latin script ("pull request", not "пул реквест").
- **Hands-free mode.** Double-tap the key to keep recording without holding it.
- **Your own vocabulary.** List names and terms that should always be spelled your way.
- **History.** The last 10 dictations stay in the menu bar, in case a paste goes wrong.

## How to use it

| Gesture | Result |
|---|---|
| Hold Right Option | Record while held, insert on release |
| Hold Right Option + Shift | Insert after Claude cleanup (about 2–3 seconds longer) |
| Double-tap Right Option | Record hands-free; tap again to finish |
| Esc | Cancel the recording |

You can change the key to Right Command, Right Control or Fn in Settings.

## Requirements

- A Mac with Apple Silicon and macOS 26
- Xcode 26 command-line tools: `xcode-select --install`
- About 2 GB of free disk space for the speech model
- Optional, only for cleanup: [Claude Code](https://claude.com/claude-code) installed and signed in

## Install

```sh
git clone https://github.com/modgahead/Sheptune.git
cd Sheptune
scripts/install.sh
```

The script builds the app, puts it in `/Applications` and opens it. The first time, macOS may
ask to let `codesign` use a key: choose **Always Allow**.

Then follow the setup guide that opens:

1. Allow **Microphone** access, so Sheptune can hear you.
2. Allow **Accessibility** access, so it can notice the dictation key and insert text.
3. Wait for the speech model to download (1.5 GB, once). The first preparation takes a few
   minutes; later launches take seconds.

When the sheep appears in the menu bar, hold Right Option and speak.

### Update

```sh
cd Sheptune
git pull
scripts/install.sh
```

Your settings, history and the speech model are kept.

### Uninstall

```sh
pkill -x Sheptune
rm -rf /Applications/Sheptune.app ~/Library/Application\ Support/Sheptune
defaults delete local.sheptune
```

## Privacy

| What | Where it goes |
|---|---|
| Audio | Nowhere. It is processed on the Mac and not saved. |
| Text | Stays on the Mac. Only when you hold Shift, it is sent to Claude through your own Claude Code sign-in. |
| History | A file on the Mac. You can turn it off in Settings. |
| Network | One download of the speech model from Hugging Face. |

## Settings

Open them from the sheep in the menu bar.

- **General:** open at login, sounds, history, permission status.
- **Shortcut:** which key starts dictation.
- **Transcription:** language (automatic, English or Ukrainian) and your vocabulary.
- **Cleanup:** turn Claude cleanup on or off, test it, and edit the instructions Claude follows.

## Troubleshooting

- **Nothing happens when I hold the key.** Open Settings › General and check that Microphone
  and Accessibility are both allowed. The menu bar shows a crossed-out microphone while
  something is missing.
- **"Cleanup unavailable. Inserted as spoken."** Claude Code is not installed, not signed in,
  or offline. Run `claude auth login` in Terminal, then press Run Test in Settings › Cleanup.
- **The Fn key also opens the emoji picker.** Set System Settings › Keyboard › "Press 🌐 key
  to" to "Do Nothing".
- **Ukrainian comes out in another language.** Set Settings › Transcription › Language to
  Ukrainian instead of automatic detection.
- **Text was not typed into a password field.** That is on purpose: the text is on the
  clipboard instead.

## Development

```sh
swift test            # unit tests
scripts/bundle.sh     # builds build/Sheptune.app
scripts/make-icon.sh  # regenerates the app icon after editing scripts/make-icon.swift
```

- `Sources/SheptuneCore` – logic without UI: hotkey state machine, Claude cleanup call, history.
- `Sources/Sheptune` – the app: key monitor, recorder, transcriber, paste, HUD, settings, setup guide.
- `Tests/SheptuneCoreTests` – tests for the core.

Speech recognition uses Whisper large-v3 turbo through
[WhisperKit](https://github.com/argmaxinc/argmax-oss-swift).

### Manual test checklist

- [ ] Dictate one sentence each in English and Ukrainian, and one mixing them.
- [ ] Paste lands correctly in TextEdit, Terminal, a browser text field, Slack and Notes.
- [ ] Clipboard holds what it held before, half a second after dictating.
- [ ] Shift cleanup returns tidied text in the same language(s).
- [ ] Shift cleanup writes English terms spoken inside a Ukrainian sentence in Latin script
      ("pull request", not "пул реквест").
- [ ] With a wrong Claude Code path in Settings, Shift dictation inserts the raw text and says so.
- [ ] With Wi-Fi off, plain dictation works; Shift dictation falls back to raw text.
- [ ] In a password field, nothing is typed; the text is on the clipboard and the pill says so.
- [ ] Double-tap locks; tap finishes; Esc cancels; Option+E still types ´ without recording.
- [ ] Microphone denied / Accessibility revoked: the menu and the pill say what is missing.
- [ ] Reduce Motion, Reduce Transparency and VoiceOver: pill stays readable and is announced.

## License

[MIT](LICENSE)
