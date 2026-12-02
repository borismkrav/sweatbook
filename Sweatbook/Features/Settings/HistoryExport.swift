import CoreTransferable
import Foundation
import SwiftData
import UniformTypeIdentifiers

/// Every logged set as CSV, for "Export history". Built when the share sheet asks for it, not
/// when Settings draws.
nonisolated struct HistoryExport: Transferable {
    let container: ModelContainer
    let unit: WeightUnit

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .commaSeparatedText) { export in
            let csv = await MainActor.run { export.csv() }
            let url = URL.temporaryDirectory.appending(path: "Sweatbook history.csv")
            try Data(csv.utf8).write(to: url, options: .atomic)
            return SentTransferredFile(url)
        }
    }

    @MainActor
    func csv() -> String {
        let sessions = (try? container.mainContext.fetch(
            FetchDescriptor<WorkoutSession>(sortBy: [SortDescriptor(\.startedAt)])
        )) ?? []
        return Self.csv(sessions: sessions, unit: unit)
    }

    @MainActor
    static func csv(sessions: [WorkoutSession], unit: WeightUnit) -> String {
        var rows = [["Date", "Workout", "Exercise", "Set", "Weight (\(unit.symbol))", "Reps", "Seconds",
                     "Distance (\(unit.distanceSymbol))"]]
        for session in sessions where session.isFinished {
            let date = session.startedAt.formatted(.iso8601.year().month().day())
            let sets = session.sets.sorted {
                ($0.entry?.position ?? 0, $0.index) < ($1.entry?.position ?? 0, $1.index)
            }
            for set in sets {
                rows.append([
                    date,
                    session.workout?.name ?? "",
                    set.entry?.name ?? "",
                    String(set.index + 1),
                    set.weightKilograms.map { Format.weightNumber(kilograms: $0, unit: unit) } ?? "",
                    set.reps.map(String.init) ?? "",
                    set.seconds.map(String.init) ?? "",
                    set.meters.map { unit.displayDistance(fromMeters: $0).formatted(.number.grouping(.never)) } ?? "",
                ])
            }
        }
        return rows.map { $0.map(escape).joined(separator: ",") }.joined(separator: "\n")
    }

    private static func escape(_ field: String) -> String {
        guard field.contains(where: { [",", "\"", "\n"].contains($0) }) else { return field }
        return "\"\(field.replacing("\"", with: "\"\""))\""
    }
}
