import Foundation

/// The data sources that come with DeskWidgets. Their scripts are the ones of the example widgets.
public enum DataCatalog {
    public static let all: [DataSource] = [
        clock, battery, system, network, topProcesses, weather, nowPlaying, nextEvent, notes, pomodoro, photoOfTheDay,
    ]

    public static func source(_ id: String) -> DataSource? { all.first { $0.id == id } }

    static let clock = DataSource(
        id: "clock", title: L("Date and time"), summary: L("The current time and today's date"),
        symbol: "clock", script: "clock.sh", interval: 1,
        fields: [
            DataField("time", L("Time"), .text, path: "time", text: "{{ time | date('HH:mm') }}"),
            DataField("time_seconds", L("Time with seconds"), .text, path: "time", text: "{{ time | date('HH:mm:ss') }}"),
            DataField("date", L("Date"), .text, path: "time", text: "{{ time | date('d MMMM yyyy') }}"),
            DataField("weekday", L("Day of the week"), .text, path: "time", text: "{{ time | date('EEEE') }}"),
            DataField("day_and_date", L("Day and date"), .text, path: "time", text: "{{ time | date('EEEE d MMMM') }}"),
        ])

    static let battery = DataSource(
        id: "battery", title: L("Battery"), summary: L("Charge level and charging state"),
        symbol: "battery.100", script: "battery.sh", interval: 300,
        fields: [
            DataField("percent", L("Charge level"), .percent, text: "{{ percent }}%"),
            DataField("state", L("State"), .text),
            DataField("remaining", L("Time left"), .text),
            DataField("charging", L("Is charging"), .flag),
            DataField("plugged", L("Is plugged in"), .flag),
        ],
        events: [.power])

    static let system = DataSource(
        id: "system", title: L("CPU and memory"), summary: L("How busy your Mac is"),
        symbol: "cpu", script: "system.sh", interval: 3,
        fields: [
            DataField("cpu", L("CPU use"), .percent, path: "cpu.percent", text: "{{ cpu.percent | round(0) }}%"),
            DataField("memory", L("Memory use"), .percent, path: "mem.percent", text: "{{ mem.percent | round(0) }}%"),
            DataField("memory_used", L("Memory used"), .number, path: "mem.used_gb", text: "{{ mem.used_gb | round(1) }} GB"),
            DataField("memory_total", L("Total memory"), .number, path: "mem.total_gb", text: "{{ mem.total_gb | round(0) }} GB"),
        ])

    static let network = DataSource(
        id: "network", title: L("Network and disk"), summary: L("Download and upload speed, free disk space"),
        symbol: "network", script: "network.sh", interval: 3,
        fields: [
            DataField("down", L("Download speed"), .text),
            DataField("up", L("Upload speed"), .text),
            DataField("disk_used", L("Disk space used"), .percent, path: "disk.percent", text: "{{ disk.percent }}%"),
            DataField("disk_free", L("Free disk space"), .number, path: "disk.free_gb", text: "{{ disk.free_gb }} GB"),
        ])

    static let topProcesses = DataSource(
        id: "top-processes", title: L("Busiest apps"), summary: L("The apps using the most CPU"),
        symbol: "flame", script: "top-processes.sh", interval: 4,
        fields: [
            DataField("processes", L("List of apps"), .list(itemFields: [
                DataField("name", L("App name"), .text, path: "item.name"),
                DataField("cpu", L("CPU use"), .percent, path: "item.cpu", text: "{{ item.cpu | round(1) }}%"),
            ])),
        ],
        options: [DataOption("COUNT", L("Number of apps"), .wholeNumber(1...10), default: "5")])

    static let weather = DataSource(
        id: "weather", title: L("Weather"), summary: L("Current weather in a city"),
        symbol: "cloud.sun", script: "weather.sh", interval: 600, timeout: 12,
        fields: [
            DataField("temperature", L("Temperature"), .number, path: "temp", text: "{{ temp }}°"),
            DataField("feels_like", L("Feels like"), .number, text: "{{ feels_like }}°"),
            DataField("description", L("Conditions"), .text),
            DataField("icon", L("Weather icon"), .symbol),
            DataField("humidity", L("Humidity"), .percent, text: "{{ humidity }}%"),
            DataField("wind", L("Wind"), .number, path: "wind_kmh", text: "{{ wind_kmh }} km/h"),
            DataField("location", L("City"), .text),
        ],
        options: [DataOption("LOCATION", L("City"), .place, default: "Rome")],
        notice: L("Uses the internet: your city and IP address are sent to wttr.in."), usesNetwork: true,
        events: [.network])

    static let nowPlaying = DataSource(
        id: "now-playing", title: L("Now playing"), summary: L("The song in Music or Spotify"),
        symbol: "music.note", script: "now-playing.sh", controlScripts: ["music-control.sh"], interval: 5,
        fields: [
            DataField("title", L("Song title"), .text),
            DataField("artist", L("Artist"), .text),
            DataField("album", L("Album"), .text),
            DataField("playing", L("Is playing"), .flag),
        ],
        notice: L("macOS asks you to allow DeskWidgets to control the music app."),
        actions: [
            DataAction(L("Play or pause"), "playpause.fill", "music-control.sh", ["playpause"]),
            DataAction(L("Next track"), "forward.fill", "music-control.sh", ["next"]),
            DataAction(L("Previous track"), "backward.fill", "music-control.sh", ["previous"]),
        ],
        events: [.music])

    static let nextEvent = DataSource(
        id: "next-event", title: L("Next event"), summary: L("The next event in your calendar"),
        symbol: "calendar", script: "next-event.sh", interval: 60, timeout: 10,
        fields: [
            DataField("title", L("Event title"), .text),
            DataField("when", L("When it starts"), .text),
        ],
        notice: L("Needs the free tool icalBuddy (brew install ical-buddy) and access to your calendar."))

    static let notes = DataSource(
        id: "notes", title: L("To-do list"), summary: L("Tasks from a text file you can edit"),
        symbol: "checklist", script: "notes.sh", controlScripts: ["notes-done.sh"], interval: 60,
        fields: [
            DataField("list", L("Open tasks"), .text),
            DataField("open", L("Number of open tasks"), .number),
            DataField("done", L("Number of done tasks"), .number),
        ],
        options: [DataOption("SHOW", L("Tasks shown"), .wholeNumber(1...20), default: "6")],
        notice: L("The tasks are in notes.txt in the DeskWidgets folder."),
        actions: [DataAction(L("Mark the first task done"), "checkmark.circle", "notes-done.sh")],
        events: [.file("../notes.txt")])

    static let pomodoro = DataSource(
        id: "pomodoro", title: L("Pomodoro timer"), summary: L("25 minutes of focus, 5 of break"),
        symbol: "timer", script: "pomodoro.sh", controlScripts: ["pomodoro-control.sh"], interval: 1,
        fields: [
            DataField("time", L("Time left"), .text),
            DataField("percent", L("Progress"), .percent, text: "{{ percent }}%"),
            DataField("phase", L("Phase (focus or break)"), .text),
            DataField("sessions", L("Rounds done"), .number),
            DataField("running", L("Is running"), .flag),
        ],
        actions: [
            DataAction(L("Start or pause"), "playpause.fill", "pomodoro-control.sh", ["toggle"]),
            DataAction(L("Skip to the next phase"), "forward.end.fill", "pomodoro-control.sh", ["skip"]),
            DataAction(L("Reset"), "arrow.counterclockwise", "pomodoro-control.sh", ["reset"]),
        ])

    static let photoOfTheDay = DataSource(
        id: "photo-of-the-day", title: L("Picture of the day"), summary: L("Wikipedia's featured photo"),
        symbol: "photo", script: "photo-of-the-day.sh", interval: 3600, timeout: 40,
        fields: [
            DataField("image", L("Photo"), .image),
            DataField("title", L("Description"), .text),
            DataField("credit", L("Photo credit"), .text),
        ],
        notice: L("Uses the internet: downloads the photo from Wikipedia."), usesNetwork: true)
}
