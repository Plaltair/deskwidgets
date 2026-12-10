import Foundation

/// The data sources that come with DeskWidgets. Their scripts are the ones of the example widgets.
public enum DataCatalog {
    public static let all: [DataSource] = [
        clock, battery, system, network, topProcesses, weather, nowPlaying, nextEvent, notes, pomodoro, photoOfTheDay,
    ]

    public static func source(_ id: String) -> DataSource? { all.first { $0.id == id } }

    static let clock = DataSource(
        id: "clock", title: "Date and time", summary: "The current time and today's date",
        symbol: "clock", script: "clock.sh", interval: 1,
        fields: [
            DataField("time", "Time", .text, path: "time", text: "{{ time | date('HH:mm') }}"),
            DataField("time_seconds", "Time with seconds", .text, path: "time", text: "{{ time | date('HH:mm:ss') }}"),
            DataField("date", "Date", .text, path: "time", text: "{{ time | date('d MMMM yyyy') }}"),
            DataField("weekday", "Day of the week", .text, path: "time", text: "{{ time | date('EEEE') }}"),
            DataField("day_and_date", "Day and date", .text, path: "time", text: "{{ time | date('EEEE d MMMM') }}"),
        ])

    static let battery = DataSource(
        id: "battery", title: "Battery", summary: "Charge level and charging state",
        symbol: "battery.100", script: "battery.sh", interval: 30,
        fields: [
            DataField("percent", "Charge level", .percent, text: "{{ percent }}%"),
            DataField("state", "State", .text),
            DataField("remaining", "Time left", .text),
            DataField("charging", "Is charging", .flag),
            DataField("plugged", "Is plugged in", .flag),
        ])

    static let system = DataSource(
        id: "system", title: "CPU and memory", summary: "How busy your Mac is",
        symbol: "cpu", script: "system.sh", interval: 3,
        fields: [
            DataField("cpu", "CPU use", .percent, path: "cpu.percent", text: "{{ cpu.percent | round(0) }}%"),
            DataField("memory", "Memory use", .percent, path: "mem.percent", text: "{{ mem.percent | round(0) }}%"),
            DataField("memory_used", "Memory used", .number, path: "mem.used_gb", text: "{{ mem.used_gb | round(1) }} GB"),
            DataField("memory_total", "Total memory", .number, path: "mem.total_gb", text: "{{ mem.total_gb | round(0) }} GB"),
        ])

    static let network = DataSource(
        id: "network", title: "Network and disk", summary: "Download and upload speed, free disk space",
        symbol: "network", script: "network.sh", interval: 3,
        fields: [
            DataField("down", "Download speed", .text),
            DataField("up", "Upload speed", .text),
            DataField("disk_used", "Disk space used", .percent, path: "disk.percent", text: "{{ disk.percent }}%"),
            DataField("disk_free", "Free disk space", .number, path: "disk.free_gb", text: "{{ disk.free_gb }} GB"),
        ])

    static let topProcesses = DataSource(
        id: "top-processes", title: "Busiest apps", summary: "The apps using the most CPU",
        symbol: "flame", script: "top-processes.sh", interval: 4,
        fields: [
            DataField("processes", "List of apps", .list(itemFields: [
                DataField("name", "App name", .text, path: "item.name"),
                DataField("cpu", "CPU use", .percent, path: "item.cpu", text: "{{ item.cpu | round(1) }}%"),
            ])),
        ],
        options: [DataOption("COUNT", "Number of apps", .wholeNumber(1...10), default: "5")])

    static let weather = DataSource(
        id: "weather", title: "Weather", summary: "Current weather in a city",
        symbol: "cloud.sun", script: "weather.sh", interval: 600, timeout: 12,
        fields: [
            DataField("temperature", "Temperature", .number, path: "temp", text: "{{ temp }}°"),
            DataField("feels_like", "Feels like", .number, text: "{{ feels_like }}°"),
            DataField("description", "Conditions", .text),
            DataField("icon", "Weather icon", .symbol),
            DataField("humidity", "Humidity", .percent, text: "{{ humidity }}%"),
            DataField("wind", "Wind", .number, path: "wind_kmh", text: "{{ wind_kmh }} km/h"),
            DataField("location", "City", .text),
        ],
        options: [DataOption("LOCATION", "City", .place, default: "Rome")],
        notice: "Uses the internet: your city and IP address are sent to wttr.in.", usesNetwork: true)

    static let nowPlaying = DataSource(
        id: "now-playing", title: "Now playing", summary: "The song in Music or Spotify",
        symbol: "music.note", script: "now-playing.sh", controlScripts: ["music-control.sh"], interval: 5,
        fields: [
            DataField("title", "Song title", .text),
            DataField("artist", "Artist", .text),
            DataField("album", "Album", .text),
            DataField("playing", "Is playing", .flag),
        ],
        notice: "macOS asks you to allow DeskWidgets to control the music app.",
        actions: [
            DataAction("Play or pause", "playpause.fill", "music-control.sh", ["playpause"]),
            DataAction("Next track", "forward.fill", "music-control.sh", ["next"]),
            DataAction("Previous track", "backward.fill", "music-control.sh", ["previous"]),
        ])

    static let nextEvent = DataSource(
        id: "next-event", title: "Next event", summary: "The next event in your calendar",
        symbol: "calendar", script: "next-event.sh", interval: 60, timeout: 10,
        fields: [
            DataField("title", "Event title", .text),
            DataField("when", "When it starts", .text),
        ],
        notice: "Needs the free tool icalBuddy (brew install ical-buddy) and access to your calendar.")

    static let notes = DataSource(
        id: "notes", title: "To-do list", summary: "Tasks from a text file you can edit",
        symbol: "checklist", script: "notes.sh", controlScripts: ["notes-done.sh"], interval: 5,
        fields: [
            DataField("list", "Open tasks", .text),
            DataField("open", "Number of open tasks", .number),
            DataField("done", "Number of done tasks", .number),
        ],
        options: [DataOption("SHOW", "Tasks shown", .wholeNumber(1...20), default: "6")],
        notice: "The tasks are in notes.txt in the DeskWidgets folder.",
        actions: [DataAction("Mark the first task done", "checkmark.circle", "notes-done.sh")])

    static let pomodoro = DataSource(
        id: "pomodoro", title: "Pomodoro timer", summary: "25 minutes of focus, 5 of break",
        symbol: "timer", script: "pomodoro.sh", controlScripts: ["pomodoro-control.sh"], interval: 1,
        fields: [
            DataField("time", "Time left", .text),
            DataField("percent", "Progress", .percent, text: "{{ percent }}%"),
            DataField("phase", "Phase (focus or break)", .text),
            DataField("sessions", "Rounds done", .number),
            DataField("running", "Is running", .flag),
        ],
        actions: [
            DataAction("Start or pause", "playpause.fill", "pomodoro-control.sh", ["toggle"]),
            DataAction("Skip to the next phase", "forward.end.fill", "pomodoro-control.sh", ["skip"]),
            DataAction("Reset", "arrow.counterclockwise", "pomodoro-control.sh", ["reset"]),
        ])

    static let photoOfTheDay = DataSource(
        id: "photo-of-the-day", title: "Picture of the day", summary: "Wikipedia's featured photo",
        symbol: "photo", script: "photo-of-the-day.sh", interval: 3600, timeout: 40,
        fields: [
            DataField("image", "Photo", .image),
            DataField("title", "Description", .text),
            DataField("credit", "Photo credit", .text),
        ],
        notice: "Uses the internet: downloads the photo from Wikipedia.", usesNetwork: true)
}
