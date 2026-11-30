// Fake Google = den ægte google.com i en falsk Safari (iOS 26). Siden er Googles egen, så den er 1:1
// (fokus-skærm, forslag, resultater, mørkt tema). Bio lytter kun med: et lille script sender det,
// der skrives i Googles søgefelt (name="q"), og søgninger fanges på adressen /search?q=…
// Safari-delene er efterlignet: bundlinjen (tilbage · adresse · ⋯), den lille "google.com"-pille over
// tastaturet og banneret "Åbn i appen Google". Ud: 5 tryk øverst til højre / hold øverst til venstre.
import SwiftUI
import WebKit

struct GoogleView: View {
    @Environment(AppState.self) private var app
    @State private var model = BrowserModel()

    var body: some View {
        ZStack(alignment: .bottom) {
            Color(red: 0.125, green: 0.129, blue: 0.141).ignoresSafeArea()
            BrowserWebView(model: model, app: app)
                .ignoresSafeArea()
            if model.keyboard > 0 {
                keyboardPill
                    .padding(.bottom, model.keyboard + 9)
                    .transition(.opacity)
            } else {
                bottomBar
                    .transition(.opacity)
            }
        }
        .ignoresSafeArea(.keyboard)
        .animation(.easeOut(duration: 0.2), value: model.keyboard > 0)
        .overlay(alignment: .top) {
            SecretExitZones(show: app.s.lockShowZones) { app.googleOpen = false }
        }
        .preferredColorScheme(.dark)
        .statusBarHidden(false)
        .onAppear { app.googleShown(true) }
        .onDisappear { app.googleShown(false) }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { n in
            guard let f = n.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else { return }
            let screen = UIScreen.main.bounds.height
            model.keyboard = max(0, screen - f.minY)
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            model.keyboard = 0
        }
    }

    // MARK: Safari-bundlinje (målt på iOS 26 Safari: 48 pt knapper, 34 pt fra kanten)

    private var bottomBar: some View {
        HStack(spacing: 9) {
            Button { model.web?.goBack() } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 20, weight: .regular))
                    .foregroundStyle(model.canBack ? .white : Color(white: 0.42))
                    .frame(width: 48, height: 48)
                    .safariGlass(Circle())
            }
            .disabled(!model.canBack)

            Button { if model.query.isEmpty { model.web?.reload() } } label: {
                HStack(spacing: 6) {
                    Image(systemName: "text.below.photo")
                        .font(.system(size: 17, weight: .regular))
                    Spacer(minLength: 0)
                    if model.query.isEmpty {
                        Text(model.host).font(.system(size: 17, weight: .medium)).lineLimit(1)
                        Spacer(minLength: 0)
                        Image(systemName: model.loading ? "xmark" : "arrow.clockwise")
                            .font(.system(size: 17, weight: .regular))
                    } else {
                        Image(systemName: "magnifyingglass").font(.system(size: 15, weight: .medium))
                        Text(model.query).font(.system(size: 17, weight: .medium)).lineLimit(1)
                        Spacer(minLength: 0)
                        Image(systemName: "mic").font(.system(size: 17, weight: .regular))
                    }
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 16)
                .frame(maxWidth: .infinity)
                .frame(height: 48)
                .safariGlass(Capsule())
            }

            Menu {
                Button { } label: { Label("Del", systemImage: "square.and.arrow.up") }
                Button { } label: { Label("Tilføj bogmærke", systemImage: "book") }
                Button { } label: { Label("Føj til favoritter", systemImage: "star") }
                Button { } label: { Label("Ny fane", systemImage: "plus.square.on.square") }
                Button { } label: { Label("Vis alle faner", systemImage: "square.on.square") }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 48, height: 48)
                    .safariGlass(Circle())
            }
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 34)
    }

    /// Når tastaturet er fremme, bliver adresselinjen til en lille pille over Safaris ˄ ˅ ✓-linje
    private var keyboardPill: some View {
        Text(model.host)
            .font(.system(size: 15, weight: .medium))
            .foregroundStyle(.white)
            .padding(.horizontal, 18)
            .frame(height: 31)
            .safariGlass(Capsule())
    }
}

@Observable
final class BrowserModel {
    @ObservationIgnored weak var web: WKWebView?
    var host = "google.com"
    var query = ""
    var canBack = false
    var loading = false
    var keyboard: CGFloat = 0
}

enum GoogleBrowser {
    static let home = URL(string: "https://www.google.com/?hl=da")!
    /// iOS 26 Safari (Apple har frosset OS-versionen til 18_6 i Safaris user agent)
    static let userAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_6 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Mobile/15E148 Safari/604.1"
    /// Egen, vedvarende browser-data (du kan logge ind på Google én gang, så avatar og mørkt tema er dine)
    static let storeID = UUID(uuidString: "6B1D9C2E-3F4A-4E8B-9C7D-0A1B2C3D4E5F")!
    static var store: WKWebsiteDataStore { WKWebsiteDataStore(forIdentifier: storeID) }

    static func clear() async {
        try? await WKWebsiteDataStore.remove(forIdentifier: storeID)
    }

    /// Lytter på Googles søgefelt (name="q") og sender til Bio
    static let listenJS = """
    (() => {
      if (window.__bio) return; window.__bio = 1;
      const post = (t, q) => { try { webkit.messageHandlers.bio.postMessage({ t, q }); } catch (e) {} };
      document.addEventListener('input', (e) => { const el = e.target; if (el && el.name === 'q') post('live', el.value || ''); }, true);
      document.addEventListener('submit', (e) => { const el = e.target && e.target.querySelector && e.target.querySelector('[name=q]'); if (el && el.value.trim()) post('search', el.value); }, true);
    })();
    """

    /// Safaris "Åbn i appen Google"-banner øverst på forsiden (som når Google-appen er installeret)
    static func bannerJS() -> String {
        let icon = (UIImage(named: "google-app-icon.png") ?? Bundle.main.url(forResource: "google-app-icon", withExtension: "png")
            .flatMap { UIImage(contentsOfFile: $0.path) })?.pngData()?.base64EncodedString() ?? ""
        return """
        (() => {
          if (location.pathname !== '/' || document.getElementById('__bioBanner')) return;
          const add = () => {
            if (!document.body || document.getElementById('__bioBanner')) return;
            const st = document.createElement('style');
            st.textContent = `#__bioBanner{display:flex;align-items:center;gap:10px;height:56px;padding:0 16px;
              font:-apple-system-body;font-family:-apple-system,system-ui;background:#202124;color:#fff;
              border-bottom:.5px solid rgba(255,255,255,.14);box-sizing:border-box;position:relative;z-index:9}
              #__bioBanner img{width:29px;height:29px;border-radius:7px}
              #__bioBanner .t{flex:1;line-height:1.15}#__bioBanner b{display:block;font-size:15px;font-weight:600}
              #__bioBanner span{font-size:13px;color:#a1a1a6}
              #__bioBanner a{background:#2c8cff;color:#fff;font-size:14px;font-weight:700;border-radius:15px;
              padding:6px 14px;text-decoration:none;letter-spacing:.3px}
              @media (prefers-color-scheme: light){#__bioBanner{background:#f6f6f6;color:#000;border-bottom-color:rgba(0,0,0,.12)}}`;
            document.head.appendChild(st);
            const b = document.createElement('div');
            b.id = '__bioBanner';
            b.innerHTML = '<img src="data:image/png;base64,\(icon)"><div class="t"><b>Google</b><span>Åbn i appen Google</span></div><a>ÅBN</a>';
            document.body.insertBefore(b, document.body.firstChild);
          };
          if (document.body) add(); else document.addEventListener('DOMContentLoaded', add);
        })();
        """
    }
}

private struct BrowserWebView: UIViewRepresentable {
    let model: BrowserModel
    let app: AppState

    func makeCoordinator() -> Coordinator { Coordinator(app: app, model: model) }

    func makeUIView(context: Context) -> WKWebView {
        let cfg = WKWebViewConfiguration()
        cfg.websiteDataStore = GoogleBrowser.store
        let ucc = cfg.userContentController
        ucc.add(context.coordinator, name: "bio")
        ucc.addUserScript(WKUserScript(source: GoogleBrowser.listenJS, injectionTime: .atDocumentEnd, forMainFrameOnly: true))
        if app.s.googleBanner {
            ucc.addUserScript(WKUserScript(source: GoogleBrowser.bannerJS(), injectionTime: .atDocumentEnd, forMainFrameOnly: true))
        }
        cfg.allowsInlineMediaPlayback = true
        let wv = WKWebView(frame: .zero, configuration: cfg)
        wv.customUserAgent = GoogleBrowser.userAgent
        wv.allowsBackForwardNavigationGestures = true
        wv.overrideUserInterfaceStyle = .dark
        wv.scrollView.contentInset.bottom = 70
        wv.scrollView.verticalScrollIndicatorInsets.bottom = 70
        model.web = wv
        context.coordinator.observe(wv)
        wv.load(URLRequest(url: GoogleBrowser.home))
        return wv
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    static func dismantleUIView(_ uiView: WKWebView, coordinator: Coordinator) {
        uiView.configuration.userContentController.removeScriptMessageHandler(forName: "bio")
        coordinator.tokens = []
    }

    final class Coordinator: NSObject, WKScriptMessageHandler {
        let app: AppState
        let model: BrowserModel
        var tokens: [NSKeyValueObservation] = []
        private var seen: Set<String> = []   // tilbage til en tidligere søgning sender ikke igen

        init(app: AppState, model: BrowserModel) {
            self.app = app
            self.model = model
        }

        func observe(_ wv: WKWebView) {
            tokens = [
                wv.observe(\.url, options: [.initial, .new]) { [weak self] w, _ in
                    DispatchQueue.main.async { self?.urlChanged(w.url) }
                },
                wv.observe(\.canGoBack, options: [.initial, .new]) { [weak self] w, _ in
                    DispatchQueue.main.async { self?.model.canBack = w.canGoBack }
                },
                wv.observe(\.isLoading, options: [.initial, .new]) { [weak self] w, _ in
                    DispatchQueue.main.async { self?.model.loading = w.isLoading }
                },
            ]
        }

        /// Adressen: vis domænet, eller søgningen på google.com/search (som Safari). Søgning = send.
        private func urlChanged(_ url: URL?) {
            guard let url else { return }
            let host = url.host ?? ""
            model.host = host.hasPrefix("www.") ? String(host.dropFirst(4)) : (host.isEmpty ? "google.com" : host)
            let q = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "q" }?.value ?? ""
            if host.contains("google."), url.path == "/search", !q.isEmpty {
                model.query = q
                if seen.insert(q).inserted {
                    Task { @MainActor in app.googleCaptured(q, why: "søgning") }
                }
            } else {
                model.query = ""
            }
        }

        func userContentController(_ ucc: WKUserContentController, didReceive message: WKScriptMessage) {
            guard let m = message.body as? [String: Any], let q = m["q"] as? String else { return }
            let kind = m["t"] as? String ?? ""
            Task { @MainActor in
                if kind == "search" { app.googleCaptured(q, why: "søgning") } else { app.googleTyped(q) }
            }
        }
    }
}

private extension View {
    @ViewBuilder
    func safariGlass<S: Shape>(_ shape: S) -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(.regular.interactive(), in: shape)
        } else {
            self.background(.ultraThinMaterial, in: shape)
        }
    }
}

/// Usynlige zoner over statuslinjen: 5 hurtige tryk øverst til højre eller hold øverst til venstre i 1 sek. = ud
struct SecretExitZones: View {
    let show: Bool
    let exit: () -> Void
    @State private var taps: [Date] = []

    var body: some View {
        HStack {
            Rectangle().fill(show ? Color.yellow.opacity(0.2) : Color.clear)
                .frame(width: 90, height: 56)
                .contentShape(Rectangle())
                .onLongPressGesture(minimumDuration: 1) { exit() }
            Spacer()
            Rectangle().fill(show ? Color.yellow.opacity(0.2) : Color.clear)
                .frame(width: 90, height: 56)
                .contentShape(Rectangle())
                .onTapGesture {
                    let now = Date()
                    taps = taps.filter { now.timeIntervalSince($0) < 2.5 } + [now]
                    if taps.count >= 5 { taps = []; exit() }
                }
        }
        .ignoresSafeArea(edges: .top)
    }
}
