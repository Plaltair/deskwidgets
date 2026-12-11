import Foundation

/// The text the user reads, looked up in the app's `Localizable.xcstrings`.
///
/// The key is the English text, so a missing translation shows English. Write `L("Reload All")`, never a
/// bare literal in a menu item, alert or panel, and give a number or a name as an argument with a format
/// specifier in the key: `L("Errors (%lld)", count)`. `StaticString` keeps interpolation out of the key.
/// See "Text the user reads" in AGENTS.md.
func L(_ key: StaticString, _ arguments: CVarArg...) -> String {
    let format = Bundle.main.localizedString(forKey: "\(key)", value: nil, table: nil)
    return arguments.isEmpty ? format : String(format: format, arguments: arguments)
}
