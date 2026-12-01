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

    /// 僅在緊湊型手機視窗（直板 iPhone 或摺疊態 iPhone Duo 外屏）啟用橫屏鎖定輔助；
    /// iPhone Duo 展開大屏與 iPad 交由系統自由調整大小與方向，避免破壞摺疊展開與多工自適應。
    static var isCompactPhoneWindow: Bool {
        guard UIDevice.current.userInterfaceIdiom == .phone else { return false }
        let activeScene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first(where: { $0.activationState == .foregroundActive })
        let bounds = activeScene?.windows.first(where: \.isKeyWindow)?.bounds
            ?? activeScene?.windows.first?.bounds
        if let bounds, bounds.width > 0, bounds.height > 0 {
            return min(bounds.width, bounds.height) < 500
        }
        return true
    }

    static var isPhone: Bool {
        isCompactPhoneWindow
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
