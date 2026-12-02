import Foundation
import Testing
@testable import Sweatbook

struct NumberEntryTests {
    private let english = NumberEntry.weight(unit: .kilograms, locale: Locale(identifier: "en_US"))
    private let german = NumberEntry.weight(unit: .kilograms, locale: Locale(identifier: "de_DE"))

    // MARK: Decimal

    @Test func weightStartsFromTheShownNumberWithoutGrouping() {
        #expect(english.text(for: 92.5) == "92.5")
        #expect(english.text(for: 1_000) == "1000")
        #expect(german.text(for: 92.5) == "92,5")
    }

    @Test func weightKeepsOnlyWhatTheAppCanShow() {
        #expect(english.sanitized("92.55") == "92.5", "One decimal place")
        #expect(english.sanitized("1.2.3") == "1.2", "One separator")
        #expect(english.sanitized("123456") == "1234", "Four whole digits")
        #expect(english.sanitized("075") == "75")
        #expect(english.sanitized(".5") == "0.5")
        #expect(english.sanitized("9 2 kg") == "92")
        #expect(english.sanitized("٩٢") == "92", "Another script's digits count")
        #expect(german.sanitized("92.5") == "92,5", "A pasted dot becomes the locale's separator")
    }

    @Test func weightReadsTheTypedNumber() {
        #expect(english.value(from: "") == nil)
        #expect(english.value(from: "0") == 0)
        #expect(english.value(from: "92.") == 92)
        #expect(german.value(from: "92,5") == 92.5)
    }

    @Test func distanceKeepsTwoDecimals() {
        let distance = NumberEntry.distance(unit: .pounds, locale: Locale(identifier: "en_US"))
        #expect(distance.sanitized("3.105") == "3.10")
        #expect(distance.value(from: "3.1") == 3.1)
        #expect(distance.range.contains(0) == false, "A distance target needs some distance")
    }

    // MARK: Whole

    @Test func wholeNumbersTakeDigitsOnly() {
        #expect(NumberEntry.reps.sanitized("12.5") == "125")
        #expect(NumberEntry.reps.sanitized("1234") == "123")
        #expect(NumberEntry.reps.sanitized("007") == "7")
        #expect(NumberEntry.reps.sanitized("0") == "0")
        #expect(NumberEntry.sets.text(for: 4) == "4")
        #expect(NumberEntry.sets.value(from: "") == nil)
        #expect(NumberEntry.sets.range.contains(Double(SetPlan.maxSets + 1)) == false)
    }

    // MARK: Duration

    @Test func durationFillsFromTheRight() {
        let time = NumberEntry.time
        #expect(time.sanitized("5") == "0:05")
        #expect(time.sanitized("45") == "0:45")
        #expect(time.sanitized("0:453") == "4:53", "Typing at the end shifts the digits left")
        #expect(time.sanitized("4500") == "45:00")
        #expect(time.sanitized("13005") == "1:30:05")
        #expect(time.sanitized("1234567") == "12:34:56", "Six digits at most")
        #expect(time.sanitized("0:0") == "", "Deleting the last digit empties the field")
        #expect(time.sanitized("0") == "0:00", "A typed 0 reads as zero")
        #expect(time.sanitized("0:000") == "0:00", "More zeros stay zero")
    }

    @Test func durationStartsFromTheCurrentTime() {
        #expect(NumberEntry.time.text(for: 1_800) == "30:00")
        #expect(NumberEntry.time.text(for: 45) == "0:45")
        #expect(NumberEntry.time.text(for: 5_405) == "1:30:05")
        #expect(NumberEntry.time.text(for: 0) == "")
    }

    @Test func durationReadsSeconds() {
        let time = NumberEntry.time
        #expect(time.value(from: "") == nil)
        #expect(time.value(from: "45:00") == 2_700)
        #expect(time.value(from: "1:30:05") == 5_405)
        #expect(time.value(from: "0:90") == 90, "Seconds above 59 carry over, as on a timer")
    }

    @Test func restStaysInTheSessionRange() {
        #expect(NumberEntry.rest.range.contains(0), "Rest can be set back to No rest")
        #expect(NumberEntry.rest.value(from: "0:00") == 0)
        #expect(NumberEntry.rest.range.contains(600))
        #expect(NumberEntry.rest.range.contains(601) == false)
    }
}
