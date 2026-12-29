#![cfg_attr(target_os = "windows", windows_subsystem = "windows")]

use std::{env, fs, io, process::Command};

fn main() -> io::Result<()> {
    if env::args_os().nth(1).as_deref() == Some("--version".as_ref()) {
        println!("zomb {}", env!("CARGO_PKG_VERSION"));
        return Ok(());
    }
    let exe = env::current_exe()?;
    let root = exe.parent().unwrap();
    let config = root.join("configs");
    let runtime = root.join("runtime");
    fs::create_dir_all(&runtime)?;
    let template = fs::read_to_string(config.join("alacritty.toml"))?;
    let image = root.join("assets/background_vivaldi.jpg");
    let generated = runtime.join("alacritty.toml");
    fs::write(
        &generated,
        template.replace("@BACKGROUND@", &image.to_string_lossy().replace('\\', "/")),
    )?;
    let mut dirs = vec![root.to_owned()];
    if let Some(local) = env::var_os("LOCALAPPDATA") {
        dirs.push(std::path::PathBuf::from(local).join("Programs/micro"));
    }
    dirs.extend(env::split_paths(&env::var_os("PATH").unwrap_or_default()));
    let path = env::join_paths(dirs).map_err(io::Error::other)?;
    let status = Command::new(root.join(format!("alacritty{}", env::consts::EXE_SUFFIX)))
        .env("PATH", path)
        .env("PSMUX_CONFIG_FILE", config.join("psmux.conf"))
        .env("BROOT_CONFIG_DIR", config.join("broot"))
        .env("MICRO_CONFIG_HOME", config.join("micro"))
        .arg("--config-file")
        .arg(generated)
        .status()?;
    std::process::exit(status.code().unwrap_or(1))
}
