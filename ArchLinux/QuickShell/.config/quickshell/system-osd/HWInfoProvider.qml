pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Io

Item {
    id: hw

    property bool monitoring: true
    readonly property real maxMHz: 4700
    property string tccd1Path: "/sys/class/hwmon/hwmon4/temp3_input"
    property string gpuSclkPath: "/sys/class/drm/card1/device/pp_dpm_sclk"
    property string gpuTempPath: "/sys/class/drm/card1/device/hwmon/hwmon3/temp2_input"
    property string gpuVramUsedPath: "/sys/class/drm/card1/device/mem_info_vram_used"
    property string gpuVramTotalPath: "/sys/class/drm/card1/device/mem_info_vram_total"
    property string gpuMclkHzPath: "/sys/class/drm/card1/device/hwmon/hwmon3/freq2_input"
    property string gpuBusyPath: "/sys/class/drm/card1/device/gpu_busy_percent"
    property string gpuVoltPath: "/sys/class/drm/card1/device/hwmon/hwmon3/in0_input"
    property string gpuPowerPath: "/sys/class/drm/card1/device/hwmon/hwmon3/power1_average"

    property real effValue: 0
    property string effText: "0"
    property var effSamples: []
    property real cpuPkgWatt: 0
    property real cpuTempC: 0
    property real cpuUsage01: 0
    property real gpuSclkValue: 0
    property string gpuSclkText: "0"
    property var gpuSclkSamples: []
    property real gpuTempC: 0
    property real gpuVramUsage01: 0
    property string gpuMclkText: "0"
    property real gpuUsage01: 0
    property string gpuVoltText: "0.0"
    property real gpuPowerW: 0
    property var previousCpuTimes: null

    function parseInteger(text) {
        const field = text.trim();
        const value = /^-?[0-9]+$/.test(field) ? Number(field) : NaN;
        return Number.isSafeInteger(value) ? value : NaN;
    }

    function parseDecimal(field) {
        return /^[0-9]+(?:\.[0-9]+)?$/.test(field) ? Number(field) : NaN;
    }

    function appendSample(samples, value) {
        const maxSamples = 80;
        const history = samples.slice(Math.max(0, samples.length + 1 - maxSamples));
        history.push(value);
        return history;
    }

    function updateCpuUsage(text) {
        const fields = text.split("\n", 1)[0].trim().split(/\s+/);
        if (fields[0] !== "cpu" || fields.length < 5)
            return;

        let total = 0;
        let idle = 0;
        // Linux already includes guest and guest_nice in user and nice.
        for (let i = 1; i <= 8 && i < fields.length; i++) {
            const counter = hw.parseInteger(fields[i]);
            if (!(counter >= 0))
                return;
            total += counter;
            if (i === 4 || i === 5)
                idle += counter;
        }
        if (!Number.isSafeInteger(total))
            return;

        if (hw.previousCpuTimes !== null) {
            const totalDelta = total - hw.previousCpuTimes[0];
            const idleDelta = idle - hw.previousCpuTimes[1];
            if (totalDelta > 0 && idleDelta >= 0 && idleDelta <= totalDelta)
                hw.cpuUsage01 = 1 - idleDelta / totalDelta;
        }
        hw.previousCpuTimes = [total, idle];
    }

    function updateGpuClock(text) {
        let current = NaN;
        let maximum = 0;
        for (const line of text.split("\n")) {
            const match = line.trim().match(/^(?:[0-9]+|S):\s*([0-9]+)\s*MHz\s*(\*)?$/i);
            if (match === null)
                continue;
            const mhz = hw.parseInteger(match[1]);
            if (!Number.isFinite(mhz))
                continue;

            maximum = Math.max(maximum, mhz);
            if (match[2]) {
                if (Number.isFinite(current))
                    return;
                current = mhz;
            }
        }
        if (!Number.isFinite(current))
            return;

        const raw = maximum > 0 ? current / maximum : 0;
        hw.gpuSclkValue = 0.85 * hw.gpuSclkValue + 0.15 * raw;
        hw.gpuSclkText = current.toString();
        hw.gpuSclkSamples = hw.appendSample(hw.gpuSclkSamples, hw.gpuSclkValue);
    }

    onMonitoringChanged: {
        if (!hw.monitoring) {
            hw.previousCpuTimes = null;
            vramTotal.bytes = 0;
            turbostat.accepting = false;
            turbostatRetry.stop();
        }
    }

    Process {
        id: turbostat
        property var columns: []
        property bool accepting: false

        command: ["sudo", "-n", "turbostat", "--no-msr", "--Summary", "--quiet", "--show", "Bzy_MHz,PkgWatt", "--interval", "1"]
        running: hw.monitoring && !turbostatRetry.running
        onStarted: {
            turbostat.columns = [];
            turbostat.accepting = hw.monitoring;
        }
        onRunningChanged: {
            if (!turbostat.running && hw.monitoring)
                turbostatRetry.restart();
        }
        stdout: SplitParser {
            onRead: line => {
                if (!hw.monitoring || !turbostat.accepting)
                    return;

                const fields = line.trim().split(/\s+/);
                if (fields.includes("Bzy_MHz") || fields.includes("PkgWatt")) {
                    turbostat.columns = fields;
                    return;
                }
                if (fields.length !== turbostat.columns.length)
                    return;

                const mhz = hw.parseDecimal(fields[turbostat.columns.indexOf("Bzy_MHz")]);
                const watts = hw.parseDecimal(fields[turbostat.columns.indexOf("PkgWatt")]);
                if (Number.isFinite(mhz)) {
                    hw.effValue = 0.85 * hw.effValue + 0.15 * Math.min(1, mhz / hw.maxMHz);
                    hw.effText = Math.round(mhz).toString();
                    hw.effSamples = hw.appendSample(hw.effSamples, hw.effValue);
                }
                if (Number.isFinite(watts))
                    hw.cpuPkgWatt = watts;
            }
        }
    }

    Timer {
        id: turbostatRetry
        interval: 5000
    }

    component SensorFile: FileView {
        required property string sensorPath
        path: hw.monitoring ? sensorPath : ""
        printErrors: false
    }

    SensorFile {
        id: cpuStat
        sensorPath: "/proc/stat"
        onLoaded: hw.updateCpuUsage(cpuStat.text())
    }
    SensorFile {
        id: cpuTemp
        sensorPath: hw.tccd1Path
        onLoaded: {
            const value = hw.parseInteger(cpuTemp.text());
            if (value >= -273150)
                hw.cpuTempC = value / 1000;
        }
    }
    SensorFile {
        id: gpuClock
        sensorPath: hw.gpuSclkPath
        onLoaded: hw.updateGpuClock(gpuClock.text())
    }
    SensorFile {
        id: gpuTemp
        sensorPath: hw.gpuTempPath
        onLoaded: {
            const value = hw.parseInteger(gpuTemp.text());
            if (value >= -273150)
                hw.gpuTempC = value / 1000;
        }
    }
    SensorFile {
        id: vramTotal
        property real bytes: 0
        sensorPath: hw.gpuVramTotalPath
        onLoaded: {
            vramTotal.bytes = hw.parseInteger(vramTotal.text());
            if (vramTotal.bytes > 0)
                vramUsed.reload();
        }
        onLoadFailed: vramTotal.bytes = 0
    }
    SensorFile {
        id: vramUsed
        sensorPath: vramTotal.bytes > 0 ? hw.gpuVramUsedPath : ""
        onLoaded: {
            const value = hw.parseInteger(vramUsed.text());
            if (value >= 0 && value <= vramTotal.bytes)
                hw.gpuVramUsage01 = value / vramTotal.bytes;
        }
    }
    SensorFile {
        id: gpuMclk
        sensorPath: hw.gpuMclkHzPath
        onLoaded: {
            const value = hw.parseInteger(gpuMclk.text());
            if (value >= 0)
                hw.gpuMclkText = (2 * value / 1e9).toFixed(2);
        }
    }
    SensorFile {
        id: gpuBusy
        sensorPath: hw.gpuBusyPath
        onLoaded: {
            const value = hw.parseInteger(gpuBusy.text());
            if (value >= 0 && value <= 100)
                hw.gpuUsage01 = value / 100;
        }
    }
    SensorFile {
        id: gpuVoltage
        sensorPath: hw.gpuVoltPath
        onLoaded: {
            const value = hw.parseInteger(gpuVoltage.text());
            if (value >= 0)
                hw.gpuVoltText = (value / 1000).toFixed(1);
        }
    }
    SensorFile {
        id: gpuPower
        sensorPath: hw.gpuPowerPath
        onLoaded: {
            const value = hw.parseInteger(gpuPower.text());
            if (value >= 0)
                hw.gpuPowerW = value / 1e6;
        }
    }

    Timer {
        interval: 1000
        running: hw.monitoring
        repeat: true
        onTriggered: {
            cpuStat.reload();
            cpuTemp.reload();
            gpuClock.reload();
            gpuTemp.reload();
            vramTotal.reload();
            gpuMclk.reload();
            gpuBusy.reload();
            gpuVoltage.reload();
            gpuPower.reload();
        }
    }
}
