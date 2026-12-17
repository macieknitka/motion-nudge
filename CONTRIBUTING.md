# Contributing

Thanks for helping improve Motion Nudge!

## Reporting bugs

Open an issue and include:
- Premiere Pro version and macOS version
- what you did, what you expected, and what happened
- the panel's status message, and the Hammerspoon Console output if MIDI is involved

## Development setup

1. Clone the repo and run `./install.sh`. Run it again after every change, then close and reopen the panel. Changes to `host/nudge.jsx` need a Premiere restart.
2. Debug the panel with Chrome DevTools. Add a `.debug` file next to `index.html`:
   ```xml
   <?xml version="1.0" encoding="UTF-8"?>
   <ExtensionList>
     <Extension Id="com.motionnudge.panel.main">
       <HostList><Host Name="PPRO" Port="8098"/></HostList>
     </Extension>
   </ExtensionList>
   ```
   Then open `http://localhost:8098` while the panel is open.

## Code style

- `host/nudge.jsx` is **ExtendScript (ES3)**: no `let`/`const`, arrow functions, `JSON`, or array methods like `forEach`.
- Keep host functions prefixed with `mn_` to avoid clashing with other extensions' globals.
- Host functions return `"OK|message"` or `"ERR|message"`.

## Pull requests

- Keep each PR focused on one change.
- Update `README.md` and `CHANGELOG.md` (under an `Unreleased` heading) when behaviour changes.
- Test in Premiere with both keyframed and non-keyframed clips.
