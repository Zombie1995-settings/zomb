use crate::open_micro::tmux;
use std::{env, fs::OpenOptions, io};

pub fn dispatch() -> Option<io::Result<()>> {
    let mut args = env::args().skip(1);
    match args.next()?.as_str() {
        "--toggle-sidebar" => Some(toggle()),
        "--restore-sidebar" => Some(restore(&args.next().unwrap_or_default())),
        _ => None,
    }
}

fn toggle() -> io::Result<()> {
    let exe = env::current_exe()?;
    // Serialize key repeats until the server has applied the split or break.
    let lock = OpenOptions::new()
        .create(true)
        .truncate(false)
        .write(true)
        .open(exe.with_extension("lock"))?;
    lock.lock()?;
    let rows = tmux(&[
        "list-panes",
        "-s",
        "-F",
        "#{window_active},#{window_id},#{pane_id},#{pane_current_command},#{pane_right},#{pane_active},#{pane_width},#{window_name}",
    ])?;
    let panes: Vec<_> = rows
        .lines()
        .map(|line| line.splitn(8, ',').collect::<Vec<_>>())
        .filter(|p| p.len() == 8)
        .collect();
    let active = panes
        .iter()
        .find(|p| p[0] == "1" && p[5] == "1")
        .ok_or_else(|| io::Error::other("No active pane"))?;
    let name = format!("broot-sidebar-{}", active[1].trim_start_matches('@'));
    let prefix = format!("{name}-w");
    let is_broot =
        |cmd: &str| cmd.eq_ignore_ascii_case("broot") || cmd.eq_ignore_ascii_case("broot.exe");
    if let Some(side) = panes
        .iter()
        .filter(|p| p[1] == active[1] && is_broot(p[3]))
        .max_by_key(|p| p[4].parse::<u16>().unwrap_or_default())
    {
        if panes.iter().any(|p| p[1] == active[1] && p[2] != side[2]) {
            // The detached pane expands to the full window. Save its width before the move.
            let width = side[6].parse::<u16>().map_err(io::Error::other)?;
            let parked = format!("{prefix}{width}");
            tmux(&["break-pane", "-d", "-s", side[2], "-n", &parked])?;
        }
        return Ok(());
    }
    // Older windows have no width suffix.
    let hidden = panes
        .iter()
        .find(|p| (p[7] == name || p[7].starts_with(&prefix)) && is_broot(p[3]));
    let size = hidden
        .and_then(|p| p[7].strip_prefix(&prefix))
        .and_then(|width| width.parse::<u16>().ok())
        .filter(|&width| width > 0)
        .map_or_else(|| "25%".to_owned(), |width| width.to_string());
    let path = exe.to_string_lossy();
    let mut args = vec![
        "split-window",
        "-t",
        active[2],
        "-h",
        "-f",
        "-l",
        &size,
        "-c",
        "#{pane_current_path}",
        "--",
        &path,
    ];
    if let Some(side) = hidden {
        args.extend(["--restore-sidebar", side[2]]);
    }
    tmux(&args)?;
    Ok(())
}

fn restore(source: &str) -> io::Result<()> {
    let slot = env::var("TMUX_PANE").map_err(|_| io::Error::other("Missing pane ID"))?;
    if !source
        .strip_prefix('%')
        .is_some_and(|s| s.parse::<usize>().is_ok())
    {
        return Err(io::Error::other("Invalid sidebar pane ID"));
    }
    // A full-height split reserves the right edge even above a bottom terminal.
    // Swap the running browser into this slot. This process then exits in the spare window.
    tmux(&["swap-pane", "-d", "-s", source, "-t", &slot])?;
    Ok(())
}
