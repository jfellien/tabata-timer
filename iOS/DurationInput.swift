import Foundation

/// Editor-only state. The formatted text is not the source of truth until edited.
struct DurationInput {
    enum Unit: String, CaseIterable {
        case seconds, minutes

        var title: String { self == .seconds ? "Sekunden" : "Minuten" }
    }

    private(set) var unit: Unit = .seconds
    private(set) var text: String
    private(set) var seconds: Int?
    private var locale: Locale

    init(seconds: Int, locale: Locale = .current) {
        self.seconds = seconds > 0 ? seconds : nil
        self.text = String(seconds)
        self.locale = locale
    }

    mutating func setLocale(_ locale: Locale) {
        self.locale = locale
        if let seconds { text = format(seconds) }
    }

    mutating func select(_ unit: Unit) {
        guard unit != self.unit else { return }
        self.unit = unit
        // Preserve invalid text and invalidity rather than resurrecting an old value.
        if let seconds { text = format(seconds) }
    }

    mutating func edit(_ text: String) {
        guard text != self.text else { return }
        self.text = text
        seconds = parse(text)
    }

    private func parse(_ text: String) -> Int? {
        let separator = locale.decimalSeparator ?? "."
        let parts = text.components(separatedBy: separator)
        guard parts.count <= (unit == .minutes ? 2 : 1),
              parts.allSatisfy({ !$0.isEmpty && $0.utf8.allSatisfy { (48...57).contains($0) } }),
              text.utf8.count <= 38 else { return nil }
        let normalized = parts.joined(separator: ".")
        let value = NSDecimalNumber(string: normalized, locale: Locale(identifier: "en_US_POSIX"))
        guard value != .notANumber, value.compare(NSDecimalNumber.zero) == .orderedDescending else { return nil }
        let scaled = unit == .minutes ? value.multiplying(by: NSDecimalNumber(value: 60)) : value
        guard scaled != .notANumber else { return nil }
        let rounding = NSDecimalNumberHandler(roundingMode: .plain, scale: 0, raiseOnExactness: false, raiseOnOverflow: false, raiseOnUnderflow: false, raiseOnDivideByZero: false)
        let rounded = scaled.rounding(accordingToBehavior: rounding)
        let maximum = NSDecimalNumber(string: String(Int.max))
        guard rounded != .notANumber, rounded.compare(NSDecimalNumber.zero) == .orderedDescending,
              rounded.compare(maximum) != .orderedDescending else { return nil }
        return Int(rounded.stringValue)
    }

    private func format(_ seconds: Int) -> String {
        guard unit == .minutes else { return String(seconds) }
        let formatter = NumberFormatter()
        formatter.locale = locale
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = false
        formatter.maximumFractionDigits = 2
        formatter.minimumFractionDigits = 0
        formatter.roundingMode = .halfUp
        return formatter.string(from: NSDecimalNumber(value: seconds).dividing(by: NSDecimalNumber(value: 60))) ?? ""
    }
}
