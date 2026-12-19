import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)

    let versionChannel = FlutterMethodChannel(
      name: "ru.poluchka.poluchkaApp/version",
      binaryMessenger: flutterViewController.engine.binaryMessenger
    )
    versionChannel.setMethodCallHandler { call, result in
      guard call.method == "version" else {
        result(FlutterMethodNotImplemented)
        return
      }
      result(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString"))
    }

    super.awakeFromNib()
  }
}
