import Foundation
import XCTest
@testable import TabataTimer

final class DurationInputTests: XCTestCase {
    private let de = Locale(identifier: "de_DE")
    private let en = Locale(identifier: "en_US")

    func testRoundedDisplayNeverChangesOriginalOnRepeatedSwitches() {
        var input = DurationInput(seconds: 20, locale: de)
        for _ in 0..<4 {
            input.select(.minutes)
            XCTAssertEqual(input.text, "0,33")
            XCTAssertEqual(input.seconds, 20)
            input.select(.seconds)
            XCTAssertEqual(input.text, "20")
            XCTAssertEqual(input.seconds, 20)
        }
        input.select(.minutes)
        input.edit("0,33") // A binding write of the existing display is not a user change.
        XCTAssertEqual(input.seconds, 20)
    }

    func testLocaleConversionAndManualChanges() {
        for (locale, decimal) in [(de, "1,5"), (en, "1.5")] {
            var input = DurationInput(seconds: 60, locale: locale)
            input.select(.minutes)
            XCTAssertEqual(input.text, "1")
            input.edit(decimal)
            XCTAssertEqual(input.seconds, 90)
            input.select(.seconds)
            XCTAssertEqual(input.text, "90")
            input.select(.minutes)
            XCTAssertEqual(input.text, decimal)
            input.edit(locale.identifier == "de_DE" ? "0,32" : "0.32")
            XCTAssertEqual(input.seconds, 19)
            input.select(.seconds)
            XCTAssertEqual(input.text, "19")
        }
    }

    func testInvalidInputStaysInvalidAcrossUnitSwitches() {
        for value in ["", "0", "-1", "abc", "1,", "1.5", "99999999999999999999999999999999999999999999"] {
            var input = DurationInput(seconds: 20, locale: de)
            input.select(.minutes)
            input.edit(value)
            XCTAssertNil(input.seconds, "Unexpectedly accepted \(value)")
            input.select(.seconds)
            XCTAssertNil(input.seconds, "Switch accepted \(value)")
            XCTAssertEqual(input.text, value)
            input.select(.minutes)
            XCTAssertNil(input.seconds)
        }
    }

    func testSecondInputRejectsFractionsAndIntOverflow() {
        var input = DurationInput(seconds: 20, locale: en)
        input.edit("1.5")
        XCTAssertNil(input.seconds)
        input.edit(String(Int.max))
        XCTAssertEqual(input.seconds, Int.max)
        input.edit("9223372036854775808")
        XCTAssertNil(input.seconds)
    }

    func testRoundingOverflowAndIndependentInputs() {
        var work = DurationInput(seconds: 20, locale: en)
        var rest = DurationInput(seconds: 10, locale: en)
        work.select(.minutes)
        work.edit("0.025")
        XCTAssertEqual(work.seconds, 2)
        XCTAssertEqual(rest.seconds, 10)
        XCTAssertEqual(rest.text, "10")
        rest.edit("9223372036854775808")
        XCTAssertNil(rest.seconds)
        XCTAssertEqual(work.seconds, 2)
        work.edit("0.001")
        XCTAssertNil(work.seconds)
    }
}
