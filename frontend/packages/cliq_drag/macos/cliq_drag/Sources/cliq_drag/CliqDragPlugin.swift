import Cocoa
import FlutterMacOS

private let dragType = NSPasteboard.PasteboardType("sh.cliq.cliq-drag")
private let escapeKeyCode: CGKeyCode = 0x35

/// Drags data between the windows of the app as native drags with a preview.
/// The Dart side is lib/src/drag_controller.dart.
public class CliqDragPlugin: NSObject, FlutterPlugin {
  /// One engine serves all windows.
  private static var shared: CliqDragPlugin?

  private let channel: FlutterMethodChannel
  private var monitor: Any?
  /// The press a drag starts with, while the button is held.
  private var press: NSEvent?
  private var session: NSDraggingSession?
  /// Whether the pointer is over one of the windows, until it is dropped.
  fileprivate var inside = false

  public static func register(with registrar: FlutterPluginRegistrar) {
    guard shared == nil else { return }
    let channel = FlutterMethodChannel(name: "sh.cliq.cliq_drag", binaryMessenger: registrar.messenger)
    let instance = CliqDragPlugin(channel: channel)
    registrar.addMethodCallDelegate(instance, channel: channel)
    shared = instance
  }

  init(channel: FlutterMethodChannel) {
    self.channel = channel
    super.init()
    monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .leftMouseUp]) { [weak self] event in
      self?.press = event.type == .leftMouseDown ? event : nil
      return event
    }
  }

  deinit {
    if let monitor { NSEvent.removeMonitor(monitor) }
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard call.method == "start", let args = call.arguments as? [String: Any] else {
      result(FlutterMethodNotImplemented)
      return
    }
    result(start(args))
  }

  /// Starts a drag with the last press, shown as the given image.
  private func start(_ args: [String: Any]) -> Bool {
    guard session == nil, let press, let window = press.window,
      let source = (window.contentViewController as? FlutterViewController)?.view,
      let pixels = args["pixels"] as? FlutterStandardTypedData,
      let width = args["width"] as? Int, let height = args["height"] as? Int,
      let x = args["x"] as? Int, let y = args["y"] as? Int
    else { return false }

    let scale = window.backingScaleFactor
    guard let image = DragGeometry.makeImage(rgba: pixels.data, width: width, height: height, scale: scale)
    else { return false }
    prepareWindows()

    let pasteboardItem = NSPasteboardItem()
    pasteboardItem.setString("", forType: dragType)
    let item = NSDraggingItem(pasteboardWriter: pasteboardItem)
    item.setDraggingFrame(
      DragGeometry.draggingFrame(
        press: source.convert(press.locationInWindow, from: nil),
        size: image.size,
        hotspot: NSPoint(x: CGFloat(x) / scale, y: CGFloat(y) / scale),
        flipped: source.isFlipped
      ),
      contents: image
    )

    // the drag swallows the release, Flutter would see the button as held forever
    if let release = NSEvent.mouseEvent(
      with: .leftMouseUp,
      location: window.mouseLocationOutsideOfEventStream,
      modifierFlags: press.modifierFlags,
      timestamp: ProcessInfo.processInfo.systemUptime,
      windowNumber: window.windowNumber,
      context: nil,
      eventNumber: press.eventNumber,
      clickCount: press.clickCount,
      pressure: 0
    ) {
      window.sendEvent(release)
    }

    inside = false
    let session = source.beginDraggingSession(with: [item], event: press, source: self)
    session.animatesToStartingPositionsOnCancelOrFail = false
    self.session = session
    return true
  }

  /// Makes all windows open by now take part in drags.
  private func prepareWindows() {
    for window in NSApp.windows {
      guard let controller = window.contentViewController as? FlutterViewController else { continue }
      let view = controller.view
      if view.subviews.contains(where: { $0 is DropOverlayView }) { continue }

      let overlay = DropOverlayView(plugin: self, viewId: controller.viewIdentifier)
      overlay.frame = view.bounds
      overlay.autoresizingMask = [.width, .height]
      view.addSubview(overlay, positioned: .above, relativeTo: nil)
    }
  }

  fileprivate func send(_ method: String, _ arguments: Any? = nil) {
    channel.invokeMethod(method, arguments: arguments)
  }
}

extension CliqDragPlugin: NSDraggingSource {
  public func draggingSession(
    _ session: NSDraggingSession,
    sourceOperationMaskFor context: NSDraggingContext
  ) -> NSDragOperation {
    context == .withinApplication ? .move : []
  }

  public func draggingSession(
    _ session: NSDraggingSession,
    endedAt screenPoint: NSPoint,
    operation: NSDragOperation
  ) {
    self.session = nil
    let cancelled = DragGeometry.isCancelled(
      inside: inside,
      buttonDown: NSEvent.pressedMouseButtons & 1 != 0,
      escapeDown: CGEventSource.keyState(.combinedSessionState, key: escapeKeyCode)
    )
    send("end", cancelled)
  }
}

/// Receives the drags over a Flutter view, on top of it but letting all mouse
/// input through.
private final class DropOverlayView: NSView {
  private weak var plugin: CliqDragPlugin?
  private let viewId: Int64

  init(plugin: CliqDragPlugin, viewId: Int64) {
    self.plugin = plugin
    self.viewId = viewId
    super.init(frame: .zero)
    registerForDraggedTypes([dragType])
  }

  required init?(coder: NSCoder) {
    fatalError("init(coder:) is not supported")
  }

  // positions from the top left, like Flutter's
  override var isFlipped: Bool { true }

  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
    draggingUpdated(sender)
  }

  override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
    plugin?.inside = true
    send("move", sender)
    return .move
  }

  override func draggingExited(_ sender: NSDraggingInfo?) {
    plugin?.inside = false
    plugin?.send("leave")
  }

  override func prepareForDragOperation(_ sender: NSDraggingInfo) -> Bool { true }

  override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
    send("drop", sender)
    return true
  }

  private func send(_ method: String, _ sender: NSDraggingInfo) {
    let position = convert(sender.draggingLocation, from: nil)
    plugin?.send(method, ["view": viewId, "x": Double(position.x), "y": Double(position.y)])
  }
}

/// The parts of a drag that need no window.
private enum DragGeometry {
  /// The preview from straight RGBA pixels, in points of the given scale.
  static func makeImage(rgba: Data, width: Int, height: Int, scale: CGFloat) -> NSImage? {
    guard width > 0, height > 0, scale > 0, rgba.count >= width * height * 4,
      let provider = CGDataProvider(data: rgba as CFData),
      let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
      let image = CGImage(
        width: width,
        height: height,
        bitsPerComponent: 8,
        bitsPerPixel: 32,
        bytesPerRow: width * 4,
        space: colorSpace,
        bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue),
        provider: provider,
        decode: nil,
        shouldInterpolate: true,
        intent: .defaultIntent
      )
    else { return nil }
    return NSImage(cgImage: image, size: NSSize(width: CGFloat(width) / scale, height: CGFloat(height) / scale))
  }

  /// The frame of a preview of [size] that holds [hotspot] (from its top left)
  /// at [press], in the coordinates of a view that is [flipped] or not.
  static func draggingFrame(press: NSPoint, size: NSSize, hotspot: NSPoint, flipped: Bool) -> NSRect {
    let y = flipped ? press.y - hotspot.y : press.y - (size.height - hotspot.y)
    return NSRect(origin: NSPoint(x: press.x - hotspot.x, y: y), size: size)
  }

  /// Whether a drag that ended without a drop was cancelled, rather than
  /// dropped outside of the windows: macOS does not tell.
  ///
  /// Escape cancels while the button is still held, and a drop inside one of
  /// the windows was already handled.
  static func isCancelled(inside: Bool, buttonDown: Bool, escapeDown: Bool) -> Bool {
    inside || buttonDown || escapeDown
  }
}
