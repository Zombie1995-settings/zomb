#![cfg_attr(target_os = "windows", windows_subsystem = "windows")]

#[cfg(windows)]
mod explorer;
use std::{env, fs, io, process::Command};

fn main() -> io::Result<()> {
    let result = launch();
    #[cfg(windows)]
    if let Err(error) = &result {
        use windows_sys::Win32::UI::WindowsAndMessaging::{MessageBoxW, MB_ICONERROR};
        let message: Vec<_> = error.to_string().encode_utf16().chain([0]).collect();
        // The GUI launcher has no console. Keep both strings alive until the dialog closes.
        unsafe {
            MessageBoxW(
                std::ptr::null_mut(),
                message.as_ptr(),
                windows_sys::w!("zomb"),
                MB_ICONERROR,
            );
        }
    }
    result
}

fn launch() -> io::Result<()> {
    if env::args_os().nth(1).as_deref() == Some("--version".as_ref()) {
        println!("zomb {}", env!("CARGO_PKG_VERSION"));
        return Ok(());
    }
    let exe = env::current_exe()?;
    let root = exe.parent().unwrap();
    let mut args = env::args_os().skip(1);
    let folder = match args.next().as_deref().and_then(|a| a.to_str()) {
        #[cfg(windows)]
        Some("--install") => return explorer::register(&exe, true),
        #[cfg(windows)]
        Some("--uninstall") => return explorer::register(&exe, false),
        Some("--open") => {
            let dir = args
                .next()
                .map(std::path::PathBuf::from)
                .filter(|p| p.is_dir())
                .ok_or_else(|| {
                    io::Error::new(io::ErrorKind::InvalidInput, "Expected a directory")
                })?;
            Some(dir)
        }
        _ => None,
    };
    let config = root.join("configs");
    let runtime = root.join("runtime");
    fs::create_dir_all(&runtime)?;
    let template = fs::read_to_string(config.join("alacritty.toml"))?;
    let image = root.join("assets/background_vivaldi.jpg");
    let generated = runtime.join("alacritty.toml");
    fs::write(
        &generated,
        template
            .replace(
                "@PSMUX@",
                &root.join("psmux.exe").to_string_lossy().replace('\\', "/"),
            )
            .replace("@BACKGROUND@", &image.to_string_lossy().replace('\\', "/")),
    )?;
    for file in [
        "psmux.exe",
        "tmux.exe",
        "alacritty.exe",
        "broot.exe",
        "micro.exe",
        "editor.exe",
        "lazygit.exe",
        "git/cmd/git.exe",
        "node.exe",
        "fze.exe",
        "es.exe",
        "fzf.exe",
        "zomb-zip.exe",
        "git/usr/bin/cp.exe",
        "js/node_modules/prettier/package.json",
        "js/node_modules/typescript/package.json",
        "js/node_modules/eslint/package.json",
    ] {
        if !root.join(file).is_file() {
            return Err(io::Error::new(
                io::ErrorKind::NotFound,
                format!("Missing bundled program: {file}"),
            ));
        }
    }
    let mut dirs = vec![root.to_owned(), root.join("git/cmd")];
    dirs.extend(env::split_paths(&env::var_os("PATH").unwrap_or_default()));
    let path = env::join_paths(dirs).map_err(io::Error::other)?;
    let mut terminal = Command::new(root.join(format!("alacritty{}", env::consts::EXE_SUFFIX)));
    terminal
        .env("PATH", path)
        .env("ZOMB_HOME", root)
        .env("EDITOR", root.join("micro.exe"))
        .env(
            "SHELL",
            env::var_os("COMSPEC").unwrap_or_else(|| "cmd.exe".into()),
        )
        .env_remove("GIT_EXEC_PATH")
        .env("PSMUX_CONFIG_FILE", config.join("psmux.conf"))
        .env("BROOT_CONFIG_DIR", config.join("broot"))
        .env("MICRO_CONFIG_HOME", config.join("micro"))
        .arg("--config-file")
        .arg(generated);
    if let Some(dir) = folder {
        let time = std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .unwrap_or_default()
            .as_millis();
        let session = format!("explorer-{}-{time}", std::process::id());
        terminal
            .current_dir(&dir)
            .arg("--working-directory")
            .arg(&dir)
            .arg("-e")
            .arg(root.join(format!("psmux{}", env::consts::EXE_SUFFIX)))
            .args(["-L", "zomb", "new-session", "-s", &session, "-c"])
            .arg(dir);
    }
    let status = terminal.status()?;
    std::process::exit(status.code().unwrap_or(1))
}
