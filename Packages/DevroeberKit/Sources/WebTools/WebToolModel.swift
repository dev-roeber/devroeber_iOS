import SwiftUI
import WebKit
import Core
import ToolKit

/// Zustand einer Web-Ansicht. Hält das WKWebView, übernimmt die Hub-Sitzung und
/// meldet bei abgelaufener Sitzung still neu an, statt die Web-Login-Seite zu zeigen.
@MainActor
@Observable
final class WebToolModel {
    let descriptor: ToolDescriptor
    let context: ToolContext
    let webView: WKWebView

    var isLoading = false
    var canGoBack = false
    var canGoForward = false
    var errorMessage: String?
    var downloadedFile: DownloadedFile?
    /// HTTP-Problem der Hauptseite (403, 502 …), zeigt den passenden Zustand über der Seite.
    var httpProblem: HTTPProblem?

    @ObservationIgnored private var coordinator: WebToolCoordinator?
    @ObservationIgnored private var lastSilentRelogin: Date?
    @ObservationIgnored private var didStart = false

    init(descriptor: ToolDescriptor, context: ToolContext) {
        self.descriptor = descriptor
        self.context = context

        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .default()
        configuration.allowsInlineMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = []
        configuration.applicationNameForUserAgent = "devroeberApp/0.1"
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.allowsBackForwardNavigationGestures = true
        webView.isInspectable = true
        self.webView = webView

        let coordinator = WebToolCoordinator(model: self)
        self.coordinator = coordinator
        webView.navigationDelegate = coordinator
        webView.uiDelegate = coordinator
    }

    /// Erstes Laden: Cookies aus der App-Sitzung übernehmen, dann Tool-URL öffnen.
    func start() async {
        guard !didStart else { return }
        didStart = true
        await CookieBridge.copySharedCookies(into: webView.configuration.websiteDataStore.httpCookieStore)
        webView.load(URLRequest(url: descriptor.url))
    }

    /// Von den Navigation-Delegates aufgerufen (statt KVO, Swift-6-sicher).
    func syncNavigationState() {
        isLoading = webView.isLoading
        canGoBack = webView.canGoBack
        canGoForward = webView.canGoForward
    }

    /// Text für die Diktat-Zusammenfassung: markierter Text, sonst der sichtbare Seitentext.
    func transcriptText() async -> String {
        let script = "(window.getSelection && window.getSelection().toString().trim()) || document.body.innerText"
        let result = try? await webView.evaluateJavaScript(script)
        return (result as? String) ?? ""
    }

    /// Tasten und Ablage für noVNC (Windows-VM, Firefox, Design 8.9). Klickt die Schaltflächen der
    /// noVNC-Oberfläche (vnc.html, IDs `noVNC_*`). Gibt `false` zurück, wenn die Seite sie nicht hat.
    func noVNC(_ key: NoVNCKey) async -> Bool {
        let script: String
        switch key {
        case .pasteText(let text):
            let data = (try? JSONSerialization.data(withJSONObject: [text])) ?? Data("[\"\"]".utf8)
            let literal = String(decoding: data, as: UTF8.self)
            script = """
            (function(){var t=document.getElementById('noVNC_clipboard_text');if(!t)return false;\
            t.value=\(literal)[0];t.dispatchEvent(new Event('change'));return true;})()
            """
        default:
            script = "(function(){var b=document.getElementById('\(key.buttonID)');if(!b)return false;b.click();return true;})()"
        }
        let result = try? await webView.evaluateJavaScript(script)
        return (result as? Bool) ?? false
    }

    func reload() {
        errorMessage = nil
        if webView.url == nil {
            webView.load(URLRequest(url: descriptor.url))
        } else {
            webView.reload()
        }
    }

    /// Die Web-Oberfläche wollte auf die Hub-Login-Seite: still neu anmelden und Ziel erneut laden.
    func handleSessionExpired(returnTo url: URL) async {
        if let lastSilentRelogin, Date().timeIntervalSince(lastSilentRelogin) < 30 {
            errorMessage = "Sitzung abgelaufen. Bitte in den Einstellungen ab- und wieder anmelden."
            return
        }
        lastSilentRelogin = Date()
        do {
            try await context.api.reauthenticate()
            await CookieBridge.copySharedCookies(into: webView.configuration.websiteDataStore.httpCookieStore)
            webView.load(URLRequest(url: url))
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func isHubLoginPage(_ url: URL) -> Bool {
        url.host == context.environment.baseURL.host && url.path == "/login"
    }

    /// Ziel nach dem Login: der `next`-Parameter der Login-Seite, sonst die Tool-Startseite.
    func returnURL(fromLoginURL url: URL) -> URL {
        let next = URLComponents(url: url, resolvingAgainstBaseURL: false)?
            .queryItems?.first { $0.name == "next" }?.value
        if let next, next.hasPrefix("/"), !next.hasPrefix("//") {
            return context.environment.url(for: next.components(separatedBy: "?").first ?? next)
        }
        return descriptor.url
    }

    func fail(_ error: Error) {
        let nsError = error as NSError
        // Abbrüche durch neue Navigation und unsere eigene Login-Umleitung sind keine Fehler.
        if nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled { return }
        if nsError.domain == "WebKitErrorDomain" && nsError.code == 102 { return }
        if descriptor.scope == .tailnet {
            errorMessage = "\(error.localizedDescription)\n\nDieses Tool ist nur im Tailnet erreichbar. Ist Tailscale auf dem iPhone aktiv?"
        } else {
            errorMessage = error.localizedDescription
        }
    }
}

enum HTTPProblem: Equatable {
    case forbidden
    case badGateway(Int)

    init?(status: Int) {
        switch status {
        case 403: self = .forbidden
        case 502, 503, 504: self = .badGateway(status)
        default: return nil
        }
    }
}

struct DownloadedFile: Identifiable {
    let id = UUID()
    let url: URL
}

@MainActor
enum CookieBridge {
    /// Übernimmt die Cookies aus dem App-Netzwerkstack (Login) in den WebKit-Speicher.
    static func copySharedCookies(into store: WKHTTPCookieStore) async {
        for cookie in HTTPCookieStorage.shared.cookies ?? [] {
            await store.setCookie(cookie)
        }
    }
}

/// Tasten der noVNC-Leiste.
enum NoVNCKey: Equatable {
    case ctrlAltDel, keyboard, escape, tab
    case pasteText(String)

    var buttonID: String {
        switch self {
        case .ctrlAltDel: "noVNC_send_ctrl_alt_del_button"
        case .keyboard: "noVNC_keyboard_button"
        case .escape: "noVNC_send_esc_button"
        case .tab: "noVNC_send_tab_button"
        case .pasteText: "noVNC_clipboard_text"
        }
    }
}
