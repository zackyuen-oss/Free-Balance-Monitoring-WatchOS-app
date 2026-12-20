import Foundation

/// The person to call after a possible fall. Entered on the iPhone, sent to the watch.
/// Add to BOTH targets.
struct EmergencyContact: Codable, Equatable {
    var name: String
    var number: String

    private static let key = "emergencyContact"

    static var current: EmergencyContact? {
        get {
            guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
            return try? JSONDecoder().decode(EmergencyContact.self, from: data)
        }
        set {
            if let v = newValue, let data = try? JSONEncoder().encode(v) {
                UserDefaults.standard.set(data, forKey: key)
            } else {
                UserDefaults.standard.removeObject(forKey: key)
            }
        }
    }

    /// tel: URL with only digits and a leading +.
    var telURL: URL? {
        let cleaned = number.filter { $0.isNumber || $0 == "+" }
        guard cleaned.count >= 3 else { return nil }
        return URL(string: "tel:\(cleaned)")
    }
}
