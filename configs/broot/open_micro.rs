use std::{env, io, path::PathBuf, process::Command};

pub(crate) fn tmux(args: &[&str]) -> io::Result<String> {
    let output = Command::new("tmux").args(args).output()?;
    if !output.status.success() {
        return Err(io::Error::other(
            String::from_utf8_lossy(&output.stderr).trim().to_owned(),
        ));
    }
    Ok(String::from_utf8_lossy(&output.stdout).into_owned())
}

fn is_micro(command: &str) -> bool {
    command.eq_ignore_ascii_case("micro") || command.eq_ignore_ascii_case("micro.exe")
}

pub fn open() -> io::Result<()> {
    let file = env::args()
        .nth(2)
        .ok_or_else(|| io::Error::other("Missing path"))?;
    if !std::path::Path::new(&file).is_file() || file.contains(['\r', '\n', '"']) {
        return Err(io::Error::other("Invalid file path"));
    }
    let micro = env::var_os("LOCALAPPDATA")
        .map(|dir| PathBuf::from(dir).join("Programs/micro/micro.exe"))
        .filter(|path| path.is_file())
        .unwrap_or_else(|| PathBuf::from("micro.exe"));
    let Ok(source) = env::var("TMUX_PANE") else {
        return if Command::new(micro).arg(file).status()?.success() {
            Ok(())
        } else {
            Err(io::Error::other("micro exited with an error"))
        };
    };
    let panes = tmux(&[
        "list-panes",
        "-t",
        &source,
        "-F",
        "#{pane_id},#{pane_left},#{pane_top},#{pane_current_command}",
    ])?;
    if !panes
        .lines()
        .any(|line| line.split(',').next() == Some(&source))
    {
        return Err(io::Error::other("Cannot locate the broot pane"));
    }
    // Use the top editor when several editors share the left edge.
    let editor = panes
        .lines()
        .filter_map(|line| {
            let mut fields = line.splitn(4, ',');
            let id = fields.next()?;
            let left = fields.next()?.parse::<u16>().ok()?;
            let top = fields.next()?.parse::<u16>().ok()?;
            (id != source && is_micro(fields.next()?)).then_some((left, top, id))
        })
        .min();
    if let Some((_, _, id)) = editor {
        // Check the target again before sending editor commands.
        if !is_micro(tmux(&["display-message", "-p", "-t", id, "#{pane_current_command}"])?.trim())
        {
            return Err(io::Error::other("The editor closed"));
        }
        tmux(&["send-keys", "-t", id, "F6", "C-e"])?;
        let path = file.replace('\\', "/").replace('\'', "'\\''");
        tmux(&["send-keys", "-t", id, "-l", &format!("foldertab '{path}'")])?;
        tmux(&["send-keys", "-t", id, "Enter"])?;
        tmux(&["select-pane", "-t", id])?;
    } else {
        // The verb sets the working directory to the root shown in broot.
        let root = env::current_dir()?;
        tmux(&[
            "split-window",
            "-t",
            &source,
            "-h",
            "-f",
            "-b",
            "-l",
            "50%",
            "-c",
            &root.to_string_lossy(),
            "--",
            &micro.to_string_lossy(),
            &file,
        ])?;
    }
    Ok(())
}
