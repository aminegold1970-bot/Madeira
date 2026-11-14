import Foundation
import SwiftUI

@main
struct MadeiraApp: App {
    @UIApplicationDelegateAdaptor(MadeiraAppDelegate.self) private var appDelegate

    init() {
        // Opt-in iPhone pointer experiments (PhonePointer.m): before any scene exists.
        madeira_phone_pointer_setup()
        // madeira-bcd: the Metal Performance HUD's performance insights (the
        // notes that stack up left of its panel: shader compiles, similar render
        // passes, blit encoders) cover the game. Off unless madeira.cfg says
        // env.MTL_HUD_INSIGHTS_ENABLED = 1, which is exported later and wins.
        setenv("MTL_HUD_INSIGHTS_ENABLED", "0", 0)
        // Host pads as Windows.Gaming.Input gamepads (upstream's opt-in provider, willfaust/wine #40):
        // on by default here; madeira.cfg env.MADEIRA_WGI_HOST_PADS = 0 is exported later and wins.
        setenv("MADEIRA_WGI_HOST_PADS", "1", 0)
        // ml1172: read the screen on the main thread; library entries, whose
        // default Resolution comes from it, are also made on other threads.
        _ = ResolutionChoices.screen
        // A sign-in an installer left goes into the Keychain before anything else runs
        // (SigningRefresh.swift), only while the refresh is switched on.
        if SigningRefresh.enabled { SigningAccountStore.takeIn() }
        // Use one profile before Wine or Steam Cloud reads the prefix.
        ProfileUnification.run()
        // Games and downloads keep going when Madeira leaves the screen (BackgroundRun.swift).
        BackgroundRun.shared.start()
        // Read the cached library before the first grid page is built.
        if LibraryGridArm.enabled, SteamOwnedLibrary.enabled { SteamOwnedLibrary.shared.start() }
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .background(InteractionFrameRateInstaller())   // touch frame-rate request (New library grid)
                .modifier(ClaimGamepadEvents())
                .onAppear {
                    ExternalDrives.shared.mountAll()
                    GamepadInput.shared.start()
                    HardwareInput.shared.start()
                    JITNetworkShortcut.shared.restoreLeftover()   // also starts its network path monitor
                    WineGeckoModel.shared.installAutomatically()  // on Wi-Fi, so Wine never asks (WineGecko.swift)
                    AchievementWatcher.shared.start()             // unlock banners from Steam's stats files (SteamAchievements.swift)
                    ClaudeHelp.install()                          // the fixes guide beside madeira-log.txt (ClaudeHelp.swift)
                    LogTrail.install()                            // presses, focus, screens, taps, start steps (LogTrail.swift)
                    CrashReports.start()                          // crashes, freezes and own errors go to the team (CrashReports.swift)
                    GetHelpUpload.resendLate()                    // (late-zip) Get Help zips Madeira closed before sending (GetHelpView.swift)
                    SharedConfigs.refresh()                       // (shared-configs) approved settings from other players (SharedConfigs.swift)
                }
                // madeira://jit-network/... (the Madeira JIT shortcut returning, JITNetwork.swift),
                // else a shared game setup (a .madeirasetup file or madeira://setup?d=..., GameSetupShare.swift),
                // else madeira://play?exe=... (Home Screen shortcuts, SavesAndShortcuts.swift).
                .onOpenURL { url in
                    if JITNetworkShortcut.shared.handle(url) || GameSetupInbox.shared.handle(url) { return }
                    ShortcutRouter.shared.handle(url)
                }
        }
    }
}

// MARK: External display (AirPlay, HDMI / USB-C)

/// Without an external-display scene iOS only mirrors the phone, and the game's
/// presenting layer (MetalHostView, a window-level CAMetalLayer view) did not
/// come through mirroring: the TV stayed black or the game did not fill it.
/// `env.MADEIRA_EXTERNAL_DISPLAY_FIX = 0` (madeira.cfg or the environment) goes
/// back to plain mirroring. On by default.
enum ExternalDisplay {
    static var enabled: Bool { MadeiraConfig.flag("MADEIRA_EXTERNAL_DISPLAY_FIX") }
    /// A second screen holds the game's view; the phone's layout must leave it be.
    @MainActor static var active = false
    @MainActor private static var window: UIWindow?

    /// An external-display scene that connected before the delegate handled it.
    @MainActor static func adoptExisting() {
        guard enabled, !active else { return }
        let found = UIApplication.shared.connectedScenes.first { $0.session.role == .windowExternalDisplayNonInteractive }
        LogStore.shared.log("[display] scenes at activation: \(UIApplication.shared.connectedScenes.count), external: \(found == nil ? "none" : "yes")")
        if let ws = found as? UIWindowScene { connect(ws) }
    }

    @MainActor static func connect(_ scene: UIWindowScene) {
        guard !active else { return }
        let w = UIWindow(windowScene: scene)
        w.backgroundColor = .black
        w.rootViewController = ExternalDisplayController()
        w.isHidden = false
        window = w
        active = true
        LogStore.shared.log("[display] external screen connected \(Int(scene.screen.bounds.width))x\(Int(scene.screen.bounds.height)): game view moved there")
    }

    @MainActor static func disconnect() {
        guard active else { return }
        active = false
        window = nil
        let host = MetalHostView.shared
        host.removeFromSuperview()
        if let phone = MetalBackedView.keyboardTarget?.window { phone.addSubview(host) }
        MetalBackedView.refreshDisplayMode(reason: "external-gone")
        LogStore.shared.log("[display] external screen gone: game view back on the phone")
    }
}

/// Black screen holding the game's view, shaped like the guest display (Fit).
final class ExternalDisplayController: UIViewController {
    override func viewDidLoad() { view.backgroundColor = .black }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let host = MetalHostView.shared
        if host.superview !== view { host.removeFromSuperview(); view.addSubview(host) }
        var gw: Int32 = 0, gh: Int32 = 0
        winios_screen_size(&gw, &gh)
        host.frame = GameSurfaceLayout.rect(guest: CGSize(width: CGFloat(gw), height: CGFloat(gh)),
                                            bounds: view.bounds, mode: .fit)
    }
}

@objc(ExternalDisplaySceneDelegate)   // the name Info.plist's UIApplicationSceneManifest uses
final class ExternalDisplaySceneDelegate: UIResponder, UIWindowSceneDelegate {
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        guard let ws = scene as? UIWindowScene else { return }
        Task { @MainActor in ExternalDisplay.connect(ws) }
    }
    func sceneDidDisconnect(_ scene: UIScene) {
        Task { @MainActor in ExternalDisplay.disconnect() }
    }
}

final class MadeiraAppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let external = connectingSceneSession.role == .windowExternalDisplayNonInteractive
        LogStore.shared.log("[display] scene asked for: role \(connectingSceneSession.role.rawValue), fix \(ExternalDisplay.enabled ? "on" : "off")")
        let config = UISceneConfiguration(name: external ? "External Display" : nil, sessionRole: connectingSceneSession.role)
        if external, ExternalDisplay.enabled {
            config.delegateClass = ExternalDisplaySceneDelegate.self
        }
        return config
    }

    func applicationDidBecomeActive(_ application: UIApplication) {
        ExternalDisplay.adoptExisting()
    }
}

extension UIApplication {
    /// The phone's own scenes: an external-display scene is not a place for
    /// the controls, banners or overlays that look for "the" scene.
    var phoneScenes: [UIScene] {
        connectedScenes.filter { $0.session.role != .windowExternalDisplayNonInteractive }
    }
}
