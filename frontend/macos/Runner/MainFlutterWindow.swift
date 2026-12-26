import Cocoa
import FlutterMacOS
import multiview_desktop

class MainFlutterWindow: NSWindow {
  override var isMovable: Bool {
    get { false }
    set { }
  }

  override var isMovableByWindowBackground: Bool {
    get { false }
    set { }
  }

  override func awakeFromNib() {
    let engine = FlutterEngine(
      name: "main_flutter_engine",
      project: nil,
      allowHeadlessExecution: true
    )
    MultiviewDesktopPlugin.prepareEngine(engine, window: self)

    let flutterViewController = FlutterViewController(engine: engine, nibName: nil, bundle: nil)
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)

    // Position the traffic lights of every window, and keep the hidden title
    // bar from moving it, which gets in the way of dragging tabs. The header
    // has a drag area of its own.
    NotificationCenter.default.addObserver(
      forName: NSWindow.didBecomeKeyNotification,
      object: nil,
      queue: .main
    ) { notification in
      guard let window = notification.object as? NSWindow else { return }
      window.positionTrafficLights()
      window.isMovable = false
    }

    super.awakeFromNib()
  }
}

extension NSWindow {
  /// Moves the traffic lights into the app's custom title bar.
  func positionTrafficLights() {
    let offset = CGPoint(x: 16, y: 18)
    let buttonGap: CGFloat = 23

    let buttons: [NSWindow.ButtonType] = [.closeButton, .miniaturizeButton, .zoomButton]
    for (index, type) in buttons.enumerated() {
      guard let button = standardWindowButton(type), let superview = button.superview else {
        continue
      }

      button.translatesAutoresizingMaskIntoConstraints = false
      superview.removeConstraints(superview.constraints.filter { $0.firstItem === button })
      NSLayoutConstraint.activate([
        button.leftAnchor.constraint(
          equalTo: superview.leftAnchor,
          constant: offset.x + buttonGap * CGFloat(index)
        ),
        button.topAnchor.constraint(equalTo: superview.topAnchor, constant: offset.y),
      ])
    }
  }
}
