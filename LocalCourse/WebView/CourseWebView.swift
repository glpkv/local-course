import SwiftUI
import WebKit

#if os(macOS)
import AppKit
#else
import UIKit
#endif

struct CourseWebView: View {
    let course: Course
    @ObservedObject var runtime: SCORMRuntimeController
    let reloadToken: UUID
    let browserProfile: BrowserProfile

    var body: some View {
        Group {
            #if os(macOS) && !APPSTORE
            switch browserProfile {
            case .safari:
                PlatformCourseWebView(
                    course: course,
                    runtime: runtime,
                    reloadToken: reloadToken,
                    browserProfile: browserProfile
                )
            case .chromium:
                ChromiumCourseWebView(course: course, runtime: runtime)
            }
            #else
            PlatformCourseWebView(
                course: course,
                runtime: runtime,
                reloadToken: reloadToken,
                browserProfile: .safari
            )
            #endif
        }
        .id("\(course.id.uuidString)-\(reloadToken.uuidString)-\(browserProfile.rawValue)")
    }
}

private final class WeakScriptMessageDelegate: NSObject, WKScriptMessageHandler {
    weak var delegate: WKScriptMessageHandler?

    init(_ delegate: WKScriptMessageHandler) {
        self.delegate = delegate
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        delegate?.userContentController(userContentController, didReceive: message)
    }
}

@MainActor
private func makeConfiguration(
    runtime: SCORMRuntimeController
) -> WKWebViewConfiguration {
    let contentController = WKUserContentController()
    let bridgeScript = WKUserScript(
        source: runtime.makeBridgeScript(),
        injectionTime: .atDocumentStart,
        forMainFrameOnly: false
    )
    contentController.addUserScript(bridgeScript)
    contentController.add(WeakScriptMessageDelegate(runtime), name: "localCourseSCORM")

    let configuration = WKWebViewConfiguration()
    configuration.userContentController = contentController
    configuration.preferences.javaScriptCanOpenWindowsAutomatically = true
    configuration.websiteDataStore = .default()
    configuration.mediaTypesRequiringUserActionForPlayback = []
    #if os(iOS)
    configuration.allowsInlineMediaPlayback = true
    #endif
    return configuration
}

@MainActor
final class CourseWebViewCoordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
    func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction
    ) async -> WKNavigationActionPolicy {
        guard let url = navigationAction.request.url else {
            return .allow
        }

        let opensMainFrame = navigationAction.targetFrame?.isMainFrame == true
        if navigationAction.navigationType == .linkActivated,
           opensMainFrame,
           openExternally(url) {
            return .cancel
        }

        return .allow
    }

    func webView(
        _ webView: WKWebView,
        createWebViewWith configuration: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction,
        windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        guard navigationAction.targetFrame == nil,
              let url = navigationAction.request.url else {
            return nil
        }

        if !openExternally(url) {
            webView.load(navigationAction.request)
        }
        return nil
    }

    private func openExternally(_ url: URL) -> Bool {
        let supportedSchemes = ["http", "https", "mailto", "tel"]
        guard let scheme = url.scheme?.lowercased(), supportedSchemes.contains(scheme) else {
            return false
        }
        if ["127.0.0.1", "localhost"].contains(url.host?.lowercased() ?? "") {
            return false
        }

        #if os(macOS)
        return NSWorkspace.shared.open(url)
        #else
        UIApplication.shared.open(url)
        return true
        #endif
    }
}

#if os(macOS)
struct PlatformCourseWebView: NSViewRepresentable {
    let course: Course
    @ObservedObject var runtime: SCORMRuntimeController
    let reloadToken: UUID
    let browserProfile: BrowserProfile

    func makeCoordinator() -> CourseWebViewCoordinator {
        CourseWebViewCoordinator()
    }

    func makeNSView(context: Context) -> WKWebView {
        let webView = WKWebView(
            frame: .zero,
            configuration: makeConfiguration(runtime: runtime)
        )
        webView.allowsMagnification = true
        webView.allowsBackForwardNavigationGestures = true
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        load(webView)
        return webView
    }

    func updateNSView(_ webView: WKWebView, context: Context) {}

    private func load(_ webView: WKWebView) {
        do {
            let url = try CourseHTTPServer.shared.launchURL(for: course, runtime: runtime)
            webView.load(URLRequest(url: url))
        } catch {
            runtime.errorMessage = error.localizedDescription
        }
    }

}

#if !APPSTORE
struct ChromiumCourseWebView: NSViewRepresentable {
    let course: Course
    @ObservedObject var runtime: SCORMRuntimeController

    func makeNSView(context: Context) -> LCChromiumView {
        do {
            let url = try CourseHTTPServer.shared.launchURL(for: course, runtime: runtime)
            return LCChromiumView(frame: .zero, url: url)
        } catch {
            runtime.errorMessage = error.localizedDescription
            let message = error.localizedDescription.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "Chromium error"
            let url = URL(string: "data:text/plain;charset=utf-8,\(message)")!
            return LCChromiumView(frame: .zero, url: url)
        }
    }

    func updateNSView(_ nsView: LCChromiumView, context: Context) {}

    static func dismantleNSView(_ nsView: LCChromiumView, coordinator: Void) {
        nsView.closeBrowser()
    }
}
#endif
#else
struct PlatformCourseWebView: UIViewRepresentable {
    let course: Course
    @ObservedObject var runtime: SCORMRuntimeController
    let reloadToken: UUID
    let browserProfile: BrowserProfile

    func makeCoordinator() -> CourseWebViewCoordinator {
        CourseWebViewCoordinator()
    }

    func makeUIView(context: Context) -> WKWebView {
        let webView = WKWebView(
            frame: .zero,
            configuration: makeConfiguration(runtime: runtime)
        )
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.scrollView.bounces = false
        load(webView)
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {}

    private func load(_ webView: WKWebView) {
        do {
            let url = try CourseHTTPServer.shared.launchURL(for: course, runtime: runtime)
            webView.load(URLRequest(url: url))
        } catch {
            runtime.errorMessage = error.localizedDescription
        }
    }

}
#endif
