// Fake Google i en falsk Safari: Googles mobil-forside (fra Thyxo/FakeGoogle) i en ægte WKWebView
// med Safaris bundlinje (iOS 26). Tilskueren søger; Bio får ordet og afslører, og siden går videre
// til den ægte Google-søgning, så alt bagefter er ægte. Ud: 5 tryk øverst til højre / hold øverst til venstre.
import SwiftUI
import WebKit

struct GoogleView: View {
    @Environment(AppState.self) private var app
    @State private var model = BrowserModel()

    var body: some View {
        ZStack(alignment: .bottom) {
            Color(red: 0.133, green: 0.141, blue: 0.161).ignoresSafeArea()
            BrowserWebView(model: model, app: app)
                .ignoresSafeArea()
            bottomBar
                .ignoresSafeArea(.keyboard)
        }
        .overlay(alignment: .top) {
            SecretExitZones(show: app.s.lockShowZones) { app.googleOpen = false }
        }
        .preferredColorScheme(.dark)
        .statusBarHidden(false)
        .onAppear { app.googleShown(true) }
        .onDisappear { app.googleShown(false) }
    }

    /// Safari iOS 26 (kompakt): tilbage · adressefelt · mere
    private var bottomBar: some View {
        HStack(spacing: 10) {
            Button { model.web?.goBack() } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 19, weight: .medium))
                    .foregroundStyle(model.canBack ? .white : Color(white: 0.4))
                    .frame(width: 48, height: 48)
                    .safariGlass(Circle())
            }
            .disabled(!model.canBack)

            Button { model.web?.reload() } label: {
                HStack(spacing: 8) {
                    Image(systemName: "line.3.horizontal.decrease")
                        .font(.system(size: 15, weight: .medium))
                    Spacer(minLength: 0)
                    Text(model.host)
                        .font(.system(size: 16, weight: .medium))
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    Image(systemName: model.loading ? "xmark" : "arrow.clockwise")
                        .font(.system(size: 15, weight: .medium))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 16)
                .frame(height: 48)
                .safariGlass(Capsule())
            }

            Menu {
                Button { } label: { Label("Del", systemImage: "square.and.arrow.up") }
                Button { } label: { Label("Tilføj bogmærke", systemImage: "book") }
                Button { } label: { Label("Ny fane", systemImage: "plus.square.on.square") }
                Button { } label: { Label("Faner", systemImage: "square.on.square") }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 48, height: 48)
                    .safariGlass(Circle())
            }
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 16)
        .padding(.bottom, 2)
    }
}

@Observable
final class BrowserModel {
    @ObservationIgnored weak var web: WKWebView?
    var host = "google.com"
    var canBack = false
    var loading = false
}

private struct BrowserWebView: UIViewRepresentable {
    let model: BrowserModel
    let app: AppState

    func makeCoordinator() -> Coordinator { Coordinator(app: app, model: model) }

    func makeUIView(context: Context) -> WKWebView {
        let cfg = WKWebViewConfiguration()
        cfg.websiteDataStore = .nonPersistent()          // ingen spor af tidligere søgninger
        cfg.userContentController.add(context.coordinator, name: "bio")
        cfg.allowsInlineMediaPlayback = true
        let wv = WKWebView(frame: .zero, configuration: cfg)
        wv.customUserAgent = Instagram.userAgent          // Safari på iPhone
        wv.allowsBackForwardNavigationGestures = true
        wv.isOpaque = false
        wv.backgroundColor = UIColor(red: 0.133, green: 0.141, blue: 0.161, alpha: 1)
        wv.scrollView.contentInset.bottom = 64
        wv.scrollView.verticalScrollIndicatorInsets.bottom = 64
        model.web = wv
        context.coordinator.observe(wv)
        if let url = Bundle.main.url(forResource: "google", withExtension: "html") {
            wv.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        }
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

        init(app: AppState, model: BrowserModel) {
            self.app = app
            self.model = model
        }

        func observe(_ wv: WKWebView) {
            tokens = [
                wv.observe(\.url, options: [.initial, .new]) { [weak self] w, _ in
                    let host = w.url?.isFileURL == false ? (w.url?.host ?? "") : "google.com"
                    let h = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
                    DispatchQueue.main.async { self?.model.host = h.isEmpty ? "google.com" : h }
                },
                wv.observe(\.canGoBack, options: [.initial, .new]) { [weak self] w, _ in
                    DispatchQueue.main.async { self?.model.canBack = w.canGoBack }
                },
                wv.observe(\.isLoading, options: [.initial, .new]) { [weak self] w, _ in
                    DispatchQueue.main.async { self?.model.loading = w.isLoading }
                },
            ]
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
