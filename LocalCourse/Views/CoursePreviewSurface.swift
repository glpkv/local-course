import SwiftUI

struct CoursePreviewSurface: View {
    let course: Course
    @ObservedObject var runtime: SCORMRuntimeController
    let reloadToken: UUID
    let previewMode: CoursePreviewMode
    let browserProfile: BrowserProfile

    var body: some View {
        Group {
            if let viewportSize = previewMode.viewportSize {
                devicePreview(viewportSize)
            } else {
                courseWebView
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(Color.secondary.opacity(0.08))
    }

    private var courseWebView: some View {
        CourseWebView(
            course: course,
            runtime: runtime,
            reloadToken: reloadToken,
            browserProfile: browserProfile
        )
            .background(Color.white)
    }

    private func devicePreview(_ viewportSize: CGSize) -> some View {
        GeometryReader { proxy in
            let horizontalInset: CGFloat = 24
            let verticalInset: CGFloat = 18
            let labelHeight: CGFloat = 24
            let availableWidth = max(1, proxy.size.width - horizontalInset * 2)
            let availableHeight = max(1, proxy.size.height - verticalInset * 2 - labelHeight)
            let scale = max(
                0.05,
                min(availableWidth / viewportSize.width, availableHeight / viewportSize.height)
            )

            VStack(spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: previewMode.systemImage)
                    Text(previewMode.title)
                    if let description = previewMode.viewportDescription {
                        Text(description)
                            .monospacedDigit()
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(height: labelHeight)

                courseWebView
                    .frame(width: viewportSize.width, height: viewportSize.height)
                    .clipShape(
                        RoundedRectangle(
                            cornerRadius: previewMode.cornerRadius,
                            style: .continuous
                        )
                    )
                    .overlay {
                        RoundedRectangle(
                            cornerRadius: previewMode.cornerRadius,
                            style: .continuous
                        )
                        .strokeBorder(Color.primary.opacity(0.28), lineWidth: 1)
                    }
                    .scaleEffect(scale)
                    .frame(
                        width: viewportSize.width * scale,
                        height: viewportSize.height * scale
                    )
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, horizontalInset)
            .padding(.vertical, verticalInset)
        }
    }
}
