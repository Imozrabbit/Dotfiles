pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Io

Item {
    id: svc

    // Strasbourg (adjust if you want)
    property real lat: 48.5734
    property real lon: 7.7521

    // Refresh every 15 min
    property int refreshMs: 15 * 60 * 1000

    property real nowTempC: NaN
    property real minTempC: NaN
    property real maxTempC: NaN
    property string conditionIcon: ""

    function weatherIcon(code: var, isNight: bool): string {
        if (code === 0)
            return isNight ? " " : " ";
        if (code === 1)
            return isNight ? " " : " ";
        if (code === 2)
            return isNight ? " " : " ";
        if (code === 3)
            return "󰖐 ";
        if (code === 45 || code === 48)
            return "󰖑 ";
        if ([51, 53, 55, 56, 57].includes(code))
            return isNight ? " " : " ";
        if ([61, 63, 65, 66, 67, 80, 81, 82].includes(code))
            return " ";
        if ([71, 73, 75, 77, 85, 86].includes(code))
            return " ";
        if ([95, 96, 97, 99].includes(code))
            return " ";
        return "";
    }

    function dailyTemperature(values: var): real {
        return Array.isArray(values) && Number.isFinite(values[0]) ? values[0] : NaN;
    }

    function applyWeather(weather: var): void {
        const current = weather?.current_weather;
        const daily = weather?.daily;
        svc.nowTempC = Number.isFinite(current?.temperature) ? current.temperature : NaN;
        svc.minTempC = svc.dailyTemperature(daily?.temperature_2m_min);
        svc.maxTempC = svc.dailyTemperature(daily?.temperature_2m_max);
        svc.conditionIcon = svc.weatherIcon(current?.weathercode, current?.is_day === 0);
    }

    function url(): string {
        return `https://api.open-meteo.com/v1/forecast?latitude=${svc.lat}&longitude=${svc.lon}` + "&current_weather=true&daily=temperature_2m_max,temperature_2m_min" + "&forecast_days=1&timezone=auto";
    }

    function refresh(): void {
        if (proc.running)
            return;

        proc.awaitingExit = true;
        proc.command = ["curl", "--disable", "-fsSL", "--max-time", "30", svc.url()];
        proc.running = true;
    }

    Timer {
        interval: svc.refreshMs
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: svc.refresh()
    }

    Process {
        id: proc

        property bool awaitingExit: false

        stdout: StdioCollector {
            id: response
        }

        onExited: (exitCode, exitStatus) => {
            proc.awaitingExit = false;
            if (exitCode !== 0 || exitStatus !== 0) {
                svc.applyWeather(null);
                return;
            }

            try {
                const weather = JSON.parse(response.text);
                svc.applyWeather(weather?.error === true ? null : weather);
            } catch (_) {
                svc.applyWeather(null);
            }
        }

        onRunningChanged: {
            // A failed start emits runningChanged without exited.
            if (!proc.running && proc.awaitingExit) {
                proc.awaitingExit = false;
                svc.applyWeather(null);
            }
        }
    }
}
