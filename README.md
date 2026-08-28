# Chezmoi Status

An Omarchy (Quattro shell) bar widget that watches [chezmoi](https://www.chezmoi.io/)
and shows whether your dotfiles are in sync. It polls `chezmoi status` on an
interval and puts a small icon in the bar:

- **Dim check** — nothing pending, source and target state match.
- **Highlighted icon with a count** — N files differ; click to see which ones.
- **Warning triangle** — `chezmoi` isn't on `PATH`, or the status check failed.

Clicking the icon opens a panel listing the pending files, with buttons to
refresh, show `chezmoi diff`, and run `chezmoi apply`.

## Requirements

- The `chezmoi` CLI must be installed and on `PATH` for the user running
  `omarchy-shell`.

## Install

```sh
omarchy plugin add https://github.com/LukasWestholt/omarchy-chezmoi-barwidget.git --enable
```

## Usage

- **Left click** — open/close the details panel.
- **Middle click** — refresh immediately without opening the panel.
- In the panel: **Refresh**, **Show diff** (runs `chezmoi diff`), and
  **Apply** (runs `chezmoi apply`, only enabled when changes are pending).

## Configure

```sh
omarchy bar move io.github.lukaswestholt.chezmoi-status --section center
```

The refresh interval (default 60s) can be changed from the plugin's settings
in the bar-widget picker, or by editing its entry in
`~/.config/omarchy/shell.json`.

## Remove

```sh
omarchy plugin remove io.github.lukaswestholt.chezmoi-status
```
