// 5 hurtige tryk i øverste højre hjørne = tilbage til Bio, fra låseskærm, Noter og Google.
// Lytter på hele vinduet uden at stjæle trykket (cancelsTouchesInView = false), så knapper og
// websider under hjørnet virker som normalt. Virker derfor også oven på Googles side og Noters knapper.
import UIKit

@MainActor
final class CornerExit: NSObject, UIGestureRecognizerDelegate {
    static let shared = CornerExit()
    private weak var app: AppState?
    private var taps: [Date] = []

    /// Hjørnet: 110 × 120 pt øverst til højre (statuslinjen og lidt under)
    static let size = CGSize(width: 110, height: 120)

    func install(_ app: AppState) {
        self.app = app
        guard let win = UIApplication.shared.connectedScenes
            .compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first else { return }
        if win.gestureRecognizers?.contains(where: { $0.name == "bio.cornerExit" }) == true { return }
        let g = UITapGestureRecognizer(target: self, action: #selector(tapped(_:)))
        g.name = "bio.cornerExit"
        g.cancelsTouchesInView = false
        g.delaysTouchesBegan = false
        g.delaysTouchesEnded = false
        g.delegate = self
        win.addGestureRecognizer(g)
    }

    @objc private func tapped(_ g: UITapGestureRecognizer) {
        guard let app, app.lockOpen || app.notesOpen || app.googleOpen, let v = g.view else { taps = []; return }
        let p = g.location(in: v)
        guard p.x > v.bounds.width - Self.size.width, p.y < Self.size.height else { taps = []; return }
        let now = Date()
        taps = taps.filter { now.timeIntervalSince($0) < 2.5 } + [now]
        if taps.count >= 5 {
            taps = []
            app.lockOpen = false
            app.notesOpen = false
            app.googleOpen = false
        }
    }

    nonisolated func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
    nonisolated func gestureRecognizer(_ g: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool { true }
}
