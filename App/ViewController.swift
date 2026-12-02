import UIKit
import WebKit
import AVFoundation

class ViewController: UIViewController, WKScriptMessageHandler {
    private var webView: WKWebView!
    private let soft = UIImpactFeedbackGenerator(style: .soft)
    private let medium = UIImpactFeedbackGenerator(style: .medium)
    private var player: AVAudioPlayer?
    private var volum: Float = 0.6

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(red: 0.545, green: 0.039, blue: 0.165, alpha: 1)

        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        // Canale prin care pagina cere vibratii si controleaza muzica
        config.userContentController.add(self, name: "haptic")
        config.userContentController.add(self, name: "music")

        webView = WKWebView(frame: .zero, configuration: config)
        webView.translatesAutoresizingMaskIntoConstraints = false
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.scrollView.backgroundColor = .clear
        webView.scrollView.bounces = false
        webView.scrollView.isScrollEnabled = false
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        view.addSubview(webView)

        NSLayoutConstraint.activate([
            webView.topAnchor.constraint(equalTo: view.topAnchor),
            webView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            webView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: view.trailingAnchor)
        ])

        soft.prepare()
        medium.prepare()

        // Muzica poate continua si cand iese din aplicatie
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [.mixWithOthers])
        try? AVAudioSession.sharedInstance().setActive(true)

        // Muzica se reda nativ, ca volumul sa poata fi reglat de pe iPhone
        if let muzicaUrl = Bundle.main.url(forResource: "muzica", withExtension: "mp3", subdirectory: "www") {
            player = try? AVAudioPlayer(contentsOf: muzicaUrl)
            player?.numberOfLoops = -1
            player?.volume = volum
            player?.prepareToPlay()
        }

        if let url = Bundle.main.url(forResource: "index", withExtension: "html", subdirectory: "www") {
            webView.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        }
    }

    func userContentController(_ userContentController: WKUserContentController,
                               didReceive message: WKScriptMessage) {
        guard let cmd = message.body as? String else { return }

        if message.name == "haptic" {
            if cmd == "medium" {
                medium.impactOccurred()
                medium.prepare()
            } else {
                soft.impactOccurred()
                soft.prepare()
            }
        } else if message.name == "music" {
            if cmd == "play" {
                if let p = player, !p.isPlaying { p.play() }
            } else if cmd == "pause" {
                player?.pause()
            } else if cmd.hasPrefix("vol:"), let v = Float(cmd.dropFirst(4)) {
                volum = max(0, min(1, v))
                player?.volume = volum
            }
        }
    }

    override var prefersStatusBarHidden: Bool { true }
    override var prefersHomeIndicatorAutoHidden: Bool { true }
}
