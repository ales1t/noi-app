import UIKit
import WebKit
import AVFoundation
import UserNotifications

// O notificare programata, trimisa de pagina
struct NotifItem: Decodable {
    let id: String
    let t: String
    let b: String
    let y: Int
    let m: Int
    let d: Int
    let h: Int
    let mi: Int
}

class ViewController: UIViewController, WKScriptMessageHandler, UNUserNotificationCenterDelegate {
    private var webView: WKWebView!
    private let soft = UIImpactFeedbackGenerator(style: .soft)
    private let medium = UIImpactFeedbackGenerator(style: .medium)

    // Muzica de fundal
    private var player: AVAudioPlayer?
    private var volum: Float = 0.6
    private var eraPornita = false

    // Efecte sonore (cate 3 playere pentru fiecare, ca sa mearga apasari rapide)
    private var sfxPlayers: [String: [AVAudioPlayer]] = [:]
    private var sfxIndex: [String: Int] = [:]

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(red: 0.545, green: 0.039, blue: 0.165, alpha: 1)

        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        // Canale prin care pagina cere vibratii, muzica si efecte sonore
        config.userContentController.add(self, name: "haptic")
        config.userContentController.add(self, name: "music")
        config.userContentController.add(self, name: "sfx")
        config.userContentController.add(self, name: "notif")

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

        // Notificarile apar si cand aplicatia e deschisa
        UNUserNotificationCenter.current().delegate = self

        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [.mixWithOthers])
        try? AVAudioSession.sharedInstance().setActive(true)

        // Muzica se reda nativ, ca volumul sa poata fi reglat
        if let muzicaUrl = Bundle.main.url(forResource: "muzica", withExtension: "mp3", subdirectory: "www") {
            player = try? AVAudioPlayer(contentsOf: muzicaUrl)
            player?.numberOfLoops = -1
            player?.volume = volum
            player?.prepareToPlay()
        }

        // Efectele sonore (generate in Sfx.swift)
        for (nume, b64) in SfxData.base64 {
            guard let data = Data(base64Encoded: b64) else { continue }
            var lista: [AVAudioPlayer] = []
            for _ in 0..<3 {
                if let p = try? AVAudioPlayer(data: data, fileTypeHint: AVFileType.wav.rawValue) {
                    p.volume = 1.0
                    p.prepareToPlay()
                    lista.append(p)
                }
            }
            sfxPlayers[nume] = lista
        }

        // Muzica se opreste cand telefonul e stins sau aplicatia iese in fundal
        NotificationCenter.default.addObserver(self, selector: #selector(aplicatiaPlecata),
                                               name: UIApplication.didEnterBackgroundNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(aplicatiaRevenita),
                                               name: UIApplication.willEnterForegroundNotification, object: nil)

        if let url = Bundle.main.url(forResource: "index", withExtension: "html", subdirectory: "www") {
            webView.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        }
    }

    @objc private func aplicatiaPlecata() {
        eraPornita = player?.isPlaying ?? false
        player?.pause()
    }

    @objc private func aplicatiaRevenita() {
        try? AVAudioSession.sharedInstance().setActive(true)
        if eraPornita { player?.play() }
    }

    func userContentController(_ userContentController: WKUserContentController,
                               didReceive message: WKScriptMessage) {
        guard let cmd = message.body as? String else { return }

        switch message.name {
        case "haptic":
            if cmd == "medium" {
                medium.impactOccurred()
                medium.prepare()
            } else {
                soft.impactOccurred()
                soft.prepare()
            }
        case "music":
            if cmd == "play" {
                if let p = player, !p.isPlaying { p.play() }
            } else if cmd == "pause" {
                player?.pause()
            } else if cmd.hasPrefix("vol:"), let v = Float(cmd.dropFirst(4)) {
                volum = max(0, min(1, v))
                player?.setVolume(volum, fadeDuration: 0.3)
            }
        case "sfx":
            guard let lista = sfxPlayers[cmd], !lista.isEmpty else { return }
            let i = (sfxIndex[cmd] ?? 0) % lista.count
            sfxIndex[cmd] = i + 1
            let p = lista[i]
            p.currentTime = 0
            p.play()
        case "notif":
            gestioneazaNotificari(cmd)
        default:
            break
        }
    }

    // ---------- Notificari locale (merg fara cont Apple Developer plătit) ----------
    private func gestioneazaNotificari(_ cmd: String) {
        let centru = UNUserNotificationCenter.current()
        if cmd == "cere" {
            centru.requestAuthorization(options: [.alert, .sound]) { acordat, _ in
                DispatchQueue.main.async {
                    self.webView.evaluateJavaScript("window.notifRaspuns && window.notifRaspuns(\(acordat ? "true" : "false"))", completionHandler: nil)
                }
            }
        } else if cmd == "anuleaza" {
            centru.removeAllPendingNotificationRequests()
        } else if cmd.hasPrefix("programeaza:") {
            guard let data = String(cmd.dropFirst("programeaza:".count)).data(using: .utf8),
                  let lista = try? JSONDecoder().decode([NotifItem].self, from: data) else { return }
            centru.removeAllPendingNotificationRequests()
            // iOS tine maximum 64 de notificari programate
            for n in lista.prefix(60) {
                let continut = UNMutableNotificationContent()
                continut.title = n.t
                continut.body = n.b
                continut.sound = .default
                var cand = DateComponents()
                cand.year = n.y; cand.month = n.m; cand.day = n.d; cand.hour = n.h; cand.minute = n.mi
                let declansator = UNCalendarNotificationTrigger(dateMatching: cand, repeats: false)
                centru.add(UNNotificationRequest(identifier: n.id, content: continut, trigger: declansator))
            }
        }
    }

    // Afiseaza notificarea chiar daca aplicatia e deschisa
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }

    override var prefersStatusBarHidden: Bool { true }
    override var prefersHomeIndicatorAutoHidden: Bool { true }
}
