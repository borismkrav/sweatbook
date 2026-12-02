import Foundation
import SwiftData
import Testing
@testable import Sweatbook

@MainActor
struct BodyDetailsTests {
    private let english = Locale(identifier: "en_US")

    private func draft(_ unit: WeightUnit, age: Int? = nil, height: Double? = nil, weight: Double? = nil) -> BodyDetailsDraft {
        BodyDetailsDraft(unit: unit, ageYears: age, gender: nil, heightCentimeters: height, bodyWeightKilograms: weight,
                         locale: english)
    }

    // MARK: Showing

    @Test func opensInThePersonsUnits() {
        let imperial = draft(.pounds, age: 38, height: 180.34, weight: 83.9146)
        #expect(imperial.age == "38")
        #expect(imperial.height == "5")
        #expect(imperial.heightInches == "11")
        #expect(imperial.weight == "185")

        let metric = draft(.kilograms, height: 180.34, weight: 83.9146)
        #expect(metric.height == "180")
        #expect(metric.heightInches == "")
        #expect(metric.weight == "83.9")
    }

    @Test func emptyFieldsMeanNotGiven() {
        let empty = draft(.pounds)
        #expect(empty.ageYears == nil)
        #expect(empty.heightCentimeters == nil)
        #expect(empty.bodyWeightKilograms == nil)
        #expect(empty.problem == nil)
    }

    @Test func formatsHeightForCoach() {
        #expect(Format.height(centimeters: 180.34, unit: .pounds).contains("5"))
        #expect(Format.height(centimeters: 180.34, unit: .pounds).contains("11"))
        #expect(Format.height(centimeters: 180.34, unit: .kilograms).contains("180"))
        let sixFoot = BodyHeight.feetAndInches(centimeters: 182.8)
        #expect(sixFoot.feet == 6 && sixFoot.inches == 0, "Rounding up to 12 inches carries into feet")
    }

    // MARK: Typing

    @Test func keepsEachFieldToWhatItCanHold() {
        var imperial = draft(.pounds)
        imperial.age = "0381"
        imperial.height = "57"
        imperial.heightInches = "14"
        imperial.weight = "185.55"
        imperial.sanitize()
        #expect(imperial.age == "381")
        #expect(imperial.height == "5", "One digit of feet")
        #expect(imperial.heightInches == "1", "Inches stop at 11")
        #expect(imperial.weight == "185.5")

        var metric = draft(.kilograms)
        metric.height = "1805"
        metric.sanitize()
        #expect(metric.height == "180")
    }

    @Test func readsTypedValuesInStoredUnits() throws {
        var imperial = draft(.pounds)
        imperial.height = "5"
        imperial.heightInches = ""
        #expect(try #require(imperial.heightCentimeters) == BodyHeight.centimeters(feet: 5, inches: 0))
        imperial.height = ""
        imperial.heightInches = "70"
        imperial.sanitize()
        #expect(imperial.heightInches == "7")

        var metric = draft(.kilograms)
        metric.age = "34"
        metric.height = "168"
        metric.weight = "63.5"
        #expect(metric.ageYears == 34)
        #expect(metric.heightCentimeters == 168)
        #expect(metric.bodyWeightKilograms == 63.5)
    }

    @Test func implausibleValuesHoldSave() {
        var details = draft(.kilograms)
        details.age = "4"
        #expect(details.problem == .age)
        details.age = "40"
        details.height = "20"
        #expect(details.problem == .height)
        details.height = "180"
        details.weight = "5"
        #expect(details.problem == .weight)
        details.weight = "80"
        #expect(details.problem == nil)
    }

    // MARK: Saving

    @Test func savesOnlyTheFieldsThatChanged() {
        let profile = UserProfile()
        profile.unit = .kilograms
        profile.heightCentimeters = 180.34
        profile.bodyWeightKilograms = 83.9146
        let initial = profile.bodyDetailsDraft

        var edited = initial
        edited.age = "38"
        edited.gender = .male
        profile.apply(edited, openedWith: initial)

        #expect(profile.ageYears == 38)
        #expect(profile.gender == .male)
        #expect(profile.heightCentimeters == 180.34, "Untouched, so not rounded to the 180 the form showed")
        #expect(profile.bodyWeightKilograms == 83.9146)

        var cleared = profile.bodyDetailsDraft
        let reopened = cleared
        cleared.gender = nil
        cleared.weight = ""
        profile.apply(cleared, openedWith: reopened)
        #expect(profile.gender == nil)
        #expect(profile.genderRaw.isEmpty)
        #expect(profile.bodyWeightKilograms == nil)
    }

    // MARK: Migration

    @Test func profileKeepsItsDataWhenBodyDetailsArrive() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "Sweatbook.store")

        do {
            let schema = Schema(versionedSchema: SweatbookSchemaV4.self)
            let container = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: url))
            let profile = SweatbookSchemaV4.UserProfile()
            profile.name = "Sam"
            profile.goals = "Squat 120 kg by spring"
            profile.unitRaw = WeightUnit.kilograms.rawValue
            container.mainContext.insert(profile)
            try container.mainContext.save()
        }

        let schema = Schema(versionedSchema: SweatbookSchemaV7.self)
        let container = try ModelContainer(for: schema, migrationPlan: SweatbookMigrationPlan.self,
                                           configurations: ModelConfiguration(schema: schema, url: url))
        let profile = try #require(try container.mainContext.fetch(FetchDescriptor<UserProfile>()).first)
        #expect(profile.name == "Sam")
        #expect(profile.goals == "Squat 120 kg by spring")
        #expect(profile.unit == .kilograms)
        #expect(profile.ageYears == nil)
        #expect(profile.gender == nil)
        #expect(profile.heightCentimeters == nil)
        #expect(profile.bodyWeightKilograms == nil)
    }

    // MARK: Profile summary and goal suggestions

    @Test func summaryInvitesWhenTheProfileIsEmpty() {
        let profile = UserProfile()
        #expect(profile.profileSummary == "Add goals and body details")
    }

    @Test func summaryCountsGoalsAndDetails() {
        let profile = UserProfile()
        profile.goals = "  Build strength "
        profile.ageYears = 38
        profile.gender = .male
        profile.heightCentimeters = 180
        #expect(profile.bodyDetailCount == 3)
        #expect(profile.profileSummary == "Goals set · 3 of 4 details")

        profile.bodyWeightKilograms = 84
        #expect(profile.profileSummary == "Goals set · Details complete")

        profile.goals = " "
        #expect(profile.profileSummary == "No goals yet · Details complete")
    }

    @Test func suggestionsJoinOntoTheirOwnLine() {
        #expect(GoalSuggestion.adding("Build strength", to: "") == "Build strength")
        #expect(GoalSuggestion.adding("Build strength", to: "Run a 5K\n") == "Run a 5K\nBuild strength")
    }

    @Test func usedSuggestionsDisappear() {
        let goals = GoalSuggestion.adding("Build strength", to: "")
        #expect(!GoalSuggestion.remaining(for: goals).contains("Build strength"))
        #expect(GoalSuggestion.remaining(for: "").count == GoalSuggestion.all.count)
    }
}
