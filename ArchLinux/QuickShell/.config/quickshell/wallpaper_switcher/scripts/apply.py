from contextlib import contextmanager
import fcntl
import hashlib
import json
import os
from pathlib import Path
import secrets
import select
import signal
import subprocess
import sys
import tempfile

from hyprlock import HyprlockConfigError, apply_background


MODES = {
    "swaybg": {"stretch", "fill", "fit", "center", "tile"},
    "hyprpaper": {"cover", "tile", "fill", "contain"},
}
OWNER_ENV = "QUICKSHELL_WALLPAPER_INSTANCE"


class ApplyError(Exception):
    pass


APPLY_ERRORS = (ApplyError, HyprlockConfigError, OSError, subprocess.TimeoutExpired)


def report(message):
    print(f"apply.sh: {message}", file=sys.stderr)


def validate_choice(output, utility, wallpaper, mode):
    if not output or "\0" in output:
        raise ApplyError("Select a valid monitor")
    if not isinstance(utility, str) or utility not in MODES:
        raise ApplyError(f"Unknown wallpaper utility: {utility}")
    if not isinstance(wallpaper, str) or not wallpaper or "\0" in wallpaper:
        raise ApplyError(f"No valid wallpaper path for {output}")
    if not isinstance(mode, str) or mode not in MODES[utility]:
        raise ApplyError(f"Invalid {utility} mode for {output}: {mode}")
    return {"utility": utility, "wallpaper": wallpaper, "mode": mode}


def state_file(filename):
    default_dir = Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local/state")
    return Path(filename or default_dir / "quickshell/wallpapers.json").resolve()


@contextmanager
def lock_state(state_path):
    lock_path = state_path.with_name(f"{state_path.name}.lock")
    with lock_path.open("ab") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        yield


def read_state(state_path):
    state = {"version": 2, "outputs": {}}
    if not state_path.exists():
        return state
    if not state_path.is_file():
        raise ApplyError(f"Not a wallpaper state file: {state_path}")
    try:
        content = state_path.read_text(encoding="utf-8")
        if content:
            state = json.loads(content)
    except ValueError as error:
        raise ApplyError(f"Invalid wallpaper state: {state_path}: {error}") from error
    if not isinstance(state, dict) or state.get("version") not in (1, 2) or not isinstance(state.get("outputs"), dict):
        raise ApplyError(f"Invalid wallpaper state: {state_path}")
    return state


def read_outputs(state):
    outputs = {}
    for output, choice in state["outputs"].items():
        if not isinstance(choice, dict):
            raise ApplyError(f"Invalid wallpaper state for {output}")
        utility = state.get("utility") if state["version"] == 1 else choice.get("utility")
        outputs[output] = choice | validate_choice(output, utility, choice.get("wallpaper"), choice.get("mode"))
    return outputs


def readable_wallpaper(path):
    return Path(path).is_file() and os.access(path, os.R_OK)


def set_hyprpaper(output, choice):
    # hyprctl calls the IPC mode "stretch"; the saved and UI mode is "fill".
    mode = "stretch" if choice["mode"] == "fill" else choice["mode"]
    arguments = (output, os.path.abspath(choice["wallpaper"]), mode)
    if any("," in value or value != value.strip() for value in arguments):
        raise ApplyError(f"Hyprpaper cannot apply paths or monitor names with commas or surrounding whitespace: {output}")
    result = subprocess.run(
        ["hyprctl", "hyprpaper", "wallpaper", ",".join(arguments)],
        capture_output=True, text=True, errors="replace", timeout=5,
    )
    reply = result.stdout.strip()
    if result.returncode or reply not in ("", "ok"):
        detail = result.stderr.strip() or reply or f"exit code {result.returncode}"
        raise ApplyError(f"Hyprpaper could not set wallpaper on {output}: {detail}")


def start_swaybg(owner, output, choice):
    token = secrets.token_hex(16)
    with tempfile.TemporaryFile(dir=owner.parent) as log:
        process = subprocess.Popen(
            ["swaybg", "-o", output, "-i", choice["wallpaper"], "-m", choice["mode"]],
            env=os.environ | {OWNER_ENV: token}, start_new_session=True,
            stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=log,
        )
        record = owner.with_name(f"{owner.name}.{process.pid}.{token}")
        try:
            record.touch(mode=0o600, exist_ok=False)
            # shortcut: check early swaybg failures only; use a ready signal if swaybg adds one.
            try:
                process.wait(timeout=0.5)
            except subprocess.TimeoutExpired:
                pass
            detail = os.pread(log.fileno(), 8192, 0)
            if process.poll() is not None or b"Failed to load image:" in detail:
                message = detail.decode(errors="replace").strip() or f"exit code {process.returncode}"
                raise ApplyError(f"swaybg could not set wallpaper on {output}: {message}")
        except BaseException:
            process.kill()
            process.wait()
            record.unlink(missing_ok=True)
            raise
    return record


def retire_swaybg(record):
    _, pid_text, token = record.name.rsplit(".", 2)
    if not pid_text.isdecimal() or int(pid_text) <= 1:
        return
    pid = int(pid_text)
    try:
        fd = os.pidfd_open(pid)
        try:
            environment = Path(f"/proc/{pid}/environ").read_bytes().split(b"\0")
            if os.fsencode(f"{OWNER_ENV}={token}") in environment:
                signal.pidfd_send_signal(fd, signal.SIGTERM)
                poller = select.poll()
                poller.register(fd, select.POLLIN)
                if not poller.poll(1500):
                    signal.pidfd_send_signal(fd, signal.SIGKILL)
        finally:
            os.close(fd)
    except (FileNotFoundError, ProcessLookupError):
        pass
    except OSError as error:
        report(f"Could not stop switcher-owned swaybg: {error}")
        return
    record.unlink(missing_ok=True)


def apply_output(state_path, output, choice, *, draft=None, previous=None):
    wallpaper = choice["wallpaper"]
    if not readable_wallpaper(wallpaper):
        raise ApplyError(f"Unreadable wallpaper for {output}: {wallpaper}")

    runtime_path = os.environ.get("XDG_RUNTIME_DIR")
    if not runtime_path:
        raise ApplyError("XDG_RUNTIME_DIR is required to track the current wallpaper session")
    owner_dir = Path(runtime_path) / "quickshell-wallpaper"
    owner_dir.mkdir(mode=0o700, exist_ok=True)
    display = os.environ.get("WAYLAND_DISPLAY") or "wayland-0"
    key = hashlib.sha256(os.fsencode(f"{state_path}\0{display}\0{output}")).hexdigest()
    owner = owner_dir / key
    old_records = list(owner_dir.glob(f"{key}.*.*"))

    replacement = None
    if choice["utility"] == "swaybg":
        replacement = start_swaybg(owner, output, choice)
    else:
        set_hyprpaper(output, choice)

    if draft is not None:
        try:
            draft.replace(state_path)
        except OSError:
            if replacement is not None:
                retire_swaybg(replacement)
            elif previous is not None:
                try:
                    apply_output(state_path, output, previous)
                except APPLY_ERRORS as error:
                    report(f"Could not restore wallpaper for {output}: {error}")
            raise

    for record in old_records:
        retire_swaybg(record)


@contextmanager
def stage_state(state_path, state):
    draft = None
    try:
        with tempfile.NamedTemporaryFile(
            mode="w", encoding="utf-8", dir=state_path.parent, prefix=".wallpapers-", delete=False,
        ) as file:
            draft = Path(file.name)
            json.dump(state, file, indent=2)
            file.write("\n")
            file.flush()
            os.fsync(file.fileno())
        yield draft
    finally:
        if draft is not None:
            draft.unlink(missing_ok=True)


def save_selection(state_path, state, outputs, output, choice):
    previous = outputs.get(output)
    outputs[output] = (previous or {}) | choice
    if state["version"] == 1:
        state.pop("utility", None)
    state.update(version=2, outputs=outputs)
    # Stage the write first, then atomically replace saved state after applying.
    with stage_state(state_path, state) as draft:
        apply_output(state_path, output, choice, draft=draft, previous=previous)


def startup_folder_info(value):
    if not isinstance(value, str) or "\0" in value or not os.path.isabs(value):
        return {"path": "", "url": ""}
    folder = Path(value)
    available = os.path.isdir(folder) and os.access(folder, os.R_OK | os.X_OK)
    return {"path": str(folder), "url": folder.as_uri() if available else ""}


def startup_folder_command(arguments):
    if len(arguments) not in (1, 2):
        raise ApplyError("Usage: apply.sh --startup-folder STATE_FILE [FOLDER]")

    state_path = state_file(arguments[0])
    if len(arguments) == 1:
        # Writers publish by renaming, so a read is already a complete snapshot.
        state = read_state(state_path)
        print(json.dumps(startup_folder_info(state.get("startup_folder"))))
        return 0

    folder = arguments[1]
    state_path.parent.mkdir(parents=True, exist_ok=True)
    with lock_state(state_path):
        state = read_state(state_path)
        bookmark = startup_folder_info(folder)
        if folder and not bookmark["url"]:
            raise ApplyError("Choose an accessible folder to bookmark.")
        if folder:
            state["startup_folder"] = bookmark["path"]
        else:
            state.pop("startup_folder", None)
        with stage_state(state_path, state) as draft:
            draft.replace(state_path)
    print(json.dumps(bookmark))
    return 0


def main(arguments):
    if arguments[:1] == ["--startup-folder"]:
        return startup_folder_command(arguments[1:])
    if len(arguments) not in (0, 1, 5):
        raise ApplyError("Usage: apply.sh [STATE_FILE [UTILITY MONITOR WALLPAPER MODE]]")

    updating = len(arguments) == 5
    if updating:
        _, utility, output, wallpaper, mode = arguments
        mode = mode.lower()
        if utility == "hyprlock":
            if mode != "cover":
                raise ApplyError("Hyprlock always uses Cover")
            if not readable_wallpaper(wallpaper):
                raise ApplyError(f"Unreadable wallpaper for {output}: {wallpaper}")
            apply_background(output, wallpaper)
            return 0
        choice = validate_choice(output, utility, wallpaper, mode)

    state_path = state_file(arguments[0] if arguments else "")
    if updating:
        state_path.parent.mkdir(parents=True, exist_ok=True)
    elif not state_path.parent.is_dir():
        return 0

    with lock_state(state_path):
        if not updating and (not state_path.is_file() or state_path.stat().st_size == 0):
            return 0
        state = read_state(state_path)
        outputs = read_outputs(state)
        if updating:
            save_selection(state_path, state, outputs, output, choice)
            return 0

        failed = False
        for output, choice in outputs.items():
            if not readable_wallpaper(choice["wallpaper"]):
                report(f"Skipping unreadable wallpaper for {output}: {choice['wallpaper']}")
                continue
            try:
                apply_output(state_path, output, choice)
            except APPLY_ERRORS as error:
                report(error)
                failed = True
        return int(failed)


if __name__ == "__main__":
    try:
        sys.exit(main(sys.argv[1:]))
    except APPLY_ERRORS as error:
        report(error)
        sys.exit(1)
