import AppKit
import ArchivesCore
import SwiftUI
import UniformTypeIdentifiers

enum Types {
    static let exts = ["zip", "rar", "7z", "tar", "gz", "tgz", "bz2", "tbz2", "xz", "txz", "zst", "lz", "lzma", "cab", "cpio", "xar"]
    static var identifiers: [String] {
        Array(Set(exts.compactMap { UTType(filenameExtension: $0)?.identifier }.filter { !$0.hasPrefix("dyn.") })).sorted()
    }
}

struct SettingsView: View {
    @AppStorage("trashAfter") private var trashAfter = false
    @AppStorage("simplifyName") private var simplify = true
    @AppStorage("maxNameLength") private var maxLen = 40
    @AppStorage("flattenSingleRoot") private var flatten = true
    @AppStorage("revealAfter") private var reveal = false
    @AppStorage("defaultFormat") private var format = "zip"
    @AppStorage("compressionLevel") private var level = 5
    @AppStorage("autoUpdate") private var autoUpdate = true
    @AppStorage(I18n.prefKey) private var appLang = "auto"
    @State private var defaultsMessage = ""

    private func card<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: Socle.M.space3) {
            Text(title).socle(Socle.T.title).foregroundStyle(Socle.C.textStrong)
            content()
        }
        .padding(Socle.M.space6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .background(Socle.C.surface, in: RoundedRectangle(cornerRadius: Socle.M.radiusLg))
    }

    @ViewBuilder private func toggle(_ text: String, _ binding: Binding<Bool>, hint: String? = nil, switchStyle: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            if switchStyle {
                Toggle(isOn: binding) { Text(text).socle(Socle.T.body).foregroundStyle(Socle.C.text) }.toggleStyle(.switch)
            } else {
                Toggle(isOn: binding) { Text(text).socle(Socle.T.body).foregroundStyle(Socle.C.text) }.toggleStyle(.checkbox)
            }
            if let hint { Text(hint).socle(Socle.T.meta).foregroundStyle(Socle.C.textMuted).padding(.leading, 20) }
        }
    }

    /// Applique le réglage de langue tout de suite (avant le re-rendu), puis au cas où la valeur change ailleurs.
    private func setLang(_ value: String) { appLang = value; I18n.set(value) }

    private var languageCard: some View {
        card(L("Langue")) {
            toggle(L("Suivre la langue du système"),
                   Binding(get: { appLang == "auto" }, set: { setLang($0 ? "auto" : I18n.lang) }), switchStyle: true)
            if appLang == "auto" {
                Text(L("L'interface suit la langue du Mac.")).socle(Socle.T.meta).foregroundStyle(Socle.C.textMuted).padding(.leading, 20)
            } else {
                HStack {
                    Text(L("Choisir la langue de l'interface")).socle(Socle.T.body).foregroundStyle(Socle.C.text)
                    Picker("", selection: Binding(get: { appLang }, set: setLang)) {
                        ForEach(I18n.langs, id: \.self) { Text(I18n.displayNames[$0] ?? $0).tag($0) }
                    }
                    .labelsHidden().fixedSize()
                }
            }
        }
    }

    var body: some View {
        VStack(spacing: Socle.M.space4) {
            HStack {
                Text(branded: "ARCHiVES").socle(Socle.T.display).foregroundStyle(Socle.C.textStrong)
                Spacer()
            }
            HStack(alignment: .top, spacing: Socle.M.space4) {
                VStack(spacing: Socle.M.space4) {
                    card(L("Extraction")) {
                        toggle(L("Mettre l'archive à la corbeille après l'extraction"), $trashAfter)
                        toggle(L("Simplifier le nom du dossier"), $simplify, hint: L("Retire les étiquettes [..], les identifiants numériques de fin et les _ . superflus."))
                        if simplify {
                            HStack {
                                Text(L("Longueur maximale du nom : {n} caractères", ["n": maxLen])).socle(Socle.T.body).foregroundStyle(Socle.C.text)
                                Slider(value: Binding(get: { Double(maxLen) }, set: { maxLen = Int($0) }), in: 15...80, step: 5).frame(width: 120)
                            }.padding(.leading, 20)
                        }
                        toggle(L("Ne pas doubler le dossier si l'archive n'en contient qu'un"), $flatten)
                        toggle(L("Afficher le dossier dans le Finder après l'extraction"), $reveal)
                    }
                    card(L("Intégration au Finder")) {
                        Text(L("Double-clic : définissez ARCHiVES comme application par défaut pour les archives.")).socle(Socle.T.body).foregroundStyle(Socle.C.text)
                        HStack(spacing: Socle.M.space3) {
                            Button(L("DÉFINIR PAR DÉFAUT")) { defaultsMessage = setDefaultHandler() }.buttonStyle(SocleButtonStyle(.primary)).fixedSize()
                            if !defaultsMessage.isEmpty { Text(defaultsMessage).socle(Socle.T.meta).foregroundStyle(Socle.C.success) }
                        }
                        Text(L("Clic droit sur un ou plusieurs fichiers, menu Services : « Extraire ARCHiVE », « Créer une ARCHiVE ». S'ils manquent, activez-les dans Réglages Système › Clavier › Raccourcis clavier › Services."))
                            .socle(Socle.T.meta).foregroundStyle(Socle.C.textMuted)
                    }
                }
                .frame(maxHeight: .infinity, alignment: .top)
                VStack(spacing: Socle.M.space4) {
                    languageCard
                    card(L("Compression")) {
                        HStack {
                            Text(L("Format par défaut")).socle(Socle.T.body).foregroundStyle(Socle.C.text)
                            SocleSegmented(options: ArchiveFormat.allCases.map(\.rawValue), selection: format, label: { $0.uppercased() }, onSelect: { format = $0 })
                                .fixedSize()
                        }
                        Text(L("Niveau de compression")).socle(Socle.T.body).foregroundStyle(Socle.C.text)
                        SocleSegmented(options: [0, 1, 5, 9], selection: level, label: { [0: L("Aucune"), 1: L("Rapide"), 5: L("Normale"), 9: L("Maximale")][$0] ?? "" }, onSelect: { level = $0 })
                        Text(L("Plus la compression est forte, plus l'archive est petite et lente à créer.")).socle(Socle.T.meta).foregroundStyle(Socle.C.textMuted)
                    }
                    card(L("Mises à jour")) {
                        toggle(L("Installer automatiquement les mises à jour"), $autoUpdate)
                        Button(L("RECHERCHER MAINTENANT")) { UpdateEngine.shared.checkNow() }.buttonStyle(SocleButtonStyle(.secondary)).fixedSize()
                    }
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(Socle.M.space6)
        .frame(width: 860)
        .fixedSize(horizontal: false, vertical: true)
        .background(Socle.C.bg)
        .onChange(of: appLang) { _, new in I18n.set(new) }
    }

    @MainActor private func setDefaultHandler() -> String {
        let id = Bundle.main.bundleIdentifier ?? "fr.stephan.archives"
        var n = 0
        for t in Types.identifiers where LSSetDefaultRoleHandlerForContentType(t as CFString, .all, id as CFString) == noErr { n += 1 }
        return L("ARCHiVES est maintenant l'application par défaut de {n} formats.", ["n": n])
    }
}
