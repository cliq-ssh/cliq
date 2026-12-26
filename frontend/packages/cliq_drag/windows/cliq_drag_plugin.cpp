#include "include/cliq_drag/cliq_drag_plugin.h"

#include <flutter/method_channel.h>
#include <flutter/plugin_registrar_windows.h>
#include <flutter/standard_method_codec.h>
#include <windows.h>
#include <ole2.h>
#include <shlobj.h>
#include <shobjidl.h>

#include <cstdint>
#include <cstring>
#include <map>
#include <memory>
#include <optional>
#include <string>
#include <utility>
#include <vector>

namespace {

using flutter::EncodableList;
using flutter::EncodableMap;
using flutter::EncodableValue;

constexpr char kChannel[] = "sh.cliq.cliq_drag";
constexpr wchar_t kMessageWindowClass[] = L"CliqDragMessageWindow";
constexpr UINT kRunDragMessage = WM_APP + 0x1d0;

class CliqDragPlugin;
CliqDragPlugin* g_instance = nullptr;

// The private format the dragged data is marked with.
UINT DragFormat() {
  static const UINT format = RegisterClipboardFormatW(L"sh.cliq.cliq-drag");
  return format;
}

std::optional<int64_t> GetInt(const EncodableMap& args, const char* key) {
  auto it = args.find(EncodableValue(key));
  if (it == args.end()) return std::nullopt;
  return it->second.TryGetLongValue();
}

// Converts straight RGBA pixels to the premultiplied BGRA of a DIB.
std::vector<uint8_t> RgbaToPremultipliedBgra(const uint8_t* rgba,
                                             size_t length) {
  std::vector<uint8_t> bgra(length);
  for (size_t i = 0; i + 3 < length; i += 4) {
    const uint32_t alpha = rgba[i + 3];
    auto premultiply = [alpha](uint8_t value) {
      return static_cast<uint8_t>((value * alpha + 127) / 255);
    };
    bgra[i] = premultiply(rgba[i + 2]);
    bgra[i + 1] = premultiply(rgba[i + 1]);
    bgra[i + 2] = premultiply(rgba[i]);
    bgra[i + 3] = static_cast<uint8_t>(alpha);
  }
  return bgra;
}

// A position in the client area of a window, in Flutter's logical pixels.
std::pair<double, double> ToLogical(POINT client, UINT dpi) {
  const double scale = dpi == 0 ? 1.0 : dpi / 96.0;
  return {client.x / scale, client.y / scale};
}

// What IDropSource::QueryContinueDrag answers.
HRESULT ContinueDrag(BOOL escape_pressed, DWORD key_state) {
  if (escape_pressed) return DRAGDROP_S_CANCEL;
  if (!(key_state & MK_LBUTTON)) return DRAGDROP_S_DROP;
  return S_OK;
}

// The reference counting of a COM object that implements one interface.
template <typename Interface>
class ComObject : public Interface {
 public:
  HRESULT STDMETHODCALLTYPE QueryInterface(REFIID iid, void** out) override {
    if (!out) return E_POINTER;
    if (iid == IID_IUnknown || iid == __uuidof(Interface)) {
      *out = static_cast<Interface*>(this);
      AddRef();
      return S_OK;
    }
    *out = nullptr;
    return E_NOINTERFACE;
  }

  ULONG STDMETHODCALLTYPE AddRef() override {
    return InterlockedIncrement(&references_);
  }

  ULONG STDMETHODCALLTYPE Release() override {
    const ULONG references = InterlockedDecrement(&references_);
    if (references == 0) delete this;
    return references;
  }

 protected:
  virtual ~ComObject() = default;

 private:
  LONG references_ = 1;
};

class CliqDragPlugin : public flutter::Plugin {
 public:
  static void RegisterWithRegistrar(flutter::PluginRegistrarWindows* registrar);

  CliqDragPlugin(flutter::PluginRegistrarWindows* registrar,
                 std::unique_ptr<flutter::MethodChannel<>> channel);
  ~CliqDragPlugin() override;

  CliqDragPlugin(const CliqDragPlugin&) = delete;
  CliqDragPlugin& operator=(const CliqDragPlugin&) = delete;

  bool is_dragging() const { return dragging_; }
  void set_inside(bool inside) { inside_ = inside; }

  // Sends an event of the running drag to Dart.
  void SendEvent(const std::string& method,
                 std::unique_ptr<flutter::EncodableValue> arguments = nullptr);

 private:
  struct PendingDrag {
    HWND source;
    std::vector<uint8_t> pixels;
    int width;
    int height;
    POINT hotspot;
  };

  static LRESULT CALLBACK MessageWindowProc(HWND window, UINT message,
                                            WPARAM wparam, LPARAM lparam);

  bool Start(const flutter::EncodableMap& args);
  HWND ViewWindow(int64_t view_id) const;
  // Makes the views open by now take part in drags.
  void PrepareViews(const flutter::EncodableList& view_ids);
  void RunDrag();

  flutter::PluginRegistrarWindows* registrar_;
  std::unique_ptr<flutter::MethodChannel<>> channel_;
  bool ole_initialized_ = false;
  // Runs the drag once the start was answered, DoDragDrop blocks.
  HWND message_window_ = nullptr;
  // The views registered as drop targets.
  std::map<HWND, int64_t> targets_;
  std::unique_ptr<PendingDrag> pending_;
  bool dragging_ = false;
  // Whether the pointer is over one of the views, until it is dropped.
  bool inside_ = false;
};

class DropSource : public ComObject<IDropSource> {
 public:
  bool escaped() const { return escaped_; }

  HRESULT STDMETHODCALLTYPE QueryContinueDrag(BOOL escape_pressed,
                                              DWORD key_state) override {
    if (escape_pressed) escaped_ = true;
    return ContinueDrag(escape_pressed, key_state);
  }

  HRESULT STDMETHODCALLTYPE GiveFeedback(DWORD) override {
    return DRAGDROP_S_USEDEFAULTCURSORS;
  }

 private:
  bool escaped_ = false;
};

// Receives the drags over a Flutter view.
class DropTarget : public ComObject<IDropTarget> {
 public:
  DropTarget(CliqDragPlugin* plugin, HWND window, int64_t view_id)
      : plugin_(plugin), window_(window), view_id_(view_id) {
    // shows the drag image over the view
    CoCreateInstance(CLSID_DragDropHelper, nullptr, CLSCTX_INPROC_SERVER,
                     IID_PPV_ARGS(&helper_));
  }

  HRESULT STDMETHODCALLTYPE DragEnter(IDataObject* data, DWORD,
                                      POINTL point, DWORD* effect) override {
    Move(point, effect);
    if (helper_) {
      POINT screen{point.x, point.y};
      helper_->DragEnter(window_, data, &screen, *effect);
    }
    return S_OK;
  }

  HRESULT STDMETHODCALLTYPE DragOver(DWORD, POINTL point,
                                     DWORD* effect) override {
    Move(point, effect);
    if (helper_) {
      POINT screen{point.x, point.y};
      helper_->DragOver(&screen, *effect);
    }
    return S_OK;
  }

  HRESULT STDMETHODCALLTYPE DragLeave() override {
    if (helper_) helper_->DragLeave();
    if (plugin_->is_dragging()) {
      plugin_->set_inside(false);
      plugin_->SendEvent("leave");
    }
    return S_OK;
  }

  HRESULT STDMETHODCALLTYPE Drop(IDataObject* data, DWORD, POINTL point,
                                 DWORD* effect) override {
    *effect = plugin_->is_dragging() ? DROPEFFECT_MOVE : DROPEFFECT_NONE;
    if (helper_) {
      POINT screen{point.x, point.y};
      helper_->Drop(data, &screen, *effect);
    }
    if (plugin_->is_dragging()) plugin_->SendEvent("drop", Position(point));
    return S_OK;
  }

 protected:
  ~DropTarget() override {
    if (helper_) helper_->Release();
  }

 private:
  void Move(POINTL point, DWORD* effect) {
    if (!plugin_->is_dragging()) {
      // a drag of another app
      *effect = DROPEFFECT_NONE;
      return;
    }
    *effect = DROPEFFECT_MOVE;
    plugin_->set_inside(true);
    plugin_->SendEvent("move", Position(point));
  }

  std::unique_ptr<EncodableValue> Position(POINTL point) const {
    POINT client{point.x, point.y};
    ScreenToClient(window_, &client);
    const auto [x, y] = ToLogical(client, GetDpiForWindow(window_));
    return std::make_unique<EncodableValue>(EncodableMap{
        {EncodableValue("view"), EncodableValue(view_id_)},
        {EncodableValue("x"), EncodableValue(x)},
        {EncodableValue("y"), EncodableValue(y)},
    });
  }

  CliqDragPlugin* plugin_;
  HWND window_;
  int64_t view_id_;
  IDropTargetHelper* helper_ = nullptr;
};

// A top-down DIB of the preview, owned by the caller.
HBITMAP CreatePreviewBitmap(const std::vector<uint8_t>& rgba, int width,
                            int height) {
  BITMAPINFO info = {};
  info.bmiHeader.biSize = sizeof(BITMAPINFOHEADER);
  info.bmiHeader.biWidth = width;
  info.bmiHeader.biHeight = -height;
  info.bmiHeader.biPlanes = 1;
  info.bmiHeader.biBitCount = 32;
  info.bmiHeader.biCompression = BI_RGB;

  void* bits = nullptr;
  HBITMAP bitmap =
      CreateDIBSection(nullptr, &info, DIB_RGB_COLORS, &bits, nullptr, 0);
  if (!bitmap) return nullptr;
  const auto bgra = RgbaToPremultipliedBgra(rgba.data(), rgba.size());
  memcpy(bits, bgra.data(), bgra.size());
  return bitmap;
}

void CliqDragPlugin::RegisterWithRegistrar(
    flutter::PluginRegistrarWindows* registrar) {
  // one engine serves all windows
  if (g_instance) return;

  auto channel = std::make_unique<flutter::MethodChannel<>>(
      registrar->messenger(), kChannel,
      &flutter::StandardMethodCodec::GetInstance());
  registrar->AddPlugin(
      std::make_unique<CliqDragPlugin>(registrar, std::move(channel)));
}

CliqDragPlugin::CliqDragPlugin(
    flutter::PluginRegistrarWindows* registrar,
    std::unique_ptr<flutter::MethodChannel<>> channel)
    : registrar_(registrar), channel_(std::move(channel)) {
  g_instance = this;
  ole_initialized_ = SUCCEEDED(OleInitialize(nullptr));

  WNDCLASSEXW window_class = {};
  window_class.cbSize = sizeof(window_class);
  window_class.lpfnWndProc = MessageWindowProc;
  window_class.hInstance = GetModuleHandle(nullptr);
  window_class.lpszClassName = kMessageWindowClass;
  RegisterClassExW(&window_class);
  message_window_ =
      CreateWindowExW(0, kMessageWindowClass, L"", 0, 0, 0, 0, 0, HWND_MESSAGE,
                      nullptr, window_class.hInstance, nullptr);
  SetWindowLongPtrW(message_window_, GWLP_USERDATA,
                    reinterpret_cast<LONG_PTR>(this));

  channel_->SetMethodCallHandler([this](const auto& call, auto result) {
    if (call.method_name() != "start") {
      result->NotImplemented();
      return;
    }
    const auto* args = std::get_if<EncodableMap>(call.arguments());
    result->Success(EncodableValue(args != nullptr && Start(*args)));
  });
}

CliqDragPlugin::~CliqDragPlugin() {
  channel_->SetMethodCallHandler(nullptr);
  for (const auto& [window, view_id] : targets_) RevokeDragDrop(window);
  if (message_window_) DestroyWindow(message_window_);
  UnregisterClassW(kMessageWindowClass, GetModuleHandle(nullptr));
  if (ole_initialized_) OleUninitialize();
  g_instance = nullptr;
}

void CliqDragPlugin::SendEvent(const std::string& method,
                               std::unique_ptr<EncodableValue> arguments) {
  channel_->InvokeMethod(method, std::move(arguments));
}

HWND CliqDragPlugin::ViewWindow(int64_t view_id) const {
  auto view = registrar_->GetViewById(view_id);
  return view ? view->GetNativeWindow() : nullptr;
}

bool CliqDragPlugin::Start(const EncodableMap& args) {
  if (dragging_ || pending_ || !(GetAsyncKeyState(VK_LBUTTON) & 0x8000)) {
    return false;
  }

  const auto view = GetInt(args, "view");
  const auto width = GetInt(args, "width");
  const auto height = GetInt(args, "height");
  const auto x = GetInt(args, "x");
  const auto y = GetInt(args, "y");
  const auto pixels = args.find(EncodableValue("pixels"));
  const auto views = args.find(EncodableValue("views"));
  if (!view || !width || !height || !x || !y || pixels == args.end() ||
      views == args.end()) {
    return false;
  }
  const auto* rgba = std::get_if<std::vector<uint8_t>>(&pixels->second);
  const auto* view_ids = std::get_if<EncodableList>(&views->second);
  HWND source = ViewWindow(*view);
  if (!rgba || !view_ids || !source ||
      rgba->size() < static_cast<size_t>(*width * *height * 4)) {
    return false;
  }

  PrepareViews(*view_ids);
  pending_ = std::make_unique<PendingDrag>(PendingDrag{
      source,
      *rgba,
      static_cast<int>(*width),
      static_cast<int>(*height),
      POINT{static_cast<LONG>(*x), static_cast<LONG>(*y)},
  });
  // answer first, DoDragDrop only returns once the drag ended
  PostMessageW(message_window_, kRunDragMessage, 0, 0);
  return true;
}

void CliqDragPlugin::PrepareViews(const EncodableList& view_ids) {
  for (const auto& value : view_ids) {
    const auto view_id = value.TryGetLongValue();
    if (!view_id) continue;
    HWND window = ViewWindow(*view_id);
    if (!window) continue;

    auto it = targets_.find(window);
    if (it != targets_.end()) {
      // a window handle can be reused once its window was closed
      if (it->second == *view_id) continue;
      RevokeDragDrop(window);
      targets_.erase(it);
    }

    auto* target = new DropTarget(this, window, *view_id);
    if (SUCCEEDED(RegisterDragDrop(window, target))) {
      targets_[window] = *view_id;
    }
    target->Release();
  }
}

void CliqDragPlugin::RunDrag() {
  const auto drag = std::move(pending_);
  if (!drag) return;

  // released before the drag could start, nothing was dragged
  if (!(GetAsyncKeyState(VK_LBUTTON) & 0x8000)) {
    SendEvent("end", std::make_unique<EncodableValue>(true));
    return;
  }

  IDataObject* data = nullptr;
  if (FAILED(SHCreateDataObject(nullptr, 0, nullptr, nullptr,
                                IID_PPV_ARGS(&data)))) {
    SendEvent("end", std::make_unique<EncodableValue>(true));
    return;
  }
  FORMATETC format = {static_cast<CLIPFORMAT>(DragFormat()), nullptr,
                      DVASPECT_CONTENT, -1, TYMED_HGLOBAL};
  STGMEDIUM medium = {};
  medium.tymed = TYMED_HGLOBAL;
  medium.hGlobal = GlobalAlloc(GMEM_MOVEABLE, 1);
  if (medium.hGlobal && FAILED(data->SetData(&format, &medium, TRUE))) {
    GlobalFree(medium.hGlobal);
  }

  IDragSourceHelper* helper = nullptr;
  if (SUCCEEDED(CoCreateInstance(CLSID_DragDropHelper, nullptr,
                                 CLSCTX_INPROC_SERVER,
                                 IID_PPV_ARGS(&helper)))) {
    SHDRAGIMAGE image = {};
    image.sizeDragImage = {drag->width, drag->height};
    image.ptOffset = drag->hotspot;
    image.hbmpDragImage =
        CreatePreviewBitmap(drag->pixels, drag->width, drag->height);
    image.crColorKey = CLR_NONE;
    // the helper owns the bitmap once it succeeded
    if (image.hbmpDragImage &&
        FAILED(helper->InitializeFromBitmap(&image, data))) {
      DeleteObject(image.hbmpDragImage);
    }
    helper->Release();
  }

  // the drag swallows the release, Flutter would see the button as held forever
  POINT cursor;
  GetCursorPos(&cursor);
  ScreenToClient(drag->source, &cursor);
  SendMessageW(drag->source, WM_LBUTTONUP, 0, MAKELPARAM(cursor.x, cursor.y));

  auto* source = new DropSource();
  dragging_ = true;
  inside_ = false;
  DWORD effect = DROPEFFECT_NONE;
  const HRESULT result = DoDragDrop(data, source, DROPEFFECT_MOVE, &effect);
  dragging_ = false;

  // a drop into a view was already sent, Dart ignores the end that follows
  // OLE reports a drop that no target accepted as cancelled too, only Escape
  // tells them apart
  const bool cancelled =
      result != DRAGDROP_S_DROP && (source->escaped() || inside_);
  SendEvent("end", std::make_unique<EncodableValue>(cancelled));
  source->Release();
  data->Release();
}

LRESULT CALLBACK CliqDragPlugin::MessageWindowProc(HWND window, UINT message,
                                                   WPARAM wparam,
                                                   LPARAM lparam) {
  if (message == kRunDragMessage) {
    auto* plugin = reinterpret_cast<CliqDragPlugin*>(
        GetWindowLongPtrW(window, GWLP_USERDATA));
    if (plugin) plugin->RunDrag();
    return 0;
  }
  return DefWindowProcW(window, message, wparam, lparam);
}

}  // namespace

void CliqDragPluginRegisterWithRegistrar(
    FlutterDesktopPluginRegistrarRef registrar) {
  CliqDragPlugin::RegisterWithRegistrar(
      flutter::PluginRegistrarManager::GetInstance()
          ->GetRegistrar<flutter::PluginRegistrarWindows>(registrar));
}
