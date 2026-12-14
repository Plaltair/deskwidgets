import SwiftUI
import WidgetCore

/// What is inside a package and what it would do, as the install and export windows list it.
struct PackageContents: View {
    let review: PackageReview
    let widgetText: String

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Self.list(L("Opens"), review.opens)
            Self.list(L("Lists the folders"), review.folders)
            Self.list(L("Copies the files you drop into"), review.dropFolders)
            Self.list(L("Watches"), review.watches)
            Self.list(L("Pictures"), review.pictures)

            if !review.scripts.isEmpty {
                Text(L("Scripts")).font(.headline)
                ForEach(review.scripts) { script in
                    if let text = script.text {
                        source(script.path, text)
                    } else {
                        Self.warning(L("%@ is not text: it cannot be read before it runs.", script.path))
                    }
                }
            }
            source("widget.yaml", widgetText)
        }
    }

    static func warning(_ text: String) -> some View {
        Label(text, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
    }

    @ViewBuilder static func list(_ title: String, _ values: [String]) -> some View {
        if !values.isEmpty {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                ForEach(Array(values.enumerated()), id: \.offset) { _, value in
                    Text(verbatim: WidgetPackage.visible(value)).font(.system(.callout, design: .monospaced)).textSelection(.enabled)
                }
            }
        }
    }

    private func source(_ title: String, _ text: String) -> some View {
        DisclosureGroup {
            ScrollView([.horizontal, .vertical]) {
                Text(verbatim: WidgetPackage.visible(text))
                    .font(.system(size: 11, design: .monospaced))
                    .textSelection(.enabled)
                    .fixedSize()
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: 180)
            .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 6))
        } label: {
            Text(verbatim: title).font(.system(.callout, design: .monospaced))
        }
    }
}
