# TS-Doriax editor extension

Doriax editor extension that creates a TSTL workspace from a **Plugins** menu
window.

Repository:

```text
https://github.com/CodeLazier/TS-Doriax-Editro-Plugin
```

## Install

Clone into a project:

```powershell
git clone https://github.com/CodeLazier/TS-Doriax-Editro-Plugin.git `
  <project>/plugins/TS-Doriax
```

Or into the Doriax plugin library:

```powershell
cd $env:APPDATA\Doriax\plugins
git clone https://github.com/CodeLazier/TS-Doriax-Editro-Plugin.git TS-Doriax
```

The plugin is the entry point: clone it first, then use its window to install
the TSTL workspace. The TSTL package is fetched automatically and does not need
to be installed or configured by the user. Trust the project when the editor
asks; a project plugin only runs in trusted projects.

## Use

```text
Plugins → TS-Doriax
```

The folder and UI name is `TS-Doriax`. The descriptor name is `TS_Doriax`.
When generation finishes, the editor Output window shows a prominent
`TS-Doriax: TSTL environment created successfully` banner with the TS project
folder, assets directory and Lua directory.

Configure:

- **Project**: defaults to the open project.
- **TS project folder name**: default `ts`. It only changes the generated
  workspace directory name; it does not affect TSTL behavior.
- **Advanced**: collapsed by default. The TSTL installer command defaults to
  `npx --yes github:CodeLazier/TS-Doriax`; users normally never need to open
  or edit it. Point it at a local checkout only while developing.
- **Doriax editor**: auto-detected from the project's `.vscode/launch.json`
  when empty. **Detect editor** fills it again. Doriax's editor-extension API
  does not currently expose the running editor executable itself.
- **Use assets directory**: checked by default. The plugin calls
  `set_project_asset_dirs` with `assets_dir = assets`, creates the directory
  when missing, and points the engine assets root there. The plugin also creates the directory itself when the editor action returns early because the root is already configured.
- **Assets directory**: editable path, default `assets`.
- **Use scripts Lua directory**: checked by default. The plugin calls the
  editor action `set_project_asset_dirs` with `lua_dir = scripts`, creates the
  directory when missing, and writes generated Lua there. It also verifies and creates the directory when the editor action is a no-op. Uncheck it to write
  to the project root instead; the project Lua directory is then left
  unchanged. If this editor build lacks that action, the window displays a
  message telling you to set the Lua directory manually.
- **Lua directory**: editable path, default `scripts`.
- **Package manager**: npm, pnpm, yarn or bun. Install and build commands are
  derived automatically; there are no manual command fields.
- **Source maps**: enables `sourceMap` / `sourceMapTraceback` for future
  lldebugger support.
- **Install dependencies** / **Build after install** (off by default).

Keeping assets and scripts in their own directories prevents the `ts/`
translation sources from being picked up by an export whose assets root is the
project root.

Press **Install TS dev environment**. No npm package setup is required.

**Reset settings** restores the defaults (including `ts`, `scripts`, `assets` and the GitHub installer command) and saves them.

Settings are stored in the private file:

```text
plugins/TS-Doriax/.ts-doriax.settings
```

The command runs in the background and its output is shown in the window. The
editor stays responsive. On Windows, the temporary cmd window closes itself after the installation finishes.

## Safety

The editor extension runs Lua with standard operating system access. It only
runs in a trusted project and invokes the CLI command you configure. Review the
CLI path before pressing Generate.

## lldebugger

The current scaffold does not start `lldebugger` in a script constructor:
constructor code runs while the editor reads script properties. Source maps are
prepared when **Source maps** is enabled; actual engine-side lldebugger support
is still pending in Doriax.

## Files

```text
TS-Doriax/
  doriax-plugin.yaml
  editor/main.lua
  README.md
```
