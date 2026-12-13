import Foundation
import WidgetCore

extension SourceEvent {
    /// A word for the event, where there is little room.
    var title: String {
        switch self {
        case .file(let path): (path as NSString).lastPathComponent
        case .power: L("Battery")
        case .day: L("Date")
        case .network: L("Network")
        case .volumes: L("Disks")
        case .apps: L("Apps")
        case .displays: L("Displays")
        case .appearance: L("Light or dark")
        case .music: L("Music")
        case .sound: L("Sound")
        }
    }

    /// What the event is, as a choice to tick.
    var choice: String {
        switch self {
        case .file(let path): L("%@ changes", (path as NSString).lastPathComponent)
        case .power: L("The charger or battery changes")
        case .day: L("The date changes")
        case .network: L("The network connection changes")
        case .volumes: L("A disk is mounted or ejected")
        case .apps: L("An app opens, closes or comes forward")
        case .displays: L("The displays change")
        case .appearance: L("The Mac turns light or dark")
        case .music: L("The song or playback changes")
        case .sound: L("The volume or sound output changes")
        }
    }
}
