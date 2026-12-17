import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)

    // Canal des demandes externes : fichiers ouverts (double-clic, « Ouvrir avec »)
    // et Services du Finder. Doit rester aligné sur lib/services/native_open.dart.
    let channel = FlutterMethodChannel(
      name: "fr.stephan.archives/open",
      binaryMessenger: flutterViewController.engine.binaryMessenger)
    OpenBridge.shared.attach(channel)

    // Canal système : application par défaut des archives (réglages › Intégration).
    // Doit rester aligné sur lib/services/system_integration.dart.
    let system = FlutterMethodChannel(
      name: "fr.stephan.archives/system",
      binaryMessenger: flutterViewController.engine.binaryMessenger)
    SystemBridge.shared.attach(system)

    super.awakeFromNib()
  }
}
