use std::{io, path::Path};
use winreg::{enums::HKEY_CURRENT_USER, RegKey};

pub fn register(exe: &Path, install: bool) -> io::Result<()> {
    let user = RegKey::predef(HKEY_CURRENT_USER);
    for (folder, arg) in [("Directory", "%1"), (r"Directory\Background", "%V")] {
        let path = format!(r"Software\Classes\{folder}\shell\OpenInZomb");
        let command = format!(r#""{}" --open "{}\.""#, exe.display(), arg);
        if install {
            let (key, _) = user.create_subkey(&path)?;
            key.set_value("", &"&zomb")?;
            let icon = exe.with_file_name("alacritty.exe");
            key.set_value("Icon", &format!("\"{}\",0", icon.display()))?;
            let (sub, _) = key.create_subkey("command")?;
            sub.set_value("", &command)?;
        } else {
            // Keep the menu if it points to another installation.
            match user.open_subkey(format!(r"{path}\command")) {
                Ok(key) => {
                    let current: String = key.get_value("")?;
                    if current == command {
                        drop(key);
                        user.delete_subkey_all(&path)?;
                    }
                }
                Err(e) if e.kind() == io::ErrorKind::NotFound => (),
                Err(e) => return Err(e),
            }
        }
    }
    Ok(())
}
