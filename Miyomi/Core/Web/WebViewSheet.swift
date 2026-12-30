import SwiftUI
import WebKit

/// In-app browser mirroring Miyomi Android's WebViewActivity for source auth/cookies.
struct WebViewSheet: View {
    let url: URL
    let title: String

    @Environment(\.dismiss) private var dismiss
    @State private var currentURL: URL

    init(url: URL, title: String = "WebView") {
        self.url = url
        self.title = title
        _currentURL = State(initialValue: url)
    }

    var body: some View {
        NavigationStack {
            MiyomiWebView(url: url, currentURL: $currentURL)
                .ignoresSafeArea(edges: .bottom)
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Done") { dismiss() }
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        ShareLink(item: currentURL)
                    }
                }
        }
    }
}

private struct MiyomiWebView: UIViewRepresentable {
    let url: URL
    @Binding var currentURL: URL

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        let webView = WKWebView(frame: .zero, configuration: config)
        webView.customUserAgent = ExtensionHTTP.browserUserAgent
        webView.navigationDelegate = context.coordinator
        webView.load(URLRequest(url: url))
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    final class Coordinator: NSObject, WKNavigationDelegate {
        let parent: MiyomiWebView

        init(_ parent: MiyomiWebView) {
            self.parent = parent
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            if let url = webView.url {
                parent.currentURL = url
            }
            // Mirror cookies into shared URLSession storage for JS extensions.
            webView.configuration.websiteDataStore.httpCookieStore.getAllCookies { cookies in
                for cookie in cookies {
                    HTTPCookieStorage.shared.setCookie(cookie)
                }
            }
        }
    }
}
