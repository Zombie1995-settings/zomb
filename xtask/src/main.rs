use std::{env, fs, io, path::Path, process::Command};

fn copy_dir(src: &Path, dst: &Path) -> io::Result<()> {
    fs::create_dir_all(dst)?;
    for entry in fs::read_dir(src)? {
        let entry = entry?;
        let target = dst.join(entry.file_name());
        if entry.file_type()?.is_dir() {
            copy_dir(&entry.path(), &target)?;
        } else {
            fs::copy(entry.path(), target)?;
        }
    }
    Ok(())
}

fn main() -> io::Result<()> {
    let action = env::args().nth(1).unwrap_or_default();
    if !matches!(action.as_str(), "build" | "run" | "dist" | "install") {
        return Err(io::Error::other(
            "Usage: cargo xtask build|run|dist|install",
        ));
    }
    env::set_current_dir(Path::new(env!("CARGO_MANIFEST_DIR")).parent().unwrap())?;
    let out = Path::new("dist/zomb");
    for file in [
        "vendor/bin/git/cmd/git.exe",
        "vendor/bin/git/usr/bin/cp.exe",
        "vendor/bin/micro.exe",
        "vendor/bin/lazygit.exe",
        "vendor/bin/fzf.exe",
        "vendor/bin/node.exe",
        "tools/js/node_modules/typescript/package.json",
        "tools/js/node_modules/eslint/package.json",
        "tools/js/node_modules/prettier/package.json",
    ] {
        if !Path::new(file).is_file() {
            return Err(io::Error::other(format!("Missing {file}. See README.md")));
        }
    }
    fs::create_dir_all(out)?;
    let release = matches!(action.as_str(), "dist" | "install");
    let profile = if release { "release" } else { "debug" };
    let suffix = env::consts::EXE_SUFFIX;
    for (dir, bin) in [
        (".", "zomb"),
        (".", "editor"),
        (".", "fze"),
        (".", "zomb-zip"),
        ("components/psmux", "psmux"),
        ("components/broot", "broot"),
        ("components/alacritty", "alacritty"),
    ] {
        let mut cmd = Command::new(env!("CARGO"));
        cmd.current_dir(dir)
            .args(["build", "--locked", "--bin", bin]);
        if release {
            cmd.arg("--release");
        }
        if !cmd.status()?.success() {
            return Err(io::Error::other(format!("Cannot build {bin}")));
        }
        let file = format!("{bin}{suffix}");
        fs::copy(
            Path::new(dir).join("target").join(profile).join(&file),
            out.join(file),
        )?;
    }
    fs::copy(
        out.join(format!("psmux{suffix}")),
        out.join(format!("tmux{suffix}")),
    )?;
    for dir in ["assets", "configs"] {
        copy_dir(Path::new(dir), &out.join(dir))?;
    }
    fs::copy("tools/fze/es.exe", out.join("es.exe"))?;
    for name in ["micro", "lazygit", "fzf", "node"] {
        let file = format!("{name}{suffix}");
        fs::copy(Path::new("vendor/bin").join(&file), out.join(&file))
            .map_err(|e| io::Error::other(format!("Cannot bundle {file}: {e}")))?;
    }
    copy_dir(Path::new("vendor/bin/git"), &out.join("git"))?;
    copy_dir(
        Path::new("tools/js/node_modules"),
        &out.join("js/node_modules"),
    )?;
    #[cfg(windows)]
    if action == "install" {
        let status = Command::new(out.join("zomb.exe"))
            .arg("--install")
            .status()?;
        if !status.success() {
            return Err(io::Error::other("Cannot register Explorer menus"));
        }
    }
    if action == "run" {
        let status = Command::new(out.join(format!("zomb{suffix}"))).status()?;
        std::process::exit(status.code().unwrap_or(1));
    }
    Ok(())
}
