# broot and micro in psmux

Press Ctrl+Shift+E in Alacritty to show or hide broot.
The first press opens broot on the right in the directory of the active pane.
The next press saves the width in columns and moves broot to a temporary window.
Press Ctrl+Shift+E in the original window to restore the same process.
The directory, search, and selection stay in the browser.
Drag the divider to change the width. Each window remembers its own width.
The initial width is 25% of the window. A smaller window can limit the restored width.
New servers use `pane-action toggle-broot`. Older servers use `--toggle-sidebar`
and store the width in the name of the temporary window.

Click a text file once or select it and press Enter. The local build runs
the `open_micro` verb. The verb selects the leftmost micro pane in this window.
It selects the upper pane if two editors share the left edge.
The `foldertab` command activates the file if it is open. Otherwise it adds a tab.
If there is no editor, it starts micro on the left with 50% of the window width.
The root shown in broot sets the working directory for the new editor.
The `foldertabs` plugin restores the tabs for that directory and selects the requested file.
Use Alt+Q to save the tab list and exit micro.
Change `50%` in `open_micro.rs` and rebuild to adjust this width.

## Build on Windows

Use Rust and Cargo. Run the commands from the Terminal repository in PowerShell.
If the Cargo cache lacks broot 1.63.0, run `cargo install broot --version 1.63.0 --locked`.
Start with an empty `.broot-build` directory. Copy the source before you edit it.

```powershell
$cache = if ($env:CARGO_HOME) { $env:CARGO_HOME } else { "$HOME\.cargo" }
$source = Get-Item "$cache\registry\src\index.crates.io-*\broot-1.63.0" | Select-Object -First 1
if (!$source) { throw "Missing broot 1.63.0 source" }
New-Item -ItemType Directory -Force .broot-build, broot-bin
Copy-Item "$($source.FullName)\*" .broot-build -Recurse
Copy-Item broot\open_micro.rs, broot\sidebar.rs .broot-build\src
```

In `.broot-build/src/main.rs`, add `mod open_micro;` and `mod sidebar;` above
`fn main() -> ExitCode`. Insert this code at the start of `main`.

```rust
let action = sidebar::dispatch().or_else(|| {
    (std::env::args().nth(1).as_deref() == Some("--open-micro")).then(open_micro::open)
});
if let Some(result) = action {
    return match result {
        Ok(()) => ExitCode::SUCCESS,
        Err(error) => {
            eprintln!("{error}");
            ExitCode::FAILURE
        }
    };
}
```

In `.broot-build/src/browser/browser_state.rs`, replace
`self.displayed_tree_mut().try_select_y(y as usize);` with this code.

```rust
let tree = self.displayed_tree_mut();
if tree.try_select_y(y as usize)
    && FileTypeCondition::TextFile.accepts_path(tree.selected_line().target())
{
    return Ok(CmdResult::ExecuteSequence {
        sequence: Sequence::new(":open_micro", None),
    });
}
```

Insert this code immediately inside `if tree.selection == y as usize + tree.scroll {`.
It prevents a second click from opening the same file again.

```rust
if FileTypeCondition::TextFile.accepts_path(tree.selected_line().target()) {
    return Ok(CmdResult::Keep);
}
```

Close all local broot processes before you replace the executable.

```powershell
cargo build --locked --release --manifest-path .broot-build\Cargo.toml --bin broot --config 'profile.release.lto=false' --config 'profile.release.codegen-units=16'
if ($LASTEXITCODE) { throw "Build failed" }
Copy-Item .broot-build\target\release\broot.exe, .broot-build\LICENSE broot-bin -Force
```

Add the directory that contains `tmux.exe` to PATH before you start broot.
It looks for micro
in `%LOCALAPPDATA%\Programs\micro` and then in PATH.
Set the executable path in `verbs.hjson` and `.psmux.conf` if you move the repository.
Use the micro bindings in `micro/bindings.json`. F6 cancels a prompt.
Ctrl+E opens the micro command line.
