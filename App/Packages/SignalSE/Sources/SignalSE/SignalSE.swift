import AVFoundation
import SwiftUI
import UIKit

public enum AspectSignal: String {
    case voieLibre = "SE-Depart"
    case semaphore = "SE-Semaphore"
    case avertissement = "SE-Avertissement"
}

/// Placer cette vue à la racine du WindowGroup.
public struct LancementSE<Content: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var finished = false
    private let aspect: AspectSignal
    private let content: Content

    public init(_ aspect: AspectSignal = .voieLibre, @ViewBuilder content: () -> Content) {
        self.aspect = aspect
        self.content = content()
    }

    public var body: some View {
        let presenting = !finished && !reduceMotion
        ZStack {
            content
                .allowsHitTesting(!presenting)
                .accessibilityHidden(presenting)
            if presenting {
                IntroSurface(aspect: aspect) {
                    withAnimation(.easeOut(duration: 0.18)) { finished = true }
                }
                .ignoresSafeArea()
                .accessibilityHidden(true)
                .transition(.opacity)
                .zIndex(1)
            }
        }
        .statusBar(hidden: presenting)
        .onAppear { if reduceMotion { finished = true } }
        .onChange(of: reduceMotion) { if $0 { finished = true } }
    }
}

private struct IntroSurface: UIViewControllerRepresentable {
    let aspect: AspectSignal
    let onFinish: () -> Void

    func makeUIViewController(context: Context) -> SignalIntroController {
        SignalIntroController(aspect, onFinish: onFinish)
    }

    func updateUIViewController(_ controller: SignalIntroController, context: Context) {}
}

/// En UIKit, présenter ce contrôleur en plein écran et le fermer dans onFinish.
public final class SignalIntroController: UIViewController {
    private let aspect: AspectSignal
    private let onFinish: () -> Void
    private let player = AVPlayer()
    private let videoLayer = AVPlayerLayer()
    private var assetName: String?
    private var deadline: Timer?
    private var active = false
    private var finished = false

    public init(_ aspect: AspectSignal = .voieLibre, onFinish: @escaping () -> Void) {
        self.aspect = aspect
        self.onFinish = onFinish
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .fullScreen
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) { fatalError() }

    public override var prefersStatusBarHidden: Bool { true }
    public override var prefersHomeIndicatorAutoHidden: Bool { true }

    public override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(red: 13/255.0, green: 23/255.0, blue: 35/255.0, alpha: 1)
        player.isMuted = true
        player.actionAtItemEnd = .pause
        videoLayer.player = player
        videoLayer.videoGravity = .resizeAspectFill
        view.layer.addSublayer(videoLayer)
        NotificationCenter.default.addObserver(self, selector: #selector(motionChanged),
            name: UIAccessibility.reduceMotionStatusDidChangeNotification, object: nil)
    }

    public override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !finished else { return }
        active = true
        if UIAccessibility.isReduceMotionEnabled { complete(); return }
        deadline = Timer.scheduledTimer(timeInterval: 5, target: self,
            selector: #selector(timeout(_:)), userInfo: nil, repeats: false)
        selectFilm()
    }

    public override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        videoLayer.frame = view.bounds
        CATransaction.commit()
        if active { selectFilm() }
    }

    public override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        active = false
        deadline?.invalidate()
        stopItem()
    }

    private func selectFilm() {
        let size = view.bounds.size
        guard !finished, size.width > 0, size.height > 0 else { return }
        let suffix: String
        if size.width > size.height {
            suffix = "-paysage"
        } else {
            let screen = view.window?.screen
            let widthInPixels = size.width * (screen?.nativeScale ?? traitCollection.displayScale)
            suffix = widthInPixels >= 1080 ? "" : "-compact"
        }
        let name = aspect.rawValue + suffix
        guard assetName != name else { return }
        let position = player.currentTime()
        stopItem()
        guard let url = Bundle.module.url(forResource: name, withExtension: "mp4") else {
            complete()
            return
        }
        assetName = name
        let item = AVPlayerItem(url: url)
        for event in [Notification.Name.AVPlayerItemDidPlayToEndTime, Notification.Name.AVPlayerItemFailedToPlayToEndTime] {
            NotificationCenter.default.addObserver(self, selector: #selector(itemEnded(_:)), name: event, object: item)
        }
        player.replaceCurrentItem(with: item)
        if position.isNumeric && position.seconds > 0 {
            player.seek(to: position, toleranceBefore: .zero, toleranceAfter: .zero)
        }
        player.play()
    }

    private func stopItem() {
        player.pause()
        if let item = player.currentItem {
            NotificationCenter.default.removeObserver(self, name: Notification.Name.AVPlayerItemDidPlayToEndTime, object: item)
            NotificationCenter.default.removeObserver(self, name: Notification.Name.AVPlayerItemFailedToPlayToEndTime, object: item)
        }
        player.replaceCurrentItem(with: nil)
        assetName = nil
    }

    @objc private func itemEnded(_ note: Notification) {
        // AVFoundation peut publier depuis une file secondaire.
        DispatchQueue.main.async { [weak self] in
            guard let self = self, let item = note.object as? AVPlayerItem, item === self.player.currentItem else { return }
            self.complete()
        }
    }

    @objc private func motionChanged() {
        if active && UIAccessibility.isReduceMotionEnabled { complete() }
    }

    @objc private func timeout(_ timer: Timer) { complete() }

    private func complete() {
        guard active, !finished else { return }
        finished = true
        deadline?.invalidate()
        player.pause()
        onFinish()
    }
}

