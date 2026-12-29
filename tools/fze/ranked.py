import os
from pathlib import Path
import subprocess
import sys

ES = Path(__file__).with_name("es.exe")
LIMIT = 500
query = os.environ.get("FZF_QUERY", "").strip()


def search(condition, *options):
    expression = f"{condition}<{query}>" if query else condition
    output = subprocess.check_output([ES, *options, *expression.split(" ")])
    return output.splitlines()


def main():
    if any(word.startswith(("-", "/")) for word in query.split()[1:]):
        return
    ranked = []
    for line in search("runcount:>0", "-run-count", "-no-digit-grouping"):
        count, path = line.split(None, 1)
        ranked.append((int(count), path))
    ranked.sort(key=lambda item: item[0], reverse=True)
    paths = [path for count, path in ranked[:LIMIT]]
    if len(paths) < LIMIT:
        paths.extend(search("runcount:0", "-n", str(LIMIT - len(paths))))
    for path in paths:
        sys.stdout.buffer.write(path + b"\n")


def select_path():
    fzf = ES.with_name("fzf.exe")
    result = subprocess.run(
        [fzf if fzf.is_file() else "fzf.exe", *sys.argv[2:]],
        cwd=ES.parent,
        stdout=subprocess.PIPE,
    )
    if result.returncode:
        return result.returncode

    for path in result.stdout.decode("utf-8").splitlines():
        if not path:
            continue
        try:
            if os.path.isdir(path):
                subprocess.run([ES.with_name("editor.exe"), path], check=True)
            else:
                os.startfile(path)
        except (OSError, subprocess.CalledProcessError) as error:
            print(f"Cannot open {path}: {error}", file=sys.stderr)
            return 1

        update = subprocess.run([ES, "-inc-run-count", path], stdout=subprocess.DEVNULL)
        if update.returncode:
            print("Everything could not update the run count.", file=sys.stderr)
    return 0


if __name__ == "__main__":
    if sys.argv[1:] and sys.argv[1] == "--select":
        sys.exit(select_path())
    main()
