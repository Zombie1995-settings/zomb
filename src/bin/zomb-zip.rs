use std::{
    env,
    fs::{self, File},
    io,
    path::Path,
};
use zip::{write::SimpleFileOptions, ZipWriter};

fn add(zip: &mut ZipWriter<File>, path: &Path, name: &str, archive: &Path) -> io::Result<()> {
    if path.is_symlink() || path.canonicalize()? == archive {
        return Ok(());
    }
    let options = SimpleFileOptions::default();
    if path.is_dir() {
        zip.add_directory(format!("{name}/"), options)?;
        for entry in fs::read_dir(path)? {
            let child = entry?;
            add(
                zip,
                &child.path(),
                &format!("{name}/{}", child.file_name().to_string_lossy()),
                archive,
            )?;
        }
    } else {
        zip.start_file(name, options)?;
        io::copy(&mut File::open(path)?, zip)?;
    }
    Ok(())
}
fn main() -> io::Result<()> {
    let mut args = env::args_os().skip(1);
    if args.next().as_deref() != Some("-r".as_ref()) {
        return Err(io::Error::other("Expected -r archive.zip files"));
    }
    let file = args
        .next()
        .ok_or_else(|| io::Error::other("Missing archive name"))?;
    let mut zip = ZipWriter::new(File::create_new(&file)?);
    let archive = fs::canonicalize(&file)?;
    for arg in args {
        let path = Path::new(&arg);
        let name = path
            .file_name()
            .ok_or_else(|| io::Error::other("Select a file or directory"))?;
        add(&mut zip, path, &name.to_string_lossy(), &archive)?;
    }
    zip.finish()?;
    Ok(())
}
