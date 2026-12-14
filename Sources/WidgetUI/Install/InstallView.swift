import SwiftUI
import WidgetCore

/// What a package holds and would do, before the user installs it.
struct InstallView: View {
    @ObservedObject var model: InstallModel
    let onInstall: () -> Void
    let onClose: () -> Void
    @State private var showsDetails = false

    private var review: PackageReview { model.review }
    private var manifest: PackageManifest { model.package.manifest }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            Label(L("Its scripts run with your permissions, like any program. Install it only if you trust who made it."),
                  systemImage: "exclamationmark.shield")
                .font(.callout.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
            // What should give pause is said without being asked for.
            if review.hasConsole {
                PackageContents.warning(L("It has a console: what is typed in it runs in a shell with your permissions."))
            }
            ForEach(Array(review.warnings.enumerated()), id: \.offset) { _, found in
                PackageContents.warning(found.description)
            }
            if model.plan.name != model.package.definition.name {
                Label(L("That name is taken: it is installed as “%@”.", model.plan.name), systemImage: "info.circle")
            }
            Button {
                showsDetails.toggle()
            } label: {
                Label(showsDetails ? L("Hide Details") : L("Show Details"),
                      systemImage: showsDetails ? "chevron.down" : "chevron.right")
            }
            .buttonStyle(.link)
            if showsDetails {
                ScrollView {
                    PackageContents(review: review, widgetText: model.plan.widgetText)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(height: 300)
                .background(.quaternary.opacity(0.3), in: RoundedRectangle(cornerRadius: 8))
            }
            if let message = model.errorMessage {
                Text(message).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Spacer()
                Button(L("Cancel"), action: onClose).keyboardShortcut(.cancelAction)
                Button(L("Install"), action: onInstall)
            }
        }
        .padding(16)
        .frame(width: 480)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(model.package.definition.name).font(.title2.bold())
            if let description = manifest.description { Text(description) }
            if let author = manifest.author {
                Text(L("Author, as the package says: %@", author)).foregroundStyle(.secondary)
            }
            if let version = manifest.requires {
                Text(L("Needs DeskWidgets %@ or later", version)).foregroundStyle(.secondary)
            }
        }
        .textSelection(.enabled)
    }
}
