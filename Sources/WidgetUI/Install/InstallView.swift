import SwiftUI
import WidgetCore

/// What a package holds and would do, before the user installs it.
struct InstallView: View {
    @ObservedObject var model: InstallModel
    let onClose: () -> Void

    private var review: PackageReview { model.review }
    private var manifest: PackageManifest { model.package.manifest }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header.padding(16)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) { details }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Divider()
            footer.padding(12)
        }
        .frame(minWidth: 520, minHeight: 420)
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

    @ViewBuilder private var details: some View {
        Label(L("Its scripts run with your permissions, like any program. Install it only if you trust who made it."),
              systemImage: "exclamationmark.shield")
            .font(.callout.weight(.semibold))
        if review.hasConsole {
            warning(L("It has a console: what is typed in it runs in a shell with your permissions."))
        }
        ForEach(Array(review.warnings.enumerated()), id: \.offset) { _, found in
            warning(found.description)
        }
        if model.plan.name != model.package.definition.name {
            note(L("That name is taken: it is installed as “%@”.", model.plan.name))
        }
        ForEach(model.plan.renamed.sorted(by: { $0.key < $1.key }), id: \.key) { old, new in
            note(L("You already have a different %@: this one is saved as %@.", old, new))
        }
        ForEach(model.plan.kept, id: \.self) { path in
            warning(L("Your %@ is kept as it is, so the widget may not work as its author meant.", path))
        }

        list(L("Opens"), review.opens)
        list(L("Lists the folders"), review.folders)
        list(L("Copies the files you drop into"), review.dropFolders)
        list(L("Watches"), review.watches)
        list(L("Pictures"), review.pictures)

        if !review.scripts.isEmpty {
            Text(L("Scripts")).font(.headline)
            ForEach(review.scripts) { script in
                if let text = script.text {
                    source(script.path, text)
                } else {
                    warning(L("%@ is not text: it cannot be read before it runs.", script.path))
                }
            }
        }
        source("widget.yaml", model.plan.widgetText)
    }

    private var footer: some View {
        HStack {
            if let message = model.errorMessage {
                Text(message).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            } else if let name = model.installed {
                Text(model.isOn ? L("“%@” is on your desktop.", name) : L("Installed. It is off, under Not Used."))
            }
            Spacer()
            if model.installed == nil {
                Button(L("Cancel"), action: onClose).keyboardShortcut(.cancelAction)
                Button(L("Install")) { model.install() }
            } else {
                if !model.isOn { Button(L("Add to Desktop")) { model.addToDesktop() } }
                Button(L("Close"), action: onClose).keyboardShortcut(.cancelAction)
            }
        }
    }

    private func warning(_ text: String) -> some View {
        Label(text, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
    }

    private func note(_ text: String) -> some View {
        Label(text, systemImage: "info.circle")
    }

    @ViewBuilder private func list(_ title: String, _ values: [String]) -> some View {
        if !values.isEmpty {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                ForEach(Array(values.enumerated()), id: \.offset) { _, value in
                    Text(verbatim: value).font(.system(.callout, design: .monospaced)).textSelection(.enabled)
                }
            }
        }
    }

    private func source(_ title: String, _ text: String) -> some View {
        DisclosureGroup {
            ScrollView([.horizontal, .vertical]) {
                Text(verbatim: text)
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
