import SwiftUI
import UniformTypeIdentifiers
import UIKit
import HatcheryStore

/// Export and restore. A backup is one JSON file; exporting offers it as text to copy and
/// as a file to share, and restoring takes either.
struct BackupView: View {
    let kind: BackupSheet
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Group {
                switch kind {
                case .export: ExportPane()
                case .restore: RestorePane()
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(palette.surface)
            .navigationTitle(lang.t(kind == .export ? "backup.exportTitle" : "backup.restoreTitle"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(palette.surface, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(lang.t(kind == .export ? "common.done" : "common.cancel")) { dismiss() }
                }
            }
        }
        .presentationBackground(palette.surface)
    }
}

private struct ExportPane: View {
    @Environment(AppModel.self) private var model
    @Environment(\.world) private var world
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang
    @State private var text = ""
    @State private var file: URL?
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Hint(text: lang.t("backup.exportHint"))
            ScrollView {
                Text(text)
                    .font(palette.mono(12))
                    .foregroundStyle(palette.ink)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
            }
            .frame(maxHeight: 220)
            .background(palette.bg, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(palette.line, lineWidth: 1))
            HStack(spacing: 10) {
                Button {
                    UIPasteboard.general.string = text
                    copied = true
                } label: {
                    Label(copied ? lang.t("backup.copied") : lang.t("backup.copyText"), systemImage: "doc.on.doc")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(QuietButtonStyle())
                if let file {
                    ShareLink(item: file, subject: Text(lang.t("backup.shareTitle"))) {
                        Label(lang.t("backup.shareFile"), systemImage: "square.and.arrow.up").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(FilledButtonStyle())
                }
            }
        }
        .onAppear(perform: make)
    }

    private func make() {
        guard let data = model.backupData() else {
            text = lang.t("backup.exportFailed")
            return
        }
        text = String(decoding: data, as: UTF8.self)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("hatchery-backup-\(world.today).json")
        do {
            try data.write(to: url, options: .atomic)
            file = url
        } catch {
            file = nil
        }
    }
}

private struct RestorePane: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var status: String?
    @State private var choosing = false
    @State private var pending: Backup?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Hint(text: lang.t("backup.restoreHint"))
            TextEditor(text: $text)
                .font(palette.mono(14))
                .foregroundStyle(palette.ink)
                .scrollContentBackground(.hidden)
                .padding(6)
                .frame(height: 170)
                .background(palette.bg, in: RoundedRectangle(cornerRadius: 12))
                .overlay(alignment: .topLeading) {
                    if text.isEmpty {
                        Text(lang.t("backup.pastePlaceholder"))
                            .font(palette.mono(14))
                            .foregroundStyle(palette.muted)
                            .padding(14)
                            .allowsHitTesting(false)
                    }
                }
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(palette.line, lineWidth: 1))
            if let status {
                Text(status).font(palette.ui(12)).foregroundStyle(palette.danger)
            }
            HStack(spacing: 10) {
                Button { choosing = true } label: {
                    Label(lang.t("backup.chooseFile"), systemImage: "folder").frame(maxWidth: .infinity)
                }
                .buttonStyle(QuietButtonStyle())
                Button { read(Data(text.utf8)) } label: {
                    Text(lang.t("common.restore")).frame(maxWidth: .infinity)
                }
                .buttonStyle(FilledButtonStyle())
                .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .fileImporter(isPresented: $choosing, allowedContentTypes: [.json, .plainText, .text]) { result in
            guard case .success(let url) = result else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            if let data = try? Data(contentsOf: url) {
                text = String(decoding: data, as: UTF8.self)
                read(data)
            } else {
                status = lang.t("backup.invalidJson")
            }
        }
        .alert(lang.t("backup.restoreConfirm"),
               isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }),
               presenting: pending) { backup in
            Button(lang.t("common.restore"), role: .destructive) {
                if model.restore(backup) { dismiss() } else { status = lang.t("backup.restoreFailed") }
            }
            Button(lang.t("common.cancel"), role: .cancel) {}
        }
    }

    private func read(_ data: Data) {
        guard let backup = Backup.read(data) else {
            status = lang.t("backup.invalidJson")
            return
        }
        status = nil
        pending = backup
    }
}
