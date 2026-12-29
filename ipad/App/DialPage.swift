import WebKit

/// The shared page, joined to the app's countdown. The page reports what was twisted or muted;
/// the app decides when time is up, as it alone runs while the dial floats.
final class DialPage: WKWebView, WKScriptMessageHandler, WKNavigationDelegate {
    var onChange: (Countdown) -> Void = { _ in }
    var onPreviewSound: () -> Void = {}
    var onFloat: () -> Void = {}

    private var latest = Countdown()

    /// Replaces a few of the page's functions, by the names index.html gives them.
    private static let script = """
    {
      const app = message => webkit.messageHandlers.app.postMessage(message);
      const tell = () => app({ endAt, dialed, sound: soundEnabled, done: document.body.classList.contains('done') });
      for (const name of ['show', 'start']) {
        const original = window[name];
        window[name] = (...args) => { original(...args); tell(); };
      }
      finish = render;
      unlockAudio = () => {};
      playChime = () => { tell(); app('preview'); };
      window.place = state => {
        endAt = state.endAt;
        dialed = state.dialed;
        soundEnabled = state.sound;
        document.body.classList.toggle('done', state.done);
        $('status').textContent = state.done ? "Time's up" : '';
        renderSound();
        render();
      };
      document.head.append(Object.assign(document.createElement('style'), { textContent: `
        .mute { left: calc(50% - 30px); }
        #float { left: calc(50% + 30px); }
        @media (orientation: landscape) and (max-height: 540px) {
          .mute { left: auto; }
          #float { left: auto; bottom: calc(70px + env(safe-area-inset-bottom)); }
        }` }));
      const float = $('sound').cloneNode();
      float.id = 'float';
      float.title = 'Float';
      float.setAttribute('aria-label', 'Float over other apps');
      float.removeAttribute('aria-pressed');
      float.innerHTML = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M10 18H5a2 2 0 0 1-2-2V7a2 2 0 0 1 2-2h14a2 2 0 0 1 2 2v4"/><rect x="13" y="14" width="8" height="6" rx="1.500" fill="currentColor"/></svg>';
      float.onclick = () => app('float');
      $('sound').after(float);
    }
    """

    init() {
        let config = WKWebViewConfiguration()
        config.userContentController.addUserScript(WKUserScript(source: Self.script, injectionTime: .atDocumentEnd, forMainFrameOnly: true))
        super.init(frame: .zero, configuration: config)
        config.userContentController.add(self, name: "app")
        navigationDelegate = self
        scrollView.isScrollEnabled = false
        scrollView.contentInsetAdjustmentBehavior = .never
        reloadPage()
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    private func reloadPage() {
        let page = Bundle.main.url(forResource: "index", withExtension: "html")!
        loadFileURL(page, allowingReadAccessTo: page.deletingLastPathComponent())
    }

    func place(_ countdown: Countdown) {
        latest = countdown
        let endAt = countdown.endAt.map { "\($0.timeIntervalSince1970 * 1000)" } ?? "null"
        evaluateJavaScript("window.place?.({ endAt: \(endAt), dialed: \(countdown.dialed * 1000), done: \(countdown.done), sound: \(countdown.sound) })")
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        switch message.body {
        case let state as [String: Any]:
            latest = Countdown(endAt: (state["endAt"] as? Double).map { Date(timeIntervalSince1970: $0 / 1000) },
                               dialed: (state["dialed"] as? Double ?? 0) / 1000,
                               done: state["done"] as? Bool ?? false,
                               sound: state["sound"] as? Bool ?? true)
            onChange(latest)
        case "preview" as String: onPreviewSound()
        case "float" as String: onFloat()
        default: break
        }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { place(latest) }

    // iPadOS may drop a background page to free memory.
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { reloadPage() }
}
