# Motion Nudge

**Nudge clips around in Premiere Pro by the pixel, from a small panel or from the knobs on a MIDI controller.**

![Premiere Pro](https://img.shields.io/badge/Premiere%20Pro-2021%2B-9999FF?logo=adobepremierepro&logoColor=white)
![Platform](https://img.shields.io/badge/platform-macOS-lightgrey)
![License: MIT](https://img.shields.io/badge/license-MIT-green)

---

## What is it?

Fine-tuning a clip's **Position, Scale or Rotation** in Premiere Pro usually means scrubbing tiny blue numbers in the Effect Controls panel, or typing values in by hand. Motion Nudge makes that physical:

- **Panel:** a small Premiere panel with arrow buttons that move the selected clips by a set number of pixels.
- **MIDI controller:** turn a knob on a MIDI controller (built for the Behringer **X-Touch Mini**, but works with any controller) to move, scale or rotate the selected clips. Hold a button and move the fader to change **Lumetri Color exposure**.

It works on **every selected clip at once**, respects **keyframes** (it edits the value at the playhead and adds a keyframe if needed), and makes each change a normal undoable edit.

```
 ┌──────────────┐  knob turn   ┌──────────────┐  HTTP (localhost)  ┌────────────────────┐  ExtendScript  ┌──────────────┐
 │ MIDI control │ ───────────▶ │  Hammerspoon │ ─────────────────▶ │ Motion Nudge panel │ ─────────────▶ │ Selected     │
 │ (X-Touch...) │              │    script    │  /adjust?dx=5...   │  (CEP extension)   │  adjustMotion  │ clip(s)      │
 └──────────────┘              └──────────────┘                    └────────────────────┘                └──────────────┘
                                                                     ▲ arrow buttons
```

## Features

| | |
|---|---|
| ↔️ **Position** | Move clips left/right/up/down in sequence pixels |
| 🔍 **Scale** | Grow or shrink clips in percent steps (handles non-uniform scale) |
| 🔄 **Rotation** | Rotate clockwise / anticlockwise in degree steps |
| ☀️ **Exposure** | Change Lumetri Color › Basic Correction › Exposure from a fader. Lumetri Color is added automatically if the clip doesn't have it |
| 🎯 **Multi-clip** | Applies to every selected video clip |
| 🔑 **Keyframe aware** | On keyframed parameters it edits (or creates) the keyframe at the playhead |
| ⚡ **Fast / slow modifiers** | Hold a button for 5× bigger or 5× smaller steps |
| 🔒 **Local only** | The MIDI bridge listens on `127.0.0.1` only |

## Requirements

- **Adobe Premiere Pro** 2021 (v15) or newer. Tested on 2025–2027.
- **macOS** (the install script and MIDI bridge are macOS-only; the panel itself is cross-platform CEP).
- For MIDI control: **[Hammerspoon](https://www.hammerspoon.org/)** and a MIDI controller.

## Installation

```bash
git clone https://github.com/macieknitka/motion-nudge.git
cd motion-nudge
./install.sh
```

`install.sh` copies the extension to `~/Library/Application Support/Adobe/CEP/extensions/MotionNudge` and turns on `PlayerDebugMode`, which Premiere needs to load unsigned extensions.

Restart Premiere Pro, then open **Window › Extensions › Motion Nudge**.

<details>
<summary>Windows (panel only)</summary>

1. Copy `CSXS`, `host`, `js` and `index.html` into `%APPDATA%\Adobe\CEP\extensions\MotionNudge\`.
2. In the registry, under `HKEY_CURRENT_USER\Software\Adobe\CSXS.<version>` (for versions 9–13), add the string value `PlayerDebugMode` = `1`.
3. Restart Premiere Pro.

The MIDI bridge uses Hammerspoon and is macOS-only.
</details>

## Usage

### Panel

1. Select one or more clips in the timeline.
2. Set **Step** (pixels per click).
3. Click the arrows.

The status line shows how many clips changed, or why nothing did.

### MIDI controller

1. Install [Hammerspoon](https://www.hammerspoon.org/) and give it Accessibility permission when asked.
2. Copy [`hammerspoon-init.lua`](hammerspoon-init.lua) to `~/.hammerspoon/init.lua`, or `require` it from your existing config.
3. Edit the **settings** block at the top of the file:
   - `DEVICE`: your controller's name. Every MIDI device found is printed in the Hammerspoon Console.
   - `KNOBS`: which CC number controls which property, and how much one step changes it.
   - `MODE`: how your knobs send values (`relative`, `offset64`, `center64` or `absolute`).
   - `FAST_NOTE`, `SLOW_NOTE`, `EXPOSURE_NOTE`: buttons for the step modifiers and the exposure fader.
4. **Reload Config** in Hammerspoon.
5. Keep the Motion Nudge panel open in Premiere. Docking it somewhere small is fine.

The knobs only act while Premiere is the frontmost app.

> **Tip:** with `PRINT_MIDI = true`, every knob turn and button press is logged in the Hammerspoon Console. Use this to find your controller's CC and note numbers.

#### Default mapping (X-Touch Mini, MC mode)

| Control | Action |
|---|---|
| Knob CC 16 | Position X (±5 px) |
| Knob CC 17 | Position Y (±5 px) |
| Knob CC 18 | Scale (±1 %) |
| Knob CC 19 | Rotation (±1°) |
| Hold note 84 | Steps ×5 |
| Hold note 85 | Steps ÷5 |
| Hold note 45 + fader | Exposure (full fader travel = 10 stops) |

## Local HTTP API

While the panel is open, it serves one endpoint on `127.0.0.1:37710`. The Hammerspoon script uses it, but anything that can make an HTTP request can too: Stream Deck, Keyboard Maestro, `curl`.

```
GET http://127.0.0.1:37710/adjust?dx=&dy=&ds=&dr=&de=
```

| Param | Meaning | Unit |
|---|---|---|
| `dx` | Position X change (+ = right) | sequence pixels |
| `dy` | Position Y change (+ = down) | sequence pixels |
| `ds` | Scale change | percent points |
| `dr` | Rotation change (+ = clockwise) | degrees |
| `de` | Lumetri exposure change (kept within −5…+5) | stops |

All parameters are optional and default to `0`. The response is `200 OK|<message>` on success, or `409 ERR|<reason>` otherwise.

```bash
# move selected clips 10 px right and 2 % bigger
curl "http://127.0.0.1:37710/adjust?dx=10&ds=2"
```

## Project structure

```
.
├── CSXS/manifest.xml       # CEP extension manifest (panel, Node enabled)
├── index.html              # Panel UI
├── js/main.js              # Panel logic + local HTTP endpoint
├── host/nudge.jsx          # ExtendScript: reads/writes Motion & Lumetri parameters
├── hammerspoon-init.lua    # MIDI → HTTP bridge for Hammerspoon
└── install.sh              # macOS installer
```

## Troubleshooting

| Problem | Fix |
|---|---|
| Panel isn't in Window › Extensions | Run `install.sh` again and fully restart Premiere. Check that `defaults read com.adobe.CSXS.12 PlayerDebugMode` prints `1`. |
| "Nothing changed (keyframed clip…)" | The parameter has keyframes and the playhead isn't over the clip. Move the playhead onto it. |
| Hammerspoon alert "panel not open" | Open Window › Extensions › Motion Nudge. The HTTP endpoint only runs while the panel is open. |
| "MIDI endpoint error: EADDRINUSE" | Something else is using port 37710. Change `PORT` in both `js/main.js` and `hammerspoon-init.lua`. |
| Knobs jump or move the wrong way | Try another `MODE`, or flip the sign of `amount` in `KNOBS`. |

## Limitations

- Uses Adobe's **CEP** extension system, which still works in current Premiere releases but is being replaced by UXP.
- Adding Lumetri Color automatically relies on Premiere's undocumented QE API.
- Only video clips are affected. Audio clips in the selection are skipped.

## Contributing

Issues and pull requests are welcome. See [CONTRIBUTING.md](CONTRIBUTING.md).

## License

[MIT](LICENSE) © 2026 macieknitka
