import json
import os
from pathlib import Path
import select
import signal
import subprocess
import sys
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[1]
TMP_ROOT = ROOT / "tmp" / "wallpaper-audit-fixes"
APPLY = ROOT / "scripts" / "apply.sh"

BACKEND = r"""
import json
import os
from pathlib import Path
import sys
import time

name = Path(sys.argv[0]).name
args = sys.argv[1:]
with (Path(os.environ["FIXTURE"]) / "calls").open("a") as log:
    print(json.dumps([name, os.getpid(), args]), file=log)

if name == "pkill" or name == "pgrep":
    sys.exit(1)
if name == "hyprctl":
    if args[:2] != ["hyprpaper", "wallpaper"]:
        sys.exit("unexpected hyprpaper command")
    if os.environ.get("REJECT_HYPRPAPER"):
        print("error: hyprpaper rejected the image")
    else:
        time.sleep(float(os.environ.get("APPLY_DELAY", "0")))
    sys.exit(0)
if os.environ.get("REJECT_SWAYBG"):
    print("Failed to load image: fixture", file=sys.stderr, flush=True)
time.sleep(30)
"""


def selection(utility, wallpaper, mode):
    return {"utility": utility, "wallpaper": str(wallpaper), "mode": mode}


class ApplyTests(unittest.TestCase):
    def setUp(self):
        TMP_ROOT.mkdir(parents=True, exist_ok=True)
        folder = tempfile.TemporaryDirectory(prefix="apply-", dir=TMP_ROOT)
        self.addCleanup(folder.cleanup)
        self.dir = Path(folder.name)
        self.addCleanup(self.stop_backends)
        for name in ("bin", "home", "runtime", "state"):
            (self.dir / name).mkdir(mode=0o700)
        self.state = self.dir / "state" / "quickshell" / "wallpapers.json"
        self.lock_config = self.dir / "config" / "hypr" / "hyprlock.conf"
        self.env = {
            "PATH": f"{self.dir / 'bin'}:{os.defpath}",
            "HOME": str(self.dir / "home"),
            "XDG_CONFIG_HOME": str(self.dir / "config"),
            "XDG_RUNTIME_DIR": str(self.dir / "runtime"),
            "XDG_STATE_HOME": str(self.dir / "state"),
            "WAYLAND_DISPLAY": "wallpaper-test",
            "FIXTURE": str(self.dir),
        }
        self.a = self.dir / "A image.png"
        self.b = self.dir / "B image.png"
        self.a.touch()
        self.b.touch()
        for name in ("swaybg", "hyprctl", "pgrep", "pkill"):
            backend = self.dir / "bin" / name
            backend.write_text(f"#!{sys.executable}\n{BACKEND}")
            backend.chmod(0o700)

    def calls(self, name=None):
        path = self.dir / "calls"
        if not path.exists():
            return []
        calls = [json.loads(line) for line in path.read_text().splitlines()]
        return [call for call in calls if name is None or call[0] == name]

    def stop_backends(self):
        for _, pid, _ in self.calls("swaybg"):
            try:
                fd = os.pidfd_open(pid)
            except ProcessLookupError:
                continue
            try:
                fixture = os.fsencode(f"FIXTURE={self.dir}")
                try:
                    environment = Path(f"/proc/{pid}/environ").read_bytes()
                except (FileNotFoundError, ProcessLookupError):
                    continue
                if fixture in environment.split(b"\0"):
                    signal.pidfd_send_signal(fd, signal.SIGKILL)
                    poller = select.poll()
                    poller.register(fd, select.POLLIN)
                    poller.poll(2000)
            finally:
                os.close(fd)

    def save_legacy(self, utility, outputs):
        self.state.parent.mkdir(parents=True, exist_ok=True)
        self.state.write_text(json.dumps({"version": 1, "utility": utility, "outputs": outputs}))

    def outputs(self):
        self.assertTrue(self.state.is_file(), "successful apply did not save wallpaper state")
        return json.loads(self.state.read_text())["outputs"]

    def apply(self, *args, **env):
        return subprocess.run(
            [APPLY, *map(str, args)], env=self.env | env, capture_output=True, text=True, timeout=6
        )

    def save_lock_config(self, text):
        self.lock_config.parent.mkdir(parents=True, exist_ok=True)
        self.lock_config.write_bytes(text.encode("utf-8"))

    def test_hyprlock_changes_only_the_selected_background_path(self):
        original = (
            "# Main lock screen\n"
            "background { # primary\n\tmonitor = DP-1\n"
            "\tpath = $XDG_PICTURES_DIR/old.png  # Keep this\n\tbrightness = 0\n}\n"
            "background {\n    monitor = DP-10\n    path = /old.png\n}\n"
            "image {\n    monitor = DP-1\n    path = /avatar.png\n}\n"
        ).replace("\n", "\r\n")
        self.save_lock_config(original)
        self.save_legacy("swaybg", {"DP-1": {"wallpaper": str(self.a), "mode": "fill"}})
        desktop = self.state.read_bytes()

        result = self.apply(self.state, "hyprlock", "DP-1", self.b, "Cover")

        self.assertEqual(result.returncode, 0, result.stderr)
        expected = original.replace("$XDG_PICTURES_DIR/old.png", str(self.b))
        self.assertEqual(self.lock_config.read_bytes(), expected.encode("utf-8"))
        self.assertEqual(self.state.read_bytes(), desktop)
        self.assertEqual(self.calls(), [])

    def test_hyprlock_creates_only_a_background_in_xdg_config_home(self):
        result = self.apply(self.state, "hyprlock", "DP-1", self.a, "Cover")

        self.assertEqual(result.returncode, 0, result.stderr)
        expected = f"background {{\n    monitor = DP-1\n    path = {self.a}\n}}\n"
        self.assertEqual(self.lock_config.read_text(), expected)
        self.assertFalse(self.state.parent.exists())
        self.assertEqual(list(self.lock_config.parent.iterdir()), [self.lock_config])

    def test_hyprlock_uses_home_config_when_xdg_config_home_is_empty(self):
        result = self.apply(self.state, "hyprlock", "DP-1", self.a, "Cover", XDG_CONFIG_HOME="")

        self.assertEqual(result.returncode, 0, result.stderr)
        config = self.dir / "home" / ".config" / "hypr" / "hyprlock.conf"
        self.assertIn(f"    path = {self.a}\n", config.read_text())
        self.assertFalse(self.lock_config.exists())

    def test_hyprlock_appends_a_missing_monitor(self):
        original = f"background {{\n    monitor = DP-2\n    path = {self.b}\n}}"
        self.save_lock_config(original)

        result = self.apply(self.state, "hyprlock", "DP-1", self.a, "Cover")

        self.assertEqual(result.returncode, 0, result.stderr)
        new_block = f"background {{\n    monitor = DP-1\n    path = {self.a}\n}}\n"
        self.assertEqual(self.lock_config.read_text(), f"{original}\n\n{new_block}")

    def test_hyprlock_inserts_a_missing_path_in_the_existing_block(self):
        original = "background {\n\tmonitor = DP-1\n\tblur_passes = 1\n}\n"
        self.save_lock_config(original)

        result = self.apply(self.state, "hyprlock", "DP-1", self.a, "Cover")

        self.assertEqual(result.returncode, 0, result.stderr)
        expected = original.replace("\n}\n", f"\n\tpath = {self.a}\n}}\n")
        self.assertEqual(self.lock_config.read_text(), expected)

    def test_hyprlock_preserves_config_symlink_and_permissions(self):
        self.lock_config.parent.mkdir(parents=True)
        target = self.dir / "hyprlock-dotfile.conf"
        target.write_text("background {\n    monitor = DP-1\n    path = /old.png\n}\n")
        target.chmod(0o640)
        relative_target = Path("../../hyprlock-dotfile.conf")
        self.lock_config.symlink_to(relative_target)

        result = self.apply(self.state, "hyprlock", "DP-1", self.a, "Cover")

        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.lock_config.readlink(), relative_target)
        self.assertEqual(target.stat().st_mode & 0o777, 0o640)
        self.assertIn(f"    path = {self.a}\n", target.read_text())

    def test_hyprlock_leaves_ambiguous_or_malformed_configs_unchanged(self):
        background = "background {\n    monitor = DP-1\n    path = /old.png\n}\n"
        cases = {
            "duplicate blocks": (background * 2, "multiple background"),
            "duplicate paths": (background.replace("}\n", "    path = /other.png\n}\n"), "duplicate path"),
            "all monitors": (background.replace("DP-1", ""), "selector"),
            "monitor description": (background.replace("DP-1", "desc:Example Monitor"), "selector"),
            "dynamic monitor": (background.replace("DP-1", "$display"), "selector"),
            "sourced settings": ("source = ./other.conf\n" + background, "source"),
            "conditional settings": ("# hyprlang if foo\n" + background + "# hyprlang endif\n", "conditional"),
            "unclosed block": (background.removesuffix("}\n"), "unclosed"),
        }
        for case, (config, reason) in cases.items():
            with self.subTest(case=case):
                self.save_lock_config(config)

                result = self.apply(self.state, "hyprlock", "DP-1", self.a, "Cover")

                self.assertNotEqual(result.returncode, 0)
                self.assertIn(reason, result.stderr)
                self.assertEqual(self.lock_config.read_bytes(), config.encode("utf-8"))

    def test_hyprlock_can_write_a_path_with_spaces_unicode_and_a_hash(self):
        wallpaper = self.dir / "night #1 éclair.png"
        wallpaper.touch()

        result = self.apply(self.state, "hyprlock", "DP-1", wallpaper, "Cover")

        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn(f"    path = {self.dir}/night ##1 éclair.png\n", self.lock_config.read_text())

    def test_hyprlock_rejects_unsafe_or_unreadable_selections(self):
        original = "background {\n    monitor = DP-1\n    path = /old.png\n}\n"
        self.save_lock_config(original)
        newline_path = self.dir / "name\nsecond line.png"
        newline_path.touch()
        variable_path = self.dir / "$HOME.png"
        variable_path.touch()
        cases = (
            ("DP-1", newline_path, "Cover", "file name"),
            ("DP-1", variable_path, "Cover", "file name"),
            ("DP-1", self.dir / "missing.png", "Cover", "Unreadable wallpaper"),
            ("DP-1\npath = other", self.a, "Cover", "monitor"),
            ("DP-1", self.a, "fit", "Cover"),
        )
        for output, wallpaper, mode, reason in cases:
            with self.subTest(output=output, wallpaper=wallpaper, mode=mode):
                result = self.apply(self.state, "hyprlock", output, wallpaper, mode)

                self.assertNotEqual(result.returncode, 0)
                self.assertIn(reason, result.stderr)
                self.assertEqual(self.lock_config.read_bytes(), original.encode("utf-8"))

    def test_simultaneous_hyprlock_applies_keep_both_monitors(self):
        def start(output, wallpaper):
            return subprocess.Popen(
                [APPLY, self.state, "hyprlock", output, wallpaper, "Cover"],
                env=self.env, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, text=True,
            )

        with start("DP-1", self.a) as first, start("DP-2", self.b) as second:
            for process in (first, second):
                _, stderr = process.communicate(timeout=6)
                self.assertEqual(process.returncode, 0, stderr)

        config = self.lock_config.read_text()
        self.assertIn(f"    monitor = DP-1\n    path = {self.a}\n", config)
        self.assertIn(f"    monitor = DP-2\n    path = {self.b}\n", config)

    def test_switching_backend_preserves_other_monitor(self):
        self.save_legacy("hyprpaper", {"DP-2": {"wallpaper": str(self.b), "mode": "contain"}})
        result = self.apply(self.state, "swaybg", "DP-1", self.a, "fill")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(
            self.outputs(),
            {"DP-1": selection("swaybg", self.a, "fill"), "DP-2": selection("hyprpaper", self.b, "contain")},
        )
        self.assertEqual(self.calls("hyprctl"), [])

    def test_restore_skips_missing_legacy_entry(self):
        self.save_legacy("hyprpaper", {
            "DP-1": {"wallpaper": str(self.dir / "missing.png"), "mode": "cover"},
            "DP-2": {"wallpaper": str(self.b), "mode": "contain"},
        })
        previous = self.state.read_bytes()
        result = self.apply()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("DP-1", result.stderr)
        self.assertEqual(self.calls("hyprctl")[0][2], ["hyprpaper", "wallpaper", f"DP-2,{self.b},contain"])
        self.assertEqual(self.state.read_bytes(), previous)

    def test_rejected_hyprpaper_reply_does_not_commit(self):
        self.save_legacy("hyprpaper", {"DP-1": {"wallpaper": str(self.a), "mode": "cover"}})
        previous = self.state.read_bytes()
        result = self.apply(self.state, "hyprpaper", "DP-1", self.b, "contain", REJECT_HYPRPAPER="1")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("hyprpaper rejected the image", result.stderr)
        self.assertEqual(self.state.read_bytes(), previous)

    def test_hyprpaper_fill_uses_its_ipc_stretch_mode(self):
        result = self.apply(self.state, "hyprpaper", "DP-1", self.a, "Fill")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.calls("hyprctl")[0][2], ["hyprpaper", "wallpaper", f"DP-1,{self.a},stretch"])
        self.assertEqual(self.outputs()["DP-1"]["mode"], "fill")

    def test_startup_folder_can_be_saved_and_cleared_without_wallpapers(self):
        folder = self.dir / "Pictures #1 % café"
        folder.mkdir()
        command = ("--startup-folder", self.state)

        result = self.apply(*command)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(json.loads(result.stdout), {"path": "", "url": ""})
        self.assertFalse(self.state.parent.exists())

        result = self.apply(*command, folder)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(json.loads(result.stdout), {"path": str(folder), "url": folder.as_uri()})
        self.assertEqual(json.loads(self.state.read_text()), {
            "version": 2, "outputs": {}, "startup_folder": str(folder),
        })

        result = self.apply(*command, "")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(json.loads(result.stdout), {"path": "", "url": ""})
        self.assertEqual(json.loads(self.state.read_text()), {"version": 2, "outputs": {}})
        self.assertEqual(self.calls(), [])

    def test_unavailable_startup_folder_is_returned_without_a_url(self):
        folder = self.dir / "Removable drive"
        folder.mkdir()
        result = self.apply("--startup-folder", self.state, folder)
        self.assertEqual(result.returncode, 0, result.stderr)
        previous = self.state.read_bytes()
        folder.rmdir()

        result = self.apply("--startup-folder", self.state)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(json.loads(result.stdout), {"path": str(folder), "url": ""})
        self.assertEqual(self.state.read_bytes(), previous)

    def test_empty_state_file_can_hold_a_startup_folder(self):
        self.state.parent.mkdir(parents=True)
        self.state.touch()
        result = self.apply("--startup-folder", self.state, self.dir)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(json.loads(self.state.read_text())["startup_folder"], str(self.dir))

    def test_invalid_bookmark_writes_leave_state_intact(self):
        self.state.parent.mkdir(parents=True)
        for original in (b'{"version":2,"outputs":{}}', b"{bad json"):
            self.state.write_bytes(original)
            folder = self.dir if original == b"{bad json" else self.a
            result = self.apply("--startup-folder", self.state, folder)
            self.assertNotEqual(result.returncode, 0)
            self.assertEqual(self.state.read_bytes(), original)
        self.assertEqual(self.calls(), [])

    def test_startup_folder_is_preserved_by_wallpaper_updates(self):
        old_outputs = {"DP-2": {"wallpaper": str(self.b), "mode": "contain"}}
        self.save_legacy("hyprpaper", old_outputs)

        result = self.apply("--startup-folder", self.state, self.dir)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(json.loads(self.state.read_text()), {
            "version": 1, "utility": "hyprpaper", "outputs": old_outputs, "startup_folder": str(self.dir),
        })
        self.assertEqual(self.calls(), [])

        result = self.apply(self.state, "hyprpaper", "DP-1", self.a, "cover")
        self.assertEqual(result.returncode, 0, result.stderr)
        state = json.loads(self.state.read_text())
        self.assertEqual(state["startup_folder"], str(self.dir))
        self.assertEqual(state["outputs"], {
            "DP-1": selection("hyprpaper", self.a, "cover"),
            "DP-2": selection("hyprpaper", self.b, "contain"),
        })

        result = self.apply("--startup-folder", self.state, "")
        self.assertEqual(result.returncode, 0, result.stderr)
        del state["startup_folder"]
        self.assertEqual(json.loads(self.state.read_text()), state)

    def test_simultaneous_wallpaper_and_bookmark_updates_keep_both(self):
        commands = [
            [APPLY, self.state, "hyprpaper", "DP-1", self.a, "cover"],
            [APPLY, "--startup-folder", self.state, self.dir],
        ]
        processes = [
            subprocess.Popen(command, env=self.env | {"APPLY_DELAY": "0.2"},
                             stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, text=True)
            for command in commands
        ]
        for process in processes:
            self.addCleanup(process.kill)
            self.addCleanup(process.stderr.close)
        for process in processes:
            _, stderr = process.communicate(timeout=6)
            self.assertEqual(process.returncode, 0, stderr)
        state = json.loads(self.state.read_text())
        self.assertEqual(state["startup_folder"], str(self.dir))
        self.assertEqual(state["outputs"], {"DP-1": selection("hyprpaper", self.a, "cover")})

    def test_apply_does_not_kill_unmanaged_swaybg(self):
        backend = self.dir / "bin" / "swaybg"
        with subprocess.Popen([backend], env=self.env) as unmanaged:
            try:
                result = self.apply(self.state, "swaybg", "DP-1", self.a, "fill")
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertIsNone(unmanaged.poll())
                self.assertEqual(self.calls("pkill"), [])
                self.assertEqual(len(self.calls("swaybg")), 2)
            finally:
                unmanaged.terminate()

    def test_replacing_wallpaper_retires_only_its_owned_process(self):
        for output, image in (("DP-1", self.a), ("DP-2", self.b)):
            result = self.apply(self.state, "swaybg", output, image, "fill")
            self.assertEqual(result.returncode, 0, result.stderr)
        launches = self.calls("swaybg")
        self.assertEqual(len(launches), 2)
        _, first, _ = launches[0]
        _, second, _ = launches[1]
        first_fd = os.pidfd_open(first)
        self.addCleanup(os.close, first_fd)
        second_fd = os.pidfd_open(second)
        self.addCleanup(os.close, second_fd)
        result = self.apply(self.state, "hyprpaper", "DP-1", self.b, "cover")
        self.assertEqual(result.returncode, 0, result.stderr)
        poller = select.poll()
        poller.register(first_fd, select.POLLIN)
        poller.register(second_fd, select.POLLIN)
        self.assertEqual([fd for fd, _ in poller.poll(1000)], [first_fd])
        self.assertEqual(self.outputs()["DP-2"], selection("swaybg", self.b, "fill"))

    def test_failed_swaybg_candidate_leaves_old_process_and_state(self):
        first = self.apply(self.state, "swaybg", "DP-1", self.a, "fill")
        self.assertEqual(first.returncode, 0, first.stderr)
        self.assertTrue(self.state.is_file(), "successful apply did not save wallpaper state")
        previous = self.state.read_bytes()
        _, pid, _ = self.calls("swaybg")[0]
        fd = os.pidfd_open(pid)
        self.addCleanup(os.close, fd)
        result = self.apply(self.state, "swaybg", "DP-1", self.b, "fit", REJECT_SWAYBG="1")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("Failed to load image", result.stderr)
        self.assertEqual(self.state.read_bytes(), previous)
        poller = select.poll()
        poller.register(fd, select.POLLIN)
        self.assertEqual(poller.poll(0), [])

    def test_simultaneous_applies_keep_both_selections(self):
        processes = [
            subprocess.Popen(
                [APPLY, self.state, "hyprpaper", output, image, "cover"],
                env=self.env | {"APPLY_DELAY": "0.2"},
                stdout=subprocess.DEVNULL,
                stderr=subprocess.PIPE,
                text=True,
            )
            for output, image in (("DP-1", self.a), ("DP-2", self.b))
        ]
        for process in processes:
            self.addCleanup(process.kill)
            self.addCleanup(process.stderr.close)
        for process in processes:
            _, stderr = process.communicate(timeout=6)
            self.assertEqual(process.returncode, 0, stderr)
        self.assertEqual(set(self.outputs()), {"DP-1", "DP-2"})


if __name__ == "__main__":
    unittest.main()
