import fcntl
import os
from pathlib import Path
import re
import stat
import tempfile


CONNECTOR = re.compile(r"[A-Za-z0-9_.-]+-[0-9]+")


class HyprlockConfigError(Exception):
    pass


def split_comment(line):
    if line.lstrip().startswith("#"):
        return "", line
    for marker in re.finditer(r"##|#", line):
        if marker.group() == "#":
            return line[:marker.start()], line[marker.start():]
    return line, ""


def find_background(lines, output):
    # shortcut: edit literal connector blocks only; handle includes and dynamic selectors if needed.
    depth = 0
    fields = None
    match = None
    for index, line in enumerate(lines):
        if line.rstrip("\r\n").endswith("\\"):
            raise HyprlockConfigError("Cannot edit a Hyprlock config with continued lines")
        if re.match(r"\s*#\s*hyprlang\b.*\b(?:if|endif)\b", line):
            raise HyprlockConfigError("Cannot edit a Hyprlock config with conditional settings")
        code, _ = split_comment(line)
        code = code.strip()
        if not code:
            continue
        key, equals, value = code.partition("=")
        if equals:
            key = key.strip()
            if key == "source":
                raise HyprlockConfigError("Cannot check Hyprlock background matches across source files")
            if key.startswith(("background:", "background[")) or ("$" in key and not key.startswith("$")):
                raise HyprlockConfigError("Cannot safely edit a Hyprlock config with indirect settings")
            if fields is not None and key in ("monitor", "path"):
                if key in fields:
                    raise HyprlockConfigError(f"Hyprlock background has a duplicate {key} at line {index + 1}")
                fields[key] = (index, value.strip())
        elif code.endswith("{") and fields is None:
            if depth == 0 and code[:-1].strip() == "background":
                fields = {}
            depth += 1
        elif code == "}" and depth:
            depth -= 1
            if fields is not None:
                monitor_line = fields.get("monitor")
                if monitor_line is None or not CONNECTOR.fullmatch(monitor_line[1]):
                    raise HyprlockConfigError(f"Hyprlock has a non-connector background selector near line {index + 1}")
                if monitor_line[1] == output:
                    if match is not None:
                        raise HyprlockConfigError(f"Hyprlock has multiple background blocks for {output}")
                    match = fields, index
                fields = None
        else:
            raise HyprlockConfigError(f"Cannot parse Hyprlock config at line {index + 1}")
    if depth:
        raise HyprlockConfigError("Hyprlock config has an unclosed block")
    return match


def update_background(text, output, wallpaper):
    lines = text.splitlines(keepends=True)
    match = find_background(lines, output)
    newline = "\r\n" if "\r\n" in text else "\n"
    if match is None:
        block = newline.join(("background {", f"    monitor = {output}", f"    path = {wallpaper}", "}", ""))
        if text and not text.endswith("\n"):
            text += newline
        if text and not text.endswith(newline * 2):
            text += newline
        return text + block

    fields, end = match
    if "path" not in fields:
        monitor_line = lines[fields["monitor"][0]]
        indent = monitor_line[:len(monitor_line) - len(monitor_line.lstrip(" \t"))] or "    "
        lines.insert(end, f"{indent}path = {wallpaper}{newline}")
    else:
        index, previous = fields["path"]
        line = lines[index]
        code, comment = split_comment(line)
        if previous:
            start = code.index(previous, code.index("=") + 1)
            suffix = line[start + len(previous):]
            if wallpaper.endswith("#") and suffix.startswith("#"):
                suffix = " " + suffix
            lines[index] = line[:start] + wallpaper + suffix
        else:
            prefix = code.rstrip("\r\n")
            space = "" if prefix.endswith((" ", "\t")) else " "
            lines[index] = prefix + space + wallpaper + (" " if comment else "") + line[len(prefix):]
    return "".join(lines)


def config_version(path):
    try:
        entry = path.lstat()
    except FileNotFoundError:
        return None
    if not stat.S_ISREG(entry.st_mode):
        raise HyprlockConfigError(f"Not a regular Hyprlock config file: {path}")
    return entry.st_dev, entry.st_ino, entry.st_ctime_ns, stat.S_IMODE(entry.st_mode)


def apply_background(output, wallpaper):
    if not CONNECTOR.fullmatch(output):
        raise HyprlockConfigError("Select a valid Hyprlock monitor connector")
    wallpaper = str(Path(wallpaper).absolute())
    # Hyprlang expands variables and expressions and trims unquoted values.
    if not wallpaper.isprintable() or wallpaper != wallpaper.rstrip() or any(
        token in wallpaper for token in ("$", "\\", "{{", "##")
    ):
        raise HyprlockConfigError("Hyprlock cannot use this file name; rename the image or choose another")
    wallpaper = wallpaper.replace("#", "##")

    config_home = Path(os.environ.get("XDG_CONFIG_HOME", ""))
    if not config_home.is_absolute():
        config_home = Path.home() / ".config"
    config = (config_home / "hypr" / "hyprlock.conf").resolve()
    config.parent.mkdir(parents=True, exist_ok=True)

    # Lock the resolved directory so simultaneous applies need no lock file.
    directory = os.open(config.parent, os.O_RDONLY | os.O_DIRECTORY)
    draft = None
    try:
        fcntl.flock(directory, fcntl.LOCK_EX)
        original = config_version(config)
        try:
            text = config.read_bytes().decode("utf-8") if original else ""
        except UnicodeError as error:
            raise HyprlockConfigError(f"Hyprlock config is not UTF-8: {config}") from error
        updated = update_background(text, output, wallpaper)
        if updated == text:
            return

        # Stage beside the resolved target so rename is atomic even with a separate XDG filesystem.
        with tempfile.NamedTemporaryFile(dir=config.parent, prefix=".hyprlock-", delete=False) as file:
            draft = Path(file.name)
            file.write(updated.encode("utf-8"))
            if original:
                os.fchmod(file.fileno(), original[3])
            file.flush()
            os.fsync(file.fileno())
        if config_version(config) != original:
            raise HyprlockConfigError("Hyprlock config changed during apply; try again")
        draft.replace(config)
    finally:
        try:
            if draft is not None:
                draft.unlink(missing_ok=True)
        finally:
            os.close(directory)
