import SwiftData
import SwiftUI
import UIKit

/// An exercise's picture, leading its row like artwork in a system list (DESIGN.md §7).
///
/// A built-in exercise's own photo lives in the asset catalog as `Exercises/<exercise key>`
/// and wins as soon as it is added; until then, its muscle group's body map stands in. An
/// exercise without a muscle group shows the Exercises dumbbell.
struct ExerciseThumbnail: View {
    let exercise: Exercise?
    /// The drawn side, when the caller also needs it (e.g. to inset row separators to the text).
    /// Nil scales the standard size with Dynamic Type.
    var length: CGFloat?

    @ScaledMetric(relativeTo: .body) private var scaledLength = SBSize.Thumbnail.row

    var body: some View {
        let side = length ?? Self.length(scaled: scaledLength)
        artwork
            .frame(width: side, height: side)
            .background(SBColor.bg)
            .clipShape(RoundedRectangle(cornerRadius: SBRadius.box))
            .accessibilityHidden(true)
    }

    @ViewBuilder private var artwork: some View {
        if let photo = exercise?.bundledPhoto {
            Image(uiImage: photo)
                .resizable()
                .scaledToFill()
        } else if let group = exercise?.muscleGroup?.pictureGroup {
            SBMuscleMap(group: group)
                .padding(SBSpace.s4)
        } else {
            SBIconView(.exercises, color: SBColor.textMuted)
        }
    }

    /// The thumbnail side for a Dynamic Type–scaled size: it grows with text, up to the largest
    /// size that still fits a standard large row.
    static func length(scaled: CGFloat) -> CGFloat {
        min(scaled, SBSize.Thumbnail.rowMax)
    }
}

// MARK: - Picture sources

extension Exercise {
    /// The built-in exercise's own photo, once one has been added to the asset catalog.
    /// Custom exercises have generated keys, so they are never looked up.
    var bundledPhoto: UIImage? {
        isCustom ? nil : UIImage(named: "Exercises/\(key)")
    }
}

extension MuscleGroup {
    /// The body map that pictures this group, matched by its seeded key.
    var pictureGroup: SBMuscleGroup? { SBMuscleGroup(rawValue: key) }
}

#if DEBUG
#Preview("Thumbnails") {
    @Previewable @Query(sort: \Exercise.name) var exercises: [Exercise]
    ScrollView {
        LazyVStack(alignment: .leading, spacing: SBSpace.s12) {
            ExerciseThumbnail(exercise: nil)
            ForEach(exercises.prefix(20)) { exercise in
                HStack(spacing: SBLayout.iconGap) {
                    ExerciseThumbnail(exercise: exercise)
                    Text(exercise.name).sbText(.bodyLarge)
                }
            }
        }
        .padding(SBLayout.sideMargin)
    }
    .background(SBColor.surface)
    .modelContainer(SampleData.previewContainer())
}

#Preview("Thumbnails · largest text") {
    @Previewable @Query(sort: \Exercise.name) var exercises: [Exercise]
    VStack(alignment: .leading, spacing: SBSpace.s12) {
        ForEach(exercises.prefix(4)) { exercise in
            HStack(spacing: SBLayout.iconGap) {
                ExerciseThumbnail(exercise: exercise)
                Text(exercise.name).sbText(.bodyLarge)
            }
        }
    }
    .padding(SBLayout.sideMargin)
    .background(SBColor.surface)
    .modelContainer(SampleData.previewContainer())
    .dynamicTypeSize(.accessibility5)
}
#endif
