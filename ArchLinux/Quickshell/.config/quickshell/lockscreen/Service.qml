pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pam
import Quickshell.Wayland

Item {
    id: root

    readonly property string userName: Quickshell.env("USER") || Quickshell.env("LOGNAME")
    readonly property string passwordPamConfig: "quickshell-lock-password"
    readonly property string fingerprintPamConfig: "quickshell-lock-fingerprint"
    readonly property string passwordPamPath: "/etc/pam.d/" + passwordPamConfig
    readonly property string fingerprintPamPath: "/etc/pam.d/" + fingerprintPamConfig
    readonly property bool lockOnStart: Quickshell.env("QUICKSHELL_LOCK_ON_START") === "1"
    readonly property int maxFingerprintCycles: 3

    property bool lockRequested: false
    property bool startupLockPending: lockOnStart
    property string passwordPamState: "checking"
    property string fingerprintPamState: "checking"
    property bool authenticatingPassword: false
    property bool fingerprintAuthenticating: false
    property bool fingerprintProbeRequested: false
    property bool fingerprintEnrolled: false
    property bool fingerprintNeedsRetry: false
    property bool suspending: false
    property bool restartFingerprintAfterResume: false
    property int fingerprintCyclesStarted: 0
    property bool previewVisible: false
    property string enteredPassword: ""
    property string pendingPassword: ""
    property string failureMessage: ""
    property string fingerprintMessage: ""
    property int failedAttempts: 0
    property string lastEvent: "init"
    property string lastEventAt: ""
    property string strandedLockState: "waiting"

    readonly property bool locked: lockRequested || sessionLock.locked || sessionLock.secure
    readonly property bool pendingSessionLock: lockRequested && !sessionLock.locked && !sessionLock.secure
    readonly property int realScreens: realScreenCount()
    readonly property bool canAuthenticate: lockRequested && sessionLock.secure && !suspending
    readonly property bool authenticating: authenticatingPassword || fingerprintAuthenticating
    readonly property bool passwordPamConfigured: passwordPamState === "ready"
    readonly property bool passwordInputEnabled: canAuthenticate && passwordPamConfigured
    readonly property bool fingerprintPamConfigured: fingerprintPamState === "ready"
    readonly property bool fingerprintConfigured: fingerprintPamConfigured && fingerprintEnrolled && (!lockRequested || fingerprintProbeRequested)
    readonly property bool fingerprintDisabled: fingerprintCyclesStarted >= maxFingerprintCycles && !fingerprintAuthenticating
    readonly property bool fingerprintStartAllowed: canAuthenticate && fingerprintConfigured && !fingerprintAuthenticating && !fingerprintDisabled && !restartFingerprintAfterResume && !fingerprintResumeTimer.running
    readonly property bool fingerprintRetryEnabled: fingerprintStartAllowed && fingerprintNeedsRetry
    readonly property bool recoveringStrandedLock: strandedLockState === "recovering" || strandedLockState === "unconfirmed"

    Theme {
        id: lockTheme
    }

    WallpaperState {
        id: wallpapers
        fallbackPath: lockTheme.fallbackWallpaper
    }

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
        enabled: (sessionLock.locked && root.realScreens > 0) || root.previewVisible
    }

    function screenName(screen) {
        return screen && screen.name ? screen.name : "";
    }

    function realScreenCount() {
        const screens = Quickshell.screens || [];
        let count = 0;

        for (let i = 0; i < screens.length; i++) {
            const screen = screens[i];
            if (screen && screen.name && screen.width > 0 && screen.height > 0)
                count += 1;
        }

        return count;
    }

    function requestSessionLock() {
        if (!pendingSessionLock || !passwordPamConfigured)
            return;
        if (realScreens === 0) {
            if (lastEvent !== "lock-pending: no-real-screen")
                logEvent("lock-pending: no-real-screen");
            return;
        }

        logEvent("lock-requested");
        sessionLock.locked = true;
        if (lockRequested && !sessionLock.locked && !sessionLock.secure)
            rejectLockRequest("compositor request failed");
    }

    function advanceLock() {
        if (!passwordPamConfigured)
            return;
        if (startupLockPending) {
            startupLockPending = false;
            beginLock();
        }
        if (pendingSessionLock) {
            requestSessionLock();
        } else if (realScreens > 0 && !locked && strandedLockState === "waiting") {
            strandedLockState = "checking";
            strandedLockCheckProc.running = true;
        }
    }

    function handleStrandedLockCheck(result) {
        if (strandedLockState !== "checking")
            return;
        if (result === "false") {
            strandedLockState = "resolved";
            return;
        }
        if (result !== "true" || !passwordPamConfigured || realScreens === 0) {
            strandedLockState = "unresolved";
            logEvent("lock-stranded: could not check or recover lock");
            return;
        }
        strandedLockState = "recovering";
        logEvent("lock-stranded: recovering");
        strandedLockConfirmTimer.start();
        beginLock();
    }

    function rejectLockRequest(reason) {
        lockRequested = false;
        resetAuthenticationState();
        if (recoveringStrandedLock) {
            strandedLockConfirmTimer.stop();
            strandedLockState = "unresolved";
            logEvent("lock-stranded: " + reason);
        } else {
            logEvent("lock-denied: " + reason);
        }
    }

    function startFingerprintProbe() {
        if (!lockRequested || !fingerprintPamConfigured || fingerprintProbeRequested || fingerprintCheckProc.running)
            return;
        fingerprintEnrolled = false;
        fingerprintProbeRequested = true;
        fingerprintCheckProc.running = true;
    }

    function logEvent(event) {
        lastEvent = event;
        lastEventAt = new Date().toISOString();
        console.log("quickshell lock " + lastEventAt + " " + event);
    }

    function cancelPasswordAttempt() {
        authenticatingPassword = false;
        enteredPassword = "";
        pendingPassword = "";
        if (passwordPam.active)
            passwordPam.abort();
    }

    function cancelFingerprintAttempt() {
        fingerprintPauseNoticeTimer.stop();
        if (fingerprintAuthenticating) {
            fingerprintAuthenticating = false;
            fingerprintCyclesStarted -= 1;
        }
        if (fingerprintPam.active)
            fingerprintPam.abort();
    }

    function resetAuthenticationState() {
        cancelPasswordAttempt();
        cancelFingerprintAttempt();
        fingerprintResumeTimer.stop();
        restartFingerprintAfterResume = false;
        fingerprintProbeRequested = false;
        failureMessage = "";
        fingerprintMessage = "";
        failedAttempts = 0;
        fingerprintNeedsRetry = false;
        fingerprintCyclesStarted = 0;
    }

    function beginLock() {
        if (passwordPamState === "unavailable") {
            logEvent("lock-denied: missing-pam");
            return "missing-pam";
        }
        if (locked)
            return "ok";

        resetAuthenticationState();
        previewVisible = false;
        lockRequested = true;
        if (passwordPamConfigured)
            requestSessionLock();
        else
            logEvent("lock-pending: checking-pam");
        startFingerprintProbe();
        return "ok";
    }

    function finishUnlock() {
        if (!canAuthenticate)
            return;
        lockRequested = false;
        resetAuthenticationState();
        sessionLock.locked = false;
        logEvent("unlocked");
        if (!unlockSessionProc.running)
            unlockSessionProc.running = true;
    }

    function submitPassword(value) {
        const password = String(value || "");
        if (!passwordInputEnabled || authenticatingPassword || password.length === 0)
            return;
        pendingPassword = password;
        failureMessage = "";
        authenticatingPassword = true;

        // start() can deliver completed(Error) before returning false.
        if (!passwordPam.start() && authenticatingPassword)
            handlePasswordFinished(PamResult.Error);
    }

    function respondToPasswordPrompt() {
        if (!passwordInputEnabled || !authenticatingPassword || !passwordPam.responseRequired || pendingPassword.length === 0)
            return;
        const password = pendingPassword;
        pendingPassword = "";
        passwordPam.respond(password);
    }

    function handlePasswordFinished(result) {
        if (!authenticatingPassword || !passwordInputEnabled)
            return;
        authenticatingPassword = false;
        enteredPassword = "";
        pendingPassword = "";
        if (result === PamResult.Success) {
            finishUnlock();
            return;
        }
        if (result === PamResult.Error) {
            failureMessage = "Password authentication unavailable";
            return;
        }
        failedAttempts += 1;
        failureMessage = "Authentication failed (" + failedAttempts + ")";
    }

    function startFingerprint() {
        if (!fingerprintStartAllowed || fingerprintNeedsRetry)
            return;

        fingerprintPauseNoticeTimer.stop();
        fingerprintCyclesStarted += 1;
        fingerprintMessage = "";
        fingerprintAuthenticating = true;
        if (!fingerprintPam.start() && fingerprintAuthenticating)
            handleFingerprintFinished(PamResult.Error);
    }

    function retryFingerprint() {
        if (fingerprintRetryEnabled) {
            fingerprintNeedsRetry = false;
            startFingerprint();
        }
    }

    function handleFingerprintFinished(result) {
        if (!fingerprintAuthenticating || !canAuthenticate || !fingerprintConfigured)
            return;
        fingerprintAuthenticating = false;
        if (result === PamResult.Success) {
            finishUnlock();
            return;
        }
        fingerprintNeedsRetry = true;
        if (result === PamResult.Error) {
            fingerprintCyclesStarted -= 1;
            fingerprintPauseNoticeTimer.restart();
            return;
        }
        const remaining = maxFingerprintCycles - fingerprintCyclesStarted;
        fingerprintMessage = remaining > 0 ? "Fingerprint failed — tap icon to retry (" + remaining + " remaining)" : "Fingerprint disabled — enter password";
    }

    function prepareSuspend() {
        if (suspending)
            return;
        suspending = true;
        fingerprintResumeTimer.stop();
        cancelPasswordAttempt();
        cancelFingerprintAttempt();
        logEvent("fingerprint-paused");
    }

    function resumeAfterSuspend() {
        if (!suspending)
            return;
        restartFingerprintAfterResume = lockRequested;
        suspending = false;
        logEvent("fingerprint-resume-requested");
        if (lockRequested && sessionLock.secure)
            fingerprintResumeTimer.restart();
    }

    WlSessionLock {
        id: sessionLock
        locked: false

        onSecureStateChanged: {
            root.logEvent("secure=" + secure);
            if (!secure) {
                root.cancelPasswordAttempt();
                root.cancelFingerprintAttempt();
                return;
            }
            if (root.recoveringStrandedLock)
                root.logEvent("lock-stranded: recovered");
            strandedLockConfirmTimer.stop();
            root.strandedLockState = "resolved";
            if (root.suspending)
                return;
            if (root.restartFingerprintAfterResume)
                fingerprintResumeTimer.restart();
            else
                Qt.callLater(root.startFingerprint);
        }

        onLockStateChanged: {
            root.logEvent("session-locked=" + locked);
            if (!locked && root.lockRequested)
                root.rejectLockRequest("compositor ended lock");
        }

        WlSessionLockSurface {
            id: lockSurface
            color: lockTheme.background

            LockView {
                anchors.fill: parent
                theme: lockTheme
                currentTime: clock.date
                wallpaperPath: wallpapers.pathFor(root.screenName(lockSurface.screen))
                wallpaperFallbackPath: wallpapers.fallbackPath
                wallpaperVersion: wallpapers.version
                wallpaperFillMode: wallpapers.fillModeFor(root.screenName(lockSurface.screen))
                fingerprintConfigured: root.fingerprintConfigured
                fingerprintAuthenticating: root.fingerprintAuthenticating
                fingerprintRetryEnabled: root.fingerprintRetryEnabled
                showFingerprintPauseNotice: root.fingerprintRetryEnabled && fingerprintPauseNoticeTimer.running
                fingerprintMessage: root.fingerprintConfigured ? root.fingerprintMessage : ""
                authenticatingPassword: root.authenticatingPassword
                failureMessage: root.passwordPamConfigured ? root.failureMessage : "Password authentication unavailable"
                inputEnabled: root.passwordInputEnabled
                loadBackground: root.locked
                passwordText: root.enteredPassword
                onPasswordTextEdited: function (password) {
                    root.enteredPassword = password;
                }
                onSubmitPassword: function (password) {
                    root.submitPassword(password);
                }
                onClearFailureRequested: root.failureMessage = ""
                onRetryFingerprintRequested: root.retryFingerprint()
            }
        }
    }

    PanelWindow {
        id: previewWindow
        visible: root.previewVisible
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        color: "transparent"
        WlrLayershell.namespace: "quickshell-lock-preview"
        WlrLayershell.layer: WlrLayer.Overlay
        exclusionMode: ExclusionMode.Ignore

        Loader {
            anchors.fill: parent
            active: root.previewVisible
            sourceComponent: LockView {
                theme: lockTheme
                currentTime: clock.date
                wallpaperPath: wallpapers.pathFor(root.screenName(previewWindow.screen))
                wallpaperFallbackPath: wallpapers.fallbackPath
                wallpaperVersion: wallpapers.version
                wallpaperFillMode: wallpapers.fillModeFor(root.screenName(previewWindow.screen))
                fingerprintConfigured: root.fingerprintConfigured
                inputEnabled: false
            }
        }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: root.previewVisible = false
        }
    }

    PamContext {
        id: passwordPam
        config: root.passwordPamConfig
        user: root.userName

        onResponseRequiredChanged: root.respondToPasswordPrompt()
        onCompleted: function (result) {
            root.handlePasswordFinished(result);
        }
    }

    PamContext {
        id: fingerprintPam
        config: root.fingerprintPamConfig
        user: root.userName
        onCompleted: function (result) {
            root.handleFingerprintFinished(result);
        }
    }

    Process {
        id: fingerprintCheckProc
        command: ["timeout", "--kill-after=1s", "3s", "fprintd-list", root.userName]
        stdout: StdioCollector {
            id: fingerprintCheckStdout
            waitForEnd: true
        }
        onExited: function (exitCode) {
            if (!root.fingerprintProbeRequested)
                return;
            root.fingerprintEnrolled = exitCode === 0 && /^[ \t]*- #\d+: (?:left|right)-(?:thumb|(?:index|middle|ring|little)-finger)[ \t]*\r?$/m.test(fingerprintCheckStdout.text);
            root.startFingerprint();
        }
        onRunningChanged: {
            // A probe from a previous lock may still be exiting when a new lock is requested.
            if (!running && !root.fingerprintProbeRequested)
                Qt.callLater(root.startFingerprintProbe);
        }
    }

    Process {
        id: strandedLockCheckProc
        command: ["timeout", "--kill-after=1s", "2s", "hyprctl", "locked"]
        stdout: StdioCollector {
            id: strandedLockCheckStdout
            waitForEnd: true
        }
        onExited: function (exitCode) {
            root.handleStrandedLockCheck(exitCode === 0 ? strandedLockCheckStdout.text.trim() : "");
        }
        onRunningChanged: {
            if (!running)
                root.handleStrandedLockCheck("");
        }
    }

    Process {
        id: unlockSessionProc
        command: ["loginctl", "unlock-session"]
    }

    Timer {
        id: fingerprintResumeTimer
        interval: 1000
        repeat: false
        onTriggered: {
            if (root.restartFingerprintAfterResume) {
                root.restartFingerprintAfterResume = false;
                root.logEvent("fingerprint-resumed");
            }
            Qt.callLater(root.startFingerprint); // The one-shot timer notifies runningChanged after triggered.
        }
    }

    Timer {
        id: fingerprintPauseNoticeTimer
        interval: 2000
        repeat: false
    }

    Timer {
        id: strandedLockConfirmTimer
        interval: 6000
        repeat: false
        onTriggered: {
            // An unconfirmed request can still become secure; never cancel it here.
            root.strandedLockState = "unconfirmed";
            root.logEvent("lock-stranded: secure confirmation timed out");
        }
    }

    onRealScreensChanged: Qt.callLater(advanceLock)

    FileView {
        path: root.passwordPamPath
        watchChanges: true
        printErrors: false
        onLoaded: root.passwordPamState = "ready"
        onLoadFailed: root.passwordPamState = "unavailable"
        onFileChanged: reload()
    }

    FileView {
        path: root.fingerprintPamPath
        watchChanges: true
        printErrors: false
        onLoaded: root.fingerprintPamState = "ready"
        onLoadFailed: root.fingerprintPamState = "unavailable"
        onFileChanged: reload()
    }

    onPasswordPamStateChanged: {
        if (passwordPamState === "ready") {
            Qt.callLater(advanceLock);
            return;
        }
        cancelPasswordAttempt();
        failureMessage = "";
        if (pendingSessionLock)
            rejectLockRequest("missing-pam");
        else if (lockRequested)
            logEvent("password-pam-unavailable");
    }

    onFingerprintPamStateChanged: {
        if (fingerprintPamState === "ready") {
            Qt.callLater(startFingerprintProbe);
            return;
        }
        fingerprintProbeRequested = false;
        fingerprintEnrolled = false;
        cancelFingerprintAttempt();
    }

    IpcHandler {
        target: "lock"

        function lock(): string {
            return root.beginLock();
        }

        function isLocked(): string {
            return root.locked ? "true" : "false";
        }

        function status(): string {
            return JSON.stringify({
                locked: root.locked,
                requested: root.lockRequested,
                pending: root.pendingSessionLock,
                sessionLocked: sessionLock.locked,
                secure: sessionLock.secure,
                realScreens: root.realScreens,
                passwordPam: root.passwordPamConfigured,
                passwordPamState: root.passwordPamState,
                fingerprintPamState: root.fingerprintPamState,
                fingerprint: root.fingerprintConfigured,
                fingerprintCycles: root.fingerprintCyclesStarted,
                fingerprintDisabled: root.fingerprintDisabled,
                suspending: root.suspending,
                authenticating: root.authenticating,
                recovery: root.strandedLockState,
                lastEvent: root.lastEvent,
                lastEventAt: root.lastEventAt
            });
        }

        function preview(): string {
            if (root.locked)
                return "locked";
            root.previewVisible = true;
            return "ok";
        }

        function hidePreview(): string {
            root.previewVisible = false;
            return "ok";
        }

        function prepareSuspend(): string {
            root.prepareSuspend();
            return "ok";
        }

        function resumeAfterSuspend(): string {
            root.resumeAfterSuspend();
            return "ok";
        }
    }
}
