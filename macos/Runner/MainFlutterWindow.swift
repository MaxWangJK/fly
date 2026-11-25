import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow, NSWindowDelegate {
  private var lifecycle: FlutterMethodChannel?
  private var closeApproved = false
  private var preparingClose = false

  func prepareShutdown(_ completion: @escaping (Bool) -> Void) {
    guard let lifecycle = lifecycle else { completion(false); return }
    lifecycle.invokeMethod("prepareClose", arguments: nil) { result in
      completion((result as? Bool) == true)
    }
  }

  func windowShouldClose(_ sender: NSWindow) -> Bool {
    if closeApproved { return true }
    if preparingClose { return false }
    preparingClose = true
    prepareShutdown { [weak self] approved in
      guard let self = self else { return }
      self.preparingClose = false
      if approved { self.closeApproved = true; self.performClose(nil) }
    }
    return false
  }
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)
    lifecycle = FlutterMethodChannel(name: "fly/window_lifecycle", binaryMessenger: flutterViewController.engine.binaryMessenger)
    self.delegate = self

    RegisterGeneratedPlugins(registry: flutterViewController)

    super.awakeFromNib()
  }
}
