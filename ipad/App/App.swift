import UIKit

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {}

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    private let screen = TimerScreen()

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        guard let scene = scene as? UIWindowScene else { return }
        window = UIWindow(windowScene: scene)
        window?.rootViewController = screen
        window?.makeKeyAndVisible()
    }

    func sceneWillEnterForeground(_ scene: UIScene) { screen.returned() }
}

final class TimerScreen: UIViewController {
    private let page = DialPage()
    private let floating = FloatingDial()
    private let reminder = Reminder()
    private var timer: Timer?
    private var countdown = Countdown.load()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(red: 0xe3 / 255, green: 0xf5 / 255, blue: 1, alpha: 1)

        // Picture in Picture needs its video on screen; the page covers it.
        view.addSubview(floating)
        view.addSubview(page)

        page.onChange = { [weak self] in self?.change(to: $0, tellPage: false) }
        page.onPreviewSound = { [weak self] in if self?.countdown.sound == true { Chime.play() } }
        page.onFloat = { [weak self] in self?.floating.toggle() }
        floating.onPlayPause = { [weak self] playing in
            guard let self else { return }
            var next = countdown
            if playing { next.resume() } else { next.pause() }
            change(to: next, tellPage: true)
        }

        Chime.prepare()
        change(to: countdown, tellPage: true)
        tick()
        let timer = Timer(timeInterval: 0.2, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(timer, forMode: .common)       // keeps going during touches
        self.timer = timer
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        page.frame = view.bounds
        let side = min(view.bounds.width, view.bounds.height) * 0.8
        floating.frame = CGRect(x: view.bounds.midX - side / 2, y: view.bounds.midY - side / 2, width: side, height: side)
    }

    func returned() {
        guard isViewLoaded else { return }
        floating.stop()
        floating.redraw()
        tick()
        page.place(countdown)
    }

    private func change(to next: Countdown, tellPage: Bool) {
        countdown = next
        countdown.save()
        floating.countdown = countdown
        reminder.update(for: countdown)
        UIApplication.shared.isIdleTimerDisabled = countdown.running    // keep the screen on
        if tellPage { page.place(countdown) }
    }

    private func tick() {
        var next = countdown
        if let late = next.finishIfDue() {
            change(to: next, tellPage: true)
            if next.sound, late < 1 { Chime.play() }    // any later, and the notification has already said so
        }
        floating.tick()
    }
}
