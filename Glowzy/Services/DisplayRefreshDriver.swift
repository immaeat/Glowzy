import AppKit
import QuartzCore

/// Drives desktop geometry updates at the cadence of the fastest connected display, and slower while nothing moves.
@MainActor
final class DisplayRefreshDriver {
    private final class Target: NSObject {
        var onFrame: (() -> Void)?

        @objc func refresh(_ displayLink: CADisplayLink) { onFrame?() }
    }

    private static let idleFramesPerSecond = 30
    /// How long the full rate lasts after the last activity.
    private static let activityDuration: TimeInterval = 1

    private let target = Target()
    private var lastActivity: TimeInterval = 0
    private(set) var isIdle = false
    private var displayLink: CADisplayLink?
    private var screenNumber: NSNumber?
    private var maximumFramesPerSecond = 0
    var isPaused = true {
        didSet { displayLink?.isPaused = isPaused }
    }

    func start(screens: [NSScreen], onFrame: @escaping () -> Void) {
        guard let screen = screens.max(by: { $0.maximumFramesPerSecond < $1.maximumFramesPerSecond }) else {
            stop()
            return
        }
        target.onFrame = { [weak self] in
            self?.updateRate()
            onFrame()
        }
        let number = screen.displayNumber
        guard displayLink == nil || screenNumber != number || maximumFramesPerSecond != screen.maximumFramesPerSecond
        else {
            return
        }
        displayLink?.invalidate()
        screenNumber = number
        maximumFramesPerSecond = screen.maximumFramesPerSecond
        let link = screen.displayLink(target: target, selector: #selector(Target.refresh(_:)))
        link.isPaused = isPaused
        link.add(to: .main, forMode: .common)
        displayLink = link
        noteActivity()
        applyRate()
    }

    /// Returns to the full rate at once and keeps it for a moment.
    func noteActivity() {
        lastActivity = ProcessInfo.processInfo.systemUptime
        updateRate()
    }

    private func updateRate() {
        let idle = ProcessInfo.processInfo.systemUptime - lastActivity > Self.activityDuration
        guard idle != isIdle else { return }
        isIdle = idle
        applyRate()
    }

    private func applyRate() {
        let maximum = max(1, maximumFramesPerSecond)
        let rate = Float(isIdle ? min(Self.idleFramesPerSecond, maximum) : maximum)
        displayLink?.preferredFrameRateRange = CAFrameRateRange(minimum: rate, maximum: rate, preferred: rate)
    }

    func stop() {
        displayLink?.invalidate()
        displayLink = nil
        screenNumber = nil
        target.onFrame = nil
    }

    isolated deinit { displayLink?.invalidate() }
}

extension NSScreen {
    /// The display number supplied by AppKit in the screen's device description.
    var displayNumber: NSNumber? {
        deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
    }
}
