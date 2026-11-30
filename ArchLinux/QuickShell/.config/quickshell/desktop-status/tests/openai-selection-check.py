#!/usr/bin/env python3
"""Exercise the shared quota service in an isolated Quickshell with fake usage."""

import os
from pathlib import Path
import subprocess
from tempfile import TemporaryDirectory


SHELL = '''
import QtQuick
import Quickshell
import "@ROOT@" as Desktop
import "@ROOT@/services" as Services

Scope {
    id: fixture
    property int step: 0
    property date now: new Date()

    PersistentProperties {
        id: checkpoint
        reloadableId: "testCheckpoint"
        property bool reloadRequested: false
    }
    Desktop.Config {
        id: config
    }
    Services.OpenAiUsage {
        id: quota
        currentDate: fixture.now
        plans: config.quotaPlans
    }

    function expect(condition, message) {
        if (!condition)
            throw new Error(message);
    }

    function advance() {
        if (checkpoint.reloadRequested) {
            if (fixture.step === 0 && quota.available) {
                expect(quota.selectedPlan === "business" && quota.snapshot.plan === "business",
                       "Soft reload lost the selected plan although it is still allowed");
                const resetAt = quota.snapshot.fiveHour.resetAt;
                expect(resetAt > fixture.now.getTime(), "Fixture must have a pending reset");
                fixture.step = 1;
                quota.refresh(true);
                expect(quota.queryPending, "Query must be pending when quota resets");
                fixture.now = new Date(resetAt);
            } else if (fixture.step === 1 && quota.available) {
                expect(quota.snapshot.fiveHour.usedPercent === 6,
                       "Pre-reset quota result was displayed instead of starting a new query");
                console.info("PASS: plan selection, reload and reset during a query");
                Qt.quit();
            }
            return;
        }
        if (fixture.step === 0) {
            expect(quota.selectedPlan === "plus" && quota.canSwitchPlan, "Default order must be Plus then Business");
            if (!quota.queryPending)
                return;
            quota.cyclePlan();
            expect(quota.selectedPlan === "business", "Expected to cycle to Business");
            quota.cyclePlan();
            expect(quota.selectedPlan === "plus", "Expected to wrap to Plus");
            fixture.step = 1;
        } else if (fixture.step === 1 && quota.available) {
            expect(quota.snapshot.plan === "plus" && quota.snapshot.fiveHour.usedPercent === 2,
                   "Stale result accepted after cycling away and back");
            config.quotaPlans = ["business", false, "business", "plus", "unknown"];
            expect(quota.selectedPlan === "plus" && quota.canSwitchPlan,
                   "Reordered config must keep an allowed selection");
            config.quotaPlans = ["unknown", "business", "business"];
            expect(quota.selectedPlan === "business" && !quota.canSwitchPlan && !quota.available,
                   "Removed plan must fall back to the first valid plan and clear its reading");
            quota.cyclePlan();
            expect(quota.selectedPlan === "business", "Single allowed plan must not switch");
            fixture.step = 2;
        } else if (fixture.step === 2 && quota.available) {
            expect(quota.snapshot.plan === "business" && quota.snapshot.fiveHour.usedPercent === 3,
                   "Expected fresh data for the fallback selection");
            config.quotaPlans = ["not-a-plan"];
            expect(quota.selectedPlan === "business" && quota.canSwitchPlan, "Invalid list must fall back to defaults");
            fixture.step = 3;
            checkpoint.reloadRequested = true;
            Quickshell.reload(false);
        }
    }

    Timer {
        running: true
        repeat: true
        interval: 10
        onTriggered: {
            try {
                fixture.advance();
            } catch (error) {
                console.error(error.message);
                stop();
                Qt.quit();
            }
        }
    }
}
'''

COLLECTOR = '''
import json
from pathlib import Path
import sys
import time

attempt = Path(__file__).with_name("attempt")
count = int(attempt.read_text()) + 1 if attempt.exists() else 1
attempt.write_text(str(count))
plan = sys.argv[1]
assert plan in ("plus", "business")
if count == 1:
    time.sleep(0.3)
fetched_at = time.time_ns() // 1_000_000
print(json.dumps({
    "plan": plan, "fetchedAt": fetched_at,
    "fiveHour": {"usedPercent": count, "resetAt": fetched_at + 60000 if count == 4 else None}, "weekly": None,
}))
'''


def check():
    root = Path(__file__).resolve().parents[1]
    tmp = root / "tmp/desktop-status-tests"
    tmp.mkdir(parents=True, exist_ok=True, mode=0o700)
    with TemporaryDirectory(prefix="selection-", dir=tmp) as directory:
        private = Path(directory)
        env = os.environ.copy()
        for name in ("HOME", "XDG_CACHE_HOME", "XDG_CONFIG_HOME", "XDG_DATA_HOME",
                     "XDG_STATE_HOME", "XDG_RUNTIME_DIR", "TMPDIR"):
            path = private / name
            path.mkdir(mode=0o700)
            env[name] = str(path)
        env.update(QT_QPA_PLATFORM="offscreen", QML_DISABLE_DISK_CACHE="1", QS_NO_RELOAD_POPUP="1")
        env.pop("WAYLAND_DISPLAY", None)
        env.pop("DBUS_SESSION_BUS_ADDRESS", None)
        (private / "scripts").mkdir()
        (private / "scripts/openai_usage.py").write_text(COLLECTOR)
        (private / "shell.qml").write_text(SHELL.replace("@ROOT@", root.as_uri()))
        for _ in range(2):
            (private / "scripts/attempt").unlink(missing_ok=True)
            result = subprocess.run(["quickshell", "-p", str(private), "--no-color"], cwd=private,
                                    env=env, capture_output=True, text=True, timeout=10)
            output = result.stdout + result.stderr
            assert result.returncode == 0 and "PASS: plan selection, reload and reset during a query" in output, output
        print("PASS: default and restart, plan changes, soft reload, reset superseding an in-flight query")


if __name__ == "__main__":
    check()
