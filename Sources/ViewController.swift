import UIKit
import WebKit

class ViewController: UIViewController, WKNavigationDelegate, WKDownloadDelegate, WKScriptMessageHandler {

    private let urlOnline = "https://jamils80.github.io/cbt-smeksapur/admin.html"
    private let urlOfflineDomain = "http://cbt.smeksapur.local/cbt/proktor-lan.html"
    private let defaultIpOffline = "192.172.3.200"
    private let autoMinimizeDelay: TimeInterval = 3.0

    private var webView: WKWebView!
    private var btnSwitch: UIButton!
    private var btnWidthConstraint: NSLayoutConstraint!
    private var minimizeTimer: Timer?
    private var isModeExpanded = true
    private var pendingDownloadDestination: URL?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .white

        setupWebView()
        setupFloatingModeButton()
        expandTombolMode()

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            self.tampilkanDialogPilihMode()
        }
    }

    private func setupWebView() {
        let userContent = WKUserContentController()
        userContent.add(self, name: "iosBlobBridge")

        // Intercept link <a download="..." href="blob:..."> dari SheetJS agar bisa disimpan di iOS
        let blobInterceptorJS = """
        document.addEventListener('click', function(e) {
            var a = e.target.closest('a[download]');
            if (a && a.href && a.href.startsWith('blob:')) {
                e.preventDefault();
                var fileName = a.getAttribute('download') || 'Rekap_Nilai_CBT.xlsx';
                fetch(a.href).then(r => r.blob()).then(blob => {
                    var reader = new FileReader();
                    reader.onloadend = function() {
                        window.webkit.messageHandlers.iosBlobBridge.postMessage({
                            base64: reader.result,
                            fileName: fileName
                        });
                    };
                    reader.readAsDataURL(blob);
                });
            }
        }, true);
        """
        let script = WKUserScript(source: blobInterceptorJS, injectionTime: .atDocumentEnd, forMainFrameOnly: false)
        userContent.addUserScript(script)

        let config = WKWebViewConfiguration()
        config.userContentController = userContent
        config.websiteDataStore = .nonPersistent()
        config.allowsInlineMediaPlayback = true

        webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = self
        webView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(webView)

        NSLayoutConstraint.activate([
            webView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            webView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            webView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: view.trailingAnchor)
        ])
    }

    private func setupFloatingModeButton() {
        btnSwitch = UIButton(type: .system)
        btnSwitch.setTitle("⇄ Mode", for: .normal)
        btnSwitch.titleLabel?.font = UIFont.boldSystemFont(ofSize: 12)
        btnSwitch.setTitleColor(.white, for: .normal)
        btnSwitch.backgroundColor = UIColor(red: 30/255, green: 58/255, blue: 138/255, alpha: 0.88)
        btnSwitch.layer.borderWidth = 1
        btnSwitch.layer.borderColor = UIColor.white.withAlphaComponent(0.4).cgColor

        btnSwitch.layer.cornerRadius = 16
        btnSwitch.layer.maskedCorners = [.layerMaxXMinYCorner, .layerMaxXMaxYCorner]
        btnSwitch.layer.shadowColor = UIColor.black.cgColor
        btnSwitch.layer.shadowOpacity = 0.25
        btnSwitch.layer.shadowOffset = CGSize(width: 0, height: 3)
        btnSwitch.layer.shadowRadius = 4

        btnSwitch.translatesAutoresizingMaskIntoConstraints = false
        btnSwitch.addTarget(self, action: #selector(handleSwitchTapped), for: .touchUpInside)
        view.addSubview(btnSwitch)

        btnWidthConstraint = btnSwitch.widthAnchor.constraint(equalToConstant: 82)
        NSLayoutConstraint.activate([
            btnSwitch.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            btnSwitch.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -24),
            btnSwitch.heightAnchor.constraint(equalToConstant: 36),
            btnWidthConstraint
        ])
    }

    @objc private func handleSwitchTapped() {
        if !isModeExpanded {
            expandTombolMode()
        } else {
            expandTombolMode()
            tampilkanDialogPilihMode()
        }
    }

    private func expandTombolMode() {
        minimizeTimer?.invalidate()
        isModeExpanded = true
        btnSwitch.setTitle("⇄ Mode", for: .normal)
        btnWidthConstraint.constant = 82

        UIView.animate(withDuration: 0.22) {
            self.btnSwitch.alpha = 1.0
            self.view.layoutIfNeeded()
        }

        minimizeTimer = Timer.scheduledTimer(withTimeInterval: autoMinimizeDelay, repeats: false) { [weak self] _ in
            self?.minimizeTombolMode()
        }
    }

    private func minimizeTombolMode() {
        minimizeTimer?.invalidate()
        isModeExpanded = false
        btnSwitch.setTitle("⇄", for: .normal)
        btnWidthConstraint.constant = 38

        UIView.animate(withDuration: 0.25) {
            self.btnSwitch.alpha = 0.75
            self.view.layoutIfNeeded()
        }
    }

    // Menerima hasil export Excel (.xlsx) dari WebView dan menyimpannya ke folder Documents iPhone
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.name == "iosBlobBridge",
              let body = message.body as? [String: Any],
              let base64Str = body["base64"] as? String,
              let fileName = body["fileName"] as? String else { return }

        let cleanBase64 = base64Str.components(separatedBy: ",").last ?? base64Str
        guard let data = Data(base64Encoded: cleanBase64),
              let docsDir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return }

        let fileURL = docsDir.appendingPathComponent(fileName)
        do {
            try data.write(to: fileURL)
            bagikanAtauSimpanFile(fileURL)
        } catch {
            tampilkanPesan("Gagal menyimpan file: \(error.localizedDescription)")
        }
    }

    // Mendukung unduhan file langsung via HTTP/HTTPS di WKWebView
    func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse, decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        if !navigationResponse.canShowMIMEType {
            decisionHandler(.download)
        } else {
            decisionHandler(.allow)
        }
    }

    func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
        download.delegate = self
    }

    func download(_ download: WKDownload, decideDestinationUsing response: URLResponse, suggestedFilename: String, completionHandler: @escaping (URL?) -> Void) {
        guard let docsDir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else {
            completionHandler(nil)
            return
        }
        let dest = docsDir.appendingPathComponent(suggestedFilename)
        try? FileManager.default.removeItem(at: dest)
        pendingDownloadDestination = dest
        completionHandler(dest)
    }

    func downloadDidFinish(_ download: WKDownload) {
        if let fileURL = pendingDownloadDestination {
            bagikanAtauSimpanFile(fileURL)
        }
    }

    private func bagikanAtauSimpanFile(_ fileURL: URL) {
        let activityVC = UIActivityViewController(activityItems: [fileURL], applicationActivities: nil)
        if let popover = activityVC.popoverPresentationController {
            popover.sourceView = self.view
            popover.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 0, height: 0)
        }
        present(activityVC, animated: true)
    }

    private func tampilkanPesan(_ teks: String) {
        let alert = UIAlertController(title: "Informasi", message: teks, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }

    private func tampilkanDialogPilihMode() {
        let savedIp = UserDefaults.standard.string(forKey: "custom_admin_ip_offline") ?? defaultIpOffline
        let alert = UIAlertController(title: "Pilih Server Admin / Proktor CBT", message: nil, preferredStyle: .alert)

        alert.addAction(UIAlertAction(title: "🌐 Mode Online (Internet / GitHub)", style: .default) { _ in
            self.expandTombolMode()
            self.muatServer(self.urlOnline)
        })

        alert.addAction(UIAlertAction(title: "📡 Mode Offline LAN (cbt.smeksapur.local)", style: .default) { _ in
            self.expandTombolMode()
            self.muatServer(self.urlOfflineDomain)
        })

        alert.addAction(UIAlertAction(title: "🔌 Mode Offline IP (\(savedIp))", style: .default) { _ in
            self.expandTombolMode()
            self.muatServer(self.formatUrlAdmin(savedIp))
        })

        alert.addAction(UIAlertAction(title: "⚙️ Ubah IP Address Server Offline", style: .default) { _ in
            self.tampilkanDialogInputIP(currentIp: savedIp)
        })

        present(alert, animated: true)
    }

    private func tampilkanDialogInputIP(currentIp: String) {
        let alert = UIAlertController(
            title: "Pengaturan IP Server Offline",
            message: "Masukkan IP Address atau alamat folder server lokal:",
            preferredStyle: .alert
        )

        alert.addTextField { tf in
            tf.placeholder = "Contoh: 192.172.3.200 atau 192.168.1.10/cbt"
            tf.text = currentIp
            tf.keyboardType = .URL
            tf.autocapitalizationType = .none
        }

        alert.addAction(UIAlertAction(title: "Batal", style: .cancel) { _ in
            self.tampilkanDialogPilihMode()
        })

        alert.addAction(UIAlertAction(title: "Simpan & Hubungkan", style: .default) { _ in
            var ipBaru = alert.textFields?.first?.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if ipBaru.isEmpty { ipBaru = self.defaultIpOffline }
            UserDefaults.standard.set(ipBaru, forKey: "custom_admin_ip_offline")
            self.expandTombolMode()
            self.muatServer(self.formatUrlAdmin(ipBaru))
        })

        present(alert, animated: true)
    }

    private func formatUrlAdmin(_ rawIp: String) -> String {
        var clean = rawIp.replacingOccurrences(of: "^https?://", with: "", options: .regularExpression)
        while clean.hasSuffix("/") { clean.removeLast() }
        if clean.hasSuffix(".html") {
            return "http://\(clean)"
        }
        return "http://\(clean)/proktor-lan.html"
    }

    private func muatServer(_ urlString: String) {
        guard let url = URL(string: urlString) else { return }
        let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalAndRemoteCacheData, timeoutInterval: 30)
        webView.load(request)
    }

    deinit {
        minimizeTimer?.invalidate()
    }
}
