import Foundation

/// Chinese source keys also serve as fallback for unbundled SwiftPM builds.
public func localized(_ key: String, _ arguments: CVarArg...) -> String {
  let format = Bundle.main.localizedString(forKey: key, value: key, table: nil)
  return arguments.isEmpty ? format : String(format: format, arguments: arguments)
}
