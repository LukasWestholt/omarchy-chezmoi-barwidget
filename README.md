# Chezmoi Status

An Omarchy (Quattro shell) bar widget that watches [chezmoi](https://www.chezmoi.io/)
and shows whether your dotfiles are in sync. On an interval, it checks three
independent things and puts the chezmoi logo in the bar, dimmed when
everything is up to date and with a badge (counting all three) when it isn't:

1. **Pending changes** — `chezmoi status`'s "target state differs from
   destination" column. Fixed by `chezmoi apply` (source → destination).
2. **Local edits not tracked yet** — `chezmoi status`'s "destination changed
   outside chezmoi" column. Fixed by `chezmoi add <path>` (destination →
   source). Note that `chezmoi apply` overwrites these too, since apply
   doesn't check whether a file drifted for a good reason — add first if you
   want to keep the edit.
3. **Unpushed source commits** — the chezmoi source repo (`chezmoi
   source-path`) is ahead of its remote. Even with chezmoi's own
   `git.autoCommit`/`autoPush` config enabled, a commit made outside chezmoi
   (e.g. a manual `git commit` in the source directory) won't trigger
   autoPush, so this can drift silently. Fixed with `chezmoi git -- push`.

- **Dimmed icon, no badge** — nothing outstanding in any of the three.
- **Full-color icon with a count badge** — the total across all three; click
  to see the breakdown.
- **Red "!" badge** — `chezmoi` isn't on `PATH`, or a status check failed.

Clicking the icon opens a panel with the breakdown and buttons: **Refresh**,
**Show diff** (`chezmoi diff`), **Apply** (`chezmoi apply`), a per-file
**Add** (`chezmoi add`) next to each untracked local edit, and **Push**
(`chezmoi git -- push`) when the source repo is ahead.

![Chezmoi Status panel open, showing 2 pending changes, 1 local edit not yet tracked, and 1 unpushed commit](preview.png)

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
- In the panel: **Refresh**, **Show diff** (`chezmoi diff`), **Apply**
  (`chezmoi apply`, enabled when changes are pending), a per-file **Add**
  next to each untracked local edit, and **Push** (`chezmoi git -- push`,
  enabled when the source repo is ahead of its remote).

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

## Credits

`icon.png` is chezmoi's own logo, from the
[chezmoi repository](https://github.com/twpayne/chezmoi/tree/master/assets/images)
(MIT licensed), used here to identify the tool this widget reports on.
