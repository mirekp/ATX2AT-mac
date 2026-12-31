// SPDX-License-Identifier: MIT

import Foundation

public enum Limits {
    public static let range5V = 0.05...8.0
    public static let range12V = 0.05...4.75

    /// Accepts "4.5" and "4,5". Returns the stored value (0.05 A steps), or nil if invalid.
    public static func parse(_ text: String, in range: ClosedRange<Double>) -> UInt8? {
        let clean = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard let value = Double(clean), range.contains(value) else { return nil }
        return UInt8((value * 20).rounded())
    }
}
