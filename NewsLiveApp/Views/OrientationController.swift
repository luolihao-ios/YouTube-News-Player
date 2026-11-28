import UIKit

final class AppDelegate: NSObject, UIApplicationDelegate {
    static var orientationLock: UIInterfaceOrientationMask = .allButUpsideDown

    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        Self.orientationLock
    }
}

@MainActor
enum OrientationController {
    private static var unlockTask: Task<Void, Never>?
    private static var retryLandscapeTask: Task<Void, Never>?

    static var isPhone: Bool {
        UIDevice.current.userInterfaceIdiom == .phone
    }

    static func enterLandscape() {
        guard isPhone else { return }
        unlockTask?.cancel()
        unlockTask = nil
        retryLandscapeTask?.cancel()
        apply(.landscape, geometryMask: .landscapeRight)
        // 若 WebKit 正在呈現原生全螢幕控制器，補做一次方向重新通知。
        retryLandscapeTask = Task { @MainActor in
            do { try await Task.sleep(for: .milliseconds(180)) } catch { return }
            guard !Task.isCancelled, AppDelegate.orientationLock == .landscape else { return }
            let stillPortrait = UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }
                .contains { $0.interfaceOrientation.isPortrait }
            if stillPortrait {
                apply(.landscape, geometryMask: .landscapeRight)
            }
        }
    }

    static func exitLandscape() {
        guard isPhone else { return }
        unlockTask?.cancel()
        retryLandscapeTask?.cancel()
        retryLandscapeTask = nil
        apply(.portrait, geometryMask: .portrait)
        unlockTask = Task { @MainActor in
            do { try await Task.sleep(for: .milliseconds(650)) } catch { return }
            guard !Task.isCancelled else { return }
            if AppDelegate.orientationLock == .portrait {
                AppDelegate.orientationLock = .allButUpsideDown
                notifyOrientationUpdate()
            }
        }
    }

    static func unlockAll() {
        guard isPhone else { return }
        unlockTask?.cancel()
        unlockTask = nil
        retryLandscapeTask?.cancel()
        retryLandscapeTask = nil
        AppDelegate.orientationLock = .allButUpsideDown
        notifyOrientationUpdate()
    }

    private static func apply(_ lock: UIInterfaceOrientationMask, geometryMask: UIInterfaceOrientationMask) {
        AppDelegate.orientationLock = lock
        notifyOrientationUpdate()
        for scene in UIApplication.shared.connectedScenes {
            guard let windowScene = scene as? UIWindowScene else { continue }
            windowScene.requestGeometryUpdate(.iOS(interfaceOrientations: geometryMask)) { _ in }
        }
    }

    private static func notifyOrientationUpdate() {
        for scene in UIApplication.shared.connectedScenes {
            guard let windowScene = scene as? UIWindowScene else { continue }
            for window in windowScene.windows {
                var current = window.rootViewController
                while let vc = current {
                    vc.setNeedsUpdateOfSupportedInterfaceOrientations()
                    current = vc.presentedViewController
                }
            }
        }
    }
}
