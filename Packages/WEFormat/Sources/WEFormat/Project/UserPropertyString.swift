import Foundation

/// A project.json or scene.json user property value as the text it is stored as: booleans as
/// `true`/`false`, numbers as written, anything else as described.
public func sceneUserPropertyString(_ value: Any) -> String {
    if let number = value as? NSNumber {
        if CFGetTypeID(number) == CFBooleanGetTypeID() {
            return number.boolValue ? "true" : "false"
        }
        return number.stringValue
    }
    return String(describing: value)
}
