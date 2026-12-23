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
            VStack(spacing: 0) {
                if app.s.googleBanner && model.isHome { SmartBanner() }
                BrowserWebView(model: model, app: app)
                    .ignoresSafeArea(edges: .bottom)
            }
            if model.keyboard > 0 {
                keyboardPill
                    // Målt i ægte Safari: pillens bund flugter med tastaturets top (inkl. ˄ ˅ ✓-linjen).
                    // Tastaturets højde er fra skærmens bund, så den sikre zone i bunden må ikke lægges oveni.
                    .padding(.bottom, model.keyboard)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    .ignoresSafeArea(edges: .bottom)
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
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(Color(white: 0.957))
            .padding(.horizontal, 18)
            .frame(height: 32)
            .safariGlass(Capsule())
    }
}

@Observable
final class BrowserModel {
    @ObservationIgnored weak var web: WKWebView?
    var host = "google.com"
    var query = ""
    var isHome = true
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
      // Logget ud er "Log ind"-knappen bred, så Google bryder "BILLEDER" ned under "ALLE". Hold fanerne på én linje.
      const fixTabs = () => {
        const els = [...document.querySelectorAll('a, span, div')].filter(e => e.children.length === 0);
        const a = els.find(e => /^(ALLE|ALL)$/.test((e.textContent || '').trim()));
        const b = els.find(e => /^(BILLEDER|IMAGES)$/.test((e.textContent || '').trim()));
        if (!a || !b) return;
        let p = a.parentElement;
        while (p && !p.contains(b)) p = p.parentElement;
        if (!p) return;
        for (let n = a; n && n !== p.parentElement; n = n.parentElement) { n.style.whiteSpace = 'nowrap'; }
        for (let n = b; n && n !== p.parentElement; n = n.parentElement) { n.style.whiteSpace = 'nowrap'; }
        p.style.display = 'flex'; p.style.flexWrap = 'nowrap'; p.style.alignItems = 'center';
        [...p.children].forEach(c => { c.style.flexShrink = '0'; });
      };
      fixTabs(); setTimeout(fixTabs, 300); setTimeout(fixTabs, 1200);
      document.addEventListener('submit', (e) => { const el = e.target && e.target.querySelector && e.target.querySelector('[name=q]'); if (el && el.value.trim()) post('search', el.value); }, true);
    })();
    """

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
        cfg.allowsInlineMediaPlayback = true
        let wv = WKWebView(frame: .zero, configuration: cfg)
        wv.customUserAgent = GoogleBrowser.userAgent
        wv.allowsBackForwardNavigationGestures = true
        wv.overrideUserInterfaceStyle = .dark
        // Som Safari: siden går helt ned bag bundlinjen, og en side der passer til skærmen kan ikke rulles/hoppe
        wv.scrollView.alwaysBounceVertical = false
        wv.scrollView.alwaysBounceHorizontal = false
        wv.scrollView.contentInsetAdjustmentBehavior = .never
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
                wv.scrollView.observe(\.contentSize, options: [.new]) { sv, _ in
                    DispatchQueue.main.async {
                        let scrollable = sv.contentSize.height > sv.bounds.height + 1
                        sv.bounces = scrollable
                        sv.contentInset.bottom = scrollable ? 70 : 0   // lange sider kan rulles fri af bundlinjen
                    }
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
            model.isHome = host.contains("google.") && (url.path.isEmpty || url.path == "/" || url.path == "/webhp")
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

/// Safaris "Åbn i appen Google"-banner (vises af Safari, når Google-appen er installeret). Ligger over siden,
/// så siden bliver kortere og ikke kan rulles, præcis som i Safari.
private struct SmartBanner: View {
    var body: some View {
        HStack(spacing: 10) {
            Group {
                if let img = UIImage(named: "google-app-icon.png") ?? UIImage(named: "google-app-icon") {
                    Image(uiImage: img).resizable()
                } else {
                    Color.white
                }
            }
            .frame(width: 29, height: 29)
            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            VStack(alignment: .leading, spacing: 1) {
                Text("Google").font(.system(size: 15, weight: .semibold)).foregroundStyle(.white)
                Text("Åbn i appen Google").font(.system(size: 13)).foregroundStyle(Color(white: 0.64))
            }
            Spacer()
            Text("ÅBN")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .frame(height: 30)
                .background(Capsule().fill(Color(red: 0.17, green: 0.55, blue: 1.0)))
        }
        .padding(.horizontal, 16)
        .frame(height: 56)
        .overlay(alignment: .bottom) { Rectangle().fill(Color.white.opacity(0.14)).frame(height: 0.5) }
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
