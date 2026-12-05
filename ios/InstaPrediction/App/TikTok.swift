// TikTok via din egen login-session.
//
// TikTok har ingen API til at skrive i bioen, og deres web-kald skal signeres af deres egen JavaScript.
// Derfor gør Bio det samme som dig på tiktok.com: en usynlig browser (samme cookies som login-vinduet,
// computer-udgaven af siden) åbner din profil, trykker "Rediger profil", skriver bioen og trykker "Gem".
// Knapperne findes via TikToks data-e2e-navne og knaptekster. Ændrer TikTok siden, skal JS'en rettes.
// Kræver at Bio er åben (JavaScript kører ikke, når telefonen er låst).
import Foundation
import UIKit
import WebKit

enum TTError: LocalizedError {
    case notLoggedIn
    case noUser
    case step(String)
    case load(String)

    var errorDescription: String? {
        switch self {
        case .notLoggedIn: "Ikke logget ind på TikTok."
        case .noUser: "Kender ikke dit TikTok-brugernavn. Skriv det under ⚙︎ → TikTok."
        case .step(let s): "TikTok: fandt ikke \(s) på siden"
        case .load(let s): "TikTok: siden kunne ikke åbnes (\(s))"
        }
    }
}

@MainActor
final class TikTok: NSObject, WKNavigationDelegate {
    /// Computer-udgaven af tiktok.com (mobil-siden har ikke "Rediger profil"). Samme i login og kald.
    static let userAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.6 Safari/605.1.15"
    static let loginURL = URL(string: "https://www.tiktok.com/login")!
    static let bioLimit = 80

    private var web: WKWebView?
    private var loadWaiters: [CheckedContinuation<Void, Error>] = []
    private var store: WKHTTPCookieStore { WKWebsiteDataStore.default().httpCookieStore }

    // MARK: Session

    func cookies() async -> [HTTPCookie] {
        let now = Date()
        let all: [HTTPCookie] = await withCheckedContinuation { cont in
            store.getAllCookies { cont.resume(returning: $0) }
        }
        var tt = all.filter { $0.domain.hasSuffix("tiktok.com") && ($0.expiresDate.map { $0 > now } ?? true) }
        if tt.contains(where: Self.isSession) {
            CookieVault.save(tt, as: "tiktok")
        } else if let saved = CookieVault.load(as: "tiktok"), saved.contains(where: Self.isSession) {
            for c in saved {
                await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in store.setCookie(c) { cont.resume() } }
            }
            tt = saved
        }
        return tt
    }

    private static func isSession(_ c: HTTPCookie) -> Bool {
        (c.name == "sessionid" || c.name == "sessionid_ss" || c.name == "sid_tt") && !c.value.isEmpty
    }

    func isLoggedIn() async -> Bool { await cookies().contains(where: Self.isSession) }

    func logout() async {
        CookieVault.clear(as: "tiktok")
        let ds = WKWebsiteDataStore.default()
        let types = WKWebsiteDataStore.allWebsiteDataTypes()
        let records: [WKWebsiteDataRecord] = await withCheckedContinuation { cont in
            ds.fetchDataRecords(ofTypes: types) { cont.resume(returning: $0) }
        }
        let mine = records.filter { $0.displayName.contains("tiktok") }
        await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
            ds.removeData(ofTypes: types, for: mine) { cont.resume() }
        }
        web?.removeFromSuperview()
        web = nil
    }

    // MARK: Usynlig browser

    private func browser() -> WKWebView {
        if let web { return web }
        let cfg = WKWebViewConfiguration()
        cfg.websiteDataStore = .default()
        let wv = WKWebView(frame: CGRect(x: 0, y: 0, width: 1280, height: 900), configuration: cfg)
        wv.customUserAgent = Self.userAgent
        wv.navigationDelegate = self
        wv.alpha = 0.01
        wv.isUserInteractionEnabled = false
        // Skal sidde i et vindue, ellers sover JavaScript og React tegner ikke siden
        if let win = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first {
            win.insertSubview(wv, at: 0)
        }
        web = wv
        return wv
    }

    private func open(_ url: URL) async throws {
        let wv = browser()
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            loadWaiters.append(cont)
            wv.load(URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 25))
        }
    }

    nonisolated func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        MainActor.assumeIsolated { finishLoad(nil) }
    }
    nonisolated func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        MainActor.assumeIsolated { finishLoad(error) }
    }
    nonisolated func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        MainActor.assumeIsolated { finishLoad(error) }
    }

    private func finishLoad(_ error: Error?) {
        let w = loadWaiters
        loadWaiters = []
        for c in w {
            if let error, (error as NSError).code != NSURLErrorCancelled { c.resume(throwing: TTError.load(error.localizedDescription)) } else { c.resume() }
        }
    }

    private func run(_ js: String, _ args: [String: Any] = [:]) async throws -> [String: Any] {
        let wv = browser()
        let r = try await wv.callAsyncJavaScript(js, arguments: args, in: nil, contentWorld: .page)
        return r as? [String: Any] ?? [:]
    }

    // MARK: Profil

    /// Brugernavn og bio fra sidens egne data (__UNIVERSAL_DATA_FOR_REHYDRATION__)
    private static let readJS = """
    const sleep = (ms) => new Promise(r => setTimeout(r, ms));
    for (let i = 0; i < 40; i++) {
      const el = document.getElementById('__UNIVERSAL_DATA_FOR_REHYDRATION__');
      if (el) {
        try {
          const d = JSON.parse(el.textContent).__DEFAULT_SCOPE__ || {};
          const me = (d['webapp.app-context'] || {}).user || {};
          const u = ((d['webapp.user-detail'] || {}).userInfo || {}).user || {};
          return { me: me.uniqueId || '', user: u.uniqueId || '', sig: u.signature ?? null };
        } catch (e) { return { err: String(e) }; }
      }
      await sleep(250);
    }
    return { err: 'ingen data' };
    """

    /// Dit brugernavn (fra forsiden, når du er logget ind)
    func username() async throws -> String {
        guard await isLoggedIn() else { throw TTError.notLoggedIn }
        try await open(URL(string: "https://www.tiktok.com/foryou")!)
        let r = try await run(Self.readJS)
        let me = r["me"] as? String ?? ""
        if !me.isEmpty { return me }
        // Reserve: tiktok.com/profile sender dig videre til din egen side (/@brugernavn)
        try await open(URL(string: "https://www.tiktok.com/profile")!)
        for _ in 0..<20 {
            if let path = web?.url?.path, path.hasPrefix("/@") {
                let name = String(path.dropFirst(2)).split(separator: "/").first.map(String.init) ?? ""
                if !name.isEmpty { return name }
            }
            try? await Task.sleep(nanoseconds: 300_000_000)
        }
        let r2 = try await run(Self.readJS)
        if let u = r2["user"] as? String, !u.isEmpty { return u }
        throw TTError.noUser
    }

    /// Bioen på din profil lige nu
    func bio(user: String) async throws -> String {
        try await open(profileURL(user))
        let r = try await run(Self.readJS)
        if let sig = r["sig"] as? String { return sig }
        throw TTError.step("bioen (\(r["err"] as? String ?? "?"))")
    }

    /// Åbn profilen i forvejen, så afsløringen går hurtigere
    func prepare(user: String) {
        guard !user.isEmpty else { return }
        Task { try? await open(profileURL(user)) }
    }

    private func profileURL(_ user: String) -> URL {
        let u = user.hasPrefix("@") ? String(user.dropFirst()) : user
        return URL(string: "https://www.tiktok.com/@\(u.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? u)")!
    }

    /// "Rediger profil" → bio → "Gem", som når du selv gør det på tiktok.com
    private static let editJS = """
    const sleep = (ms) => new Promise(r => setTimeout(r, ms));
    async function waitFor(fn, ms) { const t = Date.now(); while (Date.now() - t < ms) { const v = fn(); if (v) return v; await sleep(200); } return null; }
    const txt = (e) => (e.innerText || e.textContent || '').trim();
    const byText = (sel, re) => [...document.querySelectorAll(sel)].find(e => re.test(txt(e)));
    const open = await waitFor(() =>
      document.querySelector('[data-e2e="edit-profile-entrance"]') ||
      byText('button, div[role="button"]', /^(Edit profile|Rediger profil)$/i), 15000);
    if (!open) return { ok: false, step: 'knappen "Rediger profil"' };
    open.click();
    const ta = await waitFor(() =>
      document.querySelector('[data-e2e="edit-profile-bio-input"]') ||
      document.querySelector('[role="dialog"] textarea') ||
      document.querySelector('textarea'), 10000);
    if (!ta) return { ok: false, step: 'bio-feltet' };
    if (ta.value === bio) {
      const cancel = byText('[role="dialog"] button, button', /^(Cancel|Annuller)$/i); if (cancel) cancel.click();
      return { ok: true, same: true };
    }
    const setter = Object.getOwnPropertyDescriptor(HTMLTextAreaElement.prototype, 'value').set;
    ta.focus();
    setter.call(ta, bio);
    ta.dispatchEvent(new Event('input', { bubbles: true }));
    ta.dispatchEvent(new Event('change', { bubbles: true }));
    await sleep(300);
    const save = await waitFor(() => {
      const b = document.querySelector('[data-e2e="edit-profile-save"]') ||
                byText('[role="dialog"] button, button', /^(Save|Gem)$/i);
      return b && !b.disabled && b.getAttribute('aria-disabled') !== 'true' ? b : null;
    }, 6000);
    if (!save) return { ok: false, step: 'knappen "Gem"' };
    save.click();
    const closed = await waitFor(() => !document.querySelector('[data-e2e="edit-profile-save"]') && !document.querySelector('[role="dialog"] textarea'), 8000);
    return { ok: true, closed: !!closed };
    """

    /// Skriv bioen. Returnerer om den kunne bekræftes bagefter.
    func setBio(_ text: String, user: String) async throws -> Bool {
        guard await isLoggedIn() else { throw TTError.notLoggedIn }
        guard !user.isEmpty else { throw TTError.noUser }
        let wv = browser()
        if wv.url?.path.lowercased() != profileURL(user).path.lowercased() || wv.isLoading {
            try await open(profileURL(user))
        }
        let r = try await run(Self.editJS, ["bio": text])
        guard r["ok"] as? Bool == true else { throw TTError.step(r["step"] as? String ?? "?") }
        let now = (try? await bio(user: user)) ?? ""
        return now.trimmingCharacters(in: .whitespacesAndNewlines) == text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
