import Quickshell
import Quickshell.Io
import "services"
import "ui"

ShellRoot {
    AppearanceSettings {
        id: appearanceSettings
    }

    CalendarService {
        id: calendarBackend
    }

    ReminderService {
        id: reminders
        calendarService: calendarBackend
    }

    CalendarWindow {
        id: calendarWindow
        calendarService: calendarBackend
        reminderService: reminders
        appearance: appearanceSettings
    }

    IpcHandler {
        target: "calendar"

        function toggle(): bool {
            return calendarWindow.toggleWindow();
        }
    }
}
