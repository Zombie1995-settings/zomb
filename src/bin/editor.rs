use std::{
    env, io,
    path::PathBuf,
    process::{Command, ExitCode},
    thread,
    time::{Duration, Instant},
};

struct Project {
    tmux: PathBuf,
    broot: PathBuf,
    source: String,
    dir: PathBuf,
}

impl Project {
    fn tmux(&self, args: &[&str]) -> io::Result<String> {
        let out = Command::new(&self.tmux).args(args).output()?;
        if !out.status.success() {
            return Err(io::Error::other(format!(
                "tmux {}: {}",
                args[0],
                String::from_utf8_lossy(&out.stderr).trim()
            )));
        }
        Ok(String::from_utf8_lossy(&out.stdout).trim_end().to_owned())
    }

    fn sidebar(&self) -> io::Result<Option<(String, PathBuf)>> {
        let rows = self.tmux(&[
            "list-panes",
            "-t",
            &self.source,
            "-F",
            "#{pane_id}|#{pane_left}|#{pane_current_command}|#{pane_current_path}",
        ])?;
        let mut found = false;
        let mut browsers = Vec::new();
        for row in rows.lines() {
            let mut fields = row.splitn(4, '|');
            let (Some(id), Some(left), Some(cmd), Some(path)) =
                (fields.next(), fields.next(), fields.next(), fields.next())
            else {
                continue;
            };
            if id == self.source {
                found = true;
            } else if is_broot(cmd) {
                browsers.push((left.parse::<u16>().unwrap_or_default(), id, path));
            }
        }
        if !found {
            return Err(io::Error::other("Cannot locate the calling pane"));
        }
        Ok(browsers
            .into_iter()
            .max()
            .map(|(_, id, path)| (id.into(), path.into())))
    }

    fn open_sidebar(&self) -> io::Result<()> {
        let (id, cwd) = if let Some(side) = self.sidebar()? {
            side
        } else {
            // The native action also restores a hidden sidebar.
            let active = self.tmux(&["display-message", "-p", "#{pane_id}"])?;
            if active != self.source {
                return Err(io::Error::other("Run editor in the active pane"));
            }
            self.tmux(&["pane-action", "side:files"])?;
            let deadline = Instant::now() + Duration::from_secs(5);
            loop {
                if let Some(side) = self.sidebar()? {
                    break side;
                }
                if Instant::now() >= deadline {
                    return Err(io::Error::other("Cannot open broot with side:files"));
                }
                thread::sleep(Duration::from_millis(80));
            }
        };
        self.tmux(&["select-pane", "-t", &self.source])?;
        if !cwd.as_os_str().is_empty() && cwd.canonicalize().ok() == Some(self.dir.canonicalize()?)
        {
            return Ok(());
        }
        // Check the process again before replacing a browser from another project.
        let cmd = self.tmux(&[
            "display-message",
            "-p",
            "-t",
            &id,
            "#{pane_current_command}",
        ])?;
        if !is_broot(&cmd) {
            return Err(io::Error::other("The broot pane changed"));
        }
        self.tmux(&[
            "respawn-pane",
            "-k",
            "-t",
            &id,
            "-c",
            &self.dir.to_string_lossy(),
            &self.broot.to_string_lossy(),
        ])?;
        Ok(())
    }
}

fn is_broot(cmd: &str) -> bool {
    cmd.eq_ignore_ascii_case("broot") || cmd.eq_ignore_ascii_case("broot.exe")
}

fn run() -> io::Result<()> {
    let mut args = env::args_os().skip(1);
    let target = args.next().unwrap_or_else(|| ".".into());
    if args.next().is_some() {
        return Err(io::Error::other("Usage: editor [directory]"));
    }
    let source = env::var("TMUX_PANE").map_err(|_| io::Error::other("Run editor inside psmux"))?;
    let exe = env::current_exe()?;
    let root = exe.parent().unwrap();
    let micro = root.join("micro.exe");
    let broot = root.join("broot.exe");
    if !broot.is_file() {
        return Err(io::Error::other(format!("Cannot find {}", broot.display())));
    }
    env::set_current_dir(&target)
        .map_err(|err| io::Error::other(format!("{}: {err}", target.to_string_lossy())))?;
    let project = Project {
        tmux: root.join("tmux.exe"),
        broot,
        source,
        dir: env::current_dir()?,
    };
    project.open_sidebar()?;
    project.tmux(&[
        "set-window-option",
        "-t",
        &project.source,
        "@editor-dir",
        &project.dir.to_string_lossy(),
    ])?;
    // Start with an empty buffer so foldertabs can restore the project.
    let status = Command::new(if micro.is_file() {
        micro
    } else {
        PathBuf::from("micro.exe")
    })
    .arg("-config-dir")
    .arg(root.join("configs/micro"))
    .status()?;
    if !status.success() {
        return Err(io::Error::other(format!("micro: {status}")));
    }
    Ok(())
}

fn main() -> ExitCode {
    match run() {
        Ok(()) => ExitCode::SUCCESS,
        Err(err) => {
            eprintln!("editor: {err}");
            ExitCode::FAILURE
        }
    }
}
