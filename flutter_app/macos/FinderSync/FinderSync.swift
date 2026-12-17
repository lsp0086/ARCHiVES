// ARCHiVES — extension Finder Sync (menu contextuel du Finder).
//
// C'est le mécanisme utilisé par RClick / WPS : l'extension apparaît
// directement dans le clic droit du Finder (pas dans un sous-menu « Services »),
// avec une icône. L'extension est en bac à sable : elle ne travaille pas sur les
// fichiers elle-même, elle ouvre simplement une URL `archives://…` que
// l'application principale transforme en demande d'extraction / création.

import Cocoa
import FinderSync

final class FinderSync: FIFinderSync {
  private let appBundleId = "fr.stephan.archivesDesktop"
  private let scheme = "archives"

  override init() {
    super.init()
    // Le menu doit être proposé partout (pas seulement dans un dossier surveillé).
    FIFinderSyncController.default().directoryURLs = [URL(fileURLWithPath: "/")]
  }

  // MARK: - Menu

  override func menu(for menuKind: FIMenuKind) -> NSMenu {
    let controller = FIFinderSyncController.default()
    let items = controller.selectedItemURLs() ?? []
    let files = items.filter { $0.path != "/" }
    guard !files.isEmpty else { return NSMenu(title: "") }

    let archives = Set(["zip", "rar", "7z", "tar", "gz", "tgz", "bz2", "tbz2",
                        "xz", "txz", "zst", "lz", "lzma", "cab", "cpio", "xar"])
    let allArchives = files.allSatisfy { archives.contains($0.pathExtension.lowercased()) }

    let menu = NSMenu(title: "ARCHiVES")

    // 1. Extraction : uniquement si la sélection est faite d'archives.
    if allArchives {
      let extract = item(localization("Extract with ARCHiVES", "用 ARCHiVES 解压", "Extraire avec ARCHiVES"), #selector(extractHere(_:)), "archivebox")
      menu.addItem(extract)
      menu.addItem(.separator())
    }

    // 2. Création d'archive à partir de la sélection (fichiers ou dossier).
    let create = NSMenuItem(title: localization("Create with ARCHiVES", "用 ARCHiVES 创建压缩包", "Créer avec ARCHiVES"), action: nil, keyEquivalent: "")
    create.image = symbol("archivebox.fill")
    let createMenu = NSMenu(title: "")
    createMenu.addItem(item(localization("Create an ARCHiVE", "创建 ARCHiVE", "Créer une ARCHiVE"), #selector(create(_:)), "doc.badge.plus"))
    createMenu.addItem(item(localization("Create a protected ARCHiVE…", "创建加密 ARCHiVE…", "Créer une ARCHiVE protégée…"), #selector(createProtected(_:)), "lock.doc"))
    create.submenu = createMenu
    menu.addItem(create)

    // 3. Ouverture dans l'application (équivalent « Ouvrir avec »).
    let open = item(localization("Open in ARCHiVES", "在 ARCHiVES 中打开", "Ouvrir dans ARCHiVES"), #selector(openInApp(_:)), "arrow.up.forward.app")
    menu.addItem(open)

    // 4. Réglages de l'extension (l'utilisateur peut la désactiver dans Réglages).
    menu.addItem(.separator())
    let more = NSMenuItem(title: localization("More", "更多", "Plus"), action: nil, keyEquivalent: "")
    more.image = symbol("ellipsis.circle")
    let moreMenu = NSMenu(title: "")
    moreMenu.addItem(item(localization("ARCHiVES settings…", "ARCHiVES 设置…", "Réglages ARCHiVES…"), #selector(openSettings(_:)), "gearshape"))
    more.submenu = moreMenu
    menu.addItem(more)

    return menu
  }

  // MARK: - Actions

  @objc private func extractHere(_ sender: AnyObject) { send("extract") }
  @objc private func create(_ sender: AnyObject) { send("create") }
  @objc private func createProtected(_ sender: AnyObject) { send("createProtected") }
  @objc private func openInApp(_ sender: AnyObject) { send("show") }

  @objc private func openSettings(_ sender: AnyObject) {
    // Ouvre simplement l'application : l'onglet Réglages y mène.
    if let url = URL(string: "\(scheme)://settings") {
      NSWorkspace.shared.open(url)
    }
  }

  /// Passe la demande à l'application via une URL (autorisé en bac à sable).
  private func send(_ action: String) {
    let urls = FIFinderSyncController.default().selectedItemURLs() ?? []
    guard !urls.isEmpty else { return }
    let joined = urls.map(\.path).joined(separator: "\n")
    guard let encoded = joined.addingPercentEncoding(withAllowedCharacters: .alphanumerics),
          let url = URL(string: "\(scheme)://\(action)?paths=\(encoded)") else { return }
    NSWorkspace.shared.open(url)
  }

  // MARK: - Aides

  private func item(_ title: String, _ action: Selector, _ icon: String) -> NSMenuItem {
    let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
    item.target = self
    item.image = symbol(icon)
    return item
  }

  private func symbol(_ name: String) -> NSImage? {
    if #available(macOS 11.0, *) {
      return NSImage(systemSymbolName: name, accessibilityDescription: nil)
    }
    return nil
  }

  /// Titre dans la langue du système, repli sur le français puis l'anglais.
  private func localization(_ english: String, _ chinese: String, _ french: String) -> String {
    let code = Locale.preferredLanguages.first?.lowercased() ?? "en"
    if code.hasPrefix("zh") { return chinese }
    if code.hasPrefix("fr") { return french }
    return english
  }

}
