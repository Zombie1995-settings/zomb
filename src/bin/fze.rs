use std::{
    env, fs,
    io::{self, Write},
    path::{Path, PathBuf},
    process::{Command, ExitCode, Stdio},
    time::{SystemTime, UNIX_EPOCH},
};

const LIMIT: usize = 500;

fn search(es: &Path, filter: &str, query: &str, args: &[&str]) -> io::Result<Vec<String>> {
    let expr = if query.is_empty() {
        filter.to_owned()
    } else {
        format!("{filter}<{query}>")
    };
    let timestamp = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map_err(io::Error::other)?
        .as_nanos();
    let export = env::temp_dir().join(format!("zomb-fze-{}-{timestamp}.tsv", std::process::id()));
    fs::File::create_new(&export)?;
    // ES writes UTF-8 to the export file regardless of the console code page.
    let result = Command::new(es)
        .args(["-export-tsv"])
        .arg(&export)
        .args(["-no-header", "-no-folder-append-path-separator"])
        .args(args)
        .args(expr.split(' '))
        .output();
    let contents = fs::read_to_string(&export);
    let cleanup = fs::remove_file(&export);
    let result = result?;
    if !result.status.success() {
        return Err(io::Error::other(
            "Everything is unavailable. Start Everything and run fze again.",
        ));
    }
    let text = contents?;
    cleanup?;
    Ok(text.lines().map(str::to_owned).collect())
}

fn list(es: &Path) -> io::Result<()> {
    let input = env::var("FZF_QUERY").unwrap_or_default();
    let query = input.trim();
    if query
        .split_whitespace()
        .skip(1)
        .any(|s| s.starts_with(['-', '/']))
    {
        return Ok(());
    }
    let mut ranked = Vec::new();
    for line in search(
        es,
        "runcount:>0",
        query,
        &["-run-count", "-no-digit-grouping"],
    )? {
        if let Some((path, count)) = line.rsplit_once('\t') {
            if let Ok(count) = count.parse::<u64>() {
                ranked.push((std::cmp::Reverse(count), path.to_owned()));
            }
        }
    }
    ranked.sort_by_key(|row| row.0);
    let mut paths: Vec<_> = ranked.into_iter().take(LIMIT).map(|(_, p)| p).collect();
    if paths.len() < LIMIT {
        paths.extend(search(
            es,
            "runcount:0",
            query,
            &["-n", &(LIMIT - paths.len()).to_string()],
        )?);
    }
    let mut out = io::stdout().lock();
    for p in paths.into_iter().take(LIMIT) {
        writeln!(out, "{p}")?;
    }
    Ok(())
}

#[cfg(windows)]
fn open_file(path: &Path) -> io::Result<()> {
    use std::os::windows::ffi::OsStrExt;
    use std::ptr::{null, null_mut};
    use windows_sys::Win32::UI::{Shell::ShellExecuteW, WindowsAndMessaging::SW_SHOWNORMAL};
    let wide: Vec<_> = path.as_os_str().encode_wide().chain([0]).collect();
    // The path stays valid until ShellExecuteW returns. Windows selects the default verb.
    let result = unsafe {
        ShellExecuteW(
            null_mut(),
            null(),
            wide.as_ptr(),
            null(),
            null(),
            SW_SHOWNORMAL,
        )
    };
    if result as isize <= 32 {
        return Err(io::Error::other(format!("Cannot open {}", path.display())));
    }
    Ok(())
}

#[cfg(not(windows))]
fn open_file(_: &Path) -> io::Result<()> {
    Err(io::Error::other("Everything requires Windows"))
}

fn run(root: PathBuf) -> io::Result<ExitCode> {
    let es = root.join("es.exe");
    if env::args_os().nth(1).as_deref() == Some("--query".as_ref()) {
        list(&es)?;
        return Ok(ExitCode::SUCCESS);
    }
    // Check the index before fzf starts. Reload errors are hidden by fzf.
    search(&es, "runcount:0", "", &["-n", "1"])?;
    let shell = env::var_os("COMSPEC").unwrap_or_else(|| "cmd.exe".into());
    let output = Command::new(root.join("fzf.exe"))
        .current_dir(&root)
        .env("FZF_DEFAULT_COMMAND", r".\fze.exe --query")
        .args([
            "--disabled",
            "--no-sort",
            "--prompt=Everything> ",
            "--with-shell",
        ])
        .arg(format!("{} /d /v:off /c", shell.to_string_lossy()))
        .args(["--bind", r"change:reload(.\fze.exe --query)+first"])
        .stdin(Stdio::inherit())
        .stderr(Stdio::inherit())
        .output()?;
    if !output.status.success() {
        return Ok(ExitCode::from(output.status.code().unwrap_or(1) as u8));
    }
    let text = String::from_utf8(output.stdout).map_err(io::Error::other)?;
    for item in text.lines().filter(|s| !s.is_empty()) {
        let path = Path::new(item);
        if path.is_dir() {
            if !Command::new(root.join("editor.exe"))
                .arg(path)
                .status()?
                .success()
            {
                return Err(io::Error::other("editor failed"));
            }
        } else {
            open_file(path)?;
        }
        if !Command::new(&es)
            .arg("-inc-run-count")
            .arg(path)
            .stdout(Stdio::null())
            .status()?
            .success()
        {
            eprintln!("Everything could not update the run count.");
        }
    }
    Ok(ExitCode::SUCCESS)
}

fn main() -> io::Result<ExitCode> {
    let root = env::current_exe()?.parent().unwrap().to_owned();
    run(root)
}
