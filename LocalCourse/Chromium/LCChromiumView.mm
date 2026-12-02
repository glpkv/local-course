#import "LCChromiumView.h"

#import <Cocoa/Cocoa.h>
#include <crt_externs.h>
#import <objc/runtime.h>

#include <algorithm>
#include <memory>
#include <vector>

#include "include/cef_app.h"
#include "include/cef_application_mac.h"
#include "include/cef_browser.h"
#include "include/cef_client.h"
#include "include/cef_command_line.h"
#include "include/cef_life_span_handler.h"
#include "include/cef_request.h"
#include "include/cef_request_handler.h"
#include "include/cef_version.h"
#include "include/internal/cef_mac.h"
#include "include/wrapper/cef_helpers.h"
#include "include/wrapper/cef_library_loader.h"

@interface NSApplication (LocalCourseCEF) <CefAppProtocol>
@end

@implementation NSApplication (LocalCourseCEF)

+ (void)load {
  Method original = class_getInstanceMethod(self, @selector(sendEvent:));
  Method replacement = class_getInstanceMethod(self, @selector(lc_cefSendEvent:));
  method_exchangeImplementations(original, replacement);
}

- (BOOL)isHandlingSendEvent {
  return [objc_getAssociatedObject(self, @selector(isHandlingSendEvent)) boolValue];
}

- (void)setHandlingSendEvent:(BOOL)handlingSendEvent {
  objc_setAssociatedObject(self, @selector(isHandlingSendEvent),
                           @(handlingSendEvent), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

- (void)lc_cefSendEvent:(NSEvent *)event {
  CefScopedSendingEvent sendingEvent;
  [self lc_cefSendEvent:event];
}

@end

namespace {

bool g_cef_initialized = false;
bool g_cef_shutting_down = false;
std::unique_ptr<CefScopedLibraryLoader> g_library_loader;
CefRefPtr<CefApp> g_cef_app;
std::vector<CefRefPtr<CefBrowser>> g_browsers;
id g_termination_observer = nil;

void ScheduleMessagePumpWork(int64_t delay_ms) {
  int64_t clamped_delay = std::max<int64_t>(0, std::min<int64_t>(delay_ms, 1000));
  dispatch_time_t when = dispatch_time(DISPATCH_TIME_NOW, clamped_delay * NSEC_PER_MSEC);
  dispatch_after(when, dispatch_get_main_queue(), ^{
    if (g_cef_initialized && !g_cef_shutting_down) {
      CefDoMessageLoopWork();
    }
  });
}

class LocalCourseCefApp final : public CefApp,
                                public CefBrowserProcessHandler {
 public:
  LocalCourseCefApp() = default;

  CefRefPtr<CefBrowserProcessHandler> GetBrowserProcessHandler() override {
    return this;
  }

  void OnBeforeCommandLineProcessing(
      const CefString& process_type,
      CefRefPtr<CefCommandLine> command_line) override {
    command_line->AppendSwitchWithValue("autoplay-policy",
                                        "no-user-gesture-required");
  }

  void OnScheduleMessagePumpWork(int64_t delay_ms) override {
    ScheduleMessagePumpWork(delay_ms);
  }

 private:
  IMPLEMENT_REFCOUNTING(LocalCourseCefApp);
  DISALLOW_COPY_AND_ASSIGN(LocalCourseCefApp);
};

bool IsLocalCourseURL(NSURL *url) {
  NSString *host = url.host.lowercaseString;
  return [url.scheme.lowercaseString isEqualToString:@"http"] &&
         ([host isEqualToString:@"127.0.0.1"] ||
          [host isEqualToString:@"localhost"]) &&
         [url.path hasPrefix:@"/course/"];
}

void OpenExternalURL(const CefString& value) {
  std::string url_string = value;
  NSString *text = [NSString stringWithUTF8String:url_string.c_str()];
  NSURL *url = [NSURL URLWithString:text];
  if (!url) {
    return;
  }
  dispatch_async(dispatch_get_main_queue(), ^{
    [[NSWorkspace sharedWorkspace] openURL:url];
  });
}

void ShutdownCEF() {
  if (!g_cef_initialized || g_cef_shutting_down) {
    return;
  }
  g_cef_shutting_down = true;

  for (const auto& browser : g_browsers) {
    browser->GetHost()->CloseBrowser(true);
  }

  NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:1.5];
  while (!g_browsers.empty() && [deadline timeIntervalSinceNow] > 0) {
    CefDoMessageLoopWork();
    CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.01, true);
  }

  if (g_browsers.empty()) {
    CefShutdown();
    g_cef_app = nullptr;
    g_library_loader.reset();
    g_cef_initialized = false;
  }
}

bool InitializeCEF(NSString **error_message) {
  if (g_cef_initialized) {
    return true;
  }
  if (![LCChromiumView isEngineInstalled]) {
    if (error_message) {
      *error_message = @"Компоненты Chromium не найдены внутри приложения.";
    }
    return false;
  }
  if (![NSApp respondsToSelector:@selector(isHandlingSendEvent)] ||
      ![NSApp respondsToSelector:@selector(setHandlingSendEvent:)]) {
    if (error_message) {
      *error_message = @"Приложение запущено без CEF-совместимого цикла событий.";
    }
    return false;
  }

  g_library_loader = std::make_unique<CefScopedLibraryLoader>();
  if (!g_library_loader->LoadInMain()) {
    if (error_message) {
      *error_message = @"Не удалось загрузить Chromium Embedded Framework.";
    }
    g_library_loader.reset();
    return false;
  }

  CefMainArgs main_args(*_NSGetArgc(), *_NSGetArgv());
  CefSettings settings;
  settings.no_sandbox = true;
  // SwiftUI owns the AppKit event loop. CEF's external pump lets the application
  // schedule Chromium work without entering CefRunMessageLoop.
  settings.external_message_pump = true;
  settings.log_severity = LOGSEVERITY_WARNING;
  settings.persist_session_cookies = true;

  NSString *helper_path = [[NSBundle mainBundle].bundlePath
      stringByAppendingPathComponent:
          @"Contents/Frameworks/Local Course Helper.app/Contents/MacOS/Local Course Helper"];
  if (helper_path.length > 0) {
    CefString(&settings.browser_subprocess_path) = helper_path.UTF8String;
  }

  NSURL *cache_root = [[[NSFileManager defaultManager]
      URLsForDirectory:NSCachesDirectory
             inDomains:NSUserDomainMask] firstObject];
  cache_root = [cache_root URLByAppendingPathComponent:@"Local Course/Chromium"
                                           isDirectory:YES];
  [[NSFileManager defaultManager] createDirectoryAtURL:cache_root
                           withIntermediateDirectories:YES
                                            attributes:nil
                                                 error:nil];
  CefString(&settings.root_cache_path) = cache_root.path.UTF8String;
  CefString(&settings.cache_path) = cache_root.path.UTF8String;

  g_cef_app = new LocalCourseCefApp();
  if (!CefInitialize(main_args, settings, g_cef_app, nullptr)) {
    if (error_message) {
      *error_message = @"Chromium завершил инициализацию с ошибкой.";
    }
    g_cef_app = nullptr;
    g_library_loader.reset();
    return false;
  }

  g_cef_initialized = true;
  g_cef_shutting_down = false;
  CefDoMessageLoopWork();

  if (!g_termination_observer) {
    g_termination_observer = [[NSNotificationCenter defaultCenter]
        addObserverForName:NSApplicationWillTerminateNotification
                    object:nil
                     queue:[NSOperationQueue mainQueue]
                usingBlock:^(__unused NSNotification *notification) {
                  ShutdownCEF();
                }];
  }
  return true;
}

}  // namespace

@class LCChromiumView;

class LocalCourseClient final : public CefClient,
                                public CefLifeSpanHandler,
                                public CefLoadHandler,
                                public CefRequestHandler {
 public:
  explicit LocalCourseClient(LCChromiumView *owner) : owner_(owner) {}

  CefRefPtr<CefLifeSpanHandler> GetLifeSpanHandler() override { return this; }
  CefRefPtr<CefLoadHandler> GetLoadHandler() override { return this; }
  CefRefPtr<CefRequestHandler> GetRequestHandler() override { return this; }

  void OnAfterCreated(CefRefPtr<CefBrowser> browser) override;
  void OnBeforeClose(CefRefPtr<CefBrowser> browser) override;

  bool OnBeforePopup(CefRefPtr<CefBrowser> browser,
                     CefRefPtr<CefFrame> frame,
                     int popup_id,
                     const CefString& target_url,
                     const CefString& target_frame_name,
                     WindowOpenDisposition target_disposition,
                     bool user_gesture,
                     const CefPopupFeatures& popup_features,
                     CefWindowInfo& window_info,
                     CefRefPtr<CefClient>& client,
                     CefBrowserSettings& settings,
                     CefRefPtr<CefDictionaryValue>& extra_info,
                     bool* no_javascript_access) override {
    OpenExternalURL(target_url);
    return true;
  }

  bool OnBeforeBrowse(CefRefPtr<CefBrowser> browser,
                      CefRefPtr<CefFrame> frame,
                      CefRefPtr<CefRequest> request,
                      bool user_gesture,
                      bool is_redirect) override {
    if (!user_gesture) {
      return false;
    }
    std::string url_string = request->GetURL();
    NSURL *url = [NSURL URLWithString:
        [NSString stringWithUTF8String:url_string.c_str()]];
    if (!url || IsLocalCourseURL(url)) {
      return false;
    }
    NSString *scheme = url.scheme.lowercaseString;
    if ([scheme isEqualToString:@"http"] ||
        [scheme isEqualToString:@"https"] ||
        [scheme isEqualToString:@"mailto"] ||
        [scheme isEqualToString:@"tel"]) {
      OpenExternalURL(request->GetURL());
      return true;
    }
    return false;
  }

  void OnLoadError(CefRefPtr<CefBrowser> browser,
                   CefRefPtr<CefFrame> frame,
                   ErrorCode error_code,
                   const CefString& error_text,
                   const CefString& failed_url) override;

  CefRefPtr<CefBrowser> browser() const { return browser_; }

 private:
  __weak LCChromiumView *owner_;
  CefRefPtr<CefBrowser> browser_;

  IMPLEMENT_REFCOUNTING(LocalCourseClient);
  DISALLOW_COPY_AND_ASSIGN(LocalCourseClient);
};

@interface LCChromiumView () {
 @private
  CefRefPtr<LocalCourseClient> client_;
  NSURL *pendingURL_;
  NSTextField *errorLabel_;
  BOOL browserCreationRequested_;
}
- (void)browserDidCreate;
- (void)browserDidClose;
- (void)showErrorMessage:(NSString *)message;
@end

void LocalCourseClient::OnAfterCreated(CefRefPtr<CefBrowser> browser) {
  CEF_REQUIRE_UI_THREAD();
  browser_ = browser;
  g_browsers.push_back(browser);
  [owner_ browserDidCreate];
}

void LocalCourseClient::OnBeforeClose(CefRefPtr<CefBrowser> browser) {
  CEF_REQUIRE_UI_THREAD();
  g_browsers.erase(
      std::remove_if(g_browsers.begin(), g_browsers.end(),
                     [&browser](const CefRefPtr<CefBrowser>& candidate) {
                       return candidate->IsSame(browser);
                     }),
      g_browsers.end());
  browser_ = nullptr;
  [owner_ browserDidClose];
}

void LocalCourseClient::OnLoadError(CefRefPtr<CefBrowser> browser,
                                    CefRefPtr<CefFrame> frame,
                                    ErrorCode error_code,
                                    const CefString& error_text,
                                    const CefString& failed_url) {
  CEF_REQUIRE_UI_THREAD();
  if (error_code == ERR_ABORTED) {
    return;
  }
  std::string error = error_text;
  NSString *message = [NSString stringWithFormat:@"Chromium не открыл страницу: %s (%d)",
                                                error.c_str(), error_code];
  [owner_ showErrorMessage:message];
}

@implementation LCChromiumView

- (instancetype)initWithFrame:(NSRect)frame url:(NSURL *)url {
  self = [super initWithFrame:frame];
  if (self) {
    pendingURL_ = url;
    self.wantsLayer = YES;
    [self createBrowser];
  }
  return self;
}

+ (BOOL)isEngineInstalled {
  NSString *framework = [[NSBundle mainBundle].bundlePath
      stringByAppendingPathComponent:
          @"Contents/Frameworks/Chromium Embedded Framework.framework/Chromium Embedded Framework"];
  NSString *helper = [[NSBundle mainBundle].bundlePath
      stringByAppendingPathComponent:
          @"Contents/Frameworks/Local Course Helper.app/Contents/MacOS/Local Course Helper"];
  return [[NSFileManager defaultManager] isExecutableFileAtPath:framework] &&
         [[NSFileManager defaultManager] isExecutableFileAtPath:helper];
}

+ (NSString *)engineVersion {
  return [NSString stringWithFormat:@"Chromium %d / CEF %s",
                                    CHROME_VERSION_MAJOR, CEF_VERSION];
}

- (void)viewDidMoveToWindow {
  [super viewDidMoveToWindow];
  if (self.window && !browserCreationRequested_) {
    [self createBrowser];
  }
}

- (void)createBrowser {
  NSString *error = nil;
  if (!InitializeCEF(&error)) {
    [self showErrorMessage:error ?: @"Chromium не запустился."];
    return;
  }

  browserCreationRequested_ = YES;
  client_ = new LocalCourseClient(self);
  CefWindowInfo window_info;
  NSRect bounds = self.bounds;
  window_info.SetAsChild((__bridge CefWindowHandle)self,
                         CefRect(0, 0, static_cast<int>(bounds.size.width),
                                 static_cast<int>(bounds.size.height)));
  window_info.runtime_style = CEF_RUNTIME_STYLE_ALLOY;

  CefBrowserSettings settings;
  settings.windowless_frame_rate = 60;
  std::string url = pendingURL_.absoluteString.UTF8String;
  if (!CefBrowserHost::CreateBrowser(window_info, client_, url, settings,
                                     nullptr, nullptr)) {
    browserCreationRequested_ = NO;
    client_ = nullptr;
    [self showErrorMessage:@"CEF не создал окно Chromium."];
  }
}

- (void)layout {
  [super layout];
  CefRefPtr<CefBrowser> browser = client_ ? client_->browser() : nullptr;
  if (!browser) {
    errorLabel_.frame = NSInsetRect(self.bounds, 24, 24);
    return;
  }
  NSView *browser_view = CAST_CEF_WINDOW_HANDLE_TO_NSVIEW(
      browser->GetHost()->GetWindowHandle());
  browser_view.frame = self.bounds;
  browser->GetHost()->WasResized();
}

- (void)loadURL:(NSURL *)url {
  pendingURL_ = url;
  CefRefPtr<CefBrowser> browser = client_ ? client_->browser() : nullptr;
  if (browser) {
    browser->GetMainFrame()->LoadURL(url.absoluteString.UTF8String);
  }
}

- (void)reloadBrowser {
  CefRefPtr<CefBrowser> browser = client_ ? client_->browser() : nullptr;
  if (browser) {
    browser->ReloadIgnoreCache();
  }
}

- (void)closeBrowser {
  CefRefPtr<CefBrowser> browser = client_ ? client_->browser() : nullptr;
  if (browser) {
    browser->GetHost()->CloseBrowser(true);
  }
}

- (void)browserDidCreate {
  [errorLabel_ removeFromSuperview];
  errorLabel_ = nil;
  [self setNeedsLayout:YES];
}

- (void)browserDidClose {
  client_ = nullptr;
  browserCreationRequested_ = NO;
}

- (void)showErrorMessage:(NSString *)message {
  NSLog(@"Local Course Chromium: %@", message);
  dispatch_async(dispatch_get_main_queue(), ^{
    if (!self->errorLabel_) {
      self->errorLabel_ = [NSTextField wrappingLabelWithString:message];
      self->errorLabel_.alignment = NSTextAlignmentCenter;
      self->errorLabel_.textColor = NSColor.secondaryLabelColor;
      [self addSubview:self->errorLabel_];
    } else {
      self->errorLabel_.stringValue = message;
    }
    [self setNeedsLayout:YES];
  });
}

- (void)dealloc {
  [self closeBrowser];
}

@end
