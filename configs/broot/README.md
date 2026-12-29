# broot and micro in psmux

Press Ctrl+Shift+E in Alacritty to show or hide broot.
The first press opens broot on the right in the directory of the active pane.
The next press hides the focused panel and keeps broot running.
Press Ctrl+Shift+E in the original window to restore the same process.
The directory, search, and selection stay in the browser.
Drag the divider to change the width. Each window remembers its own width.
The initial width is 25% of the window. A smaller window can limit the restored width.

Click a text file once or select it and press Enter. The local build runs
the `open_micro` verb. The verb selects the leftmost micro pane in this window.
It selects the upper pane if two editors share the left edge.
The `foldertab` command activates the file if it is open. Otherwise it adds a tab.
If there is no editor, it starts micro on the left with 50% of the window width.
The root shown in broot sets the working directory for the new editor.
The `foldertabs` plugin restores the tabs for that directory and selects the requested file.
Use Alt+Q to save the tab list and exit micro.
Change `50%` in `components/broot/src/open_micro.rs` and rebuild to adjust this width.

Run `cargo xtask dist` from the zomb project root. The launcher sets BROOT_CONFIG_DIR. The broot binary uses micro.exe and tmux.exe from the same directory.
