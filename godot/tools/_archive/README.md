# tools/_archive

Tools retired from use. This folder holds a `.gdignore`, so Godot does not import, parse or list
anything in it; the files are kept for their history and can be restored by moving them back.

## theme_scaffold.gd (retired 2026-10-17, refactor phase 8)

It generated a starter `Theme` from a hard-coded generic palette. Its role list drifted from the real
themes, which have kept growing, so a theme made with it started out missing roles. A new theme now
starts from a copy of a shipped one:

    godot --headless --path godot --script res://tools/theme_build.gd -- --new=my-theme [--from=neo-dark]

then register the name in `ThemeManager.THEMES`, edit `data/palettes/my-theme.tres` and run
`... theme_build.gd -- --apply`.