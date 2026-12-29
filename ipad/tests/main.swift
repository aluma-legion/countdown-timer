// Checks everything but Picture in Picture itself, which needs an iPad or its simulator.
import AVFoundation
import UIKit
import WebKit

var failures = 0
func check(_ ok: Bool, _ what: String) { print(ok ? "ok  " : "FAIL", what); if !ok { failures += 1 } }
func near(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 0.01 }

let now = Date(timeIntervalSince1970: 1_000_000)
var c = Countdown(endAt: now + 600, dialed: 900)
c.pause(at: now)
check(!c.running && c.dialed == 600, "pause holds the time left")
c.resume(at: now + 100)
check(c.endAt == now + 700, "resume continues from there")
check(c.finishIfDue(at: now + 699) == nil && c.running, "not finished early")
check(c.finishIfDue(at: now + 705) == 5 && c.done && c.left(at: now) == 0, "finishes, and says how late")
check(c.finishIfDue(at: now + 706) == nil, "finishes once")
c.resume(at: now)
check(!c.running, "resume at zero stays stopped")
let defaults = UserDefaults(suiteName: "countdown-tests")!
defaults.removePersistentDomain(forName: "countdown-tests")
check(Countdown.load(from: defaults) == Countdown(), "starts at zero with sound on")
let saved = Countdown(endAt: now, dialed: 60, done: false, sound: false)
saved.save(to: defaults)
check(Countdown.load(from: defaults) == saved, "survives a restart")

let samples = Chime.samples()
let peak = samples.map(abs).max()!
check(peak > 0.2 && peak < 0.8, "chime is audible and doesn't clip")
check((try? AVAudioPlayer(data: Chime.wav()))?.duration ?? 0 > 1.5, "chime is playable")

if CommandLine.arguments.count > 1 {
    for (name, minutes, done) in [("0", 0.0, false), ("20", 20, false), ("45", 45, false), ("60", 60, false), ("done", 0, true)] {
        let frame = DialImage.frame(left: minutes * 60, done: done)!
        let image = UIImage(ciImage: CIImage(cvPixelBuffer: CMSampleBufferGetImageBuffer(frame)!))
        let png = UIGraphicsImageRenderer(size: CGSize(width: 360, height: 360)).pngData { _ in image.draw(in: CGRect(x: 0, y: 0, width: 360, height: 360)) }
        try! png.write(to: URL(fileURLWithPath: CommandLine.arguments[1] + "/dial-\(name).png"))
    }
}

// The page: a real web view with the real index.html.
@MainActor func testPage() async {
    let page = DialPage()
    page.frame = CGRect(x: 0, y: 0, width: 800, height: 1000)
    var last: Countdown?, floats = 0, previews = 0
    page.onChange = { last = $0 }
    page.onFloat = { floats += 1 }
    page.onPreviewSound = { previews += 1 }
    func js(_ code: String) async -> Any? { try? await page.evaluateJavaScript(code) }
    func settle() async { try? await Task.sleep(for: .milliseconds(300)) }

    for _ in 0..<50 where await js("typeof place") as? String != "function" { await settle() }
    _ = await js("show(25); start(); null"); await settle()
    check(last?.running == true && near(last!.dialed, 1500), "twisting starts the app's countdown")
    page.place(Countdown(dialed: 754)); await settle()
    check(await js("endAt === null && timeLeft() === 754000") as? Bool == true, "pausing while floating pauses the page")
    last = nil
    page.place(Countdown(endAt: .now - 5, dialed: 60)); await settle()
    check(await js("document.body.classList.contains('done')") as? Bool == false && last == nil, "the page leaves finishing to the app")
    page.place(Countdown(done: true)); await settle()
    check(await js("document.body.classList.contains('done') && $('status').textContent === \"Time's up\"") as? Bool == true, "the page shows time's up")
    _ = await js("$('sound').click(); null"); await settle()
    check(last?.sound == false && last?.done == true && previews == 1, "mute reaches the app")
    _ = await js("$('float').click(); null"); await settle()
    check(floats == 1, "the float button reaches the app")
    let apart = "(() => { const a = $('sound').getBoundingClientRect(), b = $('float').getBoundingClientRect(), d = document.querySelector('.timer').getBoundingClientRect(); return (a.right <= b.left || b.bottom <= a.top) && [a, b].every(r => r.right <= innerWidth && (r.top >= d.bottom || r.left >= d.right)) })()"
    for (w, h) in [(800, 1000), (1100, 800), (500, 900), (900, 500)] {
        page.frame.size = CGSize(width: w, height: h); await settle()
        check(await js(apart) as? Bool == true, "buttons fit at \(w)x\(h)")
    }
    if CommandLine.arguments.count > 1 {
        page.frame.size = CGSize(width: 800, height: 1000)
        page.place(Countdown(dialed: 1500)); await settle()
        try! await page.takeSnapshot(configuration: nil).pngData()!.write(to: URL(fileURLWithPath: CommandLine.arguments[1] + "/page.png"))
    }
    print(failures == 0 ? "All passed" : "\(failures) failed")
    exit(failures == 0 ? 0 : 1)
}
Task { @MainActor in await testPage() }
RunLoop.main.run()
