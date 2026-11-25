//@ pragma UseQApplication
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

import qs.core as Core
import qs.network as Network
import qs.network.vpn as Vpn
import qs.network.wifi as Wifi
import qs.services as Services
import "proton" as Proton
import "proton/services" as ProtonServices

Scope {
    id: root

    property Config barConfig: Config {}
    readonly property var protonManagerWindow: protonManagerLoader.item
    readonly property var protonManagerScreen: root.protonManagerWindow?.visible ? root.protonManagerWindow.screen : null
    readonly property var protonService: protonLoader.item
    readonly property var cpuStats: cpuLoader.item
    readonly property var gpuStats: gpuLoader.item
    readonly property var updateChecker: updateLoader.item
    readonly property var memoryStats: memoryLoader.item
    readonly property var audioService: audioLoader.item
    readonly property var brightnessService: brightnessLoader.item
    readonly property var fcitx: fcitxLoader.item
    readonly property var notificationsService: notificationsLoader.item
    readonly property var batteryService: batteryLoader.item
    readonly property var mouseBatteryService: mouseBatteryLoader.item
    readonly property var djiMicBatteryService: djiMicBatteryLoader.item
    property string openAiQuotaPlanOverride: ""
    readonly property var openAiQuotaPlans: root.barConfig.settings.quota.openai.plan
    readonly property string openAiQuotaPlan: root.openAiQuotaPlans.includes(root.openAiQuotaPlanOverride) ? root.openAiQuotaPlanOverride : root.openAiQuotaPlans[0]
    readonly property var quotaServices: ({
            openai: openAiQuotaLoader.item,
            go: goQuotaLoader.item
        })
    readonly property var quotaProviders: {
        if (!root.barConfig.ready)
            return [];
        const providers = [];
        for (const screen of Quickshell.screens) {
            const config = root.barConfig.forScreen(screen.name);
            if (config.mode === "off" || !config.modules.quota)
                continue;
            for (const provider of config.quota.providers) {
                if (!providers.includes(provider))
                    providers.push(provider);
            }
        }
        return providers;
    }
    readonly property var mprisService: mprisLoader.item
    readonly property var bluetoothService: bluetoothLoader.item
    readonly property var weatherService: weatherLoader.item
    readonly property var networkStats: networkLoader.item
    readonly property var vpnStatus: vpnLoader.item
    readonly property var clock: clockLoader.item
    readonly property var wifiMenu: wifiLoader.item

    onOpenAiQuotaPlansChanged: {
        if (!root.openAiQuotaPlans.includes(root.openAiQuotaPlanOverride))
            root.openAiQuotaPlanOverride = "";
    }

    function switchOpenAiQuotaPlan() {
        const plans = root.openAiQuotaPlans;
        if (plans.length > 1)
            root.openAiQuotaPlanOverride = plans[(plans.indexOf(root.openAiQuotaPlan) + 1) % plans.length];
    }

    function uses(moduleName) {
        return root.barConfig.ready && Quickshell.screens.some(screen => {
            const config = root.barConfig.forScreen(screen.name);
            const mode = moduleName === "media" && config.mediaPosition === "top" ? config.topMediaMode : config.mode;
            return mode !== "off" && config.modules[moduleName];
        });
    }

    Connections {
        target: Hyprland
        enabled: root.uses("workspaces")
        function onRawEvent(event) {
            if (event.name === "activespecial")
                Hyprland.refreshMonitors();
        }
    }

    LazyLoader {
        id: cpuLoader
        active: root.uses("cpu")
        Services.CpuStats {}
    }
    LazyLoader {
        id: gpuLoader
        active: root.uses("gpu")
        Services.GpuStats {}
    }
    LazyLoader {
        id: updateLoader
        active: root.uses("updates")
        Services.UpdateCount {}
    }
    LazyLoader {
        id: protonLoader
        active: root.uses("protonManager") || (root.protonService?.busy ?? false)
        ProtonServices.Service {
            config: root.barConfig.settings.protonManager
        }
    }
    LazyLoader {
        id: protonManagerLoader
        active: root.protonService !== null && root.protonService !== undefined
        Proton.Manager {
            id: protonPanel
            theme: Core.Theme {
                backgrounds: root.barConfig.forScreen(protonPanel.screen?.name ?? "").backgrounds
            }
            service: root.protonService
            barRevealed: outputBars.instances.find(bar => bar.modelData === root.protonManagerWindow?.screen)?.barShown ?? false
        }
    }
    LazyLoader {
        id: memoryLoader
        active: root.uses("memory")
        Services.MemoryStats {}
    }
    LazyLoader {
        id: audioLoader
        active: root.uses("volume")
        Services.Audio {}
    }
    LazyLoader {
        id: brightnessLoader
        active: root.uses("brightness")
        Services.Brightness {}
    }
    LazyLoader {
        id: fcitxLoader
        active: root.uses("inputMethod")
        Services.Fcitx {}
    }
    LazyLoader {
        id: notificationsLoader
        active: root.uses("notifications")
        Services.Notifications {}
    }
    LazyLoader {
        id: batteryLoader
        active: root.uses("battery") || (root.batteryService?.actionBusy ?? false)
        Services.Battery {
            detailsVisible: outputBars.instances.some(bar => bar.batteryDetailsVisible)
        }
    }
    LazyLoader {
        id: mprisLoader
        active: root.uses("media")
        Services.Mpris {}
    }
    LazyLoader {
        id: mouseBatteryLoader
        active: root.uses("mouseBattery")
        Services.MouseBattery {}
    }
    LazyLoader {
        id: djiMicBatteryLoader
        active: root.uses("djiMicBattery") || (root.djiMicBatteryService?.queryPending ?? false)
        Services.DjiMicBattery {
            enabled: root.uses("djiMicBattery")
        }
    }
    LazyLoader {
        id: bluetoothLoader
        active: root.uses("bluetooth")
        Services.Bluetooth {}
    }
    LazyLoader {
        id: openAiQuotaLoader
        active: root.quotaProviders.includes("openai")
        Services.QuotaUsage {
            provider: "openai"
            plan: root.openAiQuotaPlan
            currentDate: root.clock?.date ?? new Date()
        }
    }
    LazyLoader {
        id: goQuotaLoader
        active: root.quotaProviders.includes("go")
        Services.QuotaUsage {
            provider: "go"
            currentDate: root.clock?.date ?? new Date()
        }
    }
    LazyLoader {
        id: weatherLoader
        active: root.uses("weather") || (root.weatherService?.loading ?? false) || (root.weatherService?.searching ?? false)
        Services.Weather {}
    }
    LazyLoader {
        id: networkLoader
        active: root.uses("network")
        Network.NetworkStats {}
    }
    LazyLoader {
        id: clockLoader
        active: root.uses("clock") || root.uses("calendar") || root.quotaProviders.length > 0
        SystemClock {
            precision: SystemClock.Seconds
        }
    }
    LazyLoader {
        id: vpnLoader
        active: root.uses("vpn") || root.uses("wifiMenu")
        Vpn.VpnDnsStatus {
            routerManagedSsids: root.barConfig.settings.vpn.routerManagedSsids
            schoolService: root.barConfig.settings.vpn.schoolService
            schoolInterface: root.barConfig.settings.vpn.schoolInterface
            schoolName: root.barConfig.settings.vpn.schoolName
        }
    }
    LazyLoader {
        id: wifiLoader
        active: root.uses("wifiMenu") || (root.wifiMenu?.actionBusy ?? false)
        Wifi.WifiMenu {
            id: wifiPanel
            standalone: false
            homeSsids: root.barConfig.settings.vpn.routerManagedSsids
            dnsConfig: root.barConfig.settings.dns
            observedDns: root.vpnStatus?.dns ?? ({
                    kind: "unavailable"
                })
            theme: Core.Theme {
                backgrounds: root.barConfig.forScreen(wifiPanel.screen?.name ?? "").backgrounds
            }
            barRevealed: outputBars.instances.find(bar => bar.modelData === root.wifiMenu?.screen)?.barShown ?? false
            onCloseRequested: visible = false
        }
    }

    function openWifi(screen) {
        if (!root.barConfig.forScreen(screen.name).modules.wifiMenu || !root.wifiMenu)
            return;
        root.wifiMenu.screen = screen;
        root.wifiMenu.visible = !root.wifiMenu.visible;
    }

    Connections {
        target: root.barConfig
        function onSettingsChanged() {
            if (!root.wifiMenu?.visible)
                return;
            const config = root.barConfig.forScreen(root.wifiMenu.screen?.name ?? "");
            if (config.mode === "off" || !config.modules.wifiMenu)
                root.wifiMenu.visible = false;
        }
    }

    Connections {
        target: Quickshell
        function onScreensChanged() {
            if (root.wifiMenu?.visible && !Quickshell.screens.includes(root.wifiMenu.screen))
                root.wifiMenu.visible = false;
        }
    }

    function openProtonManager(screen) {
        if (!root.protonManagerWindow || !screen)
            return;
        const config = root.barConfig.forScreen(screen.name);
        if (config.mode === "off" || !config.modules.protonManager)
            return;
        root.protonManagerWindow.screen = screen;
        root.protonManagerWindow.visible = true;
    }

    IpcHandler {
        target: "bar"

        function previewProton(): void {
            const screen = Quickshell.screens.find(screen => Hyprland.monitorFor(screen)?.name === Hyprland.focusedMonitor?.name);
            if (!screen)
                return;
            root.openProtonManager(screen);
        }

        function protonManager(): void {
            const screen = Quickshell.screens.find(screen => Hyprland.monitorFor(screen)?.name === Hyprland.focusedMonitor?.name);
            root.openProtonManager(screen);
        }

        function toggle(): void {
            if (!Hyprland.focusedMonitor)
                return;
            const bar = outputBars.instances.find(item => item.modelData && Hyprland.monitorFor(item.modelData)?.name === Hyprland.focusedMonitor.name);
            if (bar)
                bar.toggle();
        }
    }

    Connections {
        target: root.barConfig
        function onSettingsChanged() {
            if (!root.protonManagerWindow?.visible)
                return;
            const config = root.barConfig.forScreen(root.protonManagerWindow.screen?.name ?? "");
            if (config.mode === "off" || !config.modules.protonManager)
                root.protonManagerWindow.visible = false;
        }
    }
    Connections {
        target: Quickshell
        function onScreensChanged() {
            if (root.protonManagerWindow?.visible && !Quickshell.screens.includes(root.protonManagerWindow.screen))
                root.protonManagerWindow.visible = false;
        }
    }

    Variants {
        id: outputBars
        model: root.barConfig.ready ? Quickshell.screens.filter(screen => root.barConfig.forScreen(screen.name).mode !== "off") : []

        BarWindow {
            id: outputBar
            shared: root
            theme: Core.Theme {
                backgrounds: outputBar.configuration.backgrounds
            }
        }
    }
    Variants {
        model: root.barConfig.ready && (root.mprisService?.active ?? false) ? Quickshell.screens.filter(screen => {
            const config = root.barConfig.forScreen(screen.name);
            return config.mediaPosition === "top" && config.topMediaMode !== "off" && config.modules.media;
        }) : []
        TopMediaWindow {
            id: outputMedia
            shared: root
            theme: Core.Theme {
                backgrounds: root.barConfig.forScreen(outputMedia.modelData.name).backgrounds
            }
        }
    }
}
