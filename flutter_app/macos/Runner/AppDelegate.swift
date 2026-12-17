import Cocoa
import CoreServices
import FlutterMacOS
import UniformTypeIdentifiers

@main
class AppDelegate: FlutterAppDelegate {
  override func applicationDidFinishLaunching(_ notification: Notification) {
    super.applicationDidFinishLaunching(notification)
    // Services du Finder (clic droit › Services / Actions rapides).
    NSApp.servicesProvider = self
    NSUpdateDynamicServices()
  }

  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return true
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }

  /// Double-clic, « Ouvrir avec », dépôt sur l'icône du Dock : le système nous
  /// envoie les fichiers ici (et non en argument de ligne de commande).
  override func application(_ application: NSApplication, open urls: [URL]) {
    let paths = urls.filter(\.isFileURL).map(\.path)
    guard !paths.isEmpty else { return }
    OpenBridge.shared.send(paths: paths, action: "auto")
    NSApp.activate(ignoringOtherApps: true)
  }

  override func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
    if !flag { sender.windows.first?.makeKeyAndOrderFront(nil) }
    return true
  }

  // MARK: - Services du Finder

  private func files(_ pboard: NSPasteboard) -> [String] {
    let urls = pboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL]
    return (urls ?? []).map(\.path)
  }

  @objc func extractService(_ pboard: NSPasteboard, userData: String, error: AutoreleasingUnsafeMutablePointer<NSString>) {
    OpenBridge.shared.send(paths: files(pboard), action: "extract")
  }

  @objc func createService(_ pboard: NSPasteboard, userData: String, error: AutoreleasingUnsafeMutablePointer<NSString>) {
    OpenBridge.shared.send(paths: files(pboard), action: "create")
  }

  @objc func createProtectedService(_ pboard: NSPasteboard, userData: String, error: AutoreleasingUnsafeMutablePointer<NSString>) {
    OpenBridge.shared.send(paths: files(pboard), action: "createProtected")
  }
}

/// Passerelle AppKit → Flutter pour les demandes venues de l'extérieur
/// (fichiers ouverts, Services). Met en file tant que l'interface n'est pas prête :
/// un Service peut lancer l'application avant que Dart n'écoute le canal.
final class OpenBridge {
  static let shared = OpenBridge()

  private var channel: FlutterMethodChannel?
  private var ready = false
  private var pending: [(paths: [String], action: String)] = []
  // Le système peut livrer un fichier par appel (ou rejouer l'événement) : on
  // regroupe tout ce qui arrive dans le même tour de boucle avant d'envoyer.
  private var incoming: [(paths: [String], action: String)] = []
  private var mergeScheduled = false

  private init() {}

  func attach(_ channel: FlutterMethodChannel) {
    self.channel = channel
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else {
        result(FlutterMethodNotImplemented)
        return
      }
      switch call.method {
      case "ready":
        self.ready = true
        self.flush()
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  /// action : "auto" (l'interface tranche), "extract", "create", "createProtected".
  func send(paths: [String], action: String) {
    let files = paths.filter { !$0.isEmpty }
    guard !files.isEmpty else { return }
    incoming.append((files, action))
    guard !mergeScheduled else { return }
    mergeScheduled = true
    DispatchQueue.main.async { [weak self] in self?.commit() }
  }

  private func commit() {
    mergeScheduled = false
    let items = incoming
    incoming.removeAll()
    var merged: [(paths: [String], action: String)] = []
    for item in items {
      if let index = merged.firstIndex(where: { $0.action == item.action }) {
        let known = Set(merged[index].paths)
        merged[index].paths.append(contentsOf: item.paths.filter { !known.contains($0) })
      } else {
        merged.append(item)
      }
    }
    for item in merged { enqueue(paths: item.paths, action: item.action) }
  }

  private func enqueue(paths: [String], action: String) {
    if ready {
      deliver(paths, action: action)
    } else {
      pending.append((paths, action))
    }
  }

  private func flush() {
    let items = pending
    pending.removeAll()
    for item in items { deliver(item.paths, action: item.action) }
  }

  private func deliver(_ paths: [String], action: String) {
    channel?.invokeMethod("open", arguments: ["paths": paths, "action": action])
  }
}

/// Réglages système vus depuis l'application : quel programme ouvre chaque type
/// d'archive, et de quoi changer ce choix. Équivalent du bouton « DÉFINIR PAR
/// DÉFAUT » de SettingsView.swift côté Swift.
final class SystemBridge {
  static let shared = SystemBridge()

  /// Mêmes extensions que CFBundleDocumentTypes (Info.plist).
  static let extensions = [
    "zip", "rar", "7z", "tar", "gz", "tgz", "bz2", "tbz2",
    "xz", "txz", "zst", "lz", "lzma", "cab", "cpio", "xar",
  ]

  private var channel: FlutterMethodChannel?

  private init() {}

  func attach(_ channel: FlutterMethodChannel) {
    self.channel = channel
    channel.setMethodCallHandler { [weak self] call, result in
      switch call.method {
      case "handlers":
        result(self?.handlers() ?? [])
      case "setDefault":
        self?.setDefault(result: result)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private func type(_ ext: String) -> UTType? {
    guard let type = UTType(filenameExtension: ext), !type.identifier.hasPrefix("dyn.") else { return nil }
    return type
  }

  /// État courant : pour chaque extension, programme associé et s'il s'agit de nous.
  private func handlers() -> [[String: Any]] {
    let me = Bundle.main.bundleIdentifier
    let workspace = NSWorkspace.shared
    var out: [[String: Any]] = []
    for ext in SystemBridge.extensions {
      guard let type = type(ext) else { continue }
      let url = workspace.urlForApplication(toOpen: type)
      let name = url.map { $0.deletingPathExtension().lastPathComponent } ?? ""
      // On compare les identifiants, pas les chemins : plusieurs copies du bundle
      // (dist/, /Applications/) partagent le même identifiant.
      let bundleId = url.flatMap { Bundle(url: $0)?.bundleIdentifier }
      let isSelf = bundleId != nil && bundleId == me
      out.append([
        "ext": ext,
        "uti": type.identifier,
        "app": name,
        "self": isSelf,
      ])
    }
    return out
  }

  /// Enregistre l'application comme gestionnaire par défaut de tous les formats.
  /// macOS 12+ : NSWorkspace ; avant : LaunchServices.
  private func setDefault(result: @escaping FlutterResult) {
    let app = Bundle.main.bundleURL
    let types = SystemBridge.extensions.compactMap { type($0) }
    guard !types.isEmpty else {
      result(0)
      return
    }
    if #available(macOS 12.0, *) {
      let workspace = NSWorkspace.shared
      let group = DispatchGroup()
      let lock = NSLock()
      var count = 0
      for type in types {
        group.enter()
        workspace.setDefaultApplication(at: app, toOpen: type) { error in
          if error == nil {
            lock.lock()
            count += 1
            lock.unlock()
          }
          group.leave()
        }
      }
      group.notify(queue: .main) { result(count) }
    } else {
      let id = Bundle.main.bundleIdentifier ?? "fr.stephan.archives"
      var count = 0
      for type in types where LSSetDefaultRoleHandlerForContentType(type.identifier as CFString, .all, id as CFString) == noErr {
        count += 1
      }
      result(count)
    }
  }
}

